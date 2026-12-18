package abap

import (
	"math/rand/v2"
	"slices"
	"testing"
)

type blockRow struct {
	F_k int32
	F_n int32 // the row's number, to tell rows of an equal key apart
}

func blockRowKey(a, b *blockRow) int { return int(a.F_k) - int(b.F_k) }

// A block put into a sorted table with a non-unique key in one pass holds the rows where one by one from the last puts
// them: the rows of the block in their order, in front of the rows of the table with an equal key.
func TestInsertBlockMergesAsRowByRow(t *testing.T) {
	r := rand.New(rand.NewPCG(3, 4))
	for round := range 200 {
		old := make([]blockRow, r.IntN(60))
		for k := range old {
			old[k] = blockRow{F_k: r.Int32N(20), F_n: int32(k)}
		}
		slices.SortStableFunc(old, func(a, b blockRow) int { return blockRowKey(&a, &b) })
		block := make([]blockRow, r.IntN(60))
		for k := range block {
			block[k] = blockRow{F_k: r.Int32N(20), F_n: int32(1000 + k)}
		}

		want := slices.Clone(old)
		sorted := slices.Clone(block)
		slices.SortStableFunc(sorted, func(a, b blockRow) int { return blockRowKey(&a, &b) })
		for k := len(sorted) - 1; k >= 0; k-- {
			at, _ := slices.BinarySearchFunc(want, sorted[k], func(a, b blockRow) int { return blockRowKey(&a, &b) })
			want = slices.Insert(want, at, sorted[k])
		}

		rows := &TableOf[blockRow]{rows: slices.Clone(old)}
		if err := rows.insertBlock(block, blockRowKey, false); err != nil {
			t.Fatal(err)
		}
		if !slices.Equal(rows.rows, want) {
			t.Fatalf("round %d, rows next to each other: %v, want %v", round, rows.rows, want)
		}
		slots := NewSlotTableOf[blockRow](nil)
		for _, row := range old {
			slots.Append(row)
		}
		if err := slots.insertBlock(block, blockRowKey, false); err != nil {
			t.Fatal(err)
		}
		var got []blockRow
		for i := 1; i <= int(slots.Lines()); i++ {
			got = append(got, slots.At(i))
		}
		if !slices.Equal(got, want) {
			t.Fatalf("round %d, slots: %v, want %v", round, got, want)
		}
		mustCheck(t, "rows after the block", rows)
		mustCheck(t, "slots after the block", slots)
	}
}
