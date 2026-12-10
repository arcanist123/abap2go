package abap

// The interim results of a p calculation without allocation (docs/p_arithmetic.md). In the first run of a p
// calculation (31 digits, docs/spec/calculation.md) every interim result has at most 31 significant digits, so its
// coefficient fits 128 bits; sums, products and quotients are calculated in 256 bits on the stack. An operation whose
// operands are too far apart for 256 bits, a quotient with a divisor beyond 64 bits and every operation of the second
// run (63 digits) go through the big.Int arithmetic of calc.go instead, which stays the reference: both give the same
// result for every operand (pinterim_test.go).

import (
	"math/big"
	"math/bits"
)

// PInterim is an interim result of a p calculation: (-1)^neg * coef * 10^exp. The coefficient is hi:lo, or wide when
// it needs more than 128 bits, which only the second run with 63 digits gives.
type PInterim struct {
	hi, lo uint64
	exp    int32
	neg    bool
	wide   *big.Int
}

func (x PInterim) u() u256 { return u256{x.lo, x.hi} }

func (x PInterim) isZero() bool { return x.wide == nil && x.hi|x.lo == 0 }

// zeroOperand is x as an operand of a p operation: a zero with more than 14 decimals counts with none (pZeroOperand).
func (x PInterim) zeroOperand() PInterim {
	if x.isZero() && x.exp < -14 {
		return PInterim{}
	}
	return x
}

// dec is x as a decimal of the big.Int arithmetic.
func (x PInterim) dec() decimal {
	c := x.wide
	if c == nil {
		c = new(big.Int).SetUint64(x.hi)
		if x.hi != 0 {
			c.Lsh(c, 64)
		}
		c.Or(c, new(big.Int).SetUint64(x.lo))
	}
	return decimal{neg: x.neg, coef: c, exp: int(x.exp)}
}

// pinterimOf is d, a finite decimal, as an interim result.
func pinterimOf(d decimal) PInterim {
	x := PInterim{neg: d.neg, exp: int32(d.exp)}
	if int(x.exp) != d.exp {
		panic("abap: the exponent of a p interim result is out of range")
	}
	if d.coef.BitLen() > 128 {
		x.wide = d.coef
		return x
	}
	if bits.UintSize == 64 {
		w := d.coef.Bits()
		if len(w) > 0 {
			x.lo = uint64(w[0])
		}
		if len(w) > 1 {
			x.hi = uint64(w[1])
		}
		return x
	}
	x.lo = new(big.Int).And(d.coef, new(big.Int).SetUint64(^uint64(0))).Uint64()
	x.hi = new(big.Int).Rsh(d.coef, 64).Uint64()
	return x
}

// interim is an interim result of at most 128 bits.
func interim(neg bool, v u256, exp int) PInterim {
	return PInterim{hi: v[1], lo: v[0], exp: int32(exp), neg: neg}
}

// fit31 is pFit in the first run: v * 10^exp rounded to 31 significant digits, half away from zero; more than 31
// digits before the point restart the calculation with 63 digits. Zero has no sign and no decimals.
func fit31(neg bool, v u256, exp int) PInterim {
	if v.isZero() {
		return PInterim{}
	}
	n := v.digits()
	if n > 31 {
		v, exp = round31(v, n, exp)
		n = 31
	}
	if exp+n > 31 {
		panic(needMoreDigits{})
	}
	return interim(neg, v, exp)
}

// fit64 is fit31 of a coefficient of 64 bits, which has at most 20 digits and so is never rounded.
func fit64(neg bool, u uint64, exp int) PInterim {
	if u == 0 {
		return PInterim{}
	}
	if exp+digits64(u) > 31 {
		panic(needMoreDigits{})
	}
	return PInterim{lo: u, exp: int32(exp), neg: neg}
}

// digits64 is the number of decimal digits of u, 0 for zero.
func digits64(u uint64) int {
	n := bits.Len64(u) * 1233 >> 12
	if n < len(pow10u64) && u >= pow10u64[n] {
		n++
	}
	return n
}

// tz64 is the number of zeros a non-zero u ends in.
func tz64(u uint64) int {
	n := 0
	for u%10 == 0 {
		u /= 10
		n++
	}
	return n
}

// round31 is roundSignificant(31) of v, which has n > 31 digits: rounded half away from zero, a carry into a 32nd
// digit dropped into the exponent.
func round31(v u256, n, exp int) (u256, int) {
	v = v.roundPow10(n - 31)
	exp += n - 31
	if v.cmp(pow10u[31]) >= 0 {
		v, _ = v.divSmall(10)
		exp++
	}
	return v, exp
}

