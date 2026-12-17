package abap

// MOVE-CORRESPONDING and the component operator CORRESPONDING on the generic path (docs/spec/corresponding.md):
// components assigned by name, or as a mapping says, structures resolved down to the lowest common level, tables row by
// row.

import (
	"fmt"
	"slices"
)

// errDuplicateKey ends the program where rows put into a table as a block give a unique key a duplicate.
var errDuplicateKey = &RuntimeError{Name: "ITAB_DUPLICATE_KEY", Text: "a block of rows gave a unique table key a duplicate"}

// errCorrespondingSelf ends the program where CORRESPONDING with a mapping is built in the data object it reads.
var errCorrespondingSelf = &RuntimeError{Name: "CORRESPONDING_SELF", Text: "a component mapping reads the data object it writes"}

// Correspondence is how the components of two structures, or of the rows of two tables, are assigned: the additions of
// CORRESPONDING and of one level of its mapping.
type Correspondence struct {
	// Deep is DEEP and EXPANDING NESTED TABLES: nested tables are assigned row by row by the same rules, not moved.
	Deep bool
	// Appending is APPENDING and KEEPING TARGET LINES: nested tables of a structure keep their rows.
	Appending bool
	// Discard is DISCARDING DUPLICATES: rows are inserted one by one, and one that gives a unique key a duplicate is not.
	Discard bool
	// Mapped is set where the level has a MAPPING or an EXCEPT.
	Mapped bool
	Pairs  []MappedComponent
	// Except is the components of the target that are not assigned by name; with ExceptAll none is.
	Except    []string
	ExceptAll bool
}

// MappedComponent is an element of MAPPING: Target = Source [DEFAULT …], Target = DEFAULT … with Source empty, or with
// the mapping Nested of two structures or two tables. Default is a value of the type of the target, evaluated before.
type MappedComponent struct {
	Target, Source string
	HasDefault     bool
	Default        any
	Nested         *Correspondence
}

// byName is the assignment of everything below a level with a mapping that has none of its own.
var byName = &Correspondence{Deep: true}

// below is how the components of components are assigned that have no mapping of their own.
func (c *Correspondence) below() *Correspondence {
	if c.Mapped {
		return byName
	}
	return c
}

// pair is what component name of the target takes: an element of the mapping, the source component of the same name, or
// nothing.
func (c *Correspondence) pair(name string) (p MappedComponent, ok bool) {
	for _, p := range c.Pairs {
		if p.Target == name {
			return p, true
		}
	}
	if c.ExceptAll || slices.Contains(c.Except, name) {
		return p, false
	}
	return MappedComponent{Target: name, Source: name}, true
}

// MoveCorresponding is MOVE-CORRESPONDING src TO dst [EXPANDING NESTED TABLES] [KEEPING TARGET LINES], src and dst
// two structures or two tables: dst, the storage of the target (a Struct or a *Table), takes the components of src
// of the same name. It returns the exception of a component that does not convert, dst holding what was assigned up
// to it, or the runtime error that ends the program.
func MoveCorresponding(srcType Type, src any, dstType Type, dst any, expanding, keeping bool) error {
	c := &Correspondence{Deep: expanding, Appending: keeping}
	switch {
	case srcType.Kind == KindStruct && dstType.Kind == KindStruct:
		return correspondingStruct(srcType, src, dstType, RefToVariable(&dst, false), c, keeping)
	case srcType.Kind == KindTable && dstType.Kind == KindTable:
		return correspondingTable(srcType, src.(*Table), dstType, dst.(*Table), c, keeping)
	}
	panic(fmt.Sprintf("abap: MOVE-CORRESPONDING from %v to %v", srcType, dstType))
}

// CorrespondingStart initialises the data object r, of type t, for CORRESPONDING without BASE that is built in it, and
// returns what ends the construction; src is the operand, copied where copied is set because it is the target itself. A
// table that is its own operand under another name keeps its rows. A LOOP over the table allows no other operand.
func CorrespondingStart(r DataRef, t Type, src any, copied bool) (func(), error) {
	if t.Kind == KindTable {
		tab := r.Value().(*Table)
		if src == any(tab) {
			return func() {}, nil
		}
		if !copied && len(tab.loops) > 0 {
			return nil, errTableFreeInLoop
		}
	}
	return ConstructStart(r, t)
}

