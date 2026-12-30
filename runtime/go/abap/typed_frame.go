package abap

// Frame is one call of a procedure whose data objects a data reference or a field symbol may outlive. Such a pointer holds the
// frame as its row (RefOf.Row): it points at a data object only as long as the call runs. The procedure defers End, so
// that an exception ends the call too, behind the handler of a CATCH BEFORE UNWIND.
type Frame struct{ ended bool }

// In reports whether the call runs.
func (f *Frame) In() bool { return !f.ended }

// End is the end of the call.
func (f *Frame) End() { f.ended = true }

// Omitted is the row of a parameter passed by reference that the call does not supply: its data object belongs to the call
// of the procedure, whose frame Owned puts there.
var Omitted = new(Frame)

// Owned gives the parameter r the frame f of the call where the caller does not supply it.
func (r *RefOf[T]) Owned(f *Frame) {
	if r.Row == Omitted {
		r.Row = f
	}
}

// Of gives r, a pointer at a row, the owner of the table the row is in: the frame of a call, or the row of the pointer
// that leads to the table, nil for a table that nothing ends. The row is there as long as both are.
func (r RefOf[T]) Of(owner interface{ In() bool }) RefOf[T] {
	switch row := r.Row.(type) {
	case nil:
		if r.P != nil {
			r.Row = owner
		}
	case keyedPlace:
		if owner != nil {
			r.Row = ownedKeyed{ownedRow{owner, r.Row}, row}
		}
	default:
		if owner != nil {
			r.Row = ownedRow{owner, row}
		}
	}
	return r
}

// ownedRow is a row and the owner of its table.
type ownedRow struct{ owner, row interface{ In() bool } }

func (r ownedRow) In() bool { return r.owner.In() && r.row.In() }

// ownedKeyed is an ownedRow of a table with secondary keys, which hears of the writes.
type ownedKeyed struct {
	ownedRow
	keyedPlace
}
