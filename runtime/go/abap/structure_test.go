package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of structures, from testdata/structure.tsv (its header explains the format), run on the runtime's
// functions as the compiler's generic path calls them: a move of a structure copies it (Convert), CLEAR gives the
// initial value, a component is read and written in its Struct. The cells with internal tables wait for them.

func TestStructureTable(t *testing.T) { runTable(t, "structure.tsv", 3, 1, structureCell) }

// cellS is the type s of the cells: k TYPE string, n TYPE i, f TYPE abap_bool.
var cellS = Structure(
	Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI}, Component{Name: "f", Type: TypeC(1)})

// structureData is a data object of a cell of structures.
type structureData struct {
	t Type
	v any
}

// statements, operands, expected
func structureCell(t *testing.T, cols []string, want string) string {
	data := map[string]*structureData{}
	var names []string
	for _, op := range splitOperands(cols[1]) {
		name, typ, value := parseStructureOperand(op)
		data[name] = &structureData{t: typ, v: value}
		names = append(names, name)
	}
	for _, stmt := range splitStatements(cols[0]) {
		runStructureStatement(t, data, stmt)
	}
	var out []string
	for _, name := range names {
		d := data[name]
		checkValue(t, d.t, d.v)
		out = append(out, name+"="+Notation(d.t, d.v))
	}
	if strings.Contains(want, " sy-subrc=") {
		// none of the statements here sets it
		out = append(out, "sy-subrc=99")
	}
	return strings.Join(out, " ")
}

// splitOperands are the operands of a cell: name=type value, separated by blanks outside brackets.
func splitOperands(column string) []string {
	var out []string
	depth, start := 0, 0
	for i, r := range column {
		switch r {
		case '[', '{', '<':
			depth++
		case ']', '}', '>':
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

// parseStructureOperand is an operand of the cells: an i, a string or an s; the other types hold internal tables.
func parseStructureOperand(op string) (string, Type, any) {
	m := structureOperand.FindStringSubmatch(op)
	if m == nil {
		panic(fmt.Sprintf("operand %q", op))
	}
	switch m[2] {
	case "i":
		n, err := strconv.ParseInt(strings.Trim(m[3], "[]"), 10, 32)
		if err != nil {
			panic(err)
		}
		return m[1], TypeI, int32(n)
	case "string":
		return m[1], TypeString, FromUTF8(m[3][1 : len(m[3])-1])
	case "s":
		return m[1], cellS, parseStruct(cellS, m[3])
	}
	panic(unsupported("internal tables"))
}

// parseStruct is a structure written {[text] number [text]}, its components in order.
func parseStruct(typ Type, text string) Struct {
	if !strings.HasPrefix(text, "{") || !strings.HasSuffix(text, "}") {
		panic(fmt.Sprintf("structure %q", text))
	}
	rest := text[1 : len(text)-1]
	s := make(Struct, 0, len(typ.Struct.Components))
	for _, c := range typ.Struct.Components {
		var item string
		if strings.HasPrefix(rest, "[") {
			end := strings.Index(rest, "]")
			item, rest = rest[1:end], strings.TrimPrefix(rest[end+1:], " ")
		} else {
			item, rest, _ = strings.Cut(rest, " ")
		}
		switch c.Type.Kind {
		case KindI:
			n, err := strconv.ParseInt(item, 10, 32)
			if err != nil {
				panic(err)
			}
			s = append(s, int32(n))
		case KindString:
			s = append(s, FromUTF8(item))
		default:
			s = append(s, textLeft(FromUTF8(item), c.Type.Length, ' '))
		}
	}
	if rest != "" {
		panic(fmt.Sprintf("structure %q: more values than components", text))
	}
	return s
}

var (
	clearStatement = regexp.MustCompile(`^CLEAR (\w+(?:-\w+)?)$`)
	moveStatement  = regexp.MustCompile(`^(\w+(?:-\w+)?) = (.+)$`)
	chainSource    = regexp.MustCompile(`^(\S+) && (\S+)$`)
)

// runStructureStatement runs CLEAR x, x = y or x = y && z, where x and y are data objects or components.
func runStructureStatement(t *testing.T, data map[string]*structureData, stmt string) {
	if m := clearStatement.FindStringSubmatch(stmt); m != nil {
		typ, _, set := structurePlace(t, data, m[1])
		set(Initial(typ))
		return
	}
	m := moveStatement.FindStringSubmatch(stmt)
	if m == nil {
		panic(unsupported("a statement on internal tables"))
	}
	dst, _, set := structurePlace(t, data, m[1])
	var src Type
	var v any
	if c := chainSource.FindStringSubmatch(m[2]); c != nil {
		at, a := structureSource(t, data, c[1])
		bt, b := structureSource(t, data, c[2])
		if at.Kind != KindString || bt.Kind != KindString {
			t.Fatalf("%s: && of other than strings", stmt)
		}
		src, v = TypeString, Concatenate([]string{a.(string), b.(string)}, "")
	} else {
		src, v = structureSource(t, data, m[2])
	}
	r, err := Convert(src, v, dst)
	if err != nil {
		panic(err)
	}
	set(r)
}

// structureSource is a source of the statements: a data object, a component, a string or integer literal, or
// abap_true or abap_false.
func structureSource(t *testing.T, data map[string]*structureData, text string) (Type, any) {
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
	typ, v, _ := structurePlace(t, data, text)
	return typ, v
}

// structurePlace is the type and value of a data object or a component, and a function that writes it.
func structurePlace(t *testing.T, data map[string]*structureData, name string) (Type, any, func(any)) {
	base, component, found := strings.Cut(name, "-")
	d := data[base]
	if d == nil {
		t.Fatalf("no data object %s", base)
	}
	if !found {
		return d.t, d.v, func(v any) { d.v = v }
	}
	for i, c := range d.t.Struct.Components {
		if c.Name == component {
			s := d.v.(Struct)
			return c.Type, s[i], func(v any) { s[i] = v }
		}
	}
	t.Fatalf("%s: no component %s", base, component)
	return Type{}, nil, nil
}
