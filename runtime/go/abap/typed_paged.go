package abap

import (
	"fmt"
	"slices"
	"unsafe"
)

// The third form of a table of compiled code: rows next to each other in pages,
// for a sorted table that grows by single rows inserted by its key. An insert moves the rows behind it in its
// page only, not in the whole table, so filling a table out of the order of its key costs n log n, not n²; reading by
// the key, by the index and in a loop stays near the speed of rows next to each other in one slice. As in TableOf an
// insert or a delete moves rows, so no pointer into the rows may outlive a change of the table: a type whose pointers
// would gets slots instead.

// pageBytes is the size of the rows of a full page: an insert moves half of it on average.
const pageBytes = 8192

// PagedTableOf is a table of compiled code whose rows lie next to each other in pages, in the order of the table. A
// table without rows is its zero value. No page is empty, and none holds more than pageRows() rows.
type PagedTableOf[R any] struct {
	pages [][]R
	// starts holds the line, counting from 0, of the first row of each page; it is right for the pages in front of
	// fresh only, the rest are worked out again where a row is read by its position (refresh)
	starts []int32
	fresh  int
	lines  int32
	// at is the page of the row last read by its position, where a loop reads the next one, atStart its first line and
	// last its number; at is nil after a change of the rows
	at      []R
	atStart int32
	last    int
	copy    func(R) R
	ends    func(*R) // see Holding
	collect collectIndex[R]
	loops   loopList
	// changes counts the changes that move the rows, for the check of the pointers into them in the cells, as in TableOf
	changes uint32
}

// NewPagedTableOf is an empty table of rows in pages; copy as for NewTableOf.
func NewPagedTableOf[R any](copy func(R) R) *PagedTableOf[R] { return &PagedTableOf[R]{copy: copy} }

// pageRows is the number of rows a page holds at most.
func (t *PagedTableOf[R]) pageRows() int {
	var row R
	return min(max(pageBytes/max(int(unsafe.Sizeof(row)), 1), 16), 1024)
}

func (t *PagedTableOf[R]) copyRow(row R) R {
	if t.copy == nil {
		return row
	}
	return t.copy(row)
}

// moved counts a change of t that moves its rows, which also forgets the page of the last row read.
func (t *PagedTableOf[R]) moved() {
	t.changes++
	t.at = nil
}

// Lines is lines( t ).
func (t *PagedTableOf[R]) Lines() int32 { return t.lines }

// refresh makes the starts of the pages up to page p right.
func (t *PagedTableOf[R]) refresh(p int) {
	for ; t.fresh <= p; t.fresh++ {
		if t.fresh == 0 {
			t.starts[0] = 0
			continue
		}
		t.starts[t.fresh] = t.starts[t.fresh-1] + int32(len(t.pages[t.fresh-1]))
	}
}

// stale marks the starts of the pages behind page p as wrong.
func (t *PagedTableOf[R]) stale(p int) { t.fresh = min(t.fresh, p+1) }

// locate is the page of row i, counting from 0, and its place there; 0 <= i < Lines(). The page becomes the one row
// reads from without a search.
func (t *PagedTableOf[R]) locate(i int32) (int, int32) {
	// a loop reads the rows one after the other: the page behind the last one read
	if p := t.last + 1; t.at != nil && p < len(t.pages) {
		t.refresh(p)
		if s := t.starts[p]; i >= s && i < s+int32(len(t.pages[p])) {
			t.last, t.at, t.atStart = p, t.pages[p], s
			return p, i - s
		}
	}
	t.refresh(len(t.pages) - 1)
	lo, hi := 0, len(t.pages)
	for hi-lo > 1 {
		m := int(uint(lo+hi) >> 1)
		if t.starts[m] <= i {
			lo = m
		} else {
			hi = m
		}
	}
	t.last, t.at, t.atStart = lo, t.pages[lo], t.starts[lo]
	return lo, i - t.starts[lo]
}

