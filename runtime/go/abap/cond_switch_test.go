package abap

import (
	"slices"
	"strings"
)

// The cells of the conditional operators COND and SWITCH and of LET, from testdata/cond_switch.tsv (its header explains
// the format), run on the generic path (docs/spec/constructors.md) by the runner of reference.tsv (TestReferenceTable).
// An assignment of COND #( … ) is the assignment of the operand it chooses (assign in itab_expression_test.go); anywhere
// else the operand is a value of its own (conditionalValue). The helper fields of LET are variables of the cell that its
// result does not show.

// conditional reports whether the operand toks is COND type( … ) or SWITCH type( … ).
func conditional(toks []string) bool { return toks[0] == "COND" || toks[0] == "SWITCH" }

// depthIndex is the index of the first of words in toks outside every parenthesis, -1 for none.
func depthIndex(toks []string, words ...string) int {
	depth := 0
	for i, tok := range toks {
		switch {
		case literalToken(tok) || strings.Contains(tok, "[ "):
		case depth == 0 && slices.Contains(words, tok):
			return i
		case strings.HasSuffix(tok, "("):
			depth++
		case tok == ")":
			depth--
		}
	}
	return -1
}

// splitDepth is toks split at each word outside every parenthesis.
func splitDepth(toks []string, word string) [][]string {
	var parts [][]string
	for {
		at := depthIndex(toks, word)
		if at < 0 {
			return append(parts, toks)
		}
		parts, toks = append(parts, toks[:at]), toks[at+1:]
	}
}

// helper is one h = rhs of LET.
type helper struct {
	name string
	rhs  []string
}

// helpers is the helpers of the LET toks may start with, and the tokens behind its IN.
func helpers(toks []string) ([]helper, []string) {
	if len(toks) == 0 || toks[0] != "LET" {
		return nil, toks
	}
	in := depthIndex(toks, "IN")
	var hs []helper
	for list := toks[1:in]; len(list) > 0; {
		end := len(list)
		if next := depthIndex(list[2:], "="); next >= 0 {
			end = 2 + next - 1
		}
		hs = append(hs, helper{strings.ToLower(list[0]), list[2:end]})
		list = list[end:]
	}
	return hs, toks[in+1:]
}

// declareHelpers declares the helpers of every LET, and the variables of every FOR and INIT, in the statement toks, in the
// order of the code: a name has the type of its first declaration.
func (e *expressionCell) declareHelpers(toks []string) {
	flat := readTokens.FindAllString(strings.Join(toks, " "), -1)
	for i, tok := range flat {
		if tok == "FOR" || tok == "INIT" {
			e.declareIteration(flat, i)
			continue
		}
		if tok != "LET" {
			continue
		}
		depth, end := 0, i
		for ; flat[end] != "IN" || depth > 0; end++ {
			switch tok := flat[end]; {
			case literalToken(tok):
			case strings.HasSuffix(tok, "(") || strings.HasSuffix(tok, "["):
				if !strings.HasPrefix(tok, "]") {
					depth++
				}
			case strings.HasPrefix(tok, "]") || tok == ")":
				depth--
			}
		}
		hs, _ := helpers(foldExpressions(flat[i : end+1]))
		for _, h := range hs {
			e.declareHelper(h)
		}
	}
}

func (e *expressionCell) declareHelper(h helper) {
	if e.vars[h.name] != nil || e.fs[h.name] != nil {
		return
	}
	typ := e.typeOfSource(h.rhs)
	if strings.HasPrefix(h.name, "<") {
		e.fs[h.name] = &refFS{typ: typ}
		return
	}
	v := &refVar{typ: typ, place: new(any)}
	*v.place = Initial(typ)
	e.vars[h.name] = v
}

// let evaluates the LET toks may start with and returns the tokens behind it.
func (e *expressionCell) let(toks []string) ([]string, error) {
	hs, rest := helpers(toks)
	for _, h := range hs {
		e.declareHelper(h)
		if fs := e.fs[h.name]; fs != nil {
			_, ref, err := e.dataObject(h.rhs[0])
			if err != nil {
				return nil, err
			}
			fs.ref = ref
			continue
		}
		v := e.vars[h.name]
		x, err := e.source(h.rhs, v.typ)
		if err != nil {
			return nil, err
		}
		*v.place = x
	}
	return rest, nil
}

