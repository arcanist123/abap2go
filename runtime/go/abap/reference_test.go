package abap

import (
	"fmt"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// The cells of field symbols and data references, from testdata/reference.tsv (its header explains the format), run
// on the generic path (docs/spec/references.md). Every variable of a cell is held as a place of its own, so that a
// field symbol or a data reference to it is a DataRef as storage.md describes; the code is interpreted statement by
// statement, the statements on tables done by the functions of the table statements, MODIFY and DELETE by the runner
// of itab_change.tsv.

func TestReferenceTable(t *testing.T) {
	for _, file := range []string{"reference.tsv", "reference_component.tsv", "itab_expression.tsv", "secondary_key.tsv", "control_level.tsv", "group_by.tsv", "value_constructor.tsv", "cond_switch.tsv", "for_reduce.tsv", "corresponding.tsv", "filter.tsv", "ranges.tsv", "string_table.tsv"} {
		t.Run(file, func(t *testing.T) { referenceTable(t, file) })
	}
}

// referenceTable runs the cells of a file in the notation of reference.tsv.
func referenceTable(t *testing.T, file string) {
	types := cellFileTypes(t, file)
	runTable(t, file, 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		if want == "SCOPE" {
			panic(notRun("refused at build time as out of scope"))
		}
		c := &refCell{t: t, types: types, vars: map[string]*refVar{}, fs: map[string]*refFS{}, subrc: 99, tabix: 99}
		var shown []string
		if cols[1] != "" {
			tt := cellFileType(t, types, cols[1])
			c.declare("t", tt, cellFileValue(t, tt, cols[2]), false)
			shown = append(shown, "t")
		}
		if cols[3] != "" {
			wt := cellFileType(t, types, cols[3])
			c.declare("w", wt, cellFileValue(t, wt, cols[4]), false)
			shown = append(shown, "w")
		}
		c.declare("x", TypeI, int32(0), false)
		if refNamesX(cols[0]) {
			shown = append(shown, "x")
		}
		stmts := loopStatements(cols[0])
		keyed := file == "secondary_key.tsv"
		c.groups = file == "group_by.tsv"
		c.ranges = file == "ranges.tsv"
		c.strings = file == "string_table.tsv"
		c.conditionals = file == "cond_switch.tsv" || file == "for_reduce.tsv" || file == "corresponding.tsv" || file == "filter.tsv" || file == "ranges.tsv" || c.strings
		c.constructors = file == "value_constructor.tsv" || c.conditionals
		c.levels = file == "control_level.tsv" || c.groups || c.constructors
		if file == "itab_expression.tsv" || keyed || c.levels {
			c.expressions = &expressionCell{c}
			for i := range stmts {
				stmts[i] = foldExpressions(stmts[i])
			}
		}
		_, err := c.run(c.parse(stmts))
		var parts []string
		if c.levels {
			if strings.Contains(cols[0], "LOOP AT") {
				parts = append(parts, "trace=<"+strings.Join(c.trace, " ")+">")
			}
			if err != nil && !strings.HasPrefix(describe(err), "EXC:") {
				return describe(err)
			}
		}
		if keyed {
			if strings.Contains(cols[0], "LOOP AT") {
				parts = append(parts, "passes=<"+strings.Join(c.passes, " ")+">")
			}
			if err != nil && !strings.HasPrefix(describe(err), "EXC:") {
				return describe(err)
			}
			// the rows are read behind the code, an access to t
			if err := TableAccess((*c.vars["t"].place).(*Table)); err != nil {
				return describe(err)
			}
		}
		for _, name := range shown {
			v := c.vars[name]
			checkValue(t, v.typ, *v.place)
			parts = append(parts, name+"="+Notation(v.typ, *v.place))
			if name == "t" && (keyed || c.constructors && v.typ.Kind == KindTable) {
				tab := (*v.place).(*Table)
				for i, k := range v.typ.Table.Secondary {
					var rows []string
					for _, r := range tab.SecondaryIndex(i) {
						rows = append(rows, Notation(v.typ.Table.Row, r.Value))
					}
					parts = append(parts, k.Name+"=<"+strings.Join(rows, " ")+">")
				}
				checkValue(t, v.typ, *v.place)
			}
		}
		for _, name := range c.shown(cols[0]) {
			if fs := c.fs[name]; fs != nil {
				if fs.ref.Bound() {
					checkValue(t, fs.typ, fs.ref.Value())
					parts = append(parts, name+"="+Notation(fs.typ, fs.ref.Value()))
				} else {
					parts = append(parts, name+"=unassigned")
				}
				continue
			}
			v := c.vars[name]
			checkValue(t, v.typ, *v.place)
			parts = append(parts, name+"="+Notation(v.typ, *v.place))
		}
		if err != nil {
			d := describe(err)
			if !strings.HasPrefix(d, "EXC:") {
				return d
			}
			return d + "," + strings.Join(parts, " ")
		}
		return fmt.Sprintf("%s sy-subrc=%d sy-tabix=%d", strings.Join(parts, " "), c.subrc, c.tabix)
	})
}

