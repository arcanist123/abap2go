package abap

import (
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// The statements of group_by.tsv that the cells of control_level.tsv do not have (docs/spec/grouping.md, "LOOP AT …
// GROUP BY"): the loops over groups and over the members of one, and the keys.

// boundGroup is the group a name stands for, and the type of the rows of its table.
type boundGroup struct {
	group *TableGroup
	row   Type
	table *Table
}

// rowBinding is what a loop gives its rows to: kind is INTO, ASSIGNING, REFERENCE or TRANSPORTING.
type rowBinding struct{ kind, target string }

// name is the name of the target, that of an inline declaration included.
func (b rowBinding) name() string {
	for _, re := range []*regexp.Regexp{refInlineFS, refInlineData} {
		if m := re.FindStringSubmatch(b.target); m != nil {
			return m[1]
		}
	}
	return b.target
}

// bindingAt is the binding toks[at] starts, and the position behind it.
func bindingAt(toks []string, at int) (rowBinding, int, bool) {
	switch toks[at] {
	case "INTO", "ASSIGNING":
		return rowBinding{toks[at], toks[at+1]}, at + 2, true
	case "REFERENCE":
		return rowBinding{toks[at], toks[at+2]}, at + 3, true
	case "TRANSPORTING":
		return rowBinding{kind: toks[at]}, at + 3, true
	}
	return rowBinding{}, at, false
}

// shown is the names of the field symbols, data references and group keys code declares, in the order it declares them;
// those of a statement that never ran are declared here.
func (c *refCell) shown(code string) []string {
	if !c.groups {
		return c.order
	}
	var names []string
	for _, m := range groupDeclared.FindAllStringSubmatch(code, -1) {
		name := m[1] + m[2] + m[3] + m[4]
		if name == "<t>" || slices.Contains(names, name) {
			continue
		}
		names = append(names, name)
		if strings.HasPrefix(name, "<") {
			c.declareFS(name, Type{})
		} else if c.vars[name] == nil {
			c.declare(name, RefType(TypeI), DataRef{}, false)
		}
	}
	return names
}

var groupDeclared = regexp.MustCompile(`FIELD-SYMBOLS (<\w+>)|FIELD-SYMBOL\((<\w+>)\)|DATA (kr?) TYPE|DATA\((d|e|kr?|k2)\)`)

// groupStatement runs the statements only group_by.tsv has and reports whether n was one. In the others it puts the
// values of the group keys in place.
func (c *refCell) groupStatement(n *loopNode) (bool, error) {
	toks := n.toks
	switch {
	case toks[0] == "LOOP" && (toks[2] == "GROUP" || indexOf(toks, "GROUP") > 0):
		return true, c.groupLoop(*n)
	case toks[0] == "DATA" && toks[1] == "kr":
		// DATA kr TYPE REF TO data: declared by its LOOP, with the type of the key
		return true, nil
	case toks[0] == "DATA" && len(toks) == 6 && toks[4] == "LENGTH":
		typ := TypeC(int(c.integer(toks[5])))
		c.declare(toks[1], typ, Initial(typ), false)
		return true, nil
	case toks[0] == "FIELD-SYMBOLS" && toks[2] == "LIKE":
		typ, _, err := c.place(toks[3])
		c.declareFS(toks[1], typ)
		return true, err
	case toks[0] == "DESCRIBE":
		v := c.vars[toks[2]]
		length, err := FieldLength(v.typ, false)
		*c.vars["x"].place = length
		return true, err
	case len(toks) == 3 && toks[1] == "=" && toks[0] == toks[2]:
		tab, err := c.table(toks[0])
		if err != nil {
			return true, err
		}
		return true, MoveTable(tab, tab)
	}
	changed := ""
	switch {
	case toks[0] == "UNASSIGN" || toks[0] == "CLEAR":
		changed = toks[1]
	case toks[0] == "ASSIGN":
		changed = toks[3]
	case toks[0] == "GET":
		changed = toks[5]
	case len(toks) > 1 && toks[1] == "=" && !strings.HasPrefix(toks[0], "<"):
		changed = toks[0]
	}
	if err := c.bound[changed]; err != nil {
		return true, err
	}
	if where := indexOf(toks, "WHERE"); where > 0 {
		n.toks = append(slices.Clone(toks[:where]), c.literals(toks[where:])...)
	}
	return false, nil
}

// literals is a condition with the variables other than w behind its operators replaced by literals of their values,
// which the runner of the conditions knows.
func (c *refCell) literals(toks []string) []string {
	toks = slices.Clone(toks)
	for i := 1; i < len(toks); i++ {
		base, _, _ := strings.Cut(toks[i], "-")
		if toks[i-1] != "=" || base == "w" || c.vars[base] == nil {
			continue
		}
		if typ, ref, err := c.place(toks[i]); err != nil {
			c.t.Fatal(err)
		} else if typ.Kind != KindC {
			c.t.Fatalf("operand %q of type %v", toks[i], typ)
		} else {
			text := Notation(typ, ref.Value())
			toks[i] = "'" + text[1:len(text)-1] + "'"
		}
	}
	return toks
}

// bind gives the target of b the row r, of type row; nil initialises it: a work area and a reference initial, a field
// symbol unassigned. The target of the innermost LOOP is the one shown in the trace.
func (c *refCell) bind(b rowBinding, row Type, r *Row) error {
	switch b.kind {
	case "INTO":
		v := Initial(row)
		if r != nil {
			v = copyValue(r.Value)
		}
		return c.bindValue(b, row, v)
	case "ASSIGNING", "REFERENCE":
		var ref DataRef
		if r != nil {
			ref = RefToRow(r)
		}
		c.bindRef(b, row, ref)
	}
	return nil
}

// bindValue is INTO of v, a row or a key of type typ.
func (c *refCell) bindValue(b rowBinding, typ Type, v any) error {
	if m := refInlineData.FindStringSubmatch(b.target); m != nil {
		c.declare(m[1], typ, Initial(typ), false)
	}
	to, ref, err := c.place(b.name())
	if err != nil {
		return err
	}
	if v, err = GroupKeyInto(typ, v, to); err != nil {
		return err
	}
	c.target(loopTarget{typ: to, value: ref.Value, store: ref.Store})
	return ref.Store(v)
}

// bindRef is ASSIGNING or REFERENCE INTO of a row or a key of type typ, the initial reference for none.
func (c *refCell) bindRef(b rowBinding, typ Type, ref DataRef) {
	if b.kind == "ASSIGNING" {
		fs := c.fsTarget(b.target, typ)
		fs.ref = ref
		c.target(loopTarget{typ: typ, value: func() any { return fs.ref.Value() }, assigned: func() bool { return fs.ref.Bound() }})
		return
	}
	v := c.refTarget(b.target, typ)
	if v == nil {
		v = c.declare(b.target, RefType(typ), DataRef{}, false)
	}
	*v.place = ref
	c.target(loopTarget{typ: v.typ, value: func() any { return *v.place }})
}

// keep is what the target of b holds, put back by the function returned.
func (c *refCell) keep(b rowBinding) func() {
	if fs := c.fs[b.name()]; fs != nil {
		old := fs.ref
		if b.kind == "INTO" && old.Bound() {
			v := copyValue(old.Value())
			return func() { *old.place = moveValue(*old.place, v) }
		}
		return func() { fs.ref = old }
	}
	if v := c.vars[b.name()]; v != nil {
		old := copyValue(*v.place)
		return func() { *v.place = moveValue(*v.place, old) }
	}
	return func() {}
}

// groupLoop is LOOP AT GROUP name …, and LOOP AT itab … GROUP BY … or LOOP AT GROUP name … GROUP BY …:
//
//	LOOP AT itab | GROUP name target [USING KEY key] [FROM n] [TO n] [STEP n] [WHERE …]
//	  [GROUP BY key [ASCENDING|DESCENDING] [WITHOUT MEMBERS] [target]].
func (c *refCell) groupLoop(n loopNode) error {
	toks, group := n.toks, []string(nil)
	ofGroup := toks[2] == "GROUP"
	for i := 3; i+1 < len(toks); i++ {
		if toks[i] == "GROUP" && toks[i+1] == "BY" {
			toks, group = toks[:i], toks[i+2:]
			break
		}
	}
	var source boundGroup
	at := 3
	var failed error
	if ofGroup {
		source, at = c.groupOf[toks[3]], 4
	} else if source.table, failed = c.table(toks[2]); failed != nil {
		// a table expression without a row: the targets are declared all the same
		source.table = NewTable(c.expressions.typeOfExpression(toks[2]))
	}
	if source.table != nil {
		source.row = source.table.typ.Row
	}
	row, tab := source.row, source.table

	var spec LoopSpec
	var to int32
	var hasTo bool
	var rows rowBinding
	for at < len(toks) {
		if b, next, ok := bindingAt(toks, at); ok {
			rows, at = b, next
			continue
		}
		switch toks[at] {
		case "USING":
			at++
		case "FROM":
			spec.From, spec.HasFrom = c.integer(toks[at+1]), true
		case "TO":
			to, hasTo = c.integer(toks[at+1]), true
		case "STEP":
			step := toks[at+1]
			spec.Step, spec.HasStep = c.integer(step), true
		case "WHERE":
			ch := &changeCell{t: c.t, tab: tab, row: row, toks: c.literals(toks[at:])[1:]}
			if wa := c.vars["w"]; wa != nil {
				ch.wt, ch.wv = wa.typ, copyValue(*wa.place)
			}
			var err error
			if spec.Where, err = ch.condition(); err != nil {
				return err
			}
			at = len(toks)
		default:
			c.t.Fatalf("LOOP addition %q", toks[at])
		}
		at += 2
	}

	before := c.tabix
	c.targets = append(c.targets, loopTarget{})
	defer func() { c.targets = c.targets[:len(c.targets)-1] }()

	// the rows: next moves to the next one
	var current RowSource
	var next func() (bool, error)
	if ofGroup {
		m := source.group.Members(spec.Where)
		current, next = m, m.Next
	} else {
		l, err := TableLoopBy(tab, c.key(toks, tab), spec)
		if err != nil {
			return err
		}
		defer l.End()
		l.HoldsRow = rows.kind == "ASSIGNING" || rows.kind == "REFERENCE"
		c.loops = append(c.loops, l)
		defer func() { c.loops = c.loops[:len(c.loops)-1] }()
		current, next = l, func() (bool, error) { return l.Next(to, hasTo) }
	}
	bindNext := func() (bool, error) {
		ok, err := next()
		if !ok || err != nil {
			return false, err
		}
		c.tabix = current.Tabix()
		return true, c.bind(rows, row, current.CurrentRow())
	}

	if group == nil {
		for {
			ok, err := bindNext()
			if err != nil {
				return err
			}
			if !ok {
				break
			}
			c.logLevel(strconv.Itoa(int(c.tabix)))
			if f, err := c.run(n.body); err != nil {
				return err
			} else if f == flowExit {
				break
			}
		}
		c.subrc, c.tabix = 0, before
		return nil
	}

	// GROUP BY
	end := 0
	for end < len(group) && !slices.Contains([]string{"ASCENDING", "DESCENDING", "WITHOUT", "INTO", "ASSIGNING", "REFERENCE"}, group[end]) {
		end++
	}
	key := group[:end]
	var gs GroupSpec
	var keys rowBinding
	for at := end; at < len(group); {
		if b, next, ok := bindingAt(group, at); ok {
			keys, at = b, next
			continue
		}
		switch group[at] {
		case "ASCENDING":
			gs.Order = 1
		case "DESCENDING":
			gs.Order = -1
		case "WITHOUT":
			gs.WithoutMembers = true
			at++
		}
		at++
	}

	// the type of the key is known without a row: it is evaluated for an initial one
	restore := c.keep(rows)
	if err := c.bind(rows, row, &Row{Value: Initial(row), table: tab}); err != nil {
		return err
	}
	gs.Key, gs.Size, gs.Index = c.groupKeyType(key)
	restore()
	kept := c.keep(keys)
	if err := c.bindKey(keys, gs.Key, nil); err != nil {
		return err
	}
	kept()
	if failed != nil {
		return failed
	}

	g := GroupRows(current, gs)
	for {
		ok, err := bindNext()
		if err != nil {
			return err
		}
		if !ok {
			break
		}
		_, v, err := c.groupKey(key)
		if err != nil {
			return err
		}
		g.Add(v)
	}
	groups := g.Groups()
	name := keys.name()
	if keys.kind == "" {
		name = rows.name()
	} else {
		if err := c.bind(rows, row, nil); err != nil {
			return err
		}
		defer func() {
			delete(c.bound, name)
			if err := c.bindKey(keys, gs.Key, nil); err != nil {
				c.t.Fatal(err)
			}
		}()
	}
	if c.groupOf == nil {
		c.groupOf, c.bound = map[string]boundGroup{}, map[string]error{}
	}
	outer, nested := c.groupOf[name]
	defer func() {
		if delete(c.groupOf, name); nested {
			c.groupOf[name] = outer
		}
	}()
	c.subrc = 0
	for i, x := range groups {
		c.groupOf[name] = boundGroup{x, row, tab}
		if keys.kind == "" {
			c.tabix = x.Tabix()
			if err := c.bind(rows, row, x.CurrentRow()); err != nil {
				return err
			}
			c.logLevel("G" + strconv.Itoa(int(c.tabix)))
		} else {
			c.tabix = int32(i + 1)
			if err := c.bindKey(keys, gs.Key, x); err != nil {
				return err
			}
			switch keys.kind {
			case "ASSIGNING":
				c.bound[name] = errGroupFieldSymbol
			case "REFERENCE":
				c.bound[name] = errGroupReference
			}
			c.logLevel("G" + strconv.Itoa(int(c.tabix)))
			c.logRows(rows, row)
		}
		if f, err := c.run(n.body); err != nil {
			return err
		} else if f == flowExit {
			break
		}
	}
	c.subrc, c.tabix = 0, before
	if len(groups) == 0 {
		c.subrc = 4
	}
	return nil
}

// bindKey gives the target of b the key of the group x, of type typ; nil initialises it.
func (c *refCell) bindKey(b rowBinding, typ Type, x *TableGroup) error {
	switch {
	case b.kind == "":
	case b.kind == "INTO" && x != nil:
		return c.bindValue(b, typ, x.Key())
	case b.kind == "INTO":
		if err := c.bindValue(b, typ, Initial(typ)); err != nil && refInlineData.MatchString(b.target) {
			return err
		}
		to, ref, err := c.place(b.name())
		if err != nil {
			return err
		}
		return ref.Store(Initial(to))
	case x != nil:
		c.bindRef(b, typ, x.KeyRef())
	default:
		c.bindRef(b, typ, DataRef{})
	}
	return nil
}

// logRows adds the entry ROW, with what the target of the rows holds.
func (c *refCell) logRows(b rowBinding, row Type) {
	key := c.targets[len(c.targets)-1]
	c.target(loopTarget{})
	switch fs := c.fs[b.name()]; {
	case b.kind == "TRANSPORTING":
	case fs != nil:
		c.target(loopTarget{typ: fs.typ, value: func() any { return fs.ref.Value() }, assigned: func() bool { return fs.ref.Bound() }})
	default:
		v := c.vars[b.name()]
		c.target(loopTarget{typ: v.typ, value: func() any { return *v.place }})
	}
	c.logLevel("ROW")
	c.target(key)
}

// groupComponents is the components of a structured key, ( name = operand … ).
func groupComponents(toks []string) (names []string, operands [][]string) {
	depth, from := 0, 0
	inner := toks[1 : len(toks)-1]
	for i, tok := range inner {
		if depth == 0 && i+1 < len(inner) && inner[i+1] == "=" {
			if names != nil {
				operands = append(operands, inner[from:i])
			}
			names, from = append(names, tok), i+2
		}
		switch {
		case literalToken(tok) || strings.Contains(tok, "[ "):
		case strings.HasSuffix(tok, "("):
			depth++
		case tok == ")":
			depth--
		}
	}
	return names, append(operands, inner[from:])
}

// structuredKey reports whether a key is ( name = … ).
func structuredKey(toks []string) bool { return toks[0] == "(" && len(toks) > 2 && toks[2] == "=" }

// groupKeyType is the type of a key, with the positions of GROUP SIZE and GROUP INDEX.
func (c *refCell) groupKeyType(toks []string) (typ Type, size, index int) {
	typ, _, _ = c.groupKey(toks)
	if structuredKey(toks) {
		_, operands := groupComponents(toks)
		for i, o := range operands {
			switch strings.Join(o, " ") {
			case "GROUP SIZE":
				size = i + 1
			case "GROUP INDEX":
				index = i + 1
			}
		}
	}
	return typ, size, index
}

// groupKey is a key with its type, which comes with an error too.
func (c *refCell) groupKey(toks []string) (Type, any, error) {
	if !structuredKey(toks) {
		return c.keyOperand(toks)
	}
	names, operands := groupComponents(toks)
	st := &StructType{}
	var s Struct
	var failed error
	for i, name := range names {
		typ, v, err := TypeI, any(int32(0)), error(nil)
		if operands[i][0] != "GROUP" {
			typ, v, err = c.keyOperand(operands[i])
		}
		if failed == nil {
			failed = err
		}
		st.Components = append(st.Components, Component{Name: name, Type: typ})
		s = append(s, copyValue(v))
	}
	return Type{Kind: KindStruct, Struct: st}, s, failed
}

// keyOperand is an operand of a key: a single one, an arithmetic expression, texts joined by && or a string template.
func (c *refCell) keyOperand(toks []string) (Type, any, error) {
	if i := depthIndex(toks, "&&"); i > 0 {
		lt, l, err := c.keyOperand(toks[:i])
		if err != nil {
			return TypeString, nil, err
		}
		rt, r, err := c.keyOperand(toks[i+1:])
		if err != nil {
			return TypeString, nil, err
		}
		return TypeString, c.text(lt, l) + c.text(rt, r), nil
	}
	if strings.HasPrefix(toks[0], "|") {
		// |{ a }{ b }|
		out := ""
		for i := 1; i < len(toks); i += 2 {
			typ, v, err := c.keyOperand(toks[i : i+1])
			if err != nil {
				return TypeString, nil, err
			}
			out += c.text(typ, v)
		}
		return TypeString, out, nil
	}
	p := &keyParser{c: c, toks: toks}
	typ, v, e := p.sum()
	if p.err != nil {
		if e != nil {
			typ = DeclaredType(e)
		}
		return typ, nil, p.err
	}
	if e != nil {
		return CalculateInline(e)
	}
	return typ, v, nil
}

// text is a value as a part of a text: a c without its trailing blanks, a positive number as its digits.
func (c *refCell) text(typ Type, v any) string {
	switch typ.Kind {
	case KindI:
		return goText(strconv.Itoa(int(v.(int32))))
	case KindC, KindN, KindD, KindT:
		s, err := Convert(typ, v, TypeString)
		if err != nil {
			c.t.Fatal(err)
		}
		return s.(string)
	case KindString:
		return v.(string)
	}
	s, err := Embed(templateSession(), typ, v)
	if err != nil {
		c.t.Fatal(err)
	}
	return s
}

func goText(s string) string {
	b := make([]byte, 0, 2*len(s))
	for i := range len(s) {
		b = append(b, 0, s[i])
	}
	return string(b)
}

// keyParser reads an arithmetic expression. Each step gives a type and a value, or an expression for more than a single
// operand; err is the first error of an operand.
// static gives every operand its static type and the initial value.
type keyParser struct {
	c      *refCell
	toks   []string
	err    error
	static bool
}

func (p *keyParser) peek() string {
	if len(p.toks) == 0 {
		return ""
	}
	return p.toks[0]
}

func operandExpr(typ Type, v any, e Expr) Expr {
	if e != nil {
		return e
	}
	return Operand(typ, v)
}

func (p *keyParser) chain(next func() (Type, any, Expr), ops map[string]Op) (Type, any, Expr) {
	typ, v, e := next()
	for ops[p.peek()] != 0 {
		op := ops[p.peek()]
		p.toks = p.toks[1:]
		rt, r, re := next()
		e = Binary(op, operandExpr(typ, v, e), operandExpr(rt, r, re))
	}
	return typ, v, e
}

func (p *keyParser) sum() (Type, any, Expr) {
	return p.chain(p.product, map[string]Op{"+": OpAdd, "-": OpSubtract})
}

func (p *keyParser) product() (Type, any, Expr) {
	return p.chain(p.power, map[string]Op{"*": OpMultiply, "/": OpDivide, "DIV": OpDiv, "MOD": OpMod})
}

func (p *keyParser) power() (Type, any, Expr) {
	return p.chain(p.factor, map[string]Op{"**": OpPower})
}

func (p *keyParser) factor() (Type, any, Expr) {
	switch p.peek() {
	case "-":
		p.toks = p.toks[1:]
		typ, v, e := p.factor()
		return typ, v, Negate(operandExpr(typ, v, e))
	case "(":
		p.toks = p.toks[1:]
		typ, v, e := p.sum()
		p.toks = p.toks[1:]
		return typ, v, e
	}
	n := extent(p.toks)
	if p.static {
		typ := p.c.expressions.typeOfOperand(p.toks[:n], nil)
		p.toks = p.toks[n:]
		return typ, Initial(typ), nil
	}
	typ, v, err := p.c.keySingle(p.toks[:n])
	if p.toks = p.toks[n:]; p.err == nil {
		p.err = err
	}
	return typ, v, nil
}

// keySingle is a single operand of a key.
func (c *refCell) keySingle(toks []string) (Type, any, error) {
	switch tok := toks[0]; {
	case tok == "sy-index":
		return TypeI, c.index, nil
	case tok == "to_upper(" || tok == "to_lower(":
		typ, v, err := c.keySingle(toks[1 : len(toks)-1])
		if err != nil {
			return TypeString, nil, err
		}
		if tok == "to_lower(" {
			return TypeString, ToLower(c.text(typ, v)), nil
		}
		return TypeString, ToUpper(c.text(typ, v)), nil
	case strings.HasPrefix(tok, "'"):
		typ := TypeC(len(tok) - 2)
		return typ, cellFileValue(c.t, typ, "["+tok[1:len(tok)-1]+"]"), nil
	case !literalToken(tok) && !strings.Contains(tok, "[ ") && !strings.HasSuffix(tok, "("):
		if m := subfieldSuffix.FindStringSubmatch(tok); m != nil {
			typ, ref, err := c.place(m[1])
			if err != nil {
				return typ, nil, err
			}
			off, _ := strconv.Atoi("0" + m[2])
			length, _ := strconv.Atoi(m[3])
			typ, v := Substring(typ, ref.Value().(string), int32(off), int32(length), true)
			return typ, v, nil
		}
	}
	v, err := c.expressions.value(toks, nil)
	if err != nil && strings.Contains(toks[0], "[ ") {
		v.typ = c.expressions.typeOfExpression(toks[0])
	}
	return v.typ, v.v, err
}
