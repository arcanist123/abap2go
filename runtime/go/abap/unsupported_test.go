package abap

import "testing"

// The tables of operations the runtime does not have yet: the string, byte and bit operators with IS INITIAL
// (comparison_predicate*.tsv). Their runners read every cell and check its operands, then report it as unsupported;
// the operation is called here once the runtime has it.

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
