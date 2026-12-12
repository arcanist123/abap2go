package abap

// The arithmetic of the calculation types i, int8 and f on native values (docs/spec/calculation.md): each operation
// once, called by Calculate (calc.go) for an expression whose calculation type is found at run time, and directly by
// compiled code where it is known at build time (docs/aot_for_abap.md, "Static operands"). An i calculation is on
// int32, an int8 calculation on int64, an f calculation on float64. An exception panics, as raise does.

import (
	"cmp"
	"fmt"
	"math"
	"math/bits"
)

// --- i: calculated exactly in int64, then checked against the range of i

func checkI(r int64) int32 {
	if r < math.MinInt32 || r > math.MaxInt32 {
		raise(errArithmeticOverflow)
	}
	return int32(r)
}

// AddI is a + b in an i calculation.
func AddI(a, b int32) int32 { return checkI(int64(a) + int64(b)) }

// SubtractI is a - b in an i calculation.
func SubtractI(a, b int32) int32 { return checkI(int64(a) - int64(b)) }

// MultiplyI is a * b in an i calculation.
func MultiplyI(a, b int32) int32 { return checkI(int64(a) * int64(b)) }

// DivideI is a / b in an i calculation, rounded half away from zero.
func DivideI(a, b int32) int32 { return checkI(divideInt(int64(a), int64(b))) }

// DivI is a DIV b in an i calculation, the quotient of the Euclidean division.
func DivI(a, b int32) int32 { return checkI(divInt(int64(a), int64(b))) }

// ModI is a MOD b in an i calculation, the remainder of the Euclidean division.
func ModI(a, b int32) int32 { return checkI(modInt(int64(a), int64(b))) }

// UnaryI is - x, abs( ), sign( ), ceil( ), floor( ), trunc( ) or frac( ) in an i calculation.
func UnaryI(fn Func, x int32) int32 { return checkI(unaryInt(fn, int64(x))) }

// IpowI is ipow( base = base exp = n ) in an i calculation.
func IpowI(base, n int32) int32 { return checkI(ipowInt(CalcI, int64(base), n)) }

// --- int8

// AddInt8 is a + b in an int8 calculation.
func AddInt8(a, b int64) int64 {
	r := a + b
	if (a >= 0) == (b >= 0) && (r >= 0) != (a >= 0) {
		raise(errArithmeticOverflow)
	}
	return r
}

// SubtractInt8 is a - b in an int8 calculation.
func SubtractInt8(a, b int64) int64 {
	r := a - b
	if (a >= 0) != (b >= 0) && (r >= 0) != (a >= 0) {
		raise(errArithmeticOverflow)
	}
	return r
}

// MultiplyInt8 is a * b in an int8 calculation.
func MultiplyInt8(a, b int64) int64 {
	hi, lo := bits.Mul64(uabs(a), uabs(b))
	neg := (a < 0) != (b < 0)
	if hi != 0 || !neg && lo > math.MaxInt64 || neg && lo > 1<<63 {
		raise(errArithmeticOverflow)
	}
	if neg {
		return int64(-lo)
	}
	return int64(lo)
}

// DivideInt8 is a / b in an int8 calculation, rounded half away from zero.
func DivideInt8(a, b int64) int64 { return divideInt(a, b) }

// DivInt8 is a DIV b in an int8 calculation.
func DivInt8(a, b int64) int64 { return divInt(a, b) }

// ModInt8 is a MOD b in an int8 calculation.
func ModInt8(a, b int64) int64 { return modInt(a, b) }

// UnaryInt8 is UnaryI in an int8 calculation.
func UnaryInt8(fn Func, x int64) int64 { return unaryInt(fn, x) }

// IpowInt8 is ipow( base = base exp = n ) in an int8 calculation.
func IpowInt8(base int64, n int32) int64 { return ipowInt(CalcInt8, base, n) }

// --- the integer rules of both

// uabs is |v|, also of math.MinInt64.
func uabs(v int64) uint64 {
	if v < 0 {
		return uint64(-(v + 1)) + 1
	}
	return uint64(v)
}

