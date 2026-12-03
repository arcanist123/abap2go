package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of moving and exchanging characters, from testdata/condense_functions.tsv, shift_functions.tsv,
// translate_functions.tsv, condense_statement.tsv, shift_statement.tsv, translate_statement.tsv and overlay_statement.tsv
// (their headers explain the format). The calls are put together from the runtime's functions as the compiler's generic
// path does it: the arguments evaluated from the left, the text arguments taken from their data objects, then the
// function or statement.

func TestCondenseFunctionsTable(t *testing.T) { runTable(t, "condense_functions.tsv", 3, 1, charsFunctionCell) }

func TestShiftFunctionsTable(t *testing.T) { runTable(t, "shift_functions.tsv", 3, 1, charsFunctionCell) }

func TestTranslateFunctionsTable(t *testing.T) { runTable(t, "translate_functions.tsv", 3, 1, charsFunctionCell) }

func TestCondenseStatementTable(t *testing.T) { runTable(t, "condense_statement.tsv", 3, 1, charsStatementCell) }

func TestShiftStatementTable(t *testing.T) { runTable(t, "shift_statement.tsv", 3, 1, charsStatementCell) }

func TestTranslateStatementTable(t *testing.T) { runTable(t, "translate_statement.tsv", 3, 1, charsStatementCell) }

func TestOverlayStatementTable(t *testing.T) { runTable(t, "overlay_statement.tsv", 3, 1, charsStatementCell) }

var charsCall = regexp.MustCompile(`^(\w+)\( (.*) \)$`)
var charsNamed = regexp.MustCompile("(\\w+) = (`[^`]*`|'[^']*'|\\S+)")

// an argument: a data object or subfield, a number, a string literal in backticks or a text field literal in quotes
func charsArgument(t *testing.T, ops map[string]*calcCellOperand, text string) (resolved, error) {
	switch {
	case strings.HasPrefix(text, "`"):
		return resolved{t: TypeString, v: FromUTF8(text[1 : len(text)-1])}, nil
	case strings.HasPrefix(text, "'"):
		s := text[1 : len(text)-1]
		return resolved{t: Type{Kind: KindC, Length: max(len(s), 1)}, v: FromUTF8(s + strings.Repeat(" ", max(1-len(s), 0)))}, nil
	}
	if n, err := strconv.Atoi(text); err == nil {
		return resolved{t: TypeI, v: int32(n)}, nil
	}
	return resolveSubfield(t, ops, text)
}

// expression, operands, expected
func charsFunctionCell(t *testing.T, cols []string, _ string) string {
	call := charsCall.FindStringSubmatch(cols[0])
	if call == nil {
		t.Fatalf("expression %q", cols[0])
	}
	fn, list, ops := call[1], call[2], substringOperands(t, cols[1])
	texts := map[string]string{}
	if !strings.Contains(list, " = ") || strings.HasPrefix(list, "`") || strings.HasPrefix(list, "'") && !charsNamed.MatchString(list) {
		texts["val"] = list
	} else {
		var read []string
		for _, p := range charsNamed.FindAllStringSubmatch(list, -1) {
			read = append(read, p[0])
			texts[p[1]] = p[2]
		}
		if strings.Join(read, " ") != list {
			t.Fatalf("arguments %q", list)
		}
	}
	// every argument is evaluated, a subfield checked, before the function looks at any
	args := map[string]resolved{}
	for _, name := range []string{"val", "del", "from", "to", "places", "circular", "sub"} {
		if text, ok := texts[name]; ok {
			a, err := charsArgument(t, ops, text)
			if err != nil {
				return describe(err)
			}
			args[name] = a
		}
	}
	text := func(name string, def string) string {
		if a, ok := args[name]; ok {
			return CharArgument(a.t, a.v.(string))
		}
		return def
	}
	number := func(name string) IntArgument {
		a := args[name]
		return IntArg(a.t, a.v)
	}
	val := text("val", "")
	var r string
	var err error
	switch fn {
	case "condense":
		r = Condense(val, text("del", blank), text("from", blank), text("to", blank))
	case "shift_left", "shift_right":
		right := fn == "shift_right"
		switch _, circular := args["circular"]; {
		case args["places"].v != nil:
			r, err = ShiftPlaces(val, number("places"), right)
		case circular:
			r, err = ShiftCircular(val, number("circular"), right)
		default:
			r = ShiftSub(val, text("sub", blank), right)
		}
	case "translate":
		r = TranslateFunction(val, text("from", ""), text("to", ""))
	default:
		t.Fatalf("function %q", fn)
	}
	if err != nil {
		return describe(err)
	}
	checkValue(t, TypeString, r)
	return Notation(TypeString, r)
}

