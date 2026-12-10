package abap

// Typed structures and tables of compiled code (docs/aot_for_abap.md, "Typed structures in compiled code"). The
// compiler generates a Go struct for each structured type, one field per component in its native representation, and
// holds a table of a row type as a *TableOf of that Go type. The generic path keeps Struct and *Table; the two agree
// cell by cell, and Generic turns a typed value into the generic one where the runtime's generic operations need it.
//
// The rows of a table are elementary or flat structures, so a row is copied as a Go value and shares nothing. A
// structure with a table component is copied by a function the compiler generates for its type.

import (
	"cmp"
	"fmt"
	"reflect"
	"slices"
)

// TableOf is the value of an internal table in compiled code: its rows in the order the table holds them, the index
// of a row counting from 1 in this order.
type TableOf[R any] struct {
	Rows []R
}

// Lines is lines( t ): the number of rows.
func (t *TableOf[R]) Lines() int32 { return int32(len(t.Rows)) }

// Append is APPEND row TO t, for a standard table: row as the last row.
func (t *TableOf[R]) Append(row R) { t.Rows = append(t.Rows, row) }

// Insert is INSERT row INTO TABLE t, for a sorted table whose key compare orders: row where its key belongs, in front
// of the rows with the same key. With a unique key and a row of the same key in t nothing is inserted. It returns
// sy-subrc: 4 where nothing was inserted, 0 otherwise.
func (t *TableOf[R]) Insert(row R, unique bool, compare func(a, b *R) int) int32 {
	at := t.lowerBound(&row, compare)
	if unique && at < len(t.Rows) && compare(&t.Rows[at], &row) == 0 {
		return 4
	}
	t.Rows = slices.Insert(t.Rows, at, row)
	return 0
}

// ReadIndex is READ TABLE t INDEX n: row n and sy-subrc 0, or the zero row and 4 where there is no row n.
func (t *TableOf[R]) ReadIndex(n int32) (R, int32) {
	if n < 1 || int64(n) > int64(len(t.Rows)) {
		var none R
		return none, 4
	}
	return t.Rows[n-1], 0
}

// ReadKey is READ TABLE t WITH TABLE KEY, for a sorted table whose key compare orders, with key a row holding the
// values of the key components: the first row with that key and sy-subrc 0; or the zero row and sy-subrc 4 where a
// row with a greater key exists, 8 where none does.
func (t *TableOf[R]) ReadKey(key *R, compare func(a, b *R) int) (R, int32) {
	var none R
	at := t.lowerBound(key, compare)
	switch {
	case at == len(t.Rows):
		return none, 8
	case compare(&t.Rows[at], key) != 0:
		return none, 4
	}
	return t.Rows[at], 0
}

// Modify is MODIFY t FROM row INDEX n, for a standard table: row n replaced with row. It returns sy-subrc, 4 where n
// is beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *TableOf[R]) Modify(row R, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.Rows)) {
		return 4, nil
	}
	t.Rows[n-1] = row
	return 0, nil
}

// Delete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *TableOf[R]) Delete(n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.Rows)) {
		return 4, nil
	}
	t.Rows = slices.Delete(t.Rows, int(n-1), int(n))
	return 0, nil
}

// lowerBound is the position of the first row of t whose key is not smaller than that of key, len(t.Rows) where there
// is none.
func (t *TableOf[R]) lowerBound(key *R, compare func(a, b *R) int) int {
	lo, hi := 0, len(t.Rows)
	for lo < hi {
		mid := int(uint(lo+hi) >> 1)
		if compare(&t.Rows[mid], key) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}

// CopyTableOf is a copy of a table that shares nothing with it, for a move between compatible tables.
func CopyTableOf[R any](t *TableOf[R]) *TableOf[R] {
	return &TableOf[R]{Rows: slices.Clone(t.Rows)}
}

// Order compares two key components of a table key: an i by its value, text (string, and c) by its UTF-16 code
// units, which the big-endian storage orders as Go orders strings.
func Order[T int32 | string](a, b T) int { return cmp.Compare(a, b) }

// SplitIntoRows is SplitIntoTable for a table of string of compiled code.
func SplitIntoRows(s, sep string, t *TableOf[string]) int32 {
	t.Rows = splitSegments(s, sep, t.Rows[:0:0])
	return 0
}

// ConcatLines is ConcatLinesOf for a table of string of compiled code.
func ConcatLines(t *TableOf[string], sep string) string { return Concatenate(t.Rows, sep) }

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
		rows := v.Elem().FieldByName("Rows")
		tab := &Table{Rows: make([]any, rows.Len())}
		for i := range tab.Rows {
			tab.Rows[i] = genericValue(t.Table.Row, rows.Index(i))
		}
		return tab
	}
	return v.Interface()
}
