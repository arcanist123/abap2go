package abap

import (
	"strconv"
	"testing"
)

// The tables of operations the runtime does not have yet: the string, byte and bit operators with IS INITIAL
// (comparison_predicate*.tsv), their case mapping (case_upper.tsv) and the string templates (template*.tsv,
// special_template.tsv). Their runners read every cell and check its operands, then report it as unsupported; the
// operation is called here once the runtime has it.

func TestComparisonPredicateTable(t *testing.T) {
	runTable(t, "comparison_predicate.tsv", 7, 2, predicateCell)
}

func TestComparisonPredicateRandom(t *testing.T) {
	runTable(t, "comparison_predicate_random.tsv", 7, 2, predicateCell)
}

func predicateCell(t *testing.T, cols []string, _ string) string {
	for _, o := range [][]string{cols[1:3], cols[3:5]} {
		if o[0] != "-" { // IS INITIAL has a single operand
			typ := parseTypeName(t, o[0])
			checkValue(t, typ, comparisonCellValue(t, typ, o[1]))
		}
	}
	panic(unsupported("the operator " + cols[0]))
}

func TestCaseUpperTable(t *testing.T) {
	runTable(t, "case_upper.tsv", 2, 1, func(t *testing.T, cols []string, _ string) string {
		for _, c := range cols {
			if _, err := strconv.ParseUint(c, 16, 16); err != nil {
				t.Fatalf("code unit %q: %v", c, err)
			}
		}
		panic(unsupported("the case mapping of the string operators"))
	})
}

func TestTemplateTable(t *testing.T) {
	runTable(t, "template.tsv", 4, 1, templateCell)
}

func TestSpecialTemplateTable(t *testing.T) {
	runTable(t, "special_template.tsv", 4, 1, templateCell)
}

func TestTemplateOptionsTable(t *testing.T) {
	runTable(t, "template_options.tsv", 4, 1, templateCell)
}

func templateCell(t *testing.T, cols []string, want string) string {
	if want == "SYNTAX" {
		// a generic operand takes only the options that every type takes, so the generic path has no such cell
		panic(notRun("a syntax error with static types"))
	}
	typ := parseTypeName(t, cols[0])
	v, err := cellValue(typ, unbracket(cols[1]))
	if err != nil {
		t.Fatalf("%s %s: %v", cols[0], cols[1], err)
	}
	checkValue(t, typ, v)
	panic(unsupported("string templates"))
}
