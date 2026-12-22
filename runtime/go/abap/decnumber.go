// exp, ln and log10 in decimal floating point, ported from IBM's decNumber library (decExpOp, decLnOp and
// decNumberLog10 of decNumber.c, version 3.68), in the settings of IEEE 754 decimal128.
//
// A result is almost always correctly rounded, but not in every case: the error stays below one unit in the last
// place. Which cases differ follows from the precision and the rounding of every step, so the port keeps each of
// them, trailing zeros included, as they decide when a series ends.
//
// Copyright (c) 1995-2009 International Business Machines Corporation and others
// All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, and/or sell copies of the Software, and to permit
// persons to whom the Software is furnished to do so, provided that the above copyright notice(s) and this
// permission notice appear in all copies of the Software and that both the above copyright notice(s) and this
// permission notice appear in supporting documentation.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO
// THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF THIRD PARTY RIGHTS. IN
// NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL
// INDIRECT OR CONSEQUENTIAL DAMAGES, OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER
// IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
// PERFORMANCE OF THIS SOFTWARE.
//
// Except as contained in this notice, the name of a copyright holder shall not be used in advertising or otherwise
// to promote the sale, use or other dealings in this Software without prior written authorization of the copyright
// holder.

package abap

import "math/big"

// dnContext is the part of a decContext the two functions use. Rounding is always half even.
type dnContext struct {
	digits     int  // precision
	emax, emin int  // limits of the adjusted exponent
	clamp      bool // the exponent of the last digit is at most emax - digits + 1
}

// dnStatus collects what decides the course of a calculation.
type dnStatus struct{ overflow, underflow bool }

// dn is a finite decimal floating point number or an infinity. coef is not negative and never modified.
type dn struct {
	neg  bool
	coef *big.Int
	exp  int
	inf  bool
}

func dnInt(v int64) dn {
	x := dn{coef: big.NewInt(v)}
	if v < 0 {
		x.neg = true
		x.coef.Neg(x.coef)
	}
	return x
}

func (x dn) isZero() bool { return !x.inf && x.coef.Sign() == 0 }

// digits is the number of digits of the coefficient, 1 for zero.
func (x dn) digits() int { return dnDigits(x.coef) }

func dnDigits(c *big.Int) int {
	if c.Sign() == 0 {
		return 1
	}
	// 0.30102999 is just below log10(2), so n is the number of digits or one less
	n := int(float64(c.BitLen()-1)*0.30102999) + 1
	if c.Cmp(pow10(n)) >= 0 {
		n++
	}
	return n
}

// top is the exponent of the digit after the leading one.
func (x dn) top() int { return x.exp + x.digits() }

// dnRound fits the number (-1)^neg * coef * 10^exp into the context, rounded half even once: to its precision or,
// below its normal range, to the last place of its subnormal numbers. sticky says that something is left out below
// the last digit of coef.
func dnRound(neg bool, coef *big.Int, exp int, sticky bool, set dnContext, st *dnStatus) dn {
	tiny := set.emin - set.digits + 1 // the lowest exponent of the last digit
	top := set.emax
	if set.clamp {
		top = set.emax - set.digits + 1
	}
	if coef.Sign() == 0 && !sticky {
		return dn{neg: neg, coef: coef, exp: min(max(exp, tiny), top)}
	}
	n := dnDigits(coef)
	subnormal := exp+n-1 < set.emin
	inexact := sticky
	if drop := max(n-set.digits, tiny-exp, 0); drop > 0 {
		var q *big.Int
		half := -1 // the part dropped against half a unit of the last place kept
		if drop > n {
			q = new(big.Int)
			inexact = inexact || coef.Sign() != 0
		} else {
			div := pow10(drop)
			var m *big.Int
			q, m = new(big.Int).QuoRem(coef, div, new(big.Int))
			inexact = inexact || m.Sign() != 0
			half = m.Lsh(m, 1).Cmp(div)
		}
		if half > 0 || half == 0 && (sticky || q.Bit(0) == 1) {
			q.Add(q, bigOne)
			if dnDigits(q) > set.digits {
				q.Quo(q, bigTen) // 99..9 became 100..0
				drop++
			}
		}
		coef = q
		exp += drop
	}
	if subnormal && inexact {
		st.underflow = true
	}
	if coef.Sign() == 0 {
		return dn{neg: neg, coef: coef, exp: min(max(exp, tiny), top)}
	}
	if exp+dnDigits(coef)-1 > set.emax {
		st.overflow = true
		return dn{neg: neg, coef: new(big.Int), inf: true}
	}
	if exp > top {
		coef = new(big.Int).Mul(coef, pow10(exp-top))
		exp = top
	}
	return dn{neg: neg, coef: coef, exp: exp}
}

