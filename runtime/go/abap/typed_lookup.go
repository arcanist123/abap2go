package abap

import (
	"cmp"
	"slices"
)

// The lookup form of CORRESPONDING in compiled code, what
// CorrespondingLookup does on the generic path. The rows of the table are changed where they are: a pointer to the row
// and one to the row found are all that assign gets, so no row is copied. What the compiled code gives:
//
//   - part and fill, for the key of the lookup table, as FilterBySorted and FilterByHashed take them (typed_filter.go);
//   - assign gives a row the components of the row found for it;
//   - rekey is set where assign may write a component of a key of the table, primary or secondary: only then are its
//     keys looked at behind the last row. compare and unique are its primary key then, compare nil for no sorted one.

// LookupSorted is CORRESPONDING type( dst FROM by USING … ) in place, by in the order of a sorted key.
func LookupSorted[R, F any](dst Tab[R], by Tab[F], part func(f *F, r *R) int, assign func(r *R, f *F),
	rekey bool, compare func(a, b *R) int, unique bool) {
	n, m := lookupLines(dst, by)
	if rekey {
		defer dst.rearranged(compare, unique)
	}
	for k := range n {
		r := dst.row(k)
		lo, hi := int32(0), m
		for lo < hi {
			mid := int32(uint32(lo+hi) >> 1)
			if part(by.row(mid), r) < 0 {
				lo = mid + 1
			} else {
				hi = mid
			}
		}
		if lo < m {
			if f := by.row(lo); part(f, r) == 0 {
				assign(r, f)
			}
		}
	}
}

// LookupHashed is CORRESPONDING type( dst FROM by USING … ) in place, by with a hashed key: fill sets its components in
// a key row, which starts as initial(), from a row of dst.
func LookupHashed[R, F any](dst Tab[R], by hashedRows[F], initial func() F, fill func(f *F, r *R), assign func(r *R, f *F),
	rekey bool, compare func(a, b *R) int, unique bool) {
	n, _ := lookupLines[R, F](dst, by)
	if rekey {
		defer dst.rearranged(compare, unique)
	}
	key := initial()
	for k := range n {
		r := dst.row(k)
		fill(&key, r)
		if f := by.hashed(&key); f != nil {
			assign(r, f)
		}
	}
}

// lookupLines is the numbers of rows of both tables. The lookup table may not be the table changed, nor that table by a
// secondary key.
func lookupLines[R, F any](dst Tab[R], by Tab[F]) (n, m int32) {
	same := any(dst) == any(by)
	if k, ok := any(by).(keyedTab[R]); ok {
		same = same || any(k.base()) == any(dst)
	}
	if same {
		panic(errCorrespondingSelf)
	}
	dst.collecting().drop()
	return dst.Lines(), by.Lines()
}

func (t *TableOf[R]) rearranged(compare func(a, b *R) int, unique bool) { reorder(t, compare, unique) }
func (t *PagedTableOf[R]) rearranged(compare func(a, b *R) int, unique bool) {
	reorder(t, compare, unique)
}

func (t *SlotTableOf[R]) rearranged(compare func(a, b *R) int, unique bool) {
	if t.hash != nil {
		t.hash.reset()
		for _, s := range t.slots() {
			t.hash.put(t.place(s), s)
		}
		if t.hash.size() != int(t.lines) {
			duplicateRows(t)
		}
	} else {
		reorder(t, compare, unique)
	}
	for _, k := range t.keys {
		k.order, k.stale, k.dirty = nil, true, nil
		t.unsettled = t.unsettled || k.unique
	}
	t.access()
}

func (k *keyIndex[R]) rearranged(func(a, b *R) int, bool) {
	panic("abap: rows rearranged by a secondary key")
}

// rearrangedTab is a table of any form, for reorder.
type rearrangedTab[R any] interface {
	sortable[R]
	Clear()
}

// duplicateRows ends the program where the rows of t took a duplicate of its unique primary key. They are deleted, as
// no order or index holds them any more, and no loop over them goes on.
func duplicateRows[R any](t rearrangedTab[R]) {
	loops := t.looping()
	loops.inner = nil
	for _, k := range loops.secondary {
		k.inner = nil
	}
	t.Clear()
	panic(errDuplicateKey)
}

// reorder puts the rows of a sorted table, whose key compare orders, in the order of the key again after any of them
// changed, rows of an equal key in the order they had. Nothing moves where the order still holds. Two rows of a unique
// key end the program. compare is nil for a table without an order.
func reorder[R any](t rearrangedTab[R], compare func(a, b *R) int, unique bool) {
	if compare == nil {
		return
	}
	n := t.Lines()
	inOrder := true
	for i := int32(1); i < n && inOrder; i++ {
		c := compare(t.row(i-1), t.row(i))
		if c == 0 && unique {
			duplicateRows(t)
		}
		inOrder = c <= 0
	}
	if inOrder {
		return
	}
	perm := make([]int32, n)
	for i := range perm {
		perm[i] = int32(i)
	}
	slices.SortFunc(perm, func(a, b int32) int {
		if c := compare(t.row(a), t.row(b)); c != 0 {
			return c
		}
		return cmp.Compare(a, b)
	})
	for i := 1; unique && i < len(perm); i++ {
		if compare(t.row(perm[i-1]), t.row(perm[i])) == 0 {
			duplicateRows(t)
		}
	}
	t.permute(perm)
}
