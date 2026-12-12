package abap

// The built-in functions on internal tables on the generic path (docs/spec/table_statements.md, "Table functions"):
// lines( ) is Lines; line_exists( ) and line_index( ) search the row their table expression specifies as READ TABLE
// searches it, with TableFindIndex for a line number and TableFindFree without BINARY SEARCH for a free key, also for
// KEY keyname and TABLE KEY keyname, which search as a free key of the key's components there; the operands converted
// by TableOperandStore. LineExists and LineIndex give the function's value from the search.

// LineExists is line_exists( … ) of the search res: whether it found a row.
func LineExists(res ReadResult) bool { return res.At >= 0 }

// LineIndex is line_index( … ) of the search res in t: the line number of the row found in the primary index, -1 in a
// hashed table, 0 where no row was found.
func LineIndex(t *Table, res ReadResult) int32 {
	switch {
	case res.At < 0:
		return 0
	case t.typ.Kind == KindHashed:
		return -1
	}
	return int32(res.At + 1)
}
