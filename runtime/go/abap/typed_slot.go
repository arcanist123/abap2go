package abap

// The second form of a table of compiled code: rows in slots that never move (docs/spec/storage.md, "The compiled
// form"). A table type gets it where a pointer into its rows may outlive a change of the table, where it is hashed, or
// where rows are deleted one by one in a loop; every other keeps its rows next to each other (TableOf). Both forms
// have the same methods, and compiled code reaches the rows only through them.

import (
	"cmp"
	"fmt"
	"math/bits"
	"slices"
)

// The blocks of slots: 8, 16, … 512 slots, then 1024 each. Slot s lies in block slotBlock(s) at slotOffset(s).
const (
	firstBlock  = 8
	smallBlocks = 7                                    // 8 to 512
	smallSlots  = firstBlock<<smallBlocks - firstBlock // 1016, the slots of the small blocks
	largeBlock  = 1024
)

func slotAddress(s int32) (block, offset int32) {
	if s < smallSlots {
		x := uint32(s) + firstBlock
		b := int32(bits.Len32(x)) - 4
		return b, int32(x) - firstBlock<<b
	}
	s -= smallSlots
	return smallBlocks + s/largeBlock, s % largeBlock
}

func blockSize(b int) int {
	if b < smallBlocks {
		return firstBlock << b
	}
	return largeBlock
}

// SlotTableOf is the value of an internal table in compiled code whose rows stay where they are: each row in a slot
// of a block that never moves, with a generation that a delete, CLEAR and FREE raise, so that a pointer into a row
// tells whether the row is still in the table. A deleted slot is taken by a later row. The order of the rows is
//   - the identity while nothing deleted a row, inserted one in front of another or sorted: row i is slot i - 1;
//   - a paged order of a standard or a sorted table after its first such change;
//   - the order of insertion with gaps of a hashed table.
//
// A standard or sorted table without rows is its zero value; a hashed one is made by NewHashedOf, which gives it the
// key.
type SlotTableOf[R any] struct {
	blocks  [][]R
	gens    [][]uint32
	used    int32   // the slots handed out: 0 to used - 1, each a row or in free
	free    []int32 // the deleted slots, for the next rows
	lines   int32
	pages   *pagedOrder     // nil: the identity, or a hashed table
	hash    hashIndex[R]    // nil: a standard or sorted table
	seq     *insertionOrder // a hashed table's order
	copy    func(R) R       // the copy of a row that holds tables, nil where a Go assignment copies a row
	collect collectIndex[R] // see collectIndex
	loops   loopList        // the LOOPs over the table (typed_loop.go)
	found   int32           // the slot that slot gave last (refOf)
	// of a table with secondary keys (typed_key.go): the indexes; by slot the insertion number of its row, and the one
	// the next row gets; whether a unique key is not up to date; and whether single looked for a duplicate of the row
	// that goes in next
	keys      []*keyIndex[R]
	nums      []int64
	next      int64
	unsettled bool
	checked   bool
}

// NewSlotTableOf is an empty standard or sorted table of slots; copy as for NewTableOf.
func NewSlotTableOf[R any](copy func(R) R) *SlotTableOf[R] { return &SlotTableOf[R]{copy: copy} }

// copyRow is a copy of row that shares no table with it.
func (t *SlotTableOf[R]) copyRow(row R) R {
	if t.copy == nil {
		return row
	}
	return t.copy(row)
}

// slot is the row in slot s, which a reference to the row a search finds takes (refOf).
func (t *SlotTableOf[R]) slot(s int32) *R {
	t.found = s
	return t.place(s)
}

func (t *SlotTableOf[R]) place(s int32) *R {
	b, o := slotAddress(s)
	return &t.blocks[b][o]
}

func (t *SlotTableOf[R]) gen(s int32) *uint32 {
	b, o := slotAddress(s)
	return &t.gens[b][o]
}

