package abap

import (
	"math/rand/v2"
	"reflect"
	"slices"
	"testing"
)

func TestSlotAddress(t *testing.T) {
	var b, o int32
	for s := range int32(5000) {
		gb, gofs := slotAddress(s)
		if gb != b || gofs != o {
			t.Fatalf("slot %d at block %d, offset %d; want %d, %d", s, gb, gofs, b, o)
		}
		if o++; int(o) == blockSize(int(b)) {
			b, o = b+1, 0
		}
	}
}

func slotRows[R any](t *SlotTableOf[R]) []R {
	rows := []R{}
	for i := 1; i <= int(t.Lines()); i++ {
		rows = append(rows, t.At(i))
	}
	return rows
}

func mustCheck(t *testing.T, what string, values ...any) {
	t.Helper()
	if err := CheckTyped(values...); err != nil {
		t.Fatalf("%s: %v", what, err)
	}
}

// A standard and a sorted table of slots against the same tables with rows next to each other, through random
// appends, inserts, modifies and deletes, many enough to split and drop pages.
func TestSlotTableAgainstTableOf(t *testing.T) {
	rnd := rand.New(rand.NewPCG(1, 2))
	for _, sorted := range []bool{false, true} {
		slot, next := &SlotTableOf[typedRow]{}, &TableOf[typedRow]{}
		for step := range 30000 {
			n := slot.Lines()
			row := typedRow{string(rune('a' + rnd.IntN(26))), rnd.Int32N(50)}
			switch op := rnd.IntN(10); {
			case sorted && op < 6:
				unique := op == 0
				if a, b := slot.Insert(row, unique, typedKey), next.Insert(row, unique, typedKey); a != b {
					t.Fatalf("step %d: Insert sy-subrc %d, %d", step, a, b)
				}
			case op < 5:
				slot.Append(row)
				next.Append(row)
			case op < 6:
				at := rnd.Int32N(n + 1)
				slot.insertAt(at, row)
				next.rows = slices.Insert(next.rows, int(at), row)
			case op < 7 && !sorted:
				i := rnd.Int32N(n+2) - 1
				a, aerr := slot.Modify(row, i)
				b, berr := next.Modify(row, i)
				if a != b || aerr != berr {
					t.Fatalf("step %d: Modify(%d) %d %v, %d %v", step, i, a, aerr, b, berr)
				}
			case op < 9 || n > 3000:
				i := rnd.Int32N(n+2) - 1
				if rnd.IntN(4) == 0 {
					i = n // the last row keeps the identity
				}
				a, aerr := slot.Delete(i)
				b, berr := next.Delete(i)
				if a != b || aerr != berr {
					t.Fatalf("step %d: Delete(%d) %d %v, %d %v", step, i, a, aerr, b, berr)
				}
			default:
				key := typedRow{row.F_k, row.F_n}
				if sorted {
					ar, a := slot.ReadKey(&key, typedKey)
					br, b := next.ReadKey(&key, typedKey)
					if ar != br || a != b {
						t.Fatalf("step %d: ReadKey %v %d, %v %d", step, ar, a, br, b)
					}
				}
				i := rnd.Int32N(n+2) - 1
				ar, a := slot.ReadIndex(i)
				br, b := next.ReadIndex(i)
				if ar != br || a != b {
					t.Fatalf("step %d: ReadIndex(%d) %v %d, %v %d", step, i, ar, a, br, b)
				}
			}
			if step%97 == 0 || slot.Lines() < 3 {
				mustCheck(t, "slots", slot)
				if got, want := slotRows(slot), next.rows; !reflect.DeepEqual(got, append([]typedRow{}, want...)) {
					t.Fatalf("step %d, sorted %v: rows %v, want %v", step, sorted, got, want)
				}
			}
		}
		if slot.pages == nil {
			t.Fatalf("sorted %v: the paged order was never built", sorted)
		}
	}
}

// The identity order holds while rows are only appended and the last one deleted.
func TestSlotTableIdentity(t *testing.T) {
	tab := &SlotTableOf[int32]{}
	for i := range int32(3000) {
		tab.Append(i)
	}
	tab.Delete(3000)
	tab.Append(7)
	if tab.pages != nil || tab.Lines() != 3000 || tab.At(3000) != 7 || tab.At(1017) != 1016 {
		t.Fatalf("identity lost: pages %v, %d rows", tab.pages != nil, tab.Lines())
	}
	mustCheck(t, "identity", tab)
	tab.Delete(1)
	if tab.pages == nil || tab.At(1) != 1 {
		t.Fatalf("a delete in front kept the identity")
	}
	mustCheck(t, "paged", tab)
}

