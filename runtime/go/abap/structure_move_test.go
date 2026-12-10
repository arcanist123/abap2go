package abap

import "testing"

// The cells of moves between flat structures of different types and between a flat structure and an elementary
// field, from testdata/structure_move.tsv (its header explains the format), run on Convert as the generic path calls
// it for a move.
func TestStructureMoveTable(t *testing.T) {
	types := cellFileTypes(t, "structure_move.tsv")
	runTable(t, "structure_move.tsv", 5, 1, func(t *testing.T, cols []string, want string) string {
		switch want {
		case "SYNTAX":
			panic(notRun("a syntax error with static types"))
		case "SCOPE":
			panic(notRun("refused at build time as out of scope"))
		}
		src, dst := cellFileType(t, types, cols[0]), cellFileType(t, types, cols[2])
		v, before := cellFileValue(t, src, cols[1]), cellFileValue(t, dst, cols[3])
		checkValue(t, src, v)
		checkValue(t, dst, before)
		r, err := Convert(src, v, dst)
		checkLeft(t, dst, r, err)
		if err == nil {
			return Notation(dst, r)
		}
		if r == nil {
			r = before
		}
		return describe(err) + "," + Notation(dst, r)
	})
}
