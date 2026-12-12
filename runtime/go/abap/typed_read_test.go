package abap

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"
)

// The searches of READ TABLE in compiled code against those of the generic path, on random small tables of rows
// {k string, n i}: standard tables in any order, sorted tables by k and by k n, hashed tables by k.
func TestTypedReadAgainstGeneric(t *testing.T) {
	rnd := rand.New(rand.NewPCG(3, 4))
	row := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI})
	generic := func(typ Type, rows []typedRow) *Table {
		g := NewTable(typ)
		for _, r := range rows {
			TableAppend(g, Struct{r.F_k, r.F_n})
		}
		return g
	}
	byK := func(a, b *typedRow) int { return Order(a.F_k, b.F_k) }
	k, n := FreeComponent{Path: []int{0}}, FreeComponent{Path: []int{1}}
	for step := range 5000 {
		rows := make([]typedRow, rnd.IntN(8))
		for i := range rows {
			rows[i] = typedRow{string(rune('a' + rnd.IntN(3))), rnd.Int32N(3)}
		}
		key := typedRow{string(rune('a' + rnd.IntN(4))), rnd.Int32N(4)}
		values := []any{key.F_k, key.F_n}
		check := func(what string, g *Table, r *typedRow, rc, tabix int32, want ReadResult) {
			t.Helper()
			got := fmt.Sprint(rc, tabix, r == nil)
			if exp := fmt.Sprint(want.Subrc, want.Tabix, want.At < 0); got != exp {
				t.Fatalf("step %d, %s of %v by %v: sy-subrc, sy-tabix, none %s, want %s", step, what, g.rows, key, got, exp)
			}
			if r != nil && fmt.Sprint(Struct{r.F_k, r.F_n}) != fmt.Sprint(g.rows[want.At].Value) {
				t.Fatalf("step %d, %s of %v by %v: row %v, want %v", step, what, g.rows, key, *r, g.rows[want.At].Value)
			}
		}
		matchN := func(r *typedRow) bool { return Order(r.F_n, key.F_n) == 0 }

		// a standard table: row by row, an index, and BINARY SEARCH on rows in any order
		std := &TableOf[typedRow]{rows: rows}
		gs := generic(StandardTable(row), rows)
		idx := rnd.Int32N(10) - 1
		r, rc, tabix := ReadIndex(std, idx)
		check("INDEX", gs, r, rc, tabix, TableFindIndex(gs, idx))
		r, rc, tabix = ReadLinear(std, matchN, false)
		check("WITH KEY n", gs, r, rc, tabix, TableFindFree(gs, []FreeComponent{n}, values[1:], false))
		r, rc, tabix = ReadLinear(std, nil, false)
		check("FROM an empty key", gs, r, rc, tabix, TableFindFree(gs, nil, nil, false))
		r, rc, tabix = ReadBinary(std, func(r *typedRow) int { return typedKey(r, &key) })
		check("BINARY SEARCH k n", gs, r, rc, tabix, TableFindFree(gs, []FreeComponent{k, n}, values, true))
		r, rc, tabix = ReadBinary(std, func(r *typedRow) int { return Order(r.F_n, key.F_n) })
		check("BINARY SEARCH n", gs, r, rc, tabix, TableFindFree(gs, []FreeComponent{n}, values[1:], true))

		// sorted tables: by the key, by an initial part of it, with other components after it
		sorted := slices.Clone(rows)
		slices.SortStableFunc(sorted, func(a, b typedRow) int { return typedKey(&a, &b) })
		kn := &TableOf[typedRow]{rows: sorted}
		gkn := generic(SortedTable(row, false, "k", "n"), sorted)
		r, rc, tabix = ReadSorted(kn, func(r *typedRow) int { return typedKey(r, &key) }, nil, true)
		check("WITH TABLE KEY k n", gkn, r, rc, tabix, TableFindKey(gkn, values))
		r, rc, tabix = ReadSorted(kn, func(r *typedRow) int { return byK(r, &key) }, nil, false)
		check("WITH KEY k", gkn, r, rc, tabix, TableFindFree(gkn, []FreeComponent{k}, values[:1], false))
		sortedK := slices.Clone(rows)
		slices.SortStableFunc(sortedK, func(a, b typedRow) int { return byK(&a, &b) })
		ks := &TableOf[typedRow]{rows: sortedK}
		gk := generic(SortedTable(row, false, "k"), sortedK)
		r, rc, tabix = ReadSorted(ks, func(r *typedRow) int { return byK(r, &key) }, matchN, true)
		check("WITH KEY k n by k", gk, r, rc, tabix, TableFindFree(gk, []FreeComponent{k, n}, values, false))
		r, rc, tabix = ReadLinear(ks, matchN, false)
		check("WITH KEY n by k", gk, r, rc, tabix, TableFindFree(gk, []FreeComponent{n}, values[1:], false))

		// a hashed table by k: the hash, with another component after it, and row by row
		hashed := NewHashedOf(func(r *typedRow) string { return r.F_k }, nil)
		var unique []typedRow
		for _, r := range rows {
			if !slices.ContainsFunc(unique, func(u typedRow) bool { return u.F_k == r.F_k }) {
				unique = append(unique, r)
				hashed.Insert(r, true, nil)
			}
		}
		gh := NewTable(HashedTable(row, "k"))
		for _, r := range unique {
			TableInsert(HashedTable(row, "k"), gh, Struct{r.F_k, r.F_n})
		}
		r, rc, tabix = ReadHashed(hashed, &key, nil)
		check("WITH TABLE KEY k of a hashed table", gh, r, rc, tabix, TableFindKey(gh, values[:1]))
		r, rc, tabix = ReadHashed(hashed, &key, matchN)
		check("WITH KEY k n of a hashed table", gh, r, rc, tabix, TableFindFree(gh, []FreeComponent{k, n}, values, false))
		r, rc, tabix = ReadLinear(hashed, matchN, true)
		check("WITH KEY n of a hashed table", gh, r, rc, tabix, TableFindFree(gh, []FreeComponent{n}, values[1:], false))
	}
}