// divisor checks the operands of /, DIV and MOD: a zero dividend gives 0 whatever the divisor, a zero divisor raises
// CX_SY_ZERODIVIDE, and math.MinInt64 by -1 overflows. ok is false when the result is 0.
func divisor(a, b int64) (ok bool) {
	if a == 0 {
		return false
	}
	if b == 0 {
		raise(errZerodivide)
	}
	if a == math.MinInt64 && b == -1 {
		raise(errArithmeticOverflow)
	}
	return true
}

// divideInt is a / b rounded half away from zero.
func divideInt(a, b int64) int64 {
	if !divisor(a, b) {
		return 0
	}
	q, m := a/b, a%b
	if m != 0 && uabs(m) >= uabs(b)-uabs(m) {
		if (a < 0) != (b < 0) {
			q--
		} else {
			q++
		}
	}
	return q
}

// divInt is the quotient of the Euclidean division: the remainder is never negative.
func divInt(a, b int64) int64 {
	if !divisor(a, b) {
		return 0
	}
	q, m := a/b, a%b
	if m < 0 {
		if b > 0 {
			q--
		} else {
			q++
		}
	}
	return q
}

// modInt is the remainder of the Euclidean division, between 0 and |b| - 1.
func modInt(a, b int64) int64 {
	if a == 0 {
		return 0
	}
	if b == 0 {
		raise(errZerodivide)
	}
	m := a % b // math.MinInt64 % -1 is 0
	if m < 0 {
		if b > 0 {
			m += b
		} else {
			m -= b
		}
	}
	return m
}

// intOp is a op b in an integer calculation, checked against the range of ct.
func intOp(ct CalcType, op Op, a, b int64) int64 {
	if ct == CalcI {
		switch op {
		case OpAdd:
			return int64(AddI(int32(a), int32(b)))
		case OpSubtract:
			return int64(SubtractI(int32(a), int32(b)))
		case OpMultiply:
			return int64(MultiplyI(int32(a), int32(b)))
		case OpDivide:
			return int64(DivideI(int32(a), int32(b)))
		case OpDiv:
			return int64(DivI(int32(a), int32(b)))
		case OpMod:
			return int64(ModI(int32(a), int32(b)))
		}
	} else {
		switch op {
		case OpAdd:
			return AddInt8(a, b)
		case OpSubtract:
			return SubtractInt8(a, b)
		case OpMultiply:
			return MultiplyInt8(a, b)
		case OpDivide:
			return DivideInt8(a, b)
		case OpDiv:
			return DivInt8(a, b)
		case OpMod:
			return ModInt8(a, b)
		}
	}
	panic("abap: an operator without an integer form in an integer calculation")
}

// unaryInt is a function of an integer: ceil( ), floor( ) and trunc( ) give x, frac( ) 0. Only - x and abs( ) can
// overflow, in int8; an i result is checked by the caller.
func unaryInt(fn Func, x int64) int64 {
	switch fn {
	case FnSign:
		return int64(cmp.Compare(x, 0))
	case FnCeil, FnFloor, FnTrunc:
		return x
	case FnFrac:
		return 0
	case FnAbs:
		if x >= 0 {
			return x
		}
	}
	return SubtractInt8(0, x)
}

// ipowInt is base to the power of n in an integer calculation: 0, 1 and -1 without multiplying (the loop would
// otherwise run up to 2^31 times), a negative n as 1 divided by the power.
func ipowInt(ct CalcType, base int64, n int32) int64 {
	if n == 0 {
		return 1
	}
	if n < 0 && base == 0 {
		raise(errArithmeticOverflow)
	}
	k := int64(n)
	if k < 0 {
		k = -k
	}
	var v int64
	switch base {
	case 0, 1:
		v = base
	case -1:
		v = 1 - 2*(k&1)
	default:
		v = base
		for i := int64(1); i < k; i++ {
			v = intOp(ct, OpMultiply, v, base)
		}
	}
	if n < 0 {
		v = intOp(ct, OpDivide, 1, v)
	}
	return v
}

// --- f

