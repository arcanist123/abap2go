package abap

// Control levels in compiled code (docs/spec/grouping.md), what table_level.go does on the generic path: AT FIRST, AT
// LAST, AT NEW comp, AT END OF comp and SUM in a LOOP. The compiler writes the comparison of the key of a level, what
// the block of an AT does to the work area and the sums of the components per statement; here are the conditions and
// the rows a level has.
//
// The operations over the rows are methods of the forms of a table, as those of the loop are (typed_loop.go), so that
// a table that is only looped over stays on the stack.

// First reports whether the block of AT FIRST runs: the current row is the first of the table.
func (l *TabLoop) First() bool { return l.Current == 1 }

// Last reports whether the block of AT LAST runs: the current row is the last of the lines rows of the table.
func (l *TabLoop) Last(lines int32) bool { return l.Current == lines }

// OnRow reports whether the loop has a current row, which ENDAT behind a block that ran puts into the work area; lines
// is the number of rows of the table.
func (l *TabLoop) OnRow(lines int32) bool { return l.Current >= 1 && l.Current <= lines }

// atNew reports whether the block of AT NEW runs: the current row is the first, or the row in front of it has another
// key of the level, same comparing the keys of two rows.
func atNew[R any](lines int32, row func(i int32) *R, l *TabLoop, same func(a, b *R) bool) bool {
	at := l.Current
	if at <= 1 {
		return at == 1
	}
	return at <= lines && !same(row(at-2), row(at-1))
}

// atEndOf reports whether the block of AT END OF runs: the current row is the last, or the row behind it has another
// key of the level.
func atEndOf[R any](lines int32, row func(i int32) *R, l *TabLoop, same func(a, b *R) bool) bool {
	at := l.Current
	if at == lines {
		return true
	}
	return at >= 1 && at < lines && !same(row(at-1), row(at))
}

// levelSpan is the rows SUM adds in the level of an AT NEW or AT END OF, those at the positions from to to-1 counting
// from 0: the rows next to each other whose key of the level is the one the work area has (in), from the first of
// them in front of the current row on. Without a current row the program ends with TABLE_LINE_NOT_EXISTING.
func levelSpan[R any](lines int32, row func(i int32) *R, l *TabLoop, in func(*R) bool) (from, to int32) {
	from = l.Current
	if from < 1 {
		panic(errLevelNoRow)
	}
	for ; from > 1; from-- {
		if from-1 > lines {
			panic(errLevelNoRow)
		}
		if !in(row(from - 2)) {
			break
		}
	}
	from--
	to = from
	for to < lines && in(row(to)) {
		to++
	}
	return from, to
}

// eachRow runs add for the rows at the positions from to to-1, counting from 0: the additions of SUM.
func eachRow[R any](row func(i int32) *R, from, to int32, add func(*R)) {
	for i := from; i < to; i++ {
		add(row(i))
	}
}

// AtNew, AtEndOf, LevelSpan and EachRow are atNew, atEndOf, levelSpan and eachRow over the rows of t.
func (t *TableOf[R]) AtNew(l *TabLoop, same func(a, b *R) bool) bool {
	return atNew(t.Lines(), t.row, l, same)
}

func (t *TableOf[R]) AtEndOf(l *TabLoop, same func(a, b *R) bool) bool {
	return atEndOf(t.Lines(), t.row, l, same)
}

func (t *TableOf[R]) LevelSpan(l *TabLoop, in func(*R) bool) (from, to int32) {
	return levelSpan(t.Lines(), t.row, l, in)
}

func (t *TableOf[R]) EachRow(from, to int32, add func(*R)) { eachRow(t.row, from, to, add) }

// The same for a table of slots.
func (t *SlotTableOf[R]) AtNew(l *TabLoop, same func(a, b *R) bool) bool {
	return atNew(t.Lines(), t.row, l, same)
}

func (t *SlotTableOf[R]) AtEndOf(l *TabLoop, same func(a, b *R) bool) bool {
	return atEndOf(t.Lines(), t.row, l, same)
}

func (t *SlotTableOf[R]) LevelSpan(l *TabLoop, in func(*R) bool) (from, to int32) {
	return levelSpan(t.Lines(), t.row, l, in)
}

func (t *SlotTableOf[R]) EachRow(from, to int32, add func(*R)) { eachRow(t.row, from, to, add) }

// The same in the order of a secondary key.
func (k *keyIndex[R]) AtNew(l *TabLoop, same func(a, b *R) bool) bool {
	return atNew(k.Lines(), k.row, l, same)
}

func (k *keyIndex[R]) AtEndOf(l *TabLoop, same func(a, b *R) bool) bool {
	return atEndOf(k.Lines(), k.row, l, same)
}

func (k *keyIndex[R]) LevelSpan(l *TabLoop, in func(*R) bool) (from, to int32) {
	return levelSpan(k.Lines(), k.row, l, in)
}

func (k *keyIndex[R]) EachRow(from, to int32, add func(*R)) { eachRow(k.row, from, to, add) }

// LevelText is what the component v of type t, whose subfield ends the key of a level, holds in the block of its AT:
// its first n characters or bytes, and behind them what a component behind the key holds.
func LevelText(v string, n int32, t Type) string {
	k := int(n) * unitWidth(t.Kind)
	return v[:k] + levelMask(t).(string)[k:]
}

// SumOutsideLoop is a SUM outside a LOOP, and SumNotNumeric one with a table among the components it would add. Both
// end the program.
func SumOutsideLoop() { panic(errSumNoTable) }

func SumNotNumeric() { panic(errSumNotNumeric) }
