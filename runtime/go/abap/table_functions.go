package abap

// The built-in functions on internal tables on the generic path (docs/spec/table_statements.md, "Table functions"):
// lines( ) is Lines; line_exists( ) and line_index( ) search the row their table expression specifies as READ TABLE
// searches it, by its line number or by a free key, and give whether a row was found or its line number. KEY keyname
// and TABLE KEY keyname search as a free key of the key's components there. The operands of the row specification are
// converted to the types of their components only where the table has rows: an empty table has no row whatever they
// hold.

// TableExprStore converts an operand of the row specification of a table expression in line_exists or line_index, v
// of type from, to the type to of its component, or to i for a line number: nil and no error where t has no rows, for
// TableExprFind and TableExprIndex find no row then without looking at it. An arithmetic expression as the operand is
// calculated before, on an empty table too.
func TableExprStore(t *Table, from Type, v any, to Type) (any, error) {
	if len(t.rows) == 0 {
		return nil, nil
	}
	return StatementStore(from, v, to)
}

// TableExprIndex is the search of t[ n ] and t[ KEY primary_key INDEX n ] in line_exists: row n, n converted by
// TableExprStore.
func TableExprIndex(t *Table, n any) ReadResult {
	if len(t.rows) == 0 {
		return notFound(0)
	}
	return TableFindIndex(t, n.(int32))
}

// TableExprFind is the search of t[ c1 = v1 … ], t[ KEY primary_key [COMPONENTS] c1 = v1 … ] and t[ TABLE KEY
// primary_key [COMPONENTS] c1 = v1 … ] in line_exists and line_index: the search of READ TABLE … WITH KEY by the
// components cs, without BINARY SEARCH, values converted by TableExprStore.
func TableExprFind(t *Table, cs []FreeComponent, values []any) ReadResult {
	if len(t.rows) == 0 {
		return notFound(0)
	}
	return TableFindFree(t, cs, values, false)
}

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