// place is the page and the place in it where a row inserted in front of row i, counting from 0, goes: behind the last
// row of the last page for i of Lines().
func (t *PagedTableOf[R]) place(i int32) (int, int32) {
	if i < t.lines {
		return t.locate(i)
	}
	if len(t.pages) == 0 {
		return 0, 0
	}
	return len(t.pages) - 1, int32(len(t.pages[len(t.pages)-1]))
}

// position is the line, counting from 0, of the place off of page p.
func (t *PagedTableOf[R]) position(p int, off int32) int32 {
	if p >= len(t.pages) {
		return t.lines
	}
	t.refresh(p)
	return t.starts[p] + off
}

// row is the place of row i of t, counting from 0.
func (t *PagedTableOf[R]) row(i int32) *R {
	if off := uint32(i - t.atStart); off < uint32(len(t.at)) {
		return &t.at[off]
	}
	return t.rowFar(i)
}

// rowFar is row for a row outside the page of the last one read.
func (t *PagedTableOf[R]) rowFar(i int32) *R {
	p, off := t.locate(i)
	return &t.pages[p][off]
}

// At is row i of t (1 to Lines()), as a Go value, for the work area of a LOOP.
func (t *PagedTableOf[R]) At(i int) R { return *t.row(int32(i - 1)) }

// lowerBound is the page and the place in it of the first row whose key is not smaller than that of key; behind the
// last row of the last page where there is none.
func (t *PagedTableOf[R]) lowerBound(key *R, compare func(a, b *R) int) (int, int32) {
	if len(t.pages) == 0 {
		return 0, 0
	}
	// the first page whose last row is not smaller
	lo, hi := 0, len(t.pages)
	for lo < hi {
		m := int(uint(lo+hi) >> 1)
		page := t.pages[m]
		if compare(&page[len(page)-1], key) < 0 {
			lo = m + 1
		} else {
			hi = m
		}
	}
	if lo == len(t.pages) {
		return lo - 1, int32(len(t.pages[lo-1]))
	}
	page := t.pages[lo]
	a, b := 0, len(page)
	for a < b {
		m := int(uint(a+b) >> 1)
		if compare(&page[m], key) < 0 {
			a = m + 1
		} else {
			b = m
		}
	}
	return lo, int32(a)
}

// found reports whether the place off of page p holds a row whose key is that of key.
func (t *PagedTableOf[R]) found(p int, off int32, key *R, compare func(a, b *R) int) bool {
	return p < len(t.pages) && int(off) < len(t.pages[p]) && compare(&t.pages[p][off], key) == 0
}

// newPage is a page holding row, with room for a full page.
func (t *PagedTableOf[R]) newPage(row R) []R { return append(make([]R, 0, t.pageRows()), row) }

// insertIn puts row, which the table then owns, at the place off of page p (place, lowerBound), splitting a page that
// would grow beyond its size.
func (t *PagedTableOf[R]) insertIn(p int, off int32, row R) {
	t.collect.drop()
	if t.loops.inner != nil {
		t.loops.inserted(t.position(p, off))
	}
	t.moved()
	t.lines++
	size := t.pageRows()
	if len(t.pages) == 0 {
		t.pages = append(t.pages, t.newPage(row))
		t.starts = append(t.starts, 0)
		t.fresh = 1
		return
	}
	page := t.pages[p]
	if len(page) < size {
		t.pages[p] = slices.Insert(page, int(off), row)
		t.stale(p)
		return
	}
	if p == len(t.pages)-1 && int(off) == len(page) {
		// behind the last row a new page, so that a table filled in the order of its key has full pages
		t.pages = append(t.pages, t.newPage(row))
		t.starts = append(t.starts, 0)
		t.stale(p)
		return
	}
	// a full page splits into two halves, the row going into the one it belongs to
	half := size / 2
	second := append(make([]R, 0, size), page[half:]...)
	clear(page[half:])
	first := page[:half]
	if int(off) <= half {
		first = slices.Insert(first, int(off), row)
	} else {
		second = slices.Insert(second, int(off)-half, row)
	}
	t.pages[p] = first
	t.pages = slices.Insert(t.pages, p+1, second)
	t.starts = slices.Insert(t.starts, p+1, 0)
	t.stale(p)
}

