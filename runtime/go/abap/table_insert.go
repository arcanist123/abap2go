package abap

// APPEND and INSERT on the generic path (docs/spec/table_statements.md): a single row or a block of rows, put into a
// table at its end, by its primary key or at a line number. The rows come in as values of the row type: TableRowFrom
// gives the row of a work area, TableBlock the rows of LINES OF. Secondary keys are kept in step by insertRow. A row that
// the primary key lets in but that would give a unique secondary one a duplicate is not inserted (put): a single row
// raises CX_SY_ITAB_DUPLICATE_KEY, a block ends the program with ITAB_DUPLICATE_KEY.

import "slices"

var (
	// errIllegalSortOrder ends the program where a row put into a sorted table by its line number breaks the order.
	errIllegalSortOrder = &RuntimeError{Name: "ITAB_ILLEGAL_SORT_ORDER", Text: "a row breaks the order of a sorted table"}
	// errIllegalSortOrderBlock is errIllegalSortOrder for a block of rows.
	errIllegalSortOrderBlock = &RuntimeError{Name: "ITAB_ILLEGAL_SORT_ORDER_BLK", Text: "a block of rows breaks the order of a sorted table"}
	// errDuplicateKeyIndex ends the program where a row put into a table by its line number gives the unique
	// primary key a duplicate.
	errDuplicateKeyIndex = &RuntimeError{Name: "ITAB_DUPLICATE_KEY_IDX_OP", Text: "a row gave a unique table key a duplicate"}
	// errDuplicateKeyBlock is errDuplicateKeyIndex for a block of rows.
	errDuplicateKeyBlock = &RuntimeError{Name: "ITAB_DUPLICATE_KEY_BLK_OP", Text: "a block of rows gave a unique table key a duplicate"}
	// errIllegalStep ends the program where the STEP of LINES OF is 0 or less.
	errIllegalStep = &RuntimeError{Name: "ITAB_ILLEGAL_STEP_SIZE", Text: "the step size is 0 or less"}
)

// TableRowFrom is the row a work area v of type src gives a table of row type row: a copy where the types are
// compatible, otherwise v converted by the conversion rules, an exception of which ends the program with its runtime
// error (StatementStore).
func TableRowFrom(src Type, v any, row Type) (any, error) {
	if Compatible(src, row) {
		return copyValue(v), nil
	}
	return StatementStore(src, v, row)
}

// Interval is FROM idx1 TO idx2 STEP n of LINES OF; Has tells which of them are given.
type Interval struct {
	From, To, Step          int32
	HasFrom, HasTo, HasStep bool
}

// TableBlock is the rows of LINES OF jtab [FROM idx1] [TO idx2] [STEP n], as values of the row type row: from row idx1,
// or the first, up to row idx2, or the last, every n-th, in the order of jtab, read before any of them is put
// anywhere. An idx1 or idx2 of 0 or less ends the program with TABLE_INVALID_INDEX, an n of 0 or less with
// ITAB_ILLEGAL_STEP_SIZE, a row that does not convert with the runtime error of the conversion.
func TableBlock(src Type, j *Table, iv Interval, row Type) ([]any, error) {
	return TableBlockBy(src, j, 0, iv, row)
}

// TableBlockBy is LINES OF jtab … USING KEY key: the rows of jtab in the order of that key, idx1 and idx2 line numbers
// in its index.
func TableBlockBy(src Type, j *Table, key int, iv Interval, row Type) ([]any, error) {
	if iv.HasFrom && iv.From < 1 || iv.HasTo && iv.To < 1 {
		return nil, errInvalidIndex
	}
	if iv.HasStep && iv.Step < 1 {
		return nil, errIllegalStep
	}
	lines := j.keyRows(key)
	from, to, step := 1, len(lines), 1
	if iv.HasFrom {
		from = int(iv.From)
	}
	if iv.HasTo && int(iv.To) < to {
		to = int(iv.To)
	}
	if iv.HasStep {
		step = int(iv.Step)
	}
	var rows []any
	for i := from; i <= to; i += step {
		r, err := TableRowFrom(src.Table.Row, lines[i-1].Value, row)
		if err != nil {
			return nil, err
		}
		rows = append(rows, r)
	}
	return rows, nil
}

