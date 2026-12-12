package abap

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"
)

// LOOP AT in compiled code against the generic path, on random standard tables of i, as rows next to each other and
// in slots, and on hashed tables of i: FROM, TO, STEP and WHERE drawn at random, and in the passes rows inserted and
// deleted in front of, at and behind the current row, by the line number and by the short forms, and EXIT.
func TestTypedLoopAgainstGeneric(t *testing.T) {
	rnd := rand.New(rand.NewPCG(11, 12))
	for round := range 4000 {
		hashed := round%4 == 3
		var rows []int32
		for n := rnd.IntN(7); len(rows) < n; {
			v := rnd.Int32N(9)
			if hashed && slices.Contains(rows, v) {
				continue
			}
			rows = append(rows, v)
		}
		gType := StandardTable(TypeI)
		if hashed {
			gType = HashedTable(TypeI, "table_line")
		}
		g := NewTable(gType)
		var typed Tab[int32]
		switch {
		case hashed:
			typed = NewHashedOf(func(r *int32) int32 { return *r }, nil)
		case round%4 == 1:
			typed = NewSlotTableOf[int32](nil)
		default:
			typed = NewTableOf[int32](nil)
		}
		for _, v := range rows {
			TableAppend(g, v)
			if hashed {
				typed.(*SlotTableOf[int32]).Insert(v, true, nil)
			} else {
				AppendRow(typed, v, nil, false)
			}
		}
		spec := LoopSpec{From: rnd.Int32N(9) - 1, HasFrom: rnd.IntN(3) == 0, Step: rnd.Int32N(5) - 2,
			HasStep: rnd.IntN(2) == 0}
		to, hasTo := rnd.Int32N(9)-1, rnd.IntN(3) == 0
		if hashed {
			spec.HasFrom, hasTo = false, false
		}
		limit := rnd.Int32N(6)
		withWhere := rnd.IntN(3) == 0
		if withWhere {
			spec.Where = func(r any) (bool, error) { return r.(int32) >= limit, nil }
		}
		var where func(*int32) bool
		if withWhere {
			where = func(r *int32) bool { return *r >= limit }
		}
		// the changes of each pass, the same for both
		ops := make([][3]int32, 12)
		for k := range ops {
			ops[k] = [3]int32{rnd.Int32N(7), rnd.Int32N(5) - 2, 10 + rnd.Int32N(90)}
		}

		var want []string
		func() {
			defer func() {
				if r := recover(); r != nil {
					want = append(want, fmt.Sprint("dump ", r.(*RuntimeError).Name))
				}
			}()
			l, err := TableLoop(g, spec)
			if err != nil {
				panic(err)
			}
			defer l.End()
			for pass := 0; pass < len(ops); pass++ {
				ok, _ := l.Next(to, hasTo)
				if !ok {
					break
				}
				want = append(want, fmt.Sprint(l.Tabix(), ":", l.Row()))
				op := ops[pass]
				switch op[0] {
				case 0:
					if hashed {
						TableDelete(g, int32(l.Current)+op[1])
					} else if n := int32(l.Current) + op[1]; n >= 1 {
						TableDelete(g, n)
					}
				case 1:
					if !hashed {
						if n := int32(l.Current) + op[1]; n >= 1 && n <= int32(len(g.rows))+1 {
							TableInsertIndex(g, []any{op[2]}, n, false)
						}
					}
				case 2:
					if hashed {
						TableInsert(gType, g, op[2])
					} else {
						TableAppend(g, op[2])
					}
				case 3:
					if !hashed {
						TableDeleteCurrent(g, l)
					}
				case 4:
					if !hashed {
						TableInsertCurrent(g, l, []any{op[2]}, false)
					}
				case 5:
					pass = len(ops)
				}
			}
			want = append(want, fmt.Sprint("subrc ", l.Subrc()))
		}()
		want = append(want, fmt.Sprint(g.Values()))

		s := &Session{}
		var got []string
		func() {
			defer func() {
				if r := recover(); r != nil {
					got = append(got, fmt.Sprint("dump ", r.(*RuntimeError).Name))
				}
			}()
			l := typed.StartLoop(s, spec.From, spec.HasFrom, spec.Step, spec.HasStep, withWhere)
			for pass := 0; pass < len(ops); pass++ {
				if where != nil && !typed.NextWhere(l, to, hasTo, where) || where == nil && !l.Next(typed.Lines(), to, hasTo) {
					break
				}
				tabix := l.Current
				if hashed {
					tabix = 0
				}
				got = append(got, fmt.Sprint(tabix, ":", typed.At(int(l.Current))))
				op := ops[pass]
				switch op[0] {
				case 0:
					if n := l.Current + op[1]; n >= 1 {
						typed.Delete(n)
					}
				case 1:
					if !hashed {
						if n := l.Current + op[1]; n >= 1 && n <= typed.Lines()+1 {
							InsertIndexRow(typed, op[2], n, nil, false)
						}
					}
				case 2:
					if hashed {
						typed.(*SlotTableOf[int32]).Insert(op[2], true, nil)
					} else {
						AppendRow(typed, op[2], nil, false)
					}
				case 3:
					if !hashed {
						typed.Delete(typed.CurrentLine())
					}
				case 4:
					if !hashed {
						InsertIndexRow(typed, op[2], typed.CurrentLine(), nil, false)
					}
				case 5:
					pass = len(ops)
				}
			}
			typed.EndLoop(l)
			got = append(got, fmt.Sprint("subrc ", l.Subrc()))
		}()
		var values []any
		for i := range typed.Lines() {
			values = append(values, *typed.row(i))
		}
		got = append(got, fmt.Sprint(values))
		if fmt.Sprint(got) != fmt.Sprint(want) {
			t.Fatalf("round %d, rows %v, spec %+v to %d/%v where %v>=%d, ops %v:\n got %v\nwant %v", round, rows,
				spec, to, hasTo, withWhere, limit, ops, got, want)
		}
		if len(s.loops) != 0 || typed.looping().live() != nil {
			t.Fatalf("round %d: loops left registered", round)
		}
		if err := CheckTyped(typed); err != nil {
			t.Fatalf("round %d: %v", round, err)
		}
	}
}

