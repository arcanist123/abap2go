package abap

// Internal tables (docs/spec/tables.md, "Internal tables"): a table type is its kind (standard or sorted), its row
// type and, for a sorted table, its primary key; a value of it is a *Table, its rows in the order the table holds
// them. As a Struct, a Table is changed in place by the table statements, so no two data objects share one: a move
// copies it (CopyTable), and so do reading a row out of it and putting a row into it (copyValue).

import (
	"fmt"
	"slices"
	"strings"
)

// TableType is the type of an internal table: its row type, whether it is sorted and, for a sorted table, the
// components of its primary key (positions in the row structure, in the order of the key definition) and whether the
// key is unique. A standard table has the empty key: Key is nil and Unique false.
type TableType struct {
	Row    Type
	Sorted bool
	Unique bool
	Key    []int
}

// Table is the value of an internal table: its rows, each a value of the row type, in the order the table holds
// them; the index of a row counts from 1 in this order.
type Table struct {
	Rows []any
}

// StandardTable is STANDARD TABLE OF row WITH EMPTY KEY.
func StandardTable(row Type) Type {
	return Type{Kind: KindTable, Table: &TableType{Row: row}}
}

// SortedTable is SORTED TABLE OF row WITH [NON-]UNIQUE KEY and the components of row named by key, in that order.
func SortedTable(row Type, unique bool, key ...string) Type {
	tt := &TableType{Row: row, Sorted: true, Unique: unique}
	for _, name := range key {
		found := false
		if row.Kind == KindStruct {
			for i, c := range row.Struct.Components {
				if c.Name == name {
					tt.Key, found = append(tt.Key, i), true
					break
				}
			}
		}
		if !found {
			panic(fmt.Sprintf("abap: no key component %s in %v", name, row))
		}
	}
	return Type{Kind: KindTable, Table: tt}
}

// CopyTable is a copy of a table that shares nothing with it, for a move between compatible tables.
func CopyTable(v *Table) *Table {
	c := &Table{Rows: make([]any, len(v.Rows))}
	for i, r := range v.Rows {
		c.Rows[i] = copyValue(r)
	}
	return c
}

// copyValue is a copy of a value that shares nothing with it: a structure or a table copied, an elementary value
// as it is, as it is never changed in place.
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
func Lines(t *Table) int32 { return int32(len(t.Rows)) }

// TableAppend is APPEND row TO t, for a standard table: a copy of row, a value of the row type, as the last row.
func TableAppend(t *Table, row any) {
	t.Rows = append(t.Rows, copyValue(row))
}

// TableInsert is INSERT row INTO TABLE t, for a sorted table of type typ: a copy of row where its key belongs, in front of
// the rows with the same key. With a unique key and a row of the same key in t nothing is inserted. It returns
// sy-subrc: 4 where nothing was inserted, 0 otherwise.
func TableInsert(typ Type, t *Table, row any) int32 {
	tt := typ.Table
	key := rowKey(tt, row)
	at := lowerBound(tt, t, key)
	if tt.Unique && at < len(t.Rows) && compareKey(tt, t.Rows[at], key) == 0 {
		return 4
	}
	t.Rows = append(t.Rows, nil)
	copy(t.Rows[at+1:], t.Rows[at:])
	t.Rows[at] = copyValue(row)
	return 0
}

// TableReadIndex is READ TABLE t INDEX n: a copy of row n and sy-subrc 0, or nil and 4 where there is no row n.
func TableReadIndex(t *Table, n int32) (any, int32) {
	if n < 1 || int64(n) > int64(len(t.Rows)) {
		return nil, 4
	}
	return copyValue(t.Rows[n-1]), 0
}

// TableReadKey is READ TABLE t WITH TABLE KEY, for a sorted table of type typ, with key the values of the key components
// in the order of the key definition, each of its component's type: a copy of the first row with that key and
// sy-subrc 0; or nil and sy-subrc 4 where a row with a greater key exists, 8 where none does.
func TableReadKey(typ Type, t *Table, key []any) (any, int32) {
	tt := typ.Table
	if len(key) != len(tt.Key) {
		panic(fmt.Sprintf("abap: %d values for a key of %d components", len(key), len(tt.Key)))
	}
	at := lowerBound(tt, t, key)
	switch {
	case at == len(t.Rows):
		return nil, 8
	case compareKey(tt, t.Rows[at], key) != 0:
		return nil, 4
	}
	return copyValue(t.Rows[at]), 0
}

// errInvalidIndex ends the program where MODIFY or DELETE is given an index of 0 or less.
var errInvalidIndex = &RuntimeError{Name: "TABLE_INVALID_INDEX", Text: "an index of 0 or less was given for a table"}

// TableModify is MODIFY t FROM row INDEX n, for a standard table: row n replaced with a copy of row. It returns
// sy-subrc, 4 where n is beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func TableModify(t *Table, row any, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.Rows)) {
		return 4, nil
	}
	t.Rows[n-1] = copyValue(row)
	return 0, nil
}

// TableDelete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func TableDelete(t *Table, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.Rows)) {
		return 4, nil
	}
	t.Rows = slices.Delete(t.Rows, int(n-1), int(n))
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
	return copyValue(t.Rows[i-1])
}

