// sin, cos, tan, asin, acos and atan of binary floating point numbers, correctly rounded, ported from the CORE-MATH
// project (https://core-math.gitlabpages.inria.fr/, src/binary64/<function>/<function>.c, commit 4531625f, 2026-11-30).
// The tables are in fcoremath_data.go.
//
// Copyright (c) 2022-2026 Paul Zimmermann, Alexei Sibidanov and Tom Hubrecht.
// SPDX-License-Identifier: MIT
//
// The C code is written for evaluation without contraction, with explicit fused multiply-adds: every product is
// converted with float64( ) so that the Go compiler does not fuse it with an addition, and every fma of the C code is
// math.FMA, which rounds once on every machine.

package abap

import "math"

// mul is a*b rounded on its own, never fused with an addition.
func mul(a, b float64) float64 { return float64(a * b) }

func fastTwoSum(x, y float64) (s, e float64) {
	s = x + y
	z := s - x
	return s, y - z
}

func twoSum(a, b float64) (s, t float64) {
	s = a + b
	ap := s - b
	bp := s - ap
	return s, (a - ap) + (b - bp)
}

func fastSum(xh, xl, yh, yl float64) (sh, e float64) {
	sh, sl := fastTwoSum(xh, yh)
	return sh, (xl + yl) + sl
}

func sumDD(xh, xl, ch, cl float64) (sh, l float64) {
	sh, sl := twoSum(xh, ch)
	return sh, (xl + cl) + sl
}

// mulDD is (xh + xl) * (ch + cl) as a double-double, as sin.c has it (asin.c and acos.c give the same values).
func mulDD(xh, xl, ch, cl float64) (h, l float64) {
	h = mul(xh, ch)
	return h, (mul(xh, cl) + mul(xl, ch)) + math.FMA(xh, ch, -h)
}

// polyDD evaluates c[0] + x*(c[1] + x*(...)) in double-double, l in and out as in asin.c.
func polyDD(xh, xl float64, c [][2]float64, l float64) (float64, float64) {
	i := len(c) - 1
	ch, cl := fastTwoSum(c[i][0], l)
	cl = c[i][1] + cl
	for i--; i >= 0; i-- {
		ch, cl = mulDD(xh, xl, ch, cl)
		ch, cl = fastSum(c[i][0], c[i][1], ch, cl)
	}
	return ch, cl
}

// --- atan

func atanAddDD(xh, xl, ch, cl float64) (s, l float64) {
	s = xh + ch
	d := s - xh
	return s, ((ch - d) + (xh + (d - s))) + (xl + cl)
}

func atanMulDD(xh, xl, ch, cl float64) (float64, float64) {
	ahlh, alhh := mul(ch, xl), mul(cl, xh)
	ahhh := mul(ch, xh)
	ahhl := math.FMA(ch, xh, -ahhh)
	ahhl += alhh + ahlh
	return fastTwoSum(ahhh, ahhl)
}

func atanPolyDD(xh, xl float64, c [][2]float64, l float64) (float64, float64) {
	i := len(c) - 1
	ch := c[i][0] + l
	cl := (c[i][0] - ch) + l + c[i][1]
	for i--; i >= 0; i-- {
		ch, cl = atanMulDD(xh, xl, ch, cl)
		th := ch + c[i][0]
		tl := (c[i][0] - th) + ch
		ch = th
		cl += tl + c[i][1]
	}
	return ch, cl
}

