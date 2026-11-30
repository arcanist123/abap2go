// exp and log of binary floating point numbers, ported from Arm's optimized-routines (math/scalar/ha/exp.c and
// log.c), the algorithms of the GNU C library since version 2.28, in their form without fused multiply-add. exp
// shares its code and tables with the exponential of pow (fpow.go); the tables of log and the licence are in
// flog_data.go.
//
// Copyright (c) 2018-2026, Arm Limited.
// SPDX-License-Identifier: MIT OR Apache-2.0 WITH LLVM-exception
//
// As in fpow.go, every product that is added to something is converted with float64( ), so that the Go compiler
// does not fuse the two.

package abap

import "math"

const (
	logTableBits = 7
	logOff       = 0x3fe6000000000000
	logNearLow   = 0x3fee000000000000 // 1 - 0x1p-4
	logNearHigh  = 0x3ff1090000000000 // 1 + 0x1.09p-4
)

// libmExp is e ** x with the results of C's exp( ): +Inf where the result overflows, 0 where it underflows.
func libmExp(x float64) float64 {
	if math.IsNaN(x) {
		return x
	}
	return powExp(x, 0, 0) // exp(x + xtail) with no tail, and the sign of a positive result
}

// libmLog is the natural logarithm of x with the results of C's log( ): -Inf for a zero, NaN for a negative x.
func libmLog(x float64) float64 {
	ix := asUint64(x)
	if ix-logNearLow < logNearHigh-logNearLow {
		return logNearOne(x)
	}
	top := uint32(ix >> 48)
	if top-0x0010 >= 0x7ff0-0x0010 {
		// x below 2^-1022, infinite or NaN
		switch {
		case ix<<1 == 0:
			return math.Inf(-1)
		case ix == asUint64(math.Inf(1)), math.IsNaN(x):
			return x
		case top&0x8000 != 0:
			return math.NaN()
		}
		// x is subnormal, normalized
		ix = asUint64(x * 0x1p52)
		ix -= 52 << 52
	}
	// x = 2^k z with z in [logOff, 2 logOff), the range split into subintervals with c near the middle of each:
	// log(x) = log1p(z/c - 1) + log(c) + k ln 2
	tmp := ix - logOff
	i := (tmp >> (52 - logTableBits)) % (1 << logTableBits)
	k := int64(tmp) >> 52
	iz := ix - tmp&(0xfff<<52)
	invc, logc := asDouble(logTab[i][0]), asDouble(logTab[i][1])
	z := asDouble(iz)
	r := float64((z - asDouble(logTab2[i][0]) - asDouble(logTab2[i][1])) * invc)
	kd := float64(k)
	// hi + lo = r + log(c) + k ln 2
	w := float64(kd*asDouble(logLn2hi)) + logc
	hi := w + r
	lo := w - hi + r + float64(kd*asDouble(logLn2lo))

	a := func(j int) float64 { return asDouble(logPoly[j]) }
	r2 := float64(r * r)
	return lo + float64(r2*a(0)) +
		float64(float64(r*r2)*(a(1)+float64(r*a(2))+float64(r2*(a(3)+float64(r*a(4)))))) + hi
}

// logNearOne is log(x) for x close to 1.
func logNearOne(x float64) float64 {
	if x == 1 {
		return 0
	}
	b := func(j int) float64 { return asDouble(logPoly1[j]) }
	r := x - 1.0
	r2 := float64(r * r)
	r3 := float64(r * r2)
	y := float64(r3 * (b(1) + float64(r*b(2)) + float64(r2*b(3)) +
		float64(r3*(b(4)+float64(r*b(5))+float64(r2*b(6))+
			float64(r3*(b(7)+float64(r*b(8))+float64(r2*b(9))+float64(r3*b(10))))))))
	w := float64(r * 0x1p27)
	rhi := r + w - w
	rlo := r - rhi
	w = float64(float64(rhi*rhi) * b(0)) // b(0) is -0.5
	hi := r + w
	lo := r - hi + w
	lo += float64(float64(b(0)*rlo) * (rhi + r))
	y += lo
	y += hi
	return y
}
