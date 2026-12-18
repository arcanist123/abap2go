package abap

import (
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"
)

// The two forms of a sorted table that grows by INSERT … INTO TABLE (docs/compiler_roadmap.md, milestone 2, step 11):
// rows next to each other (TableOf) and slots (SlotTableOf), filled in the order of the key and out of it, then read by
// LOOP AT … INTO and by READ TABLE … WITH TABLE KEY in random order.

type sortedBenchRow struct {
	F_i int32
	F_c string
	F_s string
	F_p Packed
}

func sortedBenchKey(a, b *sortedBenchRow) int {
	switch {
	case a.F_i < b.F_i:
		return -1
	case a.F_i > b.F_i:
		return 1
	}
	return 0
}

func sortedBenchStringKey(a, b *string) int { return strings.Compare(*a, *b) }

type sortedBenchTab[R any] interface {
	Insert(row R, unique bool, compare func(a, b *R) int) int32
	ReadKey(key *R, compare func(a, b *R) int) (R, int32)
	Lines() int32
	At(i int) R
}

func sortedBenchRows(n int) []sortedBenchRow {
	rows := make([]sortedBenchRow, n)
	for k := range rows {
		rows[k] = sortedBenchRow{F_i: int32(k), F_c: fmt.Sprintf("%-20d", k), F_s: fmt.Sprint("row ", k),
			F_p: Packed{lo: uint64(k)}}
	}
	return rows
}

func sortedBenchStrings(n int) []string {
	rows := make([]string, n)
	for k := range rows {
		rows[k] = fmt.Sprintf("%012d", k)
	}
	return rows
}

func shuffled[R any](rows []R) []R {
	out := append([]R(nil), rows...)
	r := rand.New(rand.NewPCG(1, 2))
	r.Shuffle(len(out), func(i, j int) { out[i], out[j] = out[j], out[i] })
	return out
}

var sortedBenchSizes = []int{100, 20000, 1000000}

func benchSortedForms[R any](b *testing.B, rows []R, compare func(a, b *R) int) {
	forms := []struct {
		name string
		make func() sortedBenchTab[R]
	}{
		{"rows", func() sortedBenchTab[R] { return NewTableOf[R](nil) }},
		{"slots", func() sortedBenchTab[R] { return NewSlotTableOf[R](nil) }},
		{"paged", func() sortedBenchTab[R] { return NewPagedTableOf[R](nil) }},
	}
	random := shuffled(rows)
	for _, f := range forms {
		b.Run(f.name+"/fill_in_order", func(b *testing.B) {
			for b.Loop() {
				t := f.make()
				for _, r := range rows {
					t.Insert(r, true, compare)
				}
			}
		})
		if len(rows) <= 20000 || f.name != "rows" {
			// rows next to each other at a million rows out of order is quadratic: minutes per run
			b.Run(f.name+"/fill_random", func(b *testing.B) {
				for b.Loop() {
					t := f.make()
					for _, r := range random {
						t.Insert(r, true, compare)
					}
				}
			})
		}
		// a table filled out of order (a table of slots then has its paged order), read
		t := f.make()
		if f.name == "rows" && len(rows) > 20000 {
			for _, r := range rows {
				t.Insert(r, true, compare)
			}
		} else {
			for _, r := range random {
				t.Insert(r, true, compare)
			}
		}
		b.Run(f.name+"/loop", func(b *testing.B) {
			var sink R
			for b.Loop() {
				for i := 1; i <= int(t.Lines()); i++ {
					sink = t.At(i)
				}
			}
			_ = sink
		})
		b.Run(f.name+"/read_key", func(b *testing.B) {
			var sink R
			for b.Loop() {
				for k := range random {
					sink, _ = t.ReadKey(&random[k], compare)
				}
			}
			_ = sink
		})
	}
}

func BenchmarkSortedFormsStruct(b *testing.B) {
	for _, n := range sortedBenchSizes {
		b.Run(fmt.Sprint(n), func(b *testing.B) { benchSortedForms(b, sortedBenchRows(n), sortedBenchKey) })
	}
}

func BenchmarkSortedFormsString(b *testing.B) {
	for _, n := range sortedBenchSizes {
		b.Run(fmt.Sprint(n), func(b *testing.B) { benchSortedForms(b, sortedBenchStrings(n), sortedBenchStringKey) })
	}
}