// crAtan is the arctangent, correctly rounded.
func crAtan(x float64) float64 {
	ch := [4]float64{0x1p+0, -0x1.555555555552bp-2, 0x1.9999999069c2p-3, -0x1.248d2c8444ac6p-3}
	tu := asUint64(x)
	at := tu & (^uint64(0) >> 1)
	i := int64(at>>51) - 2030
	if at < 0x3f7b21c475e6362a { // |x| < 0x1.b21c475e6362ap-8
		if at == 0 {
			return x
		}
		ch2 := [4]float64{-0x1.5555555555555p-2, 0x1.99999999998c1p-3, -0x1.249249176aecp-3, 0x1.c711fd121ae8p-4}
		if at < 0x3e40000000000000 { // |x| < 2^-27
			return math.FMA(-0x1p-54, x, x)
		}
		x2 := mul(x, x)
		x3, x4 := mul(x, x2), mul(x2, x2)
		f := mul(x3, (ch2[0]+mul(x2, ch2[1]))+mul(x4, ch2[2]+mul(x2, ch2[3])))
		epsp, epsm := mul(f, 0x1.6p-50), mul(f, 0x1.6p-51)
		ub, lb := (f+epsp)+x, (f-epsm)+x
		if ub == lb {
			return ub
		}
		return atanRefine(x, ub)
	}
	var h, ah, al float64
	if at > 0x4062ded8e34a9035 { // |x| > 0x1.2ded8e34a9035p+7
		ah = math.Copysign(0x1.921fb54442d18p+0, x)
		al = math.Copysign(0x1.1a62633145c07p-54, x)
		if at >= 0x434d02967c31cdb5 { // |x| >= 0x1.d02967c31cdb5p+53
			if at > 0x7ff<<52 {
				return x + x // NaN
			}
			return ah + al
		}
		h = -1.0 / x
	} else { // 1 <= i <= 30
		u := tu & (^uint64(0) >> 13)
		ut := u >> (51 - 16)
		ut2 := ut * ut >> 16
		c := atanC[i]
		i = int64((uint64(c[0])<<16 + ut*uint64(c[1]) - ut2*uint64(c[2])) >> (16 + 9))
		sg := math.Copysign(1.0, x)
		ta, id := mul(sg, atanA[i][0]), mul(sg, float64(i))
		al = mul(sg, atanA[i][1]) + mul(0x1.8469898cc517p-55, id)
		h = (x - ta) / (1 + mul(x, ta))
		ah = mul(0x1.921fb54442dp-7, id)
	}
	h2 := mul(h, h)
	h4 := mul(h2, h2)
	f := (ch[0] + mul(h2, ch[1])) + mul(h4, ch[2]+mul(h2, ch[3]))
	al = math.FMA(h, f, al)
	e := mul(h, 0x3.fp-52)
	ub, lb := (al+e)+ah, (al-e)+ah
	if ub == lb {
		return ub
	}
	return atanRefine(x, ub)
}

// atanRefine is the accurate path of atan for 2^-27 <= |x|, a the result of the fast path.
func atanRefine(x, a float64) float64 {
	ch := [][2]float64{
		{-0x1.5555555555555p-2, -0x1.5555555555555p-56}, {0x1.999999999999ap-3, -0x1.999999999bcb8p-57},
		{-0x1.2492492492492p-3, -0x1.249242093c016p-57}}
	cl := [4]float64{0x1.c71c71c71c71cp-4, -0x1.745d1745d1265p-4, 0x1.3b13b115bcbc4p-4, -0x1.1107c41ad3253p-4}
	phi := asUint64(mul(math.Abs(a), 0x1.45f306dc9c883p6) + 256.5)
	i := int64(phi >> (52 - 8) & 0xff)
	var h, hl float64
	if i == 128 {
		h = -1.0 / x
		hl = mul(math.FMA(h, x, 1), h)
	} else {
		ta := math.Copysign(atanA[i][0], x)
		zta := mul(x, ta)
		ztal := math.FMA(x, ta, -zta)
		zmta := x - ta
		v := 1 + zta
		d := 1 - v
		ev := (d + zta) - ((d + v) - 1) + ztal
		r := 1.0 / v
		rl := mul(math.FMA(r, -v, 1.0)-mul(ev, r), r)
		h = mul(r, zmta)
		hl = math.FMA(r, zmta, -h) + mul(rl, zmta)
	}
	h2, h2l := atanMulDD(h, hl, h, hl)
	h4 := mul(h2, h2)
	h3, h3l := atanMulDD(h, hl, h2, h2l)
	fl := mul(h2, (cl[0]+mul(h2, cl[1]))+mul(h4, cl[2]+mul(h2, cl[3])))
	f, fl := atanPolyDD(h2, h2l, ch, fl)
	f, fl = atanMulDD(h3, h3l, f, fl)
	var ah, al, at float64
	if i == 0 {
		ah, al, at = h, f, fl
	} else {
		var df float64
		if i < 128 {
			df = mul(math.Copysign(1.0, x), atanA[i][1])
		}
		id := math.Copysign(float64(i), x)
		ah = mul(0x1.921fb54442dp-7, id)
		al = mul(0x1.8469898cc518p-55, id)
		at = mul(-0x1.fc8f8cbb5bf8p-104, id)
		al, at = atanAddDD(al, at, df, 0)
		al, at = atanAddDD(al, at, h, hl)
		al, at = atanAddDD(al, at, f, fl)
	}
	v0, v2 := fastTwoSum(ah, al)
	v1, v2 := fastTwoSum(v2, at)
	ax := math.Abs(x)
	t0, t1 := asUint64(v0), asUint64(v1)
	if (t1+1)&(^uint64(0)>>12) <= 2 || (t0>>52&0x7ff)-(t1>>52&0x7ff) > 103 {
		for _, d := range atanDB {
			if ax == d[0] {
				return math.Copysign(d[1], x) + mul(math.Copysign(1.0, x), d[2])
			}
		}
		if t1&(^uint64(0)>>12) == 0 {
			if (asUint64(v2)^t1)>>63 != 0 {
				t1--
			} else {
				t1++
			}
			v1 = asDouble(t1)
		}
	}
	return v1 + v0
}

