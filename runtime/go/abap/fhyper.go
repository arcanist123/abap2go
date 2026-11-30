// sinh, cosh, tanh and log10 of binary floating point numbers, ported from the GNU C library 2.31
// (sysdeps/ieee754/dbl-64/e_sinh.c, e_cosh.c, s_tanh.c, s_expm1.c and e_log10.c), whose code for these functions is
// Sun Microsystems' fdlibm. They call the library's exp and log, which are libmExp and libmLog (fexplog.go).
//
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
//
// As in fpow.go, every product that is added to something is converted with float64( ), so that the Go compiler
// does not fuse the two.

package abap

import "math"

func highWord(x float64) uint32 { return uint32(asUint64(x) >> 32) }
func lowWord(x float64) uint32  { return uint32(asUint64(x)) }

// withHighWord is x with the upper 32 bits replaced by hi.
func withHighWord(x float64, hi uint32) float64 {
	return asDouble(uint64(hi)<<32 | uint64(lowWord(x)))
}

// libmExpm1 is e ** x - 1 with the results of C's expm1( ).
func libmExpm1(x float64) float64 {
	const (
		huge       = 1.0e+300
		tiny       = 1.0e-300
		oThreshold = 7.09782712893383973096e+02
		ln2Hi      = 6.93147180369123816490e-01
		ln2Lo      = 1.90821492927058770002e-10
		invln2     = 1.44269504088896338700e+00
		q1         = -3.33333333333331316428e-02
		q2         = 1.58730158725481460165e-03
		q3         = -7.93650757867487942473e-05
		q4         = 4.00821782732936239552e-06
		q5         = -2.01099218183624371326e-07
	)
	hx := highWord(x)
	xsb := hx & 0x80000000
	hx &= 0x7fffffff

	if hx >= 0x4043687A { // |x| >= 56 ln2
		if hx >= 0x40862E42 { // |x| >= 709.78...
			if hx >= 0x7ff00000 {
				if hx&0xfffff|lowWord(x) != 0 {
					return x + x // NaN
				}
				if xsb == 0 {
					return x
				}
				return -1
			}
			if x > oThreshold {
				return math.Inf(1)
			}
		}
		if xsb != 0 { // x < -56 ln2
			return tiny - 1
		}
	}

	var hi, lo, c, t float64
	var k int32
	switch {
	case hx > 0x3fd62e42: // |x| > 0.5 ln2
		if hx < 0x3FF0A2B2 { // and |x| < 1.5 ln2
			if xsb == 0 {
				hi, lo, k = x-ln2Hi, ln2Lo, 1
			} else {
				hi, lo, k = x+ln2Hi, -ln2Lo, -1
			}
		} else {
			half := 0.5
			if xsb != 0 {
				half = -0.5
			}
			k = int32(float64(invln2*x) + half)
			t = float64(k)
			hi = x - float64(t*ln2Hi) // t*ln2Hi is exact here
			lo = t * ln2Lo
		}
		x = hi - lo
		c = (hi - x) - lo
	case hx < 0x3c900000: // |x| < 2^-54
		t = huge + x
		return x - (t - (huge + x))
	}

	// x is now in the primary range
	hfx := 0.5 * x
	hxs := x * hfx
	r1 := 1 + float64(hxs*q1)
	h2 := hxs * hxs
	r2 := q2 + float64(hxs*q3)
	h4 := h2 * h2
	r3 := q4 + float64(hxs*q5)
	r1 = r1 + float64(h2*r2) + float64(h4*r3)
	t = 3.0 - float64(r1*hfx)
	e := hxs * ((r1 - t) / (6.0 - float64(x*t)))
	if k == 0 {
		return x - (float64(x*e) - hxs) // c is 0
	}
	e = float64(x*(e-c)) - c
	e -= hxs
	switch {
	case k == -1:
		return float64(0.5*(x-e)) - 0.5
	case k == 1:
		if x < -0.25 {
			return -2.0 * (e - (x + 0.5))
		}
		return 1 + float64(2.0*(x-e))
	case k <= -2 || k > 56: // exp(x) - 1 suffices
		y := 1 - (e - x)
		y = withHighWord(y, highWord(y)+uint32(k)<<20)
		return y - 1
	}
	var y float64
	if k < 20 {
		t = withHighWord(1, 0x3ff00000-(0x200000>>k)) // 1 - 2^-k
		y = t - (e - x)
	} else {
		t = withHighWord(1, uint32(0x3ff-k)<<20) // 2^-k
		y = x - (e + t)
		y += 1
	}
	return withHighWord(y, highWord(y)+uint32(k)<<20)
}

