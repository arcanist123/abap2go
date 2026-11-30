package abap

import (
	"bufio"
	"math"
	"os"
	"strconv"
	"strings"
	"testing"
)

// TestLibmExpLogFile compares libmExp and libmLog with the lines of the file named by ABAP2GO_EXPLOG_CASES: exp or
// log, the bits of x and of the expected result as 16 hex digits each, separated by tabs.
func TestLibmExpLogFile(t *testing.T) {
	name := os.Getenv("ABAP2GO_EXPLOG_CASES")
	if name == "" {
		t.Skip("ABAP2GO_EXPLOG_CASES not set")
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
	funcs := map[string]func(float64) float64{"exp": libmExp, "log": libmLog}
	s := bufio.NewScanner(f)
	n, bad := 0, 0
	for s.Scan() {
		p := strings.Split(strings.TrimSpace(s.Text()), "\t")
		if len(p) != 3 {
			continue
		}
		fn, x, want := funcs[p[0]], math.Float64frombits(bits(p[1])), bits(p[2])
		if fn == nil {
			t.Fatalf("function %q", p[0])
		}
		n++
		got := math.Float64bits(fn(x))
		if got != want && !(math.IsNaN(math.Float64frombits(got)) && math.IsNaN(math.Float64frombits(want))) {
			bad++
			if bad <= 20 {
				t.Errorf("%s(%v): %016X, want %016X", p[0], x, got, want)
			}
		}
	}
	t.Logf("%d cases, %d differ", n, bad)
}
