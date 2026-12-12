package abap

import (
	"fmt"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// The cells of READ TABLE, from testdata/itab_read.tsv (its header explains the format), run on the generic path.

var (
	readTokens    = regexp.MustCompile("'[^']*'|`[^`]*`|\\S+")
	readComponent = regexp.MustCompile(`^([\w-]+?)(?:\+(\d+))?(?:\((\d+)\))?$`)
	readKeywords  = []string{"INDEX", "FROM", "WITH", "INTO", "TRANSPORTING", "COMPARING", "BINARY"}
)

func TestItabReadTable(t *testing.T) {
	types := cellFileTypes(t, "itab_read.tsv")
	runTable(t, "itab_read.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		stmt, ok := strings.CutPrefix(cols[0], "READ TABLE t ")
		if !ok {
			panic(notRun("a table given by an expression"))
		}
		tt := cellFileType(t, types, cols[1])
		tab := cellFileValue(t, tt, cols[2]).(*Table)
		row := tt.Table.Row
		var wt Type
		var wv any
		if cols[3] != "" {
			wt = cellFileType(t, types, cols[3])
			wv = cellFileValue(t, wt, cols[4])
		}
		toks := readTokens.FindAllString(strings.TrimSuffix(stmt, "."), -1)
		keyword := func(i int) bool { return i >= len(toks) || slices.Contains(readKeywords, toks[i]) }
		// operand is the operand from token i on, converted to the type to, and the token behind it
		operand := func(i int, to Type) (any, int, error) {
			var src Type
			var v any
			switch tok := toks[i]; {
			case strings.HasPrefix(tok, "'"):
				src = TypeC(max(len(tok)-2, 1))
				v = cellFileValue(t, src, "["+tok[1:len(tok)-1]+"]")
			case strings.HasPrefix(tok, "`"):
				src = TypeString
				v = cellFileValue(t, src, "["+tok[1:len(tok)-1]+"]")
			case tok == "lines(":
				src, v = TypeI, Lines(tab)
				i += 2
			case intLiteral.MatchString(tok):
				n, _ := strconv.Atoi(tok)
				src, v = TypeI, int32(n)
			default:
				panic(notRun("an expression as an operand"))
			}
			i++
			if i+1 < len(toks) && (toks[i] == "+" || toks[i] == "-" || toks[i] == "/") && intLiteral.MatchString(toks[i+1]) {
				n, _ := strconv.Atoi(toks[i+1])
				op := map[string]Op{"+": OpAdd, "-": OpSubtract, "/": OpDivide}[toks[i]]
				r, err := Calculate(Binary(op, Operand(src, v), Operand(TypeI, int32(n))), to)
				return r, i + 2, err
			}
			r, err := TableOperandStore(tab, src, v, to)
			return r, i, err
		}
		component := func(name string) FreeComponent {
			m := readComponent.FindStringSubmatch(name)
			if m == nil {
				t.Fatalf("component %q", name)
			}
			c := FreeComponent{Path: KeyPaths(row, m[1])[0]}
			if m[3] != "" {
				off, _ := strconv.Atoi(m[2])
				n, _ := strconv.Atoi(m[3])
				c.Off, c.Len = int32(off), int32(n)
			}
			return c
		}
		// components is the components from token i up to the next keyword, ALL FIELDS as all, and the token behind
		components := func(i int) ([]FreeComponent, bool, int) {
			if toks[i] == "ALL" && toks[i+1] == "FIELDS" {
				return nil, true, i + 2
			}
			var cs []FreeComponent
			for ; !keyword(i); i++ {
				cs = append(cs, component(toks[i]))
			}
			return cs, false, i
		}
		var res ReadResult
		var into, noFields bool
		var read ReadInto
		var err error
		for i := 0; i < len(toks) && err == nil; {
			switch toks[i] {
			case "INDEX":
				var n any
				n, i, err = operand(i+1, TypeI)
				if err == nil {
					res = TableFindIndex(tab, n.(int32))
				}
			case "FROM":
				if toks[i+1] != "w" {
					panic(notRun("an expression as the work area"))
				}
				res = TableFindFrom(tab, wv)
				i += 2
			case "WITH":
				table := toks[i+1] == "TABLE"
				i += 2
				if table {
					i++
				}
				var cs []FreeComponent
				var values []any
				for !keyword(i) && err == nil {
					c := component(toks[i])
					var v any
					v, i, err = operand(i+2, FreeComponentType(row, c))
					cs, values = append(cs, c), append(values, v)
				}
				binary := i+1 < len(toks) && toks[i] == "BINARY"
				if binary {
					i += 2
				}
				switch {
				case err != nil:
				case table:
					key := make([]any, len(tt.Table.Primary.Components))
					for k, path := range tt.Table.Primary.Components {
						at := slices.IndexFunc(cs, func(c FreeComponent) bool { return slices.Equal(c.Path, path) })
						key[k] = values[at]
					}
					res = TableFindKey(tab, key)
				default:
					res = TableFindFree(tab, cs, values, binary)
				}
			case "INTO":
				into = true
				i += 2
			case "TRANSPORTING":
				if toks[i+1] == "NO" {
					noFields = true
					i += 3
					continue
				}
				var all bool
				read.Transporting, all, i = components(i + 1)
				if all {
					read.Transporting = nil
				}
			case "COMPARING":
				if toks[i+1] == "NO" {
					i += 3
					continue
				}
				read.Comparing, read.CompareAll, i = components(i + 1)
			default:
				t.Fatalf("statement %q at %q", cols[0], toks[i])
			}
		}
		subrc := res.Subrc
		if err == nil && into && !noFields {
			wv, subrc, err = TableReadInto(tab, res, wt, wv, read)
		}
		if err != nil {
			return describe(err)
		}
		checkValue(t, tt, tab)
		out := fmt.Sprintf("sy-subrc=%d sy-tabix=%d", subrc, res.Tabix)
		if cols[3] != "" {
			checkValue(t, wt, wv)
			out = Notation(wt, wv) + " " + out
		}
		return out
	})
}
