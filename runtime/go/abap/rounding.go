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
		mode = RoundingMode(roundingArgument(r.mode))
	}
	return num{d: c.round(r.rescale, x, r.precision, int(roundingArgument(r.n)), mode)}
}

// RoundingMode is the mode of round( ) or rescale( ), converted to i, after its check: a value that is none of the
// Round constants raises CX_SY_OPERATION_FAILURE.
func RoundingMode(mode int32) int32 {
	if mode < RoundCeiling || mode > RoundFloor {
		raise(errOperationFailure)
	}
	return mode
}

// RoundDecfloat34 is round( val = x dec = n ) or, with precision, round( val = x prec = n ) in a decfloat34
// calculation in compiled code, mode one of the Round constants, RoundHalfUp for commercial rounding. The arguments
// are in the order the generic path calculates them: x, then the mode (RoundingMode), then n.
func RoundDecfloat34(x Decimal, mode int32, precision bool, n int32) Decimal {
	return dfCalc().round(false, x, precision, int(n), mode)
}

// RescaleDecfloat34 is rescale( ) with the operands of RoundDecfloat34.
func RescaleDecfloat34(x Decimal, mode int32, precision bool, n int32) Decimal {
	return dfCalc().round(true, x, precision, int(n), mode)
}

// round is round( ) or, with rescale, rescale( ) of x, after dec or prec is checked.
func (c *calc) round(rescale bool, x decimal, precision bool, n int, mode int32) decimal {
	if precision && (n <= 0 || rescale && n > maxRescalePrecision) || !precision && n < minRoundingDec {
		raise(errOperationFailure)
	}
	if x.special() {
		// a NaN passes; an infinity passes round( ) with dec only
		if x.isInf() && (rescale || precision) {
			raise(errOperationFailure)
		}
		return x
	}
	switch {
	case rescale:
		return c.rescale(x, precision, n, mode)
	case precision:
		if digits := len(x.digits()); n < digits {
			x = roundTo(x, x.exp+digits-n, mode)
		}
	case x.exp < -n:
		x = roundTo(x, -n, mode)
	}
	return c.dfFit(x)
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

// extremeOf is nmax( ) or, with smallest, nmin( ) of values calculated already, in the order written, as
// extreme.eval picks it; above reports that v is above r.
func extremeOf[T any](smallest bool, above func(v, r T) bool, values []T) T {
	r := values[0]
	for k := len(values) - 1; k > 0; k-- {
		v := values[k]
		if smallest && above(r, v) || !smallest && above(v, r) {
			r = v
		}
	}
	return r
}

func aboveInt[T int32 | int64](v, r T) bool { return v > r }
func aboveF(v, r float64) bool              { return v > r }
func aboveDecfloat34(v, r Decimal) bool     { return compareCalculatedDecimal(v, r) > 0 }
func aboveP(v, r PInterim) bool             { return decCompare(v.dec(), r.dec()) > 0 }

// NmaxI is nmax( ) in an i calculation in compiled code, the arguments calculated in the order written; NminI and
// the functions of the other calculation types are the same.
func NmaxI(values ...int32) int32 { return extremeOf(false, aboveInt[int32], values) }
func NminI(values ...int32) int32 { return extremeOf(true, aboveInt[int32], values) }

func NmaxInt8(values ...int64) int64 { return extremeOf(false, aboveInt[int64], values) }
func NminInt8(values ...int64) int64 { return extremeOf(true, aboveInt[int64], values) }

func NmaxF(values ...float64) float64 { return extremeOf(false, aboveF, values) }
func NminF(values ...float64) float64 { return extremeOf(true, aboveF, values) }

func NmaxDecfloat34(values ...Decimal) Decimal { return extremeOf(false, aboveDecfloat34, values) }
func NminDecfloat34(values ...Decimal) Decimal { return extremeOf(true, aboveDecfloat34, values) }

// Nmax is nmax( ) in a p calculation; the arguments keep their scale.
func (PCalc) Nmax(values ...PInterim) PInterim { return extremeOf(false, aboveP, values) }

// Nmin is nmin( ) in a p calculation.
func (PCalc) Nmin(values ...PInterim) PInterim { return extremeOf(true, aboveP, values) }
