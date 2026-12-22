// pow of binary floating point numbers, ported from Arm's optimized-routines (math/scalar/ha/pow.c), the algorithm
// of the GNU C library's pow since version 2.28, in its form without fused multiply-add. The tables and the licence
// are in fpow_data.go.
//
// Copyright (c) 2018-2026, Arm Limited.
// SPDX-License-Identifier: MIT OR Apache-2.0 WITH LLVM-exception
//
// Every product that is added to something is converted with float64( ): the Go compiler may otherwise fuse the
// two into one multiply-add, which rounds once instead of twice and changes the last bit.

package abap

import "math"

const (
	powLogTableBits = 7
	expTableBits    = 7
	powSignBias     = 0x800 << expTableBits
	powLogOff       = 0x3fe6955500000000
)

func asDouble(u uint64) float64 { return math.Float64frombits(u) }
func asUint64(f float64) uint64 { return math.Float64bits(f) }
func top12(x float64) uint32    { return uint32(asUint64(x) >> 52) }

// powCheckInt is 0 if the bits iy of a non-zero finite number are no integer, 1 an odd and 2 an even integer.
func powCheckInt(iy uint64) int {
	e := int(iy >> 52 & 0x7ff)
	switch {
	case e < 0x3ff:
		return 0
	case e > 0x3ff+52:
		return 2
	case iy&(1<<(0x3ff+52-e)-1) != 0:
		return 0
	case iy&(1<<(0x3ff+52-e)) != 0:
		return 1
	}
	return 2
}

// zeroInfNaN tells whether the bits i are those of a zero, an infinity or a NaN.
func zeroInfNaN(i uint64) bool { return 2*i-1 >= 2*asUint64(math.Inf(1))-1 }

// powLog is log(x) as y + tail, tail with about 15 more bits. ix are the bits of x, a subnormal x normalized with
// the sign bit as part of the exponent.
func powLog(ix uint64) (y, tail float64) {
	tmp := ix - powLogOff
	i := (tmp >> (52 - powLogTableBits)) % (1 << powLogTableBits)
	k := int64(tmp) >> 52
	iz := ix - tmp&(0xfff<<52)
	z := asDouble(iz)
	kd := float64(k)
	invc, logc, logctail := asDouble(powLogTab[i][0]), asDouble(powLogTab[i][1]), asDouble(powLogTab[i][2])
	a := func(j int) float64 { return asDouble(powLogPoly[j]) }

	// r = z/c - 1, split so that rhi, rlo and rhi*rhi are exact.
	zhi := asDouble((iz + 1<<31) & 0xFFFFFFFF00000000)
	zlo := z - zhi
	rhi := float64(zhi*invc) - 1.0
	rlo := float64(zlo * invc)
	r := rhi + rlo

	t1 := float64(kd*asDouble(powLn2hi)) + logc
	t2 := t1 + r
	lo1 := float64(kd*asDouble(powLn2lo)) + logctail
	lo2 := t1 - t2 + r

	ar := float64(a(0) * r)
	ar2 := float64(r * ar)
	ar3 := float64(r * ar2)
	arhi := float64(a(0) * rhi)
	arhi2 := float64(rhi * arhi)
	hi := t2 + arhi2
	lo3 := float64(rlo * (ar + arhi))
	lo4 := t2 - hi + arhi2
	p := float64(ar3 * (a(1) + float64(r*a(2)) +
		float64(ar2*(a(3)+float64(r*a(4))+float64(ar2*(a(5)+float64(r*a(6))))))))
	lo := lo1 + lo2 + lo3 + lo4 + p
	y = hi + lo
	return y, hi - y + lo
}

// powSpecialCase is scale * (1 + tmp) where that may overflow or underflow; sbits are the bits of scale, with an
// exponent that may have run into the sign bit, ki the k of the reduction.
func powSpecialCase(tmp float64, sbits, ki uint64) float64 {
	if ki&0x80000000 == 0 {
		// k > 0: the exponent of scale may have overflowed by up to 460.
		scale := asDouble(sbits - 1009<<52)
		y := scale + float64(scale*tmp)
		return y * 0x1p1009
	}
	// k < 0: rounded to 53 bits before it is scaled into the subnormal range, against double rounding.
	sbits += 1022 << 52
	scale := asDouble(sbits)
	y := scale + float64(scale*tmp)
	if math.Abs(y) < 1.0 {
		one := 1.0
		if y < 0.0 {
			one = -1.0
		}
		lo := scale - y + float64(scale*tmp)
		hi := one + y
		lo = one - hi + y + lo
		y = (hi + lo) - one
		if y == 0.0 {
			y = asDouble(sbits & 0x8000000000000000)
		}
	}
	return 0x1p-1022 * y
}

