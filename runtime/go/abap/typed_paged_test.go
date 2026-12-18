package abap

import (
	"math/rand/v2"
	"slices"
	"testing"
)

func pagedRows[R any](t *PagedTableOf[R]) []R {
	rows := []R{}
	for i := 1; i <= int(t.Lines()); i++ {
		rows = append(rows, t.At(i))
	}
	return rows
}

// A standard and a sorted table of rows in pages against the same tables with rows next to each other, through random
// appends, inserts, modifies, deletes, reads, blocks, sorts, copies and moves, many enough to split and drop pages.
func TestPagedTableAgainstTableOf(t *testing.T) {
	rnd := rand.New(rand.NewPCG(5, 6))
	for _, sorted := range []bool{false, true} {
		paged, next := &PagedTableOf[typedRow]{}, &TableOf[typedRow]{}
		splits := 0
		for step := range 40000 {
			n := paged.Lines()
			row := typedRow{string(rune('a' + rnd.IntN(26))), rnd.Int32N(50)}
			pages := len(paged.pages)
			switch op := rnd.IntN(20); {
			case sorted && op < 11:
				unique := op == 0
				if a, b := paged.Insert(row, unique, typedKey), next.Insert(row, unique, typedKey); a != b {
					t.Fatalf("step %d: Insert sy-subrc %d, %d", step, a, b)
				}
			case op < 9:
				paged.Append(row)
				next.Append(row)
			case op < 11:
				at := rnd.Int32N(n + 1)
				paged.insertAt(at, row)
				next.insertAt(at, row)
			case op < 12 && !sorted:
				i := rnd.Int32N(n+2) - 1
				a, aerr := paged.Modify(row, i)
				b, berr := next.Modify(row, i)
				if a != b || aerr != berr {
					t.Fatalf("step %d: Modify(%d) %d %v, %d %v", step, i, a, aerr, b, berr)
				}
			case op < 16 || n > 5000:
				i := rnd.Int32N(n+2) - 1
				a, aerr := paged.Delete(i)
				b, berr := next.Delete(i)
				if a != b || aerr != berr {
					t.Fatalf("step %d: Delete(%d) %d %v, %d %v", step, i, a, aerr, b, berr)
				}
			case op == 16 && n > 2:
				// DELETE ADJACENT DUPLICATES comparing the key only
				same := func(a, b *typedRow) bool { return a.F_k == b.F_k }
				if a, b := DeleteAdjacent(paged, same), DeleteAdjacent(next, same); a != b {
					t.Fatalf("step %d: DeleteAdjacent %d, %d", step, a, b)
				}
			case op == 17:
				block := make([]typedRow, rnd.IntN(40))
				for k := range block {
					block[k] = typedRow{string(rune('a' + rnd.IntN(26))), rnd.Int32N(50)}
				}
				var compare func(a, b *typedRow) int
				if sorted {
					compare = typedKey
				}
				aerr := paged.insertBlock(slices.Clone(block), compare, false)
				berr := next.insertBlock(slices.Clone(block), compare, false)
				if aerr != berr {
					t.Fatalf("step %d: insertBlock %v, %v", step, aerr, berr)
				}
			case op == 18 && !sorted:
				byN := func(r *typedRow) int32 { return r.F_n }
				Sort(paged, byN, func(a, b *int32) int { return int(*a - *b) })
				Sort(next, byN, func(a, b *int32) int { return int(*a - *b) })
			case op == 18:
				c := CopyPagedTableOf(paged)
				MovePagedTableOf(paged, c)
				mustCheck(t, "a copy", c)
			default:
				key := row
				if sorted {
					ar, a := paged.ReadKey(&key, typedKey)
					br, b := next.ReadKey(&key, typedKey)
					if ar != br || a != b {
						t.Fatalf("step %d: ReadKey %v %d, %v %d", step, ar, a, br, b)
					}
				}
				i := rnd.Int32N(n+2) - 1
				ar, a := paged.ReadIndex(i)
				br, b := next.ReadIndex(i)
				if ar != br || a != b {
					t.Fatalf("step %d: ReadIndex(%d) %v %d, %v %d", step, i, ar, a, br, b)
				}
			}
			if len(paged.pages) > pages {
				splits++
			}
			if step%89 == 0 || paged.Lines() < 3 {
				mustCheck(t, "pages", paged)
				if got := pagedRows(paged); !slices.Equal(got, next.rows) && !(len(got) == 0 && len(next.rows) == 0) {
					t.Fatalf("step %d, sorted %v: rows %v, want %v", step, sorted, got, next.rows)
				}
			}
		}
		if splits < 5 {
			t.Fatalf("sorted %v: only %d new pages", sorted, splits)
		}
	}
}

// A loop over a table of rows in pages follows the inserts and deletes in its body, as one over rows next to each other.
func TestPagedTableLoopFollowsChanges(t *testing.T) {
	s := &Session{}
	paged, next := &PagedTableOf[int32]{}, &TableOf[int32]{}
	for i := range int32(3000) {
		paged.Append(i * 2)
		next.Append(i * 2)
	}
	order := func(a, b *int32) int { return int(*a - *b) }
	var got, want []int32
	for _, tab := range []Tab[int32]{paged, next} {
		l := tab.StartLoop(s, 0, false, 0, false, false)
		var seen []int32
		for l.Next(tab.Lines(), 0, false) {
			v := tab.At(int(l.Current))
			seen = append(seen, v)
			switch {
			case v%6 == 0:
				tab.insertAt(0, -v) // in front: the loop moves on
			case v%10 == 0:
				tab.Delete(l.Current)
			}
		}
		tab.EndLoop(l)
		if tab == Tab[int32](paged) {
			got = seen
			paged.Insert(1, false, order)
		} else {
			want = seen
			next.Insert(1, false, order)
		}
	}
	if !slices.Equal(got, want) {
		t.Fatalf("the loop read %d rows, want %d", len(got), len(want))
	}
	mustCheck(t, "after the loop", paged)
}
