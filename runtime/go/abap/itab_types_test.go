package abap

import (
	"fmt"
	"regexp"
	"strings"
	"testing"
)

// The cells of tables as a whole, from testdata/itab_types.tsv (its header explains the format): moves between kinds
// and keys, comparisons of tables, IS INITIAL, DESCRIBE TABLE and the system fields of READ TABLE, run on the generic
// path.

var (
	itabMoveStatement     = regexp.MustCompile(`^b = ([ab])\.$`)
	itabDescribeStatement = regexp.MustCompile(`^DESCRIBE TABLE a((?: (?:KIND k|LINES l|OCCURS o))*)\.$`)
)

func TestItabTypesTable(t *testing.T) {
	types := cellFileTypes(t, "itab_types.tsv")
	runTable(t, "itab_types.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		data := map[string]*structureData{}
		for k, name := range []string{"a", "b"} {
			if cols[1+2*k] == "" {
				continue
			}
			typ := cellFileType(t, types, cols[1+2*k])
			v := cellFileValue(t, typ, cols[2+2*k])
			checkValue(t, typ, v)
			data[name] = &structureData{t: typ, v: v}
		}
		a := data["a"]
		switch stmt := cols[0]; {
		case itabMoveStatement.MatchString(stmt):
			src, b := data[itabMoveStatement.FindStringSubmatch(stmt)[1]], data["b"]
			r, err := Convert(src.t, src.v, b.t)
			if r != nil {
				b.v = moveValue(b.v, r)
			}
			checkValue(t, b.t, b.v)
			if e := CheckDisjoint(a.v, b.v); e != nil && src != b {
				t.Errorf("invariant broken: %v", e)
			}
			if err == nil {
				return Notation(b.t, b.v)
			}
			if out := describe(err); !strings.HasPrefix(out, "EXC:") {
				return out
			}
			return describe(err) + "," + Notation(b.t, b.v)
		case stmt == "a ? b":
			b := data["b"]
			r, err := Compare(a.t, a.v, b.t, b.v)
			if err != nil {
				return describe(err)
			}
			return [...]string{"<", "=", ">"}[r+1]
		case stmt == "a IS INITIAL":
			if IsInitial(a.t, a.v) {
				return "T"
			}
			return "F"
		case itabDescribeStatement.MatchString(stmt):
			kind, lines, occurs := DescribeTable(a.t, a.v.(*Table))
			var out []string
			for _, target := range strings.Fields(itabDescribeStatement.FindStringSubmatch(stmt)[1]) {
				switch target {
				case "k":
					out = append(out, "k="+kind)
				case "l":
					out = append(out, fmt.Sprintf("l=%d", lines))
				case "o":
					out = append(out, fmt.Sprintf("o=%d", occurs))
				}
			}
			out = append(out, fmt.Sprintf("sy-tfill=%d", lines))
			out = append(out, fmt.Sprintf("sy-tleng=%d", TableRowLength(a.t)))
			return strings.Join(out, " ")
		case stmt == "READ TABLE a INDEX 1 TRANSPORTING NO FIELDS.":
			// READ TABLE sets sy-tfill and sy-tleng as DESCRIBE TABLE does (docs/spec/table_statements.md)
			_, lines, _ := DescribeTable(a.t, a.v.(*Table))
			subrc := 4
			if lines >= 1 {
				subrc = 0
			}
			return fmt.Sprintf("sy-subrc=%d sy-tfill=%d sy-tleng=%d", subrc, lines, TableRowLength(a.t))
		}
		t.Fatalf("statement %q", cols[0])
		return ""
	})
}
