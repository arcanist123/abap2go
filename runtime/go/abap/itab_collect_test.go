package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of COLLECT, from testdata/itab_collect.tsv (its header explains the format), run on the generic path.

var collectStmt = regexp.MustCompile(`^COLLECT (.+) INTO t\.$`)

func TestItabCollectTable(t *testing.T) {
	types := cellFileTypes(t, "itab_collect.tsv")
	runTable(t, "itab_collect.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		tt := cellFileType(t, types, cols[1])
		tab := cellFileValue(t, tt, cols[2]).(*Table)
		m := collectStmt.FindStringSubmatch(cols[0])
		if m == nil {
			t.Fatalf("statement %q", cols[0])
		}
		var row any
		switch spec := m[1]; {
		case spec == "w":
			row = cellFileValue(t, cellFileType(t, types, cols[3]), cols[4])
		case intLiteral.MatchString(spec):
			n, _ := strconv.Atoi(spec)
			row = int32(n)
		default:
			panic(notRun("an expression as the work area"))
		}
		tabix, err := TableCollect(tab, row)
		checkValue(t, tt, tab)
		if err != nil {
			if out := describe(err); !strings.HasPrefix(out, "EXC:") {
				return out
			}
			return describe(err) + "," + Notation(tt, tab)
		}
		return fmt.Sprintf("%s sy-subrc=0 sy-tabix=%d", Notation(tt, tab), tabix)
	})
}