// TableAppendRows is APPEND of rows, values of the row type that the table then owns, to the standard or sorted
// table t: a work area or INITIAL LINE is one row, LINES OF a block. It returns sy-tabix, the line number of the last
// row, which is Lines(t) afterwards, also for a block without rows. Into a sorted table each row has to come after
// the last one, and with a unique key after it and not equal to it: otherwise the program ends, with
// ITAB_ILLEGAL_SORT_ORDER or ITAB_DUPLICATE_KEY_IDX_OP for one row and the _BLK and _BLK_OP forms for a block, and
// nothing is appended.
func TableAppendRows(t *Table, rows []any, block bool) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	tt := t.typ
	if tt.Kind == KindSorted {
		var last any
		if n := len(t.rows); n > 0 {
			last = t.rows[n-1].Value
		}
		for _, r := range rows {
			if last != nil {
				if err := sortedNeighbours(tt, last, r, block); err != nil {
					return 0, err
				}
			}
			last = r
		}
	}
	for _, r := range rows {
		if err := t.put(len(t.rows), r, block); err != nil {
			return int32(len(t.rows)), err
		}
	}
	return int32(len(t.rows)), nil
}

// sortedNeighbours checks that row b may come right behind row a in the sorted table type tt: the runtime error of
// TableAppendRows and TableInsertIndex where it may not, nil where it may.
func sortedNeighbours(tt *TableType, a, b any, block bool) error {
	c := compareRows(tt.Row, tt.Primary, a, b)
	switch {
	case c > 0 && block:
		return errIllegalSortOrderBlock
	case c > 0:
		return errIllegalSortOrder
	case c == 0 && tt.Primary.Unique && block:
		return errDuplicateKeyBlock
	case c == 0 && tt.Primary.Unique:
		return errDuplicateKeyIndex
	}
	return nil
}

// TableAppendSortedBy is APPEND row TO t SORTED BY comp, for a standard table t of a structured row type, comp the
// path of the component: from the last row back, row goes behind the first row whose comp is not smaller than its
// own, in front of the first row where there is none. Where t held INITIAL SIZE rows or more before, its last row is
// deleted, before the duplicates of a unique secondary key are looked for, and a row that would be the last is not
// taken. With an INITIAL SIZE of 0 nothing happens. It returns sy-subrc, always 0, and sy-tabix, the line number of the
// new row, 0 where it is not in the table.
func TableAppendSortedBy(t *Table, row any, comp []int) (int32, int32, error) {
	if err := t.grouped(); err != nil {
		return 0, 0, err
	}
	size := t.typ.InitialSize
	if size == 0 {
		return 0, 0, nil
	}
	ct, v := keyPart(t.typ.Row, row, comp)
	at := 0
	for i := len(t.rows) - 1; i >= 0; i-- {
		if _, w := keyPart(t.typ.Row, t.rows[i].Value, comp); compareSame(ct, w, v) >= 0 {
			at = i + 1
			break
		}
	}
	if n := len(t.rows); n >= size {
		if at == n {
			return 0, 0, nil
		}
		t.removeRow(n - 1)
	}
	if err := t.put(at, row, false); err != nil {
		return 0, 0, err
	}
	return 0, int32(at + 1), nil
}

// TableInsertRows is INSERT LINES OF … INTO TABLE t: rows, values of the row type that t then owns, put in as a block
// (insertBlock), so a sorted table puts them in their order in front of the rows of an equal key. A unique key that
// would hold a duplicate ends the program with ITAB_DUPLICATE_KEY. It returns sy-subrc, 0, also for a block without
// rows.
func TableInsertRows(t *Table, rows []any) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	if err := insertBlock(t, rows); err != nil {
		return 0, err
	}
	return 0, nil
}

// TableInsertIndex is INSERT … INTO t INDEX n, for a standard or a sorted table: rows, values of the row type that t
// then owns, in front of row n, in their order; n of Lines(t)+1 appends them. It returns sy-subrc, 4 where n is
// greater than that and nothing is inserted, also for a block without rows. An n of 0 or less ends the program with
// TABLE_INVALID_INDEX; in a sorted table, rows that break the order or give a unique key a duplicate with their
// neighbours or among them end it as in TableAppendRows, and nothing is inserted.
func TableInsertIndex(t *Table, rows []any, n int32, block bool) (int32, error) {
	if err := t.grouped(); err != nil {
		return 0, err
	}
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int64(n) > int64(len(t.rows))+1 {
		return 4, nil
	}
	at := int(n - 1)
	if t.typ.Kind == KindSorted {
		seq := slices.Clone(rows)
		if at > 0 {
			seq = slices.Insert(seq, 0, t.rows[at-1].Value)
		}
		if at < len(t.rows) {
			seq = append(seq, t.rows[at].Value)
		}
		for i := 1; i < len(seq); i++ {
			if err := sortedNeighbours(t.typ, seq[i-1], seq[i], block); err != nil {
				return 0, err
			}
		}
	}
	for k, r := range rows {
		if err := t.put(at+k, r, block); err != nil {
			return 0, err
		}
	}
	return 0, nil
}
