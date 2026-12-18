package abap

import (
	"maps"
	"strconv"
	"strings"
	"testing"
)

// The cells of IN with a ranges table, from testdata/comparison_in.tsv (its header explains the format), and the random
// cells of comparison_in_random.tsv, held out while the rules were worked out.
func TestComparisonInTable(t *testing.T) { runTable(t, "comparison_in.tsv", 6, 2, inCell) }

func TestComparisonInRandom(t *testing.T) { runTable(t, "comparison_in_random.tsv", 6, 2, inCell) }

func inCell(t *testing.T, cols []string, _ string) string {
	ta := parseTypeName(t, cols[0])
	a := comparisonCellValue(t, ta, cols[1])
	checkValue(t, ta, a)
	tr, r := cellRangesTable(t, parseTypeName(t, cols[2]), cols[3])
	sy := Sy{Fdpos: -1} // no offset, so a cell sees whether the expression set one
	holds, err := In(&sy, ta, a, tr, r)
	if err != nil {
		return describe(err) + "\t-" // the program ends: no sy-fdpos to read
	}
	return truth(holds) + "\t" + fdpos(sy)
}

// cellRangesTable is a ranges table with low and high of type low and the rows of rows, as the header of
// comparison_in.tsv writes them.
func cellRangesTable(t *testing.T, low Type, rows string) (Type, *Table) {
	t.Helper()
	tr := RangeOf(low)
	r := NewTable(tr)
	text := strings.TrimSuffix(strings.TrimPrefix(rows, "["), "]")
	if text == "" {
		return tr, r
	}
	for _, row := range strings.Split(text, ";") {
		parts := strings.Split(row, "|")
		if len(parts) != 4 {
			t.Fatalf("row %q", row)
		}
		v := make(Struct, 4)
		for i, c := range tr.Table.Row.Struct.Components {
			if parts[i] == "" {
				v[i] = Initial(c.Type)
			} else {
				v[i] = comparisonCellValue(t, c.Type, parts[i])
			}
			checkValue(t, c.Type, v[i])
		}
		TableAppend(r, v)
	}
	return tr, r
}

// The cells of ranges.tsv run by the runner of reference.tsv (TestReferenceTable): the declarations of ranges tables
// here, IN in a condition in (*expressionCell).in and in WHERE in (*changeCell).not.

// rangesStatement runs a declaration with RANGE OF or LIKE LINE OF and reports whether toks was one.
func (c *refCell) rangesStatement(toks []string) bool {
	switch {
	case len(toks) >= 6 && toks[3] == "RANGE" && toks[4] == "OF":
		// TYPES | DATA name TYPE | LIKE RANGE OF type | dobj [INITIAL SIZE n]
		var low Type
		if toks[2] == "LIKE" {
			typ, _, err := c.place(toks[5])
			if err != nil {
				c.t.Fatalf("LIKE RANGE OF %s: %v", toks[5], err)
			}
			low = typ
		} else {
			low = rangeLow(c, toks[5])
		}
		typ := RangeOf(low)
		if len(toks) == 9 && toks[6] == "INITIAL" {
			n, _ := strconv.Atoi(toks[8])
			typ.Table.InitialSize = n
		}
		if toks[0] == "TYPES" {
			c.types = maps.Clone(c.types)
			c.types[toks[1]] = typ
		} else {
			c.declare(toks[1], typ, Initial(typ), false)
		}
		return true
	case len(toks) == 6 && toks[0] == "DATA" && toks[2] == "LIKE" && toks[3] == "LINE":
		typ, _, err := c.place(toks[5])
		if err != nil {
			c.t.Fatalf("LIKE LINE OF %s: %v", toks[5], err)
		}
		c.declare(toks[1], typ.Table.Row, Initial(typ.Table.Row), false)
		return true
	}
	return false
}

// rangeLow is the type of low and high of RANGE OF name: the generic c and p take their standard lengths.
func rangeLow(c *refCell, name string) Type {
	switch name {
	case "c":
		return TypeC(1)
	case "p":
		return parseTypeName(c.t, "p8.0")
	}
	return c.typeOf(name)
}

// in is the predicate a [NOT] IN r of a condition, IN at position at: the operand is evaluated once, an arithmetic
// expression in its calculation type, then each row of the ranges table, as it is now.
func (e *expressionCell) in(toks []string, at int) (bool, error) {
	left, negate := toks[:at], false
	if left[len(left)-1] == "NOT" {
		left, negate = left[:len(left)-1], true
	}
	v, x, err := e.side(left)
	if err != nil {
		return false, err
	}
	if x != nil {
		if v.typ, v.v, err = CaseValue(x); err != nil {
			return false, err
		}
	}
	r, err := e.value(toks[at+1:], nil)
	if err != nil {
		return false, err
	}
	ok, err := In(&e.sy, v.typ, v.v, r.typ, r.v.(*Table))
	return ok != negate, err
}
