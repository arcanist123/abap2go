package abap

import (
	"strings"
	"testing"
)

// The cells of the bit expressions, from testdata/bit_expression.tsv (its header explains the format). The expression
// is put together from the runtime's functions as the compiler does it: every subfield resolved, in the order written,
// then the calculation length, the operands padded to it and the operators applied by their priorities.

func TestBitExpressionTable(t *testing.T) { runTable(t, "bit_expression.tsv", 4, 1, bitExpressionCell) }

// bitNode is a parsed bit expression: an operand, BIT-NOT of arg, or a binary operator.
type bitNode struct {
	leaf        string
	op          string
	arg         *bitNode
	left, right *bitNode
}

// parseBitExpression parses by the priorities BIT-NOT, BIT-AND, BIT-XOR, BIT-OR; binary operators from left to right.
func parseBitExpression(t *testing.T, text string) *bitNode {
	toks := strings.Fields(text)
	i := 0
	var or func() *bitNode
	unary := func() *bitNode { return nil }
	level := func(op string, next func() *bitNode) func() *bitNode {
		return func() *bitNode {
			left := next()
			for i < len(toks) && toks[i] == op {
				i++
				left = &bitNode{op: op, left: left, right: next()}
			}
			return left
		}
	}
	unary = func() *bitNode {
		switch toks[i] {
		case "BIT-NOT":
			i++
			return &bitNode{op: "BIT-NOT", arg: unary()}
		case "(":
			i++
			e := or()
			if toks[i] != ")" {
				t.Fatalf("expression %q", text)
			}
			i++
			return e
		}
		i++
		return &bitNode{leaf: toks[i-1]}
	}
	and := level("BIT-AND", func() *bitNode { return unary() })
	xor := level("BIT-XOR", and)
	or = level("BIT-OR", xor)
	e := or()
	if i != len(toks) {
		t.Fatalf("expression %q", text)
	}
	return e
}

func (e *bitNode) leaves() []string {
	switch {
	case e.leaf != "":
		return []string{e.leaf}
	case e.arg != nil:
		return e.arg.leaves()
	}
	return append(e.left.leaves(), e.right.leaves()...)
}

func (e *bitNode) eval(values map[string]string) string {
	switch {
	case e.leaf != "":
		return values[e.leaf]
	case e.arg != nil:
		return BitNot(e.arg.eval(values))
	}
	l, r := e.left.eval(values), e.right.eval(values)
	switch e.op {
	case "BIT-AND":
		return BitAnd(l, r)
	case "BIT-OR":
		return BitOr(l, r)
	}
	return BitXor(l, r)
}

// expression, operands, type of r, expected
func bitExpressionCell(t *testing.T, cols []string, _ string) string {
	e := parseBitExpression(t, cols[0])
	ops := substringOperands(t, cols[1])
	values := map[string]string{}
	var all []string
	for _, leaf := range e.leaves() {
		o, err := resolveSubfield(t, ops, leaf)
		if err != nil {
			return describe(err)
		}
		if o.t.Kind != KindX && o.t.Kind != KindXString {
			t.Fatalf("operand %q of type %v", leaf, o.t)
		}
		values[leaf] = o.v.(string)
		all = append(all, o.v.(string))
	}
	n := BitLength(all...)
	for k, v := range values {
		values[k] = BitPad(v, n)
	}
	typ := parseTypeName(t, cols[2])
	v, err := Convert(TypeXString, e.eval(values), typ)
	if err != nil {
		return describe(err)
	}
	return Notation(typ, v)
}
