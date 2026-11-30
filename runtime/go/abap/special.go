package abap

// Arithmetic with the special values: +Inf, -Inf and NaN in f, and the infinities and NaN of decimal floating point
// (docs/spec/special_values.md, "Arithmetic"). The calculation in f and in decfloat34 (calc.go) hands an operation
// over to these functions as soon as an operand is special; with finite operands only, nothing here runs.
//
// The sign of an f NaN is set here and never taken from the processor, which differs between machines: an operand's
// NaN is passed on as it is, and a NaN an operation makes from other operands is -NaN.

import (
	"math"
	"math/big"
)

// The two NaN an f holds.
var (
	floatPosNaN = math.Float64frombits(bitsNaN)
	floatNegNaN = math.Float64frombits(bitsNegativeNaN)
)

func isSpecialFloat(v float64) bool { return math.IsInf(v, 0) || math.IsNaN(v) }

// --- f

// floatSpecialOp is a op b in f with a special operand, after the checks of a zero dividend and a zero divisor.
func floatSpecialOp(op Op, a, b float64) float64 {
	if math.IsNaN(a) {
		return a
	}
	if math.IsNaN(b) {
		return b
	}
	var r float64
	switch op {
	case OpAdd:
		r = a + b
	case OpSubtract:
		r = a - b
	case OpMultiply:
		r = a * b
	case OpDivide:
		r = a / b
	case OpDiv:
		r = euclidQuotient(a/b, b)
	case OpMod:
		return floatNegNaN // an infinite operand gives a NaN
	}
	if math.IsInf(r, 0) {
		raise(errArithmeticOverflow)
	}
	if math.IsNaN(r) {
		return floatNegNaN
	}
	return r
}

// floatSpecialPow is a ** b in f with a special operand: as C's pow( ), an infinite result stored.
func floatSpecialPow(a, b float64) float64 {
	switch {
	case b == 0, a == 1:
		return 1
	case math.IsNaN(a):
		if b == 1 {
			return floatPosNaN
		}
		return a
	case math.IsNaN(b):
		return b
	}
	return libmPow(a, b)
}

// floatSpecialUnary is - a or a numeric function of an f special value. None of them overflows.
func floatSpecialUnary(fn unaryFn, a float64) float64 {
	switch fn {
	case fnNegate:
		if math.IsNaN(a) {
			return a
		}
		return -a
	case fnAbs:
		if math.IsNaN(a) {
			return floatPosNaN
		}
		return math.Inf(1)
	case fnSign:
		switch {
		case math.IsNaN(a):
			return 0
		case a < 0:
			return -1
		}
		return 1
	case fnCeil, fnFloor, fnTrunc:
		return a
	case fnFrac:
		if math.IsNaN(a) {
			return a
		}
		return math.Copysign(0, a)
	case fnExp:
		if math.IsInf(a, -1) {
			return 0
		}
		return a
	case fnSin, fnCos, fnTan: // also for a NaN
		raise(errArgOutOfDomain)
	case fnAsin, fnAcos:
		if math.IsInf(a, 0) {
			raise(errArgOutOfDomain)
		}
		return a
	case fnAtan:
		if math.IsInf(a, 0) {
			return math.Copysign(math.Pi/2, a)
		}
		return a
	case fnSinh:
		return a
	case fnCosh:
		if math.IsNaN(a) {
			return a
		}
		return math.Inf(1)
	case fnTanh:
		if math.IsInf(a, 0) {
			return math.Copysign(1, a)
		}
		return a
	}
	// sqrt( ), log( ) and log10( )
	if math.IsInf(a, -1) {
		raise(errArgOutOfDomain)
	}
	return a
}

// --- decfloat34

