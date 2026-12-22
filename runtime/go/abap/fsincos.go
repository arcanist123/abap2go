// sin and cos of binary floating point numbers, correctly rounded, ported from the CORE-MATH project
// (src/binary64/sin/sin.c and cos/cos.c, the commit named in fcoremath.go). The two share their tables, which are in
// fcoremath_data.go.
//
// Copyright (c) 2026 Paul Zimmermann and Alexei Sibidanov.
// SPDX-License-Identifier: MIT
//
// Products are rounded on their own as in fcoremath.go.

package abap

import (
	"math"
	"math/bits"
)

// u128 is an unsigned 128-bit integer, arithmetic modulo 2^128 as C's unsigned __int128.
type u128 struct{ hi, lo uint64 }

func u128From(lo uint64) u128 { return u128{lo: lo} }

func (a u128) add(b u128) u128 {
	lo, c := bits.Add64(a.lo, b.lo, 0)
	hi, _ := bits.Add64(a.hi, b.hi, c)
	return u128{hi, lo}
}

func (a u128) sub(b u128) u128 {
	lo, c := bits.Sub64(a.lo, b.lo, 0)
	hi, _ := bits.Sub64(a.hi, b.hi, c)
	return u128{hi, lo}
}

// mul is a * b modulo 2^128.
func (a u128) mul(b u128) u128 {
	hi, lo := bits.Mul64(a.lo, b.lo)
	return u128{hi + a.hi*b.lo + a.lo*b.hi, lo}
}

func (a u128) shl(n uint) u128 {
	switch {
	case n == 0:
		return a
	case n >= 128:
		return u128{}
	case n >= 64:
		return u128{a.lo << (n - 64), 0}
	}
	return u128{a.hi<<n | a.lo>>(64-n), a.lo << n}
}

func (a u128) shr(n uint) u128 {
	switch {
	case n == 0:
		return a
	case n >= 128:
		return u128{}
	case n >= 64:
		return u128{0, a.hi >> (n - 64)}
	}
	return u128{a.hi >> n, a.lo>>n | a.hi<<(64-n)}
}

func (a u128) and(b u128) u128 { return u128{a.hi & b.hi, a.lo & b.lo} }

func (a u128) less(b u128) bool { return a.hi < b.hi || a.hi == b.hi && a.lo < b.lo }

// mhUU is the upper half of a * b, the two products of the low halves left out, as sin.c computes it.
func mhUU(a, b u128) u128 {
	ahbhHi, ahbhLo := bits.Mul64(a.hi, b.hi)
	ahblHi, _ := bits.Mul64(a.hi, b.lo)
	albhHi, _ := bits.Mul64(a.lo, b.hi)
	return u128{ahbhHi, ahbhLo}.add(u128From(ahblHi).add(u128From(albhHi)))
}

// u128ToDouble rounds (-1)^s * r / 2^128 to a double, r neither zero nor in the subnormal range.
func u128ToDouble(r u128, s int) float64 {
	sh := uint(bits.LeadingZeros64(r.hi))
	h := r.shr(75 - sh).lo
	rbit := r.shr(74-sh).lo & 1
	sgn := [2]float64{0x1p-53, -0x1p-53}
	v := asDouble(asUint64(sgn[s]) - uint64(sh)<<52)
	low := [2]float64{0x1.8p-2, 0x1.8p-1}
	a, b := mul(float64(h), v), mul(low[rbit], v)
	return a + b
}

func evalPS(u, u2, u2h, u4 u128) u128 {
	sh := sincosPS[2].sub(sincosPS[3].mul(u2h))
	sh = mhUU(sh, u4)
	s := mhUU(sincosPS[1], u2)
	s = sincosPS[0].sub(s)
	s = s.add(sh)
	return mhUU(s, u)
}

func evalPC(u2, u2h, u4 u128) u128 {
	sh := sincosPC[3].sub(u2h.mul(sincosPC[4]))
	sh = sincosPC[2].sub(mhUU(sh, u2))
	s := mhUU(sincosPC[1], u2)
	s = sincosPC[0].sub(s)
	return s.add(mhUU(sh, u4))
}

