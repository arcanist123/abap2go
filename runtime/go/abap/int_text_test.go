package abap

import (
	"fmt"
	"math"
	"testing"
)

// The integer fast paths give what the general decimal path gives.
func TestIntegerTextMatchesDecimalPath(t *testing.T) {
	values := []int64{0, 1, -1, 7, -7, 9, 10, -10, 99, 100, -999, 12345, -12345, 999999999, -1000000000,
		math.MaxInt32, math.MinInt32, math.MaxInt64, math.MinInt64, math.MinInt64 + 1}
	for _, v := range values {
		for n := 1; n <= 22; n++ {
			if got, want := integerC(v, n), FromUTF8(numberToC(decimalFromInt64(v), n)); got != want {
				t.Errorf("integerC(%d, %d) = %q, want %q", v, n, ToUTF8(got), ToUTF8(want))
			}
			if got, want := integerN(v, Type{Length: n}),
				FromUTF8(fitRight(decimalFromInt64(v).digits(), n, "0")); got != want {
				t.Errorf("integerN(%d, %d) = %q, want %q", v, n, ToUTF8(got), ToUTF8(want))
			}
		}
		if got, want := integerString(v), FromUTF8(numberToString(decimalFromInt64(v))); got != want {
			t.Errorf("integerString(%d) = %q, want %q", v, ToUTF8(got), ToUTF8(want))
		}
	}
}

var benchText string

func BenchmarkConvIntC(b *testing.B) {
	to := Type{Kind: KindC, Length: 10}
	for i := 0; i < b.N; i++ {
		benchText, _ = ConvIntC(int64(i%1000), TypeI, to)
	}
}

func BenchmarkConvIntString(b *testing.B) {
	for i := 0; i < b.N; i++ {
		benchText, _ = ConvIntString(int64(-i), TypeI, TypeI)
	}
}

// intOutcome runs f and gives its result, or the text of the error it returns or raises.
func intOutcome[T any](f func() (T, error)) (s string) {
	defer func() {
		if r := recover(); r != nil {
			s = fmt.Sprint("raised ", r)
		}
	}()
	v, err := f()
	if err != nil {
		return fmt.Sprint("error ", err)
	}
	return fmt.Sprintf("%v", v)
}

// A p calculation of integers calculated in int64 ends as the p calculation does, in every result field type the
// compiler gives it: results within int64 (the compiler proves at most 18 digits), no product into a string (its
// scale shows there).
func TestIntegerCalculationMatchesP(t *testing.T) {
	ints := []int64{0, 1, -1, 2, -2, 3, -3, 7, -7, 10, -10, 999, -1000, 123456, -987654,
		math.MaxInt32, math.MinInt32, 99999999999, -99999999999}
	type op struct {
		name string
		i    func(a, b int64) int64
		p    func(a, b PInterim) PInterim
	}
	ops := []op{
		{"+", AddInt8, P31.Add}, {"-", SubtractInt8, P31.Subtract}, {"*", MultiplyInt8, P31.Multiply},
		{"DIV", DivInt8, P31.Div}, {"MOD", ModInt8, P31.Mod},
		{"abs", func(a, _ int64) int64 { return UnaryInt8(FnAbs, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnAbs, a) }},
		{"sign", func(a, _ int64) int64 { return UnaryInt8(FnSign, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnSign, a) }},
		{"frac", func(a, _ int64) int64 { return UnaryInt8(FnFrac, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnFrac, a) }},
		{"-x", func(a, _ int64) int64 { return UnaryInt8(FnNegate, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnNegate, a) }},
		{"ceil", func(a, _ int64) int64 { return UnaryInt8(FnCeil, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnCeil, a) }},
		{"trunc", func(a, _ int64) int64 { return UnaryInt8(FnTrunc, a) }, func(a, _ PInterim) PInterim { return P31.Unary(FnTrunc, a) }},
	}
	targets := []Type{
		{Kind: KindC, Length: 1}, {Kind: KindC, Length: 2}, {Kind: KindC, Length: 4}, {Kind: KindC, Length: 10},
		{Kind: KindC, Length: 12}, {Kind: KindC, Length: 30}, {Kind: KindString},
		{Kind: KindN, Length: 1}, {Kind: KindN, Length: 3}, {Kind: KindN, Length: 12}, {Kind: KindN, Length: 25},
		{Kind: KindP, Length: 2}, {Kind: KindP, Length: 8, Decimals: 2}, {Kind: KindP, Length: 16, Decimals: 3},
	}
	viaInt := map[Kind]func(int64, Type) (any, error){
		KindC:      func(v int64, to Type) (any, error) { return boxed(ResultIntPC(v, to)) },
		KindString: func(v int64, to Type) (any, error) { return boxed(ResultIntPString(v, to)) },
		KindN:      func(v int64, to Type) (any, error) { return boxed(ResultIntPN(v, to)) },
		KindP:      func(v int64, to Type) (any, error) { return boxed(ResultIntPP(v, to)) },
	}
	viaP := map[Kind]func(PInterim, Type) (any, error){
		KindC:      func(x PInterim, to Type) (any, error) { return boxed(ResultPC(x, to)) },
		KindString: func(x PInterim, to Type) (any, error) { return boxed(ResultPString(x, to)) },
		KindN:      func(x PInterim, to Type) (any, error) { return boxed(ResultPN(x, to)) },
		KindP:      func(x PInterim, to Type) (any, error) { return boxed(ResultPP(x, to)) },
	}
	for _, o := range ops {
		for _, a := range ints {
			for _, b := range ints {
				if o.name == "*" && (a > 1e9 || a < -1e9 || b > 1e9 || b < -1e9) {
					continue // beyond 18 digits
				}
				for _, to := range targets {
					if o.name == "*" && to.Kind == KindString {
						continue
					}
					got := intOutcome(func() (any, error) { return viaInt[to.Kind](o.i(a, b), to) })
					want := intOutcome(func() (any, error) {
						return viaP[to.Kind](o.p(IntOperand(a), IntOperand(b)), to)
					})
					if got != want {
						t.Errorf("%d %s %d into %v: int64 gives %q, p gives %q", a, o.name, b, to, got, want)
					}
				}
			}
		}
	}
}

func BenchmarkResultIntPCMod(b *testing.B) {
	to := Type{Kind: KindC, Length: 10}
	for i := 0; i < b.N; i++ {
		benchText, _ = ResultIntPC(ModInt8(int64(int32(i)), 1000), to)
	}
}

func BenchmarkResultPCMod(b *testing.B) {
	to := Type{Kind: KindC, Length: 10}
	for i := 0; i < b.N; i++ {
		benchText, _ = ResultPC(P31.Mod(IntOperand(int64(int32(i))), IntOperand(1000)), to)
	}
}
