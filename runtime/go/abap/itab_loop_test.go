package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of LOOP AT, from testdata/itab_loop.tsv (its header explains the format), run on the generic path. The
// code of a cell is interpreted statement by statement: the LOOP itself, and in its body the statements the cells use
// (assignments to x and w, IF, EXIT, CONTINUE, APPEND, INSERT, MODIFY, DELETE, CLEAR, FREE, a move into t and a nested
// LOOP); the forms of MODIFY and DELETE with their own additions go to the runner of itab_change.tsv.

func TestItabLoopTable(t *testing.T) {
	types := cellFileTypes(t, "itab_loop.tsv")
	runTable(t, "itab_loop.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		tt := cellFileType(t, types, cols[1])
		c := &loopCell{t: t, types: types, tt: tt, tab: cellFileValue(t, tt, cols[2]).(*Table), row: tt.Table.Row}
		if cols[3] != "" {
			c.wt, c.hasW = cellFileType(t, types, cols[3]), true
			c.wv = cellFileValue(t, c.wt, cols[4])
		}
		code := c.parse(loopStatements(cols[0]))
		subrc, tabix := int32(99), int32(99)
		_, err := c.run(code, &subrc, &tabix)
		checkValue(t, tt, c.tab)
		if err != nil {
			return describe(err)
		}
		out := fmt.Sprintf("passes=<%s> t=%s", strings.Join(c.passes, " "), Notation(tt, c.tab))
		if c.hasW {
			out += " w=" + Notation(c.wt, c.wv)
		}
		return fmt.Sprintf("%s sy-subrc=%d sy-tabix=%d", out, subrc, tabix)
	})
}

// loopStatements is the statements of code, each as its tokens without the period.
func loopStatements(code string) [][]string {
	var out [][]string
	var cur []string
	for _, tok := range readTokens.FindAllString(code, -1) {
		if !strings.HasPrefix(tok, "'") && !strings.HasPrefix(tok, "`") && strings.HasSuffix(tok, ".") {
			if tok != "." {
				cur = append(cur, strings.TrimSuffix(tok, "."))
			}
			out, cur = append(out, cur), nil
			continue
		}
		cur = append(cur, tok)
	}
	return out
}

// loopNode is a statement of the code; a LOOP or an IF with the statements of its body.
type loopNode struct {
	toks []string
	body []loopNode
}

// parse groups the statements into LOOP … ENDLOOP and IF … ENDIF blocks.
func (c *loopCell) parse(stmts [][]string) []loopNode {
	var nodes []loopNode
	for len(stmts) > 0 {
		var n loopNode
		n, stmts = c.block(stmts)
		nodes = append(nodes, n)
	}
	return nodes
}

