package abap

// Field symbols and data references on the generic path.
// A data reference type is REF TO a complete type; a data reference and a field symbol hold the same value, a DataRef,
// which points at the place of a data object: a variable held as any, an element of a Struct for a component, the
// value of a Row for a row of a table. A DataRef to a row or to a component of one knows the row, so that it is no longer
// bound once the row is deleted. Compiled code holds them as typed Go pointers (typed.go).

import (
	byteorder "encoding/binary"
	"fmt"
	"unsafe"
)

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
func RefToVariable(place *any, constant bool) DataRef {
	return DataRef{place: place, constant: constant}
}

// RefToRow points at a row of a table.
func RefToRow(r *Row) DataRef { return DataRef{place: &r.Value, row: r} }

// Component points at component at (a position of the structure's type) of the structure r points at; of a group, at
// is a position of the group's type, so the component of the structure at the place is the one it views.
func (r DataRef) Component(at int) DataRef {
	if r.span != nil {
		at += r.span.First
	}
	s := (*r.place).(Struct)
	var path []int
	if r.row != nil {
		path = append(append(path, r.path...), at)
	}
	return DataRef{place: &s[at], row: r.row, path: path, constant: r.constant}
}

// Group points at the group g of the structure r points at; of a group, g is a group of the group's type
// (GroupType), so the components it spans are taken from those r spans.
func (r DataRef) Group(g Group) DataRef {
	if r.span != nil {
		g.First += r.span.First
	}
	r.span = &g
	return r
}

// spanned calls f with a reference to each component the group r points at spans.
func (r DataRef) spanned(f func(c DataRef) error) error {
	for at := range r.span.Count {
		if err := f(r.Component(at)); err != nil {
			return err
		}
	}
	return nil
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
	if t.Class != "" {
		return nil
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

// The runtime errors of field symbols and data references.
var (
	errFieldSymbolNotAssigned = &RuntimeError{Name: "GETWA_NOT_ASSIGNED", Text: "a field symbol that points at no data object is used"}
	errNullReference          = &RuntimeError{Name: "DATREF_NOT_ASSIGNED", Text: "the initial reference is dereferenced"}
	errReferenceFreed         = &RuntimeError{Name: "SYSTEM_DATA_ALREADY_FREE", Text: "a reference to a deleted row is dereferenced or compared"}
	errReadOnly               = &RuntimeError{Name: "MOVE_TO_LIT_NOTALLOWED_NODATA", Text: "a write into a literal, a constant or a table key that is read only"}
)

// Assigned is the check of a field symbol used as an operand: GETWA_NOT_ASSIGNED where it is not assigned, also where
// the row it pointed at is deleted.
func (r DataRef) Assigned() error {
	if !r.Bound() {
		return errFieldSymbolNotAssigned
	}
	return nil
}

// Deref is the check of dref->*: DATREF_NOT_ASSIGNED for the initial reference, SYSTEM_DATA_ALREADY_FREE for one whose
// row is deleted.
func (r DataRef) Deref() error {
	switch {
	case r.place == nil:
		return errNullReference
	case !r.Bound():
		return errReferenceFreed
	}
	return nil
}

// Writable is the check of a write through r, which is bound: MOVE_TO_LIT_NOTALLOWED_NODATA where r points at a
// literal or a constant, into the primary key of a sorted or hashed table, or into a secondary key that a LOOP over the
// table runs by: a key component, a component of one or a structure holding one, the whole row, or anything of a
// table_line key.
func (r DataRef) Writable() error {
	if r.constant {
		return errReadOnly
	}
	if r.row == nil {
		return nil
	}
	if r.span != nil {
		// a group: the components it spans, not the rest of the structure
		return r.spanned(DataRef.Writable)
	}
	tt := r.row.table.typ
	if tt.Kind != KindStandard && tt.Primary.touches(r.path) {
		return errReadOnly
	}
	for i, k := range tt.Secondary {
		if r.row.table.inUse(i) && k.touches(r.path) {
			return errReadOnly
		}
	}
	return nil
}

// Store writes v, a value of the type r points at, into its place, which keeps its storage: a structure or a table is
// moved into, an elementary value replaced; the secondary keys it reaches are marked stale. r is bound; the error is
// that of Writable.
func (r DataRef) Store(v any) error {
	if err := r.Writable(); err != nil {
		return err
	}
	if r.span != nil {
		// a group: v, a structure of the group's type, written into the components it spans, one by one
		src := v.(Struct)
		return r.spanned(func(c DataRef) error {
			*c.place = moveValue(*c.place, src[0])
			src = src[1:]
			c.written()
			return nil
		})
	}
	*r.place = moveValue(*r.place, v)
	r.written()
	return nil
}

// RefEqual is a = b of data references of the types ta and tb: equal where both are initial, or both point at the same
// place with the same span and compatible types (abenlogexp_rules_operands_ref). A reference to a deleted row cannot
// be compared: SYSTEM_DATA_ALREADY_FREE.
func RefEqual(ta Type, a DataRef, tb Type, b DataRef) (bool, error) {
	if a.place != nil && !a.Bound() || b.place != nil && !b.Bound() {
		return false, errReferenceFreed
	}
	if a.place == nil || b.place == nil {
		return a.place == b.place, nil
	}
	sameSpan := a.span == b.span || a.span != nil && b.span != nil && *a.span == *b.span
	return a.place == b.place && sameSpan && Compatible(ta, tb), nil
}

// appendIdentity appends to b what makes two references of one type equal by RefEqual: the place they point at and the
// group they span, for the key of a hashed table. The place is a Go heap object, which does not move.
func (r DataRef) appendIdentity(b []byte) []byte {
	b = byteorder.BigEndian.AppendUint64(b, uint64(uintptr(unsafe.Pointer(r.place))))
	if r.span == nil {
		return append(b, 0)
	}
	b = append(b, 1)
	b = byteorder.BigEndian.AppendUint32(b, uint32(r.span.First))
	b = byteorder.BigEndian.AppendUint32(b, uint32(r.span.Count))
	b = byteorder.BigEndian.AppendUint32(b, uint32(len(r.span.Name)))
	return append(b, r.span.Name...)
}

// refNotation is the notation of a data reference in the cells: initial, unbound for one whose row is deleted, else
// -> and the value it points at.
func refNotation(t Type, r DataRef) string {
	switch {
	case r.IsInitial():
		return "initial"
	case !r.Bound():
		return "unbound"
	}
	if t.Class != "" {
		return "->" + t.Class
	}
	return "->" + Notation(*t.Ref, r.Value())
}
