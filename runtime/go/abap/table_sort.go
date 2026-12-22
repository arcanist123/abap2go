package abap

import (
	"bytes"
	"slices"
)

// SORT on the generic path: the rows of a standard table in a new order of its
// index, those of a hashed table in a new order of the table. Rows of an equal sort key keep their order, with and
// without STABLE, so the sort is stable either way.

// SortComponent is a component of the sort key of SORT … BY: the component, or its subfield, as a free key names it,
// its direction, and whether AS TEXT applies to it: then its components of type c or string,
// it itself or those of a structure, compare by the order of texts.
type SortComponent struct {
	FreeComponent
	Descending bool
	AsText     bool
}

// TableSort is SORT t [ASCENDING|DESCENDING] [AS TEXT] [BY …]: by the components by, in their order of priority, each
// with its own direction; by nil sorts by the primary key, every component in the direction descending gives and as
// text where asText is set, and leaves a standard table with an empty primary key as it is. The rows stay the rows they were and keep their places in every
// index but the order of the table, and a LOOP over the table keeps its position, from which it goes on in the new
// order. t is a standard or a hashed table; SORT of a sorted table is a syntax error. It returns the runtime error
// where a LOOP that holds its current row runs over t.
func TableSort(t *Table, by []SortComponent, descending, asText bool) error {
	if by == nil {
		for _, path := range t.typ.Primary.Components {
			by = append(by, SortComponent{FreeComponent: FreeComponent{Path: path}, Descending: descending, AsText: asText})
		}
	}
	if len(by) == 0 {
		return nil
	}
	if err := t.freeInLoop(); err != nil {
		return err
	}
	row := t.typ.Row
	if slices.ContainsFunc(by, func(c SortComponent) bool { return c.AsText }) {
		sortAsText(t, by)
		return nil
	}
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

// sortAsText sorts the rows of t by components of which at least one compares as text. The parts of the sort key of
// each row are taken once: the sort key of the order of texts for a component of type c or string to which AS TEXT
// applies, the component itself for every other.
func sortAsText(t *Table, by []SortComponent) {
	type sortRow struct {
		row   *Row
		parts []sortPart
	}
	rows := make([]sortRow, len(t.rows))
	ends := make([]int, len(by)) // the end of the parts of each component
	for i, r := range t.rows {
		var parts []sortPart
		for j, c := range by {
			ct, x := freePart(t.typ.Row, r.Value, c.FreeComponent)
			if c.AsText {
				parts = textSortParts(ct, x, parts)
			} else {
				parts = append(parts, sortPart{typ: ct, value: x})
			}
			ends[j] = len(parts)
		}
		rows[i] = sortRow{r, parts}
	}
	slices.SortStableFunc(rows, func(a, b sortRow) int {
		at := 0
		for j, c := range by {
			for ; at < ends[j]; at++ {
				if r := a.parts[at].compare(b.parts[at]); r != 0 {
					if c.Descending {
						return -r
					}
					return r
				}
			}
		}
		return 0
	})
	for i, r := range rows {
		t.rows[i] = r.row
	}
}

// sortPart is a part of the sort key of a row: the sort key of a text, or a value of another type.
type sortPart struct {
	key   []byte
	typ   Type
	value any
}

func (p sortPart) compare(q sortPart) int {
	if p.key != nil {
		return bytes.Compare(p.key, q.key)
	}
	return compareSame(p.typ, p.value, q.value)
}

// textSortParts appends the parts of a value to which AS TEXT applies: a c or string value as its sort key, a structure
// component by component, anything else as itself.
func textSortParts(t Type, v any, parts []sortPart) []sortPart {
	switch t.Kind {
	case KindC, KindString:
		return append(parts, sortPart{key: TextSortKey(v.(string))})
	case KindStruct:
		for i, c := range t.Struct.Components {
			parts = textSortParts(c.Type, v.(Struct)[i], parts)
		}
		return parts
	}
	return append(parts, sortPart{typ: t, value: v})
}
