package abap

// Internal tables on the generic path (docs/spec/storage.md, "Internal tables"). A table type is its kind (standard,
// sorted or hashed), its row type, its primary key and its secondary keys; a value of it is a *Table, which holds its
// rows as Row cells in the order of the table, a hash index for a hashed table and an index per secondary key. A
// row is one Row for as long as it is in the table, so that a field symbol or a reference to it stays on it; the
// table statements write into a row's value and move Row pointers, they never put a new Row in a row's place.
//
// No two data objects share a table: a move copies it (CopyTable, MoveTable), and so do reading a row out of it and
// putting a row into it (copyValue). Compiled code holds its tables as TableOf (typed.go).

import (
	byteorder "encoding/binary"
	"fmt"
	"slices"
	"strings"
)

// TableKind is the kind of an internal table.
type TableKind uint8

const (
	KindStandard TableKind = iota + 1
	KindSorted
	KindHashed
)

var tableKindNames = map[TableKind]string{KindStandard: "standard", KindSorted: "sorted", KindHashed: "hashed"}

func (k TableKind) String() string {
	if n, ok := tableKindNames[k]; ok {
		return n
	}
	return fmt.Sprintf("TableKind(%d)", uint8(k))
}

// KeyAccess is how a table key is accessed: not at all (the primary key of a standard table), sorted or hashed.
type KeyAccess uint8

const (
	AccessNone KeyAccess = iota
	AccessSorted
	AccessHashed
)

// PrimaryKeyName is the name of the primary key.
const PrimaryKeyName = "primary_key"

// maxSecondaryKeys is the most secondary keys a table type has.
const maxSecondaryKeys = 15

// Key is a table key: its name (PrimaryKeyName for the primary key) and its alias, if any; its access; whether it is unique; and its components in the order of the key definition, each a path of component
// positions from the row (s-a-b is the position of a in the row and of b in a). table_line is the one component with
// the empty path; the empty key has no component.
type Key struct {
	Name       string
	Alias      string
	Access     KeyAccess
	Unique     bool
	Components [][]int
}

// TableType is the type of an internal table: its kind, its row type, its primary key, its secondary keys in the
// order of their declaration, and the INITIAL SIZE, 0 without it, which has no effect on the rows.
type TableType struct {
	Kind        TableKind
	Row         Type
	Primary     Key
	Secondary   []Key
	InitialSize int
}

// Row is a row of a table: its value, a value of the row type that the table statements write into; its insertion
// number, which orders the rows by the time they came into the table; and the table it is a row of, nil once it is
// deleted.
type Row struct {
	Value  any
	number int64
	table  *Table
}

// In reports whether the row is still a row of a table.
func (r *Row) In() bool { return r.table != nil }

// Table is the value of an internal table: its rows in the order of the table, the primary index of a standard or a
// sorted table, the order of a hashed table; for a hashed table the map from the encoded key of each row to the row;
// an index per secondary key of its type; the insertion number the next row gets; and the LOOPs running over it.
type Table struct {
	typ       *TableType
	rows      []*Row
	hash      map[string]*Row
	secondary []*secondaryIndex
	next      int64
	loops     []*Loop
	// converted: the result of a conversion (convertTable), which nothing but the move it was made for reads. The move
	// takes the insertion numbers over, so that both are one block.
	converted bool
}

// secondaryIndex is the index of a secondary key: for a sorted key the rows in the order of the key, rows of an equal
// key the last inserted first; for a hashed key the map from the encoded key to the row (the insertion numbers give
// the order of its rows). A stale index is brought up to date when the key is next used.
type secondaryIndex struct {
	sorted []*Row
	hash   map[string]*Row
	stale  bool
}

// Loop is a LOOP running over a table: the position of its current row in the order of the table, from 1, 0 before
// the first; the number of passes so far; whether it holds the current row itself (ASSIGNING, REFERENCE INTO), so
// that replacing the whole table ends the program; the key in whose order it runs, 0 for the primary one, so that
// Current is a position in the order of that key; and what TableLoop gave it to select the rows.
type Loop struct {
	Current  int
	Passes   int
	HoldsRow bool
	table    *Table
	key      int
	step     int
	from     int
	hasFrom  bool
	where    Where
	started  bool
	level    *loopLevel // the control level the loop is in, nil for none
	grouped  bool       // its rows are read and the body runs for their groups (Grouping.Groups)
}

// StandardTable is STANDARD TABLE OF row WITH EMPTY KEY.
func StandardTable(row Type) Type {
	return TableTypeOf(&TableType{Kind: KindStandard, Row: row, Primary: Key{Name: PrimaryKeyName}})
}

// StandardTableKey is STANDARD TABLE OF row WITH NON-UNIQUE KEY and the components named by key, as SortedTable
// names them; DEFAULT KEY resolved to its components.
func StandardTableKey(row Type, key ...string) Type {
	return TableTypeOf(&TableType{Kind: KindStandard, Row: row, Primary: Key{
		Name: PrimaryKeyName, Components: KeyPaths(row, key...)}})
}