// dnAdd is a + b.
func dnAdd(a, b dn, set dnContext, st *dnStatus) dn {
	if a.inf {
		return a
	}
	if b.inf {
		return b
	}
	exp := min(a.exp, b.exp)
	aligned := func(x dn) *big.Int {
		c := new(big.Int).Mul(x.coef, pow10(x.exp-exp))
		if x.neg {
			c.Neg(c)
		}
		return c
	}
	sum := aligned(a)
	sum.Add(sum, aligned(b))
	neg := sum.Sign() < 0 || sum.Sign() == 0 && a.neg && b.neg
	return dnRound(neg, sum.Abs(sum), exp, false, set, st)
}

// dnMultiply is a * b.
func dnMultiply(a, b dn, set dnContext, st *dnStatus) dn {
	neg := a.neg != b.neg
	if a.inf || b.inf {
		return dn{neg: neg, coef: new(big.Int), inf: true}
	}
	return dnRound(neg, new(big.Int).Mul(a.coef, b.coef), a.exp+b.exp, false, set, st)
}

// dnDivide is a / b for a non-zero finite b, correctly rounded. An exact quotient has no trailing zeros beyond the
// ideal exponent, that of a less that of b.
func dnDivide(a, b dn, set dnContext, st *dnStatus) dn {
	neg := a.neg != b.neg
	ideal := a.exp - b.exp
	if a.coef.Sign() == 0 {
		return dnRound(neg, a.coef, ideal, false, set, st)
	}
	shift := max(0, set.digits+1+dnDigits(b.coef)-dnDigits(a.coef))
	q, m := new(big.Int).QuoRem(new(big.Int).Mul(a.coef, pow10(shift)), b.coef, new(big.Int))
	exp := ideal - shift
	if m.Sign() == 0 {
		for exp < ideal {
			t, r := new(big.Int).QuoRem(q, bigTen, new(big.Int))
			if r.Sign() != 0 {
				break
			}
			q = t
			exp++
		}
	}
	return dnRound(neg, q, exp, m.Sign() != 0, set, st)
}

// The context of the terms of the series of exp (tset) and of its divisor (dset).
var dnDivisorContext = dnContext{digits: 16, emax: 384, emin: -383, clamp: true}

// dnMinEmin is the lowest emin a context can have.
const dnMinEmin = -999999999

// dnExp is e ** x in the context set, which has no limit below 9 digits. The status says whether the result is out of
// range.
//
// After Hull and Abrham: exp(x) = exp(x / 10^h) ** (10^h), with x scaled to at most 0.1 where possible, the series of
// that exponential summed at twice the working precision and the power taken by squaring.
func dnExp(x dn, set dnContext, st *dnStatus) dn {
	if x.inf {
		if x.neg {
			return dnInt(0)
		}
		return x
	}
	if x.coef.Sign() == 0 {
		return dnInt(1)
	}
	// a tiny x gives 1, inexact: 4E-digits at most, a digit less for a negative x
	limit := -set.digits
	if x.neg {
		limit--
	}
	if x.top() <= limit+1 && (x.top() <= limit || dnAtMostFour(x, limit)) {
		return dn{coef: new(big.Int).Set(pow10(set.digits - 1)), exp: -(set.digits - 1)}
	}
	aset := dnContext{emax: set.emax, emin: set.emin}
	h := x.top()
	var a dn
	var p int
	if h > 8 { // certain to overflow or to underflow: a power of 2 or of 0.02 that does
		a = dnInt(2)
		if x.neg {
			a.exp = -2
		}
		h = 8
		p = 9
	} else {
		lever := 0
		if x.digits() > 8 {
			lever = 1
		}
		lever = min(8-h, lever)
		use := -x.digits() - lever
		h += lever
		if h < 0 {
			use += h
			h = 0
		}
		scaled := dn{neg: x.neg, coef: x.coef, exp: use}
		p = max(scaled.digits(), set.digits) + h + 2
		aset.digits = 2 * p
		tset := dnContext{digits: p, emax: dnDivisorContext.emax, emin: dnMinEmin, clamp: true}
		var ignore dnStatus
		t := scaled
		a = dnInt(1)
		d := dnInt(2)
		for {
			a = dnAdd(a, t, aset, st)
			t = dnMultiply(t, scaled, tset, &ignore)
			t = dnDivide(t, d, tset, &ignore)
			// the term cannot affect a result of p digits any more, and the sum has full precision
			if a.top() >= t.top()+p+1 && a.digits() >= p {
				break
			}
			d = dnAdd(d, dnInt(1), dnDivisorContext, &ignore)
		}
	}
	if h > 0 { // a ** (10^h)
		aset.digits = p + 2
		n := int32(1)
		for range h {
			n *= 10
		}
		t := dnInt(1)
		seen := false
		for i := 1; ; i++ {
			if st.overflow || st.underflow {
				if st.overflow || t.isZero() {
					break
				}
			}
			n <<= 1
			if n < 0 {
				seen = true
				t = dnMultiply(t, a, aset, st)
			}
			if i == 31 {
				break
			}
			if !seen {
				continue
			}
			t = dnMultiply(t, t, aset, st)
		}
		a = t
	}
	if a.inf {
		return a
	}
	return dnRound(a.neg, a.coef, a.exp, a.coef.Sign() != 0, set, st)
}