// branch evaluates the helpers and the conditions of COND type( … ) or SWITCH type( … ) and returns the operand of the
// result they choose, nil for none.
func (e *expressionCell) branch(toks []string) ([]string, error) {
	inner, err := e.let(toks[2 : len(toks)-1])
	if err != nil {
		return nil, err
	}
	var operand expressionValue
	if toks[0] == "SWITCH" {
		at := depthIndex(inner, "WHEN")
		if operand, err = e.caseOperand(inner[:at]); err != nil {
			return nil, err
		}
		inner = inner[at:]
	}
	for len(inner) > 0 {
		if inner[0] == "ELSE" {
			return e.chosen(inner[1:])
		}
		then := depthIndex(inner, "THEN")
		end := len(inner)
		if n := depthIndex(inner[then+1:], "WHEN", "ELSE"); n >= 0 {
			end = then + 1 + n
		}
		var ok bool
		if toks[0] == "COND" {
			ok, err = e.logical(inner[1:then])
		} else {
			ok, err = e.oneOf(operand, inner[1:then])
		}
		switch {
		case err != nil:
			return nil, err
		case ok:
			return e.chosen(inner[then+1 : end])
		}
		inner = inner[end:]
	}
	return nil, nil
}

// chosen is the operand toks behind THEN or ELSE, its LET evaluated; THROW raises its exception.
func (e *expressionCell) chosen(toks []string) ([]string, error) {
	toks, err := e.let(toks)
	if err != nil || toks[0] != "THROW" {
		return toks, err
	}
	switch toks[1] {
	case "SHORTDUMP":
		return nil, &RuntimeError{Name: "RAISE_SHORTDUMP"}
	case "RESUMABLE":
		toks = toks[1:]
	}
	return nil, &Exception{Class: strings.ToUpper(strings.TrimSuffix(toks[1], "("))}
}

// caseOperand is the operand of SWITCH or CASE.
func (e *expressionCell) caseOperand(toks []string) (expressionValue, error) {
	v, x, err := e.side(toks)
	if err != nil || x == nil {
		return v, err
	}
	typ, r, err := CaseValue(x)
	return expressionValue{typ: typ, v: r}, err
}

// oneOf reports whether v equals one of the constants c1 OR c2 ….
func (e *expressionCell) oneOf(v expressionValue, toks []string) (bool, error) {
	for _, constant := range splitDepth(toks, "OR") {
		c, err := e.value(constant, nil)
		if err != nil {
			return false, err
		}
		n, err := Compare(v.typ, v.v, c.typ, c.v)
		if err != nil || n == 0 {
			return err == nil, comparisonError(err)
		}
	}
	return false, nil
}

// comparisonError is the runtime error an operand that is no number ends the program with in a comparison.
func comparisonError(err error) error {
	if exc, ok := err.(*Exception); ok && exc.Class == CxConversionNoNumber {
		return &RuntimeError{Name: "CONVT_NO_NUMBER"}
	}
	return err
}

// conditionalValue is the value of COND type( … ) or SWITCH type( … ) in a data object of its own.
func (e *expressionCell) conditionalValue(toks []string, to *Type) (expressionValue, error) {
	typ := e.typeOfOperand(toks, to)
	src, err := e.branch(toks)
	switch {
	case err != nil:
		return expressionValue{typ: typ}, err
	case src == nil:
		return expressionValue{typ: typ, v: Initial(typ)}, nil
	}
	v, err := e.source(src, typ)
	if err != nil {
		v = nil
	}
	return expressionValue{typ: typ, v: v}, err
}

// inPlace reports whether the operand src of a target of type t is a COND or SWITCH that does what its chosen operand
// does in its place: # or, for a whole data object, its own type.
func (e *expressionCell) inPlace(src []string, t Type, whole bool) bool {
	return conditional(src) && extent(src) == len(src) &&
		(src[1] == "#(" || whole && sameType(e.typeOfOperand(src, nil), t))
}

// firstResult is the static type of the first operand behind THEN.
func (e *expressionCell) firstResult(toks []string) Type {
	inner := toks[2 : len(toks)-1]
	inner = inner[depthIndex(inner, "THEN")+1:]
	if end := depthIndex(inner, "WHEN", "ELSE"); end >= 0 {
		inner = inner[:end]
	}
	_, inner = helpers(inner)
	return e.typeOfSource(inner)
}