// SortedTable is SORTED TABLE OF row WITH [NON-]UNIQUE KEY and the components named by key, in that order: a
// component of the row, a-b for a component of a nested structure, or table_line.
func SortedTable(row Type, unique bool, key ...string) Type {
	return TableTypeOf(&TableType{Kind: KindSorted, Row: row, Primary: Key{
		Name: PrimaryKeyName, Access: AccessSorted, Unique: unique, Components: KeyPaths(row, key...)}})
}

// HashedTable is HASHED TABLE OF row WITH UNIQUE KEY and the components named by key, as SortedTable names them.
func HashedTable(row Type, key ...string) Type {
	return TableTypeOf(&TableType{Kind: KindHashed, Row: row, Primary: Key{
		Name: PrimaryKeyName, Access: AccessHashed, Unique: true, Components: KeyPaths(row, key...)}})
}

// TableTypeOf is the type of a table of the table type tt.
func TableTypeOf(tt *TableType) Type { return Type{Kind: KindTable, Table: tt} }

// SecondaryKey is WITH [UNIQUE | NON-UNIQUE] SORTED | HASHED KEY name COMPONENTS and the components of row named
// by key.
func SecondaryKey(row Type, name string, access KeyAccess, unique bool, key ...string) Key {
	return Key{Name: name, Access: access, Unique: unique, Components: KeyPaths(row, key...)}
}

// KeyPaths is the paths of the components of row named by names: table_line, a component, or a-b for a component of
// a nested structure.
func KeyPaths(row Type, names ...string) [][]int {
	paths := make([][]int, 0, len(names))
	for _, name := range names {
		if name == "table_line" {
			paths = append(paths, []int{})
			continue
		}
		var path []int
		t := row
		for part := range strings.SplitSeq(name, "-") {
			at := -1
			if t.Kind == KindStruct {
				at = t.Struct.component(part)
			}
			if at < 0 {
				panic(fmt.Sprintf("abap: no key component %s in %v", name, row))
			}
			path = append(path, at)
			t = t.Struct.Components[at].Type
		}
		paths = append(paths, path)
	}
	return paths
}

// DefaultKey is the components of the standard key of a table of row (abenitab_standard_key): of a structured row
// every elementary component of type c, n, d, t, string, x or xstring at any depth of its nested structures, in their
// order; table_line for an elementary row and a reference; none for a row of a table type.
func DefaultKey(row Type) [][]int {
	switch row.Kind {
	case KindTable:
		return [][]int{}
	case KindStruct:
		keys := [][]int{}
		var walk func(t Type, path []int)
		walk = func(t Type, path []int) {
			for i, c := range t.Struct.Components {
				p := append(slices.Clone(path), i)
				switch c.Type.Kind {
				case KindStruct:
					walk(c.Type, p)
				case KindC, KindN, KindD, KindT, KindString, KindX, KindXString:
					keys = append(keys, p)
				}
			}
		}
		walk(row, nil)
		return keys
	}
	return [][]int{{}}
}

// NewTable is a table of type t without rows.
func NewTable(t Type) *Table {
	tab := &Table{typ: t.Table}
	tab.reset()
	return tab
}

// reset makes the indexes those of a table without rows.
func (t *Table) reset() {
	t.rows, t.hash, t.secondary = nil, nil, nil
	if t.typ == nil {
		return
	}
	if t.typ.Kind == KindHashed {
		t.hash = map[string]*Row{}
	}
	for _, k := range t.typ.Secondary {
		ix := &secondaryIndex{}
		if k.Access == AccessHashed {
			ix.hash = map[string]*Row{}
		}
		t.secondary = append(t.secondary, ix)
	}
}

// Len is the number of rows.
func (t *Table) Len() int { return len(t.rows) }

// RowAt is row i of the table (1 to Len()), in the order of the table.
func (t *Table) RowAt(i int) *Row { return t.rows[i-1] }

// Values is the values of the rows, in the order of the table.
func (t *Table) Values() []any {
	values := make([]any, len(t.rows))
	for i, r := range t.rows {
		values[i] = r.Value
	}
	return values
}

// insertRow puts a new row holding v, which the table then owns, at position at (0 to Len()) of the order of the
// table, and keeps every index in step: the hash index of a hashed table and each unique secondary key directly, a
// non-unique secondary key marked stale. Positions of LOOPs at or behind it, in the order each runs in, move on by one.
// The caller has made sure that no unique key gets a duplicate.
func (t *Table) insertRow(at int, v any) *Row {
	r := &Row{Value: v, number: t.next, table: t}
	t.next++
	t.rows = slices.Insert(t.rows, at, r)
	if t.hash != nil {
		t.hash[encodeKey(t.typ.Row, t.typ.Primary, v)] = r
	}
	for i, ix := range t.secondary {
		k := t.typ.Secondary[i]
		switch {
		case ix.stale:
		case !k.Unique:
			ix.stale, ix.sorted, ix.hash = true, nil, nil
		case ix.hash != nil:
			ix.hash[encodeKey(t.typ.Row, k, v)] = r
		default:
			ix.sorted = slices.Insert(ix.sorted, secondaryPosition(t.typ.Row, k, ix.sorted, r), r)
		}
	}
	for _, l := range t.loops {
		place := at
		if l.key != 0 {
			place = slices.Index(t.keyRows(l.key), r)
		}
		if place < l.Current {
			l.Current++
		}
	}
	return r
}

