package abap

import (
	"fmt"
	"regexp"
	"strings"
	"testing"
)

// The cells of joining and splitting, from testdata/concatenate_statement.tsv, split_statement.tsv and
// segment_function.tsv (their headers explain the format). The calls are put together from the runtime's functions as the
// compiler's generic path does it: the operands taken from their data objects, then the statement or function.

func TestConcatenateStatementTable(t *testing.T) { runTable(t, "concatenate_statement.tsv", 3, 1, concatenateCell) }

func TestSplitStatementTable(t *testing.T) { runTable(t, "split_statement.tsv", 3, 1, splitCell) }

var concatenateStatement = regexp.MustCompile(`^CONCATENATE ((?:\w+ )+)INTO (\w+)((?: IN (?:CHARACTER|BYTE) MODE| SEPARATED BY \w+| RESPECTING BLANKS)*)$`)

// statement, operands, expected
func concatenateCell(t *testing.T, cols []string, _ string) string {
	stmt := strings.TrimSuffix(cols[0], ".")
	m := concatenateStatement.FindStringSubmatch(stmt)
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	operand := func(name string) *calcCellOperand {
		if op := ops[name]; op != nil {
			return op
		}
		t.Fatalf("operand %q of %q", name, cols[0])
		return nil
	}
	byteMode := strings.Contains(m[3], " IN BYTE MODE")
	respecting := strings.Contains(m[3], " RESPECTING BLANKS")
	var parts []string
	for _, name := range strings.Fields(m[1]) {
		op := operand(name)
		if byteMode || respecting {
			parts = append(parts, op.v.(string))
		} else {
			parts = append(parts, CharArgument(op.t, op.v.(string)))
		}
	}
	sep := ""
	if s := regexp.MustCompile(` SEPARATED BY (\w+)`).FindStringSubmatch(m[3]); s != nil {
		sep = operand(s[1]).v.(string)
	}
	target := operand(m[2])
	r, subrc := StoreText(target.t, Concatenate(parts, sep))
	checkValue(t, target.t, r)
	return fmt.Sprintf("%s sy-subrc=%d", Notation(target.t, r), subrc)
}

var splitStatement = regexp.MustCompile(`^SPLIT (\w+) AT (\w+) INTO ((?:\w+ )*\w+)( IN (?:CHARACTER|BYTE) MODE)?$`)

// bracketed is Notation with the byte strings in [] too.
func bracketed(t Type, v any) string {
	if n := Notation(t, v); strings.HasPrefix(n, "[") {
		return n
	}
	return "[" + Notation(t, v) + "]"
}

// statement, operands, expected
func splitCell(t *testing.T, cols []string, _ string) string {
	stmt := strings.TrimSuffix(cols[0], ".")
	mode := ""
	for _, suffix := range []string{" IN BYTE MODE", " IN CHARACTER MODE"} {
		if strings.HasSuffix(stmt, suffix) {
			stmt, mode = strings.TrimSuffix(stmt, suffix), suffix
		}
	}
	m := splitStatement.FindStringSubmatch(stmt)
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	operand := func(name string) *calcCellOperand {
		if op := ops[name]; op != nil {
			return op
		}
		t.Fatalf("operand %q of %q", name, cols[0])
		return nil
	}
	byteMode := strings.Contains(mode, "BYTE")
	dobj, sep := operand(m[1]), operand(m[2]).v.(string)
	v := dobj.v.(string)
	if !byteMode {
		v = CharArgument(dobj.t, v)
	}
	var types []Type
	names := strings.Fields(m[3])
	for _, name := range names {
		types = append(types, operand(name).t)
	}
	values, subrc := Split(v, sep, byteMode, !byteMode && fixedKind(dobj.t.Kind), types)
	// a target named twice keeps the segment of its last place; the table shows t1, t2, ... in the order of the operands
	final := map[string]string{}
	for i, name := range names {
		final[name] = values[i]
		checkValue(t, types[i], values[i])
	}
	var out []string
	for _, name := range strings.Fields(regexp.MustCompile(`\bt\d\b`).ReplaceAllStringFunc(cols[1], func(s string) string { return s })) {
		if k := strings.SplitN(name, "=", 2)[0]; regexp.MustCompile(`^t\d$`).MatchString(k) {
			op := operand(k)
			if val, ok := final[k]; ok {
				out = append(out, bracketed(op.t, val))
			} else {
				out = append(out, bracketed(op.t, op.v))
			}
		}
	}
	return fmt.Sprintf("%s sy-subrc=%d", strings.Join(out, " "), subrc)
}

func TestSegmentFunctionTable(t *testing.T) { runTable(t, "segment_function.tsv", 3, 1, segmentCell) }

var segmentCall = regexp.MustCompile(`^segment\( (.*) \)$`)
var segmentArgument = regexp.MustCompile(`(\w+) = (\w+)`)

// expression, operands, expected
func segmentCell(t *testing.T, cols []string, _ string) string {
	call := segmentCall.FindStringSubmatch(cols[0])
	if call == nil {
		t.Fatalf("expression %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	args := map[string]*calcCellOperand{}
	for _, m := range segmentArgument.FindAllStringSubmatch(call[1], -1) {
		args[m[1]] = ops[m[2]]
	}
	val, index := args["val"], args["index"]
	delim, space := blank, false
	if op := args["sep"]; op != nil {
		delim = CharArgument(op.t, op.v.(string))
	} else if op := args["space"]; op != nil {
		delim, space = CharArgument(op.t, op.v.(string)), true
	}
	r, err := Segment(CharArgument(val.t, val.v.(string)), IntArg(index.t, index.v), delim, space)
	if err != nil {
		return describe(err)
	}
	checkValue(t, TypeString, r)
	return Notation(TypeString, r)
}