// sincosReduceLarge is the argument reduction for x >= 2^31: j and r with x/(2pi) mod 1 = j/2^15 + r + s,
// 0 <= r < 2^-15 and 0 <= s < 2^-67.988.
func sincosReduceLarge(x float64) (uint64, float64) {
	t := asUint64(x)
	e := int(t >> 52 & 0x7ff)
	m := uint64(1)<<52 | t&0xfffffffffffff
	i := (e - 1011) / 64
	f := uint((e - 1011) & 0x3f)
	T := &sincosT
	var v0, v1 uint64
	if f == 0 {
		v0, v1 = T[i], T[i+1]
	} else {
		v0 = T[i]<<f | T[i+1]>>(64-f)
		v1 = T[i+1]<<f | T[i+2]>>(64-f)
	}
	u := u128From(m).mul(u128{v0, v1})
	magic := u128{1 << 48, 129 << 52} // 2^112 + 129*2^52
	u = u.add(magic)
	r := mul(float64(u.shl(15).shr(75).lo), 0x1p-68) - 0x1p-16
	return u.shr(113).lo, r
}

// sincosReduceAcc is the argument reduction of the accurate path: k and r with x/(2pi) mod 1 = k/2^13 + r/2^128 +
// eps, |r/2^128| <= 2^-14 and 0 <= eps < 2^-127.999; neg is 1 if r < 0 (r is then its absolute value).
func sincosReduceAcc(x float64) (k uint64, r u128, neg int) {
	t := asUint64(x)
	e := int(t >> 52 & 0x7ff)
	m := uint64(1)<<52 | t&0xfffffffffffff
	i := -1 + (e-947)/64
	f := uint((e - 1011) & 0x3f)
	T := &sincosT
	var v0 uint64
	if i >= 0 {
		v0 = T[i]
	}
	v1, v2 := T[i+1], T[i+2]
	if f != 0 {
		v0 = v0<<f | v1>>(64-f)
		v1 = v1<<f | v2>>(64-f)
		v2 = v2<<f | T[i+3]>>(64-f)
	}
	u := u128From(m).mul(u128{v0, v1})
	vh, _ := bits.Mul64(m, v2)
	u = u.add(u128From(vh))
	k = u.shr(128 - 13).lo
	mask := u128{0x7ffffffffffff, 0xffffffffffffffff}
	u = u.and(mask)
	neg = int(u.shr(114).lo)
	if neg != 0 {
		k = (k + 1) & (1<<13 - 1)
		u = mask.add(u128From(1)).sub(u)
	}
	return k, u, neg
}

// sincosAccurate is |sin(z)| and cos(z) of the table angle z of k in the accurate path, and the sine and cosine
// of 2*pi*r, all scaled by 2^128.
func sincosAccurate(k uint64, r u128) (s1u, c1u, sr, cr u128, i1 int) {
	r = r.shl(3)
	u2 := mhUU(r, r)
	u4 := mhUU(u2, u2)
	u2h := u2.shr(64)
	i1 = int(k >> 6 & 0x3f)
	i2 := k & 0x3f
	var s1, c1 u128
	if i1 <= 32 {
		s1, c1 = sincosS1u[i1], sincosS1u[32-i1]
	} else {
		s1, c1 = sincosS1u[64-i1], sincosS1u[i1-32]
	}
	s1u = mhUU(s1, sincosC2u[i2])
	t := mhUU(c1, sincosS2u[i2])
	if i1 < 32 {
		s1u = s1u.add(t)
	} else {
		s1u = s1u.sub(t)
	}
	c1u = mhUU(c1, sincosC2u[i2])
	t = mhUU(s1, sincosS2u[i2])
	if i1 < 32 {
		c1u = c1u.sub(t)
	} else {
		c1u = c1u.add(t)
	}
	return s1u, c1u, evalPS(r, u2, u2h, u4), evalPC(u2, u2h, u4), i1
}

// --- sin

