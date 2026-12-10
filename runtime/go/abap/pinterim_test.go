package abap

import (
	"fmt"
	"math/big"
	"math/rand/v2"
	"strings"
	"testing"
)

// The interim results of p on 128 bits (pinterim.go) against the big.Int arithmetic they stand in for: the same
// value, scale and sign, the same exception, and the restart with 63 digits at the same point, for random operands
// weighted towards the edges: the 31st and 32nd digit, ties, runs of nines and zeros, exponents far apart, zeros
// with many decimals.

// randomCoefficient is a coefficient of 0 to 31 digits with the patterns that reach the rounding edges.
func randomCoefficient(r *rand.Rand) *big.Int {
	n := r.IntN(32)
	if n == 0 {
		return new(big.Int)
	}
	var b strings.Builder
	switch r.IntN(6) {
	case 0: // nines
		b.WriteString(strings.Repeat("9", n))
	case 1: // a digit and zeros
		b.WriteByte(byte('1' + r.IntN(9)))
		b.WriteString(strings.Repeat("0", n-1))
	case 2: // a tie: digits, then 5, then zeros
		for b.Len() < n {
			b.WriteByte(byte('0' + r.IntN(10)))
		}
		s := []byte(b.String())
		s[0] = byte('1' + r.IntN(9))
		if k := r.IntN(n); k > 0 {
			s[k] = '5'
			for j := k + 1; j < n; j++ {
				s[j] = '0'
			}
		}
		b.Reset()
		b.Write(s)
	default:
		b.WriteByte(byte('1' + r.IntN(9)))
		for b.Len() < n {
			b.WriteByte(byte('0' + r.IntN(10)))
		}
	}
	c, _ := new(big.Int).SetString(b.String(), 10)
	return c
}

func randomInterim(r *rand.Rand) PInterim {
	c := randomCoefficient(r)
	var exp int
	switch r.IntN(4) {
	case 0:
		exp = -r.IntN(15) // the decimals of a p field
	case 1:
		exp = -r.IntN(70) // a quotient of small numbers
	case 2:
		exp = r.IntN(12) // a text such as 1E5
	default:
		exp = -r.IntN(32)
	}
	neg := r.IntN(2) == 0 && c.Sign() != 0
	if c.Sign() == 0 && r.IntN(3) == 0 {
		neg = false
	}
	return pinterimOf(decimal{neg: neg, coef: c, exp: exp})
}

// outcome is a result or what was raised, as text.
func outcome(f func() PInterim) (s string) {
	defer func() {
		if r := recover(); r != nil {
			switch r.(type) {
			case needMoreDigits:
				s = "restart with 63 digits"
			default:
				s = fmt.Sprintf("raised %v", r)
			}
		}
	}()
	x := f()
	d := x.dec()
	return fmt.Sprintf("neg=%v coef=%s exp=%d wide=%v", d.neg, d.coef, d.exp, x.wide != nil)
}

func decOutcome(f func() decimal) string {
	return outcome(func() PInterim { return pinterimOf(f()) })
}

func TestPInterimAgainstBig(t *testing.T) {
	r := rand.New(rand.NewPCG(1, 2))
	ref := &calc{ct: CalcP, digits: 31}
	ops := []struct {
		name string
		op   Op
		fast func(a, b PInterim) PInterim
	}{
		{"+", OpAdd, P31.Add},
		{"-", OpSubtract, P31.Subtract},
		{"*", OpMultiply, P31.Multiply},
		{"/", OpDivide, P31.Divide},
		{"DIV", OpDiv, P31.Div},
		{"MOD", OpMod, P31.Mod},
	}
	fails := 0
	for i := range 300_000 {
		a, b := randomInterim(r), randomInterim(r)
		if i%7 == 0 {
			b = IntOperand(int64(r.IntN(2000) - 1000)) // small divisors and factors, as in business code
		}
		for _, o := range ops {
			got := outcome(func() PInterim { return o.fast(a, b) })
			want := decOutcome(func() decimal { return ref.pOp(o.op, a.dec(), b.dec()) })
			if got != want && fails < 20 {
				fails++
				t.Errorf("%s %s %s: got %s, want %s", a.dec().plain(), o.name, b.dec().plain(), got, want)
			}
		}
		for _, fn := range []Func{FnNegate, FnAbs, FnSign, FnCeil, FnFloor, FnTrunc, FnFrac} {
			got := outcome(func() PInterim { return P31.Unary(fn, a) })
			want := decOutcome(func() decimal { return ref.pUnary(fn, a.dec()) })
			if got != want && fails < 20 {
				fails++
				t.Errorf("function %d of %s: got %s, want %s", fn, a.dec().plain(), got, want)
			}
		}
		for _, to := range []Type{TypeP(8, 2), TypeP(16, 0), TypeP(16, 14), TypeP(3, 1)} {
			got, gotErr := ResultPP(a, to)
			want, wantErr := arithmeticOverflow(decimalPP(a.dec(), to))
			if (got != want || gotErr != wantErr) && fails < 20 {
				fails++
				t.Errorf("%s into %v: got %v %v, want %v %v", a.dec().plain(), to, got, gotErr, want, wantErr)
			}
		}
		gi, gie := ResultPI(a, TypeI)
		wi, wie := arithmeticOverflow(decimalPI(a.dec(), TypeI))
		g8, g8e := ResultPInt8(a, TypeInt8)
		w8, w8e := arithmeticOverflow(decimalPInt8(a.dec(), TypeInt8))
		if (gi != wi || gie != wie || g8 != w8 || g8e != w8e) && fails < 20 {
			fails++
			t.Errorf("%s into i and int8: got %v %v %v %v, want %v %v %v %v", a.dec().plain(), gi, gie, g8, g8e, wi, wie, w8, w8e)
		}
	}
}

func TestU256Digits(t *testing.T) {
	for n := range 78 {
		if got := pow10u[n].digits(); got != n+1 {
			t.Errorf("digits(10^%d) = %d", n, got)
		}
		if n > 0 {
			v := pow10u[n].sub(u256{1})
			if got := v.digits(); got != n {
				t.Errorf("digits(10^%d - 1) = %d", n, got)
			}
		}
	}
}
