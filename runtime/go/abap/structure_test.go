package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of structures and internal tables, from testdata/structure.tsv and testdata/itab.tsv (their headers
// explain the format), run on the runtime's functions as the compiler's generic path calls them: a move copies
// (Convert), CLEAR gives the initial value, a component is read and written in its Struct, and the table statements
// are the functions of table.go. A small interpreter runs the statements of a cell, LOOP and IF with their bodies.

func TestStructureTable(t *testing.T) { runTable(t, "structure.tsv", 3, 1, tableStatementsCell) }

func TestItabTable(t *testing.T) { runTable(t, "itab.tsv", 3, 1, tableStatementsCell) }

// The types of the cells.
var (
	// cellS is the type s: k TYPE string, n TYPE i, f TYPE abap_bool.
	cellS = Structure(
		Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI}, Component{Name: "f", Type: TypeC(1)})
	cellStd  = StandardTable(cellS)
	cellStrs = StandardTable(TypeString)
	cellUk   = SortedTable(cellS, true, "k")
	cellDs   = Structure(Component{Name: "k", Type: TypeString}, Component{Name: "t", Type: cellStd},
		Component{Name: "l", Type: cellStrs}, Component{Name: "u", Type: cellUk})
	// cellNs is the type ns: k TYPE string, s TYPE s, n TYPE i; cellDn the type dn: k TYPE string, d TYPE ds.
	cellNs = Structure(Component{Name: "k", Type: TypeString}, Component{Name: "s", Type: cellS},
		Component{Name: "n", Type: TypeI})
	cellDn = Structure(Component{Name: "k", Type: TypeString}, Component{Name: "d", Type: cellDs})
	// cellGs is the type gs: k TYPE string, INCLUDE TYPE s AS g RENAMING WITH SUFFIX _g, n TYPE i; the group g spans
	// k_g, n_g and f_g.
	cellGs = Type{Kind: KindStruct, Struct: &StructType{
		Components: []Component{{Name: "k", Type: TypeString}, {Name: "k_g", Type: TypeString}, {Name: "n_g", Type: TypeI},
			{Name: "f_g", Type: TypeC(1)}, {Name: "n", Type: TypeI}},
		Groups: []Group{{Name: "g", First: 1, Count: 3, Suffix: "_g"}}}}
	cellTypes = map[string]Type{
		"i": TypeI, "string": TypeString, "s": cellS, "std": cellStd, "strs": cellStrs, "ds": cellDs,
		"ns": cellNs, "dn": cellDn, "gs": cellGs,
		"uk": cellUk, "nk": SortedTable(cellS, false, "k"), "un": SortedTable(cellS, true, "n"),
		"nn": SortedTable(cellS, false, "n"), "ukn": SortedTable(cellS, true, "k", "n"),
		"nkn": SortedTable(cellS, false, "n", "k"),
	}
)

// structureData is a data object of a cell.
type structureData struct {
	t Type
	v any
}

// cellRun is the state of a cell while its statements run: the data objects and sy-subrc.
type cellRun struct {
	t     *testing.T
	data  map[string]*structureData
	subrc int32
}

// flow is how a statement ends: normally, or with EXIT or CONTINUE, which leave the bodies up to the next LOOP.
type flow int

const (
	flowNext flow = iota
	flowExit
	flowContinue
)

// statements, operands, expected
func tableStatementsCell(t *testing.T, cols []string, want string) string {
	r := &cellRun{t: t, data: map[string]*structureData{}, subrc: 99}
	var names []string
	for _, op := range splitOperands(cols[1]) {
		m := structureOperand.FindStringSubmatch(op)
		if m == nil {
			panic(fmt.Sprintf("operand %q", op))
		}
		typ, ok := cellTypes[m[2]]
		if !ok {
			panic(fmt.Sprintf("operand %q: type %s", op, m[2]))
		}
		r.data[m[1]] = &structureData{t: typ, v: parseCellValue(typ, m[3])}
		names = append(names, m[1])
	}
	r.run(splitStatements(cols[0]))
	var out []string
	values := make([]any, len(names))
	for i, name := range names {
		values[i] = r.data[name].v
	}
	if err := CheckDisjoint(values...); err != nil {
		t.Errorf("invariant broken: %v", err)
	}
	for _, name := range names {
		d := r.data[name]
		checkValue(t, d.t, d.v)
		out = append(out, name+"="+Notation(d.t, d.v))
	}
	if strings.Contains(want, " sy-subrc=") {
		out = append(out, fmt.Sprintf("sy-subrc=%d", r.subrc))
	}
	return strings.Join(out, " ")
}