// refNamesX reports whether code names x outside its literals.
func refNamesX(code string) bool {
	return regexp.MustCompile(`(^|[^\w'-])x([^\w'-]|$)`).MatchString(regexp.MustCompile("'[^']*'|`[^`]*`").ReplaceAllString(code, "''"))
}

// refVar is a variable of a cell: its type and its place; constant for a constant or a literal.
type refVar struct {
	typ      Type
	place    *any
	constant bool
}

// refFS is a field symbol of a cell: the type of its declaration and what it points at.
type refFS struct {
	typ Type
	ref DataRef
}

// refCell is a cell of reference.tsv: its variables and field symbols, the field symbols and data references in the
// order the code declares them, and sy-subrc and sy-tabix.
type refCell struct {
	t     *testing.T
	types map[string]Type
	vars  map[string]*refVar
	fs    map[string]*refFS
	order []string
	subrc int32
	tabix int32
	// loops is the LOOPs running, the innermost last; passes the passes of the first LOOP, sy-tabix and the row taken
	loops  []*Loop
	passes []string
	logged bool
	// levels is set for control_level.tsv: trace is what it expects of the code's loops, targets how the target of
	// each LOOP running is shown and, for a work area, its place
	levels  bool
	trace   []string
	targets []loopTarget
	// groups is set for group_by.tsv (table_group_test.go): groupOf is the group a name stands for in its loop, bound the
	// field symbols and reference variables that hold the key of a group, with the error of changing them
	groups  bool
	groupOf map[string]boundGroup
	bound   map[string]error
	// expressions is the runner of the cells with table expressions (itab_expression.tsv), nil for the others. A table
	// expression is one token of their statements, t[ k = 'b' ]-n with its blanks.
	expressions *expressionCell
	// constructors is set for value_constructor.tsv (value_constructor_test.go); hidden is the number of hidden variables
	constructors bool
	hidden       int
	// groupRows is the row type of the groups that the FOR GROUPS of for_reduce.tsv name (for_reduce_test.go)
	groupRows map[string]Type
	// conditionals is set for cond_switch.tsv (cond_switch_test.go), for_reduce.tsv, corresponding.tsv and filter.tsv; sy holds sy-fdpos, index is sy-index
	conditionals bool
	sy           Sy
	// ranges is set for ranges.tsv (ranges_test.go), strings for string_table.tsv (string_table_test.go)
	ranges  bool
	strings bool
	index  int32
}

func (c *refCell) declare(name string, typ Type, v any, constant bool) *refVar {
	if x, ok := c.vars[name]; ok {
		return x
	}
	x := &refVar{typ: typ, place: new(any), constant: constant}
	*x.place = v
	c.vars[name] = x
	if typ.Kind == KindRef || c.expressions != nil && !c.levels && name == "v" || c.constructors && name == "u" || (c.ranges || c.strings) && name == "d" {
		c.order = append(c.order, name)
	}
	return x
}

func (c *refCell) declareFS(name string, typ Type) *refFS {
	if fs, ok := c.fs[name]; ok {
		return fs
	}
	fs := &refFS{typ: typ}
	c.fs[name] = fs
	c.order = append(c.order, name)
	return fs
}

// typeOf is a type named in the code: one the file declares, or i or int8.
func (c *refCell) typeOf(name string) Type { return cellFileType(c.t, c.types, name) }

var (
	refInlineFS   = regexp.MustCompile(`^FIELD-SYMBOL\((<\w+>)\)$`)
	refInlineData = regexp.MustCompile(`^DATA\((\w+)\)$`)
)

// parse groups the statements into LOOP, IF and DO blocks.
func (c *refCell) parse(stmts [][]string) []loopNode {
	var nodes []loopNode
	for len(stmts) > 0 {
		var n loopNode
		n, stmts = c.block(stmts)
		nodes = append(nodes, n)
	}
	return nodes
}

func (c *refCell) block(stmts [][]string) (loopNode, [][]string) {
	n := loopNode{toks: stmts[0]}
	stmts = stmts[1:]
	end := map[string]string{"LOOP": "ENDLOOP", "IF": "ENDIF", "DO": "ENDDO", "AT": "ENDAT",
		"CASE": "ENDCASE", "WHILE": "ENDWHILE"}[n.toks[0]]
	if end == "" {
		return n, stmts
	}
	for stmts[0][0] != end {
		var b loopNode
		b, stmts = c.block(stmts)
		n.body = append(n.body, b)
	}
	return n, stmts[1:]
}