// typeOfSource is the static type of an operand position, the type DATA( ) takes from it.
func (e *expressionCell) typeOfSource(toks []string) Type {
	n := extent(toks)
	switch {
	case n == len(toks):
		return e.typeOfOperand(toks, nil)
	case toks[n] == "&&":
		return TypeString
	case strings.HasPrefix(toks[n], "BIT-"):
		return TypeX(max(e.typeOfOperand(toks[:n], nil).Length, e.typeOfOperand(toks[n+1:], nil).Length))
	}
	p := &keyParser{c: e.refCell, toks: toks, static: true}
	typ, v, x := p.sum()
	return DeclaredType(operandExpr(typ, v, x))
}

// staticType is the type of the data object tok, which need not exist yet: a field symbol may be unassigned, a reference
// initial. ok is false where tok is something else.
func (c *refCell) staticType(tok string) (typ Type, ok bool) {
	segments := strings.Split(tok, "->")
	parts := strings.Split(segments[0], "-")
	if fs := c.fs[parts[0]]; fs != nil {
		typ = fs.typ
	} else if v := c.vars[parts[0]]; v != nil {
		typ = v.typ
	} else {
		return typ, false
	}
	comps := parts[1:]
	for segments = segments[1:]; ; segments = segments[1:] {
		for _, name := range comps {
			if typ.Kind != KindStruct || typ.Struct.component(name) < 0 {
				return typ, false
			}
			typ = typ.Struct.Components[typ.Struct.component(name)].Type
		}
		if len(segments) == 0 {
			return typ, true
		}
		typ, comps = *typ.Ref, nil
		if segments[0] != "*" {
			comps = strings.Split(segments[0], "-")
		}
	}
}

// side is one side of a comparison: a value, or an arithmetic expression.
func (e *expressionCell) side(toks []string) (expressionValue, Expr, error) {
	n := extent(toks)
	switch {
	case n == len(toks):
		v, err := e.value(toks, nil)
		return v, nil, err
	case toks[n] == "&&":
		typ, v, err := e.keyOperand(toks)
		return expressionValue{typ: typ, v: v}, nil, err
	}
	x, err := e.calculation(toks)
	return expressionValue{}, x, err
}

var textOperators = map[string]Operator{"CO": OpCO, "CN": OpCN, "CA": OpCA, "NA": OpNA, "CS": OpCS, "NS": OpNS,
	"CP": OpCP, "NP": OpNP}

// logical is a logical expression.
func (e *expressionCell) logical(toks []string) (bool, error) {
	if parts := splitDepth(toks, "OR"); len(parts) > 1 {
		for _, part := range parts {
			if ok, err := e.logical(part); ok || err != nil {
				return ok, err
			}
		}
		return false, nil
	}
	if parts := splitDepth(toks, "AND"); len(parts) > 1 {
		for i := 0; i < len(parts); i++ {
			part := parts[i]
			if depthIndex(part, "BETWEEN") >= 0 {
				// its AND is not an operator
				i++
				ok, err := e.between(part, parts[i])
				if !ok || err != nil {
					return false, err
				}
				continue
			}
			if ok, err := e.logical(part); !ok || err != nil {
				return false, err
			}
		}
		return true, nil
	}
	switch {
	case toks[0] == "NOT":
		ok, err := e.logical(toks[1:])
		return !ok, err
	case toks[0] == "(" && parenEnd(toks, 0) == len(toks)-1:
		return e.logical(toks[1 : len(toks)-1])
	case toks[0] == "line_exists(":
		f, err := e.find(toks[1])
		return f.ok, err
	case toks[0] == "contains(":
		args, err := e.arguments(toks)
		if err != nil {
			return false, err
		}
		return strings.Contains(args["val"].v.(string), args["sub"].v.(string)), nil
	}
	if at := depthIndex(toks, "IN"); at >= 0 {
		return e.in(toks, at)
	}
	if at := depthIndex(toks, "IS"); at >= 0 {
		if at == 1 && !strings.Contains(toks[0], "[ ") {
			return e.holds(toks)
		}
		v, err := e.value(toks[:at], nil)
		if err != nil {
			return false, err
		}
		return IsInitial(v.typ, v.v) != (toks[at+1] == "NOT"), nil
	}
	at := depthIndex(toks, "=", "<>", "<", ">", "<=", ">=", "CO", "CN", "CA", "NA", "CS", "NS", "CP", "NP")
	if op := textOperators[toks[at]]; op != 0 {
		l, _, err := e.side(toks[:at])
		if err != nil {
			return false, err
		}
		r, _, err := e.side(toks[at+1:])
		if err != nil {
			return false, err
		}
		return Operate(&e.sy, op, l.typ, l.v, r.typ, r.v)
	}
	n, err := e.compare(toks[:at], toks[at+1:])
	return map[string]bool{"=": n == 0, "<>": n != 0, ">": n > 0, "<": n < 0, ">=": n >= 0, "<=": n <= 0}[toks[at]] &&
		err == nil, err
}

