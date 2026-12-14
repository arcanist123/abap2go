package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of APPEND and INSERT, from testdata/itab_insert.tsv (its header explains the format), run on the generic
// path.

var (
	insertLinesOf = regexp.MustCompile(`^LINES OF ([wt])((?: (?:FROM|TO|STEP) -?\d+(?: - \d+)?)*)$`)
	insertBound   = regexp.MustCompile(`(FROM|TO|STEP) (-?\d+(?: - \d+)?)`)
	appendStmt    = regexp.MustCompile(`^APPEND (.+) TO t( SORTED BY (\w+))?\.$`)
	insertKeyStmt = regexp.MustCompile(`^INSERT (.+) INTO TABLE t\.$`)
	insertIdxStmt = regexp.MustCompile(`^INSERT (.+) INTO t INDEX (-?\d+)\.$`)
	textLiteral   = regexp.MustCompile(`^'([^']*)'$`)
	stringLiteral = regexp.MustCompile("^`([^`]*)`$")
	intLiteral    = regexp.MustCompile(`^-?\d+$`)
)

func TestItabInsertTable(t *testing.T) {
	types := cellFileTypes(t, "itab_insert.tsv")
	runTable(t, "itab_insert.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		tt := cellFileType(t, types, cols[1])
		tab := cellFileValue(t, tt, cols[2]).(*Table)
		var wt Type
		var wv any
		if cols[3] != "" {
			wt = cellFileType(t, types, cols[3])
			wv = cellFileValue(t, wt, cols[4])
		}
		row := tt.Table.Row
		// the rows a line_spec gives: a work area, INITIAL LINE, a literal or CONV #( w ), or LINES OF
		rowsOf := func(spec string) ([]any, bool, error) {
			if m := insertLinesOf.FindStringSubmatch(spec); m != nil {
				srcType, src := wt, wv
				if m[1] == "t" {
					srcType, src = tt, tab
				}
				var iv Interval
				for _, b := range insertBound.FindAllStringSubmatch(m[2], -1) {
					n := boundValue(t, b[2])
					switch b[1] {
					case "FROM":
						iv.From, iv.HasFrom = n, true
					case "TO":
						iv.To, iv.HasTo = n, true
					case "STEP":
						iv.Step, iv.HasStep = n, true
					}
				}
				rows, err := TableBlock(srcType, src.(*Table), iv, row)
				return rows, true, err
			}
			var r any
			var err error
			switch m := textLiteral.FindStringSubmatch(spec); {
			case spec == "w":
				r, err = TableRowFrom(wt, wv, row)
			case spec == "CONV #( w )":
				r, err = Convert(wt, wv, row)
			case spec == "INITIAL LINE":
				r = Initial(row)
			case m != nil:
				lt := TypeC(max(len(m[1]), 1))
				r, err = TableRowFrom(lt, cellFileValue(t, lt, "["+m[1]+"]"), row)
			case stringLiteral.MatchString(spec):
				r, err = TableRowFrom(TypeString, stringLiteral.FindStringSubmatch(spec)[1], row)
			case intLiteral.MatchString(spec):
				n, _ := strconv.Atoi(spec)
				r, err = TableRowFrom(TypeI, int32(n), row)
			default:
				panic(notRun("an expression as the work area"))
			}
			return []any{r}, false, err
		}
		subrc, tabix := int32(99), int32(99)
		var err error
		switch stmt := cols[0]; {
		case appendStmt.MatchString(stmt):
			m := appendStmt.FindStringSubmatch(stmt)
			rows, block, e := rowsOf(m[1])
			switch {
			case e != nil:
				err = e
			case m[3] != "":
				subrc, tabix, err = TableAppendSortedBy(tab, rows[0], KeyPaths(row, m[3])[0])
			default:
				tabix, err = TableAppendRows(tab, rows, block)
			}
		case insertKeyStmt.MatchString(stmt):
			rows, block, e := rowsOf(insertKeyStmt.FindStringSubmatch(stmt)[1])
			switch {
			case e != nil:
				err = e
			case block:
				subrc, err = TableInsertRows(tab, rows)
			default:
				subrc, err = TableInsert(tt, tab, rows[0])
			}
		case insertIdxStmt.MatchString(stmt):
			m := insertIdxStmt.FindStringSubmatch(stmt)
			rows, block, e := rowsOf(m[1])
			if err = e; err == nil {
				subrc, err = TableInsertIndex(tab, rows, boundValue(t, m[2]), block)
			}
		default:
			t.Fatalf("statement %q", stmt)
		}
		checkValue(t, tt, tab)
		if err != nil {
			if out := describe(err); !strings.HasPrefix(out, "EXC:") {
				return out
			}
			return describe(err) + "," + Notation(tt, tab)
		}
		return fmt.Sprintf("%s sy-subrc=%d sy-tabix=%d", Notation(tt, tab), subrc, tabix)
	})
}

// boundValue is a number of FROM, TO, STEP or INDEX: an integer, or the difference of two.
func boundValue(t *testing.T, s string) int32 {
	a, b, minus := strings.Cut(s, " - ")
	n, err := strconv.Atoi(a)
	if err != nil {
		t.Fatalf("number %q", s)
	}
	if minus {
		m, _ := strconv.Atoi(b)
		n -= m
	}
	return int32(n)
}