// splitOperands are the items of a column or of a value: separated by blanks outside brackets, the text in square
// brackets taken as it is.
func splitOperands(column string) []string {
	var out []string
	depth, start := 0, 0
	for i := 0; i < len(column); i++ {
		switch column[i] {
		case '[':
			i += strings.IndexByte(column[i:], ']')
		case '{', '<':
			depth++
		case '}', '>':
			depth--
		case ' ':
			if depth == 0 {
				out = append(out, column[start:i])
				start = i + 1
			}
		}
	}
	return append(out, column[start:])
}

// splitStatements are the statements of a cell, without their periods; a period inside a literal does not end one.
func splitStatements(column string) []string {
	var out []string
	quoted, start := false, 0
	for i, r := range column {
		switch {
		case r == '`':
			quoted = !quoted
		case r == '.' && !quoted:
			out = append(out, strings.TrimSpace(column[start:i]))
			start = i + 1
		}
	}
	return out
}

var structureOperand = regexp.MustCompile(`^(\w+)=(\w+)(.*)$`)

// parseCellValue is a value of the cells: an i as 5 or [5], text as [text], a structure as {items}, a table as
// <rows>. A standard table is filled with APPEND from the first row, a sorted one with INSERT from the last.
func parseCellValue(typ Type, text string) any {
	switch typ.Kind {
	case KindI:
		n, err := strconv.ParseInt(strings.Trim(text, "[]"), 10, 32)
		if err != nil {
			panic(err)
		}
		return int32(n)
	case KindString:
		return FromUTF8(unwrap(text, "[", "]"))
	case KindC:
		return textLeft(FromUTF8(unwrap(text, "[", "]")), typ.Length, ' ')
	case KindStruct:
		items := splitItems(unwrap(text, "{", "}"))
		if len(items) != len(typ.Struct.Components) {
			panic(fmt.Sprintf("structure %q: %d values for %d components", text, len(items), len(typ.Struct.Components)))
		}
		s := make(Struct, len(items))
		for i, c := range typ.Struct.Components {
			s[i] = parseCellValue(c.Type, items[i])
		}
		return s
	case KindTable:
		items := splitItems(unwrap(text, "<", ">"))
		tab := NewTable(typ)
		if typ.Table.Kind == KindStandard {
			for _, item := range items {
				TableAppend(tab, parseCellValue(typ.Table.Row, item))
			}
			return tab
		}
		for i := len(items) - 1; i >= 0; i-- {
			if must(TableInsert(typ, tab, parseCellValue(typ.Table.Row, items[i]))) != 0 {
				panic(fmt.Sprintf("table %q: a key twice", text))
			}
		}
		return tab
	}
	panic(fmt.Sprintf("a value of type %v", typ))
}

// unwrap is text without its opening and closing bracket.
func unwrap(text, open, close string) string {
	if !strings.HasPrefix(text, open) || !strings.HasSuffix(text, close) {
		panic(fmt.Sprintf("%q is not in %s%s", text, open, close))
	}
	return text[len(open) : len(text)-len(close)]
}

// splitItems are the items of a structure or a table, none for empty text.
func splitItems(text string) []string {
	if text == "" {
		return nil
	}
	return splitOperands(text)
}

var (
	clearStatement      = regexp.MustCompile(`^(?:CLEAR|FREE) (\S+)$`)
	moveStatement       = regexp.MustCompile(`^(\S+) = (.+)$`)
	appendStatement     = regexp.MustCompile(`^APPEND (\S+) TO (\S+)$`)
	insertStatement     = regexp.MustCompile(`^INSERT (\S+) INTO TABLE (\S+)$`)
	readStatement       = regexp.MustCompile(`^READ TABLE (\S+) (?:INTO (\S+)|TRANSPORTING NO FIELDS) (?:INDEX (\S+)|WITH TABLE KEY (.+))$`)
	modifyStatement     = regexp.MustCompile(`^MODIFY (\S+) FROM (\S+) INDEX (\S+)$`)
	deleteStatement     = regexp.MustCompile(`^DELETE (\S+) INDEX (\S+)$`)
	loopStatement       = regexp.MustCompile(`^LOOP AT (\S+) INTO (\S+)(?: FROM (\S+))?$`)
	splitTableStatement = regexp.MustCompile(`^SPLIT (\S+) AT (\S+) INTO TABLE (\S+)$`)
	keyAssignment       = regexp.MustCompile(`(\w+) = (\S+)`)
	ifStatement         = regexp.MustCompile(`^IF (.+) (=|<) (.+)$`)
	linesSource         = regexp.MustCompile(`^lines\( (\S+) \)$`)
	concatSource        = regexp.MustCompile(`^concat_lines_of\( table = (\S+) sep = (\S+) \)$`)
)

