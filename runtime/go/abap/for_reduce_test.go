package abap

import (
	"slices"
	"strings"
)

// The cells of the iterations FOR of VALUE and of REDUCE, from testdata/for_reduce.tsv (its header explains the format),
// run on the generic path (docs/spec/constructors.md) by the runner of reference.tsv (TestReferenceTable). Iterations
// nest: iterate runs what stands behind the FORs, the rows of VALUE or the NEXT of REDUCE, once for each pass. The
// variables of FOR and INIT are, as the helper fields of LET, variables of the cell that its result does not show.

// declaring reports whether tok starts a declaration of variables inside an expression.
func declaring(tok string) bool { return tok == "LET" || tok == "FOR" || tok == "INIT" }

// opens and closes report whether tok opens or closes a parenthesis or a bracket; ]-a[ does neither.
func opens(tok string) bool {
	return !literalToken(tok) && !strings.HasPrefix(tok, "]") && (strings.HasSuffix(tok, "(") || strings.HasSuffix(tok, "["))
}

func closes(tok string) bool {
	return tok == ")" || strings.HasPrefix(tok, "]") && !strings.HasSuffix(tok, "[")
}

// enclosed is the tokens flat from i up to the end of the parenthesis or bracket around them.
func enclosed(flat []string, i int) []string {
	depth, end := 0, i
	for ; end < len(flat); end++ {
		if opens(flat[end]) {
			depth++
		} else if closes(flat[end]) {
			if depth--; depth < 0 {
				break
			}
		}
	}
	return foldExpressions(flat[i:end])
}

// declareIteration declares the variables of the FOR or INIT flat[i] of a statement.
func (e *expressionCell) declareIteration(flat []string, i int) {
	toks := enclosed(flat, i)
	if flat[i] == "FOR" {
		e.parseFor(toks)
		return
	}
	// the parenthesis INIT stands in: REDUCE type(
	open := i - 1
	for depth := 0; ; open-- {
		if closes(flat[open]) {
			depth++
		} else if opens(flat[open]) {
			if depth--; depth < 0 {
				break
			}
		}
	}
	var to *Type
	if flat[open] != "#(" {
		typ := e.typeOf(strings.TrimSuffix(flat[open], "("))
		to = &typ
	} else if open == 3 && flat[1] == "=" {
		if typ, ok := e.staticType(flat[0]); ok {
			to = &typ
		}
	}
	for _, v := range initVariables(toks) {
		if to == nil && len(v.rhs) > 1 && v.rhs[1] == "#(" && v.rhs[0] == "VALUE" {
			// declared where the type of the position is known
			return
		}
		e.declareInit(v, to)
		to = nil
	}
}

// iteration is one FOR: the names of its variables, its operands and what stands behind it, its LET included.
type iteration struct {
	name  string // the work area, the field symbol or the variable of the condition
	index string // behind INDEX INTO
	rest  []string

	// FOR name = start [THEN then] UNTIL|WHILE cond
	start, then, cond []string
	while             bool

	// FOR name IN in, or IN GROUP member
	in      []string
	member  string
	using   string
	bounds  map[string][]string // FROM, TO, STEP
	where   []string            // without its parentheses
	row     Type
	grouped bool
	// FOR GROUPS group OF name IN … GROUP BY key
	group   string
	key     []string
	keyType Type
	spec    GroupSpec
}