// between is a BETWEEN b AND c, left up to the AND.
func (e *expressionCell) between(left, high []string) (bool, error) {
	at := depthIndex(left, "BETWEEN")
	if n, err := e.compare(left[:at], left[at+1:]); n < 0 || err != nil {
		return false, err
	}
	n, err := e.compare(left[:at], high)
	return n <= 0 && err == nil, err
}

func (e *expressionCell) compare(left, right []string) (int, error) {
	l, lx, err := e.side(left)
	if err != nil {
		return 0, err
	}
	r, rx, err := e.side(right)
	if err != nil {
		return 0, err
	}
	var n int
	switch {
	case lx == nil && rx == nil:
		n, err = Compare(l.typ, l.v, r.typ, r.v)
	case lx == nil:
		n, err = CompareCalculated(Operand(l.typ, l.v), rx)
	case rx == nil:
		n, err = CompareCalculated(lx, Operand(r.typ, r.v))
	default:
		n, err = CompareCalculated(lx, rx)
	}
	return n, comparisonError(err)
}

// argumentTypes is the types of the arguments the functions of these cells have; nil where any type may stand.
var argumentTypes = map[string]*Type{"val": &TypeString, "sub": &TypeString, "off": &TypeI, "len": &TypeI, "occ": &TypeI}

// arguments is the named arguments of the function call toks.
func (e *expressionCell) arguments(toks []string) (map[string]expressionValue, error) {
	args := map[string]expressionValue{}
	for toks = toks[1 : len(toks)-1]; len(toks) > 0; {
		n := 2 + operandExtent(toks[2:])
		to := argumentTypes[toks[0]]
		v, _, err := e.side(toks[2:n])
		if conditional(toks[2:]) {
			v, err = e.value(toks[2:n], to)
		}
		if err == nil && to != nil {
			v.v, err = v.as(*to)
			v.typ = *to
		}
		if err != nil {
			return nil, err
		}
		args[toks[0]] = v
		toks = toks[n:]
	}
	return args, nil
}

// call is a call of one of the functions of these cells; done is false for any other operand.
func (e *expressionCell) call(toks []string) (v expressionValue, done bool, err error) {
	switch toks[0] {
	case "xsdbool(", "boolc(":
		ok, err := e.logical(toks[1 : len(toks)-1])
		s := goText(" ")
		if ok {
			s = goText("X")
		}
		if toks[0] == "boolc(" {
			return expressionValue{typ: TypeString, v: s}, true, err
		}
		return expressionValue{typ: TypeC(1), v: s}, true, err
	case "abs(":
		v, x, err := e.side(toks[1 : len(toks)-1])
		if err != nil {
			return v, true, err
		}
		typ, r, err := CalculateInline(Abs(operandExpr(v.typ, v.v, x)))
		return expressionValue{typ: typ, v: r}, true, err
	case "nmax(", "nmin(", "ipow(":
		args, err := e.arguments(toks)
		if err != nil {
			return v, true, err
		}
		f, first, second := Nmax, args["val1"], args["val2"]
		switch toks[0] {
		case "nmin(":
			f = Nmin
		case "ipow(":
			f = func(args ...Expr) Expr { return Ipow(args[0], args[1]) }
			first, second = args["base"], args["exp"]
		}
		typ, r, err := CalculateInline(f(Operand(first.typ, first.v), Operand(second.typ, second.v)))
		return expressionValue{typ: typ, v: r}, true, err
	case "substring(", "repeat(":
		args, err := e.arguments(toks)
		if err != nil {
			return expressionValue{typ: TypeString}, true, err
		}
		val := args["val"].v.(string)
		if toks[0] == "repeat(" {
			return expressionValue{typ: TypeString, v: strings.Repeat(val, int(args["occ"].v.(int32)))}, true, nil
		}
		typ, s := Substring(TypeString, val, args["off"].v.(int32), 0, false)
		return expressionValue{typ: typ, v: s}, true, nil
	case "concat_lines_of(":
		v, err := e.concatLinesOf(toks)
		return v, true, err
	case "NEW":
		panic(notRun("the operator " + toks[0] + " is not specified yet"))
	}
	return v, false, nil
}