// run runs statements up to their end or to an EXIT or CONTINUE, which it returns.
func (r *cellRun) run(stmts []string) flow {
	for i := 0; i < len(stmts); i++ {
		stmt := stmts[i]
		switch {
		case stmt == "EXIT":
			return flowExit
		case stmt == "CONTINUE":
			return flowContinue
		case strings.HasPrefix(stmt, "LOOP AT "):
			end := blockEnd(stmts, i, "LOOP AT ", "ENDLOOP")
			r.loop(loopStatement.FindStringSubmatch(stmt), stmts[i+1:end])
			i = end
		case strings.HasPrefix(stmt, "IF "):
			end := blockEnd(stmts, i, "IF ", "ENDIF")
			if r.condition(ifStatement.FindStringSubmatch(stmt)) {
				if f := r.run(stmts[i+1 : end]); f != flowNext {
					return f
				}
			}
			i = end
		default:
			r.statement(stmt)
		}
	}
	return flowNext
}

// blockEnd is the position of the statement that ends the block opened at stmts[start].
func blockEnd(stmts []string, start int, open, close string) int {
	depth := 0
	for i := start; i < len(stmts); i++ {
		switch {
		case strings.HasPrefix(stmts[i], open):
			depth++
		case stmts[i] == close:
			if depth--; depth == 0 {
				return i
			}
		}
	}
	panic(fmt.Sprintf("no %s", close))
}

// loop is LOOP AT t INTO w [FROM n] with its body: rows up to the current last one, sy-subrc 0 after a pass, else 4.
func (r *cellRun) loop(m []string, body []string) {
	typ, v, _ := r.place(m[1])
	wt, _, set := r.place(m[2])
	from := int32(1)
	if m[3] != "" {
		from = r.index(m[3])
	}
	tab := v.(*Table)
	passes := false
	for i := TableLoopFrom(from); i <= int(Lines(tab)); i++ {
		passes = true
		set(r.convert(typ.Table.Row, TableRow(tab, i), wt))
		if r.run(body) == flowExit {
			break
		}
	}
	r.subrc = 4
	if passes {
		r.subrc = 0
	}
}

// condition is a comparison a = b or a < b of i operands.
func (r *cellRun) condition(m []string) bool {
	at, a := r.source(m[1])
	bt, b := r.source(m[3])
	if at.Kind != KindI || bt.Kind != KindI {
		r.t.Fatalf("IF %s: other than i", m[0])
	}
	if m[2] == "=" {
		return a.(int32) == b.(int32)
	}
	return a.(int32) < b.(int32)
}

// statement runs one statement other than LOOP, IF, EXIT and CONTINUE.
func (r *cellRun) statement(stmt string) {
	if m := clearStatement.FindStringSubmatch(stmt); m != nil {
		typ, _, set := r.place(m[1])
		set(Initial(typ))
		return
	}
	if m := appendStatement.FindStringSubmatch(stmt); m != nil {
		typ, tab := r.table(m[2])
		st, v := r.source(m[1])
		TableAppend(tab, r.convert(st, v, typ.Table.Row))
		return
	}
	if m := insertStatement.FindStringSubmatch(stmt); m != nil {
		typ, tab := r.table(m[2])
		st, v := r.source(m[1])
		r.subrc = must(TableInsert(typ, tab, r.convert(st, v, typ.Table.Row)))
		return
	}
	if m := readStatement.FindStringSubmatch(stmt); m != nil {
		r.read(m)
		return
	}
	if m := modifyStatement.FindStringSubmatch(stmt); m != nil {
		typ, tab := r.table(m[1])
		st, v := r.source(m[2])
		r.subrc = must(TableModify(tab, r.convert(st, v, typ.Table.Row), r.index(m[3])))
		return
	}
	if m := deleteStatement.FindStringSubmatch(stmt); m != nil {
		_, tab := r.table(m[1])
		r.subrc = must(TableDelete(tab, r.index(m[2])))
		return
	}
	if m := splitTableStatement.FindStringSubmatch(stmt); m != nil {
		_, s := r.text(m[1])
		_, sep := r.text(m[2])
		_, tab := r.table(m[3])
		r.subrc = must(SplitIntoTable(s, sep, false, false, tab))
		return
	}
	if m := moveStatement.FindStringSubmatch(stmt); m != nil {
		dst, _, set := r.place(m[1])
		st, v := r.source(m[2])
		set(r.convert(st, v, dst))
		return
	}
	r.t.Fatalf("statement %q", stmt)
}

