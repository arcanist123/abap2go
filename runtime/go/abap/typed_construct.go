package abap

// The constructor operator VALUE in compiled code (docs/spec/constructors.md): what building a table in a data object
// does that no statement does.

// ConstructTable clears the table t for the rows of a VALUE that are put into it next, and returns what ends the
// construction. A LOOP … INTO over the table keeps its position until then, and goes on with the row behind it in the new
// rows; one that holds its current row ends the program with TABLE_FREE_IN_LOOP.
func ConstructTable[R any](t Tab[R]) func() {
	release := t.looping().hold()
	t.Clear()
	return release
}

// HoldLoops is ConstructTable for a table t that holds its start value, the one behind BASE, already.
func HoldLoops[R any](t Tab[R]) func() { return t.looping().hold() }

// ConstructedRow checks subrc, the result of inserting a single row of a VALUE: a duplicate of the unique primary key
// raises CX_SY_ITAB_DUPLICATE_KEY.
func ConstructedRow(subrc int32) {
	if subrc != 0 {
		panic(errItabDuplicateKey)
	}
}

// IllegalIndexOp ends the program where LINES OF takes FROM or TO by a hashed key.
func IllegalIndexOp() { panic(errIllegalIndexOp) }
