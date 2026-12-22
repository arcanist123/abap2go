package abap

// LOOP AT, MODIFY and DELETE with a WHERE condition that gives the key of a sorted or hashed table, or a secondary key:
// the rows of the key alone are checked, by the whole condition,
// and the result is that of nextWhere, ModifyWhere and DeleteRows, which check every row. As for ReadSortedWhere, part
// compares a row's initial part of a sorted key with the key row's; for a hashed key, key is the key row.

// searchRows is the first of the rows from to to - 1, counting from 0, that before does not hold for, to where it holds
// for all of them; the rows it holds for come first.
func searchRows[R any](from, to int32, row func(i int32) *R, before func(*R) bool) int32 {
	for from < to {
		mid := int32(uint32(from+to) >> 1)
		if before(row(mid)) {
			from = mid + 1
		} else {
			to = mid
		}
	}
	return from
}

// keyRows is the rows of the part of the key, counting from 0: from the first up to, not including, the second.
func keyRows[R any](t Tab[R], part func(*R) int) (from, to int32) {
	n := t.Lines()
	from = searchRows(0, n, t.row, func(r *R) bool { return part(r) < 0 })
	return from, searchRows(from, n, t.row, func(r *R) bool { return part(r) <= 0 })
}

// nextSorted is nextWhere on a table in the order of a sorted key: the rows in front of those of the part, in the
// direction of the loop, are skipped by a binary search, and the loop ends at the first row behind them. It searches from
// the current position in each pass, as the body may have changed the table. It leaves Behind unset, which only a FOR reads.
func nextSorted[R any](lines int32, row func(i int32) *R, l *TabLoop, to int32, hasTo bool, part func(*R) int,
	where func(*R) bool) bool {
	defer conditionFailed()
	at := l.position(lines)
	if at < 1 || at > int64(lines) {
		return false
	}
	switch c := part(row(int32(at - 1))); {
	case l.step > 0 && c < 0:
		at = int64(searchRows(int32(at), lines, row, func(r *R) bool { return part(r) < 0 })) + 1
	case l.step < 0 && c > 0:
		at = int64(searchRows(0, int32(at-1), row, func(r *R) bool { return part(r) <= 0 }))
	}
	for ; at >= 1 && at <= int64(lines); at += int64(l.step) {
		if hasTo && (l.step > 0 && at > int64(to) || l.step < 0 && at < int64(to)) {
			return false
		}
		r := row(int32(at - 1))
		if part(r) != 0 {
			return false
		}
		if where(r) {
			l.Current = int32(at)
			l.passed = true
			return true
		}
	}
	return false
}

// nextHashed is nextWhere on a table of lines rows by a hashed key: r, the only row of the key, at position at, is the
// next row unless the loop has passed it. The body may delete it and insert another one of the same key, which the loop
// then reaches.
func nextHashed[R any](lines int32, r *R, at int32, l *TabLoop, where func(*R) bool) bool {
	defer conditionFailed()
	next := l.position(lines)
	if l.step > 0 && int64(at) < next || l.step < 0 && int64(at) > next || !where(r) {
		return false
	}
	l.Current = at
	l.passed = true
	return true
}

// NextSorted is NextWhere for a sorted table whose condition gives the part of its key.
func (t *TableOf[R]) NextSorted(l *TabLoop, to int32, hasTo bool, part func(*R) int, where func(*R) bool) bool {
	return nextSorted(t.Lines(), t.row, l, to, hasTo, part, where)
}

func (t *PagedTableOf[R]) NextSorted(l *TabLoop, to int32, hasTo bool, part func(*R) int, where func(*R) bool) bool {
	return nextSorted(t.Lines(), t.row, l, to, hasTo, part, where)
}

func (t *SlotTableOf[R]) NextSorted(l *TabLoop, to int32, hasTo bool, part func(*R) int, where func(*R) bool) bool {
	return nextSorted(t.Lines(), t.row, l, to, hasTo, part, where)
}

func (k *keyIndex[R]) NextSorted(l *TabLoop, to int32, hasTo bool, part func(*R) int, where func(*R) bool) bool {
	return nextSorted(k.Lines(), k.row, l, to, hasTo, part, where)
}

// NextHashed is NextWhere for a hashed table whose condition gives its key.
func (t *SlotTableOf[R]) NextHashed(l *TabLoop, key *R, where func(*R) bool) bool {
	n := t.Lines()
	s, ok := t.hash.find(key)
	if !ok {
		return false
	}
	// positions count rows, not places
	t.seq.compact()
	return nextHashed(n, t.slot(s), t.seq.place[s]+1, l, where)
}

func (k *keyIndex[R]) NextHashed(l *TabLoop, key *R, where func(*R) bool) bool {
	n := k.Lines()
	s, ok := k.hash.find(key)
	if !ok {
		return false
	}
	return nextHashed(n, k.t.slot(s), k.position(s)+1, l, where)
}

// ModifySorted is ModifyWhere on a sorted table whose condition gives the part of its key.
func ModifySorted[R any](t Tab[R], part func(*R) int, where func(*R) bool, put func(*R)) int32 {
	from, to := keyRows(t, part)
	return modifyRows(t, from, to, where, put)
}

// ModifyHashed is ModifyWhere on a hashed table whose condition gives its key.
func ModifyHashed[R any](t interface {
	hashedTab[R]
	collecting() *collectIndex[R]
}, key *R, where func(*R) bool, put func(*R)) int32 {
	r := t.hashed(key)
	if r == nil || !where(r) {
		return 4
	}
	t.collecting().drop()
	put(r)
	return 0
}

// DeleteSorted is DeleteRows with WHERE on a sorted table whose condition gives the part of its key; STEP does not go
// with WHERE.
func DeleteSorted[R any](t Tab[R], iv Interval, part func(*R) int, where func(*R) bool) int32 {
	first, last, _ := iv.bounds(t.Lines())
	from, to := keyRows(t, part)
	from, to = max(from, first-1), min(to, last)
	var gone []int32
	for i := from; i < to; i++ {
		if where(t.row(i)) {
			gone = append(gone, i)
		}
	}
	if len(gone) == 0 {
		return 4
	}
	t.unlocked()
	t.removeRows(gone)
	return 0
}

// DeleteHashed is DeleteRows with WHERE on a hashed table whose condition gives its key.
func DeleteHashed[R any](t interface {
	hashedTab[R]
	DeleteKey(key *R) int32
}, key *R, where func(*R) bool) int32 {
	r := t.hashed(key)
	if r == nil || !where(r) {
		return 4
	}
	return t.DeleteKey(key)
}