// newSlot is a slot for a new row holding row: a deleted one, or the next one, with a new block where the blocks are
// full.
func (t *SlotTableOf[R]) newSlot(row R) int32 {
	var s int32
	if n := len(t.free); n > 0 {
		s = t.free[n-1]
		t.free = t.free[:n-1]
	} else {
		s = t.used
		t.used++
		if b, _ := slotAddress(s); int(b) == len(t.blocks) {
			t.blocks = append(t.blocks, make([]R, blockSize(int(b))))
			t.gens = append(t.gens, make([]uint32, blockSize(int(b))))
		}
	}
	*t.slot(s) = row
	return s
}

// dropSlot deletes the row in slot s: the generation raised, the row cleared so that it keeps nothing alive, the slot
// free for the next row. The last slot handed out is given back instead, which keeps the identity order.
func (t *SlotTableOf[R]) dropSlot(s int32) {
	*t.gen(s)++
	var zero R
	*t.slot(s) = zero
	if s == t.used-1 && len(t.free) == 0 {
		t.used--
		return
	}
	t.free = append(t.free, s)
}

// rowSlot is the slot of row i, counting from 0.
func (t *SlotTableOf[R]) rowSlot(i int32) int32 {
	switch {
	case t.seq != nil:
		return t.seq.at(i)
	case t.pages != nil:
		return t.pages.at(i)
	}
	return i
}

// paged turns the identity into the paged order, before the first change that moves rows.
func (t *SlotTableOf[R]) paged() *pagedOrder {
	if t.pages == nil {
		t.pages = newPagedOrder(t.lines)
	}
	return t.pages
}

// Lines is lines( t ): the number of rows. Every statement on the table asks for them first, so this is where the
// unique secondary keys are brought up to date (settle).
func (t *SlotTableOf[R]) Lines() int32 {
	if t.unsettled {
		t.settle()
	}
	return t.lines
}

// At is row i of t (1 to Lines()), as a Go value, for the work area of a LOOP.
func (t *SlotTableOf[R]) At(i int) R { return *t.slot(t.rowSlot(int32(i - 1))) }

// row is the place of row i of t, counting from 0.
func (t *SlotTableOf[R]) row(i int32) *R { return t.slot(t.rowSlot(i)) }

// collecting is the COLLECT index of t.
func (t *SlotTableOf[R]) collecting() *collectIndex[R] { return &t.collect }

// Ref is a reference to row i of t (1 to Lines()), which stays on the row until it is deleted.
func (t *SlotTableOf[R]) Ref(i int) RefOf[R] { return t.refAt(int32(i - 1)) }

func (t *SlotTableOf[R]) refAt(i int32) RefOf[R] { return t.refSlot(t.rowSlot(i)) }

func (t *SlotTableOf[R]) refSlot(s int32) RefOf[R] {
	// a write through the reference may change the key of the row
	t.collect.drop()
	g := t.gen(s)
	if t.keys != nil {
		return RefOf[R]{P: t.slot(s), Row: keyedRow[R]{slotRow{g, *g}, t, s}}
	}
	return RefOf[R]{P: t.slot(s), Row: slotRow{g, *g}}
}

// refOf is a reference to the row at p, which a search of t has just found: the slot that t.row or t.slot gave last,
// or else the slot whose place p is.
func (t *SlotTableOf[R]) refOf(p *R) RefOf[R] { return t.refSlot(t.slotOf(p)) }

// slotOf is the slot of the row at p, as for refOf.
func (t *SlotTableOf[R]) slotOf(p *R) int32 {
	if t.found < t.used && t.place(t.found) == p {
		return t.found
	}
	for s := range t.used {
		if t.place(s) == p {
			return s
		}
	}
	panic("abap: a row found that is not in its table")
}

// slotRow is the row of a reference into a table of slots: in the table while the generation of its slot is the one
// the reference was taken with.
type slotRow struct {
	gen *uint32
	at  uint32
}

func (r slotRow) In() bool { return *r.gen == r.at }

// Append is APPEND row TO t, for a standard table: row as the last row.
func (t *SlotTableOf[R]) Append(row R) {
	t.unlocked()
	t.access()
	t.single(&row)
	t.appendRow(t.copyRow(row))
}

