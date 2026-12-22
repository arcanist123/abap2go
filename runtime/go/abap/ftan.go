// tan of binary floating point numbers, correctly rounded, ported from the CORE-MATH project
// (src/binary64/tan/tan.c, the commit named in fcoremath.go, with the multiple precision code it copies from
// dint.h). The tables are in fcoremath_data.go.
//
// Copyright (c) 2022-2025 Paul Zimmermann and Tom Hubrecht.
// SPDX-License-Identifier: MIT
//
// Products are rounded on their own as in fcoremath.go. The accurate path rounds to nearest, the only rounding
// mode of ABAP.

package abap

import (
	"math"
	"math/bits"
)

// dint64 is (-1)^sgn * (hi/2^64 + lo/2^128) * 2^ex.
type dint64 struct {
	hi, lo uint64
	ex     int64
	sgn    uint64
}

func (a dint64) r() u128 { return u128{a.hi, a.lo} }

func (a *dint64) setR(r u128) { a.hi, a.lo = r.hi, r.lo }

var (
	dintZero  = dint64{ex: -1076}
	dintOne   = dint64{hi: 0x8000000000000000, ex: 1}
	dintMagic = dint64{hi: 0x8000000000000000, ex: -10} // 2^-11
)

// mul64 is the full product of a and b.
func mul64(a, b uint64) u128 {
	hi, lo := bits.Mul64(a, b)
	return u128{hi, lo}
}

func cmpDintAbs(a, b *dint64) int {
	switch {
	case a.hi == 0 && b.hi == 0:
		return 0
	case a.hi == 0:
		return -1
	case b.hi == 0:
		return 1
	}
	if c := cmpInt(a.ex, b.ex); c != 0 {
		return c
	}
	switch ar, br := a.r(), b.r(); {
	case br.less(ar):
		return 1
	case ar.less(br):
		return -1
	}
	return 0
}

// addDint is a + b with an error of at most 2 units of the 128th bit; none when the two differ in sign and
// |b| <= |a| <= 2|b|.
func addDint(a, b dint64) dint64 {
	if a.hi|a.lo == 0 {
		return b
	}
	switch cmpDintAbs(&a, &b) {
	case 0:
		if a.sgn^b.sgn != 0 {
			return dintZero
		}
		a.ex++
		return a
	case -1:
		a, b = b, a
	}
	A, B := a.r(), b.r()
	k := uint64(a.ex - b.ex)
	if k > 0 {
		B = B.shr(uint(min(k, 128)))
	}
	var C u128
	r := dint64{ex: a.ex, sgn: a.sgn}
	if a.sgn^b.sgn != 0 {
		C = A.sub(B)
		var ex uint
		if C.hi != 0 {
			ex = uint(bits.LeadingZeros64(C.hi))
		} else {
			ex = 64 + uint(bits.LeadingZeros64(C.lo))
		}
		if ex > 0 {
			if k == 1 { // Sterbenz case
				C = A.shl(ex).sub(b.r().shl(ex - 1))
			} else {
				C = A.shl(ex).sub(B.shl(ex))
			}
			r.ex -= int64(ex)
			ex = uint(bits.LeadingZeros64(C.hi))
		}
		C = C.shl(ex)
		r.ex -= int64(ex)
	} else {
		C = A.add(B)
		if C.less(A) {
			C = u128{1 << 63, 0}.or(C.shr(1))
			r.ex++
		}
	}
	r.setR(C)
	return r
}

func (a u128) or(b u128) u128 { return u128{a.hi | b.hi, a.lo | b.lo} }

// mulDint is a * b with an error of at most 6 units of the 128th bit.
func mulDint(a, b dint64) dint64 {
	m1 := mul64(a.hi, b.lo)
	m2 := mul64(a.lo, b.hi)
	r := mul64(a.hi, b.hi)
	r = r.add(m1.shr(64).add(m2.shr(64)))
	ex := r.hi >> 63
	r = r.shl(uint(1 - ex))
	d := dint64{ex: a.ex + b.ex + int64(ex) - 1, sgn: a.sgn ^ b.sgn}
	d.setR(r)
	return d
}

// mulDint21 is a * b for a b whose low part is zero, with an error of at most 2 units of the 128th bit.
func mulDint21(a, b dint64) dint64 {
	r := mul64(a.hi, b.hi).add(mul64(a.lo, b.hi).shr(64))
	ex := r.hi >> 63
	r = r.shl(uint(1 - ex))
	d := dint64{ex: a.ex + b.ex + int64(ex) - 1, sgn: a.sgn ^ b.sgn}
	d.setR(r)
	return d
}

