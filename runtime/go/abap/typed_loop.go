package abap

// LOOP AT in compiled code, on both forms of a table: what table_loop.go
// does on the generic path. A loop is a TabLoop that its table links (loopList), whose inserts and deletes move the
// position of its current row, and that the session keeps, which ends the loops a RETURN or a caught exception leaves
// (Session.endLoops). The short forms MODIFY itab FROM wa, DELETE itab and INSERT … INTO itab work on the current row
// of the innermost loop over the table (CurrentLine).
//
// The loop operations are methods of the two forms (StartLoop, NextWhere, EndLoop, CurrentLine), and a loop holds no
// pointer to its table: a table that compiled code only loops over stays where Go's escape analysis put it, on the
// stack for a local one.

// TabLoop is a LOOP AT over a table of compiled code. Current is the position of its current row, counting from 1,
// in the order the loop reads.
type TabLoop struct {
	Current int32
	// Level is the control level the loop is in, from the AT whose block it entered up to the ENDAT behind a block that ran
	// (typed_level.go): the number the compiler gave it, 0 for none.
	Level      int32
	from, step int32
	hasFrom    bool
	started    bool
	passed     bool   // the loop made a pass
	stepOne    bool   // the loop made a pass and reads every row forwards: Next inlines the next one
	behind     int32  // where the loop ended: the position past the last row it read (Behind)
	holdsRow   bool   // LOOP … ASSIGNING or REFERENCE INTO: a field symbol or a reference holds its current row
	grouped    bool   // a loop over groups of the rows that have their members, which locks the table (typed_group.go)
	leave      func() // what runs as the loop ends, however it ends; nil for nothing
	// ended: the loop ended. One that a RETURN or an exception left stays linked to its table, which skips it.
	ended   bool
	outer   *TabLoop // the loop over the same table it runs in, nil for none
	session *Session
	depth   int   // its place in the session's loops
	tabix   int32 // sy-tabix as it started
}

// loopList is the loops that run over a table: the innermost, and through outer the others. An insert or a delete of
// a row moves their positions, as Table.insertRow and Table.removeRow do on the generic path. Loops over a table end
// innermost first, so the loops that ended and are still linked come first.
type loopList struct {
	inner *TabLoop
	// secondary is the loops by the secondary keys of the table, whose rows none of them lets go as a whole
	secondary []*loopList
}

// live is the innermost loop over the table that runs, nil for none; the loops in front of it, which ended, are
// unlinked.
func (ls *loopList) live() *TabLoop {
	for ls.inner != nil && ls.inner.ended {
		ls.inner = ls.inner.outer
	}
	return ls.inner
}

// inserted moves the loops for a row inserted at position at, counting from 0: a row at or in front of the current
// row raises the position by one.
func (ls *loopList) inserted(at int32) {
	for l := ls.live(); l != nil; l = l.outer {
		if at < l.Current {
			l.Current++
		}
	}
}

// removed moves the loops for the row at position at, counting from 0, deleted: one in front of the current row
// lowers the position by one, and so does the current row itself in a forward loop, so that the next pass reads the
// row that moved up into its place.
func (ls *loopList) removed(at int32) {
	for l := ls.live(); l != nil; l = l.outer {
		if at < l.Current-1 || at == l.Current-1 && l.step >= 0 {
			l.Current--
		}
	}
}

// HoldRow marks l as a LOOP … ASSIGNING or REFERENCE INTO, which holds its current row: the table must not be
// replaced as a whole while it runs.
func (l *TabLoop) HoldRow() { l.holdsRow = true }

// replaced is the check of a change of the table of ls as a whole (SORT, CLEAR, FREE, a move into it):
// TABLE_FREE_IN_LOOP where a loop that holds its current row, one over groups of the rows or one by a secondary key
// runs over it.
func (ls *loopList) replaced() {
	for l := ls.live(); l != nil; l = l.outer {
		if l.holdsRow || l.grouped {
			panic(errTableFreeInLoop)
		}
	}
	for _, k := range ls.secondary {
		if k.live() != nil {
			panic(errTableFreeInLoop)
		}
	}
}