func (t *SlotTableOf[R]) appendRow(row R) int32 {
	if t.keys != nil {
		t.uniques(&row)
	}
	t.collect.drop()
	t.loops.inserted(t.lines)
	s := t.newSlot(row)
	switch {
	case t.seq != nil:
		t.seq.add(s)
	case t.pages != nil:
		t.pages.insert(t.lines, s)
	case s != t.lines:
		panic("abap: the identity order of a table of slots is broken")
	}
	t.lines++
	t.indexed(s)
	return s
}

// insertAt puts row in front of row i, counting from 0, of a standard or sorted table.
func (t *SlotTableOf[R]) insertAt(i int32, row R) {
	if i == t.lines {
		t.appendRow(row)
		return
	}
	if t.keys != nil {
		t.uniques(&row)
	}
	t.collect.drop()
	t.loops.inserted(i)
	p := t.paged()
	s := t.newSlot(row)
	p.insert(i, s)
	t.lines++
	t.indexed(s)
}

// Insert is INSERT row INTO TABLE t: for a sorted table whose key compare orders, row where its key belongs, in front
// of the rows with the same key; for a hashed table, under its key. With a unique key and a row of the same key in t
// nothing is inserted. It returns sy-subrc: 4 where nothing was inserted, 0 otherwise. A row that the primary key lets
// in but that would give a unique secondary key a duplicate raises CX_SY_ITAB_DUPLICATE_KEY.
func (t *SlotTableOf[R]) Insert(row R, unique bool, compare func(a, b *R) int) int32 {
	t.access()
	return t.insert(t.copyRow(row), unique, compare, true)
}

// insert is Insert of a row the table then owns; one of a block (single false) ends the program with a duplicate of a
// secondary key.
func (t *SlotTableOf[R]) insert(row R, unique bool, compare func(a, b *R) int, single bool) int32 {
	if t.hash != nil {
		if _, ok := t.hash.find(&row); ok {
			return 4
		}
		t.unlocked()
		if single {
			t.single(&row)
		}
		t.hash.put(&row, t.appendRow(row))
		return 0
	}
	at := t.lowerBound(&row, compare)
	if unique && at < t.lines && compare(t.row(at), &row) == 0 {
		return 4
	}
	t.unlocked()
	if single {
		t.single(&row)
	}
	t.insertAt(at, row)
	return 0
}

// ReadIndex is READ TABLE t INDEX n: row n and sy-subrc 0, or the zero row and 4 where there is no row n.
func (t *SlotTableOf[R]) ReadIndex(n int32) (R, int32) {
	t.access()
	if n < 1 || n > t.lines {
		var none R
		return none, 4
	}
	return *t.row(n - 1), 0
}

// ReadKey is READ TABLE t WITH TABLE KEY, with key a row holding the values of the key components: the row with that
// key and sy-subrc 0. Where there is none: for a sorted table whose key compare orders, the zero row and sy-subrc 4
// where a row with a greater key exists, 8 where none does; for a hashed table, the zero row and 4.
func (t *SlotTableOf[R]) ReadKey(key *R, compare func(a, b *R) int) (R, int32) {
	t.access()
	var none R
	if t.hash != nil {
		s, ok := t.hash.find(key)
		if !ok {
			return none, 4
		}
		return *t.slot(s), 0
	}
	at := t.lowerBound(key, compare)
	switch {
	case at == t.lines:
		return none, 8
	case compare(t.row(at), key) != 0:
		return none, 4
	}
	return *t.row(at), 0
}

// Modify is MODIFY t FROM row INDEX n, for a standard table: row n takes the value row, in its slot. It returns
// sy-subrc, 4 where n is beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *SlotTableOf[R]) Modify(row R, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if n > t.Lines() {
		return 4, nil
	}
	t.collect.drop()
	*t.row(n - 1) = t.copyRow(row)
	return 0, nil
}

// Delete is DELETE t INDEX n: row n removed, the rows behind it moving up by one. It returns sy-subrc, 4 where n is
// beyond the last row and nothing changes, or the runtime error for an n of 0 or less.
func (t *SlotTableOf[R]) Delete(n int32) (int32, error) {
	t.unlocked()
	if n < 1 {
		return 0, errInvalidIndex
	}
	if n > t.Lines() {
		return 4, nil
	}
	t.collect.drop()
	if t.hash != nil {
		t.deleteSlot(t.seq.at(n - 1))
		return 0, nil
	}
	t.loops.removed(n - 1)
	var s int32
	switch {
	case t.pages != nil:
		s = t.pages.remove(n - 1)
	case n == t.lines:
		s = n - 1
	default:
		s = t.paged().remove(n - 1)
	}
	t.unindexed(s)
	t.lines--
	t.dropSlot(s)
	return 0, nil
}