// parseFor reads the FOR toks starts with and declares its variables.
func (e *expressionCell) parseFor(toks []string) iteration {
	toks = toks[1:]
	var it iteration
	if toks[0] == "GROUPS" && toks[1] != "=" && toks[1] != "IN" {
		it.grouped = true
		if toks = toks[1:]; toks[0] != "OF" {
			it.group, toks = strings.ToLower(toks[0]), toks[1:]
		}
		toks = toks[1:]
	}
	it.name = strings.ToLower(toks[0])
	if toks[1] == "=" {
		toks = toks[2:]
		n := operandExtent(toks)
		it.start, toks = toks[:n], toks[n:]
		if toks[0] == "THEN" {
			n = 1 + operandExtent(toks[1:])
			it.then, toks = toks[1:n], toks[n:]
		}
		it.while = toks[0] == "WHILE"
		n = 1 + logicalExtent(toks[1:])
		it.cond, it.rest = toks[1:n], toks[n:]
		e.declareHelper(helper{it.name, it.start})
		return it
	}
	toks = toks[2:]
	if toks[0] == "GROUP" {
		it.member, toks = strings.ToLower(toks[1]), toks[2:]
		var ok bool
		if it.row, ok = e.groupRows[it.member]; !ok {
			it.row = e.groupOf[it.member].row
		}
	} else {
		n := extent(toks)
		it.in, toks = toks[:n], toks[n:]
		it.row = e.typeOfOperand(it.in, nil).Table.Row
	}
	e.declareTyped(it.name, it.row)
	it.bounds = map[string][]string{}
	for len(toks) > 0 {
		n := 0
		switch toks[0] {
		case "INDEX":
			it.index, n = strings.ToLower(toks[2]), 3
			e.declareTyped(it.index, TypeI)
		case "USING":
			it.using, n = toks[2], 3
		case "FROM", "TO", "STEP":
			n = 1 + operandExtent(toks[1:])
			it.bounds[toks[0]] = toks[1:n]
		case "WHERE":
			n = parenEnd(toks, 1) + 1
			it.where = toks[2 : n-1]
		}
		if n == 0 {
			break
		}
		toks = toks[n:]
	}
	if !it.grouped {
		it.rest = toks
		return it
	}
	toks = toks[2:] // GROUP BY
	n := 0
	if structuredKey(toks) {
		n = parenEnd(toks, 0) + 1
	} else {
		n = operandExtent(toks)
	}
	it.key, toks = toks[:n], toks[n:]
options:
	for len(toks) > 0 {
		switch toks[0] {
		case "ASCENDING":
			it.spec.Order = 1
		case "DESCENDING":
			it.spec.Order = -1
		case "AS", "WITHOUT":
			it.spec.WithoutMembers = it.spec.WithoutMembers || toks[0] == "WITHOUT"
			toks = toks[1:]
		default:
			break options
		}
		toks = toks[1:]
	}
	it.rest = toks
	// the type of the key is known without a row: it is evaluated for an initial one
	restore := e.keep(rowBinding{"ASSIGNING", it.name})
	e.give(it.name, &Row{Value: Initial(it.row), table: NewTable(Type{Kind: KindTable, Table: &TableType{Row: it.row}})})
	it.keyType, it.spec.Size, it.spec.Index = e.groupKeyType(it.key)
	it.spec.Key = it.keyType
	restore()
	if e.groupRows == nil {
		e.groupRows = map[string]Type{}
	}
	if it.group != "" {
		e.declareTyped(it.group, it.keyType)
		e.groupRows[it.group] = it.row
	} else {
		e.groupRows[it.name] = it.row
	}
	return it
}

// declareTyped declares a variable or a field symbol of an expression.
func (e *expressionCell) declareTyped(name string, typ Type) {
	if e.vars[name] != nil || e.fs[name] != nil {
		return
	}
	if strings.HasPrefix(name, "<") {
		e.fs[name] = &refFS{typ: typ}
		return
	}
	v := &refVar{typ: typ, place: new(any)}
	*v.place = Initial(typ)
	e.vars[name] = v
}

// logicalExtent is the number of tokens of the logical expression toks starts with.
func logicalExtent(toks []string) int {
	n := 0
	for {
		for toks[n] == "NOT" {
			n++
		}
		end := n + operandExtent(toks[n:])
		if end < len(toks) {
			switch op := toks[end]; {
			case op == "IS":
				if end++; toks[end] == "NOT" {
					end++
				}
				end++
			case op == "BETWEEN":
				end += 1 + operandExtent(toks[end+1:])
				end += 1 + operandExtent(toks[end+1:])
			case op == "IN":
				end += 1 + operandExtent(toks[end+1:])
			case op == "NOT" && toks[end+1] == "IN":
				end += 2 + operandExtent(toks[end+2:])
			case comparisonOperator(op):
				end += 1 + operandExtent(toks[end+1:])
			}
		}
		if n = end; n >= len(toks) || toks[n] != "AND" && toks[n] != "OR" {
			return n
		}
		n++
	}
}

func comparisonOperator(tok string) bool {
	return textOperators[tok] != 0 || slices.Contains([]string{"=", "<>", "<", ">", "<=", ">="}, tok)
}

