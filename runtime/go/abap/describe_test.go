package abap

import (
	"regexp"
	"strings"
	"testing"
)

// The cells of DESCRIBE FIELD, from testdata/describe_field.tsv and describe_targets.tsv (their headers explain the
// format), and the runtime errors of the generic path that the tables cannot show.

func TestDescribeFieldTable(t *testing.T) { runTable(t, "describe_field.tsv", 3, 1, describeFieldCell) }
func TestDescribeTargetsTable(t *testing.T) {
	runTable(t, "describe_targets.tsv", 4, 1, describeTargetCell)
}

var describeForm = regexp.MustCompile(
	`^DESCRIBE FIELD (\S+?)(?: TYPE (\w+))?(?: LENGTH (\w+) IN (BYTE|CHARACTER) MODE)?(?: DECIMALS (\w+))?$`)

// describeStore is one addition of the statement: the value of type from, stored into the data object of the target.
func describeStore(t *testing.T, from Type, v any, target *calcCellOperand) error {
	r, err := StatementStore(from, v, target.t)
	if err != nil {
		return err
	}
	checkValue(t, target.t, r)
	target.v = r
	return nil
}

// describeAdditions runs the additions of a DESCRIBE FIELD statement on a data object of type src, in the order of the
// statement, TYPE, LENGTH, DECIMALS.
func describeAdditions(t *testing.T, ops map[string]*calcCellOperand, src Type, m []string) error {
	if m[2] != "" {
		if err := describeStore(t, TypeC(1), FromUTF8(TypeID(src)), ops[m[2]]); err != nil {
			return err
		}
	}
	if m[3] != "" {
		n, err := FieldLength(src, m[4] == "CHARACTER")
		if err != nil {
			return err
		}
		if err := describeStore(t, TypeI, n, ops[m[3]]); err != nil {
			return err
		}
	}
	if m[5] != "" {
		return describeStore(t, TypeI, FieldDecimals(src), ops[m[5]])
	}
	return nil
}

// describeOutcome shows the data objects the expected column names; an exception shows them too, a runtime error ends
// the program and shows nothing.
func describeOutcome(ops map[string]*calcCellOperand, want string, err error) string {
	var parts []string
	for _, name := range shownObjects(want) {
		parts = append(parts, name+"="+objectNotation(ops[name].t, ops[name].v))
	}
	switch err.(type) {
	case nil:
		return strings.Join(parts, " ")
	case *RuntimeError:
		return describe(err)
	}
	return describe(err) + " " + strings.Join(parts, " ")
}

// statement, operands, expected
func describeFieldCell(t *testing.T, cols []string, want string) string {
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	stmt := strings.TrimSuffix(cols[0], ".")
	if rest := strings.TrimPrefix(stmt, "DESCRIBE FIELD "); strings.ContainsAny(rest[:1], "'`-0123456789") || strings.HasPrefix(rest, "sy-") {
		panic(notRun("the type of a literal or a system field is the compiler's"))
	}
	m := describeForm.FindStringSubmatch(stmt)
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	field, err := resolveSubfield(t, ops, m[1])
	if err != nil {
		return describeOutcome(ops, want, err)
	}
	err = describeAdditions(t, ops, field.t, m)
	return describeOutcome(ops, want, err)
}

// statement, operands, the type of r with its start value, expected: r after the statement
func describeTargetCell(t *testing.T, cols []string, want string) string {
	m := describeForm.FindStringSubmatch(strings.TrimSuffix(cols[0], "."))
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	name, start, _ := strings.Cut(cols[2], "[")
	target := parseTypeName(t, name)
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	before, err := Convert(TypeString, FromUTF8(strings.TrimSuffix(start, "]")), target)
	if err != nil {
		t.Fatalf("start value %q of %s: %v", start, name, err)
	}
	checkValue(t, target, before)
	ops := map[string]*calcCellOperand{}
	if cols[1] != "-" {
		ops = substringOperands(t, cols[1])
	}
	r := &calcCellOperand{t: target, v: before}
	ops["r"] = r
	src := ops["a"]
	if src == nil {
		src = r
	}
	// the type is read before the statement stores anything
	if err := describeAdditions(t, ops, src.t, m); err != nil {
		return describe(err)
	}
	return Notation(r.t, r.v)
}

func TestFieldLengthNotCharacter(t *testing.T) {
	// the generic path, for a data object whose type is known only when the statement runs
	for _, c := range []struct {
		t    Type
		want string
	}{
		{TypeX(3), "UC_OBJECTS_NOT_CHAR"}, {TypeString, "OBJECTS_NOT_CHAR"}, {TypeXString, "OBJECTS_NOT_CHAR"},
		{TypeI, "OBJECTS_NOT_CHAR"}, {TypeInt8, "OBJECTS_NOT_CHAR"}, {TypeB, "OBJECTS_NOT_CHAR"},
		{TypeS, "OBJECTS_NOT_CHAR"}, {TypeP(8, 2), "OBJECTS_NOT_CHAR"}, {TypeF, "OBJECTS_NOT_CHAR"},
		{TypeDecfloat16, "OBJECTS_NOT_CHAR"}, {TypeDecfloat34, "OBJECTS_NOT_CHAR"}, {TypeUtclong, "OBJECTS_NOT_CHAR"},
	} {
		if _, err := FieldLength(c.t, true); describe(err) != "DUMP:"+c.want {
			t.Errorf("%s: %v, want %s", c.t, err, c.want)
		}
	}
	for _, typ := range []Type{TypeC(5), TypeN(5), TypeD, TypeT} {
		if _, err := FieldLength(typ, true); err != nil {
			t.Errorf("%s: %v", typ, err)
		}
	}
}

func TestStatementStoreErrors(t *testing.T) {
	for _, c := range []struct {
		to   Type
		v    int32
		want string
	}{
		{TypeB, 600, "DUMP:CONVT_OVERFLOW"}, {TypeS, 40000, "DUMP:CONVT_OVERFLOW"},
		{TypeP(1, 0), 20, "DUMP:BCD_FIELD_OVERFLOW"}, {TypeP(8, 2), 600, ""}, {TypeX(1), 600, ""},
	} {
		_, err := StatementStore(TypeI, c.v, c.to)
		got := ""
		if err != nil {
			got = describe(err)
		}
		if got != c.want {
			t.Errorf("%d into %s: %q, want %q", c.v, c.to, got, c.want)
		}
	}
}
