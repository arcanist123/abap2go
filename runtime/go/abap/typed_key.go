package abap

// Secondary keys in compiled code, what table_secondary.go does on the generic path. A
// table type with secondary keys holds its rows in slots (SlotTableOf), and each key has an index over the slot
// numbers (keyIndex). The index is a table of its own for the statements (Tab): its rows are those of the table, in
// the order of the key, so that READ, LOOP, MODIFY, DELETE and LINES OF by a key are the same functions as by the
// primary key, given t.By(n) instead of t.

import (
	"cmp"
	"fmt"
	"slices"
)

// keyIndex is the index of a secondary key of t. A sorted key orders the rows by its components, those of an equal key
// the last inserted first; a hashed key in the order they were inserted.
//
// The index of a non-unique key is stale until the key is first used, and follows every change from then on. That of a
// unique key always follows, since a row that gives it a duplicate is refused. A row whose key components are about to
// be written through a field symbol or a reference is taken out of the index while its key is still the old one, and
// is dirty: it goes back where its new key belongs before the index is used again, for a unique key at the next access
// to the table (SlotTableOf.settle).
type keyIndex[R any] struct {
	t       *SlotTableOf[R]
	compare func(a, b *R) int // a sorted key: the order of its components
	hash    hashIndex[R]      // a hashed key
	unique  bool
	order   *pagedOrder // the slots in the order of the key; nil: stale, or the order of a hashed key not used yet
	stale   bool
	dirty   map[int32]struct{}
	loops   loopList // the LOOPs by the key; their positions count in its order
}

// KeyOf is the type of a table by a secondary key, as By gives it, for the variables of a program.
type KeyOf[R any] = keyIndex[R]

// AddSortedKey gives the new table t a sorted secondary key, whose components compare orders.
func AddSortedKey[R any](t *SlotTableOf[R], compare func(a, b *R) int, unique bool) {
	t.addKey(&keyIndex[R]{compare: compare, unique: unique})
}

// AddHashedKey gives the new table t a hashed secondary key, key its Go value as for NewHashedOf.
func AddHashedKey[R any, K comparable](t *SlotTableOf[R], key func(*R) K) {
	t.addKey(&keyIndex[R]{hash: &hashKey[R, K]{key: key, slots: map[K]int32{}}, unique: true})
}

func (t *SlotTableOf[R]) addKey(k *keyIndex[R]) {
	k.t = t
	k.reset()
	t.keys = append(t.keys, k)
	t.loops.secondary = append(t.loops.secondary, &k.loops)
}

// By is the table in the order of its secondary key number n, from 1, for the statements by that key.
func (t *SlotTableOf[R]) By(n int) *keyIndex[R] { return t.keys[n-1] }

// Empty is t IS INITIAL of a table with secondary keys, which is no access to it as Lines is.
func (t *SlotTableOf[R]) Empty() bool { return t.lines == 0 }

// reset makes the index that of a table without rows.
func (k *keyIndex[R]) reset() {
	k.order, k.stale, k.dirty = nil, !k.unique, nil
	if k.hash != nil {
		k.hash.reset()
	} else if k.unique {
		k.order = pagedOrderOf(nil)
	}
}

// compareSlots is the order of the index, of two rows given by their slots.
func (k *keyIndex[R]) compareSlots(a, b int32) int {
	t := k.t
	if k.compare == nil {
		return cmp.Compare(t.nums[a], t.nums[b])
	}
	if c := k.compare(t.place(a), t.place(b)); c != 0 {
		return c
	}
	return cmp.Compare(t.nums[b], t.nums[a])
}

// position is where slot s is in the order, or where it belongs.
func (k *keyIndex[R]) position(s int32) int32 {
	lo, hi := int32(0), k.order.lines
	for lo < hi {
		m := int32(uint32(lo+hi) >> 1)
		if k.compareSlots(k.order.at(m), s) < 0 {
			lo = m + 1
		} else {
			hi = m
		}
	}
	return lo
}

