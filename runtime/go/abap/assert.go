package abap

import "strconv"

// ASSERT: a condition that does not hold ends the program with the runtime error ASSERTION_FAILED. A comparison shows its operands in the
// text of the error. They become texts only when the comparison has failed.

// maxShown is the number of characters of an operand that are shown.
const maxShown = 1000

const assertText = "the condition of ASSERT does not hold"

// Assert is ASSERT with a condition whose operands are not shown.
func Assert(holds bool) {
	if !holds {
		panic(&RuntimeError{Name: "ASSERTION_FAILED", Text: assertText})
	}
}

// AssertFails ends the program: the comparison left op right of an ASSERT does not hold.
func AssertFails(left, op, right string) {
	panic(&RuntimeError{Name: "ASSERTION_FAILED", Text: assertText + ": " + left + " " + op + " " + right})
}

// Shown is the operand v of type t for AssertFails, as UTF-8: what |{ v }| gives, a character-like one in quotes.
func Shown(t Type, v any) string {
	return shown(templateOperand{t: t, v: v}, nil)
}

// ShownCalculated is Shown of a calculated operand: a number of its calculation type, or an expression that is calculated now.
func ShownCalculated(v any) string {
	switch v := v.(type) {
	case int32:
		return shown(templateOperand{t: TypeI, v: v}, nil)
	case int64:
		return shown(templateOperand{t: TypeInt8, v: v}, nil)
	case float64:
		return shown(templateOperand{t: TypeF, v: v}, nil)
	case Decimal:
		d, err := fromDecfloat(v, TypeDecfloat34)
		return shown(templateOperand{t: TypeDecfloat34, v: d}, err)
	case Expr:
		return shown(calculatedOperand(v))
	}
	return "?"
}

// shown never fails itself, as the program is to end with the error of the ASSERT.
func shown(x templateOperand, err error) string {
	if err != nil {
		return "?"
	}
	text, err := templateText(nil, func() (templateOperand, error) { return x, nil }, nil)
	if err != nil {
		return "?"
	}
	cut := textLen(text) > maxShown
	if cut {
		text = text[:2*maxShown]
	}
	s := ToUTF8(text)
	if !isNumeric(x.t.Kind) {
		s = strconv.Quote(s)
	}
	if cut {
		s += "..."
	}
	return s
}