// Corresponding assigns the operand src of CORRESPONDING, of type srcType, to the data object r of type t, which holds
// the start value: the components of a structure, or a row for each row of a table behind those r holds. The error is
// the exception of a component that does not convert, or the runtime error that ends the program.
func Corresponding(srcType Type, src any, t Type, r DataRef, c *Correspondence) error {
	if c.Mapped && sameObject(src, r.Value()) {
		return errCorrespondingSelf
	}
	if t.Kind == KindTable {
		defer r.written()
		return correspondingTable(srcType, src.(*Table), t, r.Value().(*Table), c, true)
	}
	// DISCARDING DUPLICATES is for a table and the tables in its rows only
	top := *c
	top.Discard = false
	return correspondingStruct(srcType, src, t, r, &top, c.Appending)
}

// sameObject reports whether two structures or tables are the same data object.
func sameObject(a, b any) bool {
	if x, ok := a.(Struct); ok {
		y, ok := b.(Struct)
		return ok && len(x) == len(y) && len(x) > 0 && &x[0] == &y[0]
	}
	return a == b
}

// sourceComponent is the component name of a value v of type t; of one that is no structure, table_line is the value.
func sourceComponent(t Type, v any, name string) (Type, any, bool) {
	if t.Kind != KindStruct {
		return t, v, name == "table_line"
	}
	i := t.Struct.component(name)
	if i < 0 {
		return t, nil, false
	}
	return t.Struct.Components[i].Type, v.(Struct)[i], true
}

// correspondingStruct assigns the components of src, or the whole of a row that is no structure, to those of the
// structure dst points at, in the order of the components of dst. Two structured components are resolved in turn; two
// table components are moved as a whole, or with Deep row by row (kept as they are where the source table has no row),
// or with appending added to; any other pair is a move.
func correspondingStruct(srcType Type, src any, dstType Type, dst DataRef, c *Correspondence, appending bool) error {
	for j, dc := range dstType.Struct.Components {
		p, ok := c.pair(dc.Name)
		if !ok {
			continue
		}
		st, v, found := sourceComponent(srcType, src, p.Source)
		at := dst.Component(j)
		if p.HasDefault && (!found || IsInitial(st, v)) {
			if err := at.Store(copyValue(p.Default)); err != nil {
				return err
			}
			continue
		}
		if !found {
			continue
		}
		sub := p.Nested
		if sub == nil {
			sub = c.below()
		}
		deep := c.Deep || c.Mapped
		var err error
		switch {
		case st.Kind == KindStruct && dc.Type.Kind == KindStruct:
			err = correspondingStruct(st, v, dc.Type, at, sub, appending)
		case st.Kind == KindTable && dc.Type.Kind == KindTable && (deep || appending):
			if err = at.Writable(); err != nil {
				return err
			}
			s, d := v.(*Table), at.Value().(*Table)
			if !deep {
				err = appendConverted(st, s, dc.Type, d)
			} else if s.Len() > 0 {
				err = correspondingTable(st, s, dc.Type, d, sub, appending)
			}
			at.written()
		default:
			err = moveInto(st, v, dc.Type, at)
		}
		if err != nil {
			return err
		}
	}
	return nil
}

// moveInto is the move of v, of type src, into the data object at of type dst, which an exception leaves as the move
// leaves it.
func moveInto(src Type, v any, dst Type, at DataRef) error {
	r, err := Convert(src, v, dst)
	if r != nil {
		if serr := at.Store(r); serr != nil {
			return serr
		}
	}
	return err
}

// correspondingTable assigns the rows of src to new rows of dst: nothing where no component has a partner (shareName)
// and there is no mapping; otherwise dst is cleared unless keeping, and gets a row per row of src, in the order of src,
// each an initial row taking the components of the source row; the rows go in by the key of dst as a block. A conversion
// error stops the assignment, the rows behind it stay initial, and the rows still go in. With Discard each row is
// inserted by itself, a duplicate is not, and a conversion error ends it behind the row it is raised in. A table moved
// into itself changes nothing.
func correspondingTable(srcType Type, src *Table, dstType Type, dst *Table, c *Correspondence, keeping bool) error {
	sr, dr := srcType.Table.Row, dstType.Table.Row
	if src == dst || !c.Mapped && !shareName(sr, dr) {
		return nil
	}
	if !keeping {
		if err := ClearTable(dst); err != nil {
			return err
		}
	}
	rows := make([]any, 0, src.Len())
	var failed error
	for _, r := range src.rows {
		row := Initial(dr)
		if failed == nil {
			failed = correspondingRow(sr, r.Value, dr, &row, c)
		}
		if !c.Discard {
			rows = append(rows, row)
			continue
		}
		if err := ConstructRow(dst, row); err != nil && err != error(errItabDuplicateKey) {
			return err
		}
		if failed != nil {
			return failed
		}
	}
	if err := insertBlock(dst, rows); err != nil {
		return err
	}
	return failed
}