// AddF is a + b in an f calculation.
func AddF(a, b float64) float64 { return floatOp(OpAdd, a, b) }

// SubtractF is a - b in an f calculation.
func SubtractF(a, b float64) float64 { return floatOp(OpSubtract, a, b) }

// MultiplyF is a * b in an f calculation.
func MultiplyF(a, b float64) float64 { return floatOp(OpMultiply, a, b) }

// DivideF is a / b in an f calculation.
func DivideF(a, b float64) float64 { return floatOp(OpDivide, a, b) }

// DivF is a DIV b in an f calculation.
func DivF(a, b float64) float64 { return floatOp(OpDiv, a, b) }

// ModF is a MOD b in an f calculation.
func ModF(a, b float64) float64 { return floatOp(OpMod, a, b) }

// PowerF is a ** b in an f calculation.
func PowerF(a, b float64) float64 { return floatPow(a, b) }

// UnaryF is - x or a numeric or floating point function of x in an f calculation.
func UnaryF(fn Func, x float64) float64 {
	if isSpecialFloat(x) {
		return floatSpecialUnary(fn, x)
	}
	switch fn {
	case FnNegate:
		return 0 - x
	case FnAbs:
		return math.Abs(x)
	case FnSign, FnCeil, FnFloor, FnTrunc, FnFrac:
		return floatPart(fn, x)
	}
	r := floatFunction(fn, x)
	switch {
	case math.IsNaN(r):
		raise(errArgOutOfDomain)
	case math.IsInf(r, 0):
		raise(errArithmeticOverflow)
	}
	return r
}

// IpowF is ipow( base = base exp = n ) in an f calculation: multiplied out, a negative n as 1 divided by the power.
func IpowF(base float64, n int32) float64 {
	if n == 0 {
		return 1
	}
	if isSpecialFloat(base) {
		if math.IsNaN(base) {
			return base
		}
		raise(errArithmeticOverflow)
	}
	if n < 0 && base == 0 {
		raise(errArithmeticOverflow)
	}
	k := int64(n)
	if k < 0 {
		k = -k
	}
	v := base
	for i := int64(1); i < k; i++ {
		v = MultiplyF(v, base)
	}
	if n < 0 {
		v = DivideF(1, v)
	}
	return v
}

// --- the result field

// ResultInt8I is the result of an int8 calculation in an i result field: unlike the conversion of an int8 data
// object, which leaves the lower four bytes, a result outside the range of i raises CX_SY_CONVERSION_OVERFLOW and the
// field keeps its value.
func ResultInt8I(v int64) (int32, error) {
	if v < math.MinInt32 || v > math.MaxInt32 {
		return 0, errOverflow
	}
	return int32(v), nil
}

// ResultFInt8 is the result of an f calculation in an int8 result field: unlike the conversion of an f data object
// (its 17-digit form), the exact value, rounded.
func ResultFInt8(v float64) (int64, error) {
	if isSpecialFloat(v) {
		return ConvFInt8(v, TypeF, TypeInt8)
	}
	r, ok := exactFloat(v).int64()
	if !ok {
		return 0, errOverflow
	}
	return r, nil
}

// --- p: interim results of 31 significant digits, without allocation where they fit 128 bits (pinterim.go)

// Decimal is a value of a decfloat34 calculation in compiled code.
type Decimal = decimal

// PCalc is a p calculation in compiled code, run by CalculateP: its precision, 31 digits, or 63 in the second run.
type PCalc struct{ digits int }

// P31 is the first run of a p calculation, for an expression whose interim results the compiler has proved to
// need no more than 31 digits, so that CalculateP is not needed.
var P31 = PCalc{digits: 31}

func (p PCalc) calc() *calc { return &calc{ct: CalcP, digits: p.digits} }

// fast is true where the operation runs on 128 bits: in the first run, with operands of at most 128 bits.
func (p PCalc) fast(a, b PInterim) bool { return p.digits == 31 && a.wide == nil && b.wide == nil }

