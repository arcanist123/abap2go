package abap

// Field symbols and data references on the generic path (docs/spec/storage.md, "Field symbols and data references").
// A data reference type is REF TO a complete type; a data reference and a field symbol hold the same value, a DataRef,
// which points at the place of a data object: a variable held as any, an element of a Struct for a component, the
// value of a Row for a row of a table. A DataRef to a row or to a component of one knows the row, so that it is no longer
// bound once the row is deleted. Compiled code holds them as typed Go pointers (typed.go).

import "fmt"

// DataRef is the value of a data reference and of a field symbol: the place it points at, nil for the initial reference
// and an unassigned field symbol; the table row the place lies in and the component positions from the row to the
// place; for a group (INCLUDE … AS name) the components it spans in the structure at the place; and whether the place
// is a constant, which a write through the reference must not change.
type DataRef struct {
	place    *any
	row      *Row
	path     []int
	span     *Group
	constant bool
}

// RefType is REF TO t.
func RefType(t Type) Type { return Type{Kind: KindRef, Ref: &t} }

// RefToVariable points at a variable held as any, a constant where constant is set.
func RefToVariable(place *any, constant bool) DataRef { return DataRef{place: place, constant: constant} }

// RefToRow points at a row of a table.
func RefToRow(r *Row) DataRef { return DataRef{place: &r.Value, row: r} }

// Component points at component at (a position of the structure's type) of the structure r points at.
func (r DataRef) Component(at int) DataRef {
	s := (*r.place).(Struct)
	var path []int
	if r.row != nil {
		path = append(append(path, r.path...), at)
	}
	return DataRef{place: &s[at], row: r.row, path: path, constant: r.constant}
}

// Group points at the group g of the structure r points at.
func (r DataRef) Group(g Group) DataRef {
	r.span = &g
	return r
}

// Bound reports whether r points at a data object: IS BOUND of a reference, IS ASSIGNED of a field symbol. A
// reference to a row that was deleted is not bound.
func (r DataRef) Bound() bool { return r.place != nil && (r.row == nil || r.row.In()) }

// IsInitial reports whether r is the initial reference: IS INITIAL of a reference, also of one whose row was deleted.
func (r DataRef) IsInitial() bool { return r.place == nil }

// Value is the value r points at, for a group a structure of the components it spans; r is bound.
func (r DataRef) Value() any {
	if r.span != nil {
		return (*r.place).(Struct)[r.span.First : r.span.First+r.span.Count]
	}
	return *r.place
}

// checkRef: the initial reference, or a place holding a value of the referenced type, with a row that is deleted or
// a row of its table, and a path that leads from the row to the place.
func checkRef(t Type, v any) error {
	r, ok := v.(DataRef)
	if !ok {
		return fmt.Errorf("%v: a value of Go type %T", t, v)
	}
	if r.place == nil {
		if r.row != nil || r.path != nil || r.span != nil || r.constant {
			return fmt.Errorf("%v: the initial reference with a row, path, group or constant", t)
		}
		return nil
	}
	if r.span != nil {
		s, ok := (*r.place).(Struct)
		if !ok || r.span.First < 0 || r.span.Count < 1 || r.span.First+r.span.Count > len(s) {
			return fmt.Errorf("%v: a group outside its structure", t)
		}
	}
	if r.row == nil {
		if r.path != nil {
			return fmt.Errorf("%v: a path without a row", t)
		}
	} else {
		if r.row.table != nil && !r.row.table.holds(r.row) {
			return fmt.Errorf("%v: a row not in its table", t)
		}
		p := &r.row.Value
		for _, at := range r.path {
			s, ok := (*p).(Struct)
			if !ok || at < 0 || at >= len(s) {
				return fmt.Errorf("%v: a path that leaves the row", t)
			}
			p = &s[at]
		}
		if p != r.place {
			return fmt.Errorf("%v: a path that does not lead to the place", t)
		}
	}
	if err := CheckValue(*t.Ref, r.Value()); err != nil {
		return fmt.Errorf("the data object pointed at: %w", err)
	}
	return nil
}

// holds reports whether r is a row of the table.
func (t *Table) holds(r *Row) bool {
	for _, x := range t.rows {
		if x == r {
			return true
		}
	}
	return false
}
