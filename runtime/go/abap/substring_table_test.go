package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of the subfield table, from testdata/substring.tsv and substring_target.tsv (their headers explain the
// format). The statements are put together from the runtime's functions as the compiler's generic path does it: the
// offset and length converted to i, the subfield taken with its type, the value converted into or from that type.

func TestSubstringTable(t *testing.T) { runTable(t, "substring.tsv", 4, 1, substringCell) }

func TestSubstringTargetTable(t *testing.T) { runTable(t, "substring_target.tsv", 3, 1, substringTargetCell) }

// a data object, perhaps with an offset and a length: a, a+1, a+o(l), a(*)
var subfieldForm = regexp.MustCompile(`^([a-z]\w*)(?:\+(\w+))?(?:\((\w+|\*)\))?$`)

func substringOperands(t *testing.T, column string) map[string]*calcCellOperand {
	ops := map[string]*calcCellOperand{}
	var read []string
	for _, m := range cellOperand.FindAllStringSubmatch(column, -1) {
		typ := parseTypeName(t, m[2])
		v := comparisonCellValue(t, typ, m[3])
		checkValue(t, typ, v)
		ops[m[1]] = &calcCellOperand{t: typ, v: v}
		read = append(read, m[0])
	}
	if strings.Join(read, " ") != column {
		t.Fatalf("operands %q", column)
	}
	return ops
}

// resolved is a data object or a subfield of it, resolved: its type and value, and how a value is written to it.
type resolved struct {
	t     Type
	v     any
	write func(v any)
}

// resolveSubfield resolves text against the operands. a+0, a(*), a+0(*), a(n) and a+0(n) with n the length of a flat
// field are the field itself, whatever its type. Otherwise the offset and then the length are converted to i, and the
// subfield is checked against the field; both raise their exceptions as errors.
func resolveSubfield(t *testing.T, ops map[string]*calcCellOperand, text string) (resolved, error) {
	m := subfieldForm.FindStringSubmatch(text)
	if m == nil || ops[m[1]] == nil {
		t.Fatalf("subfield %q", text)
	}
	base, off, length := ops[m[1]], m[2], m[3]
	whole := (off == "" || off == "0") && (length == "" || length == "*")
	if n, err := strconv.Atoi(length); err == nil && (off == "" || off == "0") && !deep(base.t.Kind) {
		whole = n == fieldLength(base.t)
	}
	if whole {
		return resolved{base.t, base.v, func(v any) { base.v = v }}, nil
	}
	bound := func(text string) (int32, error) {
		if n, err := strconv.Atoi(text); err == nil {
			return int32(n), nil
		}
		op := ops[text]
		if op == nil {
			t.Fatalf("offset or length %q", text)
		}
		r, err := Convert(op.t, op.v, TypeI)
		if err != nil {
			return 0, err
		}
		return r.(int32), nil
	}
	var from, n int32
	var err error
	if off != "" {
		if from, err = bound(off); err != nil {
			return resolved{}, err
		}
	}
	hasLength := length != "" && length != "*"
	if hasLength {
		if n, err = bound(length); err != nil {
			return resolved{}, err
		}
	}
	var st Type
	var sv string
	if _, err := attempt(func() (any, error) {
		st, sv = Substring(base.t, base.v.(string), from, n, hasLength)
		return nil, nil
	}); err != nil {
		return resolved{}, err
	}
	checkValue(t, st, sv)
	return resolved{st, sv, func(v any) {
		base.v = Overwrite(base.t, base.v.(string), from, v.(string))
		checkValue(t, base.t, base.v)
	}}, nil
}

func deep(k Kind) bool { return k == KindString || k == KindXString }

// fieldLength is the length of a field of fixed length in characters or bytes, L of the whole-field forms.
func fieldLength(t Type) int {
	switch t.Kind {
	case KindC, KindN, KindX, KindP:
		return t.Length
	case KindD, KindDecfloat16, KindInt8, KindF, KindUtclong:
		return 8
	case KindT:
		return 6
	case KindI:
		return 4
	case KindS:
		return 2
	case KindB:
		return 1
	case KindDecfloat34:
		return 16
	}
	panic(fmt.Sprintf("no length of %s", t))
}

// target type, subfield, operands, expected
func substringCell(t *testing.T, cols []string, want string) string {
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	source, err := resolveSubfield(t, substringOperands(t, cols[2]), cols[1])
	if err != nil {
		return describe(err)
	}
	if cols[0] == "DATA" { // an inline declaration takes the type of the subfield
		return TypeName(source.t) + ":" + Notation(source.t, source.v)
	}
	to := parseTypeName(t, cols[0])
	r, err := Convert(source.t, source.v, to)
	checkLeft(t, to, r, err)
	if err != nil {
		return describe(err)
	}
	return Notation(to, r)
}

// assignment, operands, expected
func substringTargetCell(t *testing.T, cols []string, want string) string {
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	left, right, ok := strings.Cut(cols[0], " = ")
	if !ok {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	failed := func(err error) string { return describe(err) + "," + Notation(ops["a"].t, ops["a"].v) }
	target, err := resolveSubfield(t, ops, left)
	if err != nil {
		return failed(err)
	}
	source, err := resolveSubfield(t, ops, right)
	if err != nil {
		return failed(err)
	}
	r, err := Convert(source.t, source.v, target.t)
	checkLeft(t, target.t, r, err)
	if r != nil {
		target.write(r)
	}
	if err != nil {
		return failed(err)
	}
	return Notation(ops["a"].t, ops["a"].v)
}