// A RETURN out of a LOOP leaves it linked to its table until the loop around it ends, a caught exception until its
// TRY catches it; a short form outside every LOOP over its table ends the program.
func TestTypedLoopEnds(t *testing.T) {
	s := &Session{}
	tab := NewTableOf[int32](nil)
	AppendRow[int32](tab, 1, nil, false)
	outer := tab.StartLoop(s, 0, false, 0, false, false)
	inner := tab.StartLoop(s, 0, false, 0, false, false)
	inner.End() // a RETURN out of it
	if tab.loops.inner != inner || tab.loops.live() != outer {
		t.Fatalf("the loops of the table are not inner, outer")
	}
	again := tab.StartLoop(s, 0, false, 0, false, false)
	if again == inner || again.outer != outer {
		t.Fatalf("a loop that a RETURN left is taken again")
	}
	tab.EndLoop(again)
	tab.EndLoop(outer)
	if tab.loops.live() != nil || len(s.loops) != 0 {
		t.Fatalf("loops left: %d", len(s.loops))
	}
	if next := tab.StartLoop(s, 0, false, 0, false, false); next != outer {
		t.Fatalf("a loop ended by ENDLOOP is not taken again")
	}
	tab.EndLoop(outer)
	s.Try(func() string {
		tab.StartLoop(s, 0, false, 0, false, false)
		Raise("CX_SY_ZERODIVIDE", nil)
		return ""
	}, [][]string{{"CX_SY_ZERODIVIDE"}}, func(int, *Exception) string { return "" }, nil)
	if tab.loops.live() != nil || len(s.loops) != 0 {
		t.Fatalf("loops left after TRY: %d", len(s.loops))
	}
	defer func() {
		if r := recover(); r != errIllegalStatement {
			t.Fatalf("got %v", r)
		}
	}()
	tab.CurrentLine()
}
