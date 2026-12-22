package abap

// APPEND and INSERT in compiled code, on either form of a table (Tab): what
// table_insert.go does on the generic path, cell by cell. A single row comes in as a value the table copies, a block
// as rows the table then owns (BlockOf, ConvertBlock). compare is the order of the key of a sorted table, nil for a
// standard table; unique tells whether that key is unique. A runtime error panics, to end the program.

// neighbours checks that row b may come right behind row a in a sorted table: the runtime error of AppendRow and
// InsertIndexRow where it may not (sortedNeighbours on the generic path), nil where it may.
func neighbours[R any](a, b *R, compare func(a, b *R) int, unique, block bool) error {
	c := compare(a, b)
	switch {
	case c > 0 && block:
		return errIllegalSortOrderBlock
	case c > 0:
		return errIllegalSortOrder
	case c == 0 && unique && block:
		return errDuplicateKeyBlock
	case c == 0 && unique:
		return errDuplicateKeyIndex
	}
	return nil
}

// AppendRow is APPEND of one row, a work area or INITIAL LINE, to a standard or a sorted table: a copy of row as the
// last row. It returns sy-tabix, the number of rows afterwards. Into a sorted table the row has to come after the last
// one, and with a unique key differ from it: otherwise the program ends with ITAB_ILLEGAL_SORT_ORDER or
// ITAB_DUPLICATE_KEY_IDX_OP, and nothing is appended.
func AppendRow[R any](t Tab[R], row R, compare func(a, b *R) int, unique bool) int32 {
	t.unlocked()
	n := t.Lines()
	if compare != nil && n > 0 {
		if err := neighbours(t.row(n-1), &row, compare, unique, false); err != nil {
			panic(err)
		}
	}
	t.single(&row)
	t.insertAt(n, t.copyRow(row))
	return n + 1
}

// AppendRows is APPEND LINES OF: rows, which the table then owns, behind the last row. It returns sy-tabix, the number
// of rows afterwards, also for a block without rows. Into a sorted table each row has to come after the one before
// it, the first after the last row of the table, as in AppendRow; otherwise the program ends with
// ITAB_ILLEGAL_SORT_ORDER_BLK or ITAB_DUPLICATE_KEY_BLK_OP, and nothing is appended.
func AppendRows[R any](t Tab[R], rows []R, compare func(a, b *R) int, unique bool) int32 {
	t.unlocked()
	n := t.Lines()
	if compare != nil {
		for k := range rows {
			var last *R
			switch {
			case k > 0:
				last = &rows[k-1]
			case n > 0:
				last = t.row(n - 1)
			default:
				continue
			}
			if err := neighbours(last, &rows[k], compare, unique, true); err != nil {
				panic(err)
			}
		}
	}
	for k := range rows {
		t.insertAt(n+int32(k), rows[k])
	}
	return t.Lines()
}

// AppendSortedBy is APPEND row TO t SORTED BY comp, for a standard table, compare the order of comp (TableAppendSortedBy
// on the generic path): from the last row back, a copy of row goes behind the first row whose comp is not smaller
// than its own, in front of the first row where there is none. Where t held size rows or more before, its INITIAL SIZE,
// the last row is deleted first, and a row that would be the last is not taken. With a size of 0 nothing happens. It
// returns sy-tabix, the line number of the new row, 0 where it is not in the table; sy-subrc is always 0.
func AppendSortedBy[R any](t Tab[R], row R, size int32, compare func(a, b *R) int) int32 {
	t.unlocked()
	if size == 0 {
		return 0
	}
	before := t.Lines()
	at := int32(0)
	for i := before - 1; i >= 0; i-- {
		if compare(t.row(i), &row) >= 0 {
			at = i + 1
			break
		}
	}
	if before >= size {
		if at == before {
			return 0
		}
		if _, err := t.Delete(before); err != nil {
			panic(err)
		}
	}
	t.single(&row)
	t.insertAt(at, t.copyRow(row))
	return at + 1
}

// InsertRows is INSERT LINES OF … INTO TABLE t: rows, which t then owns, put in as a block (insertBlock): a standard
// table appends them, a sorted table puts them in their order in front of the rows of an equal key, a hashed table
// takes them in their order. A unique key that would hold a duplicate ends the program with ITAB_DUPLICATE_KEY,
// nothing inserted. sy-subrc is 0.
func InsertRows[R any](t Tab[R], rows []R, compare func(a, b *R) int, unique bool) {
	if err := t.insertBlock(rows, compare, unique); err != nil {
		panic(err)
	}
}

