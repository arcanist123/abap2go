package abap

// Typed structures, tables and references of compiled code (docs/aot_for_abap.md, "Typed structures in compiled
// code"; docs/spec/storage.md). The compiler generates a Go struct for each structured type, one field per component
// in its native representation, and holds a table of a row type as a *TableOf of that Go type. The generic path keeps
// Struct, *Table and DataRef; the two agree cell by cell, and Generic turns a typed value into the generic one where
// the runtime's generic operations need it.
//
// A row of a TableOf is a RowOf cell that stays where it is for as long as the row is in the table, as a Row of the
// generic path does, so that a field symbol or a reference (RefOf) to the row or to a component of it stays on it. A
// move into a table writes into it (MoveTableOf), so a reference to the table stays on it too.

import (
	"cmp"
	"fmt"
	"reflect"
	"slices"
)

// RowOf is a row of a table of compiled code: its value, which the table statements write into; its insertion
// number; and the table it is a row of, nil once it is deleted.
type RowOf[R any] struct {
	Value  R
	number int64
	table  *TableOf[R]
}

// In reports whether the row is still a row of a table.
func (r *RowOf[R]) In() bool { return r.table != nil }

// TableOf is the value of an internal table in compiled code: its rows in the order of the table, the index of a row
// counting from 1 in this order; the rows not handed out yet of the block they are allocated in; and the insertion
// number the next row gets. A table without rows is its zero value.
type TableOf[R any] struct {
	rows  []*RowOf[R]
	spare []RowOf[R]
	next  int64
}

// rowBlock is the most rows allocated together.
const rowBlock = 64

// newRow is a new row of t holding v. Rows are allocated in blocks, so that a table of many rows does not allocate
// once per row; a block lives as long as one of its rows is reached.
func (t *TableOf[R]) newRow(v R) *RowOf[R] {
	if len(t.spare) == 0 {
		t.spare = make([]RowOf[R], min(max(len(t.rows), 4), rowBlock))
	}
	r := &t.spare[0]
	t.spare = t.spare[1:]
	r.Value, r.number, r.table = v, t.next, t
	t.next++
	return r
}

// insertRow puts a new row holding v at position at (0 to Lines()).
func (t *TableOf[R]) insertRow(at int, v R) *RowOf[R] {
	r := t.newRow(v)
	t.rows = slices.Insert(t.rows, at, r)
	return r
}

// removeRow takes row at (0 to Lines()-1) out of the table.
func (t *TableOf[R]) removeRow(at int) {
	t.rows[at].table = nil
	t.rows = slices.Delete(t.rows, at, at+1)
}

// Lines is lines( t ): the number of rows.
func (t *TableOf[R]) Lines() int32 { return int32(len(t.rows)) }

// At is row i of t (1 to Lines()), as a Go value, for the work area of a LOOP.
func (t *TableOf[R]) At(i int) R { return t.rows[i-1].Value }

// Row is the row cell i of t (1 to Lines()), for a field symbol or a reference to the row.
func (t *TableOf[R]) Row(i int) *RowOf[R] { return t.rows[i-1] }

// Append is APPEND row TO t, for a standard table: row as the last row.
func (t *TableOf[R]) Append(row R) { t.insertRow(len(t.rows), row) }

// Insert is INSERT row INTO TABLE t, for a sorted table whose key compare orders: row where its key belongs, in front
// of the rows with the same key. With a unique key and a row of the same key in t nothing is inserted. It returns
// sy-subrc: 4 where nothing was inserted, 0 otherwise.
func (t *TableOf[R]) Insert(row R, unique bool, compare func(a, b *R) int) int32 {
	at := t.lowerBound(&row, compare)
	if unique && at < len(t.rows) && compare(&t.rows[at].Value, &row) == 0 {
		return 4
	}
	t.insertRow(at, row)
	return 0
}

// ReadIndex is READ TABLE t INDEX n: row n and sy-subrc 0, or the zero row and 4 where there is no row n.
func (t *TableOf[R]) ReadIndex(n int32) (R, int32) {
	if n < 1 || int64(n) > int64(len(t.rows)) {
		var none R
		return none, 4
	}
	return t.rows[n-1].Value, 0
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
	case compare(&t.rows[at].Value, key) != 0:
		return none, 4
	}
	return t.rows[at].Value, 0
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
	t.rows[n-1].Value = row
	return 0, nil
}

// Delete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *TableOf[R]) Delete(n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.rows)) {
		return 4, nil
	}
	t.removeRow(int(n - 1))
	return 0, nil
}

