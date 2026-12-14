package abap

import (
	"bytes"
	"reflect"
	"strings"
	"testing"
)

// the runtime error a function ends with, nil for none
func runtimeError(f func()) (err *RuntimeError) {
	defer func() {
		if r := recover(); r != nil {
			err = r.(*RuntimeError)
		}
	}()
	f()
	return nil
}

type refRow struct {
	K string
	S struct{ A, B int32 }
	N int32
}

func TestLockBlocks(t *testing.T) {
	keys := &Lock{Keys: []string{"k", "s-a"}}
	for _, c := range []struct {
		lock    *Lock
		path    string
		blocked bool
	}{
		{keys, "", true},                       // the whole row
		{keys, "k", true},                      // a key component
		{keys, "s", true},                      // a structure holding one
		{keys, "s-a", true},                    // a key component of a nested structure
		{keys, "s-b", false},                   // not one
		{keys, "n", false},                     // not one
		{&Lock{Keys: []string{""}}, "n", true}, // table_line
		{Constant, "n", true},
	} {
		if got := c.lock.blocks(c.path); got != c.blocked {
			t.Errorf("%v blocks %q: %v, want %v", c.lock, c.path, got, c.blocked)
		}
	}
	for _, c := range []struct {
		path string
		want *Lock
	}{
		{"k", Constant},
		{"s", &Lock{Keys: []string{"a"}}},
		{"s-a", Constant},
		{"s-b", nil},
		{"n", nil},
	} {
		if got := keys.sub(c.path); !reflect.DeepEqual(got, c.want) {
			t.Errorf("sub %q: %v, want %v", c.path, got, c.want)
		}
	}
}

func TestFieldSymbolChecks(t *testing.T) {
	var unassigned RefOf[int32]
	if err := runtimeError(func() { unassigned.R() }); err != errFieldSymbolNotAssigned {
		t.Errorf("read of an unassigned field symbol: %v", err)
	}
	if err := runtimeError(func() { unassigned.Checked() }); err != errFieldSymbolNotAssigned {
		t.Errorf("ASSIGN of an unassigned field symbol: %v", err)
	}
	lit := Literal[int32](3)
	if *lit.R() != 3 {
		t.Errorf("a literal reads %d", *lit.R())
	}
	if err := runtimeError(func() { *lit.W("") = 4 }); err != errReadOnly {
		t.Errorf("a write into a literal: %v", err)
	}
	var row refRow
	r := RefOf[refRow]{P: &row, Lock: &Lock{Keys: []string{"k"}}}
	r.W("n").N = 5
	if err := runtimeError(func() { r.W("k").K = "x" }); err != errReadOnly || row.N != 5 || row.K != "" {
		t.Errorf("a write into a key component: %v, row %+v", err, row)
	}
	n := Into(r, &r.R().N, "n")
	*n.W("") = 6
	if k := Into(r, &r.R().K, "k"); runtimeError(func() { *k.W("") = "y" }) != errReadOnly || row.N != 6 {
		t.Errorf("a field symbol to a key component is written, or one to another component is not: %+v", row)
	}
}

// RefRow and RefFound on both forms: a field symbol to a row of slots follows it and is unassigned once it is
// deleted; RefFound finds the slot of a row also where the search did not end on it.
func TestRowReferences(t *testing.T) {
	slots := NewSlotTableOf[int32](nil)
	next := NewTableOf[int32](nil)
	for _, v := range []int32{1, 2, 3} {
		slots.Append(v)
		next.Append(v)
	}
	r := RefRow[int32](slots, 2, nil)
	slots.insertAt(0, 0)
	*r.W("") = 20
	if got := slotRows(slots); !reflect.DeepEqual(got, []int32{0, 1, 20, 3}) {
		t.Errorf("a write through a field symbol after an insert in front: %v", got)
	}
	if _, err := slots.Delete(3); err != nil || r.Bound() {
		t.Errorf("a field symbol to a deleted row is assigned")
	}
	if err := runtimeError(func() { r.R() }); err != errFieldSymbolNotAssigned {
		t.Errorf("a read through a field symbol to a deleted row: %v", err)
	}
	row, _, _ := ReadIndex[int32](slots, 3)
	slots.slot(0) // another slot given last
	if f := RefFound[int32](slots, row, nil); *f.R() != 3 || !f.Bound() {
		t.Errorf("RefFound: %v", *f.R())
	}
	nr := RefRow[int32](next, 3, nil)
	*nr.W("") = 30
	if next.At(3) != 30 {
		t.Errorf("a write through a field symbol into rows next to each other: %v", next.At(3))
	}
}