// removeAt deletes row i, counting from 0; a page left empty goes.
func (t *PagedTableOf[R]) removeAt(i int32) {
	p, off := t.locate(i)
	t.moved()
	t.lines--
	page := t.pages[p]
	if len(page) == 1 {
		clear(page)
		t.pages = slices.Delete(t.pages, p, p+1)
		t.starts = slices.Delete(t.starts, p, p+1)
		t.stale(p - 1)
		return
	}
	t.pages[p] = slices.Delete(page, int(off), int(off)+1)
	t.stale(p)
}

// flat is the rows of t in one slice, in their order.
func (t *PagedTableOf[R]) flat() []R {
	rows := make([]R, 0, t.lines)
	for _, page := range t.pages {
		rows = append(rows, page...)
	}
	return rows
}

// setRows makes rows, in their order, the rows of t, in full pages that share the storage of rows.
func (t *PagedTableOf[R]) setRows(rows []R) {
	t.moved()
	size := t.pageRows()
	t.pages, t.starts = t.pages[:0], t.starts[:0]
	for a := 0; a < len(rows); a += size {
		b := min(a+size, len(rows))
		t.pages = append(t.pages, rows[a:b:b])
		t.starts = append(t.starts, int32(a))
	}
	t.fresh = len(t.pages)
	t.lines = int32(len(rows))
}

// Append is APPEND row TO t: row as the last row.
func (t *PagedTableOf[R]) Append(row R) {
	t.unlocked()
	p, off := t.place(t.lines)
	t.insertIn(p, off, t.copyRow(row))
}

// Insert is INSERT row INTO TABLE t, for a sorted table whose key compare orders: row where its key belongs, in front
// of the rows with the same key. With a unique key and a row of the same key in t nothing is inserted. It returns
// sy-subrc: 4 where nothing was inserted, 0 otherwise.
func (t *PagedTableOf[R]) Insert(row R, unique bool, compare func(a, b *R) int) int32 {
	p, off := t.lowerBound(&row, compare)
	if unique && t.found(p, off, &row, compare) {
		return 4
	}
	t.unlocked()
	t.insertIn(p, off, t.copyRow(row))
	return 0
}

// ReadIndex is READ TABLE t INDEX n: row n and sy-subrc 0, or the zero row and 4 where there is no row n.
func (t *PagedTableOf[R]) ReadIndex(n int32) (R, int32) {
	if n < 1 || n > t.lines {
		var none R
		return none, 4
	}
	return *t.row(n - 1), 0
}

// ReadKey is READ TABLE t WITH TABLE KEY, for a sorted table whose key compare orders, with key a row holding the
// values of the key components: the first row with that key and sy-subrc 0; or the zero row and sy-subrc 4 where a
// row with a greater key exists, 8 where none does.
func (t *PagedTableOf[R]) ReadKey(key *R, compare func(a, b *R) int) (R, int32) {
	var none R
	p, off := t.lowerBound(key, compare)
	switch {
	case p == len(t.pages) || int(off) == len(t.pages[p]):
		return none, 8
	case compare(&t.pages[p][off], key) != 0:
		return none, 4
	}
	return t.pages[p][off], 0
}

// Modify is MODIFY t FROM row INDEX n: row n takes the value row. It returns sy-subrc, 4 where n is beyond the last
// row and nothing changes, or the runtime error for an n of 0 or less.
func (t *PagedTableOf[R]) Modify(row R, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if n > t.lines {
		return 4, nil
	}
	t.collect.drop()
	if t.written(t.row(n-1), &row) {
		return 0, nil
	}
	row = t.copyRow(row)
	t.endRow(t.row(n - 1))
	*t.row(n - 1) = row
	return 0, nil
}

// Delete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *PagedTableOf[R]) Delete(n int32) (int32, error) {
	t.unlocked()
	if n < 1 {
		return 0, errInvalidIndex
	}
	if n > t.lines {
		return 4, nil
	}
	t.collect.drop()
	t.loops.removed(n - 1)
	t.endRow(t.row(n - 1))
	t.removeAt(n - 1)
	return 0, nil
}