// tz is the number of zeros a non-zero coefficient ends in.
func (x PInterim) tz() int {
	if x.lo&1 == 1 {
		return 0
	}
	n := 0
	if x.hi == 0 {
		for u := x.lo; u%10 == 0; u /= 10 {
			n++
		}
		return n
	}
	v := x.u()
	for {
		q, r := v.divSmall(10)
		if r != 0 {
			return n
		}
		v = q
		n++
	}
}

// sum31 is a + b in the first run (pSum), false when the operands are too far apart for 256 bits.
func sum31(a, b PInterim) (PInterim, bool) {
	a, b = a.zeroOperand(), b.zeroOperand()
	e := int(min(a.exp, b.exp))
	da, db := int(a.exp)-e, int(b.exp)-e
	if da > 45 || db > 45 {
		return PInterim{}, false
	}
	if a.hi|b.hi == 0 && da < 20 && db < 20 {
		// the 64-bit lane
		xh, x := bits.Mul64(a.lo, pow10u64[da])
		yh, y := bits.Mul64(b.lo, pow10u64[db])
		if xh|yh == 0 {
			var s uint64
			neg := a.neg
			var c uint64
			if a.neg == b.neg {
				s, c = bits.Add64(x, y, 0)
			} else if x >= y {
				s = x - y
			} else {
				s, neg = y-x, b.neg
			}
			if c == 0 {
				if s == 0 {
					if a.exp != b.exp && e < -14 {
						return PInterim{exp: int32(e)}, true
					}
					return PInterim{}, true
				}
				return fit64(neg, s, e), true
			}
		}
	}
	x, _ := a.u().mulPow10(da)
	y, _ := b.u().mulPow10(db)
	var s u256
	neg := a.neg
	if a.neg == b.neg {
		s = x.add(y)
	} else {
		switch x.cmp(y) {
		case 1:
			s = x.sub(y)
		case -1:
			s, neg = y.sub(x), b.neg
		}
	}
	if s.isZero() {
		if a.exp != b.exp && e < -14 {
			return PInterim{exp: int32(e)}, true // the zero keeps the larger number of decimals (pSum)
		}
		return PInterim{}, true
	}
	return fit31(neg, s, e), true
}

// product31 is a * b in the first run with the scale of pProduct.
func product31(a, b PInterim) PInterim {
	a, b = a.zeroOperand(), b.zeroOperand()
	if a.isZero() || b.isZero() {
		return PInterim{}
	}
	exp := int(a.exp) + int(b.exp)
	if a.hi|b.hi == 0 {
		// the 64-bit lane
		if hi, lo := bits.Mul64(a.lo, b.lo); hi == 0 {
			pairs := max(0, (tz64(a.lo)+1)/2+(tz64(b.lo)+1)/2-1)
			pairs = min(pairs, max(0, (-exp+1)/2))
			if pairs == 0 {
				if h, l := bits.Mul64(lo, 10); h == 0 {
					return fit64(a.neg != b.neg, l, exp-1)
				}
			} else if shift := 2*pairs - 1; shift < 20 {
				return fit64(a.neg != b.neg, lo/pow10u64[shift], exp+shift)
			}
		}
	}
	p := mul128(a.u(), b.u())
	pairs := max(0, (a.tz()+1)/2+(b.tz()+1)/2-1)
	pairs = min(pairs, max(0, (-exp+1)/2))
	if shift := 1 - 2*pairs; shift >= 0 {
		p, _ = p.mulSmall(10) // shift is 1: no pairs of zeros
		exp--
	} else {
		p, _ = p.divPow10(-shift) // the zeros of the operands, so nothing is lost
		exp -= shift
	}
	return fit31(a.neg != b.neg, p, exp)
}

// quotient31 is a / b in the first run (pOp with OpDivide), false for a divisor beyond 64 bits.
func quotient31(a, b PInterim) (PInterim, bool) {
	a, b = a.zeroOperand(), b.zeroOperand()
	if a.isZero() {
		return PInterim{}, true
	}
	if b.isZero() {
		raise(errZerodivide)
	}
	if b.hi != 0 {
		return PInterim{}, false
	}
	// decQuotient with 31 digits. A quotient of the coefficients without remainder is the exact quotient, which
	// decQuotient gives with the fewest digits; otherwise at least 32 digits of the quotient, then the remainder.
	au := a.u()
	q, rem := au.divSmall(b.lo)
	exp := int(a.exp) - int(b.exp)
	if rem == 0 {
		q, exp = stripZeros(q, exp, -1)
	} else {
		la, lb := au.digits(), digits64(b.lo)
		k := max(0, 32+lb-la)
		n, _ := au.mulPow10(k)
		q, rem = n.divSmall(b.lo)
		exp -= k
		if rem == 0 {
			q, exp = stripZeros(q, exp, -1)
		}
	}
	if nq := q.digits(); nq > 31 {
		q, exp = round31(q, nq, exp)
	}
	// integral: the zeros before the point into the coefficient
	if exp > 0 {
		if q.digits()+exp > 31 {
			panic(needMoreDigits{})
		}
		q, _ = q.mulPow10(exp)
		exp = 0
	}
	return fit31(a.neg != b.neg, q, exp), true
}

