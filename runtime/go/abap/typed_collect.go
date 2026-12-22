package abap

// COLLECT in compiled code, on either form of a table: what
// table_collect.go does on the generic path. The row of the same primary key is found as there; add, which the compiler
// writes per statement, adds the components outside the key one after the other with the Collect functions below.

import (
	"fmt"
	"math"
)

// CollectRow is COLLECT row INTO t for a sorted table, compare the order of its primary key, or for a standard table
// with an empty key, compare nil, whose every row has the key of row (a standard table with a key takes
// CollectStandard). Where t holds a row of that key, the first one in the order of the table, add adds row to it;
// otherwise a copy of row goes in, behind the last row of a standard table, in front of the first row of a greater
// key in a sorted one. It returns sy-tabix, the line number of the row added to or put in; sy-subrc is always 0. An
// exception of add leaves the row as add left it.
func CollectRow[R any](t Tab[R], row R, compare func(a, b *R) int, sorted bool, add func(dst, src *R)) int32 {
	t.unlocked()
	n := t.Lines()
	at := n
	switch {
	case sorted:
		// the first row whose key is not smaller than that of row
		lo, hi := int32(0), n
		for lo < hi {
			m := int32(uint32(lo+hi) >> 1)
			if compare(t.row(m), &row) < 0 {
				lo = m + 1
			} else {
				hi = m
			}
		}
		if lo == n || compare(t.row(lo), &row) != 0 {
			t.insertAt(lo, t.copyRow(row))
			return lo + 1
		}
		at = lo
	case n > 0:
		at = 0
	}
	if at == n {
		t.insertAt(n, t.copyRow(row))
		return n + 1
	}
	addTo(t, t.row(at), &row, add)
	return at + 1
}

// addTo adds row to the row at p of t, whose secondary keys follow: a unique one that gets a duplicate ends the
// program with ITAB_DUPLICATE_KEY.
func addTo[R any](t Tab[R], p, row *R, add func(dst, src *R)) {
	settle := t.adding(p)
	add(p, row)
	if settle != nil {
		settle()
	}
}

// CollectStandard is COLLECT row INTO t for a standard table with a key, key the Go value of the key of a row, equal
// exactly where two keys are (as for NewHashedOf). Where t holds a row of the key of row, the first one, add adds row
// to it; otherwise a copy of row goes in behind the last row. It returns sy-tabix, the line number of that row;
// sy-subrc is always 0. An exception of add leaves the row as add left it.
//
// The row is found by the COLLECT index of t (collectIndex) where t has one; otherwise by a search from the first row,
// and the next COLLECT, unless something else changed the table in between, builds the index from the rows.
func CollectStandard[R any, K comparable](t Tab[R], row R, key func(*R) K, add func(dst, src *R)) int32 {
	t.unlocked()
	c := t.collecting()
	n := t.Lines()
	if c.lines == nil && (n == 0 || c.primed) {
		h := &hashKey[R, K]{key: key, slots: make(map[K]int32, n)}
		// from the last row, so that the first row of a key is the one that stays
		for i := n - 1; i >= 0; i-- {
			h.put(t.row(i), i)
		}
		c.lines = h
	}
	at := n
	if c.lines != nil {
		if i, ok := c.lines.find(&row); ok {
			at = i
		}
	} else {
		k := key(&row)
		for i := range n {
			if key(t.row(i)) == k {
				at = i
				break
			}
		}
	}
	if at == n {
		lines := c.lines
		t.insertAt(n, t.copyRow(row))
		c.lines, c.primed = lines, true
		if lines != nil {
			lines.put(&row, n)
		}
		return n + 1
	}
	c.primed = true
	addTo(t, t.row(at), &row, add)
	return at + 1
}

// collectIndex is the COLLECT index of a standard table with a key, the counterpart of the temporary hash
// administration that the keyword documentation describes for a standard table filled by COLLECT only (abapcollect):
// the line, counting from 0, of the first row of each key, so that COLLECT does not search the rows. COLLECT keeps it.
// Every other change of the rows drops it, and so does every way to a row that a write could go through (a reference,
// a field symbol), since the index cannot see such a write. COLLECT finds the row an index search would find, so
// whether there is an index changes only the time it takes.
//
// After a drop the next COLLECT searches the rows; the one after it, if nothing else changed the table in between,
// builds the index again from the rows. A table changed between every two COLLECTs thus costs no more than the search.
type collectIndex[R any] struct {
	lines  hashIndex[R] // nil: no index
	primed bool         // the last change of the table was a COLLECT
}

