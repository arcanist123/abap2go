package abap

// The table forms of the string statements and functions in compiled code (docs/spec/functions.md, "The table forms"):
// SPLIT … INTO TABLE, CONCATENATE LINES OF and concat_lines_of( ) over a table of either form, the compiler giving the
// text of a row and the row of a segment as functions of the row type, as SplitIntoTable and ConcatenateLines do on
// the generic path.

// SplitRows is SPLIT s AT sep INTO TABLE t, t a standard table without secondary keys: its rows replaced by one for
// each segment of s, as SplitIntoTable gives them; s and sep are read before, w the width of a unit: 2 for text, 1 for
// bytes. With trim, the trailing blanks of each segment are ignored. row makes the row of a segment and gives 4 where it
// was truncated. It returns sy-subrc, 4 where a segment was truncated. Inside a LOOP over t that holds its current row
// it ends the program with TABLE_FREE_IN_LOOP; a LOOP … INTO goes on from the position of its current row.
func SplitRows[R any](s, sep string, byteMode, trim bool, t Tab[R], row func(segment string) (R, int32)) int32 {
	w := 2
	if byteMode {
		w = 1
	}
	segments := splitSegments(s, sep, w, nil)
	block := make([]R, len(segments))
	subrc := int32(0)
	for k, segment := range segments {
		if trim {
			segment = textTrimRight(segment, " ")
		}
		r, rc := row(segment)
		if rc != 0 {
			subrc = rc
		}
		block[k] = r
	}
	defer t.looping().hold()()
	t.Clear()
	if err := t.insertBlock(block, nil, false); err != nil {
		panic(err)
	}
	return subrc
}

// RowTexts is the rows of t, an index table, in its order, each as text gives it: the operands of CONCATENATE LINES OF.
func RowTexts[R any](t Tab[R], text func(row *R) string) []string {
	parts := make([]string, t.Lines())
	for k := range t.Lines() {
		parts[k] = text(t.row(k))
	}
	return parts
}

// ConcatRows is concat_lines_of( table = t sep = sep ), t an index table: the rows in its order, each as text gives
// it, a field of fixed length without its trailing blanks, sep between two of them; sep is given by CharArgument.
func ConcatRows[R any](t Tab[R], text func(row *R) string, sep string) string {
	return Concatenate(RowTexts(t, text), sep)
}