// Clear is CLEAR and FREE of a table: every row deleted, the table kept.
func (t *TableOf[R]) Clear() {
	for _, r := range t.rows {
		r.table = nil
	}
	t.rows, t.spare = nil, nil
}

// lowerBound is the position of the first row of t whose key is not smaller than that of key, Lines() where there
// is none.
func (t *TableOf[R]) lowerBound(key *R, compare func(a, b *R) int) int {
	at, _ := slices.BinarySearchFunc(t.rows, key, func(r *RowOf[R], k *R) int { return compare(&r.Value, k) })
	return at
}

// CopyTableOf is a copy of a table that shares nothing with it, for a new table: the rows of t in their order,
// numbered in that order.
func CopyTableOf[R any](t *TableOf[R]) *TableOf[R] {
	c := &TableOf[R]{}
	c.copyRows(t)
	return c
}

// copyRows appends copies of the rows of src, in one block.
func (t *TableOf[R]) copyRows(src *TableOf[R]) {
	if len(src.rows) == 0 {
		return
	}
	block := make([]RowOf[R], len(src.rows))
	for i, r := range src.rows {
		block[i] = RowOf[R]{Value: r.Value, number: t.next, table: t}
		t.next++
		t.rows = append(t.rows, &block[i])
	}
}

// MoveTableOf is a move of src into dst, compatible tables: dst keeps its storage and takes copies of the rows of
// src, in their order; its rows before are deleted. A move of a table into itself changes nothing.
func MoveTableOf[R any](dst, src *TableOf[R]) {
	if dst == src {
		return
	}
	dst.Clear()
	dst.copyRows(src)
}

// Order compares two key components of a table key: an i by its value, text (string, and c) by its UTF-16 code
// units, which the big-endian storage orders as Go orders strings.
func Order[T int32 | string](a, b T) int { return cmp.Compare(a, b) }

// SplitIntoRows is SplitIntoTable for a table of string of compiled code.
func SplitIntoRows(s, sep string, t *TableOf[string]) int32 {
	t.Clear()
	for _, segment := range splitSegments(s, sep, nil) {
		t.Append(segment)
	}
	return 0
}

// ConcatLines is ConcatLinesOf for a table of string of compiled code.
func ConcatLines(t *TableOf[string], sep string) string {
	parts := make([]string, len(t.rows))
	for i, r := range t.rows {
		parts[i] = r.Value
	}
	return Concatenate(parts, sep)
}

// RefOf is a data reference or a field symbol of compiled code: a typed pointer to the place it points at, nil for
// the initial reference and an unassigned field symbol, and the row cell the place lies in, nil outside a table.
type RefOf[T any] struct {
	P   *T
	Row interface{ In() bool }
}

// Bound reports whether r points at a data object: IS BOUND of a reference, IS ASSIGNED of a field symbol. A
// reference into a row that was deleted is not bound.
func (r RefOf[T]) Bound() bool { return r.P != nil && (r.Row == nil || r.Row.In()) }

// IsInitial reports whether r is the initial reference, also one whose row was deleted.
func (r RefOf[T]) IsInitial() bool { return r.P == nil }

// typedTable is a *TableOf of any row type, for the check and Generic.
type typedTable interface {
	values() []any
	check() error
}

func (t *TableOf[R]) values() []any {
	values := make([]any, len(t.rows))
	for i, r := range t.rows {
		values[i] = r.Value
	}
	return values
}

// check: each row a row cell of this table, none twice, its insertion number below next and no other row's.
func (t *TableOf[R]) check() error {
	numbers := map[int64]bool{}
	for i, r := range t.rows {
		if r == nil || r.table != t {
			return fmt.Errorf("row %d: not a row of this table", i+1)
		}
		if r.number < 0 || r.number >= t.next || numbers[r.number] {
			return fmt.Errorf("row %d: insertion number %d twice or not below %d", i+1, r.number, t.next)
		}
		numbers[r.number] = true
	}
	return nil
}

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
	}
	return v
}

func genericValue(t Type, v reflect.Value) any {
	switch t.Kind {
	case KindStruct:
		if v.Kind() != reflect.Struct || v.NumField() != len(t.Struct.Components) {
			panic(fmt.Sprintf("abap: a Go value of type %v for %v", v.Type(), t))
		}
		s := make(Struct, len(t.Struct.Components))
		for i, c := range t.Struct.Components {
			s[i] = genericValue(c.Type, v.Field(i))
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
		return tab
	}
	return v.Interface()
}
