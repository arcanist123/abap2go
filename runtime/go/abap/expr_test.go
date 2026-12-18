package abap

import (
	"fmt"
	"math"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// The operands, expressions and logical expressions of the test cells, as far as the generic path runs them: operands
// by name, offsets and lengths, number, text and string literals, abap_true and abap_false, + - * / DIV MOD ** with
// ABAP's priorities, parentheses, signs, abs( ), sign( ), ceil( ), floor( ), trunc( ),
// frac( ), sqrt( ), exp( ), log( ), log10( ), the trigonometric and hyperbolic functions, ipow( base = exp = ),
// nmax( val1 = ... ), nmin( ),
// round( val = dec = prec = mode = ), rescale( ), strlen( ), CONV type( ), comparisons,
// BETWEEN, IS [NOT] INITIAL, the string, byte and bit operators, NOT, AND, OR and EQUIV. Anything else makes a cell
// unsupported.

// cellNode is an operand or an expression of a cell, not evaluated yet.
type cellNode struct {
	op   string // "" for a data object, else + - * / DIV MOD ** neg plus abs sqrt ipow
	args []*cellNode
	// of a data object: its type and value, which panics with the exception of a subfield or of CONV
	value     func() (Type, any)
	generic   bool
	static    bool  // statically typed, not a field symbol of a generic type
	convType  *Type // set for CONV type( ... )
	precision bool  // round( ) or rescale( ) with prec instead of dec
}

// isFunction reports a built-in function of a single data object, a value of its own in a comparison.
func (n *cellNode) isFunction() bool {
	return slices.Contains(functionNames, n.op) && n.args[0].op == ""
}

func (n *cellNode) isArithmetic() bool { return n.op != "" && !n.isFunction() }

// data is the type and value of a data object or of a function of one.
func (n *cellNode) data() (Type, any) {
	if n.op == "" {
		return n.value()
	}
	return MustValueOf(n.expr())
}

// expr is the node as the runtime's expression tree.
func (n *cellNode) expr() Expr {
	switch n.op {
	case "":
		t, v := n.value()
		if n.generic {
			return GenericOperand(t, v)
		}
		return Operand(t, v)
	case "neg":
		return Negate(n.args[0].expr())
	case "plus":
		return n.args[0].expr()
	case "abs":
		return Abs(n.args[0].expr())
	case "sign":
		return Sign(n.args[0].expr())
	case "ceil":
		return Ceil(n.args[0].expr())
	case "floor":
		return Floor(n.args[0].expr())
	case "trunc":
		return Trunc(n.args[0].expr())
	case "frac":
		return Frac(n.args[0].expr())
	case "sqrt":
		return Sqrt(n.args[0].expr())
	case "exp":
		return Exp(n.args[0].expr())
	case "log":
		return Log(n.args[0].expr())
	case "log10":
		return Log10(n.args[0].expr())
	case "sin":
		return Sin(n.args[0].expr())
	case "cos":
		return Cos(n.args[0].expr())
	case "tan":
		return Tan(n.args[0].expr())
	case "asin":
		return Asin(n.args[0].expr())
	case "acos":
		return Acos(n.args[0].expr())
	case "atan":
		return Atan(n.args[0].expr())
	case "sinh":
		return Sinh(n.args[0].expr())
	case "cosh":
		return Cosh(n.args[0].expr())
	case "tanh":
		return Tanh(n.args[0].expr())
	case "ipow":
		return Ipow(n.args[0].expr(), n.args[1].expr())
	case "nmax", "nmin":
		args := make([]Expr, len(n.args))
		for k, a := range n.args {
			args[k] = a.expr()
		}
		if n.op == "nmin" {
			return Nmin(args...)
		}
		return Nmax(args...)
	case "round", "rescale":
		var mode Expr
		if len(n.args) > 2 {
			mode = n.args[2].expr()
		}
		build := Round
		if n.op == "rescale" {
			build = Rescale
		}
		return build(n.args[0].expr(), n.precision, n.args[1].expr(), mode)
	}
	op := map[string]Op{"+": OpAdd, "-": OpSubtract, "*": OpMultiply, "/": OpDivide, "DIV": OpDiv, "MOD": OpMod,
		"**": OpPower}[n.op]
	return Binary(op, n.args[0].expr(), n.args[1].expr())
}

// specialValue is the value written @+Inf, @-Inf, @NaN or @-NaN (docs/spec/special_values.md, "Notation").
func specialValue(typ Type, name string) any {
	if typ.Kind == KindDecfloat16 || typ.Kind == KindDecfloat34 {
		d, ok := map[string]Decfloat{"@+Inf": DecfloatInf, "@-Inf": DecfloatNegInf, "@NaN": DecfloatNaN,
			"@-NaN": DecfloatNegNaN}[name]
		if !ok {
			panic(fmt.Sprintf("no special value %s of %v", name, typ))
		}
		return d
	}
	bits, ok := map[string]uint64{"@+Inf": math.Float64bits(math.Inf(1)), "@-Inf": math.Float64bits(math.Inf(-1)),
		"@NaN": bitsNaN, "@-NaN": bitsNegativeNaN}[name]
	if !ok || typ.Kind != KindF {
		panic(fmt.Sprintf("no special value %s of %v", name, typ))
	}
	return math.Float64frombits(bits)
}

type exprParser struct {
	t      *testing.T
	ops    map[string]*calcCellOperand
	ranges map[string]*cellRanges
	tokens []string
	pos    int
}

// cellTokens splits at blanks; a literal is one token.
var cellTokens = regexp.MustCompile("'[^']*'|`[^`]*`|[^ ]+")

func (p *exprParser) start(text string) { p.tokens, p.pos = cellTokens.FindAllString(text, -1), 0 }

func (p *exprParser) end(text string) {
	if p.pos != len(p.tokens) {
		p.t.Fatalf("%q: unexpected %q", text, p.tokens[p.pos])
	}
}

// parse reads an operand or arithmetic expression.
func (p *exprParser) parse(text string) *cellNode {
	p.start(text)
	n := p.sum()
	p.end(text)
	return n
}

func (p *exprParser) peekAt(i int) string {
	if i < len(p.tokens) {
		return p.tokens[i]
	}
	return ""
}

func (p *exprParser) peek() string { return p.peekAt(p.pos) }

func (p *exprParser) next() string {
	s := p.peek()
	p.pos++
	return s
}

func (p *exprParser) expect(s string) {
	if got := p.next(); got != s {
		p.t.Fatalf("expected %q, got %q", s, got)
	}
}

func (p *exprParser) sum() *cellNode {
	n := p.product()
	for p.peek() == "+" || p.peek() == "-" {
		op := p.next()
		n = &cellNode{op: op, args: []*cellNode{n, p.product()}}
	}
	if p.peek() == "&&" {
		panic(unsupported("the operator &&"))
	}
	return n
}

func (p *exprParser) product() *cellNode {
	n := p.signed()
	for p.peek() == "*" || p.peek() == "/" || p.peek() == "DIV" || p.peek() == "MOD" {
		op := p.next()
		n = &cellNode{op: op, args: []*cellNode{n, p.signed()}}
	}
	return n
}

// signed is a sign before a power: ** binds before the sign.
func (p *exprParser) signed() *cellNode {
	switch p.peek() {
	case "-":
		p.next()
		return &cellNode{op: "neg", args: []*cellNode{p.signed()}}
	case "+":
		p.next()
		return &cellNode{op: "plus", args: []*cellNode{p.signed()}}
	}
	n := p.primary()
	if p.peek() == "**" {
		p.next()
		return &cellNode{op: "**", args: []*cellNode{n, p.signed()}}
	}
	return n
}

var (
	numberLiteral = regexp.MustCompile(`^-?\d+$`)
	subfield      = regexp.MustCompile(`^(\w+)(?:\+(\w+))?(?:\((\w+)\))?$`)
	// the built-in functions of one argument
	functionNames = []string{"abs", "sign", "ceil", "floor", "trunc", "frac", "sqrt", "exp", "log", "log10", "sin", "cos",
		"tan", "asin", "acos", "atan", "sinh", "cosh", "tanh"}
)

func (p *exprParser) primary() *cellNode {
	tok := p.next()
	switch {
	case tok == "(":
		n := p.sum()
		p.expect(")")
		return n
	case slices.Contains(functionNames, strings.TrimSuffix(tok, "(")) && strings.HasSuffix(tok, "("):
		x := p.sum()
		p.expect(")")
		return &cellNode{op: strings.TrimSuffix(tok, "("), args: []*cellNode{x}}
	case tok == "ipow(":
		p.expect("base")
		p.expect("=")
		base := p.sum()
		p.expect("exp")
		p.expect("=")
		exp := p.sum()
		p.expect(")")
		return &cellNode{op: "ipow", args: []*cellNode{base, exp}}
	case tok == "nmax(" || tok == "nmin(":
		n := &cellNode{op: strings.TrimSuffix(tok, "(")}
		for p.peek() != ")" {
			if name := p.next(); !strings.HasPrefix(name, "val") {
				p.t.Fatalf("%s ): unexpected %q", tok, name)
			}
			p.expect("=")
			n.args = append(n.args, p.sum())
		}
		p.next()
		return n
	case tok == "round(" || tok == "rescale(":
		p.expect("val")
		p.expect("=")
		n := &cellNode{op: strings.TrimSuffix(tok, "(")}
		n.args = append(n.args, p.sum())
		key := p.next()
		if key != "dec" && key != "prec" {
			p.t.Fatalf("%s ): unexpected %q", tok, key)
		}
		n.precision = key == "prec"
		p.expect("=")
		n.args = append(n.args, p.sum())
		if p.peek() == "mode" {
			p.next()
			p.expect("=")
			n.args = append(n.args, p.sum())
		}
		p.expect(")")
		return n
	case tok == "strlen(":
		x := p.sum()
		p.expect(")")
		if x.op != "" {
			panic(unsupported("strlen( ) of an expression"))
		}
		return leaf(func() (Type, any) {
			t, v := x.value()
			return MustValueOf(Strlen(t, v.(string)))
		})
	case tok == "boolc(" || tok == "xsdbool(":
		c := p.equivalence()
		p.expect(")")
		return leaf(func() (Type, any) {
			text := " "
			if c() {
				text = "X"
			}
			if tok == "boolc(" {
				return TypeString, FromUTF8(text)
			}
			return TypeC(1), FromUTF8(text)
		})
	case tok == "utclong_current(":
		p.expect(")")
		return leaf(func() (Type, any) { return TypeUtclong, UtclongCurrent() })
	case tok == "CONV":
		return p.conversion()
	case strings.HasPrefix(tok, "|"):
		panic(unsupported("string templates"))
	case len(tok) > 1 && strings.HasSuffix(tok, "("):
		panic(unsupported("the function " + tok + " )"))
	case tok == "abap_true":
		return constant(TypeC(1), FromUTF8("X"))
	case tok == "abap_false":
		return constant(TypeC(1), FromUTF8(" "))
	case strings.HasPrefix(tok, "'"):
		s := FromUTF8(tok[1 : len(tok)-1])
		n := max(1, textLen(s)) // '' is a c of length 1
		return constant(TypeC(n), textLeft(s, n, ' '))
	case strings.HasPrefix(tok, "`"):
		return constant(TypeString, FromUTF8(tok[1:len(tok)-1]))
	case numberLiteral.MatchString(tok):
		if v, err := Convert(TypeString, FromUTF8(tok), TypeI); err == nil {
			return constant(TypeI, v)
		}
		v, err := Convert(TypeString, FromUTF8(tok), TypeP(16, 0))
		if err != nil {
			p.t.Fatalf("literal %s: %v", tok, err)
		}
		return constant(TypeP(16, 0), v)
	}
	if o, ok := p.ops[tok]; ok {
		n := constant(o.t, o.v)
		n.generic, n.static = o.generic, !o.generic
		return n
	}
	if m := subfield.FindStringSubmatch(tok); m != nil && p.ops[m[1]] != nil {
		return p.subfield(p.ops[m[1]], m[2], m[3])
	}
	p.t.Fatalf("unexpected token %q", tok)
	return nil
}

func leaf(value func() (Type, any)) *cellNode { return &cellNode{value: value, static: true} }

func constant(t Type, v any) *cellNode { return leaf(func() (Type, any) { return t, v }) }

// conversion reads "type( x )" after CONV: a move of a data object, a calculation of an arithmetic expression.
func (p *exprParser) conversion() *cellNode {
	name := strings.TrimSuffix(p.next(), "(")
	typ := parseTypeName(p.t, strings.ReplaceAll(name, "_", "."))
	x := p.sum()
	p.expect(")")
	n := leaf(func() (Type, any) {
		var r any
		var err error
		if x.op == "" {
			t, v := x.value()
			r, err = Convert(t, v, typ)
		} else {
			r, err = Calculate(x.expr(), typ)
		}
		checkLeft(p.t, typ, r, err)
		if err != nil {
			panic(err)
		}
		return typ, r
	})
	n.convType = &typ
	return n
}

// subfield is o+off(length), an offset or length being a number or the name of an operand, "" for none.
func (p *exprParser) subfield(o *calcCellOperand, off, length string) *cellNode {
	bound := func(text string) *cellNode {
		if text == "" {
			return constant(TypeI, int32(0))
		}
		q := &exprParser{t: p.t, ops: p.ops}
		return q.parse(text)
	}
	from, n := bound(off), bound(length)
	asInt := func(x *cellNode) int32 {
		t, v := x.value()
		return MustConvert[int32](t, v, TypeI) // off and len expect data objects of type i
	}
	return leaf(func() (Type, any) {
		t, v := Substring(o.t, o.v.(string), asInt(from), asInt(n), length != "")
		checkValue(p.t, t, v)
		return t, v
	})
}

var comparisonOperators = map[string]string{
	"=": "=", "EQ": "=", "<>": "<>", "NE": "<>", "><": "<>", "<": "<", "LT": "<", ">": ">", "GT": ">",
	"<=": "<=", "LE": "<=", "=<": "<=", ">=": ">=", "GE": ">=", "=>": ">=",
}

// condition reads a logical expression. The parts it returns are evaluated from left to right, AND and OR stop at the
// first one that decides them, and an exception or a runtime error panics.
func (p *exprParser) condition(text string) func() bool {
	p.start(text)
	c := p.equivalence()
	p.end(text)
	return c
}

func (p *exprParser) equivalence() func() bool {
	c := p.disjunction()
	for p.peek() == "EQUIV" {
		p.next()
		l, r := c, p.disjunction()
		c = func() bool {
			a := l()
			return a == r()
		}
	}
	return c
}

func (p *exprParser) disjunction() func() bool {
	c := p.conjunction()
	for p.peek() == "OR" {
		p.next()
		l, r := c, p.conjunction()
		c = func() bool { return l() || r() }
	}
	return c
}

func (p *exprParser) conjunction() func() bool {
	c := p.negation()
	for p.peek() == "AND" {
		p.next()
		l, r := c, p.negation()
		c = func() bool { return l() && r() }
	}
	return c
}

func (p *exprParser) negation() func() bool {
	switch {
	case p.peek() == "NOT":
		p.next()
		c := p.negation()
		return func() bool { return !c() }
	case p.peek() == "(" && p.opensCondition():
		p.next()
		c := p.equivalence()
		p.expect(")")
		return c
	}
	return p.relation()
}

// opensCondition tells a parenthesized condition from a parenthesized arithmetic operand: only the former ends the
// condition or is followed by a logical operator.
func (p *exprParser) opensCondition() bool {
	depth := 0
	for i := p.pos; i < len(p.tokens); i++ {
		switch tok := p.tokens[i]; {
		case strings.HasSuffix(tok, "(") && !strings.ContainsAny(tok[:1], "'`"):
			depth++
		case tok == ")":
			if depth--; depth == 0 {
				switch p.peekAt(i + 1) {
				case "", ")", "AND", "OR", "EQUIV":
					return true
				}
				return false
			}
		}
	}
	return false
}

func (p *exprParser) relation() func() bool {
	left := p.sum()
	tok := p.next()
	if op, ok := comparisonOperators[tok]; ok {
		right := p.sum()
		return func() bool { return p.compare(op, left, right) }
	}
	if tok == "IS" {
		not := p.peek() == "NOT"
		if not {
			p.next()
		}
		p.expect("INITIAL")
		return func() bool { return IsInitial(left.data()) != not }
	}
	if op, ok := cellOperator(tok); ok {
		right := p.sum()
		return func() bool {
			ta, a := left.data()
			tb, b := right.data()
			return MustOperate(&Sy{}, op, ta, a, tb, b)
		}
	}
	not := tok == "NOT" && (p.peek() == "BETWEEN" || p.peek() == "IN")
	if not {
		tok = p.next()
	}
	if tok == "IN" {
		name := p.next()
		r, ok := p.ranges[name]
		if !ok {
			p.t.Fatalf("no ranges table %q", name)
		}
		return func() bool {
			// the operand is evaluated once, as that of CASE, also for an empty table
			var ta Type
			var a any
			if left.isArithmetic() {
				ta, a = MustCaseValue(left.expr())
			} else {
				ta, a = left.data()
			}
			return MustIn(&Sy{}, ta, a, r.t, r.v) != not
		}
	}
	if tok != "BETWEEN" {
		panic(unsupported("the operator " + tok))
	}
	low := p.sum()
	p.expect("AND")
	high := p.sum()
	return func() bool {
		var holds bool
		if left.isArithmetic() || low.isArithmetic() || high.isArithmetic() {
			holds = MustBetweenCalculated(left.expr(), low.expr(), high.expr())
		} else {
			holds = p.compare(">=", left, low) && p.compare("<=", left, high)
		}
		return holds != not
	}
}

// compare is left op right as the generic path decides it: with an arithmetic expression on either side a
// calculation, otherwise a comparison of two data objects.
func (p *exprParser) compare(op string, left, right *cellNode) bool {
	var c int
	var err error
	if left.isArithmetic() || right.isArithmetic() {
		c, err = CompareCalculated(left.expr(), right.expr())
	} else {
		ta, a := left.data()
		tb, b := right.data()
		if op != "=" && op != "<>" && staticFloat(left, ta) && staticFloat(right, tb) &&
			(math.IsNaN(a.(float64)) || math.IsNaN(b.(float64))) {
			// the order of two statically typed f with a NaN is that of the static path
			panic(notRun("a static f pair with a NaN, which the generic path orders differently by design"))
		}
		c, err = Compare(ta, a, tb, b)
	}
	if err != nil {
		panic(err)
	}
	switch op {
	case "=":
		return c == 0
	case "<>":
		return c != 0
	case "<":
		return c < 0
	case ">":
		return c > 0
	case "<=":
		return c <= 0
	}
	return c >= 0
}

// cellRanges is a ranges table of a cell.
type cellRanges struct {
	t Type
	v *Table
}

func staticFloat(n *cellNode, t Type) bool { return n.op == "" && n.static && t.Kind == KindF }
