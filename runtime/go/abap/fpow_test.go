package abap

import (
	"bufio"
	"math"
	"os"
	"strconv"
	"strings"
	"testing"
)

// TestLibmPowFile compares libmPow with the lines of the file named by ABAP2GO_POW_CASES: the bits of x, of y and
// of the expected x ** y, as 16 hex digits each, separated by tabs.
func TestLibmPowFile(t *testing.T) {
	name := os.Getenv("ABAP2GO_POW_CASES")
	if name == "" {
		t.Skip("ABAP2GO_POW_CASES not set")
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
	s := bufio.NewScanner(f)
	n, bad := 0, 0
	for s.Scan() {
		p := strings.Split(strings.TrimSpace(s.Text()), "\t")
		if len(p) != 3 {
			continue
		}
		x, y, want := math.Float64frombits(bits(p[0])), math.Float64frombits(bits(p[1])), bits(p[2])
		n++
		got := math.Float64bits(libmPow(x, y))
		if got != want && !(math.IsNaN(math.Float64frombits(got)) && math.IsNaN(math.Float64frombits(want))) {
			bad++
			if bad <= 20 {
				t.Errorf("%v ** %v: %016X, want %016X", x, y, got, want)
			}
		}
	}
	t.Logf("%d cases, %d differ", n, bad)
}