// CalculateP runs the p calculation f with 31 digits and, when an interim result needs more than 31 digits before
// the point, again from the start with 63. The operands of f are read again in the second run, so they must not
// change anything: compiled code passes data objects and literals only.
func CalculateP(f func(PCalc) PInterim) PInterim {
	if d, ok := tryP(f); ok {
		return d
	}
	return f(PCalc{digits: 63})
}

func tryP(f func(PCalc) PInterim) (d PInterim, ok bool) {
	defer func() {
		if r := recover(); r != nil {
			if _, more := r.(needMoreDigits); !more {
				panic(r)
			}
		}
	}()
	return f(P31), true
}

// slow is op in the big.Int arithmetic.
func (p PCalc) slow(op Op, a, b PInterim) PInterim {
	return pinterimOf(p.calc().pOp(op, a.dec(), b.dec()))
}

// Add is a + b in a p calculation.
func (p PCalc) Add(a, b PInterim) PInterim {
	if p.fast(a, b) {
		if r, ok := sum31(a, b); ok {
			return r
		}
	}
	return p.slow(OpAdd, a, b)
}

// Subtract is a - b in a p calculation.
func (p PCalc) Subtract(a, b PInterim) PInterim {
	if p.fast(a, b) {
		nb := b
		nb.neg = !nb.neg
		if r, ok := sum31(a, nb); ok {
			return r
		}
	}
	return p.slow(OpSubtract, a, b)
}

// Multiply is a * b in a p calculation.
func (p PCalc) Multiply(a, b PInterim) PInterim {
	if p.fast(a, b) {
		return product31(a, b)
	}
	return p.slow(OpMultiply, a, b)
}

// Divide is a / b in a p calculation.
func (p PCalc) Divide(a, b PInterim) PInterim {
	if p.fast(a, b) {
		if r, ok := quotient31(a, b); ok {
			return r
		}
	}
	return p.slow(OpDivide, a, b)
}

// Div is a DIV b in a p calculation.
func (p PCalc) Div(a, b PInterim) PInterim {
	if p.fast(a, b) {
		if r, ok := euclid31(OpDiv, a, b); ok {
			return r
		}
	}
	return p.slow(OpDiv, a, b)
}

// Mod is a MOD b in a p calculation.
func (p PCalc) Mod(a, b PInterim) PInterim {
	if p.fast(a, b) {
		if r, ok := euclid31(OpMod, a, b); ok {
			return r
		}
	}
	return p.slow(OpMod, a, b)
}

// Unary is - x, abs( ), sign( ), ceil( ), floor( ), trunc( ) or frac( ) in a p calculation.
func (p PCalc) Unary(fn Func, x PInterim) PInterim {
	if p.fast(x, x) {
		switch fn {
		case FnAbs:
			x.neg = false
			return x
		case FnSign:
			if x.isZero() {
				return PInterim{}
			}
			return PInterim{lo: 1, neg: x.neg}
		case FnNegate:
			if x.isZero() {
				x.neg = false // - a of a zero keeps its decimals
				return x
			}
			return fit31(!x.neg, x.u(), int(x.exp))
		case FnFrac:
			return frac31(x)
		case FnCeil, FnFloor, FnTrunc:
			if r, ok := integer31(fn, x); ok {
				return r
			}
		}
	}
	return pinterimOf(p.calc().pUnary(fn, x.dec()))
}

// op is a op b in a p calculation.
func (p PCalc) op(op Op, a, b PInterim) PInterim {
	switch op {
	case OpAdd:
		return p.Add(a, b)
	case OpSubtract:
		return p.Subtract(a, b)
	case OpMultiply:
		return p.Multiply(a, b)
	case OpDivide:
		return p.Divide(a, b)
	case OpDiv:
		return p.Div(a, b)
	case OpMod:
		return p.Mod(a, b)
	}
	panic(fmt.Sprintf("abap: operator %d in a p calculation", op))
}

