package abap

import (
	"bufio"
	"math"
	"os"
	"strconv"
	"strings"
	"testing"
)

// libmFuncs are the floating point functions of f by the name of their C function.
var libmFuncs = map[string]func(float64) float64{
	"exp": libmExp, "log": libmLog, "log10": libmLog10, "expm1": libmExpm1,
	"sinh": libmSinh, "cosh": libmCosh, "tanh": libmTanh,
	"sin": crSin, "cos": crCos, "tan": crTan, "asin": crAsin, "acos": crAcos, "atan": crAtan,
}

// TestLibmFile compares the floating point functions with the lines of the file named by ABAP2GO_LIBM_CASES: the
// name of the C function, the bits of x and of the expected result as 16 hex digits each, separated by tabs. Every
// NaN counts as the same.
func TestLibmFile(t *testing.T) {
	name := os.Getenv("ABAP2GO_LIBM_CASES")
	if name == "" {
		t.Skip("ABAP2GO_LIBM_CASES not set")
	}
	f, err := os.Open(name)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	bits := func(s string) uint64 {
		u, err := strconv.ParseUint(s, 16, 64)
		if err != nil {
			t.Fatal(err)
		}
		return u
	}
	n, bad := map[string]int{}, map[string]int{}
	s := bufio.NewScanner(f)
	for s.Scan() {
		p := strings.Split(strings.TrimSpace(s.Text()), "\t")
		if len(p) != 3 {
			continue
		}
		fn := libmFuncs[p[0]]
		if fn == nil {
			t.Fatalf("function %q", p[0])
		}
		x, want := math.Float64frombits(bits(p[1])), bits(p[2])
		n[p[0]]++
		got := math.Float64bits(fn(x))
		if got != want && !(math.IsNaN(math.Float64frombits(got)) && math.IsNaN(math.Float64frombits(want))) {
			bad[p[0]]++
			if bad[p[0]] <= 5 {
				t.Errorf("%s(%v) [%016X]: %016X, want %016X", p[0], x, bits(p[1]), got, want)
			}
		}
	}
	if err := s.Err(); err != nil {
		t.Fatal(err)
	}
	for fn, c := range n {
		t.Logf("%s: %d cases, %d differ", fn, c, bad[fn])
	}
}
