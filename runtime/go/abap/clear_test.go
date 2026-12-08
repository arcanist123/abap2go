package abap

import (
	"regexp"
	"testing"
)

// The cells of CLEAR of a subfield and CLEAR ... WITH val, from testdata/clear_statement.tsv (its header explains the
// format). The statement is put together from the runtime's functions as the compiler's generic path does it: the
// target's subfield checked first, then the value's, then the field cleared or filled.

func TestClearStatementTable(t *testing.T) { runTable(t, "clear_statement.tsv", 3, 1, clearStatementCell) }

var clearWithStatement = regexp.MustCompile(`^(?:CLEAR|FREE) (\S+)(?: WITH (\S+)( IN (?:CHARACTER|BYTE) MODE)?)?\.$`)

// statement, operands, expected
func clearStatementCell(t *testing.T, cols []string, _ string) string {
	m := clearWithStatement.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	field := ops["a"]
	target, err := resolveSubfield(t, ops, m[1])
	if err != nil {
		return describe(err) + "," + Notation(field.t, field.v)
	}
	var r string
	if m[2] == "" {
		r = Initial(target.t).(string)
	} else {
		val, err := resolveSubfield(t, ops, m[2])
		if err != nil {
			return describe(err) + "," + Notation(field.t, field.v)
		}
		if r, err = ClearWith(target.v.(string), val.v.(string), m[3] == " IN BYTE MODE"); err != nil {
			return describe(err)
		}
	}
	checkValue(t, target.t, r)
	target.write(r)
	checkValue(t, field.t, field.v)
	return Notation(field.t, field.v)
}