// removeRow takes row at (0 to Len()-1) of the order of the table out of the table and every index, as insertRow
// puts one in. Positions of LOOPs behind it move back by one, and so does the position of a forward LOOP at it, whose
// next row is then the one behind it; a backward LOOP at it keeps its position, so that the next row it reads is the
// one in front.
func (t *Table) removeRow(at int) {
	r := t.rows[at]
	// where the row is in the order each LOOP runs in, as long as the indexes hold it
	places := make([]int, len(t.loops))
	for i, l := range t.loops {
		places[i] = at
		if l.key != 0 {
			places[i] = slices.Index(t.keyRows(l.key), r)
		}
	}
	t.rows = slices.Delete(t.rows, at, at+1)
	r.table = nil
	if t.hash != nil {
		delete(t.hash, encodeKey(t.typ.Row, t.typ.Primary, r.Value))
	}
	for i, ix := range t.secondary {
		k := t.typ.Secondary[i]
		switch {
		case ix.stale:
		case !k.Unique:
			ix.stale, ix.sorted, ix.hash = true, nil, nil
		case ix.hash != nil:
			delete(ix.hash, encodeKey(t.typ.Row, k, r.Value))
		default:
			ix.sorted = slices.DeleteFunc(ix.sorted, func(x *Row) bool { return x == r })
		}
	}
	for i, l := range t.loops {
		if places[i] < l.Current-1 || places[i] == l.Current-1 && l.step >= 0 {
			l.Current--
		}
	}
}

// removeAll takes every row out of the table, as CLEAR, FREE and a move into the table do.
func (t *Table) removeAll() {
	for _, r := range t.rows {
		r.table = nil
	}
	t.reset()
}

// SecondaryIndex is the rows of secondary key i (from 0) in the order of the key, the index brought up to date first
// where it is stale (the lazy update of abenitab_key_secondary_update). A hashed key gives its rows in the order they
// were inserted.
func (t *Table) SecondaryIndex(i int) []*Row {
	ix, k := t.secondary[i], t.typ.Secondary[i]
	if ix.stale {
		ix.stale = false
		if k.Access == AccessHashed {
			ix.hash = map[string]*Row{}
			for _, r := range t.rows {
				ix.hash[encodeKey(t.typ.Row, k, r.Value)] = r
			}
		} else {
			ix.sorted = slices.Clone(t.rows)
			slices.SortStableFunc(ix.sorted, func(a, b *Row) int { return compareSecondary(t.typ.Row, k, a, b) })
		}
	}
	if k.Access == AccessHashed {
		rows := slices.Collect(func(yield func(*Row) bool) {
			for _, r := range ix.hash {
				if !yield(r) {
					return
				}
			}
		})
		slices.SortFunc(rows, func(a, b *Row) int { return int(a.number - b.number) })
		return rows
	}
	return ix.sorted
}

// secondaryPosition is where row r goes into the sorted secondary index rows of key k: behind the rows of a smaller
// key, in front of those of an equal key inserted before it.
func secondaryPosition(row Type, k Key, rows []*Row, r *Row) int {
	at, _ := slices.BinarySearchFunc(rows, r, func(x, y *Row) int { return compareSecondary(row, k, x, y) })
	return at
}

// compareSecondary is the order of a sorted secondary index: by the key, then the last inserted first.
func compareSecondary(row Type, k Key, a, b *Row) int {
	if c := compareRows(row, k, a.Value, b.Value); c != 0 {
		return c
	}
	return -int(a.number - b.number)
}

// StartLoop registers a LOOP over the table, before its first row.
func (t *Table) StartLoop() *Loop {
	l := &Loop{table: t}
	t.loops = append(t.loops, l)
	return l
}

// End removes the LOOP from its table, as it ends, also by EXIT, RETURN or an exception.
func (l *Loop) End() {
	l.table.loops = slices.DeleteFunc(l.table.loops, func(x *Loop) bool { return x == l })
}

// CopyTable is a copy of a table that shares nothing with it, for a move between compatible tables: the rows in the
// order of the source, numbered in that order.
func CopyTable(v *Table) *Table {
	c := &Table{typ: v.typ}
	c.reset()
	for _, r := range v.rows {
		c.insertRow(len(c.rows), copyValue(r.Value))
	}
	return c
}

// errTableFreeInLoop ends the program where a table is replaced as a whole while a LOOP that holds its current row
// (ASSIGNING, REFERENCE INTO), one by a secondary key, or one whose groups keep their members, runs over it. Another
// LOOP … INTO or TRANSPORTING NO FIELDS goes on from the position of its current row in the rows the table holds then.
var errTableFreeInLoop = &RuntimeError{Name: "TABLE_FREE_IN_LOOP", Text: "a table was replaced inside a LOOP over it"}

