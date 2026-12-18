package abap

import (
	"slices"
	"strings"
)

// The cells of the constructor operator VALUE, from testdata/value_constructor.tsv (its header explains the format), run
// on the generic path (docs/spec/constructors.md) by the runner of reference.tsv (TestReferenceTable). A VALUE that is
// the whole right side of an assignment is built in its target where the specification says so (construct); any other is
// a value of its own (constructed), which a statement on tables finds in a hidden variable (operands).

// constructs reports whether the operand toks builds a value: CORRESPONDING type( … ), or VALUE type( … ) of nothing,
// components, rows or a start value, and not VALUE type( itab[ … ] … ).
func constructs(toks []string) bool {
	return toks[0] == "CORRESPONDING" || toks[0] == "VALUE" && (toks[2] == ")" || toks[2] == "(" || toks[2] == "LET" || toks[2] == "BASE" || toks[2] == "FOR" || toks[3] == "=")
}

// sameType reports whether a and b are the same named type, not only compatible ones: the types of a cell file are
// parsed once.
func sameType(a, b Type) bool {
	switch {
	case a.Kind != b.Kind:
		return false
	case a.Kind == KindStruct:
		return a.Struct == b.Struct
	case a.Kind == KindTable:
		return a.Table == b.Table
	}
	return Compatible(a, b)
}

// wholeObject reports whether the target tok is a data object of its own or a row, not a component.
func wholeObject(tok string) bool {
	if i := strings.LastIndex(tok, "]"); i >= 0 {
		tok = tok[i:]
	}
	return !strings.Contains(strings.ReplaceAll(tok, "->*", ""), "-")
}

// constructed is the value of VALUE type( … ) or CORRESPONDING type( … ), built in a data object of its own; to is the type # takes.
func (e *expressionCell) constructed(toks []string, to *Type) (expressionValue, error) {
	typ := e.typeOfOperand(toks, to)
	var place any = Initial(typ)
	err := e.construct(RefToVariable(&place, false), typ, toks, "")
	return expressionValue{typ: typ, v: place}, err
}

// storeAs is a move of v into the data object r of type t; with a conversion error r takes the value it leaves, if any.
func (e *expressionCell) storeAs(r DataRef, t Type, v expressionValue) error {
	x, err := v.as(t)
	if x == nil {
		return err
	}
	if serr := storeInto(r, t, x); serr != nil {
		return serr
	}
	return err
}

func storeInto(r DataRef, t Type, v any) error {
	if t.Kind != KindTable {
		return r.Store(v)
	}
	if err := r.Writable(); err != nil {
		return err
	}
	defer r.written()
	return MoveTable(r.Value().(*Table), v.(*Table))
}

// assignConstructed is target = VALUE type( … ) or CORRESPONDING type( … ): built in the target r of type t where # stands for its type or, for a
// whole data object, its own type is named; otherwise built aside and moved. name is the target as the code names it.
func (e *expressionCell) assignConstructed(r DataRef, t Type, toks []string, name string, whole bool) error {
	if toks[1] == "#(" || whole && sameType(e.typeOfOperand(toks, nil), t) {
		return e.construct(r, t, toks, name)
	}
	if err := r.Writable(); err != nil {
		return err
	}
	v, err := e.constructed(toks, nil)
	if err != nil {
		return err
	}
	return e.storeAs(r, t, v)
}

// construct builds VALUE type( … ) or CORRESPONDING type( … ) in the data object r of type t, which the code calls name.
func (e *expressionCell) construct(r DataRef, t Type, toks []string, name string) error {
	if toks[0] == "CORRESPONDING" {
		return e.corresponding(r, t, toks, name)
	}
	inner, err := e.let(toks[2 : len(toks)-1])
	if err != nil {
		return err
	}
	if len(inner) == 0 || inner[0] != "BASE" {
		done, err := ConstructStart(r, t)
		if err != nil {
			return err
		}
		defer done()
		return e.fill(r, t, inner, name)
	}
	n := extent(inner[1:])
	base, inner := inner[1:1+n], inner[1+n:]
	kept, err := e.startValue(r, t, base, name)
	if err != nil {
		return err
	}
	if !kept {
		defer e.held(r, t)()
	}
	return e.fill(r, t, inner, name)
}

// startValue gives the data object r of type t, which the code calls name, the value of the operand base behind BASE. It
// reports whether r kept its value, being the operand itself.
func (e *expressionCell) startValue(r DataRef, t Type, base []string, name string) (kept bool, err error) {
	for e.inPlace(base, t, true) {
		if base, err = e.branch(base); err != nil {
			return false, err
		}
		if base == nil {
			done, err := ConstructStart(r, t)
			if err == nil {
				done()
			}
			return false, err
		}
	}
	if len(base) == 1 && base[0] == name {
		return true, nil
	}
	if err := r.Writable(); err != nil {
		return false, err
	}
	if constructs(base) && (base[1] == "#(" || sameType(e.typeOfOperand(base, nil), t)) {
		return false, e.construct(r, t, base, "")
	}
	v, err := e.value(base, &t)
	if err != nil {
		return false, err
	}
	return t.Kind == KindTable && v.v == r.Value(), e.storeAs(r, t, v)
}