func (c *refCell) run(nodes []loopNode) (flow, error) {
	for _, n := range nodes {
		f, err := c.statement(n)
		if err != nil || f != flowNext {
			return f, err
		}
	}
	return flowNext, nil
}

func (c *refCell) statement(n loopNode) (flow, error) {
	if c.groups {
		if done, err := c.groupStatement(&n); done || err != nil {
			return flowNext, err
		}
	}
	if c.levels && !(c.groups && n.toks[0] == "LOOP") {
		if done, err := c.levelStatement(&n); done || err != nil {
			return flowNext, err
		}
	}
	toks := n.toks
	if c.ranges && c.rangesStatement(toks) {
		return flowNext, nil
	}
	if c.strings {
		if done, err := c.stringTableStatement(toks); done {
			return flowNext, err
		}
	}
	if c.ranges && toks[0] == "ASSERT" {
		ok, err := c.holds(toks[1:])
		if err == nil && !ok {
			err = &RuntimeError{Name: "ASSERTION_FAILED"}
		}
		return flowNext, err
	}
	if c.expressions != nil {
		if done, f, err := c.expressions.statement(n); done {
			return f, err
		}
	}
	switch {
	case toks[0] == "LOOP":
		return flowNext, c.loop(n)
	case toks[0] == "AT":
		return c.at(n)
	case toks[0] == "SUM":
		return flowNext, c.sum()
	case toks[0] == "CONTINUE":
		return flowContinue, nil
	case toks[0] == "CHECK":
		ok, err := c.holds(toks[1:])
		if err != nil || ok {
			return flowNext, err
		}
		return flowContinue, nil
	case toks[0] == "IF":
		ok, err := c.holds(toks[1:])
		if err != nil || !ok {
			return flowNext, err
		}
		return c.run(n.body)
	case toks[0] == "DO":
		for i := c.integer(toks[1]); i > 0; i-- {
			if f, err := c.run(n.body); err != nil || f == flowExit {
				return flowNext, err
			}
		}
		return flowNext, nil
	case toks[0] == "EXIT":
		return flowExit, nil
	case toks[0] == "FIELD-SYMBOLS":
		c.declareFS(toks[1], c.typeOf(toks[3]))
	case toks[0] == "DATA" && len(toks) == 6:
		// DATA d TYPE REF TO type
		c.declare(toks[1], RefType(c.typeOf(toks[5])), DataRef{}, false)
	case toks[0] == "DATA" && len(toks) == 4:
		typ := c.typeOf(toks[3])
		c.declare(toks[1], typ, Initial(typ), false)
	case toks[0] == "CONSTANTS":
		typ := c.typeOf(toks[3])
		c.declare(toks[1], typ, c.integer(toks[5]), true)
	case toks[0] == "UNASSIGN":
		c.fs[toks[1]].ref = DataRef{}
	case toks[0] == "ASSIGN":
		return flowNext, c.assign(toks)
	case toks[0] == "GET":
		// GET REFERENCE OF dobj INTO dref
		typ, ref, err := c.place(toks[3])
		if err != nil {
			return flowNext, err
		}
		*c.refTarget(toks[5], typ).place = ref
	case toks[0] == "CLEAR" || toks[0] == "FREE":
		return flowNext, c.clear(toks[1])
	case toks[0] == "APPEND":
		// APPEND line_spec TO itab [SORTED BY comp]
		end := len(toks) - 1
		for toks[end] != "TO" {
			end--
		}
		tab, err := c.table(toks[end+1])
		if err != nil {
			return flowNext, err
		}
		rows, block, err := c.lines(toks[1:end], tab)
		if err != nil {
			return flowNext, err
		}
		if len(toks) > end+2 {
			c.subrc, c.tabix, err = TableAppendSortedBy(tab, rows[0], KeyPaths(tab.typ.Row, toks[end+4])[0])
			return flowNext, err
		}
		c.tabix, err = TableAppendRows(tab, rows, block)
		return flowNext, err
	case toks[0] == "INSERT":
		// INSERT line_spec INTO TABLE itab, INSERT line_spec INTO itab INDEX n
		into := indexOf(toks, "INTO")
		byKey := toks[into+1] == "TABLE"
		name := toks[into+1]
		if byKey {
			name = toks[into+2]
		}
		tab, err := c.table(name)
		if err != nil {
			return flowNext, err
		}
		rows, block, err := c.lines(toks[1:into], tab)
		if err != nil {
			return flowNext, err
		}
		switch {
		case byKey && block:
			c.subrc, err = TableInsertRows(tab, rows)
		case byKey:
			c.subrc, err = TableInsert(TableTypeOf(tab.typ), tab, rows[0])
		default:
			c.subrc, err = TableInsertIndex(tab, rows, c.integer(toks[into+3]), block)
		}
		return flowNext, err
	case toks[0] == "COLLECT":
		tab, err := c.table(toks[3])
		if err != nil {
			return flowNext, err
		}
		row, err := c.row(toks[1], tab)
		if err != nil {
			return flowNext, err
		}
		c.subrc = 0
		c.tabix, err = TableCollect(tab, row)
		return flowNext, err
	case toks[0] == "READ":
		return flowNext, c.read(toks)
	case toks[0] == "SORT":
		tab, err := c.table(toks[1])
		if err != nil {
			return flowNext, err
		}
		return flowNext, sortStatement(c.t, tab, toks)
	case toks[0] == "MOVE-CORRESPONDING":
		st, src, err := c.place(toks[1])
		if err != nil {
			return flowNext, err
		}
		dt, dst, err := c.place(toks[3])
		if err != nil {
			return flowNext, err
		}
		return flowNext, MoveCorresponding(st, src.Value(), dt, dst.Value(), indexOf(toks, "EXPANDING") > 0, indexOf(toks, "KEEPING") > 0)
	case toks[0] == "MODIFY" || toks[0] == "DELETE":
		return flowNext, c.change(toks)
	case len(toks) > 2 && toks[1] == "=" || refInlineData.MatchString(toks[0]):
		return flowNext, c.move(toks)
	default:
		c.t.Fatalf("statement %q", strings.Join(toks, " "))
	}
	return flowNext, nil
}