// euclid31 is a DIV b or a MOD b in the first run (decEuclid), false when the operands are too far apart or the
// divisor needs more than 64 bits at their common exponent.
func euclid31(op Op, a, b PInterim) (PInterim, bool) {
	a, b = a.zeroOperand(), b.zeroOperand()
	if a.isZero() {
		return PInterim{}, true
	}
	if b.isZero() {
		raise(errZerodivide)
	}
	e := int(min(a.exp, b.exp))
	da, db := int(a.exp)-e, int(b.exp)-e
	if da > 45 || db > 45 {
		return PInterim{}, false
	}
	x, _ := a.u().mulPow10(da)
	y, _ := b.u().mulPow10(db)
	if y[1]|y[2]|y[3] != 0 {
		return PInterim{}, false
	}
	q, r := x.divSmall(y[0])
	// the Euclidean division of signed values: the remainder is never negative
	if a.neg && r != 0 {
		q, _ = q.addSmall(1)
		r = y[0] - r
	}
	if op == OpDiv {
		return fit31(a.neg != b.neg, q, 0), true
	}
	if r == 0 {
		return PInterim{}, true
	}
	m := u256{r}
	if e < 0 {
		m, e = stripZeros(m, e, -e)
	}
	if e > 0 {
		if m.digits()+e > 31 {
			panic(needMoreDigits{})
		}
		m, _ = m.mulPow10(e)
		e = 0
	}
	return fit31(false, m, e), true
}

// integer31 is ceil( ), floor( ) or trunc( ) of x in the first run (roundInteger, then pFit), false when the
// exponent is too large for 256 bits.
func integer31(fn Func, x PInterim) (PInterim, bool) {
	v := x.u()
	if x.exp >= 0 {
		if x.exp > 45 {
			return PInterim{}, false
		}
		v, _ = v.mulPow10(int(x.exp))
	} else {
		var sticky bool
		v, sticky = v.divPow10(int(-x.exp))
		if sticky && (fn == FnCeil && !x.neg || fn == FnFloor && x.neg) {
			v, _ = v.addSmall(1)
		}
	}
	return fit31(x.neg, v, 0), true
}

// frac31 is frac( x ): the decimals of x with its exponent, a zero without a sign.
func frac31(x PInterim) PInterim {
	if x.exp >= 0 {
		return PInterim{exp: x.exp}
	}
	v := x.u()
	q, _ := v.divPow10(int(-x.exp))
	whole, ok := q.mulPow10(int(-x.exp))
	r := v
	if ok {
		r = v.sub(whole)
	}
	return interim(x.neg && !r.isZero(), r, int(x.exp))
}

// integerOf is x rounded half away from zero to an integer, false beyond 256 bits.
func (x PInterim) integerOf() (u256, bool) {
	if x.exp >= 0 {
		if x.exp > 45 {
			return u256{}, false
		}
		v, _ := x.u().mulPow10(int(x.exp))
		return v, true
	}
	return x.u().roundPow10(int(-x.exp)), true
}

// --- unsigned integers of 256 bits, least significant word first

type u256 [4]uint64

func (v u256) isZero() bool { return v[0]|v[1]|v[2]|v[3] == 0 }

func (v u256) bitLen() int {
	for i := 3; i >= 0; i-- {
		if v[i] != 0 {
			return 64*i + bits.Len64(v[i])
		}
	}
	return 0
}

func (v u256) cmp(w u256) int {
	for i := 3; i >= 0; i-- {
		switch {
		case v[i] < w[i]:
			return -1
		case v[i] > w[i]:
			return 1
		}
	}
	return 0
}

// add is v + w; the callers keep the sum below 2^256.
func (v u256) add(w u256) u256 {
	var r u256
	var c uint64
	for i := range 4 {
		r[i], c = bits.Add64(v[i], w[i], c)
	}
	return r
}

// sub is v - w for v >= w.
func (v u256) sub(w u256) u256 {
	var r u256
	var b uint64
	for i := range 4 {
		r[i], b = bits.Sub64(v[i], w[i], b)
	}
	return r
}