// holder is the slot of a row in the index whose key is that of v, -1 for none, for a unique key.
func (k *keyIndex[R]) holder(v *R) int32 {
	if k.hash != nil {
		if s, ok := k.hash.find(v); ok {
			return s
		}
		return -1
	}
	lo, hi := int32(0), k.order.lines
	for lo < hi {
		m := int32(uint32(lo+hi) >> 1)
		if k.compare(k.t.place(k.order.at(m)), v) < 0 {
			lo = m + 1
		} else {
			hi = m
		}
	}
	if lo < k.order.lines {
		if s := k.order.at(lo); k.compare(k.t.place(s), v) == 0 {
			return s
		}
	}
	return -1
}

// put puts the new row in slot s into the index.
func (k *keyIndex[R]) put(s int32) {
	if k.stale {
		return
	}
	if k.hash != nil {
		k.hash.put(k.t.place(s), s)
	}
	if k.order == nil {
		return
	}
	at := k.position(s)
	k.order.insert(at, s)
	k.loops.inserted(at)
}

// remove takes the row in slot s, which is about to be deleted, out of the index.
func (k *keyIndex[R]) remove(s int32) {
	if k.stale {
		return
	}
	_, dirty := k.dirty[s]
	delete(k.dirty, s)
	if k.hash != nil && !dirty {
		k.hash.remove(k.t.place(s))
	}
	if k.order == nil || dirty && k.hash == nil {
		return
	}
	at := k.position(s)
	k.order.remove(at)
	k.loops.removed(at)
}

// touch makes the row in slot s dirty, before its key components are written. The order of a hashed key does not
// depend on them.
func (k *keyIndex[R]) touch(s int32) {
	if k.unique {
		k.t.unsettled = true
	}
	if k.stale {
		return
	}
	if _, ok := k.dirty[s]; ok {
		return
	}
	if k.hash != nil {
		k.hash.remove(k.t.place(s))
	} else {
		k.order.remove(k.position(s))
	}
	if k.dirty == nil {
		k.dirty = map[int32]struct{}{}
	}
	k.dirty[s] = struct{}{}
}

// touched tells the index that the key components of the row in slot s were written: a row that went back into the
// index between touch and the write, as the value written was worked out with the table, leaves the index stale.
func (k *keyIndex[R]) touched(s int32) {
	if _, ok := k.dirty[s]; ok || k.stale {
		return
	}
	k.order, k.stale, k.dirty = nil, true, nil
	if k.unique {
		k.t.unsettled = true
	}
}

// fresh brings the index up to date. A duplicate of a unique key ends the program with ITAB_DUPLICATE_KEY and leaves
// the index as it was.
func (k *keyIndex[R]) fresh() {
	if !k.stale && len(k.dirty) > 16 && int32(len(k.dirty)) > k.t.lines/4 {
		k.stale = true
	}
	if k.stale {
		k.build()
		return
	}
	for s := range k.dirty {
		if k.unique && k.holder(k.t.place(s)) >= 0 {
			panic(errDuplicateKey)
		}
		if k.hash != nil {
			k.hash.put(k.t.place(s), s)
		} else {
			k.order.insert(k.position(s), s)
		}
		delete(k.dirty, s)
	}
	k.dirty = nil
}

// build builds the index from the rows.
func (k *keyIndex[R]) build() {
	t := k.t
	slots := t.slots()
	if k.hash != nil {
		k.hash.reset()
		for _, s := range slots {
			k.hash.put(t.place(s), s)
		}
		if k.hash.size() != len(slots) {
			panic(errDuplicateKey)
		}
		k.order, k.stale, k.dirty = nil, false, nil
		return
	}
	slices.SortFunc(slots, k.compareSlots)
	for i := 1; k.unique && i < len(slots); i++ {
		if k.compare(t.place(slots[i-1]), t.place(slots[i])) == 0 {
			panic(errDuplicateKey)
		}
	}
	k.order, k.stale, k.dirty = pagedOrderOf(slots), false, nil
}

// slots is the slots of the rows in the order of the table, in a slice of its own.
func (t *SlotTableOf[R]) slots() []int32 {
	switch {
	case t.seq != nil:
		return t.seq.slots()
	case t.pages != nil:
		return t.pages.slots()
	}
	slots := make([]int32, t.lines)
	for i := range slots {
		slots[i] = int32(i)
	}
	return slots
}

// settle is the delayed update of the unique secondary keys,
// which every access to the table does first: rows whose key was written through a field symbol or a
// reference go back into the indexes, and a duplicate ends the program with ITAB_DUPLICATE_KEY.
func (t *SlotTableOf[R]) settle() {
	for _, k := range t.keys {
		if k.unique && (k.stale || len(k.dirty) > 0) {
			k.fresh()
		}
	}
	t.unsettled = false
}