// place is the data object a token names, with its type: a variable, a field symbol, and a component of each (a-b-c),
// each followed by any number of dereferences ->* and ->a-b (d->*, s-d->*, d->s-d->*). A field symbol that is not
// assigned and a reference that is not bound end the program.
func (c *refCell) place(tok string) (Type, DataRef, error) {
	var typ Type
	var ref DataRef
	if c.expressions != nil && strings.Contains(tok, "[") {
		return c.expressions.dataObject(tok)
	}
	segments := strings.Split(tok, "->")
	parts := strings.Split(segments[0], "-")
	if fs := c.fs[parts[0]]; fs != nil {
		if err := fs.ref.Assigned(); err != nil {
			return typ, ref, err
		}
		typ, ref = fs.typ, fs.ref
	} else {
		v := c.vars[parts[0]]
		if v == nil {
			c.t.Fatalf("operand %q", tok)
		}
		typ, ref = v.typ, RefToVariable(v.place, v.constant)
	}
	return follow(typ, ref, parts[1:], segments[1:])
}

// follow is the data object reached from ref, of type typ, through the components comps and then each of the segments
// behind a dereference ->: * or a path of components.
func follow(typ Type, ref DataRef, comps, segments []string) (Type, DataRef, error) {
	for _, seg := range segments {
		for _, name := range comps {
			at := typ.Struct.component(name)
			ref, typ = ref.Component(at), typ.Struct.Components[at].Type
		}
		r := ref.Value().(DataRef)
		if err := r.Deref(); err != nil {
			return typ, ref, err
		}
		typ, ref, comps = *typ.Ref, r, nil
		if seg != "*" {
			comps = strings.Split(seg, "-")
		}
	}
	for _, name := range comps {
		at := typ.Struct.component(name)
		ref, typ = ref.Component(at), typ.Struct.Components[at].Type
	}
	return typ, ref, nil
}

// table is the table a token names.
func (c *refCell) table(tok string) (*Table, error) {
	_, ref, err := c.place(tok)
	if err != nil {
		return nil, err
	}
	tab := ref.Value().(*Table)
	return tab, TableAccess(tab)
}

// current is the innermost LOOP over the table, nil outside one.
func (c *refCell) current(tab *Table) *Loop {
	for _, l := range slices.Backward(c.loops) {
		if l.table == tab {
			return l
		}
	}
	return nil
}

// key is the number of the key behind USING KEY in toks, 0 without it.
func (c *refCell) key(toks []string, tab *Table) int {
	if i := indexOf(toks, "USING"); i >= 0 {
		return keyNumber(c.t, tab, toks[i+2], c.current(tab))
	}
	return 0
}

