package abap

import (
	"regexp"
	"strings"
	"testing"
)

// The cells of DESCRIBE FIELD of structures, tables and data references, from testdata/describe_structure.tsv (its
// header explains the format). The data object is initial: its value makes no difference.

func TestDescribeStructureTable(t *testing.T) {
	types := cellFileTypes(t, "describe_structure.tsv")
	runTable(t, "describe_structure.tsv", 3, 1, func(t *testing.T, cols []string, want string) string {
		return describeStructureCell(t, types, cols, want)
	})
}

var (
	describeStructForm = regexp.MustCompile(`^DESCRIBE FIELD (\S+?)(?: TYPE (\w+)(?: COMPONENTS (\w+))?)?` +
		`(?: LENGTH (\w+) IN (BYTE|CHARACTER) MODE)?(?: DECIMALS (\w+))?$`)
	describedPath   = regexp.MustCompile(`^(\w+(?:-\w+)*)(\+\d+)?(\([\d*]+\))?$`)
	describedObject = regexp.MustCompile(`^a=(\S+)$`)
)

// statement, operands, expected
func describeStructureCell(t *testing.T, types map[string]Type, cols []string, want string) string {
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	m := describeStructForm.FindStringSubmatch(strings.TrimSuffix(cols[0], "."))
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	object, targets, _ := strings.Cut(cols[1], " ")
	o := describedObject.FindStringSubmatch(object)
	if o == nil {
		t.Fatalf("operands %q", cols[1])
	}
	ops := substringOperands(t, targets)
	typ := cellFileType(t, types, o[1])
	ops["a"] = &calcCellOperand{t: typ, v: Initial(typ)}
	src := describedType(t, ops, m[1])
	return describeOutcome(ops, want, describeStructureAdditions(t, ops, src, m))
}

// describedType is the type of the data object the statement names: a, a component or a group of it, or a subfield.
// a+0, a(*) and a+0(*) are a itself, also where it is deep; any other subfield is one of a flat structure.
func describedType(t *testing.T, ops map[string]*calcCellOperand, text string) Type {
	p := describedPath.FindStringSubmatch(text)
	if p == nil {
		t.Fatalf("data object %q", text)
	}
	parts := strings.Split(p[1], "-")
	typ := ops[parts[0]].t
	for _, name := range parts[1:] {
		if i := typ.Struct.component(name); i >= 0 {
			typ = typ.Struct.Components[i].Type
			continue
		}
		found := false
		for _, g := range typ.Struct.Groups {
			if g.Name == name {
				typ, found = GroupType(typ, g), true
				break
			}
		}
		if !found {
			t.Fatalf("%s: no component %s", text, name)
		}
	}
	if p[2] == "" && p[3] == "" {
		return typ
	}
	if typ.Kind == KindStruct && (p[2] == "" || p[2] == "+0") && (p[3] == "" || p[3] == "(*)") {
		return typ
	}
	r, err := structSubfield(t, ops, text)
	if err != nil {
		t.Fatalf("%s: %v", text, err)
	}
	return r.t
}

// describeStructureAdditions stores the results of the additions in the order of docs/spec/describe.md, "Order":
// COMPONENTS, LENGTH, TYPE, DECIMALS, whatever the order written.
func describeStructureAdditions(t *testing.T, ops map[string]*calcCellOperand, src Type, m []string) error {
	if m[3] != "" {
		if err := describeStore(t, TypeI, FieldComponents(src), ops[m[3]]); err != nil {
			return err
		}
	}
	if m[4] != "" {
		n, err := FieldLength(src, m[5] == "CHARACTER")
		if err != nil {
			return err
		}
		if err := describeStore(t, TypeI, n, ops[m[4]]); err != nil {
			return err
		}
	}
	if m[2] != "" {
		if err := describeStore(t, TypeC(1), FromUTF8(TypeID(src)), ops[m[2]]); err != nil {
			return err
		}
	}
	if m[6] != "" {
		return describeStore(t, TypeI, FieldDecimals(src), ops[m[6]])
	}
	return nil
}

// TestFieldLengthStructureNotCharacter: IN CHARACTER MODE of a data object whose type is known only when the
// statement runs ends the program where it is not flat and character-like, with UC_OBJECTS_NOT_CHAR for a flat
// structure and OBJECTS_NOT_CHAR for a deep one, a table and a reference.
func TestFieldLengthStructureNotCharacter(t *testing.T) {
	ti := TableTypeOf(&TableType{Kind: KindStandard, Row: TypeI, Primary: Key{Name: PrimaryKeyName}})
	for _, c := range []struct {
		typ  Type
		want string
	}{
		{Structure(Component{"a", TypeX(1)}, Component{"b", TypeI}), "UC_OBJECTS_NOT_CHAR"},
		{Structure(Component{"a", TypeC(2)}, Component{"b", TypeString}), "OBJECTS_NOT_CHAR"},
		{ti, "OBJECTS_NOT_CHAR"},
		{RefType(TypeI), "OBJECTS_NOT_CHAR"},
	} {
		_, err := FieldLength(c.typ, true)
		if rt, ok := err.(*RuntimeError); !ok || rt.Name != c.want {
			t.Errorf("%v: %v, want %s", c.typ, err, c.want)
		}
	}
}