func (c *loopCell) block(stmts [][]string) (loopNode, [][]string) {
	n := loopNode{toks: stmts[0]}
	stmts = stmts[1:]
	end := map[string]string{"LOOP": "ENDLOOP", "IF": "ENDIF"}[n.toks[0]]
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

// loopCell is a cell of itab_loop.tsv: the table t, the work area w, the variable x, the loops running and the log
// of the passes of the first one.
type loopCell struct {
	t      *testing.T
	types  map[string]Type
	tt     Type
	tab    *Table
	row    Type
	wt     Type
	wv     any
	hasW   bool
	x      int32
	tabix  int32 // sy-tabix
	loops  []*Loop
	logged bool
	passes []string
}

// run runs the statements, with sy-subrc and sy-tabix as the program has them.
func (c *loopCell) run(nodes []loopNode, subrc, tabix *int32) (flow, error) {
	for _, n := range nodes {
		f, err := c.statement(n, subrc, tabix)
		if err != nil || f != flowNext {
			return f, err
		}
	}
	return flowNext, nil
}

func (c *loopCell) statement(n loopNode, subrc, tabix *int32) (flow, error) {
	toks := n.toks
	c.tabix = *tabix
	switch {
	case toks[0] == "LOOP":
		return flowNext, c.loop(n, subrc, tabix)
	case toks[0] == "IF":
		if c.holds(toks[1:]) {
			return c.run(n.body, subrc, tabix)
		}
		return flowNext, nil
	case toks[0] == "EXIT":
		return flowExit, nil
	case toks[0] == "CONTINUE":
		return flowContinue, nil
	case toks[0] == "x" && toks[1] == "=":
		c.x = c.integer(toks[2:])
		return flowNext, nil
	case toks[0] == "w" && toks[1] == "=":
		// w = w + 10, w of type i
		c.wv = c.integer(toks[2:])
		return flowNext, nil
	case strings.HasPrefix(toks[0], "w-") && toks[1] == "=":
		path := KeyPaths(c.wt, toks[0][2:])[0]
		pt, _ := keyPart(c.wt, c.wv, path)
		lt, lv := c.literal(toks[2])
		v, err := StatementStore(lt, lv, pt)
		if err != nil {
			return flowNext, err
		}
		c.wv = setPart(c.wv, path, v)
		return flowNext, nil
	case toks[0] == "CLEAR" || toks[0] == "FREE":
		return flowNext, ClearTable(c.tab)
	case toks[0] == "SORT":
		return flowNext, sortStatement(c.t, c.tab, toks)
	case toks[0] == "t" && toks[1] == "=":
		return flowNext, MoveTable(c.tab, c.valueTable(c.tt, toks[2:]))
	case toks[0] == "APPEND":
		var row any
		switch {
		case toks[1] == "INITIAL":
			row = Initial(c.row)
		default:
			st, sv := c.literal(toks[1])
			var err error
			if row, err = TableRowFrom(st, sv, c.row); err != nil {
				return flowNext, err
			}
		}
		n, err := TableAppendRows(c.tab, []any{copyValue(row)}, false)
		*tabix = n
		return flowNext, err
	case toks[0] == "INSERT":
		return flowNext, c.insert(toks, subrc)
	case toks[0] == "MODIFY" && len(toks) >= 4 && toks[2] == "FROM" && !contains(toks, "INDEX") && !contains(toks, "WHERE"):
		ch := c.change(toks)
		ch.at = 3
		wa, err := ch.workArea()
		if err != nil {
			return flowNext, err
		}
		comps := ch.transporting()
		if comps == nil && ch.isW {
			if wa, err = TableRowFrom(c.wt, wa, c.row); err != nil {
				return flowNext, err
			}
		}
		*subrc, err = TableModifyCurrent(c.tab, c.current(), wa, comps)
		return flowNext, err
	case toks[0] == "DELETE" && len(toks) == 2:
		var err error
		*subrc, err = TableDeleteCurrent(c.tab, c.current())
		return flowNext, err
	case toks[0] == "MODIFY" || toks[0] == "DELETE":
		var err error
		*subrc, err = c.change(toks).run()
		return flowNext, err
	}
	c.t.Fatalf("statement %q", strings.Join(toks, " "))
	return flowNext, nil
}

// loop runs a LOOP AT and its body, the passes of the first LOOP of the code logged.
func (c *loopCell) loop(n loopNode, subrc, tabix *int32) error {
	toks := n.toks
	tab := c.tab
	at := 2
	if toks[2] == "VALUE" {
		end := closing(toks, at+1)
		tab = c.valueTable(c.tt, toks[at:end+1])
		at = end + 1
	} else {
		at++ // t
	}
	into := ""
	var spec LoopSpec
	var to func() int32
	for at < len(toks) {
		switch toks[at] {
		case "INTO":
			into, at = toks[at+1], at+2
		case "TRANSPORTING":
			at += 3
		case "FROM", "TO", "STEP":
			kw := toks[at]
			end := at + 1
			for end < len(toks) && !contains([]string{"FROM", "TO", "STEP", "WHERE", "INTO"}, toks[end]) {
				end++
			}
			operand := toks[at+1 : end]
			at = end
			switch kw {
			case "FROM":
				spec.From, spec.HasFrom = c.integer(operand), true
			case "STEP":
				spec.Step, spec.HasStep = c.integer(operand), true
			case "TO":
				to = func() int32 { return c.integer(operand) }
			}
		case "WHERE":
			ch := c.change(c.substituteX(toks[at+1:]))
			if tab != c.tab {
				ch.tab = tab
			}
			where, err := ch.condition()
			if err != nil {
				return err
			}
			spec.Where = where
			at = len(toks)
		default:
			c.t.Fatalf("LOOP addition %q", toks[at])
		}
	}
	l, err := TableLoop(tab, spec)
	if err != nil {
		return err
	}
	defer l.End()
	first := !c.logged
	c.logged = true
	before := *tabix
	c.loops = append(c.loops, l)
	defer func() { c.loops = c.loops[:len(c.loops)-1] }()
	for {
		var limit int32
		if to != nil {
			limit = to()
		}
		ok, err := l.Next(limit, to != nil)
		if err != nil {
			return err
		}
		if !ok {
			break
		}
		*tabix = l.Tabix()
		switch into {
		case "w":
			if c.wv, err = TableRowFrom(tab.typ.Row, l.Row(), c.wt); err != nil {
				return err
			}
		case "x":
			c.x = l.Row().(int32)
		}
		if first {
			pass := strconv.Itoa(int(*tabix))
			if c.hasW {
				pass += ":" + Notation(c.wt, c.wv)
			}
			c.passes = append(c.passes, pass)
			if len(c.passes) > 30 {
				c.t.Fatalf("more than 30 passes")
			}
		}
		f, err := c.run(n.body, subrc, tabix)
		if err != nil {
			return err
		}
		if f == flowExit {
			break
		}
	}
	*subrc, *tabix = l.Subrc(), before
	return nil
}

// current is the innermost loop over t, nil outside one.
func (c *loopCell) current() *Loop {
	for i := len(c.loops) - 1; i >= 0; i-- {
		if c.loops[i].table == c.tab {
			return c.loops[i]
		}
	}
	return nil
}

// insert is INSERT … INTO t INDEX n, INSERT … INTO t (the short form) and INSERT … INTO TABLE t.
func (c *loopCell) insert(toks []string, subrc *int32) error {
	into := indexOf(toks, "INTO")
	var rows []any
	block := toks[1] == "LINES"
	switch {
	case block:
		rows = c.valueTable(c.tt, toks[3:into]).Values()
	case toks[1] == "VALUE":
		rows = []any{c.valueRow(toks[1:into])}
	default:
		st, sv := c.literal(toks[1])
		r, err := TableRowFrom(st, sv, c.row)
		if err != nil {
			return err
		}
		rows = []any{r}
	}
	var err error
	switch rest := toks[into+1:]; {
	case rest[0] == "TABLE":
		*subrc, err = TableInsert(c.tt, c.tab, rows[0])
	case len(rest) == 1:
		*subrc, err = TableInsertCurrent(c.tab, c.current(), rows, block)
	default:
		*subrc, err = TableInsertIndex(c.tab, rows, c.integer(rest[2:]), block)
	}
	return err
}

// change is the runner of itab_change.tsv for a MODIFY or a DELETE, sy-tabix and x as numbers.
func (c *loopCell) change(toks []string) *changeCell {
	return &changeCell{t: c.t, tab: c.tab, row: c.row, wt: c.wt, wv: c.wv, toks: c.substituteX(toks)}
}

// substituteX puts the values of x and sy-tabix in place of their names.
func (c *loopCell) substituteX(toks []string) []string {
	out := make([]string, len(toks))
	for i, tok := range toks {
		switch tok {
		case "x":
			tok = strconv.Itoa(int(c.x))
		case "sy-tabix":
			tok = strconv.Itoa(int(c.tabix))
		}
		out[i] = tok
	}
	return out
}

// holds is the condition of an IF: sy-tabix, w, a component of w, compared with = to a literal.
func (c *loopCell) holds(toks []string) bool {
	var lt Type
	var lv any
	switch {
	case toks[0] == "sy-tabix":
		lt, lv = TypeI, c.tabix
	case toks[0] == "w":
		lt, lv = c.wt, c.wv
	case strings.HasPrefix(toks[0], "w-"):
		lt, lv = keyPart(c.wt, c.wv, KeyPaths(c.wt, toks[0][2:])[0])
	default:
		c.t.Fatalf("IF %q", strings.Join(toks, " "))
	}
	if toks[1] != "=" {
		c.t.Fatalf("IF operator %q", toks[1])
	}
	rt, rv := c.literal(toks[2])
	n, err := Compare(lt, lv, rt, rv)
	if err != nil {
		c.t.Fatal(err)
	}
	return n == 0
}

// integer is an operand of type i: an integer, x, sy-tabix, -n, or two of them joined by + or -.
func (c *loopCell) integer(toks []string) int32 {
	single := func(tok string) int32 {
		switch tok {
		case "x":
			return c.x
		case "sy-tabix":
			return c.tabix
		case "w":
			return c.wv.(int32)
		}
		n, err := strconv.Atoi(tok)
		if err != nil {
			c.t.Fatalf("operand %q", tok)
		}
		return int32(n)
	}
	v := single(toks[0])
	for i := 1; i+1 < len(toks); i += 2 {
		switch toks[i] {
		case "+":
			v += single(toks[i+1])
		case "-":
			v -= single(toks[i+1])
		default:
			c.t.Fatalf("operator %q", toks[i])
		}
	}
	return v
}

// literal is a text literal, an integer or w, with its type.
func (c *loopCell) literal(tok string) (Type, any) {
	switch {
	case tok == "w":
		return c.wt, c.wv
	case strings.HasPrefix(tok, "'"):
		lt := TypeC(max(len(tok)-2, 1))
		return lt, cellFileValue(c.t, lt, "["+tok[1:len(tok)-1]+"]")
	}
	return TypeI, c.integer([]string{tok})
}

// loopRows matches the rows of VALUE t( ( n ) ( n ) … ) and VALUE #( ( n ) … ), integers only.
var loopRows = regexp.MustCompile(`\( (-?\d+) \)`)

// valueTable is VALUE ti( ( n ) … ) or VALUE #( ( n ) … ) as a table of type tt (ti where the expression names it).
func (c *loopCell) valueTable(tt Type, toks []string) *Table {
	if name := strings.TrimSuffix(toks[1], "("); name != "#" {
		tt = cellFileType(c.t, c.types, name)
	}
	var rows []string
	for _, m := range loopRows.FindAllStringSubmatch(strings.Join(toks[1:], " "), -1) {
		rows = append(rows, m[1])
	}
	return cellFileValue(c.t, tt, "<"+strings.Join(rows, " ")+">").(*Table)
}

// valueRow is VALUE #( comp = literal … ) as a row of the row type.
func (c *loopCell) valueRow(toks []string) any {
	row := Initial(c.row)
	for i := 2; i+2 < len(toks); i += 3 {
		path := KeyPaths(c.row, toks[i])[0]
		pt, _ := keyPart(c.row, row, path)
		lt, lv := c.literal(toks[i+2])
		v, err := StatementStore(lt, lv, pt)
		if err != nil {
			c.t.Fatal(err)
		}
		row = setPart(row, path, v)
	}
	return row
}

// closing is the index of the token that closes the parenthesis toks[open] opens.
func closing(toks []string, open int) int {
	depth := 0
	for i := open; i < len(toks); i++ {
		switch {
		case strings.HasSuffix(toks[i], "("):
			depth++
		case toks[i] == ")":
			if depth--; depth == 0 {
				return i
			}
		}
	}
	return len(toks) - 1
}

// setPart is v, a structure, with the component at path set to x; v itself is not changed.
func setPart(v any, path []int, x any) any {
	if len(path) == 0 {
		return x
	}
	s := CopyStruct(v.(Struct))
	s[path[0]] = setPart(s[path[0]], path[1:], x)
	return s
}

func contains(toks []string, s string) bool { return indexOf(toks, s) >= 0 }

func indexOf(toks []string, s string) int {
	for i, t := range toks {
		if t == s {
			return i
		}
	}
	return -1
}