// DeleteKey is DELETE TABLE t WITH TABLE KEY of a hashed table, with key a row holding the values of the key
// components: the row of that key removed. It returns sy-subrc, 4 where there is none.
func (t *SlotTableOf[R]) DeleteKey(key *R) int32 {
	t.unlocked()
	t.access()
	s, ok := t.hash.find(key)
	if !ok {
		return 4
	}
	t.deleteSlot(s)
	return 0
}

// deleteSlot removes the row in slot s from a hashed table.
func (t *SlotTableOf[R]) deleteSlot(s int32) {
	if t.loops.inner != nil {
		// the loops count positions in the order, which counts rows, not places
		t.seq.compact()
		t.loops.removed(t.seq.place[s])
	}
	t.hash.remove(t.slot(s))
	t.unindexed(s)
	t.seq.remove(s)
	t.lines--
	t.dropSlot(s)
}

// Clear is CLEAR of a table: every row deleted, the blocks kept for the next rows.
func (t *SlotTableOf[R]) Clear() {
	t.loops.replaced()
	t.collect.drop()
	var zero R
	for s := range t.used {
		*t.gen(s)++
		*t.slot(s) = zero
	}
	t.used, t.lines, t.free, t.pages = 0, 0, nil, nil
	if t.hash != nil {
		t.hash.reset()
		t.seq = &insertionOrder{}
	}
	for _, k := range t.keys {
		k.reset()
	}
	t.unsettled = false
}

// Free is FREE of a table: every row deleted, the blocks dropped.
func (t *SlotTableOf[R]) Free() {
	t.Clear()
	t.blocks, t.gens = nil, nil
}

// lowerBound is the row, counting from 0, of the first row of a sorted t whose key is not smaller than that of key,
// Lines() where there is none.
func (t *SlotTableOf[R]) lowerBound(key *R, compare func(a, b *R) int) int32 {
	lo, hi := int32(0), t.lines
	for lo < hi {
		m := int32(uint32(lo+hi) >> 1)
		if compare(t.row(m), key) < 0 {
			lo = m + 1
		} else {
			hi = m
		}
	}
	return lo
}

// insertBlock puts rows into t as a block, as TableOf.insertBlock does; a hashed table takes them in their order, and
// a key among them or in t twice gives ITAB_DUPLICATE_KEY, nothing inserted. For the secondary keys the rows come in in
// the order of rows, whatever their places in a sorted table.
func (t *SlotTableOf[R]) insertBlock(rows []R, compare func(a, b *R) int, unique bool) error {
	t.unlocked()
	t.access()
	if t.hash != nil {
		seen := t.hash.empty()
		for k := range rows {
			if _, ok := t.hash.find(&rows[k]); ok {
				return errDuplicateKey
			}
			if _, ok := seen.find(&rows[k]); ok {
				return errDuplicateKey
			}
			seen.put(&rows[k], 0)
		}
		for _, r := range rows {
			t.insert(r, true, nil, false)
		}
		return nil
	}
	if compare == nil {
		for _, r := range rows {
			t.appendRow(r)
		}
		return nil
	}
	sorted := slices.Clone(rows)
	slices.SortStableFunc(sorted, func(a, b R) int { return compare(&a, &b) })
	if unique {
		for k := range sorted {
			if k > 0 && compare(&sorted[k-1], &sorted[k]) == 0 {
				return errDuplicateKey
			}
			if at := t.lowerBound(&sorted[k], compare); at < t.lines && compare(t.row(at), &sorted[k]) == 0 {
				return errDuplicateKey
			}
		}
	}
	first := t.next
	var numbers []int64
	if t.keys != nil {
		// the places of the sorted rows in the block, sorted the same way
		numbers = make([]int64, len(rows))
		for k := range numbers {
			numbers[k] = int64(k)
		}
		slices.SortStableFunc(numbers, func(a, b int64) int { return compare(&rows[a], &rows[b]) })
	}
	for k := len(sorted) - 1; k >= 0; k-- {
		if numbers != nil {
			t.next = first + numbers[k]
		}
		t.insertAt(t.lowerBound(&sorted[k], compare), sorted[k])
	}
	if numbers != nil {
		t.next = first + int64(len(rows))
	}
	return nil
}