// held keeps the position of the LOOPs over a table while rows are put in behind a start value that replaced its rows,
// up to the call of what it returns.
func (e *expressionCell) held(r DataRef, t Type) func() {
	if t.Kind != KindTable {
		return func() {}
	}
	tab := r.Value().(*Table)
	loops := tab.loops
	tab.loops = nil
	return func() { tab.loops = loops }
}

// fill writes the components or the rows inner into r, which holds the start value and which the code calls name.
func (e *expressionCell) fill(r DataRef, t Type, inner []string, name string) error {
	if len(inner) == 0 {
		return nil
	}
	if t.Kind != KindTable {
		return e.components(r, t, inner, name)
	}
	return e.iterate(inner, func(rows []string) error { return e.rows(r.Value().(*Table), t.Table.Row, rows) })
}

// rows inserts the rows inner into tab.
func (e *expressionCell) rows(tab *Table, row Type, inner []string) error {
	var outer any = Initial(row)
	for len(inner) > 0 {
		if inner[0] != "(" {
			// c1 = v1 … for the rows behind it
			end := slices.Index(inner, "=") + 1
			for end += operandExtent(inner[end:]); end < len(inner) && inner[end] != "("; {
				end += 2 + operandExtent(inner[end+2:])
			}
			if err := e.components(RefToVariable(&outer, false), row, inner[:end], ""); err != nil {
				return err
			}
			inner = inner[end:]
			continue
		}
		end := parenEnd(inner, 0)
		line := inner[1:end]
		inner = inner[end+1:]
		if len(line) > 0 && line[0] == "LINES" {
			if err := e.linesOf(tab, line[2:]); err != nil {
				return err
			}
			continue
		}
		v := copyValue(outer)
		switch {
		case len(line) == 0:
		case len(line) > 1 && line[1] == "=":
			if err := e.components(RefToVariable(&v, false), row, line, ""); err != nil {
				return err
			}
		default:
			var err error
			if v, err = e.source(line, row); err != nil {
				return err
			}
		}
		if err := ConstructRow(tab, v); err != nil {
			return err
		}
	}
	return nil
}

// operandExtent is the number of tokens of the operand position toks starts with: single operands joined by operators.
func operandExtent(toks []string) int {
	n := 0
	for {
		if toks[n] == "-" {
			n++
		}
		n += extent(toks[n:])
		if n >= len(toks) || !slices.Contains([]string{"&&", "DIV", "MOD", "BIT-AND", "BIT-OR"}, toks[n]) && !arithmeticOperator(toks[n]) {
			return n
		}
		n++
	}
}

// components is c1 = v1 c2 = v2 …, assigned in their order to the structure r of type t, which the code calls name, if
// anything.
func (e *expressionCell) components(r DataRef, t Type, toks []string, name string) error {
	for len(toks) > 0 {
		n := 2 + operandExtent(toks[2:])
		src := toks[2:n]
		ct, c, err := follow(t, r, strings.Split(toks[0], "-"), nil)
		if err != nil {
			return err
		}
		if e.inPlace(src, ct, false) {
			err = e.assign(foundObject{typ: ct, ref: c}, src, "-")
		} else if constructs(src) && extent(src) == len(src) {
			at := ""
			if src[0] == "CORRESPONDING" && name != "" {
				// its operand may be the component itself
				at = name + "-" + toks[0]
			}
			err = e.assignConstructed(c, ct, src, at, false)
		} else {
			var v any
			if err = c.Writable(); err != nil {
				return err
			}
			if v, err = e.source(src, ct); v != nil {
				if serr := storeInto(c, ct, v); serr != nil {
					return serr
				}
			}
		}
		if err != nil {
			return err
		}
		toks = toks[n:]
	}
	return nil
}

// linesOf is ( LINES OF jtab [FROM n] [TO n] [STEP n] [USING KEY key] ).
func (e *expressionCell) linesOf(tab *Table, toks []string) error {
	n := extent(toks)
	src, err := e.value(toks[:n], &Type{Kind: KindTable, Table: tab.typ})
	if err != nil {
		return err
	}
	j := src.v.(*Table)
	if err := TableAccess(j); err != nil {
		return err
	}
	var iv Interval
	key := 0
	for toks = toks[n:]; len(toks) > 0; toks = toks[n:] {
		if toks[0] == "USING" {
			key, n = keyNumber(e.t, j, toks[2], nil), 3
			continue
		}
		n = 1 + operandExtent(toks[1:])
		v, err := e.source(toks[1:n], TypeI)
		if err != nil {
			return err
		}
		switch i := v.(int32); toks[0] {
		case "FROM":
			iv.From, iv.HasFrom = i, true
		case "TO":
			iv.To, iv.HasTo = i, true
		case "STEP":
			iv.Step, iv.HasStep = i, true
		default:
			e.t.Fatalf("LINES OF addition %q", toks[0])
		}
	}
	return ConstructLines(tab, src.typ, j, key, iv)
}

