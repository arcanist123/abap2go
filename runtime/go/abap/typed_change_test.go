package abap

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"
)

// MODIFY and DELETE in compiled code against the generic path, on random small tables of rows {k string, n i}:
// standard tables in any order, sorted tables by k, hashed tables by k, each as rows next to each other or, for the
// hashed table, in slots.
func TestTypedChangeAgainstGeneric(t *testing.T) {
	rnd := rand.New(rand.NewPCG(7, 8))
	row := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI})
	byK := func(a, b *typedRow) int { return Order(a.F_k, b.F_k) }
	n := ReadComponent{Path: []int{1}}
	values := func(g *Table) string {
		var all []string
		for _, r := range g.rows {
			all = append(all, fmt.Sprint(r.Value))
		}
		return fmt.Sprint(all)
	}
	typed := func(tab Tab[typedRow]) string {
		var all []string
		for i := range tab.Lines() {
			r := tab.row(i)
			all = append(all, fmt.Sprint(Struct{r.F_k, r.F_n}))
		}
		return fmt.Sprint(all)
	}
	// run gives f's sy-subrc and the runtime error it panics with, "" for none
	run := func(f func() int32) (rc int32, failed string) {
		defer func() {
			if r := recover(); r != nil {
				failed = r.(*RuntimeError).Name
			}
		}()
		return f(), ""
	}
	runError := func(rc int32, err error) (int32, string) {
		if err != nil {
			return 0, err.(*RuntimeError).Name
		}
		return rc, ""
	}
	for step := range 3000 {
		rows := make([]typedRow, rnd.IntN(8))
		for i := range rows {
			rows[i] = typedRow{string(rune('a' + rnd.IntN(3))), rnd.Int32N(3)}
		}
		wa := typedRow{string(rune('a' + rnd.IntN(4))), rnd.Int32N(4)}
		limit := rnd.Int32N(4)
		where := func(r *typedRow) bool { return r.F_n >= limit }
		generic := func(typ Type, rows []typedRow) *Table {
			g := NewTable(typ)
			for _, r := range rows {
				TableAppend(g, Struct{r.F_k, r.F_n})
			}
			return g
		}
		genericWhere := func(r any) (bool, error) { return r.(Struct)[1].(int32) >= limit, nil }
		iv := Interval{From: rnd.Int32N(9) - 1, To: rnd.Int32N(9) - 1, Step: rnd.Int32N(4) - 1,
			HasFrom: rnd.IntN(2) == 0, HasTo: rnd.IntN(2) == 0, HasStep: rnd.IntN(2) == 0}
		idx := rnd.Int32N(10) - 1
		sorted := slices.Clone(rows)
		slices.SortStableFunc(sorted, func(a, b typedRow) int { return byK(&a, &b) })
		var unique []typedRow
		for _, r := range rows {
			if !slices.ContainsFunc(unique, func(u typedRow) bool { return u.F_k == r.F_k }) {
				unique = append(unique, r)
			}
		}
		hashedOf := func() *SlotTableOf[typedRow] {
			h := NewHashedOf(func(r *typedRow) string { return r.F_k }, nil)
			for _, r := range unique {
				h.Insert(r, true, nil)
			}
			return h
		}
		cases := []struct {
			name   string
			typ    Type
			rows   []typedRow
			tab    func() Tab[typedRow]
			order  func(a, b *typedRow) int
			hashed bool
		}{
			{"standard", StandardTable(row), rows, func() Tab[typedRow] { return &TableOf[typedRow]{rows: slices.Clone(rows)} }, nil, false},
			{"sorted", SortedTable(row, false, "k"), sorted, func() Tab[typedRow] { return &TableOf[typedRow]{rows: slices.Clone(sorted)} }, byK, false},
			{"hashed", HashedTable(row, "k"), unique, func() Tab[typedRow] { return hashedOf() }, nil, true},
		}
		for _, c := range cases {
			check := func(what string, g *Table, tab Tab[typedRow], rc int32, failed string, wantRC int32, wantErr error) {
				t.Helper()
				want := ""
				if wantErr != nil {
					want = wantErr.(*RuntimeError).Name
				}
				if failed != want || failed == "" && (rc != wantRC || typed(tab) != values(g)) {
					t.Fatalf("step %d, %s of a %s table %v: %d %q %s, want %d %q %s", step, what, c.name, c.rows,
						rc, failed, typed(tab), wantRC, want, values(g))
				}
			}

			// MODIFY … INDEX of a whole row and of n, MODIFY TABLE, MODIFY … WHERE
			if !c.hashed {
				g, tab := generic(c.typ, c.rows), c.tab()
				wantRC, wantErr := TableModifyIndex(g, idx, Struct{wa.F_k, wa.F_n}, nil)
				rc, failed := run(func() int32 {
					r := RowAt(tab, idx)
					if r == nil {
						return 4
					}
					PutRow(tab, r, wa, c.order)
					return 0
				})
				check(fmt.Sprintf("MODIFY INDEX %d FROM %v", idx, wa), g, tab, rc, failed, wantRC, wantErr)

				g, tab = generic(c.typ, c.rows), c.tab()
				wantRC, wantErr = TableModifyIndex(g, idx, Struct{wa.F_k, wa.F_n}, []ReadComponent{n})
				rc, failed = run(func() int32 {
					r := RowAt(tab, idx)
					if r == nil {
						return 4
					}
					r.F_n = wa.F_n
					return 0
				})
				check(fmt.Sprintf("MODIFY INDEX %d FROM %v TRANSPORTING n", idx, wa), g, tab, rc, failed, wantRC, wantErr)
			}
			g, tab := generic(c.typ, c.rows), c.tab()
			wantRC, wantErr := TableModifyKey(g, Struct{wa.F_k, wa.F_n}, nil)
			rc, failed := run(func() int32 {
				var r *typedRow
				switch {
				case c.hashed:
					r, _, _ = ReadHashed(tab.(*SlotTableOf[typedRow]), &wa, nil)
				case c.order != nil:
					r, _, _ = ReadSorted(tab, func(r *typedRow) int { return byK(r, &wa) }, nil, true)
				default:
					r, _, _ = ReadLinear(tab, nil, false)
				}
				rc := Found(tab, r)
				if r != nil {
					PutRow(tab, r, wa, nil)
				}
				return rc
			})
			check(fmt.Sprintf("MODIFY TABLE FROM %v", wa), g, tab, rc, failed, wantRC, wantErr)

			g, tab = generic(c.typ, c.rows), c.tab()
			wantRC, wantErr = TableModifyWhere(g, Struct{wa.F_k, wa.F_n}, []ReadComponent{n}, genericWhere)
			rc, failed = run(func() int32 { return ModifyWhere(tab, where, func(r *typedRow) { r.F_n = wa.F_n }) })
			check(fmt.Sprintf("MODIFY FROM %v TRANSPORTING n WHERE n >= %d", wa, limit), g, tab, rc, failed, wantRC, wantErr)

			// DELETE … INDEX, DELETE TABLE FROM, DELETE of an interval and by WHERE, DELETE ADJACENT DUPLICATES
			if !c.hashed {
				g, tab = generic(c.typ, c.rows), c.tab()
				wantRC, wantErr = deleteIndex(g, idx)
				rc, failed = runError(tab.Delete(idx))
				check(fmt.Sprintf("DELETE INDEX %d", idx), g, tab, rc, failed, wantRC, wantErr)
			}
			g, tab = generic(c.typ, c.rows), c.tab()
			wantRC, wantErr = TableDeleteFrom(g, Struct{wa.F_k, wa.F_n})
			rc, failed = run(func() int32 {
				switch {
				case c.hashed:
					return tab.(*SlotTableOf[typedRow]).DeleteKey(&wa)
				case c.order != nil:
					r, _, tabix := ReadSorted(tab, func(r *typedRow) int { return byK(r, &wa) }, nil, true)
					return DeleteFound(tab, r, tabix)
				}
				r, _, tabix := ReadLinear(tab, nil, false)
				return DeleteFound(tab, r, tabix)
			})
			check(fmt.Sprintf("DELETE TABLE FROM %v", wa), g, tab, rc, failed, wantRC, wantErr)

			for _, cond := range []bool{false, true} {
				civ := iv
				var gw Where
				var w func(*typedRow) bool
				if cond {
					civ.HasStep = false
					gw, w = genericWhere, where
				}
				if c.hashed {
					civ.HasFrom, civ.HasTo = false, false
				}
				if !cond && !civ.HasFrom && !civ.HasTo && !civ.HasStep {
					continue
				}
				g, tab = generic(c.typ, c.rows), c.tab()
				wantRC, wantErr = TableDeleteLines(g, civ, gw)
				rc, failed = run(func() int32 { return DeleteRows(tab, civ, w) })
				check(fmt.Sprintf("DELETE %+v WHERE %v n >= %d", civ, cond, limit), g, tab, rc, failed, wantRC, wantErr)
			}

			g, tab = generic(c.typ, c.rows), c.tab()
			wantRC, wantErr = TableDeleteAdjacent(g, []ReadComponent{n}, false)
			rc, failed = run(func() int32 {
				return DeleteAdjacent(tab, func(a, b *typedRow) bool { return a.F_n == b.F_n })
			})
			check("DELETE ADJACENT DUPLICATES COMPARING n", g, tab, rc, failed, wantRC, wantErr)
		}
	}
}

// deleteIndex is DELETE g INDEX n on the generic path, with its runtime error.
func deleteIndex(g *Table, n int32) (int32, error) {
	if n < 1 {
		return 0, errInvalidIndex
	}
	if int(n) > len(g.rows) {
		return 4, nil
	}
	g.removeRow(int(n - 1))
	return 0, nil
}