// --- asin and acos

// asinPoly is asin(z + zl) as fh + fl from the table entry j of t = z^2 - j/128, as both functions use it.
func asinPoly(z, zl, t float64, j int) (float64, float64) {
	c := &asinCC[j]
	t2 := mul(t, t)
	d := mul(t, (c[2]+mul(t, c[3]))+mul(t2, (c[4]+mul(t, c[5]))+mul(t2, c[6]+mul(t, c[7]))))
	return mulDD(z, zl, c[0], c[1]+d)
}

// crAsin is the arcsine, correctly rounded; NaN for |x| > 1.
func crAsin(x float64) float64 {
	ixu := asUint64(x)
	ax := ixu << 1
	var t, z, zl, jd, f0h, f0l, eps float64
	if ax > 0x7fc0000000000000 { // |x| > 0.5
		k := ixu >> 63
		f0h, f0l = asinOff[k][0], asinOff[k][1]
		if ax >= 0x7fe0000000000000 { // |x| >= 1
			if ax == 0x7fe0000000000000 {
				return f0h + f0l
			}
			if ax > 0xffe0000000000000 {
				return x + x
			}
			return math.NaN()
		}
		t = 2 - mul(2, math.Abs(x))
		jd = math.RoundToEven(mul(t, 0x1p5))
		z = math.Copysign(math.Sqrt(t), -x)
		zl = mul(math.FMA(z, z, -t), mul(-0.5/t, z))
		t = mul(0.25, t) - mul(jd, 0x1p-7)
		eps = mul(math.Abs(mul(z, t)), 0x1.99p-52)
	} else {
		if ax < 0x7cae26e892247dec {
			return math.FMA(0x1p-55, x, x)
		}
		t = mul(x, x)
		jd = math.RoundToEven(mul(t, 0x1p7))
		t = math.FMA(x, x, mul(-0x1p-7, jd))
		z = x
		eps = mul(math.Abs(mul(z, t)), 0x1.77p-52)
	}
	fh, fl := asinPoly(z, zl, t, int(jd))
	fh, fl = fastSum(f0h, f0l, fh, fl)
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if lb != ub {
		return asinRefine(x, lb)
	}
	return lb
}

