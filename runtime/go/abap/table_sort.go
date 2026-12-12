package abap

import "slices"

// SORT on the generic path (docs/spec/table_statements.md, "SORT"): the rows of a standard table in a new order of its
// index, those of a hashed table in a new order of the table. Rows of an equal sort key keep their order, with and
// without STABLE, so the sort is stable either way.

// SortComponent is a component of the sort key of SORT … BY: the component, or its subfield, as a free key names it,
// and its direction.
type SortComponent struct {
	FreeComponent
	Descending bool
}

// TableSort is SORT t [ASCENDING|DESCENDING] [BY …]: by the components by, in their order of priority, each with its
// own direction; by nil sorts by the primary key, every component in the direction descending gives, and leaves a
// standard table with an empty primary key as it is. The rows stay the rows they were and keep their places in every
// index but the order of the table, and a LOOP over the table keeps its position, from which it goes on in the new
// order. t is a standard or a hashed table; SORT of a sorted table is a syntax error. It returns the runtime error
// where a LOOP that holds its current row runs over t.
func TableSort(t *Table, by []SortComponent, descending bool) error {
	if by == nil {
		for _, path := range t.typ.Primary.Components {
			by = append(by, SortComponent{FreeComponent: FreeComponent{Path: path}, Descending: descending})
		}
	}
	if len(by) == 0 {
		return nil
	}
	if err := t.freeInLoop(); err != nil {
		return err
	}
	row := t.typ.Row
	slices.SortStableFunc(t.rows, func(a, b *Row) int {
		for _, c := range by {
			ct, x := freePart(row, a.Value, c.FreeComponent)
			_, y := freePart(row, b.Value, c.FreeComponent)
			if r := compareSame(ct, x, y); r != 0 {
				if c.Descending {
					return -r
				}
				return r
			}
		}
		return 0
	})
	return nil
}