// lines is the rows of a line_spec for tab: wa, INITIAL LINE, or LINES OF jtab [FROM n] [TO n] [STEP n] [USING KEY key],
// and whether it is a block.
func (c *refCell) lines(spec []string, tab *Table) ([]any, bool, error) {
	switch spec[0] {
	case "INITIAL":
		return []any{Initial(tab.typ.Row)}, false, nil
	case "LINES":
		src, err := c.table(spec[2])
		if err != nil {
			return nil, true, err
		}
		var iv Interval
		for i := 3; i+1 < len(spec); i++ {
			switch spec[i] {
			case "FROM":
				iv.From, iv.HasFrom = c.integer(spec[i+1]), true
			case "TO":
				iv.To, iv.HasTo = c.integer(spec[i+1]), true
			case "STEP":
				iv.Step, iv.HasStep = c.integer(spec[i+1]), true
			}
		}
		rows, err := TableBlockBy(TableTypeOf(src.typ), src, c.key(spec, src), iv, tab.typ.Row)
		return rows, true, err
	}
	row, err := c.row(spec[0], tab)
	return []any{row}, false, err
}

// single is an operand of one token, or lines( x ) and REF #( x ) of three, with its type: a literal, an integer, a
// data object. It returns the number of tokens it takes.
func (c *refCell) single(toks []string) (Type, any, int, error) {
	tok := toks[0]
	switch {
	case strings.HasPrefix(tok, "'"):
		lt := TypeC(max(len(tok)-2, 1))
		return lt, cellFileValue(c.t, lt, "["+tok[1:len(tok)-1]+"]"), 1, nil
	case strings.HasPrefix(tok, "`"):
		return TypeString, cellFileValue(c.t, TypeString, "["+tok[1:len(tok)-1]+"]"), 1, nil
	case tok == "lines(":
		tab, err := c.table(toks[1])
		if err != nil {
			return Type{}, nil, 3, err
		}
		return TypeI, Lines(tab), 3, nil
	case tok == "REF":
		typ, ref, err := c.place(toks[2])
		return RefType(typ), ref, 4, err
	}
	if n, err := strconv.Atoi(tok); err == nil {
		if n != int(int32(n)) {
			typ := TypeP(8, 0)
			v, err := Convert(TypeInt8, int64(n), typ)
			return typ, v, 1, err
		}
		return TypeI, int32(n), 1, nil
	}
	switch tok {
	case "sy-fdpos":
		return TypeI, int32(c.sy.Fdpos), 1, nil
	case "sy-index":
		return TypeI, c.index, 1, nil
	case "abap_true":
		return TypeC(1), goText("X"), 1, nil
	case "sy-datum":
		// an operand whose value the cell does not show
		return TypeD, goText("20240229"), 1, nil
	case "space":
		return TypeC(1), goText(" "), 1, nil
	case "sy-subrc":
		return TypeI, c.subrc, 1, nil
	case "sy-tabix":
		return TypeI, c.tabix, 1, nil
	}
	typ, ref, err := c.place(tok)
	if err != nil {
		return typ, nil, 1, err
	}
	if tab, ok := ref.Value().(*Table); ok {
		err = TableAccess(tab)
	}
	return typ, ref.Value(), 1, err
}

// operand is an operand, a single one or two joined by + or *: its type and value, a calculation in the type to, or
// its own calculation type where to is nil. The error of a calculation comes with the value it leaves, if any.
func (c *refCell) operand(toks []string, to *Type) (Type, any, error) {
	lt, lv, n, err := c.single(toks)
	if err != nil || n == len(toks) {
		return lt, lv, err
	}
	op := map[string]Op{"+": OpAdd, "-": OpSubtract, "*": OpMultiply}[toks[n]]
	rt, rv, _, err := c.single(toks[n+1:])
	if err != nil {
		return rt, nil, err
	}
	e := Binary(op, Operand(lt, lv), Operand(rt, rv))
	if to == nil {
		return CalculateInline(e)
	}
	v, err := Calculate(e, *to)
	return *to, v, err
}

// integer is an operand of type i of one token: an integer, x or sy-tabix.
func (c *refCell) integer(tok string) int32 {
	if tok == "sy-tabix" {
		return c.tabix
	}
	_, v, _, err := c.single([]string{tok})
	if err != nil {
		c.t.Fatal(err)
	}
	return v.(int32)
}

// row is the row a work area token gives the table.
func (c *refCell) row(tok string, tab *Table) (any, error) {
	typ, v, _, err := c.single([]string{tok})
	if err != nil {
		return nil, err
	}
	return TableRowFrom(typ, v, tab.typ.Row)
}

// refTarget is the data reference a token names, declared inline as REF TO typ where it is DATA(name).
func (c *refCell) refTarget(tok string, typ Type) *refVar {
	if m := refInlineData.FindStringSubmatch(tok); m != nil {
		return c.declare(m[1], RefType(typ), DataRef{}, false)
	}
	return c.vars[tok]
}

