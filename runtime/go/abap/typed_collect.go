package abap

// COLLECT in compiled code (docs/spec/table_statements.md, "COLLECT"), on either form of a table: what
// table_collect.go does on the generic path. The row of the same primary key is found as there; add, which the compiler
// writes per statement, adds the components outside the key one after the other with the Collect functions below.

import "math"

// CollectRow is COLLECT row INTO t for a standard or a sorted table, compare the order of its primary key: nil for a
// standard table with an empty key, whose every row has the key of row. Where t holds a row of that key, the first
// one in the order of the table, add adds row to it; otherwise a copy of row goes in, behind the last row of a
// standard table, in front of the first row of a greater key in a sorted one. It returns sy-tabix, the line number of
// the row added to or put in; sy-subrc is always 0. An exception of add leaves the row as add left it.
func CollectRow[R any](t Tab[R], row R, compare func(a, b *R) int, sorted bool, add func(dst, src *R)) int32 {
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
	case compare == nil:
		if n > 0 {
			at = 0
		}
	default:
		for i := range n {
			if compare(t.row(i), &row) == 0 {
				at = i
				break
			}
		}
	}
	if at == n {
		t.insertAt(n, t.copyRow(row))
		return n + 1
	}
	add(t.row(at), &row)
	return at + 1
}

// CollectHashed is COLLECT row INTO t for a hashed table: add adds row to the row of its key, or a copy of row goes in
// behind the last row of the order of t. sy-tabix is 0, sy-subrc 0.
func CollectHashed[R any](t *SlotTableOf[R], row R, add func(dst, src *R)) {
	if s, ok := t.hash.find(&row); ok {
		add(t.slot(s), &row)
		return
	}
	t.insert(t.copyRow(row), true, nil)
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
