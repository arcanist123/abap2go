package abap

import (
	"regexp"
	"strings"
	"testing"
)

// The cells of the calculation type table, from testdata/calculation.tsv (its header explains the format), those on
// precedence and on overflow in every context, from calculation_contexts.tsv, those of the lossless calculation, from
// calculation_exact.tsv, and those of the special values, from special_calculation.tsv.
func TestCalculationTable(t *testing.T) { runTable(t, "calculation.tsv", 6, 1, calculationCell) }

func TestCalculationContextsTable(t *testing.T) {
	runTable(t, "calculation_contexts.tsv", 6, 1, calculationCell)
}

func TestCalculationExactTable(t *testing.T) {
	runTable(t, "calculation_exact.tsv", 6, 1, calculationCell)
}

func TestSpecialCalculationTable(t *testing.T) {
	runTable(t, "special_calculation.tsv", 6, 1, calculationCell)
}

// calcCellOperand is an operand column: type[value], <a>=type[value] or -.
type calcCellOperand struct {
	t       Type
	v       any
	generic bool
	set     error
}

func parseCellOperand(t *testing.T, col string) *calcCellOperand {
	if col == "-" {
		return nil
	}
	o := &calcCellOperand{}
	if rest, ok := strings.CutPrefix(col, "<a>="); ok {
		o.generic = true
		col = rest
	}
	name, value, _ := strings.Cut(col, "[")
	value = strings.TrimSuffix(value, "]")
	o.t = parseTypeName(t, name)
	o.v, o.set = cellValue(o.t, value)
	return o
}

func cellValue(typ Type, value string) (any, error) {
	if strings.HasPrefix(value, "@") {
		return specialValue(typ, value), nil
	}
	switch typ.Kind {
	case KindC, KindN, KindD, KindT:
		return textLeft(FromUTF8(value), typ.textLength(), ' '), nil
	case KindUtclong:
		return Utclong(0), nil
	}
	return Convert(TypeString, FromUTF8(value), typ)
}

// The statements on a result field: the assignment operators, ADD, SUBTRACT, MULTIPLY and DIVIDE.
var resultStatements = []struct {
	form *regexp.Regexp
	op   Op
}{
	{regexp.MustCompile(`^(?:r )?\+= (.*)$`), OpAdd},
	{regexp.MustCompile(`^(?:r )?-= (.*)$`), OpSubtract},
	{regexp.MustCompile(`^(?:r )?\*= (.*)$`), OpMultiply},
	{regexp.MustCompile(`^(?:r )?/= (.*)$`), OpDivide},
	{regexp.MustCompile(`^ADD (.*) TO (?:result|r)$`), OpAdd},
	{regexp.MustCompile(`^SUBTRACT (.*) FROM (?:result|r)$`), OpSubtract},
	{regexp.MustCompile(`^MULTIPLY (?:result|r) BY (.*)$`), OpMultiply},
	{regexp.MustCompile(`^DIVIDE (?:result|r) BY (.*)$`), OpDivide},
}

// A string template with one embedded expression and its format options.
var templateStatement = regexp.MustCompile(`^[|][{] (.*) [}][|]$`)

var exactExpression = regexp.MustCompile(`^EXACT (\S+)\( (.*) \)$`)

// binaryOnlyFunction finds a floating point function that has no decfloat34 form.
var binaryOnlyFunction = regexp.MustCompile(`\b(?:sin|cos|tan|asin|acos|atan|sinh|cosh|tanh)\( `)

// staticDecfloat tells whether the result field or an operand that is not generic is a decimal floating point
// number, which makes the calculation type decfloat34 at build time.
func staticDecfloat(dst Type, ops map[string]*calcCellOperand) bool {
	isDecfloat := func(t Type) bool { return t.Kind == KindDecfloat16 || t.Kind == KindDecfloat34 }
	if isDecfloat(dst) {
		return true
	}
	for name, o := range ops {
		if name != "<a>" && !o.generic && isDecfloat(o.t) {
			return true
		}
	}
	return false
}