func (t *SlotTableOf[R]) access() {
	if t.unsettled {
		t.settle()
	}
}

// duplicate reports whether the row v would give a unique secondary key a duplicate.
func (t *SlotTableOf[R]) duplicate(v *R) bool {
	for _, k := range t.keys {
		if k.unique && k.holder(v) >= 0 {
			return true
		}
	}
	return false
}

// single is the check of the unique secondary keys for a single row that the statement is about to put in, behind the
// checks of the primary key: CX_SY_ITAB_DUPLICATE_KEY for a duplicate. A row of a block is checked as it is put in, and
// ends the program (unique).
func (t *SlotTableOf[R]) single(row *R) {
	if t.keys == nil {
		return
	}
	t.access()
	if t.duplicate(row) {
		Raise(CxItabDuplicateKey, nil)
	}
	t.checked = true
}

func (t *TableOf[R]) single(*R) {}

// uniques is the check of the unique secondary keys for the row that goes in now, unless single made it.
func (t *SlotTableOf[R]) uniques(row *R) {
	if t.checked {
		t.checked = false
		return
	}
	t.access()
	if t.duplicate(row) {
		panic(errDuplicateKey)
	}
}

// indexed puts the new row in slot s into the secondary indexes.
func (t *SlotTableOf[R]) indexed(s int32) {
	if t.keys == nil {
		return
	}
	for int(s) >= len(t.nums) {
		t.nums = append(t.nums, 0)
	}
	t.nums[s] = t.next
	t.next++
	for _, k := range t.keys {
		k.put(s)
	}
}

// unindexed takes the row in slot s, about to be deleted, out of the secondary indexes.
func (t *SlotTableOf[R]) unindexed(s int32) {
	for _, k := range t.keys {
		k.remove(s)
	}
}

// removeSlots deletes the rows in the slots gone, which an index of a secondary key gave.
func (t *SlotTableOf[R]) removeSlots(gone []int32) {
	t.collect.drop()
	if t.hash != nil {
		for _, s := range gone {
			t.deleteSlot(s)
		}
		return
	}
	positions := make([]int32, 0, len(gone))
	if t.pages == nil {
		positions = append(positions, gone...)
		slices.Sort(positions)
	} else {
		set := make(map[int32]struct{}, len(gone))
		for _, s := range gone {
			set[s] = struct{}{}
		}
		at := int32(0)
		for _, page := range t.pages.pages {
			for _, s := range page {
				if len(set) == 1 {
					// the usual case, one row
					if s == gone[0] {
						positions = append(positions, at)
					}
				} else if _, ok := set[s]; ok {
					positions = append(positions, at)
				}
				at++
			}
		}
	}
	t.removeRows(positions)
}

// keyedTab is a table with secondary keys, or the table by one of them.
type keyedTab[R any] interface{ base() *SlotTableOf[R] }

func (t *SlotTableOf[R]) base() *SlotTableOf[R] { return t }
func (k *keyIndex[R]) base() *SlotTableOf[R]    { return k.t }

// ChangeRow is the change of row, a row of in, by MODIFY: put gives it the work area or the components TRANSPORTING
// names, keys are the numbers of the secondary keys with a component among them. A key that a LOOP runs by ends the
// program with ITAB_ACTIVE_KEY_VIOLATION, whatever the value, and a duplicate of a unique one with ITAB_DUPLICATE_KEY;
// the row is then unchanged. The row keeps its place among the rows of the key it then has.
func ChangeRow[R any](in keyedTab[R], row *R, put func(*R), keys ...int) {
	t := in.base()
	for _, n := range keys {
		if t.keys[n-1].loops.live() != nil {
			panic(errActiveKeyViolation)
		}
	}
	s := t.slotOf(row)
	v := *row
	put(&v)
	var changed []*keyIndex[R]
	for _, n := range keys {
		k := t.keys[n-1]
		if k.hash == nil && k.compare(row, &v) == 0 {
			continue
		}
		if k.unique {
			switch at := k.holder(&v); {
			case at == s:
				continue
			case at >= 0:
				panic(errDuplicateKey)
			}
		}
		changed = append(changed, k)
	}
	for _, k := range changed {
		k.touch(s)
	}
	*row = v
	t.access()
}