// hold keeps the positions of the loops over a table while it is replaced as a whole (a move into it): a LOOP … INTO
// goes on from the position of its current row in the rows the table holds then. It returns what gives the loops
// back.
func (ls *loopList) hold() func() {
	ls.replaced()
	if ls.live() == nil {
		return func() {}
	}
	held := ls.inner
	ls.inner = nil
	return func() { ls.inner = held }
}

// start starts LOOP AT over the table of ls in the session s (StartLoop). The session keeps the loops it ended by
// ENDLOOP for the next ones, so that a loop allocates nothing once the session has run one as deep.
func (ls *loopList) start(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop {
	if !hasStep {
		step = 1
	}
	if step == 0 || where && step != 1 && step != -1 {
		panic(errIllegalStep)
	}
	l := s.newLoop()
	*l = TabLoop{from: from, hasFrom: hasFrom, step: step, outer: ls.live(), session: s, depth: len(s.loops) - 1, tabix: s.Sy.Tabix}
	ls.inner = l
	return l
}

// newLoop is the next loop of the session, one that an ENDLOOP gave back where there is one at its place.
func (s *Session) newLoop() *TabLoop {
	depth := len(s.loops)
	var l *TabLoop
	if depth < cap(s.loops) {
		l = s.loops[:depth+1][depth]
	}
	if l == nil {
		l = &TabLoop{}
	}
	s.loops = append(s.loops, l)
	return l
}

// end ends the loop l over the table of ls by ENDLOOP or EXIT (EndLoop), and the loops the session started after it
// that a RETURN or an exception left.
func (ls *loopList) end(l *TabLoop) {
	if l.ended {
		return
	}
	l.session.endLoops(l.depth, true)
	ls.live()
	ls.inner = l.outer
	l.outer = nil
}

// endLoops ends the loops of the session from its place depth on, innermost first. With reuse the one at depth, which
// its table unlinks, stays for StartLoop to take again; the others stay linked to their tables until these skip them,
// and are not taken again.
func (s *Session) endLoops(depth int, reuse bool) {
	for k := len(s.loops) - 1; k >= depth; k-- {
		l := s.loops[k]
		l.ended = true
		if l.leave != nil {
			l.leave()
		}
		if !reuse || k > depth {
			s.loops[k] = nil
		}
	}
	s.loops = s.loops[:depth]
}

// abandonLoops ends the loops from the place depth on as an exception leaves them: sy-tabix is what it was before the
// outermost, as behind ENDLOOP.
func (s *Session) abandonLoops(depth int) {
	if depth < len(s.loops) {
		s.Sy.Tabix = s.loops[depth].tabix
	}
	s.endLoops(depth, false)
}

// Next moves the loop to the next row it reads and reports whether there is one, for a LOOP without WHERE; lines is
// the number of rows of the table now, to and hasTo TO idx2 as it is now. The rows as TableLoop's Next reads them on
// the generic path: forwards from row idx1 or row 1 up to row idx2 or the last row, backwards (a negative step) from
// row idx1 or the last row down to row idx2 or row 1, the position moving by the step from wherever inserts and
// deletes have moved the current row.
func (l *TabLoop) Next(lines, to int32, hasTo bool) bool {
	// the usual pass, inlined: the next row forwards
	if l.stepOne && !hasTo && l.Current < lines {
		l.Current++
		return true
	}
	return l.next(lines, to, hasTo)
}

// next is Next for the other passes: the first, backwards, by a step greater than 1, with TO or behind the last row.
func (l *TabLoop) next(lines, to int32, hasTo bool) bool {
	at := l.position(lines)
	if at < 1 || at > int64(lines) || hasTo && (l.step > 0 && at > int64(to) || l.step < 0 && at < int64(to)) {
		l.behind = int32(at)
		return false
	}
	l.Current = int32(at)
	l.passed = true
	return true
}

// position is where the next pass of the loop starts to look for its row: a step from the current row, or the first
// position.
func (l *TabLoop) position(lines int32) int64 {
	if l.started {
		return int64(l.Current) + int64(l.step)
	}
	return l.first(lines)
}

// first is the position the first pass starts from: row idx1, row 1 or the last row.
func (l *TabLoop) first(lines int32) int64 {
	l.started = true
	l.stepOne = l.step == 1
	if l.step > 0 {
		if l.hasFrom && l.from > 1 {
			return int64(l.from)
		}
		return 1
	}
	if l.hasFrom && l.from < lines {
		return int64(l.from)
	}
	return int64(lines)
}

// conditionFailed, deferred, makes an exception of a WHERE condition the runtime error that ends the program.
func conditionFailed() {
	if r := recover(); r != nil {
		if exc, ok := r.(*Exception); ok {
			if err := statementError(exc, false); err != nil {
				panic(err)
			}
		}
		panic(r)
	}
}

// nextWhere is Next for a LOOP with WHERE over a table of lines rows, row i of it row(i) counting from 0
// (NextWhere): a row the condition where does not select is skipped. An exception of the condition ends the program
// with its runtime error.
func nextWhere[R any](lines int32, row func(i int32) *R, l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool {
	defer conditionFailed()
	at := l.position(lines)
	for ; at >= 1 && at <= int64(lines); at += int64(l.step) {
		if hasTo && (l.step > 0 && at > int64(to) || l.step < 0 && at < int64(to)) {
			break
		}
		if !where(row(int32(at - 1))) {
			continue
		}
		l.Current = int32(at)
		l.passed = true
		return true
	}
	l.behind = int32(at)
	return false
}

// Behind is the position at which the loop ended, past the last row it read: what INDEX INTO of a FOR holds behind its
// passes.
func (l *TabLoop) Behind() int32 { return l.behind }

// Subrc is sy-subrc behind ENDLOOP: 0 where the body ran at least once, 4 otherwise.
func (l *TabLoop) Subrc() int32 {
	if l.passed {
		return 0
	}
	return 4
}

// End ends the loop as a RETURN leaves it, and the loops the session started after it; they stay linked to their
// tables, which skip them.
func (l *TabLoop) End() {
	if !l.ended {
		l.session.endLoops(l.depth, false)
	}
}

// currentLine is the line number of the current row of the innermost LOOP over the table (CurrentLine). Without a
// LOOP over the table the program ends with TABLE_ILLEGAL_STATEMENT, and so it does in one over groups, which has no
// current row.
func (ls *loopList) currentLine() int32 {
	l := ls.live()
	if l == nil || l.grouped {
		panic(errIllegalStatement)
	}
	return l.Current
}

// StartLoop starts LOOP AT t [FROM from] [STEP step] [WHERE …] in the session s and links it to t and the session;
// the caller ends it with EndLoop as the loop ends. A step of 0 ends the program with ITAB_ILLEGAL_STEP_SIZE, and so
// does a step other than 1 and -1 with a WHERE condition (where), also where the table has no row.
func (t *TableOf[R]) StartLoop(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop {
	return t.loops.start(s, from, hasFrom, step, hasStep, where)
}

// NextWhere is Next for a LOOP with WHERE over t: a row the condition where does not select is skipped. An exception
// of the condition ends the program with its runtime error.
func (t *TableOf[R]) NextWhere(l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool {
	return nextWhere(t.Lines(), t.row, l, to, hasTo, where)
}

// EndLoop ends the loop l over t by ENDLOOP, EXIT or a RETURN out of it.
func (t *TableOf[R]) EndLoop(l *TabLoop) { t.loops.end(l) }

// CurrentLine is the line number of the current row of the innermost LOOP over t, for the short forms MODIFY itab
// FROM wa, DELETE itab and INSERT … INTO itab. Without a LOOP over t the program ends with TABLE_ILLEGAL_STATEMENT.
func (t *TableOf[R]) CurrentLine() int32 { return t.loops.currentLine() }

// StartLoop is TableOf.StartLoop for a table of slots.
func (t *SlotTableOf[R]) StartLoop(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop {
	return t.loops.start(s, from, hasFrom, step, hasStep, where)
}

// NextWhere is TableOf.NextWhere for a table of slots.
func (t *SlotTableOf[R]) NextWhere(l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool {
	return nextWhere(t.Lines(), t.row, l, to, hasTo, where)
}

// EndLoop is TableOf.EndLoop for a table of slots.
func (t *SlotTableOf[R]) EndLoop(l *TabLoop) { t.loops.end(l) }

// CurrentLine is TableOf.CurrentLine for a table of slots.
func (t *SlotTableOf[R]) CurrentLine() int32 { return t.loops.currentLine() }

func (t *TableOf[R]) looping() *loopList     { return &t.loops }
func (t *SlotTableOf[R]) looping() *loopList { return &t.loops }