// A reference into a row stays on it while other rows move, and is not bound once the row is deleted or the table
// cleared or freed; a later row in the same slot does not bind it again.
func TestSlotTableReferences(t *testing.T) {
	tab := &SlotTableOf[typedRow]{}
	for i := range int32(20) {
		tab.Append(typedRow{"r", i})
	}
	ref := tab.Ref(10)
	tab.insertAt(0, typedRow{"x", 99})
	tab.Delete(3)
	Sort(tab, func(r *typedRow) int32 { return -r.F_n }, func(a, b *int32) int { return Order(*a, *b) })
	if !ref.Bound() || ref.P.F_n != 9 {
		t.Fatalf("the reference left its row: %v %v", ref.Bound(), *ref.P)
	}
	ref.P.F_k = "changed"
	found := false
	for _, r := range slotRows(tab) {
		found = found || r == typedRow{"changed", 9}
	}
	if !found {
		t.Fatalf("a write through the reference did not reach the table")
	}
	for i := 1; i <= int(tab.Lines()); i++ {
		if tab.At(i).F_n == 9 {
			tab.Delete(int32(i))
			break
		}
	}
	tab.Append(typedRow{"new", 100})
	if ref.Bound() {
		t.Fatalf("a reference to a deleted row is bound")
	}
	for _, drop := range []func(*SlotTableOf[typedRow]){(*SlotTableOf[typedRow]).Clear, (*SlotTableOf[typedRow]).Free} {
		r := tab.Ref(1)
		drop(tab)
		tab.Append(typedRow{"again", 1})
		if r.Bound() {
			t.Fatalf("a reference survives CLEAR or FREE")
		}
		mustCheck(t, "after CLEAR or FREE", tab)
	}
}

func hashedTypedRow() *SlotTableOf[typedRow] {
	return NewHashedOf(func(r *typedRow) string { return r.F_k }, nil)
}

// A hashed table against a map and a slice: rows in the order of insertion, gaps skipped, the key unique.
func TestHashedSlotTable(t *testing.T) {
	rnd := rand.New(rand.NewPCG(3, 4))
	tab := hashedTypedRow()
	var order []typedRow
	for step := range 20000 {
		row := typedRow{string(rune('a'+rnd.IntN(26))) + string(rune('a'+rnd.IntN(26))), rnd.Int32N(9)}
		has := slices.IndexFunc(order, func(r typedRow) bool { return r.F_k == row.F_k })
		switch rnd.IntN(4) {
		case 0, 1:
			rc := tab.Insert(row, true, nil)
			if (rc == 4) != (has >= 0) {
				t.Fatalf("step %d: Insert %v sy-subrc %d", step, row, rc)
			}
			if has < 0 {
				order = append(order, row)
			}
		case 2:
			rc := tab.DeleteKey(&row)
			if (rc == 4) != (has < 0) {
				t.Fatalf("step %d: DeleteKey %v sy-subrc %d", step, row, rc)
			}
			if has >= 0 {
				order = slices.Delete(order, has, has+1)
			}
		default:
			got, rc := tab.ReadKey(&row, nil)
			if has >= 0 && (rc != 0 || got != order[has]) || has < 0 && (rc != 4 || got != typedRow{}) {
				t.Fatalf("step %d: ReadKey %v = %v, %d", step, row, got, rc)
			}
		}
		if step%113 == 0 {
			mustCheck(t, "hashed", tab)
			if got := slotRows(tab); !reflect.DeepEqual(got, append([]typedRow{}, order...)) {
				t.Fatalf("step %d: rows %v, want %v", step, got, order)
			}
		}
	}
	if err := tab.insertBlock([]typedRow{{"new1", 0}, {"new1", 1}}, nil, true); err != errDuplicateKey {
		t.Fatalf("a block with a key twice: %v", err)
	}
	Sort(tab, func(r *typedRow) string { return r.F_k }, func(a, b *string) int { return -Order(*a, *b) })
	slices.SortStableFunc(order, func(a, b typedRow) int { return -Order(a.F_k, b.F_k) })
	if got := slotRows(tab); !reflect.DeepEqual(got, append([]typedRow{}, order...)) {
		t.Fatalf("sorted: rows %v, want %v", got, order)
	}
	c := CopySlotTableOf(tab)
	c.DeleteKey(&order[0])
	if _, rc := tab.ReadKey(&order[0], nil); rc != 0 {
		t.Fatalf("the copy shares its key")
	}
	MoveSlotTableOf(c, tab)
	mustCheck(t, "copies", tab, c)
	if !reflect.DeepEqual(slotRows(c), slotRows(tab)) {
		t.Fatalf("a move lost rows")
	}
	if err := CheckTyped(tab, tab); err == nil {
		t.Fatalf("a table twice is not found")
	}
}