// adding makes the row at p of a table with secondary keys dirty in all of them, before COLLECT adds to it, and
// returns what brings the unique ones up to date behind that; nil for a table without.
func (t *SlotTableOf[R]) adding(p *R) func() {
	if t.keys == nil {
		return nil
	}
	s := t.slotOf(p)
	for _, k := range t.keys {
		k.touch(s)
	}
	return t.access
}

func (t *TableOf[R]) adding(*R) func() { return nil }

// keyedRow is the row of a reference into a table with secondary keys, which a write through the reference tells of
// the keys it reaches.
type keyedRow[R any] struct {
	slotRow
	t *SlotTableOf[R]
	s int32
}

// keyedPlace is a keyedRow of any row type: write is called before a write into the place at path, whose secondary
// key components the lock gives per key, written behind it.
type keyedPlace interface {
	write(secondary [][]string, path string)
	written(secondary [][]string, path string)
}

// write ends the program where a LOOP runs by a key that the write reaches, and makes the row dirty in the others.
func (r keyedRow[R]) write(secondary [][]string, path string) {
	for i, paths := range secondary {
		if overlap(paths, path) && r.t.keys[i].loops.live() != nil {
			panic(errReadOnly)
		}
	}
	for i, paths := range secondary {
		if overlap(paths, path) {
			r.t.keys[i].touch(r.s)
		}
	}
}

func (r keyedRow[R]) written(secondary [][]string, path string) {
	if !r.In() {
		return
	}
	for i, paths := range secondary {
		if overlap(paths, path) {
			r.t.keys[i].touched(r.s)
		}
	}
}

// Written follows a statement that wrote at path through the field symbol or the reference r into a row of a table
// with secondary keys: where the statement used the table between W and the write, the indexes may hold the row under
// its old key.
func (r RefOf[T]) Written(path string) {
	if r.P == nil || r.Lock == nil || r.Lock.Secondary == nil {
		return
	}
	if k, ok := r.Row.(keyedPlace); ok {
		k.written(r.Lock.Secondary, path)
	}
}

// The index as a table (Tab).

// Lines is the number of rows, an access to the table, for which the index is up to date then.
func (k *keyIndex[R]) Lines() int32 {
	k.t.access()
	if k.stale || len(k.dirty) > 0 {
		k.fresh()
	}
	if k.order == nil {
		slots := k.t.slots()
		slices.SortFunc(slots, k.compareSlots)
		k.order = pagedOrderOf(slots)
	}
	return k.t.lines
}

func (k *keyIndex[R]) At(i int) R     { return *k.row(int32(i - 1)) }
func (k *keyIndex[R]) row(i int32) *R { return k.t.slot(k.order.at(i)) }

// Delete is DELETE t INDEX n USING KEY, as SlotTableOf.Delete.
func (k *keyIndex[R]) Delete(n int32) (int32, error) {
	k.unlocked()
	if n < 1 {
		return 0, errInvalidIndex
	}
	if n > k.Lines() {
		return 4, nil
	}
	k.removeRows([]int32{n - 1})
	return 0, nil
}

func (k *keyIndex[R]) removeRows(gone []int32) {
	slots := make([]int32, len(gone))
	for i, at := range gone {
		slots[i] = k.order.at(at)
	}
	k.t.removeSlots(slots)
}

// DeleteKey is DELETE TABLE t WITH TABLE KEY of a hashed secondary key, as SlotTableOf.DeleteKey.
func (k *keyIndex[R]) DeleteKey(key *R) int32 {
	k.unlocked()
	k.t.access()
	s, ok := k.hash.find(key)
	if !ok {
		return 4
	}
	k.t.removeSlots([]int32{s})
	return 0
}

func (k *keyIndex[R]) hashed(key *R) *R {
	k.t.access()
	if s, ok := k.hash.find(key); ok {
		return k.t.slot(s)
	}
	return nil
}