// iterate runs body with the tokens behind the FORs toks starts with, once for each pass.
func (e *expressionCell) iterate(toks []string, body func([]string) error) error {
	if len(toks) == 0 || toks[0] != "FOR" {
		return body(toks)
	}
	it := e.parseFor(toks)
	pass := func() error {
		rest, err := e.let(it.rest)
		if err != nil {
			return err
		}
		return e.iterate(rest, body)
	}
	switch {
	case it.start != nil:
		return e.iterateWhile(it, pass)
	case it.grouped:
		return e.iterateGroups(it, pass)
	}
	rows, next, end, err := e.rowsOf(it)
	if err != nil {
		return err
	}
	defer end()
	at := int32(0)
	for {
		ok, err := next()
		if err != nil {
			return err
		}
		if !ok {
			if at > 0 {
				e.setIndex(it, behind(rows, at))
			}
			return nil
		}
		at = rows.Tabix()
		e.give(it.name, rows.CurrentRow())
		e.setIndex(it, at)
		if err := pass(); err != nil {
			return err
		}
	}
}

// behind is what INDEX INTO holds behind the last pass, whose row had the index at: the position the loop ended at, past
// its last row.
func behind(rows RowSource, at int32) int32 {
	l, ok := rows.(*iterationLoop)
	if !ok {
		return at + 1
	}
	first, last := int32(1), int32(len(l.table.rows))
	if l.step > 0 && l.hasTo {
		last = min(last, l.to)
	} else if l.hasTo {
		first = max(first, l.to)
	}
	for at >= first && at <= last {
		at += l.step
	}
	return at
}

// iterationLoop is the loop of a FOR over a table, with its TO and STEP.
type iterationLoop struct {
	*Loop
	to, step int32
	hasTo    bool
}

// iterateWhile is FOR name = start [THEN then] UNTIL|WHILE cond.
func (e *expressionCell) iterateWhile(it iteration, pass func() error) error {
	v := e.vars[it.name]
	x, err := e.source(it.start, v.typ)
	if err != nil {
		return err
	}
	*v.place = x
	for {
		if it.while {
			if ok, err := e.logical(it.cond); !ok || err != nil {
				return err
			}
		}
		if err := pass(); err != nil {
			return err
		}
		if it.then != nil {
			err = e.assign(foundObject{typ: v.typ, ref: RefToVariable(v.place, false)}, it.then, it.name)
		} else if x, err = Calculate(Binary(OpAdd, Operand(v.typ, *v.place), Operand(TypeI, int32(1))), v.typ); err == nil {
			*v.place = x
		}
		if err != nil {
			return err
		}
		if !it.while {
			if ok, err := e.logical(it.cond); ok || err != nil {
				return err
			}
		}
	}
}

// rowsOf starts the loop of it over a table or the members of a group; end ends it.
func (e *expressionCell) rowsOf(it iteration) (rows RowSource, next func() (bool, error), end func(), err error) {
	var tab *Table
	if it.member != "" {
		tab = e.groupOf[it.member].table
	} else {
		v, err := e.value(it.in, nil)
		if err != nil {
			return nil, nil, nil, err
		}
		tab = v.v.(*Table)
		if err := TableAccess(tab); err != nil {
			return nil, nil, nil, err
		}
	}
	var spec LoopSpec
	var to int32
	_, hasTo := it.bounds["TO"]
	for _, word := range []string{"FROM", "TO", "STEP"} {
		toks, ok := it.bounds[word]
		if !ok {
			continue
		}
		v, err := e.source(toks, TypeI)
		if err != nil {
			return nil, nil, nil, err
		}
		switch n := v.(int32); word {
		case "FROM":
			spec.From, spec.HasFrom = n, true
		case "TO":
			to = n
		case "STEP":
			spec.Step, spec.HasStep = n, true
		}
	}
	if it.where != nil {
		toks, err := e.whereOperands(it.where)
		if err != nil {
			return nil, nil, nil, err
		}
		ch := &changeCell{t: e.t, tab: tab, row: it.row, toks: toks, vars: e.hiddenVars(), all: e.vars}
		if spec.Where, err = ch.condition(); err != nil {
			return nil, nil, nil, err
		}
	}
	if it.member != "" {
		m := e.groupOf[it.member].group.Members(spec.Where)
		return m, m.Next, func() {}, nil
	}
	key := 0
	if it.using != "" {
		key = keyNumber(e.t, tab, it.using, e.current(tab))
	}
	l, err := TableLoopBy(tab, key, spec)
	if err != nil {
		return nil, nil, nil, err
	}
	l.HoldsRow = strings.HasPrefix(it.name, "<")
	step := int32(1)
	if spec.HasStep {
		step = spec.Step
	}
	return &iterationLoop{l, to, step, hasTo}, func() (bool, error) { return l.Next(to, hasTo) }, l.End, nil
}

