package abap

import (
	"fmt"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// The cells of MODIFY and DELETE, from testdata/itab_change.tsv (its header explains the format), run on the generic
// path.

var changeKeywords = []string{"INDEX", "FROM", "TO", "STEP", "WHERE", "TRANSPORTING", "COMPARING", "WITH"}

func TestItabChangeTable(t *testing.T) {
	types := cellFileTypes(t, "itab_change.tsv")
	runTable(t, "itab_change.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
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
		c := &changeCell{t: t, tab: tab, row: row, wt: wt, wv: wv,
			toks: readTokens.FindAllString(strings.TrimSuffix(cols[0], "."), -1)}
		subrc, err := c.run()
		checkValue(t, tt, tab)
		if err != nil {
			if out := describe(err); !strings.HasPrefix(out, "EXC:") {
				return out
			}
			return describe(err) + "," + Notation(tt, tab)
		}
		return fmt.Sprintf("%s sy-subrc=%d sy-tabix=99", Notation(tt, tab), subrc)
	})
}

// changeCell is a statement of itab_change.tsv, as tokens, with the table t and the work area w it works on.
type changeCell struct {
	t    *testing.T
	tab  *Table
	row  Type
	wt   Type
	wv   any
	toks []string
	at   int
	isW  bool               // the work area is w
	key  int                // the number of the key behind USING KEY
	loop *Loop              // the innermost LOOP over t, for the short forms and loop_key
	vars map[string]*refVar // the hidden variables of the operands (value_constructor_test.go)
	all  map[string]*refVar // the variables of the cell, for a ranges table behind IN, read for each row
}

// keyNumber is the number of the key of tab called name, loop_key the key of the LOOP loop.
func keyNumber(t *testing.T, tab *Table, name string, loop *Loop) int {
	if name == "loop_key" {
		return loop.key
	}
	n := tab.typ.KeyNumber(name)
	if n < 0 {
		t.Fatalf("no key %q", name)
	}
	return n
}

func (c *changeCell) peek(s ...string) bool {
	for i, x := range s {
		if c.at+i >= len(c.toks) || c.toks[c.at+i] != x {
			return false
		}
	}
	return true
}

func (c *changeCell) keyword() bool {
	return c.at >= len(c.toks) || slices.Contains(changeKeywords, c.toks[c.at])
}

