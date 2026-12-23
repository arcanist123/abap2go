package abap

import "cmp"

// The bit expressions BIT-AND, BIT-OR, BIT-XOR and BIT-NOT. A byte
// string is a Go string of its bytes. The calculation length is that of the longest operand of the whole expression:
// every operand is padded with zero bytes on the right to it (BitPad) before any operator is applied, and the result,
// of that length, is an xstring, moved to its target as one.

// BitLength is the calculation length of a bit expression: the length of its longest operand.
func BitLength(operands ...string) int {
	n := 0
	for _, v := range operands {
		n = max(n, len(v))
	}
	return n
}

// BitPad is an operand in the calculation length n, padded with zero bytes on the right; n is never less than its length.
func BitPad(v string, n int) string {
	if len(v) == n {
		return v
	}
	b := make([]byte, n)
	copy(b, v)
	return string(b)
}

// BitNot is BIT-NOT v: every bit inverted.
func BitNot(v string) string {
	b := []byte(v)
	for i := range b {
		b[i] = ^b[i]
	}
	return string(b)
}

// BitAnd, BitOr and BitXor combine two operands of the same length, the calculation length, bit by bit.
func BitAnd(a, b string) string { return bitCombine(a, b, func(x, y byte) byte { return x & y }) }
func BitOr(a, b string) string  { return bitCombine(a, b, func(x, y byte) byte { return x | y }) }
func BitXor(a, b string) string { return bitCombine(a, b, func(x, y byte) byte { return x ^ y }) }

func bitCombine(a, b string, op func(x, y byte) byte) string {
	r := make([]byte, len(a))
	for i := range r {
		r[i] = op(a[i], b[i])
	}
	return string(r)
}

// CompareBits compares two byte strings, the shorter one padded with zero bytes on the right: -1, 0 or 1.
func CompareBits(a, b string) int {
	n := max(len(a), len(b))
	for i := 0; i < n; i++ {
		var x, y byte
		if i < len(a) {
			x = a[i]
		}
		if i < len(b) {
			y = b[i]
		}
		if x != y {
			return cmp.Compare(x, y)
		}
	}
	return 0
}