// dnAtMostFour tells whether abs(x) <= 4E+e, for an x whose leading digit has the exponent e.
func dnAtMostFour(x dn, e int) bool {
	four := big.NewInt(4)
	if x.exp >= e {
		return new(big.Int).Mul(x.coef, pow10(x.exp-e)).Cmp(four) <= 0
	}
	return x.coef.Cmp(four.Mul(four, pow10(e-x.exp))) <= 0
}

// dnLnTable holds an estimate of ln(f) for the first two digits of f from 0.10 to 0.99: the coefficient in the upper
// bits, in the lower two the exponent, as -c * 10^(-e-3).
var dnLnTable = [90]uint16{9016, 8652, 8316, 8008, 7724, 7456, 7208,
	6972, 6748, 6540, 6340, 6148, 5968, 5792, 5628, 5464, 5312,
	5164, 5020, 4884, 4748, 4620, 4496, 4376, 4256, 4144, 4032,
	39233, 38181, 37157, 36157, 35181, 34229, 33297, 32389, 31501, 30629,
	29777, 28945, 28129, 27329, 26545, 25777, 25021, 24281, 23553, 22837,
	22137, 21445, 20769, 20101, 19445, 18801, 18165, 17541, 16925, 16321,
	15721, 15133, 14553, 13985, 13421, 12865, 12317, 11777, 11241, 10717,
	10197, 9685, 9177, 8677, 8185, 7697, 7213, 6737, 6269, 5801,
	5341, 4889, 4437, 39930, 35534, 31186, 26886, 22630, 18418, 14254,
	10130, 6046, 20055}

// ln(2) and ln(10) with 40 digits, which the library takes as they are.
var (
	dnLn2  = dnDigitsAt("6931471805599453094172321214581765680755", -40)
	dnLn10 = dnDigitsAt("2302585092994045684017991454684364207601", -39)
)

func dnDigitsAt(digits string, exp int) dn {
	c, ok := new(big.Int).SetString(digits, 10)
	if !ok {
		panic("not a number: " + digits)
	}
	return dn{coef: c, exp: exp}
}

