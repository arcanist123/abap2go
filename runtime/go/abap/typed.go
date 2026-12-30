package abap

// Typed structures, tables and references of compiled code (docs/aot_for_abap.md, "Typed structures in compiled
// code"). The compiler generates a Go struct for each structured type, one field per component
// in its native representation, and holds a table of a row type as a *TableOf of that Go type. The generic path keeps
// Struct, *Table and DataRef; the two agree cell by cell, and Generic turns a typed value into the generic one where
// the runtime's generic operations need it.
//
// A move into a structure or a table writes into its storage (MoveTableOf and the generated moveSn), so a field
// symbol or a reference (RefOf) to it stays on it.

import (
	"cmp"
	"errors"
	"fmt"
	"reflect"
	"slices"
	"strings"
	"unsafe"
)

// TableOf is the value of an internal table in compiled code: its rows as Go values in the order of the table, the
// index of a row counting from 1 in this order. A table without rows is its zero value. The rows lie next to each
// other, so an insert or a delete moves them: the form of the table types whose rows no pointer outlives a change of
// the table. The others hold their rows in slots that never move, with the same methods; compiled code reaches the
// rows only through the methods.
type TableOf[R any] struct {
	rows    []R
	copy    func(R) R       // the copy of a row that holds tables, nil where a Go assignment copies a row
	ends    func(*R)        // see Holding
	collect collectIndex[R] // see collectIndex
	loops   loopList        // the LOOPs over the table (typed_loop.go)
	// changes counts the changes that move the rows or put them into new storage, for the check of the pointers into
	// them in the cells (checkPointers)
	changes uint32
}

// checkPointers is set by the runner of the cells (RunCell): a field symbol or a data reference into a table of rows
// next to each other then checks, wherever it is used, that the table did not insert, delete, sort, clear or take
// rows since it was taken, so that a wrong proof of the compiler fails a cell
// instead of reading a stale copy. Compiled programs elsewhere do not check.
var checkPointers bool

// errStalePointer is the defect checkPointers finds: a Go panic, not a runtime error of ABAP.
var errStalePointer = errors.New("abap: a pointer into rows next to each other used after a change of its table")

// rowsRow is the row of a pointer into a table of rows next to each other in the cells: in the table while the table
// made no change that moves its rows.
type rowsRow struct {
	changes *uint32
	at      uint32
}

func (r rowsRow) In() bool {
	if *r.changes != r.at {
		panic(errStalePointer)
	}
	return true
}

// moved counts a change of t that moves its rows or puts them into new storage.
func (t *TableOf[R]) moved() { t.changes++ }

// NewTableOf is an empty table of rows next to each other; copy makes a row that holds tables a copy that shares
// none of them, nil for a row type that holds none.
func NewTableOf[R any](copy func(R) R) *TableOf[R] { return &TableOf[R]{copy: copy} }

// copyRow is a copy of row that shares no table with it.
func (t *TableOf[R]) copyRow(row R) R {
	if t.copy == nil {
		return row
	}
	return t.copy(row)
}

// Lines is lines( t ): the number of rows.
func (t *TableOf[R]) Lines() int32 { return int32(len(t.rows)) }

// At is row i of t (1 to Lines()), as a Go value, for the work area of a LOOP.
func (t *TableOf[R]) At(i int) R { return t.rows[i-1] }

// Append is APPEND row TO t, for a standard table: row as the last row.
func (t *TableOf[R]) Append(row R) {
	t.unlocked()
	t.collect.drop()
	t.loops.inserted(int32(len(t.rows)))
	t.moved()
	t.rows = append(t.rows, t.copyRow(row))
}

// Insert is INSERT row INTO TABLE t, for a sorted table whose key compare orders: row where its key belongs, in front
// of the rows with the same key. With a unique key and a row of the same key in t nothing is inserted. It returns
// sy-subrc: 4 where nothing was inserted, 0 otherwise.
func (t *TableOf[R]) Insert(row R, unique bool, compare func(a, b *R) int) int32 {
	at := t.lowerBound(&row, compare)
	if unique && at < len(t.rows) && compare(&t.rows[at], &row) == 0 {
		return 4
	}
	t.unlocked()
	t.collect.drop()
	t.loops.inserted(int32(at))
	t.moved()
	t.rows = slices.Insert(t.rows, at, t.copyRow(row))
	return 0
}