// Ipow is ipow( base = base exp = n ) in a p calculation: square and multiply from a 1 without decimals, which
// decides the scale of the power (pProduct): ipow( 2.00, 1 ) is 1 * 2.00 = 2.000, ipow( 2.00, 3 ) is 2.000 * 4.000 =
// 8.0.
func (p PCalc) Ipow(base PInterim, n int32) PInterim {
	one := PInterim{lo: 1}
	if n == 0 {
		return one
	}
	if n < 0 && base.isZero() {
		raise(errArithmeticOverflow)
	}
	if base.isZero() {
		return base // with its decimals: ipow( 0.00, 2 ) is 0.00
	}
	k := int64(n)
	if k < 0 {
		k = -k
	}
	v := one
	for sq := base; ; {
		if k&1 == 1 {
			v = p.Multiply(v, sq)
		}
		if k >>= 1; k == 0 {
			break
		}
		sq = p.Multiply(sq, sq)
	}
	if n < 0 {
		v = p.Divide(one, v)
	}
	return v
}

// IntOperand is an operand of type i, int8, b or s in a p calculation, or one that went into i first (d, t, x,
// xstring).
func IntOperand(v int64) PInterim { return PInterim{lo: uabs(v), neg: v < 0} }

// PackedOperand is an operand of type p with the given decimals in a p calculation.
func PackedOperand(v Packed, decimals int) PInterim {
	return PInterim{hi: v.hi, lo: v.lo, exp: int32(-decimals), neg: v.neg && v.hi|v.lo != 0}
}

// TextOperand is an operand of type c, n or string in a p calculation: the number it holds, with at most 31
// digits.
func TextOperand(v string) PInterim { return pinterimOf(textOperand(v)) }

// arithmeticOverflow is the result of a p calculation through a cell: an overflow of the cell is
// CX_SY_ARITHMETIC_OVERFLOW (docs/spec/calculation.md).
func arithmeticOverflow[T any](r T, err error) (T, error) {
	if e, l := unwrapLeft(err); e == errOverflow {
		if l {
			return r, left(errArithmeticOverflow)
		}
		return r, errArithmeticOverflow
	}
	return r, err
}