// fsTarget is the field symbol a token names, declared inline with the type typ where it is FIELD-SYMBOL(<fs>).
func (c *refCell) fsTarget(tok string, typ Type) *refFS {
	if m := refInlineFS.FindStringSubmatch(tok); m != nil {
		return c.declareFS(m[1], typ)
	}
	return c.fs[tok]
}

// move is target = source, DATA(name) = source included.
func (c *refCell) move(toks []string) error {
	if m := refInlineData.FindStringSubmatch(toks[0]); m != nil {
		typ, v, _, err := c.single(toks[2:])
		if err != nil {
			return err
		}
		*c.declare(m[1], typ, Initial(typ), false).place = v
		return nil
	}
	if v := c.vars[toks[0]]; v != nil && v.typ.Kind == KindRef {
		_, r, _, err := c.single(toks[2:])
		if err != nil {
			return err
		}
		*v.place = r
		return nil
	}
	lt, _, err := c.place(toks[0])
	if err != nil {
		return err
	}
	var v any
	if len(toks) == 3 {
		var st Type
		if st, v, _, err = c.single(toks[2:]); err != nil {
			return err
		}
		switch {
		case lt.Kind == KindTable:
			_, dst, _ := c.place(toks[0])
			return MoveTable(dst.Value().(*Table), v.(*Table))
		case !Compatible(st, lt):
			v, err = Convert(st, v, lt)
		}
	} else {
		_, v, err = c.operand(toks[2:], &lt)
	}
	// the target is looked up again: the source may have changed what a field symbol points at, never in these cells
	_, dst, perr := c.place(toks[0])
	if perr != nil {
		return perr
	}
	if v != nil {
		if serr := dst.Store(v); serr != nil {
			return serr
		}
	}
	return err
}

// clear is CLEAR and FREE of the data object a token names.
func (c *refCell) clear(tok string) error {
	if v := c.vars[tok]; v != nil && v.typ.Kind == KindRef {
		*v.place = DataRef{}
		return nil
	}
	typ, ref, err := c.place(tok)
	if err != nil {
		return err
	}
	if typ.Kind == KindTable {
		return ClearTable(ref.Value().(*Table))
	}
	return ref.Store(Initial(typ))
}

// assign is ASSIGN dobj TO <fs> [ELSE UNASSIGN]: dobj a data object, a literal or dref->*, the dynamic form, which sets
// sy-subrc.
func (c *refCell) assign(toks []string) error {
	src := toks[1]
	if strings.HasSuffix(src, "->*") {
		v := c.vars[strings.TrimSuffix(src, "->*")]
		r := (*v.place).(DataRef)
		fs := c.fsTarget(toks[3], *v.typ.Ref)
		if r.Bound() {
			fs.ref, c.subrc = r, 0
			return nil
		}
		if len(toks) > 4 {
			fs.ref = DataRef{}
		}
		c.subrc = 4
		return nil
	}
	if n, err := strconv.Atoi(src); err == nil {
		place := new(any)
		*place = int32(n)
		c.fsTarget(toks[3], TypeI).ref = RefToVariable(place, true)
		return nil
	}
	typ, ref, err := c.place(src)
	if err != nil {
		return err
	}
	c.fsTarget(toks[3], typ).ref = ref
	return nil
}

// holds is the condition of an IF.
func (c *refCell) holds(toks []string) (bool, error) {
	if c.ranges && indexOf(toks, "IN") >= 0 {
		return c.expressions.logical(toks)
	}
	switch {
	case toks[1] == "IS":
		not := toks[2] == "NOT"
		what := toks[len(toks)-1]
		var ok bool
		if fs := c.fs[toks[0]]; fs != nil {
			ok = fs.ref.Bound()
		} else {
			typ, place, err := c.place(toks[0])
			if err != nil {
				return false, err
			}
			if typ.Kind == KindRef {
				r := place.Value().(DataRef)
				ok = map[string]bool{"BOUND": r.Bound(), "INITIAL": r.IsInitial()}[what]
			} else {
				ok = IsInitial(typ, place.Value())
			}
		}
		return ok != not, nil
	}
	op := indexOf(toks, "=")
	if op < 0 {
		op = max(indexOf(toks, "<>"), indexOf(toks, "<"), indexOf(toks, ">"))
	}
	if a, b := c.vars[toks[0]], c.vars[toks[op+1]]; a != nil && b != nil && a.typ.Kind == KindRef {
		eq, err := RefEqual(a.typ, (*a.place).(DataRef), b.typ, (*b.place).(DataRef))
		return eq == (toks[op] == "="), err
	}
	lt, lv, err := c.operand(toks[:op], nil)
	if err != nil {
		return false, err
	}
	rt, rv, err := c.operand(toks[op+1:], nil)
	if err != nil {
		return false, err
	}
	n, err := Compare(lt, lv, rt, rv)
	if err != nil {
		return false, err
	}
	return map[string]bool{"=": n == 0, "<>": n != 0, "<": n < 0, ">": n > 0}[toks[op]], nil
}

