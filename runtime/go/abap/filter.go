package abap

// The component operator FILTER on the generic path (docs/spec/constructors.md, "FILTER"): the rows of a table that meet
// a condition on the components of a key, or with EXCEPT those that do not, as the rows of a table of another type.

// FilterTerm is one comparison of the condition: the component of the source row, the operator, and the value it is
// compared with, of the type of the component, or with a filter table the component of a row of that table. IS INITIAL
// is = with the initial value, IS NOT INITIAL <>.
type FilterTerm struct {
	Column FreeComponent
	Op     FilterOp
	Value  any
	Other  FreeComponent
}

// FilterOp is a comparison operator of FILTER.
type FilterOp int

const (
	FilterEQ FilterOp = iota
	FilterNE
	FilterLT
	FilterLE
	FilterGT
	FilterGE
)

// holds reports whether a comparison with the result c, as compareSame gives it, meets the operator.
func (op FilterOp) holds(c int) bool {
	switch op {
	case FilterEQ:
		return c == 0
	case FilterNE:
		return c != 0
	case FilterLT:
		return c < 0
	case FilterLE:
		return c <= 0
	case FilterGT:
		return c > 0
	}
	return c >= 0
}

// FilterWhere is the condition of the basic form for rows of type row: every comparison with its value holds.
func FilterWhere(row Type, terms []FilterTerm) func(any) bool {
	return func(v any) bool {
		for _, t := range terms {
			typ, x := freePart(row, v, t.Column)
			if !t.Op.holds(compareSame(typ, x, t.Value)) {
				return false
			}
		}
		return true
	}
}

// FilterIn is the condition of the form with the filter table f, of type ft: at least one row of f meets every
// comparison.
func FilterIn(row, ft Type, f *Table, terms []FilterTerm) func(any) bool {
	return func(v any) bool {
	rows:
		for _, r := range f.rows {
			for _, t := range terms {
				typ, x := freePart(row, v, t.Column)
				_, y := freePart(ft.Table.Row, r.Value, t.Other)
				if !t.Op.holds(compareSame(typ, x, y)) {
					continue rows
				}
			}
			return true
		}
		return false
	}
}

// Filter is FILTER type( itab … ): a table of type to with the rows of t, of type src, that meet the condition, or with
// except those that do not, taken in the order of the key number key of t and put in as a block. A row that does not
// convert ends the program with the runtime error of the conversion, a duplicate of a unique key with ITAB_DUPLICATE_KEY.
func Filter(src Type, t *Table, key int, except bool, meets func(any) bool, to Type) (*Table, error) {
	var rows []any
	for _, r := range t.keyRows(key) {
		if meets(r.Value) == except {
			continue
		}
		v, err := TableRowFrom(src.Table.Row, r.Value, to.Table.Row)
		if err != nil {
			return nil, err
		}
		rows = append(rows, v)
	}
	out := Initial(to).(*Table)
	_, err := TableInsertRows(out, rows)
	return out, err
}