// SplitIntoTable is SPLIT s AT sep INTO TABLE t, for a standard table of string: t cleared, then a row for each
// segment of s, the one behind a sep at the end of s left out. An empty or absent sep gives s as the one row, an empty
// s no row. It returns sy-subrc 0.
func SplitIntoTable(s, sep string, t *Table) int32 {
	segments := splitSegments(s, sep, nil)
	t.Rows = make([]any, len(segments))
	for i, segment := range segments {
		t.Rows[i] = segment
	}
	return 0
}

// splitSegments appends to segments the segments of s that SPLIT s AT sep INTO TABLE gives as rows.
func splitSegments(s, sep string, segments []string) []string {
	for s != "" {
		p := -1
		if sep != "" {
			p = indexAligned(s, sep, 2)
		}
		if p < 0 {
			return append(segments, s)
		}
		segments = append(segments, s[:p])
		s = s[p+len(sep):]
	}
	return segments
}

// ConcatLinesOf is concat_lines_of( table = t sep = sep ), for a standard table of string: the rows one behind the
// other, sep between two of them.
func ConcatLinesOf(t *Table, sep string) string {
	parts := make([]string, len(t.Rows))
	for i, r := range t.Rows {
		parts[i] = r.(string)
	}
	return Concatenate(parts, sep)
}

// rowKey is the values of the key components of row, in the order of the key definition.
func rowKey(tt *TableType, row any) []any {
	s := row.(Struct)
	key := make([]any, len(tt.Key))
	for i, c := range tt.Key {
		key[i] = s[c]
	}
	return key
}

// lowerBound is the position of the first row of t whose key is not smaller than key, len(t.Rows) where there is none.
func lowerBound(tt *TableType, t *Table, key []any) int {
	lo, hi := 0, len(t.Rows)
	for lo < hi {
		mid := int(uint(lo+hi) >> 1)
		if compareKey(tt, t.Rows[mid], key) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}

// compareKey compares the key of row with key, component by component: an i by its value, text (string, and c for
// abap_bool) by its UTF-16 code units, which the big-endian storage orders as Go orders strings.
func compareKey(tt *TableType, row any, key []any) int {
	s := row.(Struct)
	for i, c := range tt.Key {
		switch a := s[c].(type) {
		case int32:
			if b := key[i].(int32); a != b {
				if a < b {
					return -1
				}
				return 1
			}
		case string:
			if r := strings.Compare(a, key[i].(string)); r != 0 {
				return r
			}
		default:
			panic(fmt.Sprintf("abap: a key component of Go type %T", a))
		}
	}
	return 0
}

// compatibleTables: the same kind of table with the same key, and compatible row types.
func compatibleTables(a, b *TableType) bool {
	if a == b {
		return true
	}
	if a.Sorted != b.Sorted || a.Unique != b.Unique || len(a.Key) != len(b.Key) {
		return false
	}
	for i, k := range a.Key {
		if b.Key[i] != k {
			return false
		}
	}
	return Compatible(a.Row, b.Row)
}

// checkTable: a *Table whose rows are valid values of the row type, in the order of the key for a sorted table,
// without two equal keys for a unique key.
func checkTable(t Type, v any) error {
	tab, ok := v.(*Table)
	if !ok || tab == nil {
		return fmt.Errorf("%v: a value of Go type %T", t, v)
	}
	tt := t.Table
	for i, r := range tab.Rows {
		if err := CheckValue(tt.Row, r); err != nil {
			return fmt.Errorf("row %d: %w", i+1, err)
		}
		if tt.Sorted && i > 0 {
			c := compareKey(tt, tab.Rows[i-1], rowKey(tt, r))
			if c > 0 || c == 0 && tt.Unique {
				return fmt.Errorf("rows %d and %d: out of the order of the key", i, i+1)
			}
		}
	}
	return nil
}

// checkTableType: the row type is the type of a data object; a sorted table has a key of components of its
// structured row, each of type i, string or c, none twice; a standard table has the empty key.
func checkTableType(t Type) error {
	tt := t.Table
	if tt == nil {
		return fmt.Errorf("a table without a table type")
	}
	if err := CheckType(tt.Row); err != nil {
		return fmt.Errorf("row: %w", err)
	}
	if !tt.Sorted {
		if tt.Unique || tt.Key != nil {
			return fmt.Errorf("a standard table with a key")
		}
		return nil
	}
	if tt.Row.Kind != KindStruct || len(tt.Key) == 0 {
		return fmt.Errorf("a sorted table without a key of components")
	}
	seen := map[int]bool{}
	for _, k := range tt.Key {
		if k < 0 || k >= len(tt.Row.Struct.Components) || seen[k] {
			return fmt.Errorf("a key component %d twice or out of the row", k)
		}
		seen[k] = true
		switch tt.Row.Struct.Components[k].Type.Kind {
		case KindI, KindString, KindC:
		default:
			return fmt.Errorf("a key component of type %v", tt.Row.Struct.Components[k].Type)
		}
	}
	return nil
}

// tableNotation is a table as the rule tables write it: its rows in angle brackets, separated by blanks.
func tableNotation(t Type, v *Table) string {
	parts := make([]string, len(v.Rows))
	for i, r := range v.Rows {
		parts[i] = Notation(t.Table.Row, r)
	}
	return "<" + strings.Join(parts, " ") + ">"
}
