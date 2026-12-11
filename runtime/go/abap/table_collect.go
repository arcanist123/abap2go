package abap

// COLLECT on the generic path (docs/spec/table_statements.md, "COLLECT"): a row put into a table, or its numeric
// components added to those of the first row of the same primary key.

import (
	"math"
	"slices"
)

// TableCollect is COLLECT row INTO t: row, a value of the row type, which t copies where it takes it. Where t holds a
// row of the same primary key, the first one in the order of the table (the only one of a unique key), the components
// that are not part of the key are added to that row's, one after the other in the order of the row type; otherwise a
// copy of row goes in as INSERT … INTO TABLE puts it: behind the last row of a standard or a hashed table, where its
// key belongs in a sorted one. A standard table with an empty key adds the row to its first row.
//
// It returns sy-tabix: the line number of the row taken or added to, 0 for a hashed table; sy-subrc is always 0. A sum
// beyond its component's type raises CX_SY_ARITHMETIC_OVERFLOW and stops there: the components before it keep their
// sums, the later ones their values, and the component itself holds what collectAdd leaves in it.
func TableCollect(t *Table, row any) (int32, error) {
	tt := t.typ
	at := -1
	switch tt.Kind {
	case KindStandard:
		at = slices.IndexFunc(t.rows, func(r *Row) bool { return compareRows(tt.Row, tt.Primary, r.Value, row) == 0 })
		if at < 0 {
			t.insertRow(len(t.rows), copyValue(row))
			return int32(len(t.rows)), nil
		}
	case KindSorted:
		at = lowerBound(tt, t, row)
		if at == len(t.rows) || compareRows(tt.Row, tt.Primary, t.rows[at].Value, row) != 0 {
			t.insertRow(at, copyValue(row))
			return int32(at + 1), nil
		}
	case KindHashed:
		r, ok := t.hash[encodeKey(tt.Row, tt.Primary, row)]
		if !ok {
			t.insertRow(len(t.rows), copyValue(row))
			return 0, nil
		}
		return 0, collectInto(tt, r, row)
	}
	return int32(at + 1), collectInto(tt, t.rows[at], row)
}

// collectInto adds the components of w that are not part of the primary key to those of r, in the order of the row
// type, up to the first that overflows.
func collectInto(tt *TableType, r *Row, w any) error {
	for _, path := range collectPaths(tt.Row, tt.Primary.Components) {
		if len(path) == 0 {
			v, err := collectAdd(tt.Row, r.Value, w)
			r.Value = v
			if err != nil {
				return err
			}
			continue
		}
		_, parent := keyPart(tt.Row, r.Value, path[:len(path)-1])
		ct, wv := keyPart(tt.Row, w, path)
		s := parent.(Struct)
		i := path[len(path)-1]
		v, err := collectAdd(ct, s[i], wv)
		s[i] = v
		if err != nil {
			return err
		}
	}
	return nil
}

// collectPaths is the paths of the elementary components of row, through substructures, that are not part of the
// key: the whole row ([]) for an elementary row type and an empty key. Every one of them is numeric, which the syntax
// check makes sure of.
func collectPaths(row Type, key [][]int) [][]int {
	var paths [][]int
	var walk func(t Type, path []int)
	walk = func(t Type, path []int) {
		for _, k := range key {
			if len(k) <= len(path) && slices.Equal(k, path[:len(k)]) {
				return
			}
		}
		if t.Kind != KindStruct {
			paths = append(paths, slices.Clone(path))
			return
		}
		for i, c := range t.Struct.Components {
			walk(c.Type, append(path, i))
		}
	}
	walk(row, nil)
	return paths
}

// collectAdd is a + b in the numeric type t, as COLLECT adds a component: the sum and nil, or what the component is
// left with and CX_SY_ARITHMETIC_OVERFLOW where the sum is beyond t. An integer type is left with the sum wrapped
// around its range (two's complement, i 2147483647 + 1 gives -2147483648, b 200 + 56 gives 0), f, decfloat16 and
// decfloat34 with the infinity of the sum's sign, and p with a, unchanged.
func collectAdd(t Type, a, b any) (any, error) {
	switch t.Kind {
	case KindI:
		s := int64(a.(int32)) + int64(b.(int32))
		if s != int64(int32(s)) {
			return int32(s), errArithmeticOverflow
		}
		return int32(s), nil
	case KindInt8:
		x, y := a.(int64), b.(int64)
		s := x + y
		if (x >= 0) == (y >= 0) && (s >= 0) != (x >= 0) {
			return s, errArithmeticOverflow
		}
		return s, nil
	case KindB:
		s := uint16(a.(uint8)) + uint16(b.(uint8))
		if s > math.MaxUint8 {
			return uint8(s), errArithmeticOverflow
		}
		return uint8(s), nil
	case KindS:
		s := int32(a.(int16)) + int32(b.(int16))
		if s != int32(int16(s)) {
			return int16(s), errArithmeticOverflow
		}
		return int16(s), nil
	case KindF:
		x, y := a.(float64), b.(float64)
		s := x + y
		if math.IsInf(s, 0) && !math.IsInf(x, 0) && !math.IsInf(y, 0) {
			return s, errArithmeticOverflow
		}
		return s, nil
	case KindDecfloat16, KindDecfloat34:
		s, err := Calculate(Binary(OpAdd, Operand(t, a), Operand(t, b)), t)
		if err != nil {
			if a.(Decfloat).decimal().neg {
				return DecfloatNegInf, errArithmeticOverflow
			}
			return DecfloatInf, errArithmeticOverflow
		}
		return s, nil
	}
	// p
	s, err := Calculate(Binary(OpAdd, Operand(t, a), Operand(t, b)), t)
	if err != nil {
		return a, errArithmeticOverflow
	}
	return s, nil
}
