package abap

import (
	"regexp"
	"testing"
	"time"
)

// The cells of the time stamp functions, from testdata/utclong_add_functions.tsv, utclong_diff_functions.tsv and
// utclong_diff_targets.tsv (their headers explain the format).

func TestUtclongAddTable(t *testing.T)  { runTable(t, "utclong_add_functions.tsv", 3, 1, utclongAddCell) }
func TestUtclongDiffTable(t *testing.T) { runTable(t, "utclong_diff_functions.tsv", 3, 1, utclongDiffCell) }
func TestUtclongDiffTargetTable(t *testing.T) {
	runTable(t, "utclong_diff_targets.tsv", 4, 1, utclongDiffTargetCell)
}

var (
	utclongAddCall  = regexp.MustCompile(`^utclong_add\( val = (\w+)((?: (?:days|hours|minutes|seconds) = -?\w+)+) \)$`)
	utclongAddParam = regexp.MustCompile(`(days|hours|minutes|seconds) = (-?\w+)`)
	utclongDiffCall = regexp.MustCompile(`^utclong_diff\( (?:high = (\w+) low = (\w+)|low = (\w+) high = (\w+)) \)$`)
)

func stampOperand(t *testing.T, ops map[string]*calcCellOperand, name string) Utclong {
	o := ops[name]
	if o == nil || o.t.Kind != KindUtclong {
		t.Fatalf("time stamp %q", name)
	}
	return o.v.(Utclong)
}

// expression, operands, expected
func utclongAddCell(t *testing.T, cols []string, _ string) string {
	m := utclongAddCall.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("expression %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	var days, hours, minutes, seconds IntArgument
	for _, p := range utclongAddParam.FindAllStringSubmatch(m[2], -1) {
		a := bitArgument(t, ops, p[2])
		switch p[1] {
		case "days":
			days = a
		case "hours":
			hours = a
		case "minutes":
			minutes = a
		default:
			seconds = a
		}
	}
	r, err := UtclongAdd(stampOperand(t, ops, m[1]), days, hours, minutes, seconds)
	if err != nil {
		return describe(err)
	}
	return Notation(TypeUtclong, r)
}

func utclongDiff(t *testing.T, expression string, ops map[string]*calcCellOperand) Decfloat {
	m := utclongDiffCall.FindStringSubmatch(expression)
	if m == nil {
		t.Fatalf("expression %q", expression)
	}
	high, low := m[1], m[2]
	if high == "" {
		high, low = m[4], m[3]
	}
	return UtclongDiff(stampOperand(t, ops, high), stampOperand(t, ops, low))
}

// expression, operands, expected
func utclongDiffCell(t *testing.T, cols []string, _ string) string {
	return Notation(TypeDecfloat34, utclongDiff(t, cols[0], substringOperands(t, cols[1])))
}

// expression, operands, type of the target, expected
func utclongDiffTargetCell(t *testing.T, cols []string, _ string) string {
	r := utclongDiff(t, cols[0], substringOperands(t, cols[1]))
	typ := parseTypeName(t, cols[2])
	v, err := Convert(TypeDecfloat34, r, typ)
	if err != nil {
		return describe(err)
	}
	return Notation(typ, v)
}

func TestUtclongCurrent(t *testing.T) {
	defer func(f func() time.Time) { now = f }(now)
	now = func() time.Time { return time.Date(2024, 2, 29, 12, 34, 56, 123456789, time.UTC) }
	if got := Notation(TypeUtclong, UtclongCurrent()); got != "2024-02-29 12:34:56.1234560" {
		t.Errorf("utclong_current( ) = %s", got)
	}
	now = func() time.Time { return time.Date(1970, 1, 1, 0, 0, 0, 0, time.UTC) }
	if got := Notation(TypeUtclong, UtclongCurrent()); got != "1970-01-01 00:00:00.0000000" {
		t.Errorf("utclong_current( ) = %s", got)
	}
	now = time.Now
	a, b := UtclongCurrent(), UtclongCurrent()
	if a == 0 || b < a || a > maxUtclong {
		t.Errorf("utclong_current( ): %d then %d", a, b)
	}
	if _, err := Convert(TypeUtclong, a, TypeString); err != nil {
		t.Error(err)
	}
	if CheckValue(TypeUtclong, a) != nil {
		t.Error("not a valid value")
	}
}