func sinLargeAccurate(x float64) float64 {
	k, r, neg := sincosReduceAcc(x)
	sbit := 0
	if !(x > 0) {
		sbit = 1
	}
	sbit ^= int(k >> 12)
	s1u, c1u, sr, cr, i1 := sincosAccurate(k, r)
	s1u = mhUU(s1u, cr)
	c1u = mhUU(c1u, sr)
	switch {
	case (i1 < 32) != (neg != 0):
		s1u = s1u.add(c1u)
	case s1u.less(c1u):
		s1u = c1u.sub(s1u)
		sbit ^= 1
	default:
		s1u = s1u.sub(c1u)
	}
	return u128ToDouble(s1u, sbit)
}

func sinSmallAccurate(x float64) float64 {
	c := [3]float64{-0x1.5555555555555p-3, -0x1.55554b00de7e8p-57, 0x1.111111110848p-7}
	x2h := mul(x, x)
	x2l := math.FMA(x, x, -x2h)
	h := mul(c[2], x2h)
	h += c[1]
	h, l := fastTwoSum(c[0], h)
	h, l = mulDD(h, l, x2h, x2l)
	h, l = mulDD(h, l, x, 0)
	h, t := fastTwoSum(x, h)
	l += t
	return h + l
}

// sinFast is the end of the two fast paths: the sine from the table angle of j and the polynomials sh, ch.
func sinFast(j int64, sh, ch float64, sbit int) (fh, fl float64) {
	u1, u2 := &sincosU1[j>>7&0x7f], &sincosU2[j&0x7f]
	s1h, s1l := mulDD(u1[0], u1[1], u2[2], u2[3])
	s2h, s2l := mulDD(u2[0], u2[1], u1[2], u1[3])
	Sh, Sl := fastSum(s1h, s1l, s2h, s2l)
	Ch := mul(u1[2], u2[2]) - mul(u1[0], u2[0])
	fh, fl = Sh, (Sl+mul(Sh, ch))+mul(Ch, sh)
	if sbit != 0 {
		fh, fl = -fh, -fl
	}
	return fh, fl
}

func sinModerate(x float64, sbit int) float64 {
	const invpi, pih, pil = 0x1.45f306dc9c883p+12, -0x1.921fb54442d18p-13, -0x1.1a62633145c07p-67
	ax := math.Abs(x)
	k := math.RoundToEven(mul(invpi, ax))
	rh, rl := math.FMA(k, pih, ax), mul(k, pil)
	r := rh + rl
	r2 := mul(r, r)
	j := int64(k)
	sbit ^= int(j >> 14 & 1)
	sh := mul(r, 1.0-mul(0x1.55555553068fp-3, r2))
	ch := mul(r2, -0.5+mul(0x1.55555553bfd3p-5, r2))
	fh, fl := sinFast(j, sh, ch, sbit)
	const eps = 0x1.dep-64
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if ub == lb {
		return lb
	}
	if math.Abs(x) < 0x1p-16 {
		return sinSmallAccurate(x)
	}
	return sinLargeAccurate(x)
}

func sinLarge(x float64) float64 {
	j, r := sincosReduceLarge(math.Abs(x))
	sbit := 0
	if !(x > 0) {
		sbit = 1
	}
	r2 := mul(r, r)
	sbit ^= int(j >> 14)
	sh := mul(r, 0x1.921fb54442d18p2-mul(0x1.4abbcdb6b26d1p5, r2))
	ch := mul(r2, -0x1.3bd3cc9be45dep4+mul(0x1.03c1eee483083p6, r2))
	fh, fl := sinFast(int64(j), sh, ch, sbit)
	const eps = 0x1.01p-63
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if lb == ub {
		return lb
	}
	return sinLargeAccurate(x)
}

// crSin is the sine, correctly rounded; NaN for an infinity.
func crSin(x float64) float64 {
	t := asUint64(x)
	e := int(t >> 52 & 0x7ff)
	switch {
	case e < 0x3ff-26: // |x| < 2^-26
		if t<<1 == 0 {
			return x
		}
		return math.FMA(x, -0x1p-54, x)
	case e < 0x3ff+31:
		return sinModerate(x, int(t>>63))
	case e == 0x7ff:
		return math.NaN()
	}
	return sinLarge(x)
}

// --- cos

