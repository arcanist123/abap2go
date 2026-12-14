package abap

// Table expressions itab[ … ] on the generic path (docs/spec/table_expressions.md). The row specification is searched
// with the functions of READ TABLE: TableFindIndex, TableFindFree and, for TABLE KEY, TableFindKey. TableExpressionRow
// is the row of a search where one is needed; ASSIGN, OPTIONAL, DEFAULT, line_exists( ) and line_index( ) look at the
// ReadResult themselves. The row is a DataRef, so a chain goes on from it with Component and Deref, an operand reads
// its Value, and a write goes through Store, which refuses the primary key of a sorted or hashed table. A whole row
// read into another type converts with TableRowFrom, a component of it with Convert.

// CxItabLineNotFound is the class of the exception of a table expression whose row does not exist.
const CxItabLineNotFound = "CX_SY_ITAB_LINE_NOT_FOUND"

var errItabLineNotFound = &Exception{Class: CxItabLineNotFound}

// TableExpressionIndex converts the line number of a table expression, v of type from, to i. Where a missing row is an
// exception it is converted whether t has rows or not; where a missing row has a result of its own (missing: ASSIGN,
// OPTIONAL, DEFAULT and the functions) as TableOperandStore does it, not at all for an empty table.
func TableExpressionIndex(t *Table, from Type, v any, missing bool) (int32, error) {
	store := func() (any, error) { return StatementStore(from, v, TypeI) }
	if missing {
		store = func() (any, error) { return TableOperandStore(t, from, v, TypeI) }
	}
	n, err := store()
	if err != nil {
		return 0, err
	}
	return n.(int32), nil
}

// TableExpressionRow is the row of t that the search res found, CX_SY_ITAB_LINE_NOT_FOUND where it found none.
func TableExpressionRow(t *Table, res ReadResult) (DataRef, error) {
	if res.At < 0 {
		return DataRef{}, errItabLineNotFound
	}
	return RefToRow(t.RowAt(res.At + 1)), nil
}
