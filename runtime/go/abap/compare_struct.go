package abap

// Comparisons of structures (docs/spec/comparison.md, "Structures"): compatible structures component by component,
// flat structures of other types by their fragment views, the shorter padded to the longer, and a flat structure with
// an elementary field, a character-like structure as a c and any other one with the field put into it.

import "fmt"

// compareStruct is Compare where a or b is a structure.
func compareStruct(ta Type, a any, tb Type, b any) (int, error) {
	switch {
	case Compatible(ta, tb):
		return compareComponents(ta, a.(Struct), b.(Struct))
	case ta.Kind == KindStruct && tb.Kind == KindStruct && sameShape(ta, tb):
		// deep structures whose table components differ in kind or key only: component by component
		return comparePairs(ta, a.(Struct), tb, b.(Struct))
	case ta.Kind == KindStruct && !IsFlat(ta) || tb.Kind == KindStruct && !IsFlat(tb):
	case ta.Kind == KindStruct && tb.Kind == KindStruct:
		// the shorter structure padded to the type of the longer one, as a move pads it
		if structShorter(ta, tb) {
			return compareComponents(tb, moveFragments(ta, a.(Struct), tb), b.(Struct))
		}
		return compareComponents(ta, a.(Struct), moveFragments(tb, b.(Struct), ta))
	case ta.Kind == KindStruct:
		return compareStructField(ta, a.(Struct), tb, b)
	case tb.Kind == KindStruct:
		r, err := compareStructField(tb, b.(Struct), ta, a)
		return -r, err
	}
	panic(fmt.Sprintf("abap: no comparison of %v with %v", ta, tb))
}

// compareComponents compares two values of one structured type component by component, nested structures in turn:
// the first pair that differs decides.
func compareComponents(t Type, a, b Struct) (int, error) { return comparePairs(t, a, t, b) }

// comparePairs compares two structures of the same shape component by component, a table component as a table.
func comparePairs(ta Type, a Struct, tb Type, b Struct) (int, error) {
	for i, c := range ta.Struct.Components {
		r, err := Compare(c.Type, a[i], tb.Struct.Components[i].Type, b[i])
		if r != 0 || err != nil {
			return r, err
		}
	}
	return 0, nil
}

// sameShape reports whether two types are the same apart from the kinds and keys of the tables they hold: compatible
// elementary types, structures with components of the same shape, tables of compatible row types.
func sameShape(a, b Type) bool {
	if a.Kind != b.Kind {
		return false
	}
	switch a.Kind {
	case KindStruct:
		if len(a.Struct.Components) != len(b.Struct.Components) {
			return false
		}
		for i, c := range a.Struct.Components {
			if !sameShape(c.Type, b.Struct.Components[i].Type) {
				return false
			}
		}
		return true
	case KindTable:
		return Compatible(a.Table.Row, b.Table.Row)
	}
	return Compatible(a, b)
}

// compareTables compares two tables whose row types are comparable (docs/spec/comparison.md, "Internal tables"): the
// one with more rows is the greater; with as many rows, the first pair of rows that differs, each table in its own
// order, decides. No row is converted where the numbers of rows differ.
func compareTables(ta Type, a *Table, tb Type, b *Table) (int, error) {
	if a.Len() != b.Len() {
		return cmpInt(int64(a.Len()), int64(b.Len())), nil
	}
	for i, r := range a.rows {
		c, err := Compare(ta.Table.Row, r.Value, tb.Table.Row, b.rows[i].Value)
		if c != 0 || err != nil {
			return c, err
		}
	}
	return 0, nil
}

// structShorter reports whether the flat structured type a is shorter than b. Valid ABAP compares only structures
// whose fragment views are the same over the shorter one, its last fragment possibly the start of the other's at that
// place, so the number of fragments decides and then the length of the last one.
func structShorter(a, b Type) bool {
	fa, fb := fragments(a), fragments(b)
	if len(fa) != len(fb) {
		return len(fa) < len(fb)
	}
	la, lb := fa[len(fa)-1], fb[len(fb)-1]
	if la.class == fragChar || la.class == fragByte {
		return la.length < lb.length
	}
	return len(la.leaves) < len(lb.leaves)
}

// compareStructField compares a flat structure with an elementary field: a character-like structure as a field of type
// c of its length; any other one with a c field at most as long as its first fragment, which is character-like, the
// field put into a structure of its type as a move puts it there.
func compareStructField(ts Type, s Struct, tf Type, f any) (int, error) {
	if isCharStruct(ts) {
		tc, text := CharStructText(ts, s)
		return Compare(tc, text, tf, f)
	}
	r, err := fieldToStruct(tf, f, ts)
	if err != nil {
		return 0, err
	}
	return compareComponents(ts, s, r.(Struct))
}