// freeInLoop is the runtime error of replacing t as a whole, nil where no LOOP over it holds its current row, runs by a
// secondary key or keeps the members of its groups.
func (t *Table) freeInLoop() error {
	for _, l := range t.loops {
		if l.HoldsRow || l.key != 0 || l.grouped {
			return errTableFreeInLoop
		}
	}
	return nil
}

// MoveTable is a move of src into dst, compatible tables: dst keeps its storage and takes copies of the rows of src,
// in their order; its rows before are deleted. A move of a table into itself changes nothing. It returns the runtime
// error where a LOOP that holds its current row runs over dst; a LOOP … INTO keeps its position, and goes on with the
// row behind it in the new rows. Rows that give a unique secondary key of dst, which the type of src does not have, a
// duplicate end the program with ITAB_DUPLICATE_KEY.
func MoveTable(dst, src *Table) error {
	if dst == src {
		return nil
	}
	if err := dst.freeInLoop(); err != nil {
		return err
	}
	loops := dst.loops
	dst.loops = nil
	dst.removeAll()
	first := dst.next
	for _, r := range src.rows {
		if src.converted {
			dst.next = first + r.number
		}
		if err := dst.put(len(dst.rows), copyValue(r.Value), true); err != nil {
			return err
		}
	}
	if src.converted {
		dst.next = first + src.next
	}
	dst.loops = loops
	return nil
}

// ClearTable is CLEAR and FREE of a table: every row deleted, the storage kept.
func ClearTable(t *Table) error {
	if err := t.freeInLoop(); err != nil {
		return err
	}
	t.removeAll()
	return nil
}

// copyValue is a copy of a value that shares nothing with it: a structure or a table copied, an elementary value or
// a reference as it is, as neither is changed in place.
func copyValue(v any) any {
	switch x := v.(type) {
	case Struct:
		return CopyStruct(x)
	case *Table:
		return CopyTable(x)
	}
	return v
}

// Lines is lines( t ): the number of rows.
func Lines(t *Table) int32 { return int32(len(t.rows)) }

// TableAppend is APPEND row TO t, for a standard table: a copy of row, a value of the row type, as the last row.
func TableAppend(t *Table, row any) {
	t.insertRow(len(t.rows), copyValue(row))
}

// TableInsert is INSERT row INTO TABLE t, t of type typ: a copy of row as the last row of a standard table, whatever its
// key; in a sorted table where its key belongs, in front of the rows with the same key; at the end of the order of a
// hashed table. With a unique primary key and a row of the same key in t nothing is inserted. It returns sy-subrc: 4
// where nothing was inserted, 0 otherwise. A row that the primary key lets in but that would give a unique secondary
// key a duplicate raises CX_SY_ITAB_DUPLICATE_KEY and is not inserted.
func TableInsert(typ Type, t *Table, row any) (int32, error) {
	tt := typ.Table
	at := len(t.rows)
	switch tt.Kind {
	case KindHashed:
		if _, ok := t.hash[encodeKey(tt.Row, tt.Primary, row)]; ok {
			return 4, nil
		}
	case KindSorted:
		at = lowerBound(tt, t, row)
		if tt.Primary.Unique && at < len(t.rows) && compareRows(tt.Row, tt.Primary, t.rows[at].Value, row) == 0 {
			return 4, nil
		}
	}
	return 0, t.put(at, copyValue(row), false)
}

// TableReadIndex is READ TABLE t INDEX n: a copy of row n and sy-subrc 0, or nil and 4 where there is no row n.
func TableReadIndex(t *Table, n int32) (any, int32) {
	if n < 1 || int64(n) > int64(len(t.rows)) {
		return nil, 4
	}
	return copyValue(t.rows[n-1].Value), 0
}

// TableReadKey is READ TABLE t WITH TABLE KEY, for a sorted table of type typ, with key the values of the key
// components in the order of the key definition, each of its component's type: a copy of the first row with that
// key and sy-subrc 0; or nil and sy-subrc 4 where a row with a greater key exists, 8 where none does.
func TableReadKey(typ Type, t *Table, key []any) (any, int32) {
	tt := typ.Table
	if len(key) != len(tt.Primary.Components) {
		panic(fmt.Sprintf("abap: %d values for a key of %d components", len(key), len(tt.Primary.Components)))
	}
	at := lowerBoundKey(tt, t, key)
	switch {
	case at == len(t.rows):
		return nil, 8
	case compareKeyValues(tt.Row, tt.Primary, t.rows[at].Value, key) != 0:
		return nil, 4
	}
	return copyValue(t.rows[at].Value), 0
}

// errInvalidIndex ends the program where MODIFY or DELETE is given an index of 0 or less.
var errInvalidIndex = &RuntimeError{Name: "TABLE_INVALID_INDEX", Text: "an index of 0 or less was given for a table"}