// dnLn is the natural logarithm of a positive finite x in the context set, of at most 40 digits.
//
// Newton's iteration a = a + x * exp(-a) - 1 from an estimate of four digits, the precision doubled with every step.
func dnLn(x dn, set dnContext) dn {
	var ignore dnStatus
	if x.exp == 0 && x.coef.IsInt64() {
		switch x.coef.Int64() {
		case 10:
			return dnRound(false, dnLn10.coef, dnLn10.exp, false, set, &ignore)
		case 2:
			return dnRound(false, dnLn2.coef, dnLn2.exp, false, set, &ignore)
		}
	}
	p := max(x.digits(), set.digits, 7) + 2
	estimate := dnContext{digits: 16, emax: 384, emin: -383, clamp: true}
	// x = f * 10^r with 0.1 <= f < 1: ln(x) = ln(f) + ln(10) * r
	a := dnMultiply(dnInt(int64(x.top())), dn{coef: big.NewInt(2302585), exp: -6}, estimate, &ignore)
	first := x.coef // the first two digits, cut off
	if n := x.digits(); n > 2 {
		first = new(big.Int).Quo(first, pow10(n-2))
	}
	t := int(first.Int64())
	if t < 10 {
		t *= 10
	}
	v := int(dnLnTable[t-10])
	a = dnAdd(a, dn{neg: true, coef: big.NewInt(int64(v >> 2)), exp: -(v & 3) - 3}, estimate, &ignore)

	aset := dnContext{emax: set.emax, emin: set.emin}
	bset := dnContext{emax: 2 * 999999, emin: -2 * 999999}
	minusOne := dnInt(-1)
	pp := 9
	aset.digits = pp
	bset.digits = pp + x.digits()
	for {
		// b = x * exp(-a) - 1, in the wider precision
		minus := a
		minus.neg = !a.neg
		b := dnExp(minus, bset, &dnStatus{})
		b = dnMultiply(b, x, bset, &ignore)
		b = dnAdd(b, minusOne, bset, &ignore)
		if b.isZero() || a.top() >= b.top()+set.digits+1 {
			if a.digits() == p {
				break
			}
			if a.isZero() {
				if dnIsOne(x) {
					a.exp = 0 // exact 0
				}
				break
			}
			if b.isZero() {
				b.exp = a.exp - p // pads a to its full length
			}
		}
		a = dnAdd(a, b, aset, &ignore)
		if pp == p {
			continue
		}
		pp = min(2*pp, p)
		aset.digits = pp
		bset.digits = pp + x.digits()
	}
	return dnRound(a.neg, a.coef, a.exp, a.coef.Sign() != 0, set, &ignore)
}

// dnMaxMath is DEC_MAX_MATH, the limit of the exponents of the working contexts of the mathematical functions.
const dnMaxMath = 999999

// dnLog10 is the logarithm to base 10 of a positive finite x in the context set, of at most 40 digits: an exact power
// of ten gives its exponent as an integer, any other x ln(x) / ln(10), each in a working context with a few more
// digits and the final quotient in one with the digits of set and the wide limits of the working contexts.
func dnLog10(x dn, set dnContext) dn {
	var st dnStatus
	n := x.digits()
	if q, m := new(big.Int).QuoRem(x.coef, pow10(n-1), new(big.Int)); m.Sign() == 0 && q.Cmp(bigOne) == 0 {
		e := dnInt(int64(x.exp + n - 1))
		return dnRound(e.neg, e.coef, 0, false, set, &st)
	}
	work := dnContext{digits: max(n+6, set.digits) + 3, emax: dnMaxMath, emin: -dnMaxMath}
	a := dnLn(x, work)
	if a.isZero() {
		return a
	}
	work.digits = set.digits + 3
	b := dnLn(dnInt(10), work)
	work.digits = set.digits
	return dnDivide(a, b, work, &st)
}

// dnIsOne tells whether a positive x is 1.
func dnIsOne(x dn) bool { return x.exp <= 0 && x.coef.Cmp(pow10(-x.exp)) == 0 }

var decimal128Context = dnContext{digits: 34, emax: 6144, emin: -6143, clamp: true}

// dfExp is exp( a ) in decfloat34 for a finite a, with false where it overflows.
func dfExp(a decimal) (decimal, bool) {
	var st dnStatus
	r := dnExp(dn{neg: a.neg, coef: a.coef, exp: a.exp}, decimal128Context, &st)
	if r.inf {
		return decimal{}, false
	}
	return decimal{neg: r.neg, coef: new(big.Int).Set(r.coef), exp: r.exp}, true
}

// dfLn is log( a ) in decfloat34 for a finite a above 0.
func dfLn(a decimal) decimal {
	r := dnLn(dn{coef: a.coef, exp: a.exp}, decimal128Context)
	return decimal{neg: r.neg, coef: new(big.Int).Set(r.coef), exp: r.exp}
}

// dfLog10 is log10( a ) in decfloat34 for a finite a above 0.
func dfLog10(a decimal) decimal {
	r := dnLog10(dn{coef: a.coef, exp: a.exp}, decimal128Context)
	return decimal{neg: r.neg, coef: new(big.Int).Set(r.coef), exp: r.exp}
}
