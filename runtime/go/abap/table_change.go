package abap

// MODIFY and DELETE on the generic path (docs/spec/table_statements.md, "MODIFY" and "DELETE"): a row given by its
// line number or by the primary key, or the rows a WHERE condition selects, changed in whole or in the components
// TRANSPORTING names, or deleted; DELETE also deletes the rows of an interval and adjacent duplicates. The work area
// comes in as a value of the row type (TableRowFrom); a WHERE condition as a function of a row, which the caller
// builds with the comparison rules (Compare, Operate, IsInitial) and whose operands it has evaluated once before.

import "slices"

// errActiveKeyViolation ends the program where MODIFY would change a component of the primary key of a sorted or a
// hashed table.
var errActiveKeyViolation = &RuntimeError{Name: "ITAB_ACTIVE_KEY_VIOLATION", Text: "a component of an active table key would change"}

// Where is the condition of MODIFY … WHERE and DELETE … WHERE: whether a row, a value of the row type, is selected.
// Its error is the runtime error of a comparison (CONVT_NO_NUMBER, …), which ends the program.
type Where func(row any) (bool, error)

// modifyRow gives the row at position at the work area wa, a value of the row type: as a whole where transporting is
// nil, otherwise the components it names, each into the same component of the row (a subfield into the same
// characters). A sorted or hashed table whose primary key would change ends the program with
// ITAB_ACTIVE_KEY_VIOLATION, the row unchanged; a key component given the value it holds is no change.
func modifyRow(t *Table, at int, wa any, transporting []ReadComponent) error {
	tt := t.typ
	r := t.rows[at]
	v := wa
	if transporting != nil {
		v = copyValue(r.Value)
		for _, c := range transporting {
			v = transportPart(tt.Row, v, wa, c)
		}
	}
	if tt.Kind != KindStandard && compareRows(tt.Row, tt.Primary, r.Value, v) != 0 {
		return errActiveKeyViolation
	}
	r.Value = moveValue(r.Value, v)
	for i, ix := range t.secondary {
		// the key components may have changed: MODIFY updates a unique key directly, a non-unique one lazily
		if !ix.stale {
			ix.stale, ix.sorted, ix.hash = true, nil, nil
			if tt.Secondary[i].Unique {
				t.SecondaryIndex(i)
			}
		}
	}
	return nil
}

// TableModifyIndex is MODIFY t FROM wa INDEX n [TRANSPORTING …], for a standard or a sorted table: row n takes wa, a
// value of the row type, as modifyRow gives it. It returns sy-subrc, 4 where n is beyond the last row and nothing
// changes; an n of 0 or less ends the program with TABLE_INVALID_INDEX.
func TableModifyIndex(t *Table, n int32, wa any, transporting []ReadComponent) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.rows)) {
		return 4, nil
	}
	return 0, modifyRow(t, int(n-1), wa, transporting)
}

// TableModifyIndexFrom is TableModifyIndex for a work area v of type src, converted to the row type (TableRowFrom)
// only where row n exists: an n of 0 or less ends the program with TABLE_INVALID_INDEX and an n beyond the last row
// gives sy-subrc 4, whatever v holds.
func TableModifyIndexFrom(t *Table, n int32, src Type, v any, transporting []ReadComponent) (int32, error) {
	if n < 1 || int64(n) > int64(len(t.rows)) {
		return TableModifyIndex(t, n, nil, transporting)
	}
	wa, err := TableRowFrom(src, v, t.typ.Row)
	if err != nil {
		return 0, err
	}
	return TableModifyIndex(t, n, wa, transporting)
}

// TableModifyKey is MODIFY TABLE t FROM wa [TRANSPORTING …]: the first row whose primary key equals that of wa, as
// READ TABLE … FROM wa finds it (the first row of a standard table with an empty key), takes wa as modifyRow gives it.
// It returns sy-subrc, 4 where there is no such row. A key whose components are all initial is a key as any other.
func TableModifyKey(t *Table, wa any, transporting []ReadComponent) (int32, error) {
	res := TableFindFrom(t, wa)
	if res.At < 0 {
		return 4, nil
	}
	return 0, modifyRow(t, res.At, wa, transporting)
}