// TableModify is MODIFY t FROM row INDEX n, for a standard table: row n takes a copy of row as its value. It returns
// sy-subrc, 4 where n is beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func TableModify(t *Table, row any, n int32) (int32, error) {
	return TableModifyIndex(t, n, copyValue(row), nil)
}

// moveValue writes a copy of src into the storage of dst, a structure or a table, and returns dst; an elementary
// value is the copy itself.
func moveValue(dst, src any) any {
	switch d := dst.(type) {
	case Struct:
		MoveStruct(d, src.(Struct))
		return d
	case *Table:
		if err := MoveTable(d, src.(*Table)); err != nil {
			panic(err)
		}
		return d
	}
	return src
}

// TableDelete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func TableDelete(t *Table, n int32) (int32, error) { return TableDeleteBy(t, 0, n) }

// TableDeleteBy is DELETE t INDEX n USING KEY key: the row with the line number n in the index of the key is deleted.
func TableDeleteBy(t *Table, key int, n int32) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	if n < 1 {
		return 0, errInvalidIndex
	}
	rows := t.keyRows(key)
	if int64(n) > int64(len(rows)) {
		return 4, nil
	}
	t.removeRow(t.position(rows[n-1]))
	return 0, nil
}

// TableLoopFrom is the first index of LOOP AT t [FROM n]: n, or 1 where n is 0 or less. The loop then reads rows
// TableLoopFrom(n), TableLoopFrom(n)+1, … as long as the index is at most Lines(t), which it looks at before each pass.
func TableLoopFrom(n int32) int {
	if n < 1 {
		return 1
	}
	return int(n)
}

// TableRow is a copy of row i of t (1 to Lines(t)), for the work area of a LOOP.
func TableRow(t *Table, i int) any {
	return copyValue(t.rows[i-1].Value)
}

// The table forms of the string statements and functions (docs/spec/functions.md, "The table forms"): SPLIT ... INTO
// TABLE, CONCATENATE LINES OF and concat_lines_of( ). A row is an elementary character-like or byte-like field, or a
// flat character-like structure, which is taken as the field of type c of its length (CharStructText).

// SplitIntoTable is SPLIT s AT sep INTO TABLE t, t a standard table without secondary keys: its rows replaced by one
// for each segment of s, the one behind a sep at the end of s left out; an sep that is empty or not found gives s as the
// one row, an empty s no row. s is given by CharArgument in character mode, sep as it is; byteMode counts bytes. With
// trim, the trailing blanks of each segment are ignored: s is a flat field, in character mode. A row of fixed length
// takes its segment as StoreText gives it, without a conversion. It returns sy-subrc, 4 where a segment was truncated,
// and the runtime error of replacing t inside a LOOP that holds its current row (MoveTable).
func SplitIntoTable(s, sep string, byteMode, trim bool, t *Table) (int32, error) {
	w := 2
	if byteMode {
		w = 1
	}
	rows := &Table{typ: t.typ}
	rows.reset()
	subrc := int32(0)
	for _, segment := range splitSegments(s, sep, w, nil) {
		if trim {
			segment = textTrimRight(segment, " ")
		}
		row, rc := StoreRowText(t.typ.Row, segment)
		if rc != 0 {
			subrc = rc
		}
		rows.insertRow(len(rows.rows), row)
	}
	return subrc, MoveTable(t, rows)
}

// splitSegments appends to segments the segments of s that SPLIT s AT sep INTO TABLE gives as rows, w the width of a
// unit: 2 for text, 1 for bytes.
func splitSegments(s, sep string, w int, segments []string) []string {
	for s != "" {
		p := -1
		if sep != "" {
			p = indexAligned(s, sep, w)
		}
		if p < 0 {
			return append(segments, s)
		}
		segments = append(segments, s[:p])
		s = s[p+len(sep):]
	}
	return segments
}

// StoreRowText is s moved into a data object of type t by SPLIT or CONCATENATE: StoreText, and for a flat
// character-like structure StoreText into the field of type c of its length, cut at its components. The second result
// is sy-subrc, 4 where s was truncated.
func StoreRowText(t Type, s string) (any, int32) {
	if t.Kind == KindStruct {
		r, rc := StoreText(TypeC(charFragment(t).length), s)
		return CharStructFrom(t, r), rc
	}
	return StoreText(t, s)
}

// LineText is a row of type t as CONCATENATE LINES OF and concat_lines_of( ) take it: a flat character-like structure
// as the field of type c of its length; with keep, as it is (byte mode and RESPECTING BLANKS), otherwise as
// CharArgument gives it, a field of fixed length without its trailing blanks.
func LineText(t Type, v any, keep bool) string {
	if t.Kind == KindStruct {
		t, v = CharStructText(t, v.(Struct))
	}
	if keep {
		return v.(string)
	}
	return CharArgument(t, v.(string))
}