func (v u256) addSmall(a uint64) (u256, bool) {
	var c uint64
	v[0], c = bits.Add64(v[0], a, 0)
	for i := 1; i < 4 && c != 0; i++ {
		v[i], c = bits.Add64(v[i], 0, c)
	}
	return v, c == 0
}

// mulSmall is v * m, false on an overflow of 256 bits.
func (v u256) mulSmall(m uint64) (u256, bool) {
	var r u256
	var carry uint64
	for i := range 4 {
		hi, lo := bits.Mul64(v[i], m)
		var c uint64
		lo, c = bits.Add64(lo, carry, 0)
		r[i], carry = lo, hi+c
	}
	return r, carry == 0
}

// divSmall is v / d and the remainder, d > 0. Only the words in use are divided.
func (v u256) divSmall(d uint64) (u256, uint64) {
	var q u256
	i := 3
	for i > 0 && v[i] == 0 {
		i--
	}
	if i == 0 {
		return u256{v[0] / d}, v[0] % d
	}
	var r uint64
	for ; i >= 0; i-- {
		q[i], r = bits.Div64(r, v[i], d)
	}
	return q, r
}

// stripZeros drops the zeros v ends in, at most limit of them (limit < 0: all), raising exp; v is not zero.
func stripZeros(v u256, exp, limit int) (u256, int) {
	// beyond 64 bits in steps of 16, 8, 4, 2 and 1 zeros, each a division of the words in use
	for step := 16; step > 0 && v[1]|v[2]|v[3] != 0; step /= 2 {
		for (limit < 0 || limit >= step) && v[1]|v[2]|v[3] != 0 {
			q, r := v.divSmall(pow10u64[step])
			if r != 0 {
				break
			}
			v, exp, limit = q, exp+step, limit-step
		}
	}
	if v[1]|v[2]|v[3] != 0 {
		return v, exp
	}
	u := v[0]
	for limit != 0 && u%10 == 0 {
		u, exp, limit = u/10, exp+1, limit-1
	}
	return u256{u}, exp
}

// mul128 is the product of two values below 2^128.
func mul128(a, b u256) u256 {
	var r u256
	for i := range 2 {
		var carry uint64
		for j := range 2 {
			hi, lo := bits.Mul64(a[i], b[j])
			var c uint64
			lo, c = bits.Add64(lo, r[i+j], 0)
			hi += c
			lo, c = bits.Add64(lo, carry, 0)
			hi += c
			r[i+j], carry = lo, hi
		}
		r[i+2] = carry
	}
	return r
}

// pow10u64 is 10^n for n up to 19.
var pow10u64 = func() (t [20]uint64) {
	t[0] = 1
	for i := 1; i < 20; i++ {
		t[i] = t[i-1] * 10
	}
	return t
}()

// pow10u is 10^n for n up to 77, the largest power of ten below 2^256.
var pow10u = func() (t [78]u256) {
	t[0] = u256{1}
	for i := 1; i < 78; i++ {
		t[i], _ = t[i-1].mulSmall(10)
	}
	return t
}()

// digits is the number of decimal digits of v, 0 for zero.
func (v u256) digits() int {
	b := v.bitLen()
	if b == 0 {
		return 0
	}
	n := b * 1233 >> 12 // the digits of 2^b, or one less
	if n < len(pow10u) && v.cmp(pow10u[n]) >= 0 {
		n++
	}
	return n
}

// mulPow10 is v * 10^k, false on an overflow of 256 bits.
func (v u256) mulPow10(k int) (u256, bool) {
	ok := true
	for ; k > 0 && ok; k -= 19 {
		v, ok = v.mulSmall(pow10u64[min(k, 19)])
	}
	return v, ok
}

// divPow10 is v / 10^k rounded towards zero, and whether anything was cut off.
func (v u256) divPow10(k int) (u256, bool) {
	var sticky bool
	for ; k > 0 && !v.isZero(); k -= 19 {
		var r uint64
		v, r = v.divSmall(pow10u64[min(k, 19)])
		sticky = sticky || r != 0
	}
	return v, sticky
}

// roundPow10 is v / 10^k rounded half away from zero, k > 0: only the first digit cut off decides.
func (v u256) roundPow10(k int) u256 {
	if k < 20 {
		d := pow10u64[k]
		q, r := v.divSmall(d)
		if r >= d-r {
			q, _ = q.addSmall(1)
		}
		return q
	}
	q, _ := v.divPow10(k - 1)
	q, d := q.divSmall(10)
	if d >= 5 {
		q, _ = q.addSmall(1)
	}
	return q
}
