package abap

import (
	"math/rand/v2"
	"slices"
	"strconv"
	"testing"
)

func typedRowKey(r *typedRow) string { return r.F_k }

func addTypedRow(dst, src *typedRow) { dst.F_n += src.F_n }

// COLLECT into a standard table of either form against a search from the first row, mixed with every other change of
// the rows: appends that give a key twice, modifies and references that change a key, inserts, deletes, sorts and
// CLEAR. After each step the rows, sy-tabix and the COLLECT index (CheckTyped) must hold.
func TestCollectStandardAgainstSearch(t *testing.T) {
	for _, slots := range []bool{false, true} {
		rnd := rand.New(rand.NewPCG(5, 6))
		var tab Tab[typedRow]
		var slot *SlotTableOf[typedRow]
		if slots {
			slot = &SlotTableOf[typedRow]{}
			tab = slot
		} else {
			tab = &TableOf[typedRow]{}
		}
		var model []typedRow
		indexed := 0
		for step := range 40000 {
			row := typedRow{string(rune('a' + rnd.IntN(40))), rnd.Int32N(9)}
			n := int32(len(model))
			switch op := rnd.IntN(100); {
			case op < 80:
				at := slices.IndexFunc(model, func(r typedRow) bool { return r.F_k == row.F_k })
				want := int32(at + 1)
				if at < 0 {
					model = append(model, row)
					want = int32(len(model))
				} else {
					model[at].F_n += row.F_n
				}
				if got := CollectStandard(tab, row, typedRowKey, addTypedRow); got != want {
					t.Fatalf("slots %v, step %d: COLLECT %v sy-tabix %d, want %d", slots, step, row, got, want)
				}
				if tab.collecting().lines != nil {
					indexed++
				}
			case op < 84:
				AppendRow(tab, row, nil, false)
				model = append(model, row)
			case op < 87 && n > 0:
				i := rnd.Int32N(n)
				if slots {
					if rc, err := slot.Modify(row, i+1); rc != 0 || err != nil {
						t.Fatalf("step %d: Modify %d, %v", step, rc, err)
					}
				} else {
					if rc, err := tab.(*TableOf[typedRow]).Modify(row, i+1); rc != 0 || err != nil {
						t.Fatalf("step %d: Modify %d, %v", step, rc, err)
					}
				}
				model[i] = row
			case op < 90 && n > 0 && slots:
				// a write through a reference, which the table does not see: the key changes
				i := rnd.Int32N(n)
				r := slot.Ref(int(i + 1))
				r.P.F_k = row.F_k
				model[i].F_k = row.F_k
			case op < 92:
				i := rnd.Int32N(n + 1)
				InsertIndexRow(tab, row, i+1, nil, false)
				model = slices.Insert(model, int(i), row)
			case op < 95 && n > 0:
				i := rnd.Int32N(n)
				if _, err := tab.Delete(i + 1); err != nil {
					t.Fatal(err)
				}
				model = slices.Delete(model, int(i), int(i+1))
			case op < 97:
				byN := func(a, b *int32) int { return Order(*a, *b) }
				switch s := tab.(type) {
				case *TableOf[typedRow]:
					Sort(s, func(r *typedRow) int32 { return r.F_n }, byN)
				case *SlotTableOf[typedRow]:
					Sort(s, func(r *typedRow) int32 { return r.F_n }, byN)
				}
				slices.SortStableFunc(model, func(a, b typedRow) int { return Order(a.F_n, b.F_n) })
			case op < 98:
				tab.Clear()
				model = nil
			}
			if got := tabRows(tab); !slices.Equal(got, model) {
				t.Fatalf("slots %v, step %d: rows %v, want %v", slots, step, got, model)
			}
			mustCheck(t, "slots "+strconv.FormatBool(slots)+", step "+strconv.Itoa(step), tab)
		}
		if indexed < 20000 {
			t.Fatalf("slots %v: the COLLECT index was there for %d COLLECTs only", slots, indexed)
		}
	}
}

func tabRows[R any](t Tab[R]) []R {
	var rows []R
	for i := range t.Lines() {
		rows = append(rows, *t.row(i))
	}
	return rows
}

// An index that does not match the rows is reported.
func TestCheckCollectFindsBreaks(t *testing.T) {
	tab := &TableOf[typedRow]{}
	for _, k := range []string{"a", "b", "a", "c"} {
		CollectStandard(tab, typedRow{k, 1}, typedRowKey, addTypedRow)
	}
	mustCheck(t, "after COLLECT", tab)
	tab.rows[1].F_k = "a" // a write the table did not see
	if err := CheckTyped(tab); err == nil {
		t.Fatalf("a COLLECT index under a changed key passes the check")
	}
}

// 1,000,000 COLLECTs into a standard table of 100,000 keys: the index keeps it near the cost of a hashed table.
func BenchmarkCollectStandard(b *testing.B) {
	keys := make([]string, 100000)
	for i := range keys {
		keys[i] = strconv.Itoa(i)
	}
	for b.Loop() {
		tab := &TableOf[typedRow]{}
		for i := range 1000000 {
			CollectStandard(tab, typedRow{keys[i%len(keys)], 1}, typedRowKey, addTypedRow)
		}
	}
}
