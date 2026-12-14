package abap

// MOVE-CORRESPONDING on the generic path (docs/spec/corresponding.md): components assigned by name, structures
// resolved down to the lowest common level, tables row by row.

import (
	"fmt"
	"slices"
)

// errDuplicateKey ends the program where rows put into a table as a block give a unique key a duplicate.
var errDuplicateKey = &RuntimeError{Name: "ITAB_DUPLICATE_KEY", Text: "a block of rows gave a unique table key a duplicate"}

// MoveCorresponding is MOVE-CORRESPONDING src TO dst [EXPANDING NESTED TABLES] [KEEPING TARGET LINES], src and dst
// two structures or two tables: dst, the storage of the target (a Struct or a *Table), takes the components of src
// of the same name. It returns the exception of a component that does not convert, dst holding what was assigned up
// to it, or the runtime error that ends the program.
func MoveCorresponding(srcType Type, src any, dstType Type, dst any, expanding, keeping bool) error {
	switch {
	case srcType.Kind == KindStruct && dstType.Kind == KindStruct:
		return correspondingStruct(srcType, src.(Struct), dstType, dst.(Struct), expanding, keeping)
	case srcType.Kind == KindTable && dstType.Kind == KindTable:
		return correspondingTable(srcType, src.(*Table), dstType, dst.(*Table), expanding, keeping)
	}
	panic(fmt.Sprintf("abap: MOVE-CORRESPONDING from %v to %v", srcType, dstType))
}

// correspondingStruct assigns the components of src to those of dst of the same name, in the order of the
// components of dst. Two structured components are resolved in turn; two table components are moved as a whole, or
// with EXPANDING row by row (kept as they are where the source table has no row), or with KEEPING TARGET LINES
// appended to; any other pair is a move.
func correspondingStruct(srcType Type, src Struct, dstType Type, dst Struct, expanding, keeping bool) error {
	for j, dc := range dstType.Struct.Components {
		i := srcType.Struct.component(dc.Name)
		if i < 0 {
			continue
		}
		sc := srcType.Struct.Components[i]
		var err error
		switch {
		case sc.Type.Kind == KindStruct && dc.Type.Kind == KindStruct:
			err = correspondingStruct(sc.Type, src[i].(Struct), dc.Type, dst[j].(Struct), expanding, keeping)
		case sc.Type.Kind == KindTable && dc.Type.Kind == KindTable && expanding:
			if s := src[i].(*Table); s.Len() > 0 {
				err = correspondingTable(sc.Type, s, dc.Type, dst[j].(*Table), true, keeping)
			}
		case sc.Type.Kind == KindTable && dc.Type.Kind == KindTable && keeping:
			err = appendConverted(sc.Type, src[i].(*Table), dc.Type, dst[j].(*Table))
		default:
			err = moveComponent(sc.Type, src[i], dc.Type, dst, j)
		}
		if err != nil {
			return err
		}
	}
	return nil
}

// moveComponent is the move of v, of type src, into component j of dst, of type dstType: a structure or a table
// written into its storage, an elementary component replaced; the component left as the move leaves it on an
// exception.
func moveComponent(src Type, v any, dstType Type, dst Struct, j int) error {
	r, err := Convert(src, v, dstType)
	if r != nil {
		dst[j] = moveValue(dst[j], r)
	}
	return err
}

// correspondingTable is MOVE-CORRESPONDING between tables: where the row types have a component name in common (a row
// that is no structure is one component of a name all such rows share), dst is cleared unless keeping, and gets a row
// per row of src, in the order of src, each an initial row taking the components of the source row by name; the rows
// go in by the key of dst as a block. A conversion error stops the assignment, the rows behind it stay initial, and
// the rows still go in. A table moved into itself changes nothing.
func correspondingTable(srcType Type, src *Table, dstType Type, dst *Table, expanding, keeping bool) error {
	sr, dr := srcType.Table.Row, dstType.Table.Row
	if src == dst || !shareName(sr, dr) {
		return nil
	}
	if !keeping {
		if err := ClearTable(dst); err != nil {
			return err
		}
	}
	rows := make([]any, src.Len())
	var failed error
	for k, r := range src.rows {
		row := Initial(dr)
		if failed == nil {
			failed = correspondingRow(sr, r.Value, dr, &row, expanding)
		}
		rows[k] = row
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

// correspondingRow assigns a source row v of type src to the initial row *row of type dst, which shareName passes:
// structures by name, other rows as one component (tables of rows with EXPANDING row by row, otherwise a move).
func correspondingRow(src Type, v any, dst Type, row *any, expanding bool) error {
	switch {
	case src.Kind == KindStruct:
		return correspondingStruct(src, v.(Struct), dst, (*row).(Struct), expanding, false)
	case src.Kind == KindTable && dst.Kind == KindTable && expanding:
		return correspondingTable(src, v.(*Table), dst, (*row).(*Table), true, false)
	}
	r, err := Convert(src, v, dst)
	if r != nil {
		*row = moveValue(*row, r)
	}
	return err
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