// invDint is 1/a for a non-zero a, with a relative error below 2^-124.999.
func invDint(a dint64) dint64 {
	h := a.hi
	t := tanTinv[h>>55&0xff]
	one127 := u128{1 << 63, 0}
	for _, s := range [3][2]uint{{55, 72}, {47, 80}, {31, 96}} { // three Newton iterations
		e := one127.sub(mul64(h, t))
		e = u128From(t).mul(e.shr(s[0]))
		t += e.shr(s[1]).lo
	}
	r := dint64{hi: t, ex: 1 - a.ex, sgn: 1}
	q := mulDint21(a, r) // -a*r
	r.sgn = 0
	q = addDint(dintOne, q) // 1 - a*r
	q = mulDint(r, q)       // r*(1 - a*r)
	return addDint(r, q)
}

// divDint is b/a with a relative error below 2^-123.67.
func divDint(b, a dint64) dint64 { return mulDint(invDint(a), b) }

// dintFromDouble is the non-zero b as a dint64.
func dintFromDouble(b float64) dint64 {
	u := asUint64(b)
	e := int64(u >> 52 & 0x7ff)
	m := u & (^uint64(0) >> 12)
	if e != 0 {
		m += 1 << 52
	}
	e -= 0x3fe
	t := bits.LeadingZeros64(m)
	a := dint64{hi: m << t, ex: e}
	if b < 0 {
		a.sgn = 1
	}
	if t > 11 {
		a.ex -= int64(t - 12)
	}
	return a
}

// subnormalizeDint rounds a to the precision of a subnormal double, to nearest.
func subnormalizeDint(a *dint64) {
	if a.ex > -1023 {
		return
	}
	ex := uint64(-(1011 + a.ex))
	hi := a.hi >> ex
	md := a.hi >> (ex - 1) & 1
	var lo uint64
	if a.hi&(^uint64(0)>>ex) != 0 || a.lo != 0 {
		lo = 1
	}
	if lo != 0 {
		hi += md
	} else {
		hi += hi & md
	}
	a.hi = hi << ex
	a.lo = 0
	if a.hi == 0 {
		a.ex++
		a.hi = 1 << 63
	}
}

// dintToDouble rounds a to the nearest double.
func dintToDouble(a dint64) float64 {
	subnormalizeDint(&a)
	r := asDouble(a.hi>>11 | 0x3ff<<52)
	var rd float64
	if a.hi>>10&1 != 0 {
		rd += 0x1p-53
	}
	if a.hi&0x3ff != 0 || a.lo != 0 {
		rd += 0x1p-54
	}
	if a.sgn != 0 {
		rd = -rd
	}
	r = asDouble(asUint64(r) | a.sgn<<63)
	r += rd
	var e float64
	switch {
	case a.ex > -1022 && a.ex > 1024:
		if a.ex == 1025 {
			r *= 0x1p+1
			e = 0x1p+1023
		} else {
			r, e = 0x1.fffffffffffffp+1023, 0x1.fffffffffffffp+1023
		}
	case a.ex > -1022:
		e = asDouble(uint64((a.ex+1022)&0x7ff) << 52)
	case a.ex < -1073:
		if a.ex == -1074 {
			r *= 0x1p-1
			e = 0x1p-1074
		} else {
			r, e = 0x1p-1074, 0x1p-1074
		}
	default:
		e = asDouble(uint64(1) << (a.ex + 1073))
	}
	return r * e
}

// aMul is a * b exactly as hi + lo.
func aMul(a, b float64) (hi, lo float64) {
	hi = mul(a, b)
	return hi, math.FMA(a, b, -hi)
}

// sMul is a * (bh + bl).
func sMul(a, bh, bl float64) (hi, lo float64) {
	hi, lo = aMul(a, bh)
	return hi, math.FMA(a, bl, lo)
}

// dMul is (ah + al) * (bh + bl) without al * bl.
func dMul(ah, al, bh, bl float64) (hi, lo float64) {
	hi, s := aMul(ah, bh)
	t := math.FMA(al, bh, s)
	return hi, math.FMA(ah, bl, t)
}

