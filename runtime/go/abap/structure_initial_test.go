package abap

import "testing"

// The cells of IS INITIAL of structures, from testdata/structure_initial.tsv (its header explains the format), run on
// IsInitial as the generic path calls it.
func TestStructureInitialTable(t *testing.T) {
	types := cellFileTypes(t, "structure_initial.tsv")
	runTable(t, "structure_initial.tsv", 3, 1, func(t *testing.T, cols []string, want string) string {
		ta := cellFileType(t, types, cols[0])
		a := cellFileValue(t, ta, cols[1])
		checkValue(t, ta, a)
		if IsInitial(ta, a) {
			return "T"
		}
		return "F"
	})
}