// permute puts the rows in the order perm: row i is the row perm[i] was, counting from 0. The rows stay in their slots.
func (t *SlotTableOf[R]) permute(perm []int32) {
	t.collect.drop()
	slots := make([]int32, len(perm))
	for i, p := range perm {
		slots[i] = t.rowSlot(p)
	}
	if t.seq != nil {
		t.seq.set(slots)
		return
	}
	t.pages = pagedOrderOf(slots)
}

// NewHashedOf is an empty hashed table whose key is key: the Go value of the key components of a row, which must be
// equal exactly where ABAP takes two keys as equal. For components of type f, decfloat16 and decfloat34 that is open
// (docs/spec/storage.md, "Open, settled by cells"), and the lowering refuses such keys until it is settled.
// copy is as for NewTableOf.
func NewHashedOf[R any, K comparable](key func(*R) K, copy func(R) R) *SlotTableOf[R] {
	return &SlotTableOf[R]{hash: &hashKey[R, K]{key: key, slots: map[K]int32{}}, seq: &insertionOrder{}, copy: copy}
}

// CopySlotTableOf is a copy of a table that shares nothing with it, for a new table.
func CopySlotTableOf[R any](t *SlotTableOf[R]) *SlotTableOf[R] {
	c := &SlotTableOf[R]{copy: t.copy}
	if t.hash != nil {
		c.hash, c.seq = t.hash.empty(), &insertionOrder{}
	}
	for _, k := range t.keys {
		n := &keyIndex[R]{compare: k.compare, unique: k.unique}
		if k.hash != nil {
			n.hash = k.hash.empty()
		}
		c.addKey(n)
	}
	c.copyRows(t)
	return c
}

// MoveSlotTableOf is a move of src into dst, compatible tables: dst keeps its storage and takes copies of the rows of
// src, in their order. A move of a table into itself changes nothing.
func MoveSlotTableOf[R any](dst, src *SlotTableOf[R]) {
	if dst == src {
		return
	}
	src.access()
	defer dst.loops.hold()()
	dst.Clear()
	dst.copyRows(src)
}

func (t *SlotTableOf[R]) copyRows(src *SlotTableOf[R]) {
	src.access()
	for i := range src.lines {
		r := t.copyRow(*src.row(i))
		s := t.appendRow(r)
		if t.hash != nil {
			t.hash.put(&r, s)
		}
	}
}

// Sort is SORT t by the key that key copies out of a row and compare orders: the keys copied out with the positions of
// their rows, sorted, the position breaking ties, which keeps rows of an equal key in their order; then the rows put in
// that order, once each (docs/spec/storage.md, "The compiled form").
func Sort[R, K any](t sortable[R], key func(*R) K, compare func(a, b *K) int) {
	t.looping().replaced()
	n := t.Lines()
	type pair struct {
		k K
		p int32
	}
	pairs := make([]pair, n)
	for i := range n {
		pairs[i] = pair{key(t.row(i)), i}
	}
	slices.SortFunc(pairs, func(a, b pair) int {
		if c := compare(&a.k, &b.k); c != 0 {
			return c
		}
		return cmp.Compare(a.p, b.p)
	})
	perm := make([]int32, n)
	moved := false
	for i, p := range pairs {
		perm[i] = p.p
		moved = moved || p.p != int32(i)
	}
	if moved {
		t.permute(perm)
	}
}

// sortable is a table of either form, for Sort.
type sortable[R any] interface {
	Lines() int32
	row(i int32) *R
	permute(perm []int32)
	looping() *loopList
}

func (t *TableOf[R]) row(i int32) *R { return &t.rows[i] }