// conditionalStatement does the statements only cond_switch.tsv has and reports whether n was one.
func (e *expressionCell) conditionalStatement(n *loopNode) (bool, flow, error) {
	toks := n.toks
	if slices.ContainsFunc(readTokens.FindAllString(strings.Join(toks, " "), -1), declaring) {
		e.declareHelpers(toks)
	}
	switch toks[0] {
	case "LOOP":
		if toks[2] == "GROUP" || indexOf(toks, "GROUP") > 0 {
			return true, flowNext, e.groupLoop(*n)
		}
	case "COMPUTE":
		n.toks = toks[1:]
	case "IF":
		body := n.body
		for cond := toks[1:]; ; {
			end := slices.IndexFunc(body, func(b loopNode) bool { return b.toks[0] == "ELSEIF" || b.toks[0] == "ELSE" })
			part, rest := body, []loopNode(nil)
			if end >= 0 {
				part, rest = body[:end], body[end:]
			}
			ok := cond == nil
			if !ok {
				var err error
				if ok, err = e.logical(cond); err != nil {
					return true, flowNext, err
				}
			}
			if ok {
				f, err := e.run(part)
				return true, f, err
			}
			if rest == nil {
				return true, flowNext, nil
			}
			cond, body = nil, rest[1:]
			if rest[0].toks[0] == "ELSEIF" {
				cond = rest[0].toks[1:]
			}
		}
	case "CASE":
		v, err := e.caseOperand(toks[1:])
		if err != nil {
			return true, flowNext, err
		}
		taken := false
		var part []loopNode
		for _, b := range n.body {
			if b.toks[0] != "WHEN" {
				if taken {
					part = append(part, b)
				}
				continue
			}
			if taken {
				break
			}
			if taken = b.toks[1] == "OTHERS"; !taken {
				if taken, err = e.oneOf(v, b.toks[1:]); err != nil {
					return true, flowNext, err
				}
			}
		}
		f, err := e.run(part)
		return true, f, err
	case "WHILE":
		for {
			ok, err := e.logical(toks[1:])
			if err != nil || !ok {
				return true, flowNext, err
			}
			if f, err := e.run(n.body); err != nil || f == flowExit {
				return true, flowNext, err
			}
		}
	case "DO":
		v, err := e.source(toks[1:len(toks)-1], TypeI)
		if err != nil {
			return true, flowNext, err
		}
		outer := e.index
		for e.index = 1; e.index <= v.(int32); e.index++ {
			if f, err := e.run(n.body); err != nil || f == flowExit {
				return true, flowNext, err
			}
		}
		e.index = outer
		return true, flowNext, nil
	case "CONSTANTS:":
		// BEGIN OF k, a TYPE i VALUE 2, END OF k
		name := strings.TrimSuffix(toks[3], ",")
		typ := Type{Kind: KindStruct, Struct: &StructType{Components: []Component{{Name: toks[4], Type: e.typeOf(toks[6])}}}}
		v, err := e.source([]string{strings.TrimSuffix(toks[8], ",")}, typ.Struct.Components[0].Type)
		e.declare(name, typ, Struct{v}, true)
		return true, flowNext, err
	case "DATA", "CONSTANTS":
		if toks[3] == "REF" || len(toks) == 4 {
			break
		}
		// DATA v TYPE type [LENGTH n] [DECIMALS m] [VALUE v]
		option := map[string]string{}
		for i := 4; i < len(toks); i += 2 {
			option[toks[i]] = toks[i+1]
		}
		name := toks[3]
		if option["LENGTH"] != "" {
			name += option["LENGTH"]
		}
		if option["DECIMALS"] != "" {
			name += "." + option["DECIMALS"]
		}
		typ := e.typeOf(name)
		v := Initial(typ)
		if option["VALUE"] != "" {
			var err error
			if v, err = e.source([]string{option["VALUE"]}, typ); err != nil {
				return true, flowNext, err
			}
		}
		e.declare(toks[1], typ, v, toks[0] == "CONSTANTS")
		return true, flowNext, nil
	}
	return false, flowNext, nil
}