// InsertedRow is the row that INSERT row INTO TABLE t put in where it set sy-subrc 0, for ASSIGNING and REFERENCE INTO:
// in a sorted table, whose key compare orders, the first row of the key of row, in front of the rows of that key it
// went; without compare the last row, of a standard table and of the order of a hashed one.
func InsertedRow[R any](t Tab[R], row *R, compare func(a, b *R) int) *R {
	lo, hi := int32(0), t.Lines()
	if compare == nil {
		return t.row(hi - 1)
	}
	for lo < hi {
		mid := lo + (hi-lo)/2
		if compare(t.row(mid), row) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return t.row(lo)
}

// IndexPosition checks the line number n of INSERT … INTO t INDEX n before the rows are taken: sy-subrc 0 where rows
// may go in front of row n, n of Lines()+1 included, 4 where n is greater and nothing is inserted. An n of 0 or less
// ends the program with TABLE_INVALID_INDEX.
func IndexPosition[R any](t Tab[R], n int32) int32 {
	t.unlocked()
	if n < 1 {
		panic(errInvalidIndex)
	}
	if int64(n) > int64(t.Lines())+1 {
		return 4
	}
	return 0
}

// InsertIndexRow is INSERT row INTO t INDEX n, for a standard or a sorted table, n checked by IndexPosition: a copy of
// row in front of row n. In a sorted table the row has to keep the order with its neighbours, and with a unique key
// differ from them: otherwise the program ends as in AppendRow, and nothing is inserted.
func InsertIndexRow[R any](t Tab[R], row R, n int32, compare func(a, b *R) int, unique bool) {
	at := n - 1
	if compare != nil {
		if at > 0 {
			if err := neighbours(t.row(at-1), &row, compare, unique, false); err != nil {
				panic(err)
			}
		}
		if at < t.Lines() {
			if err := neighbours(&row, t.row(at), compare, unique, false); err != nil {
				panic(err)
			}
		}
	}
	t.single(&row)
	t.insertAt(at, t.copyRow(row))
}

// InsertIndexRows is INSERT LINES OF … INTO t INDEX n, n checked by IndexPosition: rows, which t then owns, in front
// of row n, in their order. In a sorted table they have to keep the order with their neighbours and among them, and
// with a unique key differ from them: otherwise the program ends as in AppendRows, and nothing is inserted.
func InsertIndexRows[R any](t Tab[R], rows []R, n int32, compare func(a, b *R) int, unique bool) {
	at := n - 1
	if compare != nil && len(rows) > 0 {
		if at > 0 {
			if err := neighbours(t.row(at-1), &rows[0], compare, unique, true); err != nil {
				panic(err)
			}
		}
		for k := 1; k < len(rows); k++ {
			if err := neighbours(&rows[k-1], &rows[k], compare, unique, true); err != nil {
				panic(err)
			}
		}
		if at < t.Lines() {
			if err := neighbours(&rows[len(rows)-1], t.row(at), compare, unique, true); err != nil {
				panic(err)
			}
		}
	}
	for k := range rows {
		t.insertAt(at+int32(k), rows[k])
	}
}

// bounds are the rows of LINES OF jtab FROM … TO … STEP … for a jtab of lines rows, counting from 1: from, to and
// step (TableBlock on the generic path). An idx1 or idx2 of 0 or less ends the program with TABLE_INVALID_INDEX, an n
// of 0 or less with ITAB_ILLEGAL_STEP_SIZE.
func (iv Interval) bounds(lines int32) (from, to, step int32) {
	if iv.HasFrom && iv.From < 1 || iv.HasTo && iv.To < 1 {
		panic(errInvalidIndex)
	}
	if iv.HasStep && iv.Step < 1 {
		panic(errIllegalStep)
	}
	from, to, step = 1, lines, 1
	if iv.HasFrom {
		from = iv.From
	}
	if iv.HasTo && iv.To < to {
		to = iv.To
	}
	if iv.HasStep {
		step = iv.Step
	}
	return from, to, step
}

// BlockOf is the block of LINES OF src with the interval iv, rows of the row type of dst: copies of the rows of src,
// in its order, read before any of them is put anywhere.
func BlockOf[R any](dst, src Tab[R], iv Interval) []R {
	from, to, step := iv.bounds(src.Lines())
	var rows []R
	if to >= from {
		rows = make([]R, 0, (to-from)/step+1)
	}
	for i := from; i <= to; i += step {
		rows = append(rows, dst.copyRow(*src.row(i - 1)))
	}
	return rows
}

// ConvertBlock is BlockOf for rows of src of another row type: each converted to a new row by convert, which starts
// from initial().
func ConvertBlock[R, S any](src Tab[S], iv Interval, initial func() R, convert func(row *R, src S)) []R {
	from, to, step := iv.bounds(src.Lines())
	var rows []R
	if to >= from {
		rows = make([]R, 0, (to-from)/step+1)
	}
	for i := from; i <= to; i += step {
		row := initial()
		convert(&row, *src.row(i - 1))
		rows = append(rows, row)
	}
	return rows
}

// StatementConvert runs the conversion f of a work area to the row of a table statement: an exception of the
// conversion cannot be caught there and ends the program with its runtime error, as StatementStore says; packed tells
// whether the row type is p. Every other panic goes on as it is.
func StatementConvert(packed bool, f func()) {
	defer func() {
		if r := recover(); r != nil {
			if exc, ok := r.(*Exception); ok {
				if err := statementError(exc, packed); err != nil {
					panic(err)
				}
			}
			panic(r)
		}
	}()
	f()
}