// ResultPC to ResultPDecfloat34 move the result of a p calculation into its result field. c and string get the
// text of the result (pToC, pToString), the others go through the cell of a p source; p, i and int8 without
// allocation where the result has at most 128 bits.
func ResultPC(x PInterim, to Type) (string, error) {
	r, err := pToC(x.dec(), to.Length)
	if err != nil {
		return "", err
	}
	return FromUTF8(r), nil
}
func ResultPString(x PInterim, _ Type) (string, error) {
	r, err := pToString(x.dec())
	if err != nil {
		return "", err
	}
	return FromUTF8(r), nil
}
func ResultPN(x PInterim, to Type) (string, error) { return arithmeticOverflow(decimalPN(x.dec(), to)) }
func ResultPD(x PInterim, to Type) (string, error) { return arithmeticOverflow(decimalPD(x.dec(), to)) }
func ResultPT(x PInterim, to Type) (string, error) { return arithmeticOverflow(decimalPT(x.dec(), to)) }
func ResultPX(x PInterim, to Type) (string, error) { return arithmeticOverflow(decimalPX(x.dec(), to)) }
func ResultPXString(x PInterim, to Type) (string, error) {
	return arithmeticOverflow(decimalPXString(x.dec(), to))
}
func ResultPI(x PInterim, to Type) (int32, error) {
	if v, ok := x.integerOf(); ok && x.wide == nil {
		if v[1]|v[2]|v[3] == 0 && (v[0] <= 1<<31-1 || x.neg && v[0] == 1<<31) {
			if x.neg {
				return int32(-int64(v[0])), nil
			}
			return int32(v[0]), nil
		}
		return 0, errArithmeticOverflow
	}
	return arithmeticOverflow(decimalPI(x.dec(), to))
}
func ResultPInt8(x PInterim, to Type) (int64, error) {
	if v, ok := x.integerOf(); ok && x.wide == nil {
		if v[1]|v[2]|v[3] == 0 && (v[0] <= 1<<63-1 || x.neg && v[0] == 1<<63) {
			if x.neg {
				return int64(-v[0]), nil
			}
			return int64(v[0]), nil
		}
		return 0, errArithmeticOverflow
	}
	return arithmeticOverflow(decimalPInt8(x.dec(), to))
}
func ResultPB(x PInterim, to Type) (uint8, error) { return arithmeticOverflow(decimalPB(x.dec(), to)) }
func ResultPS(x PInterim, to Type) (int16, error) { return arithmeticOverflow(decimalPS(x.dec(), to)) }
func ResultPF(x PInterim, to Type) (float64, error) {
	return arithmeticOverflow(decimalPF(x.dec(), to))
}
func ResultPP(x PInterim, to Type) (Packed, error) {
	if x.hi == 0 && x.wide == nil {
		// the 64-bit lane of the rounding below
		k := -to.Decimals - int(x.exp)
		var v uint64
		ok := true
		switch {
		case k <= 0 && -k < 20:
			var h uint64
			h, v = bits.Mul64(x.lo, pow10u64[-k])
			ok = h == 0
		case k > 0 && k < 20:
			q := x.lo / pow10u64[k-1]
			v = q / 10
			if q%10 >= 5 {
				v++
			}
		default:
			ok = false
		}
		if ok {
			if v == 0 {
				return Packed{}, nil
			}
			if digits64(v) > to.pDigits() {
				return Packed{}, errArithmeticOverflow
			}
			return Packed{neg: x.neg, lo: v}, nil
		}
	}
	if x.wide == nil {
		// decimalP: rounded half away from zero to the decimals of the field, then at most its digits
		var v u256
		if k := -to.Decimals - int(x.exp); k > 0 {
			v = x.u().roundPow10(k)
		} else {
			var ok bool
			if v, ok = x.u().mulPow10(-k); !ok {
				return Packed{}, errArithmeticOverflow
			}
		}
		if v.isZero() {
			return Packed{}, nil
		}
		if v.digits() > to.pDigits() {
			return Packed{}, errArithmeticOverflow
		}
		return Packed{neg: x.neg, hi: v[1], lo: v[0]}, nil
	}
	return arithmeticOverflow(decimalPP(x.dec(), to))
}
// ResultIntPC to ResultIntPP move the result of a p calculation that the types prove to be an integer of at most 18
// digits, calculated in int64 instead (docs/p_arithmetic.md, "Integer calculations"), as ResultPC to ResultPP move
// it: c, n and string written directly where the number fits, anything else through the p result cell.
func ResultIntPC(v int64, to Type) (string, error) {
	if s, ok := integerCFit(v, to.Length); ok {
		return s, nil
	}
	return ResultPC(IntOperand(v), to)
}
func ResultIntPString(v int64, _ Type) (string, error) { return integerString(v), nil }
func ResultIntPN(v int64, to Type) (string, error) {
	if v >= 0 && v < pow10i64(to.Length) {
		return integerN(v, to), nil
	}
	return ResultPN(IntOperand(v), to)
}
func ResultIntPP(v int64, to Type) (Packed, error) { return ResultPP(IntOperand(v), to) }

// pow10i64 is 10 to the power of n as an int64, math.MaxInt64 from n = 19 on.
func pow10i64(n int) int64 {
	if n >= 19 {
		return math.MaxInt64
	}
	return int64(pow10u64[n])
}

func ResultPDecfloat16(x PInterim, _ Type) (Decfloat, error) {
	return arithmeticOverflow(decimalPDecfloat(x.dec(), decfloat16Format))
}
func ResultPDecfloat34(x PInterim, _ Type) (Decfloat, error) {
	return arithmeticOverflow(decimalPDecfloat(x.dec(), decfloat34Format))
}

// --- decfloat34: on exact decimals, each interim result rounded into decfloat34

func dfCalc() *calc { return &calc{ct: CalcDecfloat34, digits: 31} }

// AddDecfloat34 is a + b in a decfloat34 calculation.
func AddDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpAdd, a, b) }

// SubtractDecfloat34 is a - b in a decfloat34 calculation.
func SubtractDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpSubtract, a, b) }

