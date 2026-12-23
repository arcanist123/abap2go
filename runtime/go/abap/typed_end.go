package abap

import "reflect"

// The end of a row that holds tables. A field symbol, a data reference or a parameter into a row of such an inner table
// has to find out that the row around it was deleted or written over, as the inner row went with it. The inner table is a Go
// value of its own that knows nothing of the row it lies in, so the outer table tells it.

// Holding gives t the function that ends the rows of the tables a row of t holds: the compiler makes it for the row
// types with an inner table whose rows a pointer can outlive.
func (t *TableOf[R]) Holding(ends func(*R)) *TableOf[R] {
	t.ends = ends
	return t
}

func (t *PagedTableOf[R]) Holding(ends func(*R)) *PagedTableOf[R] {
	t.ends = ends
	return t
}

func (t *SlotTableOf[R]) Holding(ends func(*R)) *SlotTableOf[R] {
	t.ends = ends
	return t
}

func (t *TableOf[R]) endRow(p *R) {
	if t.ends != nil {
		t.ends(p)
	}
}

func (t *PagedTableOf[R]) endRow(p *R) {
	if t.ends != nil {
		t.ends(p)
	}
}

func (t *SlotTableOf[R]) endRow(p *R) {
	if t.ends != nil {
		t.ends(p)
	}
}

// written tells whether p already holds what is written into it: MODIFY of a row from itself, which leaves its tables, and
// the pointers into them, as they are. Two rows with the same tables, not only equal ones, are one row.
func written[R any](ends func(*R), p, by *R) bool {
	return ends != nil && reflect.TypeFor[R]().Comparable() && any(*p) == any(*by)
}

func (t *TableOf[R]) written(p, by *R) bool      { return written(t.ends, p, by) }
func (t *PagedTableOf[R]) written(p, by *R) bool { return written(t.ends, p, by) }
func (t *SlotTableOf[R]) written(p, by *R) bool  { return written(t.ends, p, by) }

// endAll ends every row of t: t gets other rows.
func (t *TableOf[R]) endAll() {
	if t.ends != nil {
		for i := range t.rows {
			t.ends(&t.rows[i])
		}
	}
}

func (t *PagedTableOf[R]) endAll() {
	if t.ends != nil {
		for i := range t.lines {
			t.ends(t.row(i))
		}
	}
}

// EndRows ends t, which goes with the row around it: no pointer into its rows points at a data object from now on, a
// LOOP over it ends, and one that holds its current row ends the program. t is nil in a slot without a row.
func (t *TableOf[R]) EndRows() {
	if t != nil {
		t.Clear()
	}
}

func (t *PagedTableOf[R]) EndRows() {
	if t != nil {
		t.Clear()
	}
}

func (t *SlotTableOf[R]) EndRows() {
	if t != nil {
		t.Clear()
	}
}