// permute moves the rows along the cycles of perm, each row once: row i takes the row perm[i] was.
func (t *TableOf[R]) permute(perm []int32) {
	t.collect.drop()
	t.moved()
	done := make([]bool, len(perm))
	for i := range perm {
		if done[i] || perm[i] == int32(i) {
			continue
		}
		first := t.rows[i]
		j := int32(i)
		for {
			done[j] = true
			k := perm[j]
			if k == int32(i) {
				t.rows[j] = first
				break
			}
			t.rows[j] = t.rows[k]
			j = k
		}
	}
}

func (t *SlotTableOf[R]) values() []any {
	values := make([]any, t.lines)
	for i := range t.lines {
		values[i] = *t.row(i)
	}
	return values
}

// check reports a table of slots whose slots, order or hash index break the invariants of docs/spec/storage.md, "The
// compiled form": each slot handed out either a row or free, once; the identity with no free slot; the pages and the
// insertion order consistent; the hash index holding exactly the rows, each under its own key.
func (t *SlotTableOf[R]) check() error {
	if err := checkCollect(t); err != nil {
		return err
	}
	if t.used < 0 || t.lines < 0 || t.lines+int32(len(t.free)) != t.used {
		return fmt.Errorf("a table of slots: %d rows and %d free slots of %d", t.lines, len(t.free), t.used)
	}
	if t.used > 0 {
		if b, _ := slotAddress(t.used - 1); int(b) >= len(t.blocks) || len(t.gens) != len(t.blocks) {
			return fmt.Errorf("a table of slots: slot %d beyond its blocks", t.used-1)
		}
	}
	for b := range t.blocks {
		if len(t.blocks[b]) != blockSize(b) || len(t.gens[b]) != blockSize(b) {
			return fmt.Errorf("a table of slots: block %d of %d slots", b, len(t.blocks[b]))
		}
	}
	taken := make([]bool, t.used)
	for _, s := range t.free {
		if s < 0 || s >= t.used || taken[s] {
			return fmt.Errorf("a table of slots: free slot %d", s)
		}
		taken[s] = true
	}
	var slots []int32
	switch {
	case t.hash != nil && t.pages != nil, t.hash == nil && t.seq != nil, t.hash != nil && t.seq == nil:
		return fmt.Errorf("a table of slots: a hash index without its order, or an order without its kind")
	case t.seq != nil:
		if err := t.seq.check(t.used); err != nil {
			return err
		}
		slots = t.seq.slots()
	case t.pages != nil:
		if err := t.pages.check(); err != nil {
			return err
		}
		slots = t.pages.slots()
	default:
		if len(t.free) > 0 {
			return fmt.Errorf("a table of slots: free slots in the identity order")
		}
		slots = make([]int32, t.lines)
		for i := range slots {
			slots[i] = int32(i)
		}
	}
	if int32(len(slots)) != t.lines {
		return fmt.Errorf("a table of slots: %d rows in its order, %d counted", len(slots), t.lines)
	}
	for _, s := range slots {
		if s < 0 || s >= t.used || taken[s] {
			return fmt.Errorf("a table of slots: slot %d twice or out of range", s)
		}
		taken[s] = true
	}
	if t.hash != nil {
		if t.hash.size() != int(t.lines) {
			return fmt.Errorf("a hashed table: %d keys for %d rows", t.hash.size(), t.lines)
		}
		for _, s := range slots {
			if f, ok := t.hash.find(t.slot(s)); !ok || f != s {
				return fmt.Errorf("a hashed table: the row in slot %d is not found under its key", s)
			}
		}
	}
	return t.checkKeys(slots)
}

// hashIndex is the primary key of a hashed table: the slot of each row under the Go value of its key.
type hashIndex[R any] interface {
	find(row *R) (int32, bool)
	put(row *R, s int32)
	remove(row *R)
	reset()
	size() int
	empty() hashIndex[R]
}

type hashKey[R any, K comparable] struct {
	key   func(*R) K
	slots map[K]int32
}