// whereOperands is the condition toks of WHERE with the operands behind its operators evaluated into hidden variables.
func (e *expressionCell) whereOperands(toks []string) ([]string, error) {
	var out []string
	between := false
	for i := 0; i < len(toks); i++ {
		tok := toks[i]
		out = append(out, tok)
		if !comparisonOperator(tok) && tok != "BETWEEN" && !(tok == "AND" && between) {
			continue
		}
		between = tok == "BETWEEN"
		n := operandExtent(toks[i+1:])
		v, x, err := e.side(toks[i+1 : i+1+n])
		if err == nil && x != nil {
			v.typ, v.v, err = CalculateInline(x)
		}
		if err != nil {
			return nil, err
		}
		out = append(out, e.hide(v.typ, copyValue(v.v)))
		i += n
	}
	return out, nil
}

// hide declares a hidden variable with the value v and gives its name.
func (e *expressionCell) hide(typ Type, v any) string {
	e.hidden++
	name := hiddenName + strings.Repeat("i", e.hidden)
	e.declareTyped(name, typ)
	*e.vars[name].place = v
	return name
}

// give gives the work area or field symbol name the row r; nil initialises it.
func (e *expressionCell) give(name string, r *Row) {
	if fs := e.fs[name]; fs != nil {
		if fs.ref = (DataRef{}); r != nil {
			fs.ref = RefToRow(r)
		}
		return
	}
	v := e.vars[name]
	if r == nil {
		*v.place = moveValue(*v.place, Initial(v.typ))
		return
	}
	*v.place = moveValue(*v.place, copyValue(r.Value))
}

func (e *expressionCell) setIndex(it iteration, n int32) {
	if it.index != "" {
		*e.vars[it.index].place = n
	}
}

// iterateGroups is FOR GROUPS: every row is read for its key first, then come the groups.
func (e *expressionCell) iterateGroups(it iteration, pass func() error) error {
	rows, next, end, err := e.rowsOf(it)
	if err != nil {
		return err
	}
	defer end()
	var tab *Table
	if l, ok := rows.(*iterationLoop); ok {
		rows, tab = l.Loop, l.table
	} else {
		tab = e.groupOf[it.member].table
	}
	g := GroupRows(rows, it.spec)
	for {
		ok, err := next()
		if err != nil {
			return err
		}
		if !ok {
			break
		}
		e.give(it.name, rows.CurrentRow())
		e.setIndex(it, rows.Tabix())
		_, v, err := e.groupKey(it.key)
		if err != nil {
			return err
		}
		g.Add(v)
	}
	name := it.group
	if name == "" {
		name = it.name
	} else {
		e.give(it.name, nil)
	}
	if e.groupOf == nil {
		e.groupOf, e.bound = map[string]boundGroup{}, map[string]error{}
	}
	outer, nested := e.groupOf[name]
	defer func() {
		if delete(e.groupOf, name); nested {
			e.groupOf[name] = outer
		}
	}()
	groups := g.Groups()
	for i, x := range groups {
		e.groupOf[name] = boundGroup{x, it.row, tab}
		switch fs := e.fs[name]; {
		case it.group == "":
			e.give(name, x.CurrentRow())
			e.setIndex(it, x.Tabix())
		case fs != nil:
			fs.ref = x.KeyRef()
			e.setIndex(it, int32(i+1))
		default:
			v := e.vars[name]
			k, err := GroupKeyInto(it.keyType, x.Key(), v.typ)
			if err != nil {
				return err
			}
			*v.place = moveValue(*v.place, copyValue(k))
			e.setIndex(it, int32(i+1))
		}
		if err := pass(); err != nil {
			return err
		}
	}
	if len(groups) > 0 && !it.spec.WithoutMembers {
		e.subrc = 0
	}
	return nil
}

// reduction reports whether the operand toks is REDUCE type( … ).
func reduction(toks []string) bool { return toks[0] == "REDUCE" }

// initVariable is one variable of INIT: name = rhs, or name TYPE typ.
type initVariable struct {
	name string
	rhs  []string
	typ  string
}

// initVariables is the variables of INIT, the first of toks, up to the first FOR.
func initVariables(toks []string) []initVariable {
	var vars []initVariable
	for toks = toks[1:depthIndex(toks, "FOR")]; len(toks) > 0; {
		v := initVariable{name: strings.ToLower(toks[0])}
		n := 3
		if toks[1] == "TYPE" {
			v.typ = toks[2]
		} else {
			n = 2 + operandExtent(toks[2:])
			v.rhs = toks[2:n]
		}
		vars, toks = append(vars, v), toks[n:]
	}
	return vars
}

