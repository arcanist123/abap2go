package abap

import (
	"cmp"
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"
)

// The groups of compiled code against the generic path, on random standard tables of i with few values: the rows read
// forwards, backwards or in steps, grouped by the row MOD 4, the groups in any order, members selected by a condition.
func TestTypedGroupsAgainstGeneric(t *testing.T) {
	type key struct{ m, size, index int32 }
	rnd := rand.New(rand.NewPCG(8, 16))
	typ := Structure(Component{"M", TypeI}, Component{"SIZE", TypeI}, Component{"INDEX", TypeI})
	for round := range 3000 {
		g := NewTable(StandardTable(TypeI))
		var typed Tab[int32] = NewTableOf[int32](nil)
		if round%2 == 1 {
			typed = NewSlotTableOf[int32](nil)
		}
		for range rnd.IntN(12) {
			v := rnd.Int32N(16)
			TableAppend(g, v)
			AppendRow(typed, v, nil, false)
		}
		step := []int32{1, -1, 2, -2}[rnd.IntN(4)]
		order := rnd.IntN(3) - 1

		gl, err := TableLoop(g, LoopSpec{Step: step, HasStep: true})
		if err != nil {
			t.Fatal(err)
		}
		rows := GroupRows(gl, GroupSpec{Key: typ, Size: 2, Index: 3, Order: order})
		for {
			if ok, _ := gl.Next(0, false); !ok {
				break
			}
			rows.Add(Struct{gl.CurrentRow().Value.(int32) % 4, int32(0), int32(0)})
		}
		var want strings.Builder
		for _, x := range rows.Groups() {
			k := x.Key().(Struct)
			fmt.Fprint(&want, k[0], " ", k[1], " ", k[2], " first ", x.Tabix(), ":")
			m := x.Members(func(row any) (bool, error) { return row.(int32) > 4, nil })
			for {
				if ok, _ := m.Next(); !ok {
					break
				}
				fmt.Fprint(&want, " ", m.Tabix())
			}
			want.WriteString("\n")
		}
		gl.End()

		s := &Session{}
		l := typed.StartLoop(s, 0, false, step, true, false)
		groups := NewGroups(func(k *key) int32 { return k.m }, true)
		for l.Next(typed.Lines(), 0, false) {
			groups.Add(&key{m: typed.At(int(l.Current)) % 4}, l.Current)
		}
		typed.EndLoop(l)
		var compare func(a, b *key) int
		if order != 0 {
			compare = func(a, b *key) int { return cmp.Compare(a.m, b.m) }
		}
		groups.Finish(func(k *key, size, number int32) { k.size, k.index = size, number }, compare, order < 0)
		var got strings.Builder
		for groups.Next() {
			k := groups.Key()
			fmt.Fprint(&got, k.m, " ", k.size, " ", k.index, " first ", groups.First(), ":")
			m := groups.Members()
			for typed.(interface {
				NextMember(*Members, func(*int32) bool) bool
			}).NextMember(m, func(row *int32) bool { return *row > 4 }) {
				fmt.Fprint(&got, " ", m.Current)
			}
			got.WriteString("\n")
		}
		if got.String() != want.String() {
			t.Fatalf("round %d, step %d, order %d:\ngot\n%swant\n%s", round, step, order, got.String(), want.String())
		}
	}
}

// What ends with a loop over groups: the lock of its table, the target of the group and the references to the key, by an
// ENDLOOP, a RETURN and an exception, caught in the procedure and outside.
func TestStartGroups(t *testing.T) {
	for _, way := range []string{"ENDLOOP", "RETURN", "caught", "propagated"} {
		s := &Session{}
		table := NewTableOf[int32](nil)
		AppendRow(table, 1, nil, false)
		left := false
		var ref RefOf[int32]
		key := int32(7)
		body := func() string {
			l := table.StartGroups(s, func() { left = true })
			ref = RefOf[int32]{P: &key, Row: l, Lock: Constant}
			if !ref.Bound() {
				t.Errorf("%s: the reference to the key is not bound in the loop", way)
			}
			if got := runtimeError(func() { table.Append(2) }); got == nil || got.Name != "TABLE_ILLEGAL_STATEMENT" {
				t.Errorf("%s: APPEND in the loop: %v", way, got)
			}
			switch way {
			case "ENDLOOP":
				l.End()
			case "RETURN":
				l.Return()
			default:
				panic(&Exception{Class: "CX_SY_ZERODIVIDE"})
			}
			return ""
		}
		s.tryBlock(func() string {
			if way == "propagated" {
				defer s.LeaveLoops(s.Loops())
			}
			return body()
		}, [][]string{{"CX_SY_ZERODIVIDE"}}, nil)
		if want := way == "ENDLOOP" || way == "caught"; left != want {
			t.Errorf("%s: the target was left: %v, want %v", way, left, want)
		}
		if ref.Bound() || ref.IsInitial() {
			t.Errorf("%s: the reference to the key is not freed", way)
		}
		table.Append(2)
	}
}