func (k *keyIndex[R]) copyRow(row R) R              { return k.t.copyRow(row) }
func (k *keyIndex[R]) endRow(p *R)                  { k.t.endRow(p) }
func (k *keyIndex[R]) written(p, by *R) bool        { return k.t.written(p, by) }
func (k *keyIndex[R]) collecting() *collectIndex[R] { return &k.t.collect }
func (k *keyIndex[R]) looping() *loopList           { return &k.loops }
func (k *keyIndex[R]) refAt(i int32) RefOf[R]       { return k.t.refSlot(k.order.at(i)) }
func (k *keyIndex[R]) refOf(p *R) RefOf[R]          { return k.t.refOf(p) }

func (k *keyIndex[R]) StartLoop(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop {
	return k.loops.start(s, from, hasFrom, step, hasStep, where)
}

func (k *keyIndex[R]) NextWhere(l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool {
	return nextWhere(k.Lines(), k.row, l, to, hasTo, where)
}

func (k *keyIndex[R]) EndLoop(l *TabLoop) { k.loops.end(l) }
func (k *keyIndex[R]) CurrentLine() int32 { return k.loops.currentLine() }

// No statement puts a row in, clears or sorts by a secondary key.
func (k *keyIndex[R]) Clear()            { panic("abap: CLEAR by a secondary key") }
func (k *keyIndex[R]) insertAt(int32, R) { panic("abap: an insert by a secondary key") }
func (k *keyIndex[R]) single(*R)         { panic("abap: an insert by a secondary key") }
func (k *keyIndex[R]) adding(*R) func()  { panic("abap: COLLECT by a secondary key") }
func (k *keyIndex[R]) insertBlock([]R, func(a, b *R) int, bool) error {
	panic("abap: an insert by a secondary key")
}

// pending is the numbers, from 0, of the secondary keys whose index waits for the next access or use.
func (t *SlotTableOf[R]) pending() []int {
	var keys []int
	for i, k := range t.keys {
		if k.stale || len(k.dirty) > 0 {
			keys = append(keys, i)
		}
	}
	return keys
}

// checkKeys reports a secondary index of t that is not stale and does not hold exactly the rows that are not dirty, in
// the order of its key, or that holds two rows of a unique key.
func (t *SlotTableOf[R]) checkKeys(slots []int32) error {
	for n, k := range t.keys {
		fail := func(format string, args ...any) error {
			return fmt.Errorf("the secondary key %d: %s", n+1, fmt.Sprintf(format, args...))
		}
		if k.unique && (k.stale || len(k.dirty) > 0) && !t.unsettled {
			return fail("a unique key not up to date in a table that says it is")
		}
		if k.stale {
			continue
		}
		rows := map[int32]bool{}
		for _, s := range slots {
			rows[s] = true
		}
		for s := range k.dirty {
			if !rows[s] {
				return fail("slot %d dirty without a row", s)
			}
		}
		if k.hash != nil {
			if k.hash.size() != len(slots)-len(k.dirty) {
				return fail("%d keys for %d rows, %d of them dirty", k.hash.size(), len(slots), len(k.dirty))
			}
			for _, s := range slots {
				if _, dirty := k.dirty[s]; dirty {
					continue
				}
				if f, ok := k.hash.find(t.place(s)); !ok || f != s {
					return fail("the row in slot %d is not found under its key", s)
				}
			}
		}
		if k.order == nil {
			if k.hash == nil {
				return fail("no order")
			}
			continue
		}
		if err := k.order.check(); err != nil {
			return fail("%v", err)
		}
		want := len(slots)
		if k.hash == nil {
			want -= len(k.dirty)
		}
		ordered := k.order.slots()
		if len(ordered) != want {
			return fail("%d rows in its order for %d", len(ordered), want)
		}
		for i, s := range ordered {
			if !rows[s] {
				return fail("slot %d without a row in its order", s)
			}
			if i == 0 {
				continue
			}
			if k.compareSlots(ordered[i-1], s) >= 0 {
				return fail("row %d not behind the row before it", i+1)
			}
			if k.unique && k.compare != nil && k.compare(t.place(ordered[i-1]), t.place(s)) == 0 {
				return fail("row %d has the key of the row before it", i+1)
			}
		}
	}
	return nil
}

// KeyedTable is the table type t with secondary keys, for the runtime type of a table of compiled code.
func KeyedTable(t Type, keys ...Key) Type {
	tt := *t.Table
	tt.Secondary = keys
	return TableTypeOf(&tt)
}