// ReadIndex is READ TABLE t INDEX n: row n and sy-subrc 0, or the zero row and 4 where there is no row n.
func (t *TableOf[R]) ReadIndex(n int32) (R, int32) {
	if n < 1 || int64(n) > int64(len(t.rows)) {
		var none R
		return none, 4
	}
	return t.rows[n-1], 0
}

// ReadKey is READ TABLE t WITH TABLE KEY, for a sorted table whose key compare orders, with key a row holding the
// values of the key components: the first row with that key and sy-subrc 0; or the zero row and sy-subrc 4 where a
// row with a greater key exists, 8 where none does.
func (t *TableOf[R]) ReadKey(key *R, compare func(a, b *R) int) (R, int32) {
	var none R
	at := t.lowerBound(key, compare)
	switch {
	case at == len(t.rows):
		return none, 8
	case compare(&t.rows[at], key) != 0:
		return none, 4
	}
	return t.rows[at], 0
}

// Modify is MODIFY t FROM row INDEX n, for a standard table: row n takes the value row. It returns sy-subrc, 4 where
// n is beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *TableOf[R]) Modify(row R, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.rows)) {
		return 4, nil
	}
	t.collect.drop()
	if t.written(&t.rows[n-1], &row) {
		return 0, nil
	}
	row = t.copyRow(row)
	t.endRow(&t.rows[n-1])
	t.rows[n-1] = row
	return 0, nil
}

// Delete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *TableOf[R]) Delete(n int32) (int32, error) {
	t.unlocked()
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.rows)) {
		return 4, nil
	}
	t.collect.drop()
	t.loops.removed(n - 1)
	t.moved()
	t.endRow(&t.rows[n-1])
	t.rows = slices.Delete(t.rows, int(n-1), int(n))
	return 0, nil
}

// Clear is CLEAR and FREE of a table: every row deleted, the table kept.
func (t *TableOf[R]) Clear() {
	t.loops.replaced()
	t.collect.drop()
	t.moved()
	t.endAll()
	t.rows = nil
}

// insertAt puts row in front of row i, counting from 0.
func (t *TableOf[R]) insertAt(i int32, row R) {
	t.collect.drop()
	t.loops.inserted(i)
	t.moved()
	t.rows = slices.Insert(t.rows, int(i), row)
}

// collecting is the COLLECT index of t.
func (t *TableOf[R]) collecting() *collectIndex[R] { return &t.collect }

// lowerBound is the position of the first row of t whose key is not smaller than that of key, Lines() where there
// is none.
func (t *TableOf[R]) lowerBound(key *R, compare func(a, b *R) int) int {
	// compare is given the row where it lies: a row passed by value and then by its address would be copied to the
	// heap at every comparison
	lo, hi := 0, len(t.rows)
	for lo < hi {
		m := int(uint(lo+hi) >> 1)
		if compare(&t.rows[m], key) < 0 {
			lo = m + 1
		} else {
			hi = m
		}
	}
	return lo
}

// CopyTableOf is a copy of a table that shares nothing with it, for a new table.
func CopyTableOf[R any](t *TableOf[R]) *TableOf[R] {
	c := &TableOf[R]{rows: slices.Clone(t.rows), copy: t.copy, ends: t.ends}
	if c.copy != nil {
		for k := range c.rows {
			c.rows[k] = c.copy(c.rows[k])
		}
	}
	return c
}

// MoveTableOf is a move of src into dst, compatible tables: dst keeps its storage and takes copies of the rows of
// src, in their order. A move of a table into itself changes nothing.
func MoveTableOf[R any](dst, src *TableOf[R]) {
	if dst == src {
		return
	}
	dst.loops.replaced()
	dst.collect.drop()
	dst.moved()
	dst.endAll()
	dst.rows = append(dst.rows[:0:0], src.rows...)
	if dst.copy != nil {
		for k := range dst.rows {
			dst.rows[k] = dst.copy(dst.rows[k])
		}
	}
}

// Order compares two values of one integer kind (i, int8, b, s, utclong) by their values, or of text (string, c, n,
// d, t, x, xstring) by their code units or bytes, which the big-endian storage orders as Go orders strings: the
// components of a table key and of compared structures.
func Order[T ~int16 | ~int32 | ~int64 | ~uint8 | ~string](a, b T) int { return cmp.Compare(a, b) }