// ConcatenateLines is CONCATENATE LINES OF t INTO result [SEPARATED BY sep] [RESPECTING BLANKS], t an index table:
// the rows in the order of the table, each as LineText gives it, sep between two of them. keep is set in byte mode and
// with RESPECTING BLANKS; sep is given as it is.
func ConcatenateLines(t *Table, sep string, keep bool) string {
	parts := make([]string, len(t.rows))
	for i, r := range t.rows {
		parts[i] = LineText(t.typ.Row, r.Value, keep)
	}
	return Concatenate(parts, sep)
}

// ConcatLinesOf is concat_lines_of( table = t sep = sep ), t an index table of character-like rows: the rows in the
// order of the table, each without the trailing blanks of a field of fixed length, sep between two of them. sep is
// given by CharArgument.
func ConcatLinesOf(t *Table, sep string) string {
	return ConcatenateLines(t, sep, false)
}

// lowerBound is the position of the first row of t whose primary key is not smaller than that of row, len where
// there is none.
func lowerBound(tt *TableType, t *Table, row any) int {
	at, _ := slices.BinarySearchFunc(t.rows, row, func(r *Row, v any) int { return compareRows(tt.Row, tt.Primary, r.Value, v) })
	return at
}

// lowerBoundKey is lowerBound for the values of the key components.
func lowerBoundKey(tt *TableType, t *Table, key []any) int {
	at, _ := slices.BinarySearchFunc(t.rows, key, func(r *Row, k []any) int {
		return compareKeyValues(tt.Row, tt.Primary, r.Value, k)
	})
	return at
}

// keyPart is the value and the type of the key component at path in a row of type row.
func keyPart(row Type, v any, path []int) (Type, any) {
	for _, at := range path {
		v = v.(Struct)[at]
		row = row.Struct.Components[at].Type
	}
	return row, v
}

// compareRows compares the keys k of two rows, component by component.
func compareRows(row Type, k Key, a, b any) int {
	for _, path := range k.Components {
		t, x := keyPart(row, a, path)
		_, y := keyPart(row, b, path)
		if c := compareSame(t, x, y); c != 0 {
			return c
		}
	}
	return 0
}

// compareKeyValues compares the key k of a row with the values of its components, in the order of the key.
func compareKeyValues(row Type, k Key, a any, key []any) int {
	for i, path := range k.Components {
		t, x := keyPart(row, a, path)
		if c := compareSame(t, x, key[i]); c != 0 {
			return c
		}
	}
	return 0
}

// compareSame compares two values of the type t as two operands of that type compare (docs/spec/comparison.md): text
// and bytes by their code units or bytes, a string and an xstring shorter first where one is a prefix of the other,
// numbers by their values, a structure component by component.
func compareSame(t Type, a, b any) int {
	switch t.Kind {
	case KindC, KindN, KindD, KindT, KindString, KindX, KindXString:
		return strings.Compare(a.(string), b.(string))
	case KindI:
		return cmpInt(int64(a.(int32)), int64(b.(int32)))
	case KindInt8:
		return cmpInt(a.(int64), b.(int64))
	case KindB:
		return cmpInt(int64(a.(uint8)), int64(b.(uint8)))
	case KindS:
		return cmpInt(int64(a.(int16)), int64(b.(int16)))
	case KindUtclong:
		return cmpInt(int64(a.(Utclong)), int64(b.(Utclong)))
	case KindP:
		return CompareP(a.(Packed), t.Decimals, b.(Packed), t.Decimals)
	case KindStruct:
		x, y := a.(Struct), b.(Struct)
		for i, c := range t.Struct.Components {
			if r := compareSame(c.Type, x[i], y[i]); r != 0 {
				return r
			}
		}
		return 0
	}
	return MustCompare(t, a, t, b)
}

// encodeKey is the encoded key k of a row of type row: its components in the order of the key, each encoded so that
// two values of a type have the same encoding exactly when they compare as equal.
func encodeKey(row Type, k Key, v any) string {
	var b []byte
	for _, path := range k.Components {
		t, x := keyPart(row, v, path)
		b = encodeValue(b, t, x)
	}
	return string(b)
}

