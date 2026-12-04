package abap

import (
	"fmt"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// The cells of the logical expressions of the comparison table, from testdata/comparison_expr.tsv and
// comparison_predicate_expr.tsv (their headers explain the format), and of the logical expressions and statements
// that read a special value, from special_comparison_expr.tsv. The statements and the operands are put together from
// the runtime's functions as the compiler's generic path does it.

func TestComparisonExprTable(t *testing.T) {
	runTable(t, "comparison_expr.tsv", 3, 1, conditionCell)
}

func TestComparisonPredicateExprTable(t *testing.T) {
	runTable(t, "comparison_predicate_expr.tsv", 3, 1, conditionCell)
}

func TestSpecialComparisonExprTable(t *testing.T) {
	runTable(t, "special_comparison_expr.tsv", 3, 1, conditionCell)
}

var (
	cellOperand   = regexp.MustCompile(`(\w+)=([\w.]+)\[([^\]]*)\]`)
	doStatement   = regexp.MustCompile(`^DO (.*) TIMES\.$`)
	caseStatement = regexp.MustCompile(`^CASE (.*)\. WHEN (.*)\.$`)
	// the offset or length of a subfield of a c of length 5
	subfieldMove = regexp.MustCompile(`^r = (\S+)\. \(c TYPE c LENGTH 5 VALUE 'abcde'\)$`)
)

func conditionCell(t *testing.T, cols []string, want string) string {
	text := cols[0]
	if want == "SYNTAX" {
		panic(notRun("a syntax error with static types"))
	}
	if want == "SCOPE" {
		panic(notRun("refused at build time as out of scope"))
	}
	if slices.Contains(strings.Fields(text), "IN") {
		panic(notRun("IN, outside the milestone"))
	}
	ops := map[string]*calcCellOperand{}
	if cols[1] != "-" {
		var read []string
		for _, m := range cellOperand.FindAllStringSubmatch(cols[1], -1) {
			typ := parseTypeName(t, m[2])
			v := comparisonCellValue(t, typ, m[3])
			checkValue(t, typ, v)
			ops[m[1]] = &calcCellOperand{t: typ, v: v}
			read = append(read, m[0])
		}
		if strings.Join(read, " ") != cols[1] {
			t.Fatalf("operands %q", cols[1])
		}
	}
	p := &exprParser{t: t, ops: ops}

	if m := doStatement.FindStringSubmatch(text); m != nil {
		var r any
		var err error
		if n := p.parse(m[1]); n.op == "" {
			typ, v := n.value()
			// DO n TIMES: n is a numeric expression position of operand type i; a data object that does not convert
			// ends the program
			r, err = StatementInteger(IntArg(typ, v))
		} else {
			r, err = Calculate(n.expr(), TypeI)
		}
		if err != nil {
			return describe(err)
		}
		return fmt.Sprintf("passes:%d", max(0, r.(int32)))
	}
	if m := caseStatement.FindStringSubmatch(text); m != nil {
		operand, when := p.parse(m[1]), p.parse(m[2])
		var typ Type
		var v any
		if operand.isArithmetic() {
			typ, v = MustCaseValue(operand.expr())
			checkValue(t, typ, v)
		} else {
			typ, v = operand.data()
		}
		whenType, w := when.data()
		if MustCompare(typ, v, whenType, w) == 0 {
			return "T"
		}
		return "F"
	}
	if m := subfieldMove.FindStringSubmatch(text); m != nil {
		ops["c"] = &calcCellOperand{t: TypeC(5), v: FromUTF8("abcde")}
		_, v := p.parse(m[1]).data()
		return "[" + ToUTF8(v.(string)) + "]"
	}
	if p.condition(text)() {
		return "T"
	}
	return "F"
}
