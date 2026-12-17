package abap

import (
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// The cells of table expressions, from testdata/itab_expression.tsv (its header explains the format), run on the
// generic path (docs/spec/table_expressions.md) by the runner of reference.tsv (TestReferenceTable). expressionCell
// does the statements and operands with table expressions and constructor expressions; a table expression in the place
// of a data object of any other statement is found through refCell.place.

type expressionCell struct{ *refCell }

// foldExpressions joins the tokens of each table expression, t[ k = 'b' ]-n, to one token.
func foldExpressions(toks []string) []string {
	var out []string
	for i := 0; i < len(toks); {
		n := bracketEnd(toks[i:])
		out = append(out, strings.Join(toks[i:i+n], " "))
		i += n
	}
	return out
}

// bracketEnd is the number of tokens of the operand toks starts with: those up to the last closing bracket of a table
// expression, otherwise one.
func bracketEnd(toks []string) int {
	depth := 0
	for i, tok := range toks {
		if literalToken(tok) {
			if depth == 0 {
				return 1
			}
			continue
		}
		if strings.HasPrefix(tok, "]") {
			depth--
		}
		if strings.HasSuffix(tok, "[") {
			depth++
		}
		if depth == 0 {
			return i + 1
		}
	}
	panic("a table expression without its end: " + strings.Join(toks, " "))
}

func literalToken(tok string) bool { return strings.HasPrefix(tok, "'") || strings.HasPrefix(tok, "`") }

// parenEnd is the index of the parenthesis that closes the one toks[open] ends with.
func parenEnd(toks []string, open int) int {
	depth := 0
	for i := open; i < len(toks); i++ {
		switch {
		case literalToken(toks[i]) || strings.Contains(toks[i], "[ "):
		case strings.HasSuffix(toks[i], "("):
			depth++
		case toks[i] == ")":
			if depth--; depth == 0 {
				return i
			}
		}
	}
	panic("a parenthesis without its end: " + strings.Join(toks, " "))
}

// extent is the number of tokens of the single operand toks starts with.
func extent(toks []string) int {
	switch {
	case toks[0] == "VALUE" || toks[0] == "REF" || toks[0] == "CONV" || conditional(toks) ||
		slices.Contains([]string{"EXACT", "NEW", "REDUCE", "CORRESPONDING", "FILTER"}, toks[0]):
		return parenEnd(toks, 1) + 1
	case strings.HasPrefix(toks[0], "|"):
		for i, tok := range toks {
			if strings.HasSuffix(tok, "|") && (i > 0 || len(tok) > 1) {
				return i + 1
			}
		}
	case strings.HasSuffix(toks[0], "(") && !literalToken(toks[0]):
		return parenEnd(toks, 0) + 1
	}
	return 1
}

var subfieldSuffix = regexp.MustCompile(`^(.*?)(?:\+(\d+))?\((\d+)\)$`)

// foundObject is what a table expression leads to: whether every row of the chain exists, the result of the last search
// done, the data object with its type, whether it is a whole row, and the subfield of it, of length 0 for none.
type foundObject struct {
	ok       bool
	res      ReadResult
	typ      Type
	ref      DataRef
	whole    bool
	off, len int32
}

// find resolves the table expression tok, from its first table to the last component. A row that does not exist ends the
// search with ok false, an exception of an operand with the error.
func (e *expressionCell) find(tok string) (foundObject, error) {
	toks := readTokens.FindAllString(tok, -1)
	var f foundObject
	var err error
	if f.typ, f.ref, err = e.place(strings.TrimSuffix(toks[0], "[")); err != nil {
		return f, err
	}
	for i := 0; ; {
		depth, end := 1, i+1
		for ; ; end++ {
			if !literalToken(toks[end]) {
				if strings.HasPrefix(toks[end], "]") {
					if depth--; depth == 0 {
						break
					}
				}
				if strings.HasSuffix(toks[end], "[") {
					depth++
				}
			}
		}
		tab := f.ref.Value().(*Table)
		if err := TableAccess(tab); err != nil {
			return f, err
		}
		if f.res, err = e.search(tab, foldExpressions(toks[i+1:end])); err != nil {
			return f, err
		}
		if f.ref, err = TableExpressionRow(tab, f.res); err != nil {
			return f, nil
		}
		suffix, more := strings.CutSuffix(toks[end][1:], "[")
		if m := subfieldSuffix.FindStringSubmatch(suffix); m != nil {
			off, _ := strconv.Atoi("0" + m[2])
			n, _ := strconv.Atoi(m[3])
			suffix, f.off, f.len = m[1], int32(off), int32(n)
		}
		comps, segments := suffixPath(suffix)
		if f.typ, f.ref, err = follow(tab.typ.Row, f.ref, comps, segments); err != nil {
			return f, err
		}
		if !more {
			f.ok, f.whole = true, suffix == ""
			return f, nil
		}
		i = end
	}
}

// suffixPath is the components and the segments behind -> of -a-b->c or ->*, as follow takes them.
func suffixPath(suffix string) (comps, segments []string) {
	segments = strings.Split(suffix, "->")
	return strings.Split(segments[0], "-")[1:], segments[1:]
}

// typeOfExpression is the static type of the table expression tok, known without any row.
func (e *expressionCell) typeOfExpression(tok string) Type {
	toks := readTokens.FindAllString(tok, -1)
	typ, _ := e.staticType(strings.TrimSuffix(toks[0], "["))
	depth := 0
	for i, tok := range toks {
		if literalToken(tok) {
			continue
		}
		if strings.HasPrefix(tok, "]") {
			if depth--; depth == 0 {
				typ = typ.Table.Row
				suffix := strings.TrimSuffix(tok[1:], "[")
				sub := subfieldSuffix.FindStringSubmatch(suffix)
				if sub != nil {
					suffix = sub[1]
				}
				comps, segments := suffixPath(suffix)
				for {
					for _, name := range comps {
						typ = typ.Struct.Components[typ.Struct.component(name)].Type
					}
					if len(segments) == 0 {
						break
					}
					typ, comps = *typ.Ref, nil
					if segments[0] != "*" {
						comps = strings.Split(segments[0], "-")
					}
					segments = segments[1:]
				}
				if sub != nil {
					n, _ := strconv.Atoi(sub[3])
					typ = FreeComponentType(typ, FreeComponent{Len: int32(n)})
				}
			}
		}
		if i == 0 || strings.HasSuffix(tok, "[") {
			depth++
		}
	}
	return typ
}

// search finds the row of tab that the row specification spec gives.
func (e *expressionCell) search(tab *Table, spec []string) (ReadResult, error) {
	row := tab.typ.Row
	key := 0
	index := spec[0] != "KEY" && spec[0] != "TABLE" && (len(spec) == 1 || spec[1] != "=")
	if spec[0] == "KEY" && spec[2] == "INDEX" {
		key, index, spec = keyNumber(e.t, tab, spec[1], nil), true, spec[3:]
	}
	if index {
		typ, v, calculated, err := e.operandOf(spec, &TypeI)
		if err != nil {
			return ReadResult{}, err
		}
		if calculated {
			return TableFindIndexBy(tab, key, v.(int32)), nil
		}
		if v, err = TableOperandStore(tab, typ, v, TypeI); err != nil {
			return ReadResult{}, err
		}
		return TableFindIndexBy(tab, key, v.(int32)), nil
	}
	tableKey := spec[0] == "TABLE"
	switch {
	case tableKey:
		key, spec = keyNumber(e.t, tab, spec[2], nil), spec[3:]
	case spec[0] == "KEY" && spec[1] != "=":
		key, spec = keyNumber(e.t, tab, spec[1], nil), spec[2:]
	}
	if spec[0] == "COMPONENTS" && spec[1] != "=" {
		spec = spec[1:]
	}
	var cs []FreeComponent
	var values []any
	for len(spec) > 0 {
		fc := (&changeCell{t: e.t, row: row}).component(spec[0])
		if spec[1] != "=" {
			e.t.Fatalf("row specification %q", spec)
		}
		spec = spec[2:]
		n := extent(spec)
		if n < len(spec) && arithmeticOperator(spec[n]) {
			n += 1 + extent(spec[n+1:])
		}
		ct := FreeComponentType(row, fc)
		typ, v, calculated, err := e.operandOf(spec[:n], &ct)
		if err == nil && !calculated {
			v, err = TableOperandStore(tab, typ, v, ct)
		}
		if err != nil {
			return ReadResult{}, err
		}
		cs, values, spec = append(cs, fc), append(values, v), spec[n:]
	}
	if !tableKey {
		return TableFindFreeBy(tab, key, cs, values), nil
	}
	var keyed []any
	for _, path := range tab.typ.KeyByNumber(key).Components {
		keyed = append(keyed, values[slices.IndexFunc(cs, func(c FreeComponent) bool { return slices.Equal(c.Path, path) })])
	}
	return TableFindKeyBy(tab, key, keyed), nil
}

func arithmeticOperator(tok string) bool { _, ok := functionOps[tok]; return ok }

// dataObject is the data object of a table expression as an operand or a target: refCell.place.
func (e *expressionCell) dataObject(tok string) (Type, DataRef, error) {
	f, err := e.find(tok)
	if err == nil && !f.ok {
		err = errItabLineNotFound
	}
	return f.typ, f.ref, err
}

// expressionValue is a value with its type; whole for a whole row read by a table expression.
type expressionValue struct {
	typ   Type
	v     any
	whole bool
}

// as is the value converted to the type to.
func (v expressionValue) as(to Type) (any, error) {
	switch {
	case Compatible(v.typ, to):
		return copyValue(v.v), nil
	case v.whole:
		return TableRowFrom(v.typ, v.v, to)
	}
	return Convert(v.typ, v.v, to)
}

// value is the value of a single operand; to is the type of the target it is for, nil for none, which #( ) takes.
func (e *expressionCell) value(toks []string, to *Type) (expressionValue, error) {
	if v, done, err := e.call(toks); done {
		return v, err
	}
	switch tok := toks[0]; {
	case conditional(toks):
		return e.conditionalValue(toks, to)
	case reduction(toks):
		return e.reducedValue(toks, to)
	case tok == "VALUE" && constructs(toks):
		return e.constructed(toks, to)
	case tok == "VALUE":
		return e.valueOf(toks, to)
	case tok == "CONV" || tok == "EXACT":
		typ := e.typeOfOperand(toks, to)
		inner, err := e.let(toks[2 : len(toks)-1])
		if err != nil {
			return expressionValue{typ: typ}, err
		}
		if extent(inner) < len(inner) {
			v, err := e.source(inner, typ)
			return expressionValue{typ: typ, v: v}, err
		}
		v, err := e.value(inner, nil)
		switch {
		case err != nil:
		case tok == "EXACT":
			v.v, err = ConvertExact(v.typ, v.v, typ)
		default:
			v.v, err = v.as(typ)
		}
		if e.conditionals && err != nil {
			v.v = nil
		}
		return expressionValue{typ: typ, v: v.v}, err
	case strings.HasPrefix(tok, "|"):
		return e.template(toks)
	case tok == "to_upper(" || tok == "to_lower(":
		typ, v, err := e.keySingle(toks)
		return expressionValue{typ: typ, v: v}, err
	case tok == "lines(" && (toks[1] == "VALUE" || conditional(toks[1:]) || reduction(toks[1:])):
		v, err := e.value(toks[1:len(toks)-1], nil)
		if err != nil {
			return expressionValue{typ: TypeI}, err
		}
		return expressionValue{typ: TypeI, v: Lines(v.v.(*Table))}, nil
	case tok == "REF":
		return e.refOf(toks)
	case tok == "strlen(":
		v, err := e.value(toks[1:len(toks)-1], nil)
		if err != nil {
			return v, err
		}
		return expressionValue{typ: TypeI, v: StrlenOf(v.typ, v.v.(string))}, nil
	case tok == "line_index(":
		f, err := e.find(toks[1])
		switch {
		case err != nil:
			return expressionValue{typ: TypeI}, err
		case !f.ok:
			return expressionValue{typ: TypeI, v: int32(0)}, nil
		}
		return expressionValue{typ: TypeI, v: LineIndex(f.res)}, nil
	case strings.HasPrefix(tok, "`"):
		return expressionValue{typ: TypeString, v: cellFileValue(e.t, TypeString, "["+tok[1:len(tok)-1]+"]")}, nil
	case !literalToken(tok) && strings.Contains(tok, "[ "):
		f, err := e.find(tok)
		if err == nil && !f.ok {
			err = errItabLineNotFound
		}
		if err != nil {
			return expressionValue{typ: f.typ}, err
		}
		return f.value(), nil
	}
	if m := restOfField.FindStringSubmatch(toks[0]); m != nil {
		v, err := e.value(m[1:2], nil)
		if err == nil {
			off, _ := strconv.Atoi(m[2])
			v.typ, v.v = Substring(v.typ, v.v.(string), int32(off), 0, false)
		}
		return v, err
	}
	typ, v, _, err := e.single(toks)
	return expressionValue{typ: typ, v: v}, err
}

// restOfField is the subfield from an offset to the end.
var restOfField = regexp.MustCompile(`^([a-z][\w-]*)\+(\d+)$`)

// value is the value of the data object found.
func (f foundObject) value() expressionValue {
	v := expressionValue{typ: f.typ, v: f.ref.Value(), whole: f.whole}
	if f.len > 0 {
		v.typ, v.v = Substring(f.typ, v.v.(string), f.off, f.len, true)
	}
	return v
}

// valueOf is VALUE type( operand [OPTIONAL | DEFAULT operand] ).
func (e *expressionCell) valueOf(toks []string, to *Type) (expressionValue, error) {
	inner := toks[2 : len(toks)-1]
	n := extent(inner)
	typ := e.typeOfOperand(toks, to)
	rest := inner[n:]
	if len(rest) == 0 {
		v, err := e.value(inner, &typ)
		if err == nil {
			v.v, err = v.as(typ)
		}
		return expressionValue{typ: typ, v: v.v}, err
	}
	f, err := e.find(inner[0])
	if err != nil {
		return expressionValue{typ: typ}, err
	}
	var r any
	switch {
	case f.ok:
		r, err = f.value().as(typ)
	case rest[0] == "OPTIONAL":
		r = Initial(typ)
	case rest[0] == "DEFAULT":
		r, err = e.source(rest[1:], typ)
	default:
		e.t.Fatalf("constructor expression %q", toks)
	}
	return expressionValue{typ: typ, v: r}, err
}

// refOf is REF #( dobj ) and REF #( itab[ … ] [OPTIONAL | DEFAULT dref] ).
func (e *expressionCell) refOf(toks []string) (expressionValue, error) {
	inner := toks[2 : len(toks)-1]
	typ := e.typeOfOperand(toks, nil)
	if len(inner) == 1 {
		_, ref, err := e.place(inner[0])
		if err != nil {
			return expressionValue{typ: typ}, err
		}
		return expressionValue{typ: typ, v: ref}, nil
	}
	f, err := e.find(inner[0])
	switch {
	case err != nil:
		return expressionValue{typ: typ}, err
	case f.ok:
		return expressionValue{typ: typ, v: f.ref}, nil
	case inner[1] == "OPTIONAL":
		return expressionValue{typ: typ, v: DataRef{}}, nil
	}
	return e.value(inner[2:], nil)
}

// typeOfOperand is the static type of a single operand, with to as in value; nothing that can fail is evaluated.
func (e *expressionCell) typeOfOperand(toks []string, to *Type) Type {
	switch tok := toks[0]; {
	case (tok == "VALUE" || tok == "CONV" || tok == "EXACT" || conditional(toks) || reduction(toks)) && toks[1] != "#(":
		return e.typeOf(strings.TrimSuffix(toks[1], "("))
	case (tok == "VALUE" || tok == "CONV" || tok == "EXACT" || conditional(toks) || reduction(toks)) && to != nil:
		return *to
	case conditional(toks):
		return e.firstResult(toks)
	case reduction(toks):
		return e.reductionType(toks)
	case tok == "VALUE" && toks[2] == "BASE":
		return e.typeOfOperand(toks[3:], nil)
	case tok == "VALUE":
		return e.typeOfOperand(toks[2:], nil)
	case tok == "REF":
		return RefType(e.typeOfOperand(toks[2:], nil))
	case tok == "strlen(" || tok == "lines(" || tok == "line_index(":
		return TypeI
	case tok == "to_upper(" || tok == "to_lower(" || strings.HasPrefix(tok, "|"):
		return TypeString
	case !literalToken(tok) && strings.Contains(tok, "[ "):
		return e.typeOfExpression(tok)
	}
	if typ, ok := e.staticType(toks[0]); ok {
		return typ
	}
	v, err := e.value(toks[:extent(toks)], nil)
	if err != nil {
		e.t.Fatal(err)
	}
	return v.typ
}

// operandOf is an operand for the type to: a single one with its value, or two joined by an operator, calculated into to.
func (e *expressionCell) operandOf(toks []string, to *Type) (typ Type, v any, calculated bool, err error) {
	n := extent(toks)
	if n == len(toks) {
		x, err := e.value(toks, to)
		return x.typ, x.v, false, err
	}
	x, err := e.calculation(toks)
	if err != nil {
		return *to, nil, true, err
	}
	v, err = Calculate(x, *to)
	return *to, v, true, err
}

// calculation is an arithmetic expression.
func (e *expressionCell) calculation(toks []string) (Expr, error) {
	p := &keyParser{c: e.refCell, toks: toks}
	typ, v, x := p.sum()
	if p.err != nil {
		return nil, p.err
	}
	return operandExpr(typ, v, x), nil
}

// source is the value a right-hand side gives a target of type to; with an error the value it leaves, nil for none.
func (e *expressionCell) source(toks []string, to Type) (any, error) {
	if n := extent(toks); n < len(toks) {
		if toks[n] == "&&" {
			typ, v, err := e.keyOperand(toks)
			if err != nil {
				return nil, err
			}
			return expressionValue{typ: typ, v: v}.as(to)
		}
		if op := toks[n]; strings.HasPrefix(op, "BIT-") {
			l, err := e.value(toks[:n], nil)
			if err != nil {
				return nil, err
			}
			r, err := e.value(toks[n+1:], nil)
			if err != nil {
				return nil, err
			}
			a, b := l.v.(string), r.v.(string)
			size := BitLength(a, b)
			a, b = BitPad(a, size), BitPad(b, size)
			v := BitAnd(a, b)
			if op == "BIT-OR" {
				v = BitOr(a, b)
			}
			return expressionValue{typ: TypeX(size), v: v}.as(to)
		}
		_, v, _, err := e.operandOf(toks, &to)
		return v, err
	}
	v, err := e.value(toks, &to)
	if err != nil {
		return v.v, err
	}
	return v.as(to)
}

// statement does a statement the runner of reference.tsv does not: moves, IF, and ASSIGN of a table expression.
func (e *expressionCell) statement(n loopNode) (done bool, f flow, err error) {
	if e.conditionals {
		if done, f, err := e.conditionalStatement(&n); done {
			return true, f, err
		}
	}
	toks := n.toks
	switch {
	case e.constructors && slices.Contains(constructorOperands, toks[0]) && slices.ContainsFunc(toks, constructorWord):
		var tables []*Table
		if n.toks, tables, err = e.operands(toks); err != nil {
			return true, flowNext, err
		}
		f, err = e.refCell.statement(n)
		for _, tab := range tables {
			// the value is gone behind the statement, and with it what a field symbol of a LOOP points at
			tab.removeAll()
		}
		return true, f, err
	case toks[0] == "IF":
		ok, err := e.condition(toks[1:])
		if err != nil || !ok {
			return true, flowNext, err
		}
		f, err = e.run(n.body)
		return true, f, err
	case toks[0] == "ASSIGN" && strings.Contains(toks[1], "[ "):
		return true, flowNext, e.assignExpression(toks)
	case len(toks) > 2 && (toks[1] == "=" || toks[1] == "+=" || toks[1] == "/="):
		return true, flowNext, e.moveExpression(toks)
	}
	return false, flowNext, nil
}

// assignExpression is ASSIGN itab[ … ] TO <fs> [ELSE UNASSIGN].
func (e *expressionCell) assignExpression(toks []string) error {
	fs := e.fsTarget(toks[3], e.typeOfExpression(toks[1]))
	f, err := e.find(toks[1])
	if err != nil {
		return err
	}
	e.subrc, e.tabix = f.res.Subrc, f.res.Tabix
	switch {
	case f.ok:
		fs.ref = f.ref
	case len(toks) > 4:
		fs.ref = DataRef{}
	}
	return nil
}

var expressionInline = regexp.MustCompile(`^(?:DATA|FINAL)\((\w+)\)$`)

// moveExpression is target = source and target += source. A table expression as the target is found, and its place
// checked to be writable, before the source is evaluated.
func (e *expressionCell) moveExpression(toks []string) error {
	src := toks[2:]
	if len(src) > 2 && src[1] == "=" {
		// a = b = source
		if err := e.moveExpression(src); err != nil {
			return err
		}
		src = src[:1]
	}
	if m := expressionInline.FindStringSubmatch(toks[0]); m != nil {
		typ := e.typeOfSource(src)
		target := e.declare(m[1], typ, Initial(typ), false)
		if conditional(src) {
			return e.assign(foundObject{typ: typ, ref: RefToVariable(target.place, false)}, src, m[1])
		}
		v, err := e.source(src, typ)
		if v != nil {
			*target.place = v
		}
		return err
	}
	var target foundObject
	var err error
	if strings.Contains(toks[0], "[ ") {
		if target, err = e.find(toks[0]); err != nil {
			return err
		}
		if !target.ok {
			return errItabLineNotFound
		}
		if err := target.ref.Writable(); err != nil && !conditional(src) && !reduction(src) {
			return err
		}
	} else {
		name := toks[0]
		if m := subfieldSuffix.FindStringSubmatch(name); m != nil {
			off, _ := strconv.Atoi("0" + m[2])
			n, _ := strconv.Atoi(m[3])
			name, target.off, target.len = m[1], int32(off), int32(n)
		}
		if target.typ, target.ref, err = e.place(name); err != nil {
			return err
		}
	}
	if toks[1] == "+=" || toks[1] == "&&=" {
		src = append([]string{toks[0], strings.TrimSuffix(toks[1], "=")}, src...)
		toks = []string{toks[0], "="}
	}
	if op := functionOps[strings.TrimSuffix(toks[1], "=")]; op != 0 {
		// # is the type of the target
		v, err := e.value(src, &target.typ)
		if err != nil {
			return err
		}
		r, err := Calculate(Binary(op, Operand(target.typ, target.ref.Value()), Operand(v.typ, v.v)), target.typ)
		if err != nil {
			return err
		}
		return target.ref.Store(r)
	}
	return e.assign(target, src, toks[0])
}

// assign is target = src; name is the target as the code names it.
func (e *expressionCell) assign(target foundObject, src []string, name string) error {
	typ := target.typ
	if e.conditionals && len(src) == 1 && src[0] == name {
		// the target itself: no assignment
		return nil
	}
	if target.len == 0 && e.inPlace(src, typ, wholeObject(name)) {
		chosen, err := e.branch(src)
		switch {
		case err != nil:
			return err
		case chosen != nil:
			return e.assign(target, chosen, name)
		case typ.Kind != KindTable:
			return target.ref.Store(Initial(typ))
		}
		if err := target.ref.Writable(); err != nil {
			return err
		}
		return ClearTable(target.ref.Value().(*Table))
	}
	if target.len == 0 && reduction(src) && extent(src) == len(src) {
		return e.assignReduced(target.ref, typ, src, wholeObject(name))
	}
	if target.len == 0 && constructs(src) && extent(src) == len(src) {
		return e.assignConstructed(target.ref, typ, src, name, wholeObject(name))
	}
	if target.len > 0 {
		typ = target.value().typ
	}
	v, err := e.source(src, typ)
	if v == nil {
		return err
	}
	if target.len > 0 {
		old := target.ref.Value().(string)
		// two bytes a code unit
		v = old[:2*target.off] + v.(string) + old[2*(target.off+target.len):]
	}
	if typ.Kind == KindTable && err == nil {
		return MoveTable(target.ref.Value().(*Table), v.(*Table))
	}
	if serr := target.ref.Store(v); serr != nil {
		return serr
	}
	return err
}

// condition is a logical expression: one predicate or comparison, or two joined by AND or OR, the second evaluated only
// where the first does not decide.
func (e *expressionCell) condition(toks []string) (bool, error) {
	for _, op := range []string{"AND", "OR"} {
		if at := slices.Index(toks, op); at >= 0 {
			l, err := e.condition(toks[:at])
			if err != nil || l == (op == "OR") {
				return l, err
			}
			return e.condition(toks[at+1:])
		}
	}
	if toks[0] == "line_exists(" {
		f, err := e.find(toks[1])
		return f.ok, err
	}
	if toks[1] == "IS" {
		return e.holds(toks)
	}
	at := extent(toks)
	l, err := e.value(toks[:at], nil)
	if err != nil {
		return false, err
	}
	if toks[at] == "IS" {
		return IsInitial(l.typ, l.v), nil
	}
	r, err := e.value(toks[at+1:], nil)
	if err != nil {
		return false, err
	}
	n, err := Compare(l.typ, l.v, r.typ, r.v)
	return map[string]bool{"=": n == 0, ">": n > 0, "<": n < 0}[toks[at]], err
}
