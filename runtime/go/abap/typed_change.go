package abap

// MODIFY and DELETE in compiled code, on both forms of a table
// (Tab): what table_change.go does on the generic path. A row given by its line number comes from RowAt, one given by
// the primary key from the Read functions of typed_read.go, the search READ TABLE … FROM wa uses; the compiled code
// then gives it the work area (PutRow) or the components TRANSPORTING names. A WHERE condition is a function of a row,
// which the compiled code builds with the comparison rules. A runtime error panics, to end the program.

import "slices"

// RowAt is the row of MODIFY t … INDEX n, for a standard or a sorted table: row n, or nil where n is beyond the last
// row (sy-subrc 4). An n of 0 or less ends the program with TABLE_INVALID_INDEX. Where it returns a row, which the
// statement then changes, the COLLECT index of t is dropped.
func RowAt[R any](t Tab[R], n int32) *R {
	if n < 1 {
		panic(errInvalidIndex)
	}
	if n > t.Lines() {
		return nil
	}
	t.collecting().drop()
	return t.row(n - 1)
}

// Found is the sy-subrc of MODIFY TABLE for the row a search found, nil for none: 0, or 4 where there is none. Where
// there is one, which the statement then changes, the COLLECT index of t is dropped.
func Found[R any](t Tab[R], row *R) int32 {
	if row == nil {
		return 4
	}
	t.collecting().drop()
	return 0
}

// PutRow gives row, a row of t, the value wa as a whole, copied as the table copies a row that comes in. compare is
// the order of the primary key of a sorted table, nil for any other table or where the key cannot differ: a key of wa
// that differs from the row's ends the program with ITAB_ACTIVE_KEY_VIOLATION, the row unchanged; a key component given
// the value it holds is no change.
func PutRow[R any](t Tab[R], row *R, wa R, compare func(a, b *R) int) {
	if compare != nil && compare(row, &wa) != 0 {
		panic(errActiveKeyViolation)
	}
	if t.written(row, &wa) {
		return
	}
	wa = t.copyRow(wa)
	t.endRow(row)
	*row = wa
}

// ModifyWhere is MODIFY t FROM wa TRANSPORTING … WHERE cond: put, which takes the components named from wa, on every
// row where holds, in the order of the table. It returns sy-subrc, 0 where a row was changed, 4 otherwise; an empty
// table never evaluates the condition.
func ModifyWhere[R any](t Tab[R], where func(*R) bool, put func(*R)) int32 {
	return modifyRows(t, 0, t.Lines(), where, put)
}

// modifyRows is ModifyWhere on the rows from to to - 1, counting from 0.
func modifyRows[R any](t Tab[R], from, to int32, where func(*R) bool, put func(*R)) int32 {
	subrc := int32(4)
	for i := from; i < to; i++ {
		r := t.row(i)
		if !where(r) {
			continue
		}
		if subrc != 0 {
			t.collecting().drop()
			subrc = 0
		}
		put(r)
	}
	return subrc
}

// DeleteRows is DELETE t [FROM idx1] [TO idx2] [STEP n] [WHERE cond]: the rows of the interval iv, every n-th from the
// first of them, that where selects (every one for a nil where), in the order of the table. An idx1 or idx2 of 0 or
// less ends the program with TABLE_INVALID_INDEX, also with WHERE, an n of 0 or less with ITAB_ILLEGAL_STEP_SIZE. The
// condition is applied to every row before any is deleted. It returns sy-subrc, 0 where a row was deleted, 4 otherwise.
func DeleteRows[R any](t Tab[R], iv Interval, where func(*R) bool) int32 {
	from, to, step := iv.bounds(t.Lines())
	var gone []int32
	for i := from; i <= to; i += step {
		if where == nil || where(t.row(i-1)) {
			gone = append(gone, i-1)
		}
		if i > to-step {
			// i += step would overflow for a step near the greatest i
			break
		}
	}
	if where == nil || len(gone) > 0 {
		t.unlocked()
	}
	if len(gone) == 0 {
		return 4
	}
	t.removeRows(gone)
	return 0
}

// DeleteFound is DELETE TABLE of a standard or a sorted table for the row a search found at line number tabix, nil
// for none. It returns sy-subrc, 4 where there is no row.
func DeleteFound[R any](t Tab[R], row *R, tabix int32) int32 {
	t.unlocked()
	if row == nil {
		return 4
	}
	t.removeRows([]int32{tabix - 1})
	return 0
}

// DeleteAdjacent is DELETE ADJACENT DUPLICATES FROM t: of each run of rows next to each other in the order of the
// table that same takes as equal to the first row of the run, all but the first are deleted. It returns sy-subrc, 0
// where a row was deleted, 4 otherwise.
func DeleteAdjacent[R any](t Tab[R], same func(a, b *R) bool) int32 {
	t.unlocked()
	var gone []int32
	n := t.Lines()
	for first, at := int32(0), int32(1); at < n; at++ {
		if same(t.row(first), t.row(at)) {
			gone = append(gone, at)
			continue
		}
		first = at
	}
	if len(gone) == 0 {
		return 4
	}
	t.removeRows(gone)
	return 0
}

// removeRows deletes the rows at the positions gone, counting from 0 in ascending order; the rows behind them move up.
func (t *TableOf[R]) removeRows(gone []int32) {
	t.collect.drop()
	t.moved()
	for _, at := range slices.Backward(gone) {
		t.loops.removed(at)
		t.endRow(&t.rows[at])
	}
	if len(gone) == 1 {
		at := int(gone[0])
		t.rows = slices.Delete(t.rows, at, at+1)
		return
	}
	kept := int(gone[0])
	next := 0
	for i := int(gone[0]); i < len(t.rows); i++ {
		if next < len(gone) && int(gone[next]) == i {
			next++
			continue
		}
		t.rows[kept] = t.rows[i]
		kept++
	}
	clear(t.rows[kept:])
	t.rows = t.rows[:kept]
}

// removeRows deletes the rows at the positions gone, counting from 0 in ascending order; the rows behind them move up.
func (t *SlotTableOf[R]) removeRows(gone []int32) {
	for _, at := range slices.Backward(gone) {
		if _, err := t.Delete(at + 1); err != nil {
			panic(err)
		}
	}
}