// read is READ TABLE t INTO w|TRANSPORTING NO FIELDS INDEX n|WITH TABLE KEY k = v ….
func (r *cellRun) read(m []string) {
	typ, tab := r.table(m[1])
	var row any
	if m[3] != "" {
		row, r.subrc = TableReadIndex(tab, r.index(m[3]))
	} else {
		key := make([]any, len(typ.Table.Primary.Components))
		for _, km := range keyAssignment.FindAllStringSubmatch(m[4], -1) {
			found := false
			for i, c := range typ.Table.Primary.Components {
				if comp := typ.Table.Row.Struct.Components[c[0]]; comp.Name == km[1] {
					st, v := r.source(km[2])
					key[i], found = r.convert(st, v, comp.Type), true
				}
			}
			if !found {
				r.t.Fatalf("%s: %s is no key component", m[0], km[1])
			}
		}
		row, r.subrc = TableReadKey(typ, tab, key)
	}
	if m[2] != "" && r.subrc == 0 {
		wt, _, set := r.place(m[2])
		set(r.convert(typ.Table.Row, row, wt))
	}
}

// must is a result of a table statement, its runtime error raised.
func must(subrc int32, err error) int32 {
	if err != nil {
		panic(err)
	}
	return subrc
}

// convert is a move of v from type src to type dst.
func (r *cellRun) convert(src Type, v any, dst Type) any {
	res, err := Convert(src, v, dst)
	if err != nil {
		panic(err)
	}
	return res
}

// index is an operand of INDEX or FROM, as an i.
func (r *cellRun) index(text string) int32 {
	st, v := r.source(text)
	return r.convert(st, v, TypeI).(int32)
}

// text is an operand of type string.
func (r *cellRun) text(name string) (Type, string) {
	typ, v := r.source(name)
	if typ.Kind != KindString {
		r.t.Fatalf("%s is no string", name)
	}
	return typ, v.(string)
}

// table is a table operand: its type and value.
func (r *cellRun) table(name string) (Type, *Table) {
	typ, v, _ := r.place(name)
	if typ.Kind != KindTable {
		r.t.Fatalf("%s is no table", name)
	}
	return typ, v.(*Table)
}

// source is a source of the statements: a data object, a component, a string or integer literal, abap_true or
// abap_false, lines( t ), concat_lines_of( ), a sum of i operands or a chain of strings with &&.
func (r *cellRun) source(text string) (Type, any) {
	if parts := strings.Split(text, " && "); len(parts) > 1 {
		values := make([]string, len(parts))
		for i, p := range parts {
			_, values[i] = r.text(p)
		}
		return TypeString, Concatenate(values, "")
	}
	if parts := strings.Split(text, " + "); len(parts) > 1 {
		sum := int32(0)
		for _, p := range parts {
			sum += r.index(p)
		}
		return TypeI, sum
	}
	if m := linesSource.FindStringSubmatch(text); m != nil {
		_, tab := r.table(m[1])
		return TypeI, Lines(tab)
	}
	if m := concatSource.FindStringSubmatch(text); m != nil {
		_, tab := r.table(m[1])
		_, sep := r.text(m[2])
		return TypeString, ConcatLinesOf(tab, sep)
	}
	switch {
	case strings.HasPrefix(text, "`"):
		return TypeString, FromUTF8(strings.Trim(text, "`"))
	case text == "abap_true":
		return TypeC(1), FromUTF8("X")
	case text == "abap_false":
		return TypeC(1), FromUTF8(" ")
	}
	if n, err := strconv.ParseInt(text, 10, 32); err == nil {
		return TypeI, int32(n)
	}
	typ, v, _ := r.place(text)
	return typ, v
}

// place is the type and value of a data object or a component, a-s-k of a nested structure included, and a function
// that writes it.
func (r *cellRun) place(name string) (Type, any, func(any)) {
	path := strings.Split(name, "-")
	d := r.data[path[0]]
	if d == nil {
		r.t.Fatalf("no data object %s", path[0])
	}
	if len(path) == 1 {
		// a move writes into the storage of a structure or a table (docs/spec/storage.md, "Storage that stays")
		return d.t, d.v, func(v any) { d.v = moveValue(d.v, v) }
	}
	typ, v := d.t, d.v
	var set func(any)
	for _, component := range path[1:] {
		found := false
		for i, c := range typ.Struct.Components {
			if c.Name == component {
				s := v.(Struct)
				typ, v, set, found = c.Type, s[i], func(x any) { s[i] = moveValue(s[i], x) }, true
				break
			}
		}
		// a group has no storage: a view of the components it spans, which a move writes
		if !found {
			for _, g := range typ.Struct.Groups {
				if g.Name == component {
					view := v.(Struct)[g.First : g.First+g.Count : g.First+g.Count]
					typ, v, set, found = GroupType(typ, g), view, func(x any) { MoveStruct(view, x.(Struct)) }, true
					break
				}
			}
		}
		if !found {
			r.t.Fatalf("%s: no component %s", name, component)
		}
	}
	return typ, v, set
}