// tanEvalPSfast is sin2pi(xh + xl) for -2^-24 <= xh + xl < 2^-11 + 2^-24, uh + ul approximating (xh + xl)^2.
func tanEvalPSfast(xh, xl, uh, ul float64) (h, l float64) {
	p := &tanPSfast
	h = p[4]
	h = math.FMA(h, uh, p[3])
	h = math.FMA(h, uh, p[2])
	h, l = sMul(h, uh, ul)
	h, t := fastTwoSum(p[0], h)
	l += p[1] + t
	return dMul(h, l, xh, xl)
}

// tanEvalPCfast is cos2pi(xh + xl) as tanEvalPSfast.
func tanEvalPCfast(uh, ul float64) (h, l float64) {
	p := &tanPCfast
	h = p[4]
	h = math.FMA(h, uh, p[3])
	h = math.FMA(h, uh, p[2])
	h, l = sMul(h, uh, ul)
	h, t := fastTwoSum(p[0], h)
	l += p[1] + t
	return h, l
}

// tanEvalPS is sin2pi(X) for 0 <= X < 2^-11, X2 approximating X^2.
func tanEvalPS(X, X2 dint64) dint64 {
	p := &tanPS
	Y := mulDint21(X2, p[5])
	for i := 4; i >= 1; i-- {
		Y = addDint(Y, p[i])
		Y = mulDint(Y, X2)
	}
	Y = addDint(Y, p[0])
	return mulDint(Y, X)
}

// tanEvalPC is cos2pi(X) for 0 <= X < 2^-11, X2 approximating X^2.
func tanEvalPC(X2 dint64) dint64 {
	p := &tanPC
	Y := mulDint21(X2, p[5])
	for i := 4; i >= 1; i-- {
		Y = addDint(Y, p[i])
		Y = mulDint(Y, X2)
	}
	return addDint(Y, p[0])
}

// normalizeDint shifts X so that its upper bit is set, unless X is zero.
func normalizeDint(X *dint64) {
	switch {
	case X.hi != 0:
		if cnt := uint(bits.LeadingZeros64(X.hi)); cnt != 0 {
			X.hi = X.hi<<cnt | X.lo>>(64-cnt)
			X.lo <<= cnt
			X.ex -= int64(cnt)
		}
	case X.lo != 0:
		cnt := bits.LeadingZeros64(X.lo)
		X.hi = X.lo << cnt
		X.lo = 0
		X.ex -= int64(64 + cnt)
	}
}

// tanReduce is X/(2pi) mod 1 with a relative error below 2^-126.67, for a normalized X.
func tanReduce(X *dint64) {
	T := &tanT
	e := X.ex
	if e <= 1 { // |X| < 2
		u := mul64(X.hi, T[1])
		tiny := u.lo
		X.lo = u.hi
		u = mul64(X.hi, T[0])
		X.lo += u.lo
		X.hi = u.hi
		if X.lo < u.lo {
			X.hi++
		}
		e = X.ex
		normalizeDint(X)
		e -= X.ex
		if e != 0 {
			X.lo |= tiny >> (64 - e)
		}
		return
	}
	i := int64(0)
	if e >= 127 {
		i = (e - 127 + 64 - 1) / 64
	}
	carry := func(sum, added uint64) uint64 {
		if sum < added {
			return 1
		}
		return 0
	}
	var c [5]uint64
	u := mul64(X.hi, T[i+3])
	c[0], c[1] = u.lo, u.hi
	u = mul64(X.hi, T[i+2])
	c[1] += u.lo
	c[2] = u.hi + carry(c[1], u.lo)
	u = mul64(X.hi, T[i+1])
	c[2] += u.lo
	c[3] = u.hi + carry(c[2], u.lo)
	u = mul64(X.hi, T[i])
	c[3] += u.lo
	c[4] = u.hi + carry(c[3], u.lo)
	f := e - 64*i
	var tiny uint64
	switch {
	case f < 64:
		X.hi = c[4]<<f | c[3]>>(64-f)
		X.lo = c[3]<<f | c[2]>>(64-f)
		tiny = c[2]<<f | c[1]>>(64-f)
	case f == 64:
		X.hi, X.lo, tiny = c[3], c[2], c[1]
	default: // 65 <= f <= 127
		g := f - 64
		v := mul64(X.hi, T[i+4]).hi
		c[0] += v
		if c[0] < v {
			c[1]++
			if c[1] == 0 {
				c[2]++
				if c[2] == 0 {
					c[3]++
					if c[3] == 0 {
						c[4]++
					}
				}
			}
		}
		X.hi = c[3]<<g | c[2]>>(64-g)
		X.lo = c[2]<<g | c[1]>>(64-g)
		tiny = c[1]<<g | c[0]>>(64-g)
	}
	X.ex = 0
	normalizeDint(X)
	if X.ex < 0 {
		X.lo |= tiny >> (64 + X.ex)
	}
}