// constructorOperands is the statements whose operands are found in hidden variables.
var constructorOperands = []string{"APPEND", "INSERT", "MODIFY", "READ", "DELETE", "LOOP", "MOVE-CORRESPONDING"}

// constructorWord reports whether tok is the operator of an operand that operands evaluates.
func constructorWord(tok string) bool { return tok == "VALUE" || tok == "COND" || tok == "SWITCH" || tok == "REDUCE" || tok == "CORRESPONDING" || tok == "FILTER" }

// operands puts every VALUE, COND, SWITCH, REDUCE, CORRESPONDING and FILTER of a statement on tables into a hidden variable and gives the statement with their names.
// # is the row type of the table of the statement, behind a component of WITH KEY the type of the component.
func (e *expressionCell) operands(toks []string) ([]string, []*Table, error) {
	var out []string
	var tables []*Table
	for i := 0; i < len(toks); i++ {
		if !constructorWord(toks[i]) {
			out = append(out, toks[i])
			continue
		}
		end := parenEnd(toks, i+1)
		to, err := e.operandType(toks, i)
		if err != nil {
			return nil, nil, err
		}
		v, err := e.value(toks[i:end+1], to)
		if err != nil {
			return nil, nil, err
		}
		e.hidden++
		name := hiddenName + strings.Repeat("i", e.hidden)
		e.declare(name, v.typ, v.v, false)
		if tab, ok := v.v.(*Table); ok && !conditional(toks[i:]) {
			tables = append(tables, tab)
		}
		out, i = append(out, name), end
	}
	return out, tables, nil
}

// hiddenName starts the names of the hidden variables.
const hiddenName = "value$"

// hiddenVars is the hidden variables; nil where the file has no constructor expressions.
func (c *refCell) hiddenVars() map[string]*refVar {
	var vars map[string]*refVar
	for name, v := range c.vars {
		if strings.HasPrefix(name, hiddenName) {
			if vars == nil {
				vars = map[string]*refVar{}
			}
			vars[name] = v
		}
	}
	return vars
}

// operandType is the type that # takes in the operand position i of a statement on tables, nil where an explicit type
// stands there.
func (e *expressionCell) operandType(toks []string, i int) (*Type, error) {
	if toks[i+1] != "#(" || toks[i-1] == "AT" || toks[i-1] == "OF" || toks[i-1] == "TABLE" || toks[i-1] == "lines(" || toks[i-1] == "MOVE-CORRESPONDING" {
		return nil, nil
	}
	if toks[i-1] == "INDEX" {
		return &TypeI, nil
	}
	at := 1
	switch toks[0] {
	case "LOOP":
		at = 2
	case "APPEND":
		at = indexOf(toks, "TO") + 1
	case "INSERT":
		at = indexOf(toks, "INTO") + 1
	}
	if toks[at] == "TABLE" {
		at++
	}
	typ, _, err := e.place(toks[at])
	if err != nil {
		return nil, err
	}
	typ = typ.Table.Row
	if toks[i-1] == "=" || toks[i-1] == ">" {
		typ = FreeComponentType(typ, FreeComponent{Path: KeyPaths(typ, toks[i-2])[0]})
	}
	return &typ, nil
}

// template is the string template toks, |a{ dobj }b|: the texts and the operands of its tokens.
func (e *expressionCell) template(toks []string) (expressionValue, error) {
	out := ""
	toks = slices.Clone(toks)
	toks[0] = toks[0][1:]
	toks[len(toks)-1] = strings.TrimSuffix(toks[len(toks)-1], "|")
	for i := 0; ; {
		text, more := strings.CutSuffix(strings.TrimPrefix(toks[i], "}"), "{")
		out += goText(text)
		if !more {
			return expressionValue{typ: TypeString, v: out}, nil
		}
		end := i + 1 + operandExtent(toks[i+1:])
		typ, v, err := e.keyOperand(toks[i+1 : end])
		if err != nil {
			return expressionValue{typ: TypeString}, err
		}
		var settings []TemplateSetting
		for !strings.HasPrefix(toks[end], "}") {
			// WIDTH = n, ALIGN = RIGHT
			option, n := toks[end], operandExtent(toks[end+2:])
			src := toks[end+2 : end+2+n]
			end += 2 + n
			if option == "ALIGN" {
				settings = append(settings, Setting(OptionAlign, map[string]int32{"LEFT": AlignLeft, "RIGHT": AlignRight}[src[0]]))
				continue
			}
			w, err := e.source(src, TypeI)
			if err != nil {
				return expressionValue{typ: TypeString}, err
			}
			settings = append(settings, Setting(OptionWidth, w.(int32)))
		}
		text = e.text(typ, v)
		if settings != nil {
			if text, err = Embed(templateSession(), typ, v, settings...); err != nil {
				return expressionValue{typ: TypeString}, err
			}
		}
		out, i = out+text, end
	}
}