// powExp is exp(x + xtail), negative if signBias is powSignBias.
func powExp(x, xtail float64, signBias uint64) float64 {
	abstop := top12(x) & 0x7ff
	if abstop-top12(0x1p-54) >= top12(512.0)-top12(0x1p-54) {
		if abstop-top12(0x1p-54) >= 0x80000000 {
			// tiny x
			if signBias != 0 {
				return -(1.0 + x)
			}
			return 1.0 + x
		}
		if abstop >= top12(1024.0) {
			if asUint64(x)>>63 != 0 {
				return powUnderflow(signBias)
			}
			return powOverflow(signBias)
		}
		abstop = 0 // large x, below
	}
	const n = 1 << expTableBits
	z := float64(asDouble(expInvLn2N) * x)
	kd := z + asDouble(expShift)
	ki := asUint64(kd)
	kd -= asDouble(expShift)
	r := x + float64(kd*asDouble(expNegLn2hiN)) + float64(kd*asDouble(expNegLn2loN))
	r += xtail
	idx := 2 * (ki % n)
	top := (ki + signBias) << (52 - expTableBits)
	tail := asDouble(expTab[idx])
	sbits := expTab[idx+1] + top
	c := func(j int) float64 { return asDouble(expPoly[j]) }
	r2 := float64(r * r)
	tmp := tail + r + float64(r2*(c(0)+float64(r*c(1)))) + float64(float64(r2*r2)*(c(2)+float64(r*c(3))))
	if abstop == 0 {
		return powSpecialCase(tmp, sbits, ki)
	}
	scale := asDouble(sbits)
	return scale + float64(scale*tmp)
}

func powOverflow(sign uint64) float64 {
	if sign != 0 {
		return math.Inf(-1)
	}
	return math.Inf(1)
}

func powUnderflow(sign uint64) float64 {
	if sign != 0 {
		return math.Copysign(0, -1)
	}
	return 0
}

// libmPow is x ** y with the results of C's pow( ): an infinity where the result overflows, 0 where it underflows,
// NaN for a negative x and a y that is no integer.
func libmPow(x, y float64) float64 {
	var signBias uint64
	ix, iy := asUint64(x), asUint64(y)
	topx, topy := top12(x), top12(y)
	if topx-0x001 >= 0x7ff-0x001 || (topy&0x7ff)-0x3be >= 0x43e-0x3be {
		// x below 2^-1022, infinite or NaN, or |y| below 2^-65, from 2^63, infinite or NaN
		if zeroInfNaN(iy) {
			switch {
			case 2*iy == 0:
				return 1.0
			case ix == asUint64(1.0):
				return 1.0
			case 2*ix > 2*asUint64(math.Inf(1)) || 2*iy > 2*asUint64(math.Inf(1)):
				return x + y
			case 2*ix == 2*asUint64(1.0):
				return 1.0
			case (2*ix < 2*asUint64(1.0)) == (iy>>63 == 0):
				return 0.0 // |x| < 1 and y = inf, or |x| > 1 and y = -inf
			}
			return y * y
		}
		if zeroInfNaN(ix) {
			x2 := x * x
			if ix>>63 != 0 && powCheckInt(iy) == 1 {
				x2 = -x2
			}
			if iy>>63 != 0 {
				return 1 / x2
			}
			return x2
		}
		// x and y are finite and not zero
		if ix>>63 != 0 {
			switch powCheckInt(iy) {
			case 0:
				return math.NaN()
			case 1:
				signBias = powSignBias
			}
			ix &= 0x7fffffffffffffff
			topx &= 0x7ff
		}
		if (topy&0x7ff)-0x3be >= 0x43e-0x3be {
			// y is even here
			if ix == asUint64(1.0) {
				return 1.0
			}
			if topy&0x7ff < 0x3be {
				// |y| < 2^-65: x ** y is about 1 + y * log(x)
				if ix > asUint64(1.0) {
					return 1.0 + y
				}
				return 1.0 - y
			}
			if (ix > asUint64(1.0)) == (topy < 0x800) {
				return powOverflow(0)
			}
			return powUnderflow(0)
		}
		if topx == 0 {
			// subnormal x: normalized so that its exponent becomes negative
			ix = asUint64(x*0x1p52) & 0x7fffffffffffffff
			ix -= 52 << 52
		}
	}
	hi, lo := powLog(ix)
	// y * (hi + lo), split so that the products are exact
	yhi := asDouble(iy & 0xFFFFFFFFF8000000)
	ylo := y - yhi
	lhi := asDouble(asUint64(hi) & 0xFFFFFFFFF8000000)
	llo := hi - lhi + lo
	ehi := float64(yhi * lhi)
	elo := float64(ylo*lhi) + float64(y*llo)
	return powExp(ehi, elo, signBias)
}