// asinRotate is v + dv, the sine of the angle between the angle of x (a sine for asin, a cosine for acos, as sgn
// says) and the table angle j*pi/64, with ch + cl = sqrt(1 - x^2).
func asinRotate(ax, ch, cl float64, j int) (float64, float64) {
	const magic = 0x1.8p-4
	Ch, Cl, Sh, Sl := asinS[32-j][1], asinS[32-j][0], asinS[j][1], asinS[j][0]
	dsh, dsl := ax-Sh, -Sl
	dch, dcl := ch-Ch, cl-Cl
	Sc := math.FMA(Sh, dch, magic) - magic
	dSc := math.FMA(Sh, dch, -Sc)
	Cs := math.FMA(Ch, dsh, magic) - magic
	dCs := math.FMA(Ch, dsh, -Cs)
	v := Cs - Sc
	dv := (mul(Ch, dsl) + mul(Cl, dsh)) - (mul(Sh, dcl) + mul(Sl, dch)) - (dSc - dCs)
	return fastTwoSum(v, dv)
}

// sqrtOneMinusSquare is ch + cl = sqrt(1 - x^2).
func sqrtOneMinusSquare(x float64) (float64, float64) {
	s2 := mul(x, x)
	dx2 := math.FMA(x, x, -s2)
	c2h, c2l := fastTwoSum(1.0, -s2)
	c2l -= dx2
	c2h, c2l = fastTwoSum(c2h, c2l)
	ch := math.Sqrt(c2h)
	return ch, mul(c2l-math.FMA(ch, ch, -c2h), 0.5/ch)
}

// asinSeries is the Taylor series of asin at v + dv, times v + dv.
func asinSeries(v, dv, v2, dv2 float64) (float64, float64) {
	ct := &asinCT
	fl := mul(v2, ct[0]+mul(v2, ct[1]+mul(v2, ct[2])))
	fh, fl := polyDD(v2, dv2, asinC[:], fl)
	return mulDD(v, dv, fh, fl)
}

func asinRefine(x, phi float64) float64 {
	ch, cl := sqrtOneMinusSquare(x)
	jf := math.RoundToEven(mul(math.Abs(phi), 0x1.45f306dc9c883p+4))
	v, dv := asinRotate(math.Abs(x), ch, cl, int(jf))
	sgn := math.Copysign(1.0, x)
	jt := mul(jf, sgn)
	v2, dv2 := mulDD(v, dv, v, dv)
	v, dv = mul(v, sgn), mul(dv, sgn)
	fh, fl := asinSeries(v, dv, v2, dv2)

	const pih, pil, pis = 0x1.921fb54442dp-5, 0x1.8469898cc518p-53, -0x1.fc8f8cbb5bf6cp-102
	ph, pl, ps := mul(jt, pih), mul(jt, pil), mul(jt, pis)
	pl, ps = fastSum(fh, fl, pl, ps)
	ph, pl = fastTwoSum(ph, pl)
	pl, ps = fastTwoSum(pl, ps)
	ph, pl = fastTwoSum(ph, pl)
	pl, _ = fastTwoSum(pl, ps)

	th, tl := asUint64(ph), asUint64(pl)
	tn := th&(0x7ff<<52) - 53<<52
	tl &= ^uint64(0) >> 1
	gap := tn - tl
	res := ph + pl
	if gap <= 2 || gap>>52 > 47 {
		ax := math.Abs(x)
		a, b := 0, len(asinDB)
		for a+1 < b {
			m := (a + b) / 2
			if asinDB[m][0] <= ax {
				a = m
			} else {
				b = m
			}
		}
		if asinDB[a][0] == ax {
			if x > 0 {
				return asinDB[a][1] + asinDB[a][2]
			}
			return -asinDB[a][1] - asinDB[a][2]
		}
	}
	return res
}