func (h *hashKey[R, K]) find(row *R) (int32, bool) {
	s, ok := h.slots[h.key(row)]
	return s, ok
}
func (h *hashKey[R, K]) put(row *R, s int32) { h.slots[h.key(row)] = s }
func (h *hashKey[R, K]) remove(row *R)       { delete(h.slots, h.key(row)) }
func (h *hashKey[R, K]) reset()              { clear(h.slots) }
func (h *hashKey[R, K]) size() int           { return len(h.slots) }
func (h *hashKey[R, K]) empty() hashIndex[R] { return &hashKey[R, K]{key: h.key, slots: map[K]int32{}} }

// insertionOrder is the order of a hashed table: the slots in the order the rows were inserted or last sorted, -1 for
// a deleted row, and the place of each slot in it. Once half of it is gaps it is compacted; reading a row by its
// position compacts it first, as positions count rows.
type insertionOrder struct {
	order []int32
	place []int32 // by slot: its index in order, -1 for a slot without a row
	gaps  int32
}

func (o *insertionOrder) add(s int32) {
	for int(s) >= len(o.place) {
		o.place = append(o.place, -1)
	}
	o.place[s] = int32(len(o.order))
	o.order = append(o.order, s)
}

func (o *insertionOrder) remove(s int32) {
	o.order[o.place[s]] = -1
	o.place[s] = -1
	o.gaps++
	if o.gaps*2 > int32(len(o.order)) {
		o.compact()
	}
}

func (o *insertionOrder) compact() {
	if o.gaps == 0 {
		return
	}
	order := o.order[:0]
	for _, s := range o.order {
		if s >= 0 {
			o.place[s] = int32(len(order))
			order = append(order, s)
		}
	}
	clear(o.order[len(order):])
	o.order, o.gaps = order, 0
}

func (o *insertionOrder) at(i int32) int32 {
	o.compact()
	return o.order[i]
}

func (o *insertionOrder) set(slots []int32) {
	o.order, o.gaps = slots, 0
	for i, s := range slots {
		o.place[s] = int32(i)
	}
}

func (o *insertionOrder) slots() []int32 {
	var slots []int32
	for _, s := range o.order {
		if s >= 0 {
			slots = append(slots, s)
		}
	}
	return slots
}

func (o *insertionOrder) check(used int32) error {
	var gaps int32
	for i, s := range o.order {
		switch {
		case s < 0:
			gaps++
		case s >= used || int(s) >= len(o.place) || o.place[s] != int32(i):
			return fmt.Errorf("a hashed table: slot %d at %d of its order", s, i)
		}
	}
	if gaps != o.gaps || (gaps > 0 && gaps*2 > int32(len(o.order))) {
		return fmt.Errorf("a hashed table: %d gaps in its order, %d counted", gaps, o.gaps)
	}
	for s, p := range o.place {
		if p >= 0 && (int(p) >= len(o.order) || o.order[p] != int32(s)) {
			return fmt.Errorf("a hashed table: slot %d placed at %d", s, p)
		}
	}
	return nil
}

// pagedOrder is the order of a standard or sorted table of slots after its first change that moves rows: the slot
// numbers in pages of up to maxPage, the first row of each page beside them, and per dirRows rows the page that holds
// the first of them. An insert or a delete changes one page and then the starts behind it.
type pagedOrder struct {
	pages  [][]int32
	starts []int32 // the first row of each page, counting from 0
	dir    []int32 // the page of row k * dirRows
	lines  int32
}

const (
	maxPage = 2048
	dirRows = 1024
)

// newPagedOrder is the identity of n rows as pages.
func newPagedOrder(n int32) *pagedOrder {
	slots := make([]int32, n)
	for i := range slots {
		slots[i] = int32(i)
	}
	return pagedOrderOf(slots)
}

// pagedOrderOf is the order slots as pages of half the largest page each.
func pagedOrderOf(slots []int32) *pagedOrder {
	o := &pagedOrder{lines: int32(len(slots))}
	for k := 0; k < len(slots); k += maxPage / 2 {
		o.pages = append(o.pages, slices.Clone(slots[k:min(k+maxPage/2, len(slots))]))
	}
	o.starts = make([]int32, len(o.pages))
	o.renumber(0)
	return o
}