func encodeValue(b []byte, t Type, v any) []byte {
	switch t.Kind {
	case KindC, KindN, KindD, KindT, KindX:
		return append(b, v.(string)...)
	case KindString, KindXString:
		s := v.(string)
		return append(byteorder.BigEndian.AppendUint64(b, uint64(len(s))), s...)
	case KindI:
		return byteorder.BigEndian.AppendUint32(b, uint32(v.(int32)))
	case KindInt8:
		return byteorder.BigEndian.AppendUint64(b, uint64(v.(int64)))
	case KindB:
		return append(b, v.(uint8))
	case KindS:
		return byteorder.BigEndian.AppendUint16(b, uint16(v.(int16)))
	case KindUtclong:
		return byteorder.BigEndian.AppendUint64(b, uint64(v.(Utclong)))
	case KindP:
		p := v.(Packed)
		if p.neg {
			b = append(b, 1)
		} else {
			b = append(b, 0)
		}
		return byteorder.BigEndian.AppendUint64(byteorder.BigEndian.AppendUint64(b, p.hi), p.lo)
	case KindStruct:
		for i, c := range t.Struct.Components {
			b = encodeValue(b, c.Type, v.(Struct)[i])
		}
		return b
	case KindRef:
		return v.(DataRef).appendIdentity(b)
	case KindDecfloat16, KindDecfloat34:
		// by value, as the key compares (docs/spec/tables.md, "Keys"): 1.0 and 1.00 are one key, and so are 0 and -0
		d := v.(Decfloat)
		b = append(b, byte(d.form))
		if d.form != formFinite {
			return append(b, boolByte(d.neg))
		}
		n := d.decimal().normalized()
		b = append(b, boolByte(n.neg))
		b = byteorder.BigEndian.AppendUint32(b, uint32(int32(n.exp)))
		return append(b, n.coef.String()...)
	}
	// docs/spec/storage.md, "Open, settled by cells": whether a hash key of f compares by value or by representation
	// is settled before such a key is compiled
	panic(fmt.Sprintf("abap: a hash key component of type %v is not specified yet", t))
}

// Compatible tables: the same kind with compatible row types and keys of the same access, uniqueness and
// components, the secondary keys included in their order. The names of the keys do not count.
func compatibleTables(a, b *TableType) bool {
	if a == b {
		return true
	}
	if a.Kind != b.Kind || !sameKey(a.Primary, b.Primary) || len(a.Secondary) != len(b.Secondary) {
		return false
	}
	for i, k := range a.Secondary {
		if !sameKey(k, b.Secondary[i]) {
			return false
		}
	}
	return Compatible(a.Row, b.Row)
}

func sameKey(a, b Key) bool {
	return a.Access == b.Access && a.Unique == b.Unique &&
		slices.EqualFunc(a.Components, b.Components, func(x, y []int) bool { return slices.Equal(x, y) })
}

// checkTable: a *Table of this table type whose rows are Row cells of the table, none twice, with valid values of the
// row type; a sorted table's rows in the order of its key; a hashed table's map holding exactly its rows; every
// secondary index that is up to date holding exactly the rows in the order of its key; no two equal keys under a
// unique key; insertion numbers below next, none twice; no LOOP position outside the table.
func checkTable(t Type, v any) error {
	tab, ok := v.(*Table)
	if !ok || tab == nil {
		return fmt.Errorf("%v: a value of Go type %T", t, v)
	}
	tt := t.Table
	if tab.typ == nil || !compatibleTables(tab.typ, tt) {
		return fmt.Errorf("a table of another type")
	}
	numbers := map[int64]bool{}
	for i, r := range tab.rows {
		if r == nil || r.table != tab {
			return fmt.Errorf("row %d: not a row of this table", i+1)
		}
		if r.number < 0 || r.number >= tab.next || numbers[r.number] {
			return fmt.Errorf("row %d: insertion number %d twice or not below %d", i+1, r.number, tab.next)
		}
		numbers[r.number] = true
		if err := CheckValue(tt.Row, r.Value); err != nil {
			return fmt.Errorf("row %d: %w", i+1, err)
		}
		if tt.Kind == KindSorted && i > 0 {
			c := compareRows(tt.Row, tt.Primary, tab.rows[i-1].Value, r.Value)
			if c > 0 || c == 0 && tt.Primary.Unique {
				return fmt.Errorf("rows %d and %d: out of the order of the key", i, i+1)
			}
		}
	}
	if tt.Kind == KindHashed {
		if err := checkHash(tt.Row, tt.Primary, tab.hash, tab.rows); err != nil {
			return fmt.Errorf("the primary key: %w", err)
		}
	} else if tab.hash != nil {
		return fmt.Errorf("a hash index of a %v table", tt.Kind)
	}
	if len(tab.secondary) != len(tt.Secondary) {
		return fmt.Errorf("%d secondary indexes for %d keys", len(tab.secondary), len(tt.Secondary))
	}
	for i, ix := range tab.secondary {
		if ix.stale {
			continue
		}
		k := tt.Secondary[i]
		var err error
		if k.Access == AccessHashed {
			err = checkHash(tt.Row, k, ix.hash, tab.rows)
		} else {
			err = checkSorted(tt.Row, k, ix.sorted, tab.rows)
		}
		if err != nil {
			return fmt.Errorf("the secondary key %s: %w", k.Name, err)
		}
	}
	for _, l := range tab.loops {
		if l.table != tab || l.Current < 0 || l.Current > len(tab.rows)+1 {
			return fmt.Errorf("a LOOP at %d over %d rows", l.Current, len(tab.rows))
		}
	}
	return nil
}

// checkHash: the map holds exactly the rows, each under its encoded key k.
func checkHash(row Type, k Key, hash map[string]*Row, rows []*Row) error {
	if len(hash) != len(rows) {
		return fmt.Errorf("%d entries for %d rows: a key twice", len(hash), len(rows))
	}
	for i, r := range rows {
		if hash[encodeKey(row, k, r.Value)] != r {
			return fmt.Errorf("row %d not under its key", i+1)
		}
	}
	return nil
}

