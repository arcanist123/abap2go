package abap

// The time stamp functions utclong_add( ), utclong_diff( ) and utclong_current( ), see docs/spec/functions.md,
// "Time stamps". A Utclong is 0 for the initial value, else 1 plus the ticks of 100 ns since 0001-01-01 00:00:00; the
// initial value is taken as the smallest stamp, 0 ticks.

import (
	"math/big"
	"time"
)

const (
	ticksPerHour   = 3600 * ticksPerSecond
	ticksPerMinute = 60 * ticksPerSecond
	maxTicks       = int64(maxUtclong) - 1 // 9999-12-31 23:59:59.9999999
)

// ticksOf is the number of ticks of a stamp, the initial value being the smallest.
func ticksOf(u Utclong) int64 {
	if u == 0 {
		return 0
	}
	return int64(u) - 1
}

// stampStep adds n units of the given number of ticks to t, which must stay within 0 to maxTicks.
func stampStep(t, n, unit int64) (int64, bool) {
	switch {
	case n > 0:
		if n > (maxTicks-t)/unit {
			return t, false
		}
	case n < 0:
		if n < -(t / unit) {
			return t, false
		}
	}
	return t + n*unit, true
}

// secondsTicks is a number of seconds as ticks, rounded half away from zero at the seventh decimal; ok is false for
// an infinity, a NaN and a value beyond any stamp.
func secondsTicks(v Decfloat) (ticks int64, ok bool) {
	d := v.decimal()
	if d.special() {
		return 0, false
	}
	if d.coef.Sign() == 0 {
		return 0, true
	}
	digits := len(d.digits())
	shift := d.exp + 7 // the power of ten the coefficient is to be multiplied with
	var n *big.Int
	switch {
	case shift >= 0:
		if shift+digits > 19 {
			return 0, false
		}
		n = new(big.Int).Mul(d.coef, pow10(shift))
	case -shift > digits:
		return 0, true
	default:
		q, r := new(big.Int).QuoRem(d.coef, pow10(-shift), new(big.Int))
		if r.Lsh(r, 1).Cmp(pow10(-shift)) >= 0 {
			q.Add(q, bigOne)
		}
		n = q
	}
	if !n.IsInt64() || n.Int64() > maxTicks {
		return 0, false
	}
	ticks = n.Int64()
	if d.neg {
		ticks = -ticks
	}
	return ticks, true
}

// UtclongAdd is utclong_add( val = v days = … hours = … minutes = … seconds = … ). The days and hours are converted
// to i, the minutes to int8, the seconds to decfloat34 and rounded to seven decimals. Each given argument in turn,
// in this order whatever the order in the source, is converted and added; the conversion error or, for a stamp
// before 0001-01-01 or beyond 9999-12-31, CX_SY_ARITHMETIC_OVERFLOW is raised at the first argument that fails.
// A result in the last second of 9999-12-31 is the largest stamp. The result is never the initial value.
func UtclongAdd(v Utclong, days, hours, minutes, seconds IntArgument) (Utclong, error) {
	t := ticksOf(v)
	steps := []struct {
		a    IntArgument
		dst  Type
		unit int64
	}{{days, TypeI, ticksPerDay}, {hours, TypeI, ticksPerHour}, {minutes, TypeInt8, ticksPerMinute}}
	for _, s := range steps {
		if !s.a.Given {
			continue
		}
		c, err := Convert(s.a.Type, s.a.Value, s.dst)
		if err != nil {
			return 0, err
		}
		var n int64
		if s.dst == TypeI {
			n = int64(c.(int32))
		} else {
			n = c.(int64)
		}
		var ok bool
		if t, ok = stampStep(t, n, s.unit); !ok {
			return 0, errArithmeticOverflow
		}
	}
	if seconds.Given {
		c, err := Convert(seconds.Type, seconds.Value, TypeDecfloat34)
		if err != nil {
			return 0, err
		}
		n, ok := secondsTicks(c.(Decfloat))
		if !ok {
			return 0, errArithmeticOverflow
		}
		if t, ok = stampStep(t, n, 1); !ok {
			return 0, errArithmeticOverflow
		}
	}
	if t > maxTicks-ticksPerSecond {
		t = maxTicks
	}
	return Utclong(t + 1), nil
}

// MustUtclongAdd is utclong_add( ) for generated code: an argument not given is IntArgument{}; an error panics.
func MustUtclongAdd(v Utclong, days, hours, minutes, seconds IntArgument) Utclong {
	r, err := UtclongAdd(v, days, hours, minutes, seconds)
	if err != nil {
		panic(err)
	}
	return r
}

// UtclongDiff is utclong_diff( high = a low = b ): the exact difference in seconds as a decfloat34, positive if a is
// later, with the fraction as short as it can be written and no exponent above 0 (86400 and 0.1, not 8.64E+4).
func UtclongDiff(high, low Utclong) Decfloat {
	n := ticksOf(high) - ticksOf(low)
	d := decimal{coef: new(big.Int), exp: -7}
	if n < 0 {
		d.neg, n = true, -n
	}
	d.coef.SetInt64(n)
	for d.exp < 0 && n%10 == 0 && n != 0 {
		n /= 10
		d.exp++
	}
	if n == 0 {
		d.exp, d.neg = 0, false
	}
	d.coef.SetInt64(n)
	return decfloatFromDecimal(d)
}

// now is the clock of UtclongCurrent, replaced in the tests.
var now = time.Now

// UtclongCurrent is utclong_current( ): the system time as a stamp, in microseconds.
func UtclongCurrent() Utclong {
	t := now().UTC()
	secs := int64(dayNumber(1970, 1, 1))*86400 + t.Unix()
	return Utclong(secs*ticksPerSecond + int64(t.Nanosecond()/1000)*10 + 1)
}
