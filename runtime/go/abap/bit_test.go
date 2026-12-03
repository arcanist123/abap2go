package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of the bit functions and statements, from testdata/bit_functions.tsv and bit_statement.tsv (their headers
// explain the format).

func TestBitFunctionsTable(t *testing.T) { runTable(t, "bit_functions.tsv", 3, 1, bitFunctionCell) }
func TestBitStatementTable(t *testing.T) { runTable(t, "bit_statement.tsv", 3, 1, bitStatementCell) }

var (
	bitSetCall = regexp.MustCompile(`^bit-set\( (\w+) \)$`)
	boolxCall  = regexp.MustCompile(`^boolx\( (?:bool = (.+) bit = (\w+)|bit = (\w+) bool = (.+)) \)$`)
)

// bitArgument is an operand, or a number written in the text, as the argument of a function or statement.
func bitArgument(t *testing.T, ops map[string]*calcCellOperand, text string) IntArgument {
	if o := ops[text]; o != nil {
		return IntArg(o.t, o.v)
	}
	n, err := strconv.Atoi(text)
	if err != nil {
		t.Fatalf("argument %q", text)
	}
	return IntArg(TypeI, int32(n))
}

// bitCondition is the logical expression of a boolx( ): the forms of the cells, on operands of type i.
func bitCondition(t *testing.T, ops map[string]*calcCellOperand, cond string) bool {
	num := func(s string) int32 {
		if o := ops[s]; o != nil {
			return o.v.(int32)
		}
		n, err := strconv.Atoi(s)
		if err != nil {
			t.Fatalf("condition %q", cond)
		}
		return int32(n)
	}
	if l, r, ok := strings.Cut(cond, " AND "); ok {
		return bitCondition(t, ops, l) && bitCondition(t, ops, r)
	}
	if rest, ok := strings.CutPrefix(cond, "NOT "); ok {
		return !bitCondition(t, ops, rest)
	}
	if l, ok := strings.CutSuffix(cond, " IS INITIAL"); ok {
		return num(l) == 0
	}
	if l, r, ok := strings.Cut(cond, " <> "); ok {
		return num(l) != num(r)
	}
	if l, r, ok := strings.Cut(cond, " = "); ok {
		return num(l) == num(r)
	}
	t.Fatalf("condition %q", cond)
	return false
}

// expression, operands, expected
func bitFunctionCell(t *testing.T, cols []string, _ string) string {
	ops := substringOperands(t, cols[1])
	var r string
	var err error
	if m := bitSetCall.FindStringSubmatch(cols[0]); m != nil {
		r, err = BitSet(bitArgument(t, ops, m[1]))
	} else if m := boolxCall.FindStringSubmatch(cols[0]); m != nil {
		cond, bit := m[1], m[2]
		if cond == "" {
			cond, bit = m[4], m[3]
		}
		r, err = Boolx(bitCondition(t, ops, cond), bitArgument(t, ops, bit))
	} else {
		t.Fatalf("expression %q", cols[0])
	}
	if err != nil {
		return describe(err)
	}
	return Notation(TypeXString, r)
}

var (
	setBitForm = regexp.MustCompile(`^SET BIT (\w+) OF (\S+?)(?: TO (\w+))?$`)
	getBitForm = regexp.MustCompile(`^GET BIT (\w+) OF (\S+?) INTO (\w+)$`)
)

// statement, operands, expected
func bitStatementCell(t *testing.T, cols []string, want string) string {
	stmt := strings.TrimSuffix(cols[0], ".")
	ops := substringOperands(t, cols[1])
	if m := setBitForm.FindStringSubmatch(stmt); m != nil {
		a, err := resolveSubfield(t, ops, m[2])
		if err != nil {
			return describe(err)
		}
		var val IntArgument
		if m[3] != "" {
			val = bitArgument(t, ops, m[3])
		}
		v, rc, err := SetBit(a.v.(string), bitArgument(t, ops, m[1]), val)
		if err != nil {
			return statementOutcome(ops, want, err, 0)
		}
		a.write(v)
		return statementOutcome(ops, want, nil, rc)
	}
	m := getBitForm.FindStringSubmatch(stmt)
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	a, err := resolveSubfield(t, ops, m[2])
	if err != nil {
		return describe(err)
	}
	bit, rc, err := GetBit(a.v.(string), bitArgument(t, ops, m[1]))
	if err != nil {
		return statementOutcome(ops, want, err, 0)
	}
	storeCount(t, ops[m[3]], bit)
	return statementOutcome(ops, want, nil, rc)
}

func TestBitSetOf(t *testing.T) {
	for n, want := range map[int32]string{0: "", 1: "80", 8: "01", 9: "0080", -1: "80", -8: "FF", -9: "FF80", -17: "FFFF80"} {
		if got := Notation(TypeXString, bitSetOf(n)); got != want {
			t.Errorf("bit-set( %d ) = %s, want %s", n, got, want)
		}
	}
	if got := len(bitSetOf(-2147483648)); got != 1<<28 {
		t.Errorf("bit-set( -2^31 ) has %s bytes", fmt.Sprint(got))
	}
}