func calculationCell(t *testing.T, cols []string, want string) string {
	target, expr := cols[0], cols[1]
	ops := map[string]*calcCellOperand{}
	for i, name := range []string{"a", "b", "c"} {
		if o := parseCellOperand(t, cols[2+i]); o != nil {
			if o.t.Kind == KindUtclong {
				return "SYNTAX"
			}
			if o.set != nil {
				return "SET:" + describe(o.set)
			}
			checkValue(t, o.t, o.v)
			ops[name] = o
		}
	}
	if o := ops["a"]; o != nil && o.generic {
		ops["<a>"] = o
	}
	p := &exprParser{t: t, ops: ops}

	if target == "DATA" {
		var typ Type
		var r any
		var err error
		if n := p.parse(expr); n.convType != nil {
			typ = *n.convType
			r, err = conversionValue(n)
		} else {
			typ, r, err = CalculateInline(n.expr())
		}
		checkLeft(t, typ, r, err)
		prefix := TypeName(typ) + ":"
		if err != nil {
			if strings.HasPrefix(want, "EXC:") {
				return describe(err) // the special value table names no type with an exception
			}
			return prefix + describe(err)
		}
		return prefix + Notation(typ, r)
	}

	name, start, hasStart := strings.Cut(strings.TrimSuffix(target, "]"), "[")
	dst := parseTypeName(t, name)
	var before any // the value of the result field before the statement
	if hasStart {
		v, err := cellValue(dst, start)
		if err != nil {
			t.Fatalf("result field %s: %v", target, err)
		}
		checkValue(t, dst, v)
		before = v
	}
	if m := exactExpression.FindStringSubmatch(expr); m != nil && m[1] == "f" {
		return "SYNTAX"
	}
	if binaryOnlyFunction.MatchString(expr) && staticDecfloat(dst, ops) {
		return "SYNTAX"
	}
	r, err := calculationStatement(t, p, expr, dst, before)
	checkLeft(t, dst, r, err)
	if err == nil {
		return Notation(dst, r)
	}
	if hasStart && strings.Contains(want, ",") {
		// the expected outcome says what the result field holds afterwards
		if r == nil {
			r = before
		}
		return describe(err) + "," + Notation(dst, r)
	}
	return describe(err)
}

// calculationStatement is a statement on the result field of type dst: an assignment operator or one of its siblings
// on the value before, or result = expr. It returns the value of the field, or what an error leaves there, nil when
// the field keeps its value.
func calculationStatement(t *testing.T, p *exprParser, expr string, dst Type, before any) (any, error) {
	for _, s := range resultStatements {
		if m := s.form.FindStringSubmatch(expr); m != nil {
			if before == nil {
				t.Fatalf("%s: no start value", expr)
			}
			return Calculate(Binary(s.op, Operand(dst, before), p.parse(m[1]).expr()), dst)
		}
	}
	if m := templateStatement.FindStringSubmatch(expr); m != nil {
		x, options := splitTemplate(m[1])
		text, err := templateExpression(p.parse(x), templateSettings(t, options))
		if err != nil {
			return nil, err
		}
		return Convert(TypeString, text, dst)
	}
	if m := exactExpression.FindStringSubmatch(expr); m != nil {
		typ := dst
		if m[1] != "#" {
			typ = parseTypeName(t, strings.ReplaceAll(m[1], "_", "."))
		}
		n := p.parse(m[2])
		if n.op == "" {
			st, sv := n.value()
			r, err := ConvertExact(st, sv, typ)
			checkLeft(t, typ, r, err)
			if err != nil {
				return nil, err
			}
			return Convert(typ, r, dst)
		}
		r, err := CalculateExact(n.expr(), typ)
		checkLeft(t, typ, r, err)
		if err != nil {
			return nil, err
		}
		return Convert(typ, r, dst)
	}
	n := p.parse(expr)
	if n.convType == nil {
		return Calculate(n.expr(), dst)
	}
	r, err := conversionValue(n)
	if err != nil {
		return nil, err
	}
	return Convert(*n.convType, r, dst)
}

// conversionValue is the value of CONV type( ... ).
func conversionValue(n *cellNode) (any, error) {
	return attempt(func() (any, error) {
		_, v := n.value()
		return v, nil
	})
}