// loop is LOOP AT itab INTO dobj | ASSIGNING <fs> | REFERENCE INTO dref | TRANSPORTING NO FIELDS [USING KEY key]
// [FROM n] [TO n] [STEP n] [WHERE …] and its body.
func (c *refCell) loop(n loopNode) error {
	toks := n.toks
	var tab *Table
	var err error
	if toks[2] == "VALUE" {
		// LOOP AT VALUE type( … ): a table of its own
		end := closing(toks, 3)
		if tab, err = c.valueTable(toks[2 : end+1]); err != nil {
			return err
		}
		toks = append([]string{"LOOP", "AT", "t"}, toks[end+1:]...)
	} else if tab, err = c.table(toks[2]); err != nil {
		return err
	}
	row := tab.typ.Row
	var spec LoopSpec
	var to int32
	var hasTo bool
	var kind, target string
	for at := 3; at < len(toks); {
		switch toks[at] {
		case "USING":
			at += 3
		case "FROM":
			spec.From, spec.HasFrom = c.integer(toks[at+1]), true
			at += 2
		case "TO":
			to, hasTo = c.integer(toks[at+1]), true
			at += 2
		case "STEP":
			spec.Step, spec.HasStep = c.integer(toks[at+1]), true
			at += 2
		case "INTO", "ASSIGNING":
			kind, target = toks[at], toks[at+1]
			at += 2
		case "REFERENCE":
			kind, target = toks[at], toks[at+2]
			at += 3
		case "TRANSPORTING":
			kind = toks[at]
			at += 3
		case "WHERE":
			ch := &changeCell{t: c.t, tab: tab, row: row, toks: toks[at+1:], vars: c.hiddenVars(), all: c.vars}
			if wa := c.vars["w"]; wa != nil {
				// w-comp as an operand, evaluated once as the loop starts
				ch.wt, ch.wv = wa.typ, copyValue(*wa.place)
			}
			if spec.Where, err = ch.condition(); err != nil {
				return err
			}
			at = len(toks)
		default:
			c.t.Fatalf("LOOP addition %q", toks[at])
		}
	}
	l, err := TableLoopBy(tab, c.key(toks, tab), spec)
	if err != nil {
		return err
	}
	defer l.End()
	l.HoldsRow = kind == "ASSIGNING" || kind == "REFERENCE"
	if c.ranges && kind == "ASSIGNING" {
		// declared also where the loop has no pass
		c.fsTarget(target, row)
	}
	c.loops = append(c.loops, l)
	defer func() { c.loops = c.loops[:len(c.loops)-1] }()
	c.targets = append(c.targets, loopTarget{})
	defer func() { c.targets = c.targets[:len(c.targets)-1] }()
	first := !c.logged
	c.logged = true
	before := c.tabix
	for {
		ok, err := l.Next(to, hasTo)
		if err != nil {
			return err
		}
		if !ok {
			break
		}
		c.tabix = l.Tabix()
		pass := strconv.Itoa(int(c.tabix))
		switch kind {
		case "INTO":
			if fs := c.fs[target]; fs != nil {
				if err := fs.ref.Store(l.Row()); err != nil {
					return err
				}
				c.target(loopTarget{typ: fs.typ, value: fs.ref.Value, store: fs.ref.Store})
				break
			}
			v := c.vars[target]
			if m := refInlineData.FindStringSubmatch(target); m != nil {
				v = c.declare(m[1], row, Initial(row), false)
			}
			r, err := TableRowFrom(row, l.Row(), v.typ)
			if err != nil {
				return err
			}
			*v.place = moveValue(*v.place, r)
			pass += ":" + Notation(v.typ, r)
			c.target(loopTarget{typ: v.typ, value: func() any { return *v.place },
				store: func(x any) error { *v.place = moveValue(*v.place, x); return nil }})
		case "ASSIGNING":
			fs := c.fsTarget(target, row)
			fs.ref = RefToRow(l.CurrentRow())
			c.target(loopTarget{typ: row, value: fs.ref.Value})
			pass += ":" + Notation(row, l.Row())
		case "REFERENCE":
			v := c.refTarget(target, row)
			*v.place = RefToRow(l.CurrentRow())
			c.target(loopTarget{typ: v.typ, value: func() any { return *v.place }})
		}
		if c.levels {
			c.logLevel(strconv.Itoa(int(c.tabix)))
		}
		if first {
			c.passes = append(c.passes, pass)
		}
		f, err := c.run(n.body)
		if err != nil {
			return err
		}
		if f == flowExit {
			break
		}
	}
	c.subrc, c.tabix = l.Subrc(), before
	return nil
}