func (c *changeCell) run() (int32, error) {
	if i := indexOf(c.toks, "USING"); i >= 0 {
		c.key = keyNumber(c.t, c.tab, c.toks[i+2], c.loop)
		c.toks = slices.Delete(slices.Clone(c.toks), i, i+3)
	}
	switch {
	case c.peek("MODIFY", "TABLE", "t", "FROM"):
		c.at += 4
		wa, err := c.workArea()
		if err != nil {
			return 0, err
		}
		return TableModifyKeyBy(c.tab, c.key, wa, c.transporting())
	case c.peek("MODIFY", "t"):
		c.at += 2
		var wa, srcV any
		var srcT Type
		var n int32
		var hasIndex, hasWhere, hasSrc bool
		var comps []ReadComponent
		var where Where
		var err error
		for c.at < len(c.toks) && err == nil {
			switch c.toks[c.at] {
			case "FROM":
				c.at++
				if tok := c.toks[c.at]; tok != "w" && !strings.HasPrefix(tok, "VALUE") &&
					(c.at+1 >= len(c.toks) || !strings.Contains("+-/", c.toks[c.at+1])) {
					// a literal, converted to the row type only where the row exists
					srcT, srcV = c.single()
					hasSrc = true
					continue
				}
				wa, err = c.workArea()
			case "INDEX":
				c.at++
				var v any
				if v, err = c.number(); err == nil {
					n, hasIndex = v.(int32), true
				}
			case "TRANSPORTING":
				comps = c.transporting()
			case "WHERE":
				c.at++
				where, err = c.condition()
				hasWhere = true
			default:
				c.t.Fatalf("token %q", c.toks[c.at])
			}
		}
		switch {
		case err != nil:
			return 0, err
		case hasWhere:
			return TableModifyWhereBy(c.tab, c.key, c.wv, comps, where)
		case !hasIndex:
			// the short form, outside a LOOP
			if hasSrc {
				if wa, err = StatementStore(srcT, srcV, c.row); err != nil {
					return 0, err
				}
			}
			return TableModifyCurrent(c.tab, c.loop, wa, comps)
		case comps == nil && hasSrc && c.key == 0:
			return TableModifyIndexFrom(c.tab, n, srcT, srcV, comps)
		case comps == nil && c.isW && c.key == 0:
			return TableModifyIndexFrom(c.tab, n, c.wt, c.wv, comps)
		}
		if comps == nil {
			// a work area of another type is converted to the row type, as the whole row is taken
			if wa, err = c.rowOf(wa); err != nil {
				return 0, err
			}
		}
		return TableModifyIndexBy(c.tab, c.key, n, wa, comps)
	case c.peek("DELETE", "TABLE", "t", "FROM"):
		c.at += 4
		wa, err := c.workArea()
		if err != nil {
			return 0, err
		}
		if wa, err = c.rowOf(wa); err != nil {
			return 0, err
		}
		return TableDeleteFromBy(c.tab, c.key, wa)
	case c.peek("DELETE", "TABLE", "t", "WITH", "TABLE", "KEY"):
		c.at += 6
		if c.toks[c.at+1] != "=" {
			c.key = keyNumber(c.t, c.tab, c.toks[c.at], c.loop)
			c.at += 2 // name COMPONENTS
		}
		var paths [][]int
		var values []any
		for c.at < len(c.toks) {
			comp := c.component(c.toks[c.at])
			c.at += 2
			v, err := c.operand(FreeComponentType(c.row, comp))
			if err != nil {
				return 0, err
			}
			paths, values = append(paths, comp.Path), append(values, v)
		}
		components := c.tab.typ.KeyByNumber(c.key).Components
		key := make([]any, len(components))
		for k, path := range components {
			key[k] = values[slices.IndexFunc(paths, func(p []int) bool { return slices.Equal(p, path) })]
		}
		return TableDeleteKeyBy(c.tab, c.key, key)
	case c.peek("DELETE", "ADJACENT", "DUPLICATES", "FROM", "t"):
		c.at += 5
		if !c.peek("COMPARING") {
			return TableDeleteAdjacentBy(c.tab, c.key, nil, false)
		}
		c.at++
		if c.peek("ALL", "FIELDS") {
			return TableDeleteAdjacentBy(c.tab, c.key, nil, true)
		}
		var comps []ReadComponent
		for ; c.at < len(c.toks); c.at++ {
			comps = append(comps, c.component(c.toks[c.at]))
		}
		return TableDeleteAdjacentBy(c.tab, c.key, comps, false)
	case c.peek("DELETE", "t", "INDEX"):
		c.at += 3
		n, err := c.number()
		if err != nil {
			return 0, err
		}
		return TableDeleteBy(c.tab, c.key, n.(int32))
	case c.peek("DELETE", "t"):
		c.at += 2
		if c.at == len(c.toks) {
			// the short form, outside a LOOP
			return TableDeleteCurrent(c.tab, c.loop)
		}
		var iv Interval
		var where Where
		for c.at < len(c.toks) {
			tok := c.toks[c.at]
			c.at++
			if tok == "WHERE" {
				var err error
				if where, err = c.condition(); err != nil {
					return 0, err
				}
				continue
			}
			v, err := c.number()
			if err != nil {
				return 0, err
			}
			n := v.(int32)
			switch tok {
			case "FROM":
				iv.From, iv.HasFrom = n, true
			case "TO":
				iv.To, iv.HasTo = n, true
			case "STEP":
				iv.Step, iv.HasStep = n, true
			default:
				c.t.Fatalf("token %q", tok)
			}
		}
		return TableDeleteLinesBy(c.tab, c.key, iv, where)
	}
	c.t.Fatalf("statement %q", strings.Join(c.toks, " "))
	return 0, nil
}

