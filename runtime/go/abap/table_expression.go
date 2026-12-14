package abap

// Table expressions itab[ … ] on the generic path (docs/spec/table_expressions.md). The row specification is searched
// with the functions of READ TABLE: TableFindIndex, TableFindFree and, for TABLE KEY, TableFindKey, the operands
// converted by TableOperandStore. TableExpressionRow is the row of a search where one is needed; ASSIGN, OPTIONAL,
// DEFAULT, line_exists( ) and line_index( ) look at the ReadResult themselves. The row is a DataRef, so a chain goes on
// from it with Component and Deref, an operand reads its Value, and a write goes through Store, which refuses the
// primary key of a sorted or hashed table. A whole row read into another type converts with TableRowFrom, a component
// of it with Convert.

// CxItabLineNotFound is the class of the exception of a table expression whose row does not exist.
const CxItabLineNotFound = "CX_SY_ITAB_LINE_NOT_FOUND"

var errItabLineNotFound = &Exception{Class: CxItabLineNotFound}

// TableExpressionRow is the row of t that the search res found, CX_SY_ITAB_LINE_NOT_FOUND where it found none.
func TableExpressionRow(t *Table, res ReadResult) (DataRef, error) {
	if res.At < 0 {
		return DataRef{}, errItabLineNotFound
	}
	return RefToRow(t.RowAt(res.At + 1)), nil
}