func (c *collectIndex[R]) drop() { c.lines, c.primed = nil, false }

// checkCollect reports a COLLECT index of t that does not hold exactly the first row of each key of t.
func checkCollect[R any](t Tab[R]) error {
	h := t.collecting().lines
	if h == nil {
		return nil
	}
	first := 0
	for i := range t.Lines() {
		j, ok := h.find(t.row(i))
		switch {
		case !ok:
			return fmt.Errorf("a COLLECT index without row %d", i+1)
		case j > i || j < 0:
			return fmt.Errorf("a COLLECT index with row %d under the key of row %d", j+1, i+1)
		case j == i:
			first++
		default:
			if k, _ := h.find(t.row(j)); k != j {
				return fmt.Errorf("a COLLECT index with row %d under the key of row %d", j+1, i+1)
			}
		}
	}
	if first != h.size() {
		return fmt.Errorf("a COLLECT index of %d keys for %d keys", h.size(), first)
	}
	return nil
}

// CollectHashed is COLLECT row INTO t for a hashed table: add adds row to the row of its key, or a copy of row goes in
// behind the last row of the order of t. sy-tabix is 0, sy-subrc 0. It returns that row, which ASSIGNING and
// REFERENCE INTO point at.
func CollectHashed[R any](t *SlotTableOf[R], row R, add func(dst, src *R)) *R {
	t.unlocked()
	t.access()
	if s, ok := t.hash.find(&row); ok {
		addTo(t, t.slot(s), &row, add)
		return t.slot(s)
	}
	t.insert(t.copyRow(row), true, nil, false)
	s, _ := t.hash.find(&row)
	return t.slot(s)
}

// CollectI to CollectDecfloat add b to the component *a as COLLECT does, in the type of the component: where the sum
// is beyond the type, *a is left as the specification says (an integer wrapped around, f and decfloat the infinity of
// the sign, p unchanged) and CX_SY_ARITHMETIC_OVERFLOW is raised.
func CollectI(a *int32, b int32) {
	var ok bool
	if *a, ok = sumI(*a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

func CollectInt8(a *int64, b int64) {
	var ok bool
	if *a, ok = sumInt8(*a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

func CollectB(a *uint8, b uint8) {
	var ok bool
	if *a, ok = sumB(*a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

func CollectS(a *int16, b int16) {
	var ok bool
	if *a, ok = sumS(*a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

func CollectF(a *float64, b float64) {
	var ok bool
	if *a, ok = sumF(*a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

// CollectP is the sum of a component of type t, p.
func CollectP(a *Packed, b Packed, t Type) {
	var ok bool
	if *a, ok = sumP(t, *a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

// CollectDecfloat is the sum of a component of type t, decfloat16 or decfloat34.
func CollectDecfloat(a *Decfloat, b Decfloat, t Type) {
	var ok bool
	if *a, ok = sumDecfloat(t, *a, b); !ok {
		raise(errArithmeticOverflow)
	}
}

// sumI to sumDecfloat are a + b as COLLECT adds them: the sum and true, or what the component is left with and false
// where the sum is beyond the type.
func sumI(a, b int32) (int32, bool) {
	s := int64(a) + int64(b)
	return int32(s), s == int64(int32(s))
}

func sumInt8(a, b int64) (int64, bool) {
	s := a + b
	return s, (a >= 0) != (b >= 0) || (s >= 0) == (a >= 0)
}

func sumB(a, b uint8) (uint8, bool) {
	s := uint16(a) + uint16(b)
	return uint8(s), s <= math.MaxUint8
}

func sumS(a, b int16) (int16, bool) {
	s := int32(a) + int32(b)
	return int16(s), s == int32(int16(s))
}

func sumF(a, b float64) (float64, bool) {
	s := a + b
	return s, !math.IsInf(s, 0) || math.IsInf(a, 0) || math.IsInf(b, 0)
}

func sumP(t Type, a, b Packed) (Packed, bool) {
	x := CalculateP(func(p PCalc) PInterim {
		return p.Add(PackedOperand(a, t.Decimals), PackedOperand(b, t.Decimals))
	})
	s, err := ResultPP(x, t)
	if err != nil {
		return a, false
	}
	return s, true
}

func sumDecfloat(t Type, a, b Decfloat) (Decfloat, bool) {
	s, err := Calculate(Binary(OpAdd, Operand(t, a), Operand(t, b)), t)
	if err != nil {
		if a.decimal().neg {
			return DecfloatNegInf, false
		}
		return DecfloatInf, false
	}
	return s.(Decfloat), true
}