// crAcos is the arccosine, correctly rounded; NaN for |x| > 1.
func crAcos(x float64) float64 {
	ixu := asUint64(x)
	ax := ixu << 1
	var t, z, zl, jd, f0h, f0l, eps float64
	if ax > 0x7fc0000000000000 { // |x| > 0.5
		k := ixu >> 63
		f0h, f0l = acosOff[k][0], acosOff[k][1]
		if ax >= 0x7fe0000000000000 {
			if ax == 0x7fe0000000000000 {
				return f0h + f0l
			}
			if ax > 0xffe0000000000000 {
				return x + x
			}
			return math.NaN()
		}
		t = 2 - mul(2, math.Abs(x))
		jd = math.RoundToEven(mul(t, 0x1p5))
		z = math.Copysign(math.Sqrt(t), x)
		zl = mul(math.FMA(z, z, -t), mul(-0.5/t, z))
		t = mul(0.25, t) - mul(jd, 0x1p-7)
		eps = mul(math.Abs(mul(z, t)), 0x1.8cp-52) + 0x1p-105
	} else {
		f0h, f0l = 0x1.921fb54442d18p+0, 0x1.1a62633145c07p-54
		if ax <= 0x7e00000000000000 { // |x| < 2^-15
			const c = -0x1.5555555555555p-3
			var v float64
			if ax > 0x791967670d2e8fe8 {
				v = mul(mul(x, x), mul(c, x))
			}
			h, w := fastTwoSum(f0h, -x)
			l := v + (w + f0l)
			const eps1 = 0x1.34p-79
			lb, ub := h+(l-eps1), h+(l+eps1)
			if lb != ub {
				return acosRefine(x, lb)
			}
			return lb
		}
		t = mul(x, x)
		jd = math.RoundToEven(mul(t, 0x1p7))
		t = math.FMA(x, x, mul(-0x1p-7, jd))
		z = -x
		eps = mul(mul(z, t), 0x1.81p-52)
	}
	fh, fl := asinPoly(z, zl, t, int(jd))
	fh, fl = fastSum(f0h, f0l, fh, fl)
	lb, ub := fh+(fl-eps), fh+(fl+eps)
	if lb != ub {
		return acosRefine(x, lb)
	}
	return lb
}

func acosRefine(x, phi float64) float64 {
	ch, cl := sqrtOneMinusSquare(x)
	jf := int(math.RoundToEven(mul(math.Abs(phi-0x1.921fb54442d18p+0), 0x1.45f306dc9c883p+4)))
	v, dv := asinRotate(math.Abs(x), ch, cl, jf)
	sgn := math.Copysign(1.0, x)
	jt := 32 - mul(float64(jf), sgn)
	v2, dv2 := mulDD(v, dv, v, dv)
	v, dv = mul(v, -sgn), mul(dv, -sgn)
	fh, fl := asinSeries(v, dv, v2, dv2)

	ph, pl, ps := mul(jt, 0x1.921fb54442dp-5), mul(0x1.8469898cc518p-53, jt), mul(-0x1.fc8f8cbb5bf6cp-102, jt)
	pl, ps = sumDD(fh, fl, pl, ps)
	ph, pl = fastTwoSum(ph, pl)
	pl, ps = fastTwoSum(pl, ps)
	ph, pl = fastTwoSum(ph, pl)
	pl, ps = fastTwoSum(pl, ps)
	t := asUint64(pl)
	e := int64(t>>52&0x7ff) - 1023
	e = 52 - (107 + e)
	e = min(max(e, 0), 52)
	m := uint64(1)<<52 - uint64(1)<<e
	if e == 0 {
		e = 64
	}
	if (t+uint64(1)<<(e-1))&m == 0 {
		switch x {
		case 0x1.ffffffffffdc0p-1:
			return 0x1.8000000000024p-22 + 0x1p-76
		case 0x1.53ea6c7255e88p-4:
			return 0x1.7cdacb6bbe707p+0 + 0x1p-54
		case 0x1.fd737be914578p-11:
			return 0x1.91e006d41d8d8p+0 + 0x1.8p-53
		case 0x1.fffffffffff70p-1:
			return 0x1.8000000000009p-23 + 0x1p-77
		case 0x1.390e6939cd1a6p-5:
			return 0x1.8856a5d3296a4p+0 - 0x1p-109
		}
		if (asUint64(ps)^t)>>63 != 0 {
			t--
		} else {
			t++
		}
		pl = asDouble(t)
	}
	return ph + pl
}