// Clear is CLEAR and FREE of a table: every row deleted, the table kept.
func (t *PagedTableOf[R]) Clear() {
	t.loops.replaced()
	t.collect.drop()
	t.moved()
	t.endAll()
	t.pages, t.starts, t.fresh, t.lines, t.last = nil, nil, 0, 0, 0
}

// insertAt puts row, which the table then owns, in front of row i, counting from 0.
func (t *PagedTableOf[R]) insertAt(i int32, row R) {
	p, off := t.place(i)
	t.insertIn(p, off, row)
}

func (t *PagedTableOf[R]) collecting() *collectIndex[R] { return &t.collect }

// insertBlock is TableOf.insertBlock for a table of rows in pages.
func (t *PagedTableOf[R]) insertBlock(rows []R, compare func(a, b *R) int, unique bool) error {
	t.unlocked()
	t.collect.drop()
	if compare == nil {
		for _, r := range rows {
			p, off := t.place(t.lines)
			t.insertIn(p, off, r)
		}
		return nil
	}
	sorted, _ := sortedBlock(rows, compare)
	if unique {
		for k := range sorted {
			if k > 0 && compare(&sorted[k-1], &sorted[k]) == 0 {
				return errDuplicateKey
			}
			if p, off := t.lowerBound(&sorted[k], compare); t.found(p, off, &sorted[k], compare) {
				return errDuplicateKey
			}
		}
	}
	if t.loops.inner == nil && len(sorted) > mergeBlock {
		t.setRows(mergeSorted(t.flat(), sorted, compare))
		return nil
	}
	// from the last: each goes in front of every row of an equal key, those of the block inserted before it included
	for k := len(sorted) - 1; k >= 0; k-- {
		p, off := t.lowerBound(&sorted[k], compare)
		t.insertIn(p, off, sorted[k])
	}
	return nil
}

// insertDistinct is TableOf.insertDistinct for a table of rows in pages.
func (t *PagedTableOf[R]) insertDistinct(row R, compare func(a, b *R) int, unique bool) {
	if compare == nil {
		t.Append(row)
		return
	}
	t.Insert(row, unique, compare)
}

// removeRows deletes the rows at the positions gone, counting from 0 in ascending order; the rows behind them move up.
func (t *PagedTableOf[R]) removeRows(gone []int32) {
	t.collect.drop()
	for _, at := range slices.Backward(gone) {
		t.loops.removed(at)
		t.endRow(t.row(at))
	}
	if len(gone) == 1 {
		t.removeAt(gone[0])
		return
	}
	rows := t.flat()
	kept, next := int(gone[0]), 0
	for i := int(gone[0]); i < len(rows); i++ {
		if next < len(gone) && int(gone[next]) == i {
			next++
			continue
		}
		rows[kept] = rows[i]
		kept++
	}
	clear(rows[kept:])
	t.setRows(rows[:kept])
}

// permute puts the rows in the order perm: row i takes the row perm[i] was.
func (t *PagedTableOf[R]) permute(perm []int32) {
	t.collect.drop()
	rows := make([]R, len(perm))
	for i, k := range perm {
		rows[i] = *t.row(k)
	}
	t.setRows(rows)
}

func (t *PagedTableOf[R]) single(*R)          {}
func (t *PagedTableOf[R]) adding(*R) func()   { return nil }
func (t *PagedTableOf[R]) unlocked()          { t.loops.unlocked() }
func (t *PagedTableOf[R]) looping() *loopList { return &t.loops }

// refAt is a reference to row i of t, counting from 0, which the compiler takes only where no change of the table
// moves the rows while it is used, as TableOf.refAt.
func (t *PagedTableOf[R]) refAt(i int32) RefOf[R] {
	t.collect.drop()
	return t.pointer(t.row(i))
}

func (t *PagedTableOf[R]) refOf(p *R) RefOf[R] {
	t.collect.drop()
	return t.pointer(p)
}