var shiftPlaces = regexp.MustCompile(` BY (\w+) PLACES`)
var shiftUpTo = regexp.MustCompile(` UP TO (\w+)`)
var shiftDeleting = regexp.MustCompile(` (LEFT DELETING LEADING|RIGHT DELETING TRAILING) (\w+)`)

var charsTarget = regexp.MustCompile(`a(?:\+o)?(?:\(l\))?`)

// statement, operands, expected
func charsStatementCell(t *testing.T, cols []string, _ string) string {
	stmt := strings.TrimSuffix(cols[0], ".")
	ops := substringOperands(t, cols[1])
	field := ops["a"]
	// the target is a or a subfield of it: a+o(l), a+o, a(l); the statement is then written with a
	target := charsTarget.FindString(stmt)
	stmt = strings.Replace(stmt, " "+target, " a", 1)
	a := &calcCellOperand{t: field.t, v: field.v}
	write := func(v any) { field.v = v }
	if target != "a" {
		sub, err := resolveSubfield(t, ops, target)
		if err != nil {
			return describe(err) + "," + Notation(field.t, field.v)
		}
		a, write = &calcCellOperand{t: sub.t, v: sub.v}, sub.write
	}
	operand := func(name string) *calcCellOperand {
		if op := ops[name]; op != nil {
			return op
		}
		t.Fatalf("operand %q of %q", name, cols[0])
		return nil
	}
	var r string
	var subrc int32 = -1
	switch {
	case strings.HasPrefix(stmt, "CONDENSE"):
		r = CondenseStatement(a.t, a.v.(string), strings.HasSuffix(stmt, " NO-GAPS"))
	case strings.HasPrefix(stmt, "TRANSLATE a USING "):
		r = TranslateStatement(a.v.(string), operand(strings.TrimPrefix(stmt, "TRANSLATE a USING ")).v.(string))
	case strings.HasPrefix(stmt, "OVERLAY a WITH "):
		rest := strings.TrimPrefix(stmt, "OVERLAY a WITH ")
		with, mask, only := rest, "", false
		if w, m, ok := strings.Cut(rest, " ONLY "); ok {
			with, mask, only = w, operand(m).v.(string), true
		}
		r, subrc = OverlayStatement(a.v.(string), operand(with).v.(string), only, mask)
	case strings.HasPrefix(stmt, "SHIFT a"):
		spec := ShiftSpec{Right: strings.Contains(stmt, " RIGHT"), Circular: strings.HasSuffix(strings.TrimSuffix(stmt, " IN BYTE MODE"), " CIRCULAR")}
		if m := shiftPlaces.FindStringSubmatch(stmt); m != nil {
			n, err := StatementInteger(IntArg(operand(m[1]).t, operand(m[1]).v))
			if err != nil {
				return describe(err)
			}
			spec.Places = &n
		}
		if m := shiftUpTo.FindStringSubmatch(stmt); m != nil {
			s := operand(m[1]).v.(string)
			spec.UpTo = &s
		}
		if m := shiftDeleting.FindStringSubmatch(stmt); m != nil {
			s := operand(m[2]).v.(string)
			spec.Deleting = &s
			spec.Right = strings.HasPrefix(m[1], "RIGHT")
		}
		r, subrc = Shift(a.t, a.v.(string), spec)
	default:
		t.Fatalf("statement %q", cols[0])
	}
	checkValue(t, a.t, r)
	write(r)
	checkValue(t, field.t, field.v)
	out := Notation(field.t, field.v)
	if subrc >= 0 {
		out += fmt.Sprintf(" sy-subrc=%d", subrc)
	}
	return out
}