// CorrespondingRows is MOVE-CORRESPONDING src TO dst between tables of compiled code whose row types have a component
// name in common: dst cleared unless keeping, then a row per row of
// src, in its order, each initial() given the components of its source row by assign, the rows put into dst as a
// block. compare is the order of the key of a sorted dst, nil for a standard table; unique its key is unique. An
// exception of assign stops the assignment, the rows behind it stay initial, the block still goes in, and then the
// exception is raised again. A table moved into itself changes nothing.
func CorrespondingRows[R, S any](dst Tab[R], src Tab[S], keeping bool, initial func() R,
	assign func(row *R, src S), compare func(a, b *R) int, unique bool) {
	if any(dst) == any(src) {
		return
	}
	if !keeping {
		defer dst.looping().hold()()
		dst.Clear()
	}
	block := make([]R, src.Lines())
	for k := range block {
		block[k] = initial()
	}
	var failed any
	func() {
		defer func() { failed = recover() }()
		for k := range block {
			assign(&block[k], *src.row(int32(k)))
		}
	}()
	if err := dst.insertBlock(block, compare, unique); err != nil {
		panic(err)
	}
	if failed != nil {
		panic(failed)
	}
}

// MoveRows is the move of src into dst, tables of compiled code of compatible row types and another kind or key, and
// with keeping the rows of src added to those of dst: copies of the rows
// of src put into dst as a block, as CorrespondingRows puts them. A table moved into itself changes nothing.
func MoveRows[R any](dst, src Tab[R], keeping bool, compare func(a, b *R) int, unique bool) {
	if any(dst) == any(src) {
		return
	}
	block := make([]R, src.Lines())
	for k := range block {
		block[k] = dst.copyRow(*src.row(int32(k)))
	}
	if !keeping {
		defer dst.looping().hold()()
		dst.Clear()
	}
	if err := dst.insertBlock(block, compare, unique); err != nil {
		panic(err)
	}
}

// insertBlock puts rows into t as a block: a standard table (compare nil) appends them in their order; a sorted table
// puts each where its key belongs, the rows of the block in their order and in front of the rows of an equal key that
// t held. A unique key that would hold a duplicate, among the rows or with a row of t, gives ITAB_DUPLICATE_KEY, and
// nothing is inserted.
func (t *TableOf[R]) insertBlock(rows []R, compare func(a, b *R) int, unique bool) error {
	t.unlocked()
	t.collect.drop()
	if compare == nil {
		for range rows {
			t.loops.inserted(int32(len(t.rows)))
			t.moved()
		}
		t.rows = append(t.rows, rows...)
		return nil
	}
	sorted, _ := sortedBlock(rows, compare)
	if unique {
		for k := range sorted {
			if k > 0 && compare(&sorted[k-1], &sorted[k]) == 0 {
				return errDuplicateKey
			}
			if at := t.lowerBound(&sorted[k], compare); at < len(t.rows) && compare(&t.rows[at], &sorted[k]) == 0 {
				return errDuplicateKey
			}
		}
	}
	if t.loops.inner == nil && len(sorted) > mergeBlock {
		// no LOOP to tell where each row went: the block merged with the rows in one pass, each row of the block in
		// front of the rows of t with an equal key, as one by one from the last
		t.moved()
		t.rows = mergeSorted(t.rows, sorted, compare)
		return nil
	}
	// from the last: each goes in front of every row of an equal key, those of the block inserted before it included
	for k := len(sorted) - 1; k >= 0; k-- {
		at := t.lowerBound(&sorted[k], compare)
		t.loops.inserted(int32(at))
		t.moved()
		t.rows = slices.Insert(t.rows, at, sorted[k])
	}
	return nil
}

// mergeBlock is the number of rows from which a block inserted into a sorted table of rows next to each other is merged
// in one pass rather than inserted row by row.
const mergeBlock = 16

