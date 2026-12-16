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
// ITAB_ACTIVE_KEY_VIOLATION, the row unchanged; a key component given the value it holds is no change there. Where a LOOP
// over t runs by a secondary key, writing a component of that key ends it the same way, whatever the value. A unique secondary key is updated with the row, and a duplicate ends the
// program with ITAB_DUPLICATE_KEY; a non-unique one is marked stale.
func modifyRow(t *Table, at int, wa any, transporting []ReadComponent) error {
	tt := t.typ
	r := t.rows[at]
	v := wa
	for i, k := range tt.Secondary {
		if t.inUse(i) && (transporting == nil ||
			slices.ContainsFunc(transporting, func(c ReadComponent) bool { return k.touches(c.Path) })) {
			return errActiveKeyViolation
		}
	}
	if transporting != nil {
		v = copyValue(r.Value)
		for _, c := range transporting {
			v = transportPart(tt.Row, v, wa, c)
		}
	}
	if tt.Kind != KindStandard && compareRows(tt.Row, tt.Primary, r.Value, v) != 0 {
		return errActiveKeyViolation
	}
	var changed []int
	for i, k := range tt.Secondary {
		if compareRows(tt.Row, k, r.Value, v) != 0 {
			changed = append(changed, i)
		}
	}
	if t.duplicate(v, r) {
		return errDuplicateKey
	}
	r.Value = moveValue(r.Value, v)
	for _, i := range changed {
		t.markStale(i)
		if tt.Secondary[i].Unique {
			t.SecondaryIndex(i)
		}
	}
	return nil
}

// TableModifyIndex is MODIFY t FROM wa INDEX n [TRANSPORTING …], for a standard or a sorted table: row n takes wa, a
// value of the row type, as modifyRow gives it. It returns sy-subrc, 4 where n is beyond the last row and nothing
// changes; an n of 0 or less ends the program with TABLE_INVALID_INDEX.
func TableModifyIndex(t *Table, n int32, wa any, transporting []ReadComponent) (int32, error) {
	return TableModifyIndexBy(t, 0, n, wa, transporting)
}

// TableModifyIndexBy is MODIFY t FROM wa INDEX n USING KEY key …: the row with the line number n in the index of the key.
func TableModifyIndexBy(t *Table, key int, n int32, wa any, transporting []ReadComponent) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	rows := t.keyRows(key)
	if int64(n) > int64(len(rows)) {
		return 4, nil
	}
	return 0, modifyRow(t, t.position(rows[n-1]), wa, transporting)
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
	return TableModifyKeyBy(t, 0, wa, transporting)
}

// TableModifyKeyBy is MODIFY TABLE t FROM wa USING KEY key …: the first row in the order of that key whose key equals
// wa's.
func TableModifyKeyBy(t *Table, key int, wa any, transporting []ReadComponent) (int32, error) {
	res := TableFindFromBy(t, key, wa)
	if res.At < 0 {
		return 4, nil
	}
	return 0, modifyRow(t, res.At, wa, transporting)
}

// TableModifyWhere is MODIFY t FROM wa TRANSPORTING … WHERE cond: every row cond selects, in the order of the table,
// takes the components named from wa. It returns sy-subrc, 0 where a row was changed, 4 otherwise.
func TableModifyWhere(t *Table, wa any, transporting []ReadComponent, where Where) (int32, error) {
	return TableModifyWhereBy(t, 0, wa, transporting, where)
}

// TableModifyWhereBy is MODIFY t FROM wa USING KEY key TRANSPORTING … WHERE cond: the rows in the order of the key.
func TableModifyWhereBy(t *Table, key int, wa any, transporting []ReadComponent, where Where) (int32, error) {
	subrc := int32(4)
	for _, r := range slices.Clone(t.keyRows(key)) {
		ok, err := where(r.Value)
		if err != nil {
			return subrc, err
		}
		if !ok {
			continue
		}
		if err := modifyRow(t, t.position(r), wa, transporting); err != nil {
			return subrc, err
		}
		subrc = 0
	}
	return subrc, nil
}

// TableDeleteKey is DELETE TABLE t WITH TABLE KEY …: values holds the values of the primary key's components, in the
// order of the key definition, each of its component's type. The first row of that key, as READ TABLE … WITH TABLE
// KEY finds it, is deleted. It returns sy-subrc, 4 where there is no such row.
func TableDeleteKey(t *Table, values []any) (int32, error) { return TableDeleteKeyBy(t, 0, values) }