// rowOf is the work area wa as a row: converted where w is not of the row type.
func (c *changeCell) rowOf(wa any) (any, error) {
	if c.toks[0] == "MODIFY" && c.isW {
		return TableRowFrom(c.wt, wa, c.row)
	}
	return wa, nil
}

// workArea is the work area behind FROM: w, a literal, or an arithmetic expression calculated in the row type.
func (c *changeCell) workArea() (any, error) {
	tok := c.toks[c.at]
	switch {
	case tok == "w":
		c.at++
		c.isW = true
		return c.wv, nil
	case strings.HasPrefix(tok, "VALUE"):
		panic(notRun("a constructor expression as the work area"))
	}
	return c.operand(c.row)
}

// number is an operand of type i (INDEX, FROM, TO, STEP).
func (c *changeCell) number() (any, error) { return c.operand(TypeI) }

// operand is the operand from the current token on, an arithmetic expression of two operands included, converted to
// the type to (calculated in it, for an expression).
func (c *changeCell) operand(to Type) (any, error) {
	src, v := c.single()
	if c.at+1 < len(c.toks) && (c.toks[c.at] == "+" || c.toks[c.at] == "-" || c.toks[c.at] == "/") {
		op := map[string]Op{"+": OpAdd, "-": OpSubtract, "/": OpDivide}[c.toks[c.at]]
		c.at++
		rt, rv := c.single()
		return Calculate(Binary(op, Operand(src, v), Operand(rt, rv)), to)
	}
	if Compatible(src, to) {
		return v, nil
	}
	return StatementStore(src, v, to)
}

// single is one operand: a text or string literal, an integer, w or a component of it, or lines( t ).
func (c *changeCell) single() (Type, any) {
	tok := c.toks[c.at]
	c.at++
	switch {
	case strings.HasPrefix(tok, "'"):
		lt := TypeC(max(len(tok)-2, 1))
		return lt, cellFileValue(c.t, lt, "["+tok[1:len(tok)-1]+"]")
	case strings.HasPrefix(tok, "`"):
		return TypeString, cellFileValue(c.t, TypeString, "["+tok[1:len(tok)-1]+"]")
	case tok == "lines(":
		tab := c.tab
		if name := c.toks[c.at]; c.vars[name] != nil {
			tab = (*c.vars[name].place).(*Table)
		} else if name == "w" {
			tab = c.wv.(*Table)
		}
		c.at += 2
		return TypeI, Lines(tab)
	case c.vars[tok] != nil:
		return c.vars[tok].typ, *c.vars[tok].place
	case tok == "w":
		return c.wt, c.wv
	case strings.HasPrefix(tok, "w-"):
		return keyPart(c.wt, c.wv, KeyPaths(c.wt, tok[2:])[0])
	case intLiteral.MatchString(tok):
		n, _ := strconv.Atoi(tok)
		return TypeI, int32(n)
	case c.all[tok] != nil:
		// a variable of the cell, evaluated once, here
		return c.all[tok].typ, copyValue(*c.all[tok].place)
	}
	panic(notRun("an expression as an operand"))
}

// compared is the operand of a comparison of WHERE from the current token on, of its own type, an arithmetic
// expression calculated in its calculation type.
func (c *changeCell) compared() (Type, any, error) {
	src, v := c.single()
	if c.at+1 < len(c.toks) && (c.toks[c.at] == "+" || c.toks[c.at] == "-" || c.toks[c.at] == "/") {
		op := map[string]Op{"+": OpAdd, "-": OpSubtract, "/": OpDivide}[c.toks[c.at]]
		c.at++
		rt, rv := c.single()
		return CalculateInline(Binary(op, Operand(src, v), Operand(rt, rv)))
	}
	return src, v, nil
}

// component is a component of the row named in the statement: a path, table_line, a subfield comp+off(len).
func (c *changeCell) component(name string) ReadComponent {
	m := readComponent.FindStringSubmatch(name)
	if m == nil {
		c.t.Fatalf("component %q", name)
	}
	rc := ReadComponent{Path: KeyPaths(c.row, m[1])[0]}
	if m[3] != "" {
		off, _ := strconv.Atoi(m[2])
		n, _ := strconv.Atoi(m[3])
		rc.Off, rc.Len = int32(off), int32(n)
	}
	return rc
}