// sortedBlock is rows in the order of compare, rows of an equal key in their order, and for each of them its place in
// rows. The rows are compared where they lie, not copied for each comparison.
func sortedBlock[R any](rows []R, compare func(a, b *R) int) ([]R, []int32) {
	places := make([]int32, len(rows))
	for k := range places {
		places[k] = int32(k)
	}
	slices.SortFunc(places, func(a, b int32) int {
		if c := compare(&rows[a], &rows[b]); c != 0 {
			return c
		}
		return int(a) - int(b)
	})
	sorted := make([]R, len(rows))
	for k, p := range places {
		sorted[k] = rows[p]
	}
	return sorted, places
}

// mergeSorted is the rows of old and of block, both in the order of compare, in one order: a row of block in front of
// the rows of old with an equal key.
func mergeSorted[R any](old, block []R, compare func(a, b *R) int) []R {
	out := make([]R, 0, len(old)+len(block))
	i, j := 0, 0
	for i < len(old) && j < len(block) {
		if compare(&block[j], &old[i]) <= 0 {
			out = append(out, block[j])
			j++
		} else {
			out = append(out, old[i])
			i++
		}
	}
	out = append(out, old[i:]...)
	return append(out, block[j:]...)
}

// RefOf is a data reference or a field symbol of compiled code: a typed pointer to the place it points at, nil for
// the initial reference and an unassigned field symbol; the row the place lies in, nil outside a table; and what of
// the place a write must not change, nil where it may change all of it.
type RefOf[T any] struct {
	P    *T
	Row  interface{ In() bool }
	Lock *Lock
}

// Lock is what a write through a field symbol or a data reference must not change:
// all of the place, a literal or a constant; or the components of the primary key of
// a sorted or hashed table, as paths from the place (a-b for a component of a nested structure, "" for the place
// itself, a table_line key).
//
// Secondary is, of a table with secondary keys, the components of each of them in the same form, which a write must not
// change while a LOOP by the key runs, and which the write tells the index of (typed_key.go).
type Lock struct {
	All       bool
	Keys      []string
	Secondary [][]string
}

// Constant is the lock of a literal and of a constant.
var Constant = &Lock{All: true}

// blocks reports whether a write into path ("" for the place itself) changes what l locks: a key component, a
// component of one or a structure holding one.
func (l *Lock) blocks(path string) bool {
	return l.All || overlap(l.Keys, path)
}

// overlap reports whether path is one of the components keys, a component of one or a structure holding one.
func overlap(keys []string, path string) bool {
	for _, key := range keys {
		if key == "" || path == "" || key == path || strings.HasPrefix(key, path+"-") || strings.HasPrefix(path, key+"-") {
			return true
		}
	}
	return false
}

// sub is the lock of the component at path of a place locked by l: nil where no key lies in it.
func (l *Lock) sub(path string) *Lock {
	if l == nil || l.All {
		return l
	}
	var keys []string
	for _, key := range l.Keys {
		switch {
		case key == "" || key == path || strings.HasPrefix(path, key+"-"):
			return Constant
		case strings.HasPrefix(key, path+"-"):
			keys = append(keys, key[len(path)+1:])
		}
	}
	var secondary [][]string
	for i, paths := range l.Secondary {
		for _, key := range paths {
			switch {
			case key == "" || key == path || strings.HasPrefix(path, key+"-"):
				key = ""
			case strings.HasPrefix(key, path+"-"):
				key = key[len(path)+1:]
			default:
				continue
			}
			if secondary == nil {
				secondary = make([][]string, len(l.Secondary))
			}
			secondary[i] = append(secondary[i], key)
		}
	}
	if keys == nil && secondary == nil {
		return nil
	}
	return &Lock{Keys: keys, Secondary: secondary}
}

// group is the lock of a group of a place locked by l: names are pairs, the name of a component in the group and its
// path in the place. A key on a component the group spans is the key on that component by its name in the group;
// nil where no key lies in the group.
func (l *Lock) group(names []string) *Lock {
	if l == nil || l.All {
		return l
	}
	// the keys in the group that a key of the place is: the components it is or holds, a component holding it
	rename := func(key string) []string {
		var owns []string
		for i := 0; i+1 < len(names); i += 2 {
			own, path := names[i], names[i+1]
			switch {
			case key == path || strings.HasPrefix(path, key+"-"):
				owns = append(owns, own)
			case strings.HasPrefix(key, path+"-"):
				owns = append(owns, own+key[len(path):])
			}
		}
		return owns
	}
	var keys []string
	for _, key := range l.Keys {
		if key == "" {
			return Constant
		}
		keys = append(keys, rename(key)...)
	}
	var secondary [][]string
	for i, paths := range l.Secondary {
		for _, key := range paths {
			owns := []string{""}
			if key != "" {
				owns = rename(key)
			}
			if len(owns) == 0 {
				continue
			}
			if secondary == nil {
				secondary = make([][]string, len(l.Secondary))
			}
			secondary[i] = append(secondary[i], owns...)
		}
	}
	if keys == nil && secondary == nil {
		return nil
	}
	return &Lock{Keys: keys, Secondary: secondary}
}