// TableDeleteKeyBy is DELETE TABLE t WITH TABLE KEY name COMPONENTS …, the row as TableFindKeyBy finds it.
func TableDeleteKeyBy(t *Table, key int, values []any) (int32, error) {
	return deleteFound(t, TableFindKeyBy(t, key, values))
}

// TableDeleteFrom is DELETE TABLE t FROM wa: TableDeleteKey with the key of wa, a value of the row type; the first row
// of a standard table with an empty key.
func TableDeleteFrom(t *Table, wa any) (int32, error) { return TableDeleteFromBy(t, 0, wa) }

// TableDeleteFromBy is DELETE TABLE t FROM wa USING KEY key, the row as TableFindFromBy finds it.
func TableDeleteFromBy(t *Table, key int, wa any) (int32, error) {
	return deleteFound(t, TableFindFromBy(t, key, wa))
}

// deleteFound deletes the row a search found and returns sy-subrc, 4 where it found none.
func deleteFound(t *Table, res ReadResult) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	if res.At < 0 {
		return 4, nil
	}
	t.removeRow(res.At)
	return 0, nil
}

// TableDeleteLines is DELETE t [FROM idx1] [TO idx2] [STEP n] [WHERE cond]: the rows from row idx1, or the first, up
// to row idx2, or the last, every n-th from the first of them, that cond selects (every one without a condition), in
// the order of the table. An idx1 or idx2 of 0 or less ends the program with TABLE_INVALID_INDEX, also with WHERE; an
// n of 0 or less with ITAB_ILLEGAL_STEP_SIZE. The condition is applied to every row before any is deleted. It returns
// sy-subrc, 0 where a row was deleted, 4 otherwise.
func TableDeleteLines(t *Table, iv Interval, where Where) (int32, error) {
	return TableDeleteLinesBy(t, 0, iv, where)
}

// TableDeleteLinesBy is DELETE t USING KEY key [FROM idx1] [TO idx2] [STEP n] [WHERE cond]: TableDeleteLines over the
// rows in the order of the key, idx1 and idx2 line numbers in its index.
func TableDeleteLinesBy(t *Table, key int, iv Interval, where Where) (int32, error) {
	if iv.HasFrom && iv.From < 1 || iv.HasTo && iv.To < 1 {
		return 0, errInvalidIndex
	}
	if iv.HasStep && iv.Step < 1 {
		return 0, errIllegalStep
	}
	rows := t.keyRows(key)
	from, to, step := 1, len(rows), 1
	if iv.HasFrom {
		from = int(iv.From)
	}
	if iv.HasTo && int(iv.To) < to {
		to = int(iv.To)
	}
	if iv.HasStep {
		step = int(iv.Step)
	}
	var gone []*Row
	for i := from; i <= to; i += step {
		if where != nil {
			ok, err := where(rows[i-1].Value)
			if err != nil {
				return 4, err
			}
			if !ok {
				continue
			}
		}
		gone = append(gone, rows[i-1])
	}
	if where == nil || len(gone) > 0 {
		if err := t.grouped(); err != nil {
			return 0, err
		}
	}
	for _, r := range slices.Backward(gone) {
		t.removeRow(t.position(r))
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
func TableDeleteAdjacent(t *Table, comps []ReadComponent, all bool) (int32, error) {
	return TableDeleteAdjacentBy(t, 0, comps, all)
}

// TableDeleteAdjacentBy is DELETE ADJACENT DUPLICATES FROM t USING KEY key [COMPARING …]: the runs of rows in the order
// of the key, compared without COMPARING by its components.
func TableDeleteAdjacentBy(t *Table, key int, comps []ReadComponent, all bool) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	tt, k := t.typ, t.typ.KeyByNumber(key)
	if comps == nil && !all {
		switch {
		case len(k.Components) > 0:
			for _, path := range k.Components {
				comps = append(comps, ReadComponent{Path: path})
			}
		case tt.Row.Kind == KindStruct:
			return 4, nil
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
	var first *Row // of the run
	for _, r := range slices.Clone(t.keyRows(key)) {
		if first != nil && same(first.Value, r.Value) {
			t.removeRow(t.position(r))
			subrc = 0
			continue
		}
		first = r
	}
	return subrc, nil
}
