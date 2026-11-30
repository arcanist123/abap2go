package abap

// sign( ), ceil( ), floor( ), trunc( ) and frac( ) of finite numbers (docs/spec/calculation.md, "Functions"). The
// special values are in special.go.

import (
	"cmp"
	"math"
	"math/big"
)

// floatPart is sign( ), ceil( ), floor( ), trunc( ) or frac( ) of a finite f. The sign of a zero follows C: ceil( )
// of -0.5 is -0, and so is frac( ) of -2, which has the sign of its argument. sign( ) of -0 is +0.
func floatPart(fn unaryFn, a float64) float64 {
	switch fn {
	case fnSign:
		return float64(cmp.Compare(a, 0))
	case fnCeil:
		return math.Ceil(a)
	case fnFloor:
		return math.Floor(a)
	case fnTrunc:
		return math.Trunc(a)
	}
	return math.Copysign(a-math.Trunc(a), a)
}

// signDecimal is -1, 0 or 1 without decimals.
func signDecimal(d decimal) decimal {
	if d.isZero() {
		return decimal{coef: new(big.Int)}
	}
	return decimal{neg: d.neg, coef: big.NewInt(1)}
}

// roundInteger is d as an integer with exponent 0: rounded towards zero for trunc( ), up for ceil( ) and down for
// floor( ). The sign of d stays, also on a zero.
func roundInteger(fn unaryFn, d decimal) decimal {
	if d.exp >= 0 {
		return decimal{neg: d.neg, coef: new(big.Int).Mul(d.coef, pow10(d.exp))}
	}
	q, r := new(big.Int).QuoRem(d.coef, pow10(-d.exp), new(big.Int))
	if r.Sign() != 0 && (fn == fnCeil && !d.neg || fn == fnFloor && d.neg) {
		q.Add(q, bigOne) // away from zero
	}
	return decimal{neg: d.neg, coef: q}
}

// dfCeilFloor is ceil( ) or floor( ) in decfloat34: an integer with exponent 0. A number whose integer needs more
// than the 34 digits stays as it is.
func dfCeilFloor(fn unaryFn, d decimal) decimal {
	if d.exp > 0 && d.integerDigits() > decfloat34Format.digits {
		return d
	}
	return roundInteger(fn, d)
}

// dfTrunc is trunc( ) in decfloat34: a number without decimals stays as it is, exponent included.
func dfTrunc(d decimal) decimal {
	if d.exp >= 0 {
		return d
	}
	return roundInteger(fnTrunc, d)
}

// fracDecimal is d without its integer part, with the exponent of d. A zero is positive.
func fracDecimal(d decimal) decimal {
	if d.exp >= 0 {
		return decimal{coef: new(big.Int), exp: d.exp}
	}
	r := new(big.Int).Rem(d.coef, pow10(-d.exp))
	return decimal{neg: d.neg && r.Sign() != 0, coef: r, exp: d.exp}
}
