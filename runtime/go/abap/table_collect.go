package abap

// COLLECT on the generic path (docs/spec/table_statements.md, "COLLECT"): a row put into a table, or its numeric
// components added to those of the first row of the same primary key.

import "slices"

// TableCollect is COLLECT row INTO t: row, a value of the row type, which t copies where it takes it. Where t holds a
// row of the same primary key, the first one in the order of the table (the only one of a unique key), the components
// that are not part of the key are added to that row's, one after the other in the order of the row type; otherwise a
// copy of row goes in as INSERT … INTO TABLE puts it: behind the last row of a standard or a hashed table, where its
// key belongs in a sorted one, a duplicate of a unique secondary key ending the program with ITAB_DUPLICATE_KEY. A standard table with an empty key adds the row to its first row.
//
// It returns sy-tabix: the line number of the row taken or added to, 0 for a hashed table; sy-subrc is always 0. A sum
// beyond its component's type raises CX_SY_ARITHMETIC_OVERFLOW and stops there: the components before it keep their
// sums, the later ones their values, and the component itself holds what collectAdd leaves in it.
func TableCollect(t *Table, row any) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	tt := t.typ
	at := -1
	switch tt.Kind {
	case KindStandard:
		at = slices.IndexFunc(t.rows, func(r *Row) bool { return compareRows(tt.Row, tt.Primary, r.Value, row) == 0 })
		if at < 0 {
			err := t.put(len(t.rows), copyValue(row), true)
			return int32(len(t.rows)), err
		}
	case KindSorted:
		at = lowerBound(tt, t, row)
		if at == len(t.rows) || compareRows(tt.Row, tt.Primary, t.rows[at].Value, row) != 0 {
			return int32(at + 1), t.put(at, copyValue(row), true)
		}
	case KindHashed:
		r, ok := t.hash[encodeKey(tt.Row, tt.Primary, row)]
		if !ok {
			return 0, t.put(len(t.rows), copyValue(row), true)
		}
		return 0, collectRow(t, r, row)
	}
	return int32(at + 1), collectRow(t, t.rows[at], row)
}

// collectRow is collectInto of the row r of t: the secondary keys follow, and a unique one that gets a duplicate ends
// the program with ITAB_DUPLICATE_KEY.
func collectRow(t *Table, r *Row, w any) error {
	if len(t.secondary) == 0 {
		return collectInto(t.typ, r, w)
	}
	before := copyValue(r.Value)
	err := collectInto(t.typ, r, w)
	for i, k := range t.typ.Secondary {
		if compareRows(t.typ.Row, k, before, r.Value) != 0 {
			t.markStale(i)
		}
	}
	if err != nil {
		return err
	}
	return TableAccess(t)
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
	var s any
	var ok bool
	switch t.Kind {
	case KindI:
		s, ok = sumI(a.(int32), b.(int32))
	case KindInt8:
		s, ok = sumInt8(a.(int64), b.(int64))
	case KindB:
		s, ok = sumB(a.(uint8), b.(uint8))
	case KindS:
		s, ok = sumS(a.(int16), b.(int16))
	case KindF:
		s, ok = sumF(a.(float64), b.(float64))
	case KindDecfloat16, KindDecfloat34:
		s, ok = sumDecfloat(t, a.(Decfloat), b.(Decfloat))
	default: // p
		s, ok = sumP(t, a.(Packed), b.(Packed))
	}
	if !ok {
		return s, errArithmeticOverflow
	}
	return s, nil
}
