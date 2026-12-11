package abap

import "testing"

// The cells of comparisons of structures with structures and with elementary fields, from
// testdata/structure_comparison.tsv (its header explains the format), run on Compare as the generic path calls it.
func TestStructureComparisonTable(t *testing.T) {
	types := cellFileTypes(t, "structure_comparison.tsv")
	runTable(t, "structure_comparison.tsv", 5, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		ta, tb := cellFileType(t, types, cols[0]), cellFileType(t, types, cols[2])
		a, b := cellFileValue(t, ta, cols[1]), cellFileValue(t, tb, cols[3])
		checkValue(t, ta, a)
		checkValue(t, tb, b)
		return comparisonOutcome(Compare(ta, a, tb, b))
	})
}
