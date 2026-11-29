package abap

import (
	"fmt"
	"math"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of string templates: the text of one embedded expression, without format options (template.tsv), with
// those of layout, case and sign (template_options.tsv), with those of numbers (template_numbers.tsv), with XSD and
// ALPHA (template_xsd_alpha.tsv) and of special values (special_template.tsv), and the cells of &&
// (template_chain.tsv). Cells with an option the runtime does not have are unsupported. The compiler decodes literal
// parts, so template_literals.tsv is run end to end only.

func TestTemplateTable(t *testing.T) {
	runTable(t, "template.tsv", 4, 1, templateCell)
}

func TestSpecialTemplateTable(t *testing.T) {
	runTable(t, "special_template.tsv", 4, 1, templateCell)
}

func TestTemplateOptionsTable(t *testing.T) {
	runTable(t, "template_options.tsv", 4, 1, templateCell)
}

func TestTemplateNumbersTable(t *testing.T) {
	runTable(t, "template_numbers.tsv", 4, 1, templateCell)
}

func TestTemplateXSDAlphaTable(t *testing.T) {
	runTable(t, "template_xsd_alpha.tsv", 4, 1, templateCell)
}

func TestTemplateChainTable(t *testing.T) {
	runTable(t, "template_chain.tsv", 5, 1, func(t *testing.T, cols []string, _ string) string {
		var operands []ChainOperand
		for i := 0; i < 4; i += 2 {
			typ := parseTypeName(t, cols[i])
			v := templateValue(t, typ, unbracket(cols[i+1]))
			checkValue(t, typ, v)
			operands = append(operands, ChainOperand{typ, v})
		}
		r, err := attempt(func() (any, error) { return Chain(operands...) })
		if err != nil {
			return describe(err)
		}
		return "[" + ToUTF8(r.(string)) + "]"
	})
}

func templateCell(t *testing.T, cols []string, want string) string {
	if want == "SYNTAX" {
		// a generic operand takes only the options that every type takes, so the generic path has no such cell
		panic(notRun("a syntax error with static types"))
	}
	typ := parseTypeName(t, cols[0])
	v := templateValue(t, typ, unbracket(cols[1]))
	checkValue(t, typ, v)
	r, err := attempt(func() (any, error) { return Embed(templateSession(), typ, v, templateSettings(t, cols[2])...) })
	if err != nil {
		return describe(err)
	}
	return "[" + ToUTF8(r.(string)) + "]"
}

// templateSession is the session the cells run in: the default settings and empty customizing.
func templateSession() *Session { return &Session{Settings: DefaultSettings} }

// templateValue is the value of a cell: as cellValue, but a utclong is the one its text names, and the f written -0.0
// is the negative zero (a move of that text, a pending cell of conversion.tsv).
func templateValue(t *testing.T, typ Type, value string) any {
	if typ.Kind == KindF && value == "-0.0" {
		return math.Copysign(0, -1)
	}
	if typ.Kind == KindUtclong {
		return comparisonCellValue(t, typ, value)
	}
	v, err := cellValue(typ, value)
	if err != nil {
		t.Fatalf("%v %q: %v", typ, value, err)
	}
	return v
}

var templateOptionNames = map[string]TemplateOption{"WIDTH": OptionWidth, "ALIGN": OptionAlign, "PAD": OptionPad,
	"CASE": OptionCase, "SIGN": OptionSign, "ZERO": OptionZero, "DECIMALS": OptionDecimals, "STYLE": OptionStyle,
	"EXPONENT": OptionExponent, "XSD": OptionXSD, "ALPHA": OptionAlpha}

var templateKeywords = map[TemplateOption]map[string]int32{
	OptionAlign: {"LEFT": AlignLeft, "RIGHT": AlignRight, "CENTER": AlignCenter},
	OptionCase:  {"RAW": CaseRaw, "UPPER": CaseUpper, "LOWER": CaseLower},
	OptionSign: {"LEFT": SignLeft, "LEFTPLUS": SignLeftPlus, "LEFTSPACE": SignLeftSpace, "RIGHT": SignRight,
		"RIGHTPLUS": SignRightPlus, "RIGHTSPACE": SignRightSpace},
	OptionZero:  {"YES": ZeroYes, "NO": ZeroNo},
	OptionXSD:   {"YES": XSDYes, "NO": XSDNo},
	OptionAlpha: {"RAW": AlphaRaw, "OUT": AlphaOut, "IN": AlphaIn},
	OptionStyle: {"SIMPLE": StyleSimple, "SIGN_AS_POSTFIX": StyleSignAsPostfix,
		"SCALE_PRESERVING": StyleScalePreserving, "SCIENTIFIC": StyleScientific,
		"SCIENTIFIC_WITH_LEADING_ZERO": StyleScientificWithLeadingZero,
		"SCALE_PRESERVING_SCIENTIFIC":  StyleScalePreservingScientific, "ENGINEERING": StyleEngineering},
}

// An option name outside a literal, followed by "=".
var templateOptionStart = regexp.MustCompile("('[^']*'|`[^`]*`)|\\b([A-Z]+) = ")

// templateSettings reads the format options of a cell, "-" for none. A value is a keyword, or an operand or
// expression, in parentheses or not.
func templateSettings(t *testing.T, text string) []TemplateSetting {
	if text == "-" {
		return nil
	}
	var names []string
	var starts [][2]int // of each option: where its name and its value begin
	for _, m := range templateOptionStart.FindAllStringSubmatchIndex(text, -1) {
		if m[4] >= 0 {
			names = append(names, text[m[4]:m[5]])
			starts = append(starts, [2]int{m[0], m[1]})
		}
	}
	if len(starts) == 0 || starts[0][0] != 0 {
		t.Fatalf("format options %q", text)
	}
	list := make([]TemplateSetting, len(starts))
	for i, name := range names {
		o, ok := templateOptionNames[name]
		if !ok {
			panic(unsupported("the format option " + name))
		}
		end := len(text)
		if i+1 < len(starts) {
			end = starts[i+1][0]
		}
		value := strings.TrimSpace(text[starts[i][1]:end])
		if n, ok := templateKeywords[o][value]; ok {
			list[i] = Setting(o, n)
			continue
		}
		if strings.HasPrefix(value, "(") && strings.HasSuffix(value, ")") {
			value = value[1 : len(value)-1]
		}
		list[i] = templateSetting(t, o, value)
	}
	return list
}

// templateSetting is an option with the data object its value gives. The value is evaluated when the list is read; a
// value of these cells raises no exception before its conversion to i.
func templateSetting(t *testing.T, o TemplateOption, value string) TemplateSetting {
	if value == "-2147483648" {
		return Setting(o, math.MinInt32)
	}
	p := &exprParser{t: t, ops: map[string]*calcCellOperand{}}
	n := p.parse(value)
	var typ Type
	var v any
	if n.op == "" {
		typ, v = n.value()
	} else {
		r, err := Calculate(n.expr(), TypeI)
		if err != nil {
			t.Fatalf("%s: %v", value, err)
		}
		typ, v = TypeI, r
	}
	return TemplateSetting{Option: o, Type: typ, Value: v}
}

// templateExpression is |{ x }| inside an expression of a cell, x calculated if it is an arithmetic expression.
func templateExpression(x *cellNode, settings []TemplateSetting) (string, error) {
	if x.op == "" {
		t, v := x.value()
		return Embed(templateSession(), t, v, settings...)
	}
	return EmbedCalculated(templateSession(), x.expr(), settings...)
}

// The upper case the operators and CASE = UPPER map to: every UTF-16 code unit of the table, and no other.
func TestCaseUpperTable(t *testing.T) {
	listed := map[rune]bool{}
	runTable(t, "case_upper.tsv", 2, 1, func(t *testing.T, cols []string, _ string) string {
		u, err := strconv.ParseUint(cols[0], 16, 16)
		if err != nil {
			t.Fatalf("code unit %q: %v", cols[0], err)
		}
		listed[rune(u)] = true
		return fmt.Sprintf("%04X", upperUnit(rune(u)))
	})
	for u := rune(0); u <= 0xFFFF; u++ {
		if !listed[u] && upperUnit(u) != u {
			t.Errorf("%04X is not in the table and has an upper case", u)
		}
	}
}

// splitTemplate splits an embedded expression into the expression and its format options, "-" for none.
func splitTemplate(text string) (x, options string) {
	for _, m := range templateOptionStart.FindAllStringSubmatchIndex(text, -1) {
		if m[4] >= 0 {
			return strings.TrimSpace(text[:m[0]]), text[m[0]:]
		}
	}
	return text, "-"
}