// initType is the static type of a variable of INIT; # in its operand is to, the type of the REDUCE.
func (e *expressionCell) initType(v initVariable, to *Type) Type {
	if v.typ == "" {
		if to != nil && extent(v.rhs) == len(v.rhs) && len(v.rhs) > 1 && v.rhs[1] == "#(" && !conditional(v.rhs) && v.rhs[0] != "REF" {
			return *to
		}
		return e.typeOfSource(v.rhs)
	}
	if full := map[string]string{"c": "c1", "n": "n1", "x": "x1", "p": "p8.0"}[v.typ]; full != "" {
		return e.typeOf(full)
	}
	name, path, deep := strings.Cut(v.typ, "-")
	typ := e.typeOf(name)
	if deep {
		typ, _ = keyPart(typ, Initial(typ), KeyPaths(typ, path)[0])
	}
	return typ
}

func (e *expressionCell) declareInit(v initVariable, to *Type) {
	if e.vars[v.name] == nil && e.fs[v.name] == nil {
		e.declareTyped(v.name, e.initType(v, to))
	}
}

// reductionType is the type # stands for without one of its position: that of the first variable of INIT.
func (e *expressionCell) reductionType(toks []string) Type {
	_, inner := helpers(toks[2 : len(toks)-1])
	return e.initType(initVariables(inner)[0], nil)
}

// reduced is the first variable of INIT behind the passes of REDUCE type( … ), and the type of the operand.
func (e *expressionCell) reduced(toks []string, to *Type) (Type, expressionValue, error) {
	typ := e.typeOfOperand(toks, to)
	var none expressionValue
	inner, err := e.let(toks[2 : len(toks)-1])
	if err != nil {
		return typ, none, err
	}
	vars := initVariables(inner)
	for i, v := range vars {
		var hash *Type
		if i == 0 {
			hash = &typ
		}
		e.declareInit(v, hash)
		if fs := e.fs[v.name]; fs != nil {
			if fs.ref = (DataRef{}); v.typ == "" {
				if _, fs.ref, err = e.place(v.rhs[0]); err != nil {
					return typ, none, err
				}
			}
			continue
		}
		x := e.vars[v.name]
		if v.typ != "" {
			*x.place = Initial(x.typ)
			continue
		}
		if *x.place, err = e.source(v.rhs, x.typ); err != nil {
			*x.place = Initial(x.typ)
			return typ, none, err
		}
	}
	if err := e.iterate(inner[depthIndex(inner, "FOR"):], func(next []string) error { return e.next(next[1:]) }); err != nil {
		return typ, none, err
	}
	rt, ref, err := e.place(vars[0].name)
	if err != nil {
		return typ, none, err
	}
	return typ, expressionValue{typ: rt, v: ref.Value()}, nil
}

// next is the assignments behind NEXT.
func (e *expressionCell) next(toks []string) error {
	for len(toks) > 0 {
		n := 2 + operandExtent(toks[2:])
		stmt := toks[:n]
		toks = toks[n:]
		if fs := e.fs[stmt[0]]; fs != nil && stmt[1] == "=" {
			// a field symbol points at another data object
			_, ref, err := e.place(stmt[2])
			if err != nil {
				return err
			}
			fs.ref = ref
			continue
		}
		if err := e.moveExpression(stmt); err != nil {
			return err
		}
	}
	return nil
}

// reducedValue is the value of REDUCE type( … ) as an operand; an error of the conversion to a type named leaves none.
func (e *expressionCell) reducedValue(toks []string, to *Type) (expressionValue, error) {
	typ, v, err := e.reduced(toks, to)
	if err != nil {
		return expressionValue{typ: typ}, err
	}
	x, err := v.as(typ)
	if err != nil && toks[1] != "#(" {
		x = nil
	}
	return expressionValue{typ: typ, v: x}, err
}

// assignReduced is target = REDUCE type( … ): the first variable is moved to the target r of type t behind the passes,
// for a type other than that of the target by way of a value of it.
func (e *expressionCell) assignReduced(r DataRef, t Type, src []string, whole bool) error {
	typ, v, err := e.reduced(src, &t)
	if err != nil {
		return err
	}
	if src[1] != "#(" && !(whole && sameType(typ, t)) {
		x, err := v.as(typ)
		if err != nil {
			return err
		}
		v = expressionValue{typ: typ, v: x}
	}
	return e.storeAs(r, t, v)
}