// write is the check of a write at path into a place under l in row, nil outside a table: what l locks must not
// change, and the secondary keys the write reaches are told of it.
func (l *Lock) write(row interface{ In() bool }, path string) {
	if l.blocks(path) {
		panic(errReadOnly)
	}
	if l.Secondary != nil {
		if k, ok := row.(keyedPlace); ok {
			k.write(l.Secondary, path)
		}
	}
}

// Bound reports whether r points at a data object: IS BOUND of a reference, IS ASSIGNED of a field symbol. A
// reference into a row that was deleted is not bound.
func (r RefOf[T]) Bound() bool { return r.P != nil && (r.Row == nil || r.Row.In()) }

// IsInitial reports whether r is the initial reference, also one whose row was deleted.
func (r RefOf[T]) IsInitial() bool { return r.P == nil }

// R is the place of the field symbol r read: GETWA_NOT_ASSIGNED where it is not assigned, also where its row is
// deleted.
func (r RefOf[T]) R() *T {
	if r.P == nil || r.Row != nil && !r.Row.In() {
		panic(errFieldSymbolNotAssigned)
	}
	return r.P
}

// W is the place of the field symbol r written at path, the component written ("" for the whole data object): as R,
// and MOVE_TO_LIT_NOTALLOWED_NODATA where the write changes a literal, a constant or the primary key of a sorted or
// hashed table.
func (r RefOf[T]) W(path string) *T {
	p := r.R()
	if r.Lock != nil {
		r.Lock.write(r.Row, path)
	}
	return p
}

// D is the place of the data reference r dereferenced and read, dref->*: DATREF_NOT_ASSIGNED for the initial
// reference, SYSTEM_DATA_ALREADY_FREE for one whose row is deleted.
func (r RefOf[T]) D() *T {
	if r.P == nil {
		panic(errNullReference)
	}
	if r.Row != nil && !r.Row.In() {
		panic(errReferenceFreed)
	}
	return r.P
}

// DW is the place of the data reference r dereferenced and written at path, as D and with the check of W.
func (r RefOf[T]) DW(path string) *T {
	p := r.D()
	if r.Lock != nil {
		r.Lock.write(r.Row, path)
	}
	return p
}

// SameRef is a = b of data references: both initial, or both pointing at
// the same place with the same Go type. A reference to a deleted row cannot be compared: SYSTEM_DATA_ALREADY_FREE.
func SameRef[A, B any](a RefOf[A], b RefOf[B]) bool {
	if a.P != nil && !a.Bound() || b.P != nil && !b.Bound() {
		panic(errReferenceFreed)
	}
	if a.P == nil || b.P == nil {
		return a.P == nil && b.P == nil
	}
	return unsafe.Pointer(a.P) == unsafe.Pointer(b.P) && reflect.TypeFor[A]() == reflect.TypeFor[B]()
}

// Place is the place a data reference points at, as the key of a hashed table: two references of one type are equal
// exactly where their places are. A Go heap object does not move.
type Place = unsafe.Pointer

// RefKey is the place of the reference r, nil for the initial reference.
func RefKey[T any](r RefOf[T]) Place { return Place(r.P) }

// CompareRef is the comparison of two data references inside a structure, a table or a key: 0 where SameRef holds,
// else +1. References have no order, so only = and <> read it.
func CompareRef[A, B any](a RefOf[A], b RefOf[B]) int {
	if SameRef(a, b) {
		return 0
	}
	return 1
}

// Checked is r, a field symbol that is assigned, for ASSIGN <r> TO <fs>: GETWA_NOT_ASSIGNED where it is not.
func (r RefOf[T]) Checked() RefOf[T] {
	r.R()
	return r
}

