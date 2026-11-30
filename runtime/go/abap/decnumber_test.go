package abap

import (
	"bufio"
	"math/big"
	"os"
	"strconv"
	"strings"
	"testing"
)

// TestDecNumberFile compares dfExp, dfLn and dfLog10 with the lines of the file named by ABAP2GO_DECNUMBER_CASES:
// exp, log or log10, the operand and the expected result as decNumber writes numbers, separated by tabs, "Infinity"
// for an overflow.
func TestDecNumberFile(t *testing.T) {
	name := os.Getenv("ABAP2GO_DECNUMBER_CASES")
	if name == "" {
		t.Skip("ABAP2GO_DECNUMBER_CASES not set")
	}
	f, err := os.Open(name)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	parse := func(s string) decimal {
		mantissa, expText, _ := strings.Cut(s, "E")
		exp := 0
		if expText != "" {
			if exp, err = strconv.Atoi(expText); err != nil {
				t.Fatal(err)
			}
		}
		mantissa, neg := strings.CutPrefix(mantissa, "-")
		whole, fraction, _ := strings.Cut(mantissa, ".")
		coef, ok := new(big.Int).SetString(whole+fraction, 10)
		if !ok {
			t.Fatalf("number %q", s)
		}
		return decimal{neg: neg, coef: coef, exp: exp - len(fraction)}
	}
	s := bufio.NewScanner(f)
	n, bad := 0, 0
	for s.Scan() {
		p := strings.Split(strings.TrimSpace(s.Text()), "\t")
		if len(p) != 3 {
			continue
		}
		a := parse(p[1])
		var got decimal
		ok := true
		switch p[0] {
		case "exp":
			got, ok = dfExp(a)
		case "log":
			got = dfLn(a)
		case "log10":
			got = dfLog10(a)
		default:
			t.Fatalf("function %q", p[0])
		}
		n++
		same := !ok && p[2] == "Infinity"
		if ok && p[2] != "Infinity" {
			want := parse(p[2])
			same = got.neg == want.neg && got.exp == want.exp && got.coef.Cmp(want.coef) == 0
		}
		if !same {
			bad++
			if bad <= 20 {
				t.Errorf("%s(%s): %v %s E%d, want %s", p[0], p[1], got.neg, got.coef, got.exp, p[2])
			}
		}
	}
	if err := s.Err(); err != nil {
		t.Fatal(err)
	}
	t.Logf("%d cases, %d differ", n, bad)
}

func BenchmarkDecfloatExp(b *testing.B) {
	a := decimal{coef: big.NewInt(12345678901), exp: -9}
	for b.Loop() {
		dfExp(a)
	}
}

func BenchmarkDecfloatLn(b *testing.B) {
	a := decimal{coef: big.NewInt(12345678901), exp: -9}
	for b.Loop() {
		dfLn(a)
	}
}