// libmSinh is the hyperbolic sine with the results of C's sinh( ): an infinity where the result overflows.
func libmSinh(x float64) float64 {
	const shuge = 1.0e307
	jx := highWord(x)
	ix := jx & 0x7fffffff
	if ix >= 0x7ff00000 {
		return x + x
	}
	h := 0.5
	if jx&0x80000000 != 0 {
		h = -h
	}
	if ix < 0x40360000 { // |x| < 22
		if ix < 0x3e300000 && shuge+x > 1 { // |x| < 2^-28
			return x
		}
		t := libmExpm1(math.Abs(x))
		if ix < 0x3ff00000 {
			return h * (float64(2.0*t) - float64(t*t)/(t+1))
		}
		return h * (t + t/(t+1))
	}
	if ix < 0x40862e42 { // |x| < log(maxdouble)
		return h * libmExp(math.Abs(x))
	}
	lx := lowWord(x)
	if ix < 0x408633ce || ix == 0x408633ce && lx <= 0x8fb9f87d { // below the overflow threshold
		w := libmExp(0.5 * math.Abs(x))
		t := h * w
		return t * w
	}
	return x * shuge
}

// libmCosh is the hyperbolic cosine with the results of C's cosh( ): +Inf where the result overflows.
func libmCosh(x float64) float64 {
	ix := highWord(x) & 0x7fffffff
	if ix < 0x40360000 { // |x| < 22
		if ix < 0x3fd62e43 { // |x| < 0.5 ln2
			if ix < 0x3c800000 {
				return 1
			}
			t := libmExpm1(math.Abs(x))
			w := 1 + t
			return 1 + float64(t*t)/(w+w)
		}
		t := libmExp(math.Abs(x))
		return float64(0.5*t) + 0.5/t
	}
	if ix < 0x40862e42 {
		return 0.5 * libmExp(math.Abs(x))
	}
	lx := lowWord(x)
	if ix < 0x408633ce || ix == 0x408633ce && lx <= 0x8fb9f87d {
		w := libmExp(0.5 * math.Abs(x))
		t := 0.5 * w
		return t * w
	}
	if ix >= 0x7ff00000 {
		return x * x
	}
	return math.Inf(1)
}

// libmTanh is the hyperbolic tangent with the results of C's tanh( ).
func libmTanh(x float64) float64 {
	const tiny = 1.0e-300
	jx := highWord(x)
	ix := jx & 0x7fffffff
	neg := jx&0x80000000 != 0
	if ix >= 0x7ff00000 {
		if !neg {
			return 1/x + 1
		}
		return 1/x - 1
	}
	var z float64
	if ix < 0x40360000 { // |x| < 22
		if ix|lowWord(x) == 0 {
			return x // a zero of either sign
		}
		if ix < 0x3c800000 { // |x| < 2^-55
			return x * (1 + x)
		}
		if ix >= 0x3ff00000 { // |x| >= 1
			t := libmExpm1(2 * math.Abs(x))
			z = 1 - 2/(t+2)
		} else {
			t := libmExpm1(-2 * math.Abs(x))
			z = -t / (t + 2)
		}
	} else {
		z = 1 - tiny
	}
	if neg {
		return -z
	}
	return z
}

// libmLog10 is the logarithm to base 10 with the results of C's log10( ): -Inf for a zero, NaN for a negative x.
func libmLog10(x float64) float64 {
	const (
		two54    = 1.80143985094819840000e+16
		ivln10   = 4.34294481903251816668e-01
		log102Hi = 3.01029995663611771306e-01
		log102Lo = 3.69423907715893078616e-13
	)
	hx := int32(highWord(x))
	var k int32
	if hx < 0x00100000 { // x < 2^-1022
		if uint32(hx)&0x7fffffff|lowWord(x) == 0 {
			return math.Inf(-1)
		}
		if hx < 0 {
			return math.NaN()
		}
		k -= 54
		x *= two54 // a subnormal number, scaled up
		hx = int32(highWord(x))
	}
	if hx >= 0x7ff00000 {
		return x + x
	}
	k += hx>>20 - 1023
	i := int32(uint32(k) & 0x80000000 >> 31)
	hx = hx&0x000fffff | (0x3ff-i)<<20
	y := float64(k + i)
	x = withHighWord(x, uint32(hx))
	z := float64(y*log102Lo) + float64(ivln10*libmLog(x))
	return z + float64(y*log102Hi)
}