// A row {k string, n i, m i} for a sorted table by k n read by k and m: the part of the key is k alone, and m is
// compared on its rows.
type typedRow3 struct {
	F_k      string
	F_n, F_m int32
}

func TestTypedReadSortedByPart(t *testing.T) {
	rnd := rand.New(rand.NewPCG(5, 6))
	row := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI},
		Component{Name: "m", Type: TypeI})
	order := func(a, b *typedRow3) int {
		if r := Order(a.F_k, b.F_k); r != 0 {
			return r
		}
		return Order(a.F_n, b.F_n)
	}
	for step := range 5000 {
		rows := make([]typedRow3, rnd.IntN(8))
		for i := range rows {
			rows[i] = typedRow3{string(rune('a' + rnd.IntN(3))), rnd.Int32N(3), rnd.Int32N(3)}
		}
		slices.SortStableFunc(rows, func(a, b typedRow3) int { return order(&a, &b) })
		key := typedRow3{F_k: string(rune('a' + rnd.IntN(4))), F_m: rnd.Int32N(4)}
		g := NewTable(SortedTable(row, false, "k", "n"))
		for _, r := range rows {
			TableAppend(g, Struct{r.F_k, r.F_n, r.F_m})
		}
		r, rc, tabix := ReadSorted(&TableOf[typedRow3]{rows: rows},
			func(r *typedRow3) int { return Order(r.F_k, key.F_k) },
			func(r *typedRow3) bool { return Order(r.F_m, key.F_m) == 0 }, false)
		want := TableFindFree(g, []FreeComponent{{Path: []int{0}}, {Path: []int{2}}}, []any{key.F_k, key.F_m}, false)
		got := fmt.Sprint(rc, tabix, r == nil)
		if exp := fmt.Sprint(want.Subrc, want.Tabix, want.At < 0); got != exp {
			t.Fatalf("step %d: %v by %v: sy-subrc, sy-tabix, none %s, want %s", step, rows, key, got, exp)
		}
		if r != nil && fmt.Sprint(Struct{r.F_k, r.F_n, r.F_m}) != fmt.Sprint(g.rows[want.At].Value) {
			t.Fatalf("step %d: %v by %v: row %v, want %v", step, rows, key, *r, g.rows[want.At].Value)
		}
	}
}