// SORT in both forms: the order of the key, rows of an equal key in their order before.
func TestSortBothForms(t *testing.T) {
	rnd := rand.New(rand.NewPCG(5, 6))
	key := func(r *typedRow) string { return r.F_k }
	desc := func(a, b *string) int { return -Order(*a, *b) }
	for _, n := range []int{0, 1, 2, 50, 5000} {
		var rows []typedRow
		for i := range n {
			rows = append(rows, typedRow{string(rune('a' + rnd.IntN(5))), int32(i)})
		}
		next := &TableOf[typedRow]{rows: slices.Clone(rows)}
		slot := &SlotTableOf[typedRow]{}
		for _, r := range rows {
			slot.Append(r)
		}
		Sort(next, key, desc)
		Sort(slot, key, desc)
		want := slices.Clone(rows)
		slices.SortStableFunc(want, func(a, b typedRow) int { return -Order(a.F_k, b.F_k) })
		if !slices.Equal(next.rows, want) || !slices.Equal(slotRows(slot), append([]typedRow{}, want...)) {
			t.Fatalf("%d rows: SORT gives %v and %v", n, next.rows, slotRows(slot))
		}
		mustCheck(t, "sorted", slot, next)
	}
}

// The generic form of a table of slots is that of its rows in their order.
func TestSlotTableGeneric(t *testing.T) {
	tab := &SlotTableOf[string]{}
	for _, s := range []string{"a", "b", "c"} {
		tab.Append(s)
	}
	tab.Delete(1)
	g := Generic(StandardTable(TypeString), tab).(*Table)
	if g.Len() != 2 || g.RowAt(1).Value != "b" {
		t.Fatalf("generic form of %d rows", g.Len())
	}
}

// Pages that split, pages that empty and go, the last row deleted and rows appended again, and blocks of rows, each
// against the table with rows next to each other.
func TestSlotTablePages(t *testing.T) {
	slot, next := &SlotTableOf[int32]{}, &TableOf[int32]{}
	same := func(what string) {
		t.Helper()
		mustCheck(t, what, slot)
		if !slices.Equal(slotRows(slot), append([]int32{}, next.rows...)) {
			t.Fatalf("%s: the rows differ", what)
		}
	}
	for i := range int32(3000) {
		slot.Append(i)
		next.Append(i)
	}
	for i := range int32(3000) { // one place, so its page splits again and again
		slot.insertAt(1500, -i)
		next.rows = slices.Insert(next.rows, 1500, -i)
	}
	same("split pages")
	for range 2500 { // a run of rows, so whole pages empty
		slot.Delete(100)
		next.Delete(100)
	}
	same("emptied pages")
	for slot.Lines() > 0 {
		slot.Delete(1)
		next.Delete(1)
	}
	same("no rows")
	for i := range int32(10) {
		slot.Append(i)
		next.Append(i)
	}
	same("rows again")
	order := func(a, b *int32) int { return Order(*a, *b) }
	for _, unique := range []bool{false, true} {
		for _, block := range [][]int32{{5, 3, 5}, {100, 3}, {-1, -2, 200}} {
			sorted, model := &SlotTableOf[int32]{}, &TableOf[int32]{}
			for i := range int32(10) {
				sorted.Insert(i, unique, order)
				model.Insert(i, unique, order)
			}
			if a, b := sorted.insertBlock(block, order, unique), model.insertBlock(block, order, unique); a != b {
				t.Fatalf("block %v, unique %v: %v and %v", block, unique, a, b)
			}
			mustCheck(t, "block", sorted)
			if !slices.Equal(slotRows(sorted), append([]int32{}, model.rows...)) {
				t.Fatalf("block %v, unique %v: rows %v, want %v", block, unique, slotRows(sorted), model.rows)
			}
		}
		if a, b := slot.insertBlock([]int32{7, 8}, nil, unique), next.insertBlock([]int32{7, 8}, nil, unique); a != b {
			t.Fatalf("a block appended: %v and %v", a, b)
		}
		same("a block appended")
	}
	MoveSlotTableOf(slot, slot)
	same("moved into itself")
}

// The check finds a table of slots whose bookkeeping is broken.
func TestSlotTableCheckFindsBreaks(t *testing.T) {
	build := func() *SlotTableOf[int32] {
		tab := &SlotTableOf[int32]{}
		for i := range int32(3000) {
			tab.Append(i)
		}
		tab.Delete(5)
		return tab
	}
	for name, breakIt := range map[string]func(*SlotTableOf[int32]){
		"a row counted twice":   func(t *SlotTableOf[int32]) { t.lines++ },
		"a free slot in use":    func(t *SlotTableOf[int32]) { t.free = []int32{0}; t.lines-- },
		"a page out of step":    func(t *SlotTableOf[int32]) { t.pages.starts[1]++ },
		"a directory too short": func(t *SlotTableOf[int32]) { t.pages.dir = t.pages.dir[:1] },
		"a slot twice":          func(t *SlotTableOf[int32]) { t.pages.pages[0][1] = t.pages.pages[0][0] },
	} {
		tab := build()
		breakIt(tab)
		if CheckTyped(tab) == nil {
			t.Errorf("%s: not found", name)
		}
	}
	hashed := hashedTypedRow()
	for _, k := range []string{"a", "b", "c"} {
		hashed.Insert(typedRow{k, 0}, true, nil)
	}
	hashed.seq.order[0] = hashed.seq.order[1]
	if CheckTyped(hashed) == nil {
		t.Errorf("a broken insertion order: not found")
	}
}