func cosExceptions(x, ret float64) float64 {
	switch math.Abs(x) {
	case 0x1.8000000000009p-23:
		return 0x1.fffffffffff7p-1 + 0x1.b56666666666cp-143
	case 0x1.8000000000024p-22:
		return 0x1.ffffffffffdcp-1 + 0x1.b56666666667ep-137
	case 0x1.800000000009p-21:
		return 0x1.ffffffffff7p-1 + 0x1.b5666666666c4p-131
	case 0x1.20000000000f3p-20:
		return 0x1.fffffffffebcp-1 + 0x1.37642666666fdp-127
	}
	return ret
}

func cosLargeAccurate(x float64) float64 {
	k, r, neg := sincosReduceAcc(x)
	sbit := int(k >> 12 & 1)
	s1u, c1u, sr, cr, i1 := sincosAccurate(k, r)
	c1u = mhUU(c1u, cr)
	s1u = mhUU(s1u, sr)
	switch {
	case (i1 >= 32) != (neg != 0):
		c1u = c1u.add(s1u)
	case !s1u.less(c1u): // c1u <= s1u
		c1u = s1u.sub(c1u)
		sbit ^= 1
	default:
		c1u = c1u.sub(s1u)
	}
	if i1 >= 32 {
		sbit ^= 1
	}
	ret := u128ToDouble(c1u, sbit)
	if c1u.lo+5 <= 3 {
		return cosExceptions(x, ret)
	}
	return ret
}

// cosFast is the end of the two fast paths of cos, as sinFast.
func cosFast(j int64, sh, ch float64, sbit int) (fh, fl float64) {
	u1, u2 := &sincosU1[j>>7&0x7f], &sincosU2[j&0x7f]
	c1h, c1l := mulDD(u1[2], u1[3], u2[2], u2[3])
	c2h, c2l := mulDD(u2[0], u2[1], u1[0], u1[1])
	Ch, Cl := fastSum(c1h, c1l, -c2h, -c2l)
	Sh := mul(u1[0], u2[2]) + mul(u1[2], u2[0])
	fh, fl = Ch, (Cl+mul(Ch, ch))-mul(Sh, sh)
	if sbit != 0 {
		fh, fl = -fh, -fl
	}
	return fh, fl
}

func cosModerate(x float64) float64 {
	const invpi, pih, pil = 0x1.45f306dc9c883p+12, -0x1.921fb54442d18p-13, -0x1.1a62633145c07p-67
	k := math.RoundToEven(mul(invpi, x))
	rh, rl := math.FMA(k, pih, x), mul(k, pil)
	r := rh + rl
	r2 := mul(r, r)
	j := int64(k)
	sbit := int(j >> 14 & 1)
	sh := mul(r, 1.0-mul(0x1.55555553068fp-3, r2))
	ch := mul(r2, -0.5+mul(0x1.55555553bfd3p-5, r2))
	fh, fl := cosFast(j, sh, ch, sbit)
	const eps = 0x1.dep-64
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if ub == lb {
		return lb
	}
	return cosLargeAccurate(x)
}

func cosLarge(x float64) float64 {
	j, r := sincosReduceLarge(x)
	r2 := mul(r, r)
	sbit := int(j >> 14)
	sh := mul(r, 0x1.921fb54442d18p2-mul(0x1.4abbcdb6b26d1p5, r2))
	ch := mul(r2, -0x1.3bd3cc9be45dep4+mul(0x1.03c1eee483083p6, r2))
	fh, fl := cosFast(int64(j), sh, ch, sbit)
	const eps = 0x1.01p-63
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if lb == ub {
		return lb
	}
	return cosLargeAccurate(x)
}

// crCos is the cosine, correctly rounded; NaN for an infinity.
func crCos(x float64) float64 {
	z := math.Abs(x)
	e := int(asUint64(z) >> 52)
	switch {
	case e < 0x3ff-27: // |x| < 2^-27
		return math.FMA(x, -x, 1.0)
	case e < 0x3ff+31:
		return cosModerate(z)
	case e == 0x7ff:
		return math.NaN()
	}
	return cosLarge(z)
}