// tanReduce2 splits X, 0 <= X < 1, into i/2^11 + X with 0 <= X < 2^-11, exactly.
func tanReduce2(X *dint64) int {
	if X.ex <= -11 {
		return 0
	}
	sh := 64 - 11 - X.ex
	i := int(X.hi >> sh)
	X.hi &= 1<<sh - 1
	normalizeDint(X)
	return i
}

// tanSetDD is c1/2^64 + c0/2^128 as h + l, rounded towards zero.
func tanSetDD(c1, c0 uint64) (h, l float64) {
	switch {
	case c1 != 0:
		e := uint64(bits.LeadingZeros64(c1))
		if e != 0 {
			c1, c0 = c1<<e|c0>>(64-e), c0<<e
		}
		f := 0x3fe - e
		h = asDouble(f<<52 | c1<<1>>12)
		c0 = c1<<53 | c0>>11
		if c0 != 0 {
			g := uint64(bits.LeadingZeros64(c0))
			c0 <<= g
			l = asDouble((f-53-g)<<52 | c0<<1>>12)
		}
	case c0 != 0:
		e := uint64(bits.LeadingZeros64(c0))
		f := 0x3fe - 64 - e
		c0 <<= e + 1 // the upper bit shifted out
		h = asDouble(f<<52 | c0>>12)
		c0 <<= 52
		if c0 != 0 {
			g := uint64(bits.LeadingZeros64(c0))
			c0 <<= g + 1
			l = asDouble((f-53-g)<<52 | c0>>12)
		}
	}
	return h, l
}

// tanReduceFast is i and h + l with i/2^11 + h + l approximating frac(x/(2pi)) for 0x1.7137449123ef6p-26 < x,
// |h| < 2^-11.
func tanReduceFast(x float64) (i int, h, l float64) {
	if x <= 0x1.921fb54442d17p+2 { // x < 2pi
		const ch, cl = 0x1.45f306dc9c883p-3, -0x1.6b01ec5417056p-57
		h, l = aMul(ch, x)
		l = math.FMA(cl, x, l)
	} else {
		T := &tanT
		t := asUint64(x)
		e := int(t >> 52 & 0x7ff)
		m := uint64(1)<<52 | t&0xfffffffffffff
		var c [3]uint64
		carry := func(sum, added uint64) uint64 {
			if sum < added {
				return 1
			}
			return 0
		}
		if e <= 1074 {
			v := mul64(m, T[2])
			u := mul64(m, T[1])
			c[0] = u.lo + v.hi
			c[1] = u.hi + carry(c[0], u.lo)
			u = mul64(m, T[0])
			c[1] += u.lo
			c[2] = u.hi + carry(c[1], u.lo)
			e = 1075 - e
		} else {
			i := (e - 1138 + 63) / 64
			v := mul64(m, T[i+3])
			u := mul64(m, T[i+2])
			c[0] = u.lo + v.hi
			c[1] = u.hi + carry(c[0], u.lo)
			u = mul64(m, T[i+1])
			c[1] += u.lo
			c[2] = u.hi + carry(c[1], u.lo)
			u = mul64(m, T[i])
			c[2] += u.lo
			e = 1139 + i<<6 - e
		}
		if e == 64 {
			c[0], c[1] = c[1], c[2]
		} else {
			c[0] = c[1]<<(64-e) | c[0]>>e
			c[1] = c[2]<<(64-e) | c[1]>>e
		}
		h, l = tanSetDD(c[1], c[0])
	}
	fi := math.Floor(mul(h, 0x1p11))
	h = math.FMA(fi, -0x1p-11, h)
	return int(fi), h, l
}

// tanFastDiv is (bh + bl) / (ah + al) with a relative error below 2^-96.99.
func tanFastDiv(bh, bl, ah, al float64) (h, l float64) {
	y := 1.0 / ah
	h = mul(bh, y)
	eh := math.FMA(ah, -h, bh)
	el := math.FMA(al, -h, bl)
	return h, mul(y, eh+el)
}