// Pointee is r, a data reference that points at a data object, for its data object dref->* as the place of a field
// symbol or a reference: as D where it does not.
func (r RefOf[T]) Pointee() RefOf[T] {
	r.D()
	return r
}

// refAt is a reference to row i of t, counting from 0: a pointer into the rows, which the compiler takes only where
// no change of the table moves the rows while it is used.
func (t *TableOf[R]) refAt(i int32) RefOf[R] {
	// a write through the reference may change the key of the row
	t.collect.drop()
	return t.pointer(&t.rows[i])
}

func (t *TableOf[R]) refOf(p *R) RefOf[R] {
	t.collect.drop()
	return t.pointer(p)
}

// pointer is a reference to the row at p, which in the cells checks that t did not move its rows (checkPointers).
func (t *TableOf[R]) pointer(p *R) RefOf[R] {
	if checkPointers {
		return RefOf[R]{P: p, Row: rowsRow{&t.changes, t.changes}}
	}
	return RefOf[R]{P: p}
}

// RefRow is LOOP AT t ASSIGNING: a field symbol or a reference to row i of t (1 to Lines()), which a write must not
// change where lock locks it (the key of a sorted or hashed table, nil for none).
func RefRow[R any](t Tab[R], i int32, lock *Lock) RefOf[R] {
	r := t.refAt(i - 1)
	r.Lock = lock
	return r
}

// RefFound is READ TABLE t … ASSIGNING: a field symbol or a reference to the row found, row, under lock as for RefRow.
func RefFound[R any](t Tab[R], row *R, lock *Lock) RefOf[R] {
	r := t.refOf(row)
	r.Lock = lock
	return r
}

// RowLock is the lock of the rows of the table at path of what r points at: lock, that of the type of the table, or that of
// a constant where a write must not change the table. r may point at nothing, which its use as the table tells.
func (r RefOf[T]) RowLock(path string, lock *Lock) *Lock {
	if r.Lock == nil {
		return lock
	}
	return r.Lock.rows(path, lock)
}

func (l *Lock) rows(path string, lock *Lock) *Lock {
	if in := l.sub(path); in != nil && in.All {
		return Constant
	}
	return lock
}

// Retype is r as a field symbol of the compatible structured type U, which has the same Go fields in the same order.
func Retype[U, T any](r RefOf[T]) RefOf[U] {
	return RefOf[U]{P: (*U)(unsafe.Pointer(r.P)), Row: r.Row, Lock: r.Lock}
}

// Literal points at a copy of v, a literal or a constant, which a write must not change.
func Literal[T any](v T) RefOf[T] { return RefOf[T]{P: &v, Lock: Constant} }

// Into points at p, the component at path of what r points at, in the same row and under its lock.
func Into[T, U any](r RefOf[T], p *U, path string) RefOf[U] {
	return RefOf[U]{P: p, Row: r.Row, Lock: r.Lock.sub(path)}
}

// IntoGroup points at p, a group of what r points at (View), in the same row and under the part of its lock that
// lies in the group. names are pairs: the name of a component in the group, then the path of the component it is in
// what r points at.
func IntoGroup[T, U any](r RefOf[T], p *U, names ...string) RefOf[U] {
	return RefOf[U]{P: p, Row: r.Row, Lock: r.Lock.group(names)}
}

// Cast is the place p of a structure as one of the compatible structured type U, which has the same Go fields in the
// same order (ASSIGN of a structure to a field symbol of another type declared the same way).
func Cast[U, T any](p *T) *U { return (*U)(unsafe.Pointer(p)) }

// View is the group (INCLUDE ... AS name) of structured type U whose first component is p: a structure of type U in
// place of the components the group spans. The structure the group lies in and U have their Go fields in 8-byte
// slots, so the components lie as the fields of U, and U ends before the
// component behind the group starts.
func View[U, T any](p *T) *U { return (*U)(unsafe.Pointer(p)) }

// typedTable is a *TableOf of any row type, for the check and Generic.
type typedTable interface {
	values() []any
	check() error
}

func (t *TableOf[R]) values() []any {
	values := make([]any, len(t.rows))
	for i, r := range t.rows {
		values[i] = r
	}
	return values
}

// check reports a COLLECT index that does not match the rows; the values of the rows are checked on their generic
// form.
func (t *TableOf[R]) check() error { return checkCollect(t) }

