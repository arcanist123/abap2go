package abap

import (
	"strconv"
	"testing"
)

// The cells of IS INITIAL and of the string, byte and bit operators, from testdata/comparison_predicate.tsv (its
// header explains the format), and the random cells of comparison_predicate_random.tsv, held out while the rules were
// worked out.
func TestComparisonPredicateTable(t *testing.T) {
	runTable(t, "comparison_predicate.tsv", 7, 2, predicateCell)
}

func TestComparisonPredicateRandom(t *testing.T) {
	runTable(t, "comparison_predicate_random.tsv", 7, 2, predicateCell)
}

func predicateCell(t *testing.T, cols []string, _ string) string {
	ta := parseTypeName(t, cols[1])
	a := comparisonCellValue(t, ta, cols[2])
	checkValue(t, ta, a)
	if cols[0] == "IS INITIAL" { // a single operand
		return truth(IsInitial(ta, a)) + "\t-"
	}
	tb := parseTypeName(t, cols[3])
	b := comparisonCellValue(t, tb, cols[4])
	checkValue(t, tb, b)
	op, ok := cellOperator(cols[0])
	if !ok {
		t.Fatalf("operator %q", cols[0])
	}
	sy := Sy{Fdpos: -1} // no offset, so a cell sees whether the operator set one
	holds, err := Operate(&sy, op, ta, a, tb, b)
	if err != nil {
		return describe(err) + "\t" + fdpos(sy)
	}
	return truth(holds) + "\t" + fdpos(sy)
}

func cellOperator(name string) (Operator, bool) {
	for o := OpCO; o <= OpM; o++ {
		if o.String() == name {
			return o, true
		}
	}
	return 0, false
}

func truth(holds bool) string {
	if holds {
		return "T"
	}
	return "F"
}

func fdpos(sy Sy) string {
	if sy.Fdpos < 0 {
		return "-"
	}
	return strconv.Itoa(int(sy.Fdpos))
}

// What the tables do not hold: a pattern whose last # escapes nothing (docs/spec/comparison.md, "Patterns"), and long
// texts.
func TestPatternBeyondTheTables(t *testing.T) {
	long := ToUTF8(repeatText('a', 100000))
	str := func(s string) (Type, string) { return TypeString, s }
	field := func(n int) func(string) (Type, string) {
		return func(s string) (Type, string) { return TypeC(n), s }
	}
	for _, c := range []struct {
		op      Operator
		ta      func(string) (Type, string)
		text    string
		tb      func(string) (Type, string)
		pattern string
		holds   bool
		fdpos   int32
	}{
		// a # at the very end matches nothing, whatever the left operand
		{OpCP, str, "ab#", str, "ab#", false, 3},
		{OpCP, str, "ab", str, "*#", false, 2},
		{OpCP, str, "ab ", str, "*#", false, 3},
		{OpCP, str, "", str, "#", false, 0},
		{OpCP, str, "a#", str, "a##", true, 0}, // ## is an escaped #
		{OpCP, str, "a#", str, "a###", false, 2},
		{OpCP, field(4), "ab", str, "*#", false, 4},
		{OpCP, field(4), "ab", field(3), "ab#", false, 4}, // the field ends with the #
		{OpCP, field(4), "ab", field(4), "ab#", true, 0},  // the # escapes the blank the field holds behind it
		{OpNP, str, "abz", str, "*#", true, 3},
		{OpNP, field(4), "ab", field(3), "ab#", true, 4},
		// long texts
		{OpCP, str, long + "b", str, "*a*a*b", true, 0},
		{OpCP, str, long, str, "*a*a*b", false, 100000},
		{OpCP, str, long + "bc", str, "*bc", true, 100000},
	} {
		ta, a := c.ta(FromUTF8(c.text))
		if ta.Kind == KindC {
			a = textLeft(FromUTF8(c.text), ta.Length, ' ')
		}
		tb, b := c.tb(FromUTF8(c.pattern))
		if tb.Kind == KindC {
			b = textLeft(FromUTF8(c.pattern), tb.Length, ' ')
		}
		var sy Sy
		holds := MustOperate(&sy, c.op, ta, a, tb, b)
		if holds != c.holds || sy.Fdpos != c.fdpos {
			t.Errorf("%v %.20q %v %v %q: got %v %d, want %v %d", ta, c.text, c.op, tb, c.pattern, holds, sy.Fdpos,
				c.holds, c.fdpos)
		}
	}
	// a subfield as the pattern ends where the subfield ends: the character behind it in its base does not count
	_, sub := Substring(TypeString, FromUTF8("*#z"), 0, 2, true)
	var sy Sy
	if MustOperate(&sy, OpCP, TypeString, FromUTF8("abz"), TypeString, sub) || sy.Fdpos != 3 {
		t.Errorf("`abz` CP s(2) of `*#z`: got true or sy-fdpos %d, want false and 3", sy.Fdpos)
	}
}
