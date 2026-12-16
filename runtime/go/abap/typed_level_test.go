package abap

import (
	"fmt"
	"math/rand/v2"
	"testing"
)

// The conditions of the levels and the rows of one in compiled code against the generic path, on random standard
// tables of i with few values, as rows next to each other and in slots: the level
// is that of the whole row, the work area holds the row or another value, and rows are deleted and inserted in between.
func TestTypedLevelAgainstGeneric(t *testing.T) {
	rnd := rand.New(rand.NewPCG(13, 14))
	key := LevelKey{}
	for round := range 4000 {
		g := NewTable(StandardTable(TypeI))
		var typed Tab[int32] = NewTableOf[int32](nil)
		if round%2 == 1 {
			typed = NewSlotTableOf[int32](nil)
		}
		for range rnd.IntN(8) {
			v := rnd.Int32N(3)
			TableAppend(g, v)
			AppendRow(typed, v, nil, false)
		}
		levels := typed.(interface {
			AtNew(l *TabLoop, same func(a, b *int32) bool) bool
			AtEndOf(l *TabLoop, same func(a, b *int32) bool) bool
			LevelSpan(l *TabLoop, in func(*int32) bool) (from, to int32)
			EachRow(from, to int32, add func(*int32))
		})
		same := func(a, b *int32) bool { return *a == *b }
		gl, err := TableLoop(g, LoopSpec{})
		if err != nil {
			t.Fatal(err)
		}
		l := typed.StartLoop(&Session{}, 0, false, 0, false, false)
		for range 12 {
			ok, _ := gl.Next(0, false)
			if more := l.Next(typed.Lines(), 0, false); more != ok {
				t.Fatalf("round %d: pass %v, want %v", round, more, ok)
			}
			if !ok {
				break
			}
			// the levels in front of a change and behind it
			for range 2 {
				wa := rnd.Int32N(3)
				if rnd.IntN(3) > 0 && gl.Current >= 1 && gl.Current <= len(g.rows) {
					wa = g.rows[gl.Current-1].Value.(int32)
				}
				want := fmt.Sprint(gl.AtFirst(), gl.AtLast(), gl.AtNew(key), gl.AtEndOf(key),
					gl.Current >= 1 && gl.Current <= len(g.rows))
				if rows, err := levelRows(gl, g.rows, key, wa); err != nil {
					want += " " + err.(*RuntimeError).Name
				} else {
					for _, r := range rows {
						want += fmt.Sprint(" ", r.Value)
					}
				}
				lines := typed.Lines()
				got := fmt.Sprint(l.First(), l.Last(lines), levels.AtNew(l, same), levels.AtEndOf(l, same), l.OnRow(lines))
				func() {
					defer func() {
						if r := recover(); r != nil {
							got += " " + r.(*RuntimeError).Name
						}
					}()
					from, to := levels.LevelSpan(l, func(r *int32) bool { return *r == wa })
					levels.EachRow(from, to, func(r *int32) { got += fmt.Sprint(" ", *r) })
				}()
				if got != want {
					t.Fatalf("round %d, rows %v, row %d, wa %d:\n got %s\nwant %s", round, g.Values(), l.Current, wa, got, want)
				}
				n := rnd.Int32N(8) + 1
				switch rnd.IntN(3) {
				case 0:
					TableDelete(g, n)
					typed.Delete(n)
				case 1:
					if n <= typed.Lines()+1 {
						v := rnd.Int32N(3)
						TableInsertIndex(g, []any{v}, n, false)
						InsertIndexRow(typed, v, n, nil, false)
					}
				}
			}
		}
		gl.End()
		typed.EndLoop(l)
	}
}

func TestLevelText(t *testing.T) {
	for _, c := range []struct {
		v    string
		n    int32
		t    Type
		want string
	}{
		{FromUTF8("abcd"), 1, TypeC(4), FromUTF8("a***")},
		{FromUTF8("1234"), 2, TypeN(4), FromUTF8("12**")},
		{"\x01\x02\x03", 1, TypeX(3), "\x01\x00\x00"},
	} {
		if got := LevelText(c.v, c.n, c.t); got != c.want {
			t.Errorf("LevelText(%q, %d) = %q, want %q", c.v, c.n, got, c.want)
		}
	}
}