// tanFast is h + l approximating tan(x) for |x| > 0x1.d12ed0af1a27ep-27 and the bound of its error.
func tanFast(x float64) (h, l, err float64) {
	neg, isTan := 0, 1
	if x < 0 {
		neg = 1
	}
	i, h, l := tanReduceFast(math.Abs(x))
	i &= 0x3ff
	isTan ^= i >> 9
	neg ^= i >> 9
	i &= 0x1ff
	if i&0x100 != 0 {
		isTan ^= 1
		i = 0x1ff - i
		h = 0x1p-11 - h
		l = -l
	}
	if i == 0 && h < 0x1p-37 {
		return h, l, 1
	}
	sc := &tanSC[i]
	h -= sc[0]
	h, l = fastTwoSum(h, l)
	uh, ul := aMul(h, h)
	ul = math.FMA(h+h, l, ul)
	sh, sl := tanEvalPSfast(h, l, uh, ul)
	ch, cl := tanEvalPCfast(uh, ul)
	sh0, sl0 := sMul(sc[2], sh, sl)
	ch0, cl0 := sMul(sc[1], ch, cl)
	h1, l1 := fastTwoSum(ch0, sh0)
	l1 += sl0 + cl0
	ch, cl = sMul(sc[2], ch, cl)
	sh, sl = sMul(sc[1], sh, sl)
	h2, l2 := fastTwoSum(ch, -sh)
	l2 += cl - sl
	if isTan != 0 {
		h, l = tanFastDiv(h1, l1, h2, l2)
	} else {
		h, l = tanFastDiv(h2, l2, h1, l1)
	}
	if neg != 0 {
		h, l = -h, -l
	}
	return h, l, mul(h, 0x1.1ap-66)
}

// tanAccurate is tan(x) for a finite x with |x| > 0x1.d12ed0af1a27ep-27.
func tanAccurate(x float64) float64 {
	X := dintFromDouble(math.Abs(x))
	tanReduce(&X)
	isTan, neg := true, x < 0
	i := tanReduce2(&X)
	i &= 0x3ff
	if i&0x200 != 0 {
		isTan, neg = false, !neg
		i &= 0x1ff
	}
	if i&0x100 != 0 {
		isTan = !isTan
		X.sgn = 1
		X = addDint(dintMagic, X)
		i = 0x1ff - i
	}
	X2 := mulDint(X, X)
	U := tanEvalPC(X2)
	V := tanEvalPS(X, X2)
	sin := addDint(mulDint(tanS[i], U), mulDint(tanC[i], V))
	U = mulDint(tanC[i], U)
	V = mulDint(tanS[i], V)
	V.sgn = 1 - V.sgn
	cos := addDint(U, V)
	if isTan {
		U = divDint(sin, cos)
	} else {
		U = divDint(cos, sin)
	}
	const errBound = 86
	lo0 := U.lo - errBound
	hi0 := U.hi
	if lo0 > U.lo {
		hi0--
	}
	lo1 := U.lo + errBound
	hi1 := U.hi
	if lo1 < U.lo {
		hi1++
	}
	if hi0>>10 != hi1>>10 {
		exceptions := [2][3]float64{
			{0x1.dffffffffff1fp-22, 0x1.e000000000151p-22, 0x1.fffffffffffffp-76},
			{0x1.dfffffffffc7cp-21, 0x1.e000000000546p-21, -0x1.658bcedb6e1d4p-147},
		}
		for _, e := range exceptions {
			if math.Abs(x) == e[0] {
				if x > 0 {
					return e[1] + e[2]
				}
				return -e[1] - e[2]
			}
		}
	}
	if neg {
		U.sgn = 1 - U.sgn
	}
	return dintToDouble(U)
}

// crTan is the tangent, correctly rounded; NaN for an infinity.
func crTan(x float64) float64 {
	t := asUint64(x)
	if t>>52&0x7ff == 0x7ff {
		return math.NaN()
	}
	if t&0x7fffffffffffffff <= 0x3e4d12ed0af1a27e { // |x| <= 0x1.d12ed0af1a27ep-27
		if x == 0 {
			return x
		}
		return math.FMA(x, 0x1p-54, x)
	}
	h, l, err := tanFast(x)
	left, right := h+(l-err), h+(l+err)
	if left == right {
		return left
	}
	return tanAccurate(x)
}
