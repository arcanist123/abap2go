package abap

// The comparisons of compiled code with static operands (docs/aot_for_abap.md, "Static operands"): the compiler
// chooses the comparison type at build time and compares the Go values. Where the comparison type is the type of
// both operands and its order is the order of the Go values (two integers, two strings or xstrings, two d, two t, two
// utclong, two c, n or x of one length), it emits the Go operators; for the pairs below it calls these functions,
// which Compare calls as well, so each rule is written once. The other pairs keep MustCompare.

import (
	"math/bits"
	"strings"
)

// CompareC compares two c of different lengths in the comparison type c: the shorter is padded with blanks.
func CompareC(x, y string) int { return compareText(x, y, KindC) }

// CompareN compares two n of different lengths in the comparison type n: the shorter is padded with zeros on the
// left.
func CompareN(x, y string) int { return compareText(x, y, KindN) }

// CompareX compares two x of different lengths in the comparison type x: the shorter is padded with zero bytes.
func CompareX(x, y string) int {
	n := max(len(x), len(y))
	return strings.Compare(fitBytesLeft(x, n), fitBytesLeft(y, n))
}

// CompareCString compares a c with a string in the comparison type string: the c without its trailing blanks.
func CompareCString(c, s string) int { return compareText(textTrimRight(c, " "), s, KindString) }

// CompareStringC compares a string with a c, as CompareCString with the operands in the other order.
func CompareStringC(s, c string) int { return -CompareCString(c, s) }

// PackedInt is the integer v as a p with no decimals, an operand of CompareP.
func PackedInt(v int64) Packed {
	m := uint64(v)
	if v < 0 {
		m = -m
	}
	return Packed{neg: v < 0, lo: m}
}

// CompareP compares x, a p with dx decimals, with y, a p with dy decimals, in the comparison type p: exactly, the
// operand with fewer decimals scaled to the decimals of the other. An integer operand is a p with no decimals
// (PackedInt).
func CompareP(x Packed, dx int, y Packed, dy int) int {
	switch {
	case dx < dy:
		hi, lo, ok := scalePacked(x, dy-dx)
		if !ok {
			// x is nonzero and beyond the 128 bits y fits in
			return packedSign(x)
		}
		x.hi, x.lo = hi, lo
	case dy < dx:
		hi, lo, ok := scalePacked(y, dx-dy)
		if !ok {
			return -packedSign(y)
		}
		y.hi, y.lo = hi, lo
	}
	sx, sy := packedSign(x), packedSign(y)
	if sx != sy {
		return cmpInt(int64(sx), int64(sy))
	}
	m := cmpMagnitude(x.hi, x.lo, y.hi, y.lo)
	if sx < 0 {
		return -m
	}
	return m
}

// scalePacked is the magnitude of p times 10^k, k at most 19; false if it needs more than 128 bits.
func scalePacked(p Packed, k int) (hi, lo uint64, ok bool) {
	f := pow10u64[k]
	carry, lo := bits.Mul64(p.lo, f)
	over, hi := bits.Mul64(p.hi, f)
	hi, c := bits.Add64(hi, carry, 0)
	return hi, lo, over == 0 && c == 0
}

// packedSign is -1, 0 or +1 by the sign of p, a negative zero being zero.
func packedSign(p Packed) int {
	switch {
	case p.hi == 0 && p.lo == 0:
		return 0
	case p.neg:
		return -1
	}
	return 1
}

func cmpMagnitude(xhi, xlo, yhi, ylo uint64) int {
	switch {
	case xhi != yhi:
		if xhi < yhi {
			return -1
		}
		return 1
	case xlo < ylo:
		return -1
	case xlo > ylo:
		return 1
	}
	return 0
}

// packedComparand is an operand of the comparison type p that CompareP compares: a p, or an integer as a p with no
// decimals; false for the other kinds.
func packedComparand(t Type, v any) (Packed, int, bool) {
	if t.Kind == KindP {
		return v.(Packed), t.Decimals, true
	}
	if x, ok := integerValue(t, v); ok {
		return PackedInt(x), 0, true
	}
	return Packed{}, 0, false
}

// CompareDecfloat compares two decfloat16 or decfloat34 data objects in the comparison type decfloat34: a NaN is
// equal to the other operand.
func CompareDecfloat(x, y Decfloat) int { return compareDataDecimal(x.decimal(), y.decimal()) }

// CompareCalculatedDecfloat34 compares two results of a calculation of type decfloat34 in a comparison
// (compareNum).
func CompareCalculatedDecfloat34(x, y Decimal) int { return compareCalculatedDecimal(x, y) }

// ComparandP is the result of a calculation of type p as a comparison compares it: rounded to the decimals it keeps
// (pComparand); more than 31 digits before the point raise CX_SY_ARITHMETIC_OVERFLOW.
func ComparandP(x PInterim) Decimal {
	d, err := pComparand(x.dec())
	if err != nil {
		panic(err)
	}
	return d
}

// CompareCalculatedP compares two results of a calculation of type p, each made a comparand by ComparandP.
func CompareCalculatedP(x, y Decimal) int { return decCompare(x, y) }
