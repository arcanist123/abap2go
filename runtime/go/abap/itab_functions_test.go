package abap

import (
	"strconv"
	"strings"
	"testing"
)

// The cells of lines( ), line_exists( ) and line_index( ), from testdata/itab_functions.tsv (its header explains the
// format), run on the generic path.

func TestItabFunctionsTable(t *testing.T) {
	types := cellFileTypes(t, "itab_functions.tsv")
	runTable(t, "itab_functions.tsv", 4, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		if strings.Contains(cols[0], "VALUE ") {
			panic(notRun("a constructor expression"))
		}
		tt := cellFileType(t, types, cols[1])
		c := &functionCell{t: t, tab: cellFileValue(t, tt, cols[2]).(*Table), row: tt.Table.Row,
			toks: readTokens.FindAllString(cols[0], -1)}
		out, err := c.expression()
		checkValue(t, tt, c.tab)
		if err != nil {
			return describe(err)
		}
		if c.i != len(c.toks) {
			t.Fatalf("expression %q at token %d", cols[0], c.i)
		}
		return out + " sy-subrc=99 sy-tabix=99"
	})
}

// functionCell is the expression of a cell, the table t and the tokens of the expression, read from token i on.
type functionCell struct {
	t    *testing.T
	tab  *Table
	row  Type
	toks []string
	i    int
}

func (c *functionCell) next() string {
	if c.i >= len(c.toks) {
		return ""
	}
	return c.toks[c.i]
}

func (c *functionCell) expect(tok string) {
	if c.next() != tok {
		c.t.Fatalf("%q expected at token %d of %q", tok, c.i, strings.Join(c.toks, " "))
	}
	c.i++
}

var functionOps = map[string]Op{"+": OpAdd, "-": OpSubtract, "*": OpMultiply, "/": OpDivide}

// expression is a logical expression of line_exists( ), [NOT] f [AND|OR f], as true or false, or an arithmetic one of
// lines( ) and line_index( ), f [op f], as its value.
func (c *functionCell) expression() (string, error) {
	if strings.Contains(strings.Join(c.toks, " "), "line_exists(") {
		r, err := c.predicate()
		for err == nil && (c.next() == "AND" || c.next() == "OR") {
			and := c.next() == "AND"
			c.i++
			var s bool
			if s, err = c.predicate(); and {
				r = r && s
			} else {
				r = r || s
			}
		}
		return strconv.FormatBool(r), err
	}
	l, err := c.number()
	if op, ok := functionOps[c.next()]; ok && err == nil {
		c.i++
		var r, v any
		if r, err = c.number(); err == nil {
			v, err = Calculate(Binary(op, Operand(TypeI, l), Operand(TypeI, r)), TypeI)
			l, _ = v.(int32)
		}
	}
	return strconv.Itoa(int(l)), err
}

func (c *functionCell) predicate() (bool, error) {
	not := c.next() == "NOT"
	if not {
		c.i++
	}
	c.expect("line_exists(")
	res, err := c.rowSpec(true)
	return LineExists(res) != not, err
}

// number is lines( t ), line_index( t[ … ] ) or an integer.
func (c *functionCell) number() (int32, error) {
	switch tok := c.next(); {
	case tok == "lines(":
		c.i++
		c.expect("t")
		c.expect(")")
		return Lines(c.tab), nil
	case tok == "line_index(":
		c.i++
		res, err := c.rowSpec(false)
		return LineIndex(c.tab, res), err
	case intLiteral.MatchString(tok):
		c.i++
		n, _ := strconv.Atoi(tok)
		return int32(n), nil
	}
	c.t.Fatalf("operand %q", c.next())
	return 0, nil
}

// rowSpec is t[ … ] ) of line_exists( ) (index true) or line_index( ): a line number, KEY primary_key INDEX n, or the
// components of a free key, behind KEY primary_key [COMPONENTS] or TABLE KEY primary_key [COMPONENTS] or not.
func (c *functionCell) rowSpec(index bool) (ReadResult, error) {
	c.expect("t[")
	var res ReadResult
	var err error
	switch {
	case c.next() == "KEY" && c.toks[c.i+2] == "INDEX":
		c.i += 3
		fallthrough
	case index && c.next() != "KEY" && c.next() != "TABLE" && c.toks[c.i+1] != "=":
		var n any
		if n, err = c.operand(TypeI); err == nil {
			res = TableFindIndex(c.tab, n.(int32))
		}
	default:
		switch c.next() {
		case "KEY":
			c.i += 2
		case "TABLE":
			c.i += 3
		}
		if c.next() == "COMPONENTS" {
			c.i++
		}
		var cs []FreeComponent
		var values []any
		for c.next() != "]" && err == nil {
			fc := (&changeCell{t: c.t, row: c.row}).component(c.next())
			c.i++
			c.expect("=")
			var v any
			v, err = c.operand(FreeComponentType(c.row, fc))
			cs, values = append(cs, fc), append(values, v)
		}
		if err == nil {
			res = TableFindFree(c.tab, cs, values, false)
		}
	}
	if err == nil {
		c.expect("]")
		c.expect(")")
	}
	return res, err
}

// operand is an operand of the row specification converted to the type to: a text literal, a string literal, an
// integer or lines( t ), alone, converted only where t has rows, or with an operator and an integer behind it,
// calculated whether t has rows or not.
func (c *functionCell) operand(to Type) (any, error) {
	var src Type
	var v any
	switch tok := c.next(); {
	case strings.HasPrefix(tok, "'"):
		src = TypeC(max(len(tok)-2, 1))
		v = cellFileValue(c.t, src, "["+tok[1:len(tok)-1]+"]")
		c.i++
	case strings.HasPrefix(tok, "`"):
		src = TypeString
		v = cellFileValue(c.t, src, "["+tok[1:len(tok)-1]+"]")
		c.i++
	default:
		n, _ := c.number()
		src, v = TypeI, n
	}
	if op, ok := functionOps[c.next()]; ok {
		c.i++
		r, _ := c.number()
		return Calculate(Binary(op, Operand(src, v), Operand(TypeI, r)), to)
	}
	return TableOperandStore(c.tab, src, v, to)
}