// dfSpecialOp is a op b in decfloat34 with a special operand, after the check of a zero dividend: a NaN passes,
// an invalid operation overflows instead of making a NaN, and a zero divisor gives an infinity.
func dfSpecialOp(op Op, a, b decimal) decimal {
	if a.isNaN() {
		return a
	}
	if b.isNaN() {
		return b
	}
	inf := func(neg bool) decimal { return specialDecimal(formInf, neg) }
	switch op {
	case OpAdd, OpSubtract:
		if op == OpSubtract {
			b = b.negated()
		}
		if a.isInf() && b.isInf() && a.neg != b.neg {
			raise(errArithmeticOverflow)
		}
		if a.isInf() {
			return a
		}
		return b
	case OpMultiply:
		if a.isZero() || b.isZero() {
			raise(errArithmeticOverflow)
		}
		return inf(a.neg != b.neg)
	case OpDivide, OpDiv:
		neg := a.neg != b.neg
		switch {
		case a.isInf() && b.isInf():
			raise(errArithmeticOverflow)
		case a.isInf():
			return inf(neg)
		case op == OpDivide:
			return decimal{neg: neg, coef: zeroCoef(), exp: decfloat34Format.minExp}
		}
		return decimal{neg: neg, coef: zeroCoef()}
	}
	raise(errArithmeticOverflow) // MOD with one or two infinite operands
	return decimal{}
}

func zeroCoef() *big.Int { return new(big.Int) }

// dfSpecialPow is a ** b in decfloat34 with a special operand. It raises no overflow.
func dfSpecialPow(a, b decimal) decimal {
	one := decimalFromInt64(1)
	zero := decimal{coef: zeroCoef()}
	switch {
	case a.isNaN():
		return a
	case b.isNaN():
		return b
	case a.isInf() && b.isZero():
		return one
	case a.isInf() && !a.neg:
		if b.neg {
			return zero
		}
		return a
	case a.isInf():
		if b.special() {
			raise(errArgOutOfDomain)
		}
		bn := b.normalized()
		if bn.exp < 0 {
			raise(errArgOutOfDomain)
		}
		odd := bn.integer().Bit(0) == 1
		if b.neg {
			return decimal{neg: odd, coef: zeroCoef()}
		}
		return specialDecimal(formInf, odd)
	}
	// a finite a, b infinite
	switch {
	case a.neg:
		raise(errArgOutOfDomain)
	case a.isZero():
		if b.neg {
			raise(errArgOutOfDomain)
		}
		return zero
	}
	c := decCompare(a, one)
	if c == 0 {
		return decimal{coef: pow10(33), exp: -33} // with 34 digits
	}
	if (c > 0) != b.neg {
		return specialDecimal(formInf, false)
	}
	return zero
}

// dfSpecialUnary is - a or a numeric function of a decimal floating point special value.
func dfSpecialUnary(fn unaryFn, a decimal) decimal {
	switch fn {
	case fnNegate:
		return a.negated()
	case fnAbs:
		return a.abs()
	case fnSign:
		return decimal{neg: a.neg, coef: big.NewInt(1)}
	case fnCeil, fnFloor, fnTrunc:
		return a
	case fnFrac:
		if a.isInf() {
			return specialDecimal(formNaN, false)
		}
		return a
	case fnExp:
		if a.isInf() && a.neg {
			return decimal{coef: zeroCoef()}
		}
		return a
	}
	// sqrt( ), log( ) and log10( )
	if a.isInf() && a.neg {
		raise(errArgOutOfDomain)
	}
	return a
}

// dfSpecialBase is ipow( ) of a decimal floating point special base with an exponent n other than 0: a NaN stays,
// an infinity is one with the sign of the power for n > 0 and a zero of that sign for n < 0.
func dfSpecialBase(base decimal, n int64) decimal {
	if base.isNaN() {
		return base
	}
	neg := base.neg && n%2 != 0
	if n < 0 {
		return decimal{neg: neg, coef: zeroCoef(), exp: decfloat34Format.minExp}
	}
	return specialDecimal(formInf, neg)
}