// checkSorted: the index holds exactly the rows, in the order of the key k, no two equal keys for a unique key.
func checkSorted(row Type, k Key, index, rows []*Row) error {
	if len(index) != len(rows) {
		return fmt.Errorf("%d entries for %d rows", len(index), len(rows))
	}
	in := map[*Row]bool{}
	for _, r := range rows {
		in[r] = true
	}
	for i, r := range index {
		if !in[r] {
			return fmt.Errorf("entry %d: no row of the table, or twice", i+1)
		}
		delete(in, r)
		if i > 0 {
			c := compareRows(row, k, index[i-1].Value, r.Value)
			if c > 0 || c == 0 && k.Unique {
				return fmt.Errorf("entries %d and %d: out of the order of the key", i, i+1)
			}
		}
	}
	return nil
}

// checkTableType: the rules of docs/spec/storage.md, "The table type".
func checkTableType(t Type) error {
	tt := t.Table
	if tt == nil {
		return fmt.Errorf("a table without a table type")
	}
	if err := CheckType(tt.Row); err != nil {
		return fmt.Errorf("row: %w", err)
	}
	if tt.InitialSize < 0 {
		return fmt.Errorf("an initial size of %d", tt.InitialSize)
	}
	p := tt.Primary
	if p.Name != PrimaryKeyName {
		return fmt.Errorf("a primary key named %q", p.Name)
	}
	switch tt.Kind {
	case KindStandard:
		if p.Access != AccessNone || p.Unique {
			return fmt.Errorf("a standard table with an access or a unique key")
		}
	case KindSorted:
		if p.Access != AccessSorted || len(p.Components) == 0 {
			return fmt.Errorf("a sorted table without a sorted key of components")
		}
	case KindHashed:
		if p.Access != AccessHashed || !p.Unique || len(p.Components) == 0 {
			return fmt.Errorf("a hashed table without a unique hashed key of components")
		}
	default:
		return fmt.Errorf("a table of kind %v", tt.Kind)
	}
	if err := checkKeyComponents(tt.Row, p); err != nil {
		return fmt.Errorf("the primary key: %w", err)
	}
	if len(tt.Secondary) > maxSecondaryKeys {
		return fmt.Errorf("%d secondary keys", len(tt.Secondary))
	}
	names := map[string]bool{PrimaryKeyName: true}
	if p.Alias != "" {
		names[p.Alias] = true
	}
	for _, k := range tt.Secondary {
		if k.Name == "" || names[k.Name] || k.Alias == k.Name || names[k.Alias] {
			return fmt.Errorf("a secondary key named %q or its alias %q twice, or without a name", k.Name, k.Alias)
		}
		names[k.Name] = true
		if k.Alias != "" {
			names[k.Alias] = true
		}
		if k.Access != AccessSorted && k.Access != AccessHashed || k.Access == AccessHashed && !k.Unique {
			return fmt.Errorf("the secondary key %s: neither sorted nor a unique hashed key", k.Name)
		}
		if len(k.Components) == 0 {
			return fmt.Errorf("the secondary key %s: empty", k.Name)
		}
		if err := checkKeyComponents(tt.Row, k); err != nil {
			return fmt.Errorf("the secondary key %s: %w", k.Name, err)
		}
	}
	return nil
}

// checkKeyComponents: each component a path into the row, table_line alone; none twice; none of a table type or a
// structure with a table component.
func checkKeyComponents(row Type, k Key) error {
	for i, path := range k.Components {
		if len(path) == 0 && len(k.Components) > 1 {
			return fmt.Errorf("table_line with other components")
		}
		t := row
		for _, at := range path {
			if t.Kind != KindStruct || at < 0 || at >= len(t.Struct.Components) {
				return fmt.Errorf("the component %v is not in the row", path)
			}
			t = t.Struct.Components[at].Type
		}
		if hasTable(t) {
			return fmt.Errorf("the component %v holds a table", path)
		}
		for _, other := range k.Components[:i] {
			if slices.Equal(other, path) {
				return fmt.Errorf("the component %v twice", path)
			}
		}
	}
	return nil
}

// hasTable reports whether a value of t holds a table: t is a table type or a structure with a table component.
func hasTable(t Type) bool {
	switch t.Kind {
	case KindTable:
		return true
	case KindStruct:
		return slices.ContainsFunc(t.Struct.Components, func(c Component) bool { return hasTable(c.Type) })
	}
	return false
}

// tableNotation is a table as the rule tables write it: its rows in angle brackets, separated by blanks.
func tableNotation(t Type, v *Table) string {
	parts := make([]string, len(v.rows))
	for i, r := range v.rows {
		parts[i] = Notation(t.Table.Row, r.Value)
	}
	return "<" + strings.Join(parts, " ") + ">"
}

func boolByte(b bool) byte {
	if b {
		return 1
	}
	return 0
}