// page is the page that holds row i, counting from 0: the last page starting at or before it.
func (o *pagedOrder) page(i int32) int {
	k := i / dirRows
	lo := int(o.dir[k])
	hi := len(o.pages) - 1
	if int(k)+1 < len(o.dir) {
		hi = int(o.dir[k+1])
	}
	for lo < hi {
		m := int(uint(lo+hi+1) >> 1)
		if o.starts[m] <= i {
			lo = m
		} else {
			hi = m - 1
		}
	}
	return lo
}

func (o *pagedOrder) at(i int32) int32 {
	p := o.page(i)
	return o.pages[p][i-o.starts[p]]
}

// insert puts slot s in front of row i, i == lines appending it; a page grown beyond maxPage splits into two halves.
func (o *pagedOrder) insert(i int32, s int32) {
	if len(o.pages) == 0 {
		o.pages, o.starts = [][]int32{{s}}, []int32{0}
		o.lines = 1
		o.renumber(0)
		return
	}
	var p int
	if i == o.lines {
		p = len(o.pages) - 1
	} else {
		p = o.page(i)
	}
	o.pages[p] = slices.Insert(o.pages[p], int(i-o.starts[p]), s)
	o.lines++
	if len(o.pages[p]) > maxPage {
		half := len(o.pages[p]) / 2
		second := slices.Clone(o.pages[p][half:])
		o.pages[p] = o.pages[p][:half:half]
		o.pages = slices.Insert(o.pages, p+1, second)
		o.starts = slices.Insert(o.starts, p+1, 0)
	}
	o.renumber(p)
}

// remove takes row i out and gives its slot; an empty page goes.
func (o *pagedOrder) remove(i int32) int32 {
	p := o.page(i)
	at := int(i - o.starts[p])
	s := o.pages[p][at]
	o.pages[p] = slices.Delete(o.pages[p], at, at+1)
	o.lines--
	if len(o.pages[p]) == 0 {
		o.pages = slices.Delete(o.pages, p, p+1)
		o.starts = slices.Delete(o.starts, p, p+1)
	}
	o.renumber(p)
	return s
}

// renumber works out the starts of the pages from page p on, and the directory behind them.
func (o *pagedOrder) renumber(p int) {
	if p >= len(o.pages) {
		p = len(o.pages) - 1
	}
	if p < 0 {
		o.dir = o.dir[:0]
		return
	}
	for q := p; q < len(o.pages); q++ {
		if q == 0 {
			o.starts[0] = 0
		} else {
			o.starts[q] = o.starts[q-1] + int32(len(o.pages[q-1]))
		}
	}
	// the rows in front of page p lie in the pages in front of it, which kept their places
	want := int((o.lines + dirRows - 1) / dirRows)
	k := int((o.starts[p] + dirRows - 1) / dirRows)
	o.dir = o.dir[:min(k, len(o.dir))]
	q := p
	for ; k < want; k++ {
		row := int32(k) * dirRows
		for q+1 < len(o.pages) && o.starts[q+1] <= row {
			q++
		}
		o.dir = append(o.dir, int32(q))
	}
}

func (o *pagedOrder) slots() []int32 {
	var slots []int32
	for _, p := range o.pages {
		slots = append(slots, p...)
	}
	return slots
}

func (o *pagedOrder) check() error {
	var start int32
	for p, page := range o.pages {
		if len(page) == 0 || len(page) > maxPage || o.starts[p] != start {
			return fmt.Errorf("a table of slots: page %d of %d rows starting at %d", p, len(page), o.starts[p])
		}
		start += int32(len(page))
	}
	if start != o.lines || len(o.starts) != len(o.pages) {
		return fmt.Errorf("a table of slots: %d rows in pages, %d counted", start, o.lines)
	}
	if len(o.dir) != int((o.lines+dirRows-1)/dirRows) {
		return fmt.Errorf("a table of slots: a directory of %d for %d rows", len(o.dir), o.lines)
	}
	for k, p := range o.dir {
		row := int32(k) * dirRows
		if o.starts[p] > row || o.starts[p]+int32(len(o.pages[p])) <= row {
			return fmt.Errorf("a table of slots: row %d not in page %d of the directory", row, p)
		}
	}
	return nil
}