func TestTableFreeInLoop(t *testing.T) {
	s := &Session{}
	for _, change := range []struct {
		name string
		f    func(t *TableOf[int32])
	}{
		{"CLEAR", func(t *TableOf[int32]) { t.Clear() }},
		{"SORT", func(t *TableOf[int32]) {
			Sort(t, func(r *int32) int32 { return *r }, func(a, b *int32) int { return Order(*a, *b) })
		}},
		{"a move", func(t *TableOf[int32]) { MoveTableOf(t, NewTableOf[int32](nil)) }},
	} {
		tab := NewTableOf[int32](nil)
		tab.Append(1)
		l := tab.StartLoop(s, 0, false, 0, false, false)
		l.HoldRow()
		l.Next(tab.Lines(), 0, false)
		if err := runtimeError(func() { change.f(tab) }); err != errTableFreeInLoop {
			t.Errorf("%s in a LOOP … ASSIGNING: %v", change.name, err)
		}
		tab.EndLoop(l)
		// in a LOOP … INTO the table may be replaced
		l = tab.StartLoop(s, 0, false, 0, false, false)
		l.Next(tab.Lines(), 0, false)
		if err := runtimeError(func() { change.f(tab) }); err != nil {
			t.Errorf("%s in a LOOP … INTO: %v", change.name, err)
		}
		tab.EndLoop(l)
	}
}

// In the cells a pointer into rows next to each other is a defect once the table moved its rows: every change that
// inserts, deletes, sorts, clears or takes rows counts, a change of a row in place does not, and the runner reports
// a pointer it meets in a data object of the cell as a broken invariant.
func TestStalePointers(t *testing.T) {
	defer func(was bool) { checkPointers = was }(checkPointers)
	checkPointers = true
	stale := func(f func()) (got bool) {
		defer func() {
			if r := recover(); r != nil {
				if r != errStalePointer {
					panic(r)
				}
				got = true
			}
		}()
		f()
		return false
	}
	byValue := func(a, b *int32) int { return Order(*a, *b) }
	for _, c := range []struct {
		name   string
		change func(tab *TableOf[int32])
		stale  bool
	}{
		{"none", func(*TableOf[int32]) {}, false},
		{"MODIFY", func(tab *TableOf[int32]) { tab.Modify(9, 1) }, false},
		{"a write through another field symbol", func(tab *TableOf[int32]) { *RefRow[int32](tab, 1, nil).W("") = 9 }, false},
		{"APPEND", func(tab *TableOf[int32]) { tab.Append(4) }, true},
		{"INSERT INDEX", func(tab *TableOf[int32]) { tab.insertAt(0, 0) }, true},
		{"DELETE INDEX", func(tab *TableOf[int32]) { tab.Delete(3) }, true},
		{"DELETE WHERE", func(tab *TableOf[int32]) { tab.removeRows([]int32{0}) }, true},
		{"CLEAR", func(tab *TableOf[int32]) { tab.Clear() }, true},
		{"a move into it", func(tab *TableOf[int32]) { MoveTableOf(tab, NewTableOf[int32](nil)) }, true},
		{"a block", func(tab *TableOf[int32]) { tab.insertBlock([]int32{0}, byValue, false) }, true},
		{"SORT", func(tab *TableOf[int32]) { Sort[int32](tab, func(r *int32) int32 { return -*r }, byValue) }, true},
	} {
		tab := NewTableOf[int32](nil)
		for _, v := range []int32{1, 2, 3} {
			tab.Append(v)
		}
		r := RefRow[int32](tab, 2, nil)
		found := RefFound[int32](tab, tab.row(2), nil)
		c.change(tab)
		for _, use := range []func(){func() { r.R() }, func() { r.Bound() }, func() { found.D() }} {
			if got := stale(use); got != c.stale {
				t.Errorf("%s: stale %v, want %v", c.name, got, c.stale)
			}
		}
		if c.stale {
			var b bytes.Buffer
			reportCell(&b, CellEnd{}, []CellData{{Name: "r", Type: Type{Kind: KindRef, Ref: &TypeI}, Value: r}})
			if !strings.Contains(b.String(), errStalePointer.Error()) {
				t.Errorf("%s: the report %s", c.name, b.String())
			}
		}
	}
}