// shareName reports whether two row types have a component name in common: two structures a component of the same
// name, two rows that are no structures always; a structure and a row that is none never.
func shareName(a, b Type) bool {
	if (a.Kind == KindStruct) != (b.Kind == KindStruct) {
		return false
	}
	if a.Kind != KindStruct {
		return true
	}
	for _, c := range b.Struct.Components {
		if a.Struct.component(c.Name) >= 0 {
			return true
		}
	}
	return false
}

// correspondingRow assigns a source row v of type src to the initial row *row of type dst: to a structure by name or by
// the mapping, to another row as one component (tables of rows with Deep row by row, otherwise a move).
func correspondingRow(src Type, v any, dst Type, row *any, c *Correspondence) error {
	switch {
	case dst.Kind == KindStruct:
		return correspondingStruct(src, v, dst, RefToVariable(row, false), c, false)
	case src.Kind == KindTable && dst.Kind == KindTable && c.Deep:
		return correspondingTable(src, v.(*Table), dst, (*row).(*Table), c, false)
	}
	return moveInto(src, v, dst, RefToVariable(row, false))
}

// appendConverted puts the rows of src, converted to the row type of dst, into dst as a block.
func appendConverted(srcType Type, src *Table, dstType Type, dst *Table) error {
	rows := make([]any, src.Len())
	for k, r := range src.rows {
		v, err := Convert(srcType.Table.Row, r.Value, dstType.Table.Row)
		if err != nil {
			return err
		}
		rows[k] = copyValue(v)
	}
	return insertBlock(dst, rows)
}

// convertTable is the move of a table into a table of another type (docs/spec/tables.md, "Moves"): a table of the
// target type with each row of the source, a copy where the row types are compatible and converted by the rules of
// the row types where they are not, put in as a block. An exception of a row's conversion leaves the target with
// the rows converted before it and is raised then; a runtime error ends the program.
func convertTable(src Type, v *Table, dst Type) (any, error) {
	t := NewTable(dst)
	compatible := Compatible(src.Table.Row, dst.Table.Row)
	rows := make([]any, 0, v.Len())
	var failed error
	for _, r := range v.rows {
		if compatible {
			rows = append(rows, copyValue(r.Value))
			continue
		}
		row, err := Convert(src.Table.Row, r.Value, dst.Table.Row)
		if err != nil {
			if _, ok := err.(*Exception); !ok {
				return nil, err
			}
			failed = err
			break
		}
		rows = append(rows, row)
	}
	if err := insertBlock(t, rows); err != nil {
		return nil, err
	}
	t.converted = true
	return t, failed
}

// insertBlock puts rows, values the table then owns, into t as a block: a standard or a hashed table appends them in
// their order; a sorted table puts each where its key belongs, the rows of the block in their order and in front of
// the rows of an equal key that t held before. A unique key that would hold a duplicate ends the program, and nothing
// is inserted.
func insertBlock(t *Table, rows []any) error {
	tt := t.typ
	if tt.Primary.Unique {
		seen := map[string]bool{}
		for _, r := range t.rows {
			seen[encodeKey(tt.Row, tt.Primary, r.Value)] = true
		}
		for _, v := range rows {
			k := encodeKey(tt.Row, tt.Primary, v)
			if seen[k] {
				return errDuplicateKey
			}
			seen[k] = true
		}
	}
	if tt.Kind != KindSorted {
		for _, v := range rows {
			if err := t.put(len(t.rows), v, true); err != nil {
				return err
			}
		}
		return nil
	}
	sorted := make([]int, len(rows))
	for k := range sorted {
		sorted[k] = k
	}
	slices.SortStableFunc(sorted, func(a, b int) int { return compareRows(tt.Row, tt.Primary, rows[a], rows[b]) })
	// from the last: each goes in front of every row of an equal key, those of the block inserted before it included; the
	// insertion numbers are those of the order of the block, which the secondary keys order equal rows by
	first := t.next
	defer func() { t.next = first + int64(len(rows)) }()
	for _, k := range slices.Backward(sorted) {
		t.next = first + int64(k)
		if err := t.put(lowerBound(tt, t, rows[k]), rows[k], true); err != nil {
			return err
		}
	}
	return nil
}