// pointer is a reference to the row at p, which in the cells checks that t did not move its rows (checkPointers).
func (t *PagedTableOf[R]) pointer(p *R) RefOf[R] {
	if checkPointers {
		return RefOf[R]{P: p, Row: rowsRow{&t.changes, t.changes}}
	}
	return RefOf[R]{P: p}
}

// StartLoop, NextWhere, EndLoop and CurrentLine are those of TableOf for a table of rows in pages.
func (t *PagedTableOf[R]) StartLoop(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop {
	return t.loops.start(s, from, hasFrom, step, hasStep, where)
}

func (t *PagedTableOf[R]) NextWhere(l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool {
	return nextWhere(t.Lines(), t.row, l, to, hasTo, where)
}

func (t *PagedTableOf[R]) EndLoop(l *TabLoop) { t.loops.end(l) }
func (t *PagedTableOf[R]) CurrentLine() int32 { return t.loops.currentLine() }

// NextMember and StartGroups are those of TableOf for a table of rows in pages.
func (t *PagedTableOf[R]) NextMember(m *Members, where func(*R) bool) bool {
	return nextMember(t.row, m, where)
}

func (t *PagedTableOf[R]) StartGroups(s *Session, leave func()) *TabLoop {
	return t.loops.startGroups(s, leave)
}

// AtNew, AtEndOf, LevelSpan and EachRow are those of TableOf for a table of rows in pages.
func (t *PagedTableOf[R]) AtNew(l *TabLoop, same func(a, b *R) bool) bool {
	return atNew(t.Lines(), t.row, l, same)
}

func (t *PagedTableOf[R]) AtEndOf(l *TabLoop, same func(a, b *R) bool) bool {
	return atEndOf(t.Lines(), t.row, l, same)
}

func (t *PagedTableOf[R]) LevelSpan(l *TabLoop, in func(*R) bool) (from, to int32) {
	return levelSpan(t.Lines(), t.row, l, in)
}

func (t *PagedTableOf[R]) EachRow(from, to int32, add func(*R)) { eachRow(t.row, from, to, add) }

// CopyPagedTableOf is a copy of a table that shares nothing with it, for a new table.
func CopyPagedTableOf[R any](t *PagedTableOf[R]) *PagedTableOf[R] {
	c := &PagedTableOf[R]{copy: t.copy, ends: t.ends}
	rows := t.flat()
	if c.copy != nil {
		for k := range rows {
			rows[k] = c.copy(rows[k])
		}
	}
	c.setRows(rows)
	return c
}

// MovePagedTableOf is a move of src into dst, compatible tables: dst keeps its storage and takes copies of the rows of
// src, in their order. A move of a table into itself changes nothing.
func MovePagedTableOf[R any](dst, src *PagedTableOf[R]) {
	if dst == src {
		return
	}
	dst.loops.replaced()
	dst.collect.drop()
	rows := src.flat()
	if dst.copy != nil {
		for k := range rows {
			rows[k] = dst.copy(rows[k])
		}
	}
	dst.endAll()
	dst.setRows(rows)
}

func (t *PagedTableOf[R]) values() []any {
	values := make([]any, 0, t.lines)
	for _, page := range t.pages {
		for _, r := range page {
			values = append(values, r)
		}
	}
	return values
}

// check reports pages that break the invariants of the form, and a COLLECT index that does not match the rows.
func (t *PagedTableOf[R]) check() error {
	if len(t.starts) != len(t.pages) {
		return fmt.Errorf("a table of rows in pages: %d pages, %d starts", len(t.pages), len(t.starts))
	}
	var n int32
	for p, page := range t.pages {
		if len(page) == 0 || len(page) > t.pageRows() {
			return fmt.Errorf("a table of rows in pages: page %d holds %d rows", p, len(page))
		}
		if p < t.fresh && t.starts[p] != n {
			return fmt.Errorf("a table of rows in pages: page %d starts at %d, not %d", p, t.starts[p], n)
		}
		n += int32(len(page))
	}
	if n != t.lines {
		return fmt.Errorf("a table of rows in pages: %d rows in the pages, %d counted", n, t.lines)
	}
	return checkCollect(t)
}