// TableModifyWhere is MODIFY t FROM wa TRANSPORTING … WHERE cond: every row cond selects, in the order of the table,
// takes the components named from wa. It returns sy-subrc, 0 where a row was changed, 4 otherwise.
func TableModifyWhere(t *Table, wa any, transporting []ReadComponent, where Where) (int32, error) {
	subrc := int32(4)
	for at := range t.rows {
		ok, err := where(t.rows[at].Value)
		if err != nil {
			return subrc, err
		}
		if !ok {
			continue
		}
		if err := modifyRow(t, at, wa, transporting); err != nil {
			return subrc, err
		}
		subrc = 0
	}
	return subrc, nil
}

// TableDeleteKey is DELETE TABLE t WITH TABLE KEY …: key holds the values of the primary key's components, in the
// order of the key definition, each of its component's type. The first row of that key, as READ TABLE … WITH TABLE
// KEY finds it, is deleted. It returns sy-subrc, 4 where there is no such row.
func TableDeleteKey(t *Table, key []any) int32 {
	return deleteFound(t, TableFindKey(t, key))
}

// TableDeleteFrom is DELETE TABLE t FROM wa: TableDeleteKey with the key of wa, a value of the row type; the first row
// of a standard table with an empty key.
func TableDeleteFrom(t *Table, wa any) int32 {
	return deleteFound(t, TableFindFrom(t, wa))
}

// deleteFound deletes the row a search found and returns sy-subrc, 4 where it found none.
func deleteFound(t *Table, res ReadResult) int32 {
	if res.At < 0 {
		return 4
	}
	t.removeRow(res.At)
	return 0
}

// TableDeleteLines is DELETE t [FROM idx1] [TO idx2] [STEP n] [WHERE cond]: the rows from row idx1, or the first, up
// to row idx2, or the last, every n-th from the first of them, that cond selects (every one without a condition), in
// the order of the table. An idx1 or idx2 of 0 or less ends the program with TABLE_INVALID_INDEX, also with WHERE; an
// n of 0 or less with ITAB_ILLEGAL_STEP_SIZE. The condition is applied to every row before any is deleted. It returns
// sy-subrc, 0 where a row was deleted, 4 otherwise.
func TableDeleteLines(t *Table, iv Interval, where Where) (int32, error) {
	if iv.HasFrom && iv.From < 1 || iv.HasTo && iv.To < 1 {
		return 0, errInvalidIndex
	}
	if iv.HasStep && iv.Step < 1 {
		return 0, errIllegalStep
	}
	from, to, step := 1, len(t.rows), 1
	if iv.HasFrom {
		from = int(iv.From)
	}
	if iv.HasTo && int(iv.To) < to {
		to = int(iv.To)
	}
	if iv.HasStep {
		step = int(iv.Step)
	}
	var gone []int
	for i := from; i <= to; i += step {
		if where != nil {
			ok, err := where(t.rows[i-1].Value)
			if err != nil {
				return 4, err
			}
			if !ok {
				continue
			}
		}
		gone = append(gone, i-1)
	}
	for _, at := range slices.Backward(gone) {
		t.removeRow(at)
	}
	if len(gone) == 0 {
		return 4, nil
	}
	return 0, nil
}

// TableDeleteAdjacent is DELETE ADJACENT DUPLICATES FROM t [COMPARING …]: of each run of rows next to each other in
// the order of the table that equal the first row of the run in the components compared, all but the first are
// deleted. Compared are the components named (comps, a subfield as a field of its length), the whole row for
// COMPARING ALL FIELDS (all), and without COMPARING the components of the primary key; a standard table with an empty
// key compares the whole row where the row type is elementary and deletes nothing where it is a structure. It returns
// sy-subrc, 0 where a row was deleted, 4 otherwise.
func TableDeleteAdjacent(t *Table, comps []ReadComponent, all bool) int32 {
	tt := t.typ
	if comps == nil && !all {
		switch {
		case len(tt.Primary.Components) > 0:
			for _, path := range tt.Primary.Components {
				comps = append(comps, ReadComponent{Path: path})
			}
		case tt.Row.Kind == KindStruct:
			return 4
		default:
			all = true
		}
	}
	same := func(a, b any) bool {
		if all {
			return compareSame(tt.Row, a, b) == 0
		}
		for _, c := range comps {
			ct, x := freePart(tt.Row, a, c)
			_, y := freePart(tt.Row, b, c)
			if compareSame(ct, x, y) != 0 {
				return false
			}
		}
		return true
	}
	subrc := int32(4)
	for at := 1; at < len(t.rows); {
		if same(t.rows[at-1].Value, t.rows[at].Value) {
			t.removeRow(at)
			subrc = 0
			continue
		}
		at++
	}
	return subrc
}
