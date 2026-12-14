package abap

// LOOP AT on the generic path (docs/spec/table_statements.md, "LOOP AT"): the rows of the table one by one, in the
// order of the table or backwards, from FROM idx1 up to TO idx2, every n-th for STEP n, those a WHERE condition
// selects; and the short forms MODIFY itab FROM wa, DELETE itab and INSERT … INTO itab, which work on the current row
// of the innermost LOOP over the table. The loop keeps the position of its current row as the table changes
// (Table.insertRow, Table.removeRow), so that a row inserted or deleted in front of it moves it.

// errIllegalStatement ends the program where a short form runs outside a LOOP over its table.
var errIllegalStatement = &RuntimeError{Name: "TABLE_ILLEGAL_STATEMENT", Text: "the statement needs a LOOP over the table"}

// LoopSpec is what selects the rows of LOOP AT t, evaluated once as the loop starts: FROM idx1, STEP n and the WHERE
// condition, whose operands the caller has evaluated. TO idx2 is evaluated before every pass and is given to Next.
type LoopSpec struct {
	From, Step       int32
	HasFrom, HasStep bool
	Where            Where
}

// TableLoop starts LOOP AT t with the rows spec selects and registers it with the table; the caller ends it with End
// as the loop ends, also by EXIT, RETURN or an exception. A step of 0 ends the program with ITAB_ILLEGAL_STEP_SIZE,
// and so does a step other than 1 and -1 with a WHERE condition, also where the table has no row.
func TableLoop(t *Table, spec LoopSpec) (*Loop, error) { return TableLoopBy(t, 0, spec) }

// TableLoopBy is LOOP AT t USING KEY key: the rows in the order of that key, FROM idx1 and TO idx2 line numbers in its
// index, which sy-tabix counts. As long as it runs, the components of a secondary key are read only (DataRef.Writable,
// modifyRow) and the table is not replaced or sorted.
func TableLoopBy(t *Table, key int, spec LoopSpec) (*Loop, error) {
	step := int32(1)
	if spec.HasStep {
		step = spec.Step
	}
	if step == 0 || spec.Where != nil && step != 1 && step != -1 {
		return nil, errIllegalStep
	}
	l := t.StartLoop()
	l.key = key
	l.step, l.from, l.hasFrom, l.where = int(step), int(spec.From), spec.HasFrom, spec.Where
	return l, nil
}

// Next moves the loop to the next row it reads and reports whether there is one; to and hasTo are TO idx2 as it is
// now. A forward loop starts at row idx1, or row 1 where idx1 is 0 or less or not given, and reads up to row idx2 or
// the last row; a backward loop (a negative step) starts at row idx1, or the last row where idx1 is greater or not
// given, and reads down to row idx2, or row 1 where idx2 is 0 or less or not given. So an idx1 beyond the rows, or
// idx2 in front of idx1, reads no row forwards, and an idx1 of 0 or less, or an idx2 beyond the rows, none backwards.
// From one pass to the next the position moves by the step, from wherever inserts and deletes have moved the current
// row; a row the WHERE condition does not select is skipped, and the condition's runtime error ends the program.
func (l *Loop) Next(to int32, hasTo bool) (bool, error) {
	if err := TableAccess(l.table); err != nil {
		return false, err
	}
	rows := l.table.keyRows(l.key)
	var at int
	switch {
	case l.started:
		at = l.Current + l.step
	case l.step > 0:
		at = 1
		if l.hasFrom && l.from > 1 {
			at = l.from
		}
	default:
		at = len(rows)
		if l.hasFrom && l.from < at {
			at = l.from
		}
	}
	l.started = true
	for at >= 1 && at <= len(rows) {
		if hasTo && (l.step > 0 && at > int(to) || l.step < 0 && at < int(to)) {
			break
		}
		if l.where != nil {
			ok, err := l.where(rows[at-1].Value)
			if err != nil {
				return false, err
			}
			if !ok {
				at += l.step
				continue
			}
		}
		l.Current = at
		l.Passes++
		return true, nil
	}
	return false, nil
}

// CurrentRow is the current row itself, for ASSIGNING and REFERENCE INTO.
func (l *Loop) CurrentRow() *Row { return l.table.keyRows(l.key)[l.Current-1] }

// Row is a copy of the current row, for INTO wa.
func (l *Loop) Row() any { return copyValue(l.CurrentRow().Value) }

// Tabix is sy-tabix in a pass: the line number of the current row in the index of the key the loop runs by, 0
// for a hashed key.
func (l *Loop) Tabix() int32 {
	if l.table.typ.KeyByNumber(l.key).Access == AccessHashed {
		return 0
	}
	return int32(l.Current)
}

// Subrc is sy-subrc behind ENDLOOP: 0 where the body ran at least once, 4 otherwise. sy-tabix behind ENDLOOP is the
// value it had before the loop, which the caller keeps.
func (l *Loop) Subrc() int32 {
	if l.Passes > 0 {
		return 0
	}
	return 4
}

// TableModifyCurrent is MODIFY itab FROM wa [TRANSPORTING …] without INDEX: the current row of the loop l over t, the
// innermost LOOP over it, takes wa, a value of the row type, as MODIFY … INDEX gives it. It returns sy-subrc 0; l nil,
// no LOOP over t, ends the program with TABLE_ILLEGAL_STATEMENT. In a LOOP by a secondary key it is USING KEY loop_key.
func TableModifyCurrent(t *Table, l *Loop, wa any, transporting []ReadComponent) (int32, error) {
	if l == nil {
		return 0, errIllegalStatement
	}
	return TableModifyIndexBy(t, l.key, int32(l.Current), wa, transporting)
}

// TableDeleteCurrent is DELETE itab without additions: the current row of the loop l over t is deleted, and the
// loop's position moves as for any row deleted in it. It returns sy-subrc 0; l nil ends the program with
// TABLE_ILLEGAL_STATEMENT.
func TableDeleteCurrent(t *Table, l *Loop) (int32, error) {
	if l == nil {
		return 0, errIllegalStatement
	}
	return TableDeleteBy(t, l.key, int32(l.Current))
}

// TableInsertCurrent is INSERT line_spec INTO itab without INDEX inside a LOOP: the rows go in front of the current
// row of the loop l over t, as INSERT … INDEX puts them, so the loop's position moves back by one per row. l nil ends
// the program with TABLE_ILLEGAL_STATEMENT.
func TableInsertCurrent(t *Table, l *Loop, rows []any, block bool) (int32, error) {
	if l == nil {
		return 0, errIllegalStatement
	}
	return TableInsertIndex(t, rows, int32(l.Current), block)
}
