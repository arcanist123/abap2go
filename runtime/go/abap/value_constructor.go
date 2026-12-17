package abap

// The constructor operator VALUE on the generic path (docs/spec/constructors.md): what building a structure or a table
// in a data object does that no statement does. The components of a structure and its start value behind BASE are
// written through DataRef.Store, as moves are.

// errIllegalIndexOp ends the program where LINES OF takes FROM or TO by a hashed key, which has no line numbers.
var errIllegalIndexOp = &RuntimeError{Name: "ITAB_ILLEGAL_INDEX_OP", Text: "a hashed table key is read by a line number"}

// ConstructStart initialises the data object r, of type t, for the value that is built in it, and returns what ends the
// construction. The error is that of a write through r or, for a table, of replacing it in a LOOP. A LOOP … INTO over the
// table keeps its position while the rows are put in, and goes on with the row behind it in the new rows.
func ConstructStart(r DataRef, t Type) (func(), error) {
	if err := r.Writable(); err != nil {
		return nil, err
	}
	if t.Kind != KindTable {
		return func() {}, r.Store(Initial(t))
	}
	tab := r.Value().(*Table)
	if err := ClearTable(tab); err != nil {
		return nil, err
	}
	r.written()
	loops := tab.loops
	tab.loops = nil
	return func() { tab.loops = loops }, nil
}

// ConstructRow puts row, a value of the row type, into the table t under construction, as INSERT … INTO TABLE does. A
// duplicate of a unique key, also of the primary one, raises CX_SY_ITAB_DUPLICATE_KEY and is not inserted.
func ConstructRow(t *Table, row any) error {
	subrc, err := TableInsert(TableTypeOf(t.typ), t, row)
	if err == nil && subrc != 0 {
		return errItabDuplicateKey
	}
	return err
}

// ConstructLines puts the rows of LINES OF j, of type src, by its key number key, into the table t under construction:
// a block, in which a duplicate of a unique key ends the program with ITAB_DUPLICATE_KEY. FROM and TO by a hashed key end
// it with ITAB_ILLEGAL_INDEX_OP.
func ConstructLines(t *Table, src Type, j *Table, key int, iv Interval) error {
	if (iv.HasFrom || iv.HasTo) && j.typ.KeyByNumber(key).Access == AccessHashed {
		return errIllegalIndexOp
	}
	rows, err := TableBlockBy(src, j, key, iv, t.typ.Row)
	if err != nil {
		return err
	}
	_, err = TableInsertRows(t, rows)
	return err
}