// CheckTyped reports a table of compiled code whose rows break an invariant of its storage, and storage that two of
// the values share: a table reached twice. The values of the rows are checked by CheckValue on their generic form.
func CheckTyped(values ...any) error {
	seen := map[typedTable]bool{}
	var walk func(v reflect.Value) error
	walk = func(v reflect.Value) error {
		switch v.Kind() {
		case reflect.Struct:
			for i := range v.NumField() {
				if err := walk(v.Field(i)); err != nil {
					return err
				}
			}
		case reflect.Pointer:
			if v.IsNil() || !v.CanInterface() {
				return nil
			}
			t, ok := v.Interface().(typedTable)
			if !ok {
				return nil
			}
			if seen[t] {
				return fmt.Errorf("a table reached twice")
			}
			seen[t] = true
			if err := t.check(); err != nil {
				return err
			}
			for _, r := range t.values() {
				if err := walk(reflect.ValueOf(r)); err != nil {
					return err
				}
			}
		}
		return nil
	}
	for _, v := range values {
		if err := walk(reflect.ValueOf(v)); err != nil {
			return err
		}
	}
	return nil
}

// Generic is the value of the generic path for a value v of type t of compiled code: a Go struct of a structured type
// as a Struct, a *TableOf as a *Table, each component and row turned the same way; an elementary value as it is. The
// components of the Go struct are its fields in their order. Only the runner of the cells calls it, to check and write
// the data objects of a cell.
func Generic(t Type, v any) any {
	switch t.Kind {
	case KindStruct:
		if s, ok := v.(Struct); ok {
			return s
		}
		return genericValue(t, reflect.ValueOf(v))
	case KindTable:
		if tab, ok := v.(*Table); ok {
			return tab
		}
		return genericValue(t, reflect.ValueOf(v))
	case KindRef:
		if r, ok := v.(DataRef); ok {
			return r
		}
		return genericValue(t, reflect.ValueOf(v))
	}
	return v
}

func genericValue(t Type, v reflect.Value) any {
	switch t.Kind {
	case KindStruct:
		// the blank fields that lay a structure out in 8-byte slots are no components
		var fields []reflect.Value
		if v.Kind() == reflect.Struct {
			for i := range v.NumField() {
				if v.Type().Field(i).Name != "_" {
					fields = append(fields, v.Field(i))
				}
			}
		}
		if v.Kind() != reflect.Struct || len(fields) != len(t.Struct.Components) {
			panic(fmt.Sprintf("abap: a Go value of type %v for %v", v.Type(), t))
		}
		s := make(Struct, len(t.Struct.Components))
		for i, c := range t.Struct.Components {
			s[i] = genericValue(c.Type, fields[i])
		}
		return s
	case KindTable:
		if v.Kind() != reflect.Pointer || v.IsNil() {
			panic(fmt.Sprintf("abap: a Go value of type %v for %v", v.Type(), t))
		}
		typed, ok := v.Interface().(typedTable)
		if !ok {
			panic(fmt.Sprintf("abap: a Go value of type %v for %v", v.Type(), t))
		}
		tab := NewTable(t)
		for i, r := range typed.values() {
			tab.insertRow(i, genericValue(t.Table.Row, reflect.ValueOf(r)))
		}
		if keyed, ok := typed.(interface{ pending() []int }); ok {
			for _, i := range keyed.pending() {
				tab.markStale(i)
			}
		}
		return tab
	case KindRef:
		// a RefOf: what it points at as a value of its own place, in a deleted row where it is not bound
		if t.Class != "" {
			return genericObject(v)
		}
		p := v.FieldByName("P")
		if p.IsNil() {
			return DataRef{}
		}
		lock, _ := v.FieldByName("Lock").Interface().(*Lock)
		constant := lock != nil && lock.All
		if row, _ := v.FieldByName("Row").Interface().(interface{ In() bool }); row != nil && !row.In() {
			// the place of a deleted row holds nothing to read: a row of its own that is not bound either
			gone := &Row{Value: Initial(*t.Ref)}
			return DataRef{place: &gone.Value, row: gone, path: []int{}, constant: constant}
		}
		value := genericValue(*t.Ref, p.Elem())
		return DataRef{place: &value, constant: constant}
	}
	return v.Interface()
}
