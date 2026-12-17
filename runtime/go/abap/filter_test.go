package abap

// The cells of the component operator FILTER, from testdata/filter.tsv (its header explains the format), run on the
// generic path (docs/spec/constructors.md, "FILTER") by the runner of reference.tsv (TestReferenceTable). The result is
// a value of its own, which the statement around it moves.

var filterOps = map[string]FilterOp{
	"=": FilterEQ, "<>": FilterNE, "<": FilterLT, "<=": FilterLE, ">": FilterGT, ">=": FilterGE,
	"EQ": FilterEQ, "NE": FilterNE, "LT": FilterLT, "LE": FilterLE, "GT": FilterGT, "GE": FilterGE,
}

// filtered is the value of FILTER type( itab [EXCEPT] [USING KEY key] WHERE … ) and of the form with IN ftab; to is the
// type # takes. itab is evaluated before ftab, and both before the operands of the condition, which are evaluated in
// their order, also where itab has no row.
func (e *expressionCell) filtered(toks []string, to *Type) (expressionValue, error) {
	typ := e.typeOfOperand(toks, to)
	inner := toks[2 : len(toks)-1]
	n := extent(inner)
	src, err := e.filterSource(inner[:n])
	if err != nil {
		return expressionValue{typ: typ}, err
	}
	table := src.v.(*Table)
	row := src.typ.Table.Row
	var other expressionValue
	except, key := false, 0
	for inner = inner[n:]; inner[0] != "WHERE"; inner = inner[n:] {
		switch inner[0] {
		case "EXCEPT":
			except, n = true, 1
		case "USING":
			// behind ftab it is the key of ftab, which does not change the result
			if n = 3; other.v == nil {
				key = keyNumber(e.t, table, inner[2], nil)
			}
		case "IN":
			n = 1 + extent(inner[1:])
			if other, err = e.filterSource(inner[1:n]); err != nil {
				return expressionValue{typ: typ}, err
			}
		default:
			e.t.Fatalf("FILTER addition %q", inner)
		}
	}
	component := func(row Type, name string) FreeComponent { return (&changeCell{t: e.t, row: row}).component(name) }
	var terms []FilterTerm
	for len(inner) > 0 {
		// WHERE or AND, the component
		term := FilterTerm{Column: component(row, inner[1])}
		ct := FreeComponentType(row, term.Column)
		switch inner = inner[2:]; {
		case inner[0] == "IS":
			term.Value = Initial(ct)
			if n = 2; inner[1] == "NOT" {
				term.Op, n = FilterNE, 3
			}
		case other.v != nil:
			term.Op, term.Other, n = filterOps[inner[0]], component(other.typ.Table.Row, inner[1]), 2
		default:
			term.Op, n = filterOps[inner[0]], 1+operandExtent(inner[1:])
			v, err := e.source(inner[1:n], ct)
			if err != nil {
				return expressionValue{typ: typ}, err
			}
			term.Value = copyValue(v)
		}
		terms, inner = append(terms, term), inner[n:]
	}
	meets := FilterWhere(row, terms)
	if other.v != nil {
		meets = FilterIn(row, other.typ, other.v.(*Table), terms)
	}
	out, err := Filter(src.typ, table, key, except, meets, typ)
	if err != nil {
		return expressionValue{typ: typ}, err
	}
	return expressionValue{typ: typ, v: out}, nil
}

// filterSource is the table itab or ftab.
func (e *expressionCell) filterSource(toks []string) (expressionValue, error) {
	v, err := e.value(toks, nil)
	if err == nil {
		err = TableAccess(v.v.(*Table))
	}
	return v, err
}