// MultiplyDecfloat34 is a * b in a decfloat34 calculation.
func MultiplyDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpMultiply, a, b) }

// DivideDecfloat34 is a / b in a decfloat34 calculation.
func DivideDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpDivide, a, b) }

// DivDecfloat34 is a DIV b in a decfloat34 calculation.
func DivDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpDiv, a, b) }

// ModDecfloat34 is a MOD b in a decfloat34 calculation.
func ModDecfloat34(a, b Decimal) Decimal { return dfCalc().dfOp(OpMod, a, b) }

// PowerDecfloat34 is a ** b in a decfloat34 calculation.
func PowerDecfloat34(a, b Decimal) Decimal { return dfCalc().dfPow(a, b) }

// UnaryDecfloat34 is - x or a numeric or floating point function of x in a decfloat34 calculation.
func UnaryDecfloat34(fn Func, x Decimal) Decimal { return dfCalc().dfUnary(fn, x) }

// IpowDecfloat34 is ipow( base = base exp = n ) in a decfloat34 calculation.
func IpowDecfloat34(base Decimal, n int32) Decimal { return dfCalc().dfIpow(base, n) }

// IntOperandDecfloat34 is an operand of type i, int8, b or s in a decfloat34 calculation: exact, as its cell into
// decfloat34 converts it.
func IntOperandDecfloat34(v int64) Decimal { return decimalFromInt64(v) }

// DecfloatOperand is an operand of a decfloat34 calculation: a decfloat34, or another type converted into
// decfloat34 by its cell. An f goes through FOperandDecfloat34.
func DecfloatOperand(v Decfloat) Decimal { return v.decimal() }

// FOperandDecfloat34 is an operand of type f in a decfloat34 calculation: converted by its cell, a zero keeping its
// sign.
func FOperandDecfloat34(v float64) Decimal {
	return fZeroSign(v, Must(ConvFDecfloat34(v, TypeF, TypeDecfloat34)).decimal())
}

// fZeroSign is d, the value of the f operand v in decfloat34: an f operand keeps the sign of a zero in the
// calculation, unlike the move of the data object.
func fZeroSign(v float64, d decimal) decimal {
	if v == 0 && math.Signbit(v) {
		d.neg = true
	}
	return d
}

// ResultDecfloat34C to ResultDecfloat34Decfloat34 move the result of a decfloat34 calculation into its result field,
// by the cell of a decfloat source.
func ResultDecfloat34C(d Decimal, to Type) (string, error)       { return decfloatC(d, to) }
func ResultDecfloat34N(d Decimal, to Type) (string, error)       { return decfloatN(d, to) }
func ResultDecfloat34D(d Decimal, to Type) (string, error)       { return decfloatD(d, to) }
func ResultDecfloat34T(d Decimal, to Type) (string, error)       { return decfloatT(d, to) }
func ResultDecfloat34String(d Decimal, to Type) (string, error)  { return decfloatStr(d, to) }
func ResultDecfloat34X(d Decimal, to Type) (string, error)       { return decfloatX(d, to) }
func ResultDecfloat34XString(d Decimal, to Type) (string, error) { return decfloatXString(d, to) }
func ResultDecfloat34I(d Decimal, to Type) (int32, error)        { return decfloatI(d, to) }
func ResultDecfloat34Int8(d Decimal, to Type) (int64, error)     { return decfloatInt8(d, to) }
func ResultDecfloat34B(d Decimal, to Type) (uint8, error)        { return decfloatB(d, to) }
func ResultDecfloat34S(d Decimal, to Type) (int16, error)        { return decfloatS(d, to) }
func ResultDecfloat34P(d Decimal, to Type) (Packed, error)       { return decfloatP(d, to) }
func ResultDecfloat34F(d Decimal, to Type) (float64, error)      { return decfloatF(d, to) }
func ResultDecfloat34Decfloat16(d Decimal, to Type) (Decfloat, error) {
	return decfloat16(d, to)
}
func ResultDecfloat34Decfloat34(d Decimal, to Type) (Decfloat, error) {
	return decfloat34(d, to)
}