// read is READ TABLE itab INDEX n [USING KEY key] | FROM wa [USING KEY key] | WITH [TABLE] KEY [key COMPONENTS]
// c1 = v1 …, and INTO wa or DATA(wa), ASSIGNING <fs> [ELSE UNASSIGN], REFERENCE INTO dref or TRANSPORTING NO FIELDS, in
// either order.
func (c *refCell) read(toks []string) error {
	tab, err := c.table(toks[2])
	if err != nil {
		return err
	}
	row := tab.typ.Row
	var res ReadResult
	switch with := indexOf(toks, "WITH"); {
	case indexOf(toks, "INDEX") >= 0:
		res = TableFindIndexBy(tab, c.key(toks, tab), c.integer(toks[indexOf(toks, "INDEX")+1]))
	case with < 0:
		wa, err := c.row(toks[indexOf(toks, "FROM")+1], tab)
		if err != nil {
			return err
		}
		res = TableFindFromBy(tab, c.key(toks, tab), wa)
	default:
		at, key := indexOf(toks, "KEY")+1, 0
		if toks[at+1] != "=" {
			key = keyNumber(c.t, tab, toks[at], c.current(tab))
			at += 2 // key COMPONENTS
		}
		var cs []FreeComponent
		var values []any
		for ; at+2 < len(toks) && toks[at+1] == "="; at += 3 {
			path := KeyPaths(row, toks[at])[0]
			ct, _ := keyPart(row, Initial(row), path)
			lt, lv, _, err := c.single(toks[at+2 : at+3])
			if err != nil {
				return err
			}
			v, err := TableOperandStore(tab, lt, lv, ct)
			if err != nil {
				return err
			}
			cs, values = append(cs, FreeComponent{Path: path}), append(values, v)
		}
		if toks[with+1] == "TABLE" {
			keyed, _ := keyValues(tab.typ.KeyByNumber(key), cs, values)
			res = TableFindKeyBy(tab, key, keyed)
		} else {
			res = TableFindFreeBy(tab, key, cs, values)
		}
	}
	c.subrc, c.tabix = res.Subrc, res.Tabix
	var r *Row
	if res.At >= 0 {
		r = tab.RowAt(res.At + 1)
	}
	switch {
	case indexOf(toks, "ASSIGNING") >= 0:
		fs := c.fsTarget(toks[indexOf(toks, "ASSIGNING")+1], row)
		switch {
		case r != nil:
			fs.ref = RefToRow(r)
		case indexOf(toks, "UNASSIGN") >= 0:
			fs.ref = DataRef{}
		}
	case indexOf(toks, "REFERENCE") >= 0:
		v := c.refTarget(toks[indexOf(toks, "REFERENCE")+2], row)
		if r != nil {
			*v.place = RefToRow(r)
		}
	case indexOf(toks, "INTO") >= 0:
		v := c.vars[toks[indexOf(toks, "INTO")+1]]
		if m := refInlineData.FindStringSubmatch(toks[indexOf(toks, "INTO")+1]); m != nil {
			v = c.declare(m[1], row, Initial(row), false)
		}
		if r != nil {
			*v.place = moveValue(*v.place, r.Value)
		}
	}
	return nil
}

// change is MODIFY and DELETE by the runner of itab_change.tsv, sy-tabix put in as a number, the table put in as t and a
// field symbol as the work area as w.
func (c *refCell) change(toks []string) error {
	at := 1
	switch toks[1] {
	case "TABLE":
		at = 2
	case "ADJACENT":
		at = 4
	}
	tab, err := c.table(toks[at])
	if err != nil {
		return err
	}
	toks = slices.Clone(toks)
	toks[at] = "t"
	ch := &changeCell{t: c.t, tab: tab, row: tab.typ.Row, loop: c.current(tab), vars: c.hiddenVars(), all: c.vars}
	if w := c.vars["w"]; w != nil {
		ch.wt, ch.wv = w.typ, *w.place
	}
	for _, tok := range toks {
		switch {
		case tok == "sy-tabix":
			tok = strconv.Itoa(int(c.tabix))
		case c.fs[tok] != nil || strings.HasPrefix(tok, hiddenName):
			typ, ref, err := c.place(tok)
			if err != nil {
				return err
			}
			ch.wt, ch.wv, tok = typ, ref.Value(), "w"
		}
		ch.toks = append(ch.toks, tok)
	}
	c.subrc, err = ch.run()
	return err
}