// transporting is the components behind TRANSPORTING, nil where there is no TRANSPORTING.
func (c *changeCell) transporting() []ReadComponent {
	if !c.peek("TRANSPORTING") {
		return nil
	}
	c.at++
	comps := []ReadComponent{}
	for ; !c.keyword(); c.at++ {
		comps = append(comps, c.component(c.toks[c.at]))
	}
	return comps
}

// condition is the logical expression of WHERE up to the end of the statement, its operands evaluated once, here.
func (c *changeCell) condition() (Where, error) { return c.or() }

func (c *changeCell) or() (Where, error) {
	a, err := c.and()
	for err == nil && c.peek("OR") {
		c.at++
		var b Where
		if b, err = c.and(); err == nil {
			x, y := a, b
			a = func(r any) (bool, error) {
				if ok, err := x(r); ok || err != nil {
					return ok, err
				}
				return y(r)
			}
		}
	}
	return a, err
}

func (c *changeCell) and() (Where, error) {
	a, err := c.not()
	for err == nil && c.peek("AND") {
		c.at++
		var b Where
		if b, err = c.not(); err == nil {
			x, y := a, b
			a = func(r any) (bool, error) {
				if ok, err := x(r); !ok || err != nil {
					return false, err
				}
				return y(r)
			}
		}
	}
	return a, err
}

func (c *changeCell) not() (Where, error) {
	if c.peek("NOT") {
		c.at++
		x, err := c.not()
		return func(r any) (bool, error) { ok, err := x(r); return !ok, err }, err
	}
	if c.peek("(") {
		c.at++
		x, err := c.or()
		c.at++ // )
		return x, err
	}
	comp := c.component(c.toks[c.at])
	c.at++
	part := func(r any) (Type, any) { return freePart(c.row, r, comp) }
	switch {
	case c.peek("IN"), c.peek("NOT", "IN"):
		// the ranges table as it is when the row is checked
		negate := c.peek("NOT")
		if negate {
			c.at++
		}
		r := c.all[c.toks[c.at+1]]
		c.at += 2
		return func(row any) (bool, error) {
			pt, x := part(row)
			ok, err := In(&Sy{}, pt, x, r.typ, (*r.place).(*Table))
			return ok != negate, err
		}, nil
	case c.peek("IS", "INITIAL"), c.peek("IS", "NOT", "INITIAL"):
		negate := c.peek("IS", "NOT")
		c.at += 2
		if negate {
			c.at++
		}
		return func(r any) (bool, error) { return IsInitial(part(r)) != negate, nil }, nil
	case c.peek("BETWEEN"):
		c.at++
		lt, lo, err := c.compared()
		if err != nil {
			return nil, err
		}
		c.at++ // AND
		ht, hi, err := c.compared()
		if err != nil {
			return nil, err
		}
		return func(r any) (bool, error) {
			pt, x := part(r)
			a, err := Compare(pt, x, lt, lo)
			if err != nil || a < 0 {
				return false, err
			}
			b, err := Compare(pt, x, ht, hi)
			return b <= 0, err
		}, nil
	}
	op := c.toks[c.at]
	c.at++
	ot, ov, err := c.compared()
	if err != nil {
		return nil, err
	}
	if op == "CP" {
		return func(r any) (bool, error) {
			pt, x := part(r)
			return Operate(&Sy{}, OpCP, pt, x, ot, ov)
		}, nil
	}
	holds := map[string]func(int) bool{
		"=": func(n int) bool { return n == 0 }, "<>": func(n int) bool { return n != 0 },
		"<": func(n int) bool { return n < 0 }, ">": func(n int) bool { return n > 0 },
		"<=": func(n int) bool { return n <= 0 }, ">=": func(n int) bool { return n >= 0 },
	}[op]
	if holds == nil {
		c.t.Fatalf("operator %q", op)
	}
	return func(r any) (bool, error) {
		pt, x := part(r)
		n, err := Compare(pt, x, ot, ov)
		return err == nil && holds(n), err
	}, nil
}
