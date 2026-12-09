package abap

// round( ), rescale( ), nmax( ) and nmin( ) (docs/spec/calculation.md, "Functions").

import "math/big"

// The rounding rules of round( ) and rescale( ), the values of the ROUND_ constants of CL_ABAP_MATH.
const (
	RoundCeiling  int32 = 0
	RoundUp       int32 = 1
	RoundHalfUp   int32 = 2
	RoundHalfEven int32 = 3
	RoundHalfDown int32 = 4
	RoundDown     int32 = 5
	RoundFloor    int32 = 6
)

// The limits of the arguments of round( ) and rescale( ).
const (
	minRoundingDec      = -6144
	maxRescalePrecision = 34
)

type rounding struct {
	rescale   bool
	x         Expr
	precision bool // prec = n instead of dec = n
	n, mode   Expr // mode is nil for commercial rounding
}

// Round is round( val = x dec = n ) or, with precision, round( val = x prec = n ): a rounding function, which makes
// the calculation type decfloat34. n and mode do not count for it; mode is the rounding rule, one of the Round
// constants, or nil for commercial rounding.
func Round(x Expr, precision bool, n, mode Expr) Expr {
	return rounding{x: x, precision: precision, n: n, mode: mode}
}

// Rescale is rescale( val = x dec = n ) or, with precision, rescale( val = x prec = n ), with the operands of Round.
func Rescale(x Expr, precision bool, n, mode Expr) Expr {
	return rounding{rescale: true, x: x, precision: precision, n: n, mode: mode}
}

func (r rounding) scan(s *scanState) {
	r.x.scan(s)
	s.add(TypeDecfloat34, false)
}

// eval calculates val, then converts and checks mode, then dec or prec.
func (r rounding) eval(c *calc) num {
	x := r.x.eval(c).d
	mode := RoundHalfUp
	if r.mode != nil {
		if mode = roundingArgument(r.mode); mode < RoundCeiling || mode > RoundFloor {
			raise(errOperationFailure)
		}
	}
	n := int(roundingArgument(r.n))
	if r.precision && (n <= 0 || r.rescale && n > maxRescalePrecision) || !r.precision && n < minRoundingDec {
		raise(errOperationFailure)
	}
	if x.special() {
		// a NaN passes; an infinity passes round( ) with dec only
		if x.isInf() && (r.rescale || r.precision) {
			raise(errOperationFailure)
		}
		return num{d: x}
	}
	switch {
	case r.rescale:
		return num{d: c.rescale(x, r.precision, n, mode)}
	case r.precision:
		if digits := len(x.digits()); n < digits {
			x = roundTo(x, x.exp+digits-n, mode)
		}
	case x.exp < -n:
		x = roundTo(x, -n, mode)
	}
	return num{d: c.dfFit(x)}
}

// roundingArgument is dec, prec or mode as an i: a data object is converted, with the exceptions of the conversion,
// an expression is calculated on its own.
func roundingArgument(e Expr) int32 {
	if o, ok := e.(operand); ok {
		return mustConvert(o.t, o.v, TypeI).(int32)
	}
	return integerArgument(e)
}

// rescale gives x the exponent that dec = n or prec = n asks for: it rounds where the exponent grows and appends
// zeros where it shrinks. The places of the mantissa are counted against that exponent, also where decfloat34 has no
// such exponent, and more than 34 raise CX_SY_OPERATION_FAILURE; a zero has one place. Within 34 places, an exponent
// below the smallest one is the smallest one, and one above the largest is written out to the largest.
func (c *calc) rescale(x decimal, precision bool, n int, mode int32) decimal {
	lo, hi := decfloat34Format.minExp, decfloat34Format.maxExp
	exp := -n // the exponent asked for, also the position to round at
	if precision {
		exp = x.exp + len(x.digits()) - n
	}
	if x.exp < exp {
		x = roundTo(x, exp, mode)
	}
	if x.coef.Sign() != 0 && x.exp > exp && x.exp-exp+len(x.digits()) > decfloat34Format.digits {
		raise(errOperationFailure)
	}
	exp = min(max(exp, lo), hi)
	switch {
	case x.coef.Sign() == 0:
		return decimal{neg: x.neg, coef: new(big.Int), exp: exp}
	case x.exp <= exp:
		return c.dfFit(x)
	case x.exp-exp+len(x.digits()) > decfloat34Format.digits:
		c.dfFit(x) // a value rounded up beyond the largest number overflows, as any result out of range
		raise(errOperationFailure)
	}
	return c.dfFit(decimal{neg: x.neg, coef: new(big.Int).Mul(x.coef, pow10(x.exp-exp)), exp: exp})
}

// roundTo rounds d, whose exponent is below exp, to a multiple of 10^exp by the rule of mode. A zero keeps the sign.
func roundTo(d decimal, exp int, mode int32) decimal {
	shift := exp - d.exp
	q, rest := new(big.Int), new(big.Int)
	half := -1 // what is cut off, compared with one half
	if shift > len(d.digits()) {
		rest.Set(d.coef) // less than a tenth
	} else {
		div := pow10(shift)
		q.QuoRem(d.coef, div, rest)
		half = new(big.Int).Lsh(rest, 1).Cmp(div)
	}
	var away bool // from zero
	if rest.Sign() != 0 {
		switch mode {
		case RoundCeiling:
			away = !d.neg
		case RoundUp:
			away = true
		case RoundHalfUp:
			away = half >= 0
		case RoundHalfEven:
			away = half > 0 || half == 0 && q.Bit(0) == 1
		case RoundHalfDown:
			away = half > 0
		case RoundFloor:
			away = d.neg
		}
	}
	if away {
		q.Add(q, bigOne)
	}
	return decimal{neg: d.neg, coef: q, exp: exp}
}

type extreme struct {
	smallest bool
	args     []Expr
}

// Nmax is nmax( val1 = ... val2 = ... ): the largest of two to nine arguments, given in the order they are written in.
func Nmax(args ...Expr) Expr { return extreme{args: args} }

// Nmin is nmin( val1 = ... val2 = ... ), the smallest argument, as Nmax.
func Nmin(args ...Expr) Expr { return extreme{smallest: true, args: args} }

func (e extreme) scan(s *scanState) {
	for _, a := range e.args {
		a.scan(s)
	}
}

// eval calculates every argument, in the order written, and gives the largest (or smallest) as it is, with its
// scale. It holds the first argument and compares the others with the one held from the last to the second, so of
// equal values the first one wins, and otherwise the last one.
func (e extreme) eval(c *calc) num {
	values := make([]num, len(e.args))
	for k, a := range e.args {
		values[k] = a.eval(c)
	}
	r := values[0]
	for k := len(values) - 1; k > 0; k-- {
		if e.replaces(c.ct, r, values[k]) {
			r = values[k]
		}
	}
	return r
}

// replaces reports that v takes the place of r, as the comparison of two arithmetic operands tells (compareNum,
// docs/spec/special_values.md, "Comparisons"). An f NaN is above nothing, so the argument held so far stays.
func (e extreme) replaces(ct CalcType, r, v num) bool {
	if e.smallest {
		r, v = v, r // v is below r where r is above v
	}
	switch ct {
	case CalcI, CalcInt8:
		return v.i > r.i
	case CalcF:
		return v.f > r.f
	case CalcDecfloat34:
		return compareCalculatedDecimal(v.d, r.d) > 0
	}
	return decCompare(v.p.dec(), r.p.dec()) > 0
}
