package abap

import (
	"math"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of string templates: the text of one embedded expression, without format options (template.tsv), with
// those of layout, case and sign (template_options.tsv), with those of numbers (template_numbers.tsv), with XSD and
// ALPHA (template_xsd_alpha.tsv), of ALPHA assigned to a field of fixed
// length (template_alpha_target.tsv), with the options that read the session (template_session.tsv) and of special values
// (special_template.tsv), and the cells of && (template_chain.tsv). Cells with an option the runtime does not have are
// unsupported. The compiler decodes literal parts, so template_literals.tsv is run end to end only.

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

// The cells of ALPHA assigned to a field of fixed length: the content of the target after r = <template>. Those whose
// template is not one embedded data object a are run end to end only, as the build decides whether the length of the
// target applies.
// subfieldTarget is a target r+off(len), r+off or r(len) of the type before the offset.
var subfieldTarget = regexp.MustCompile(`^(\w+?)(?:\+(\d+))?(?:\((\d+)\))?$`)

// atoi is the number s, 0 for an empty s.
func atoi(t *testing.T, s string) int {
	if s == "" {
		return 0
	}
	n, err := strconv.Atoi(s)
	if err != nil {
		t.Fatalf("number %q", s)
	}
	return n
}

func TestTemplateAlphaTargetTable(t *testing.T) {
	single := regexp.MustCompile(`^\|\{ a (ALPHA = [^{}]*) \}\|$`)
	runTable(t, "template_alpha_target.tsv", 5, 1, func(t *testing.T, cols []string, _ string) string {
		m := single.FindStringSubmatch(cols[3])
		if m == nil {
			panic(notRun("a template whose length the build decides"))
		}
		typ := parseTypeName(t, cols[0])
		v := templateValue(t, typ, unbracket(cols[1]))
		checkValue(t, typ, v)
		settings := templateSettings(t, m[1])
		// a subfield target r+off(len) or r+off of an initial field r: the template goes into the subfield, of its
		// type and length, and the cell is the whole field
		sub := subfieldTarget.FindStringSubmatch(cols[2])
		if sub != nil && sub[2] == "" && sub[3] == "" {
			sub = nil
		}
		var base Type
		var off int32
		target := TypeString
		if sub != nil {
			base = parseTypeName(t, sub[1])
			off = int32(atoi(t, sub[2]))
			length := int32(atoi(t, sub[3]))
			target, _ = Substring(base, Initial(base).(string), off, length, sub[3] != "")
		} else if cols[2] != "string" {
			target = parseTypeName(t, cols[2])
		}
		if target.Kind != KindString {
			settings = append(settings, Setting(OptionTargetLength, AlphaTargetLength(target)))
		}
		r, err := attempt(func() (any, error) {
			text, err := Embed(templateSession(), typ, v, settings...)
			if err != nil {
				return nil, err
			}
			return Convert(TypeString, text, target)
		})
		if err != nil {
			return describe(err)
		}
		checkValue(t, target, r)
		if sub != nil {
			r = Overwrite(base, Initial(base).(string), off, r.(string))
		}
		return "[" + ToUTF8(r.(string)) + "]"
	})
}

// The session of a cell is a user of template_setup.json, and after a / the country SET COUNTRY chose. The expression
// is that of the value a.
func TestTemplateSessionTable(t *testing.T) {
	runSessionTable(t, "template_session.tsv")
}

// The cells of TIMEZONE, in the notation of template_session.tsv.
func TestTemplateTimezoneTable(t *testing.T) {
	runSessionTable(t, "template_timezone.tsv")
}

func runSessionTable(t *testing.T, name string) {
	sessions := map[string]*Session{}
	runTable(t, name, 6, 1, func(t *testing.T, cols []string, want string) string {
		s := sessions[cols[0]]
		if s == nil {
			user, country, _ := strings.Cut(cols[0], "/")
			var err error
			if s, err = LoadUserSetup("testdata/template_setup.json", user); err != nil {
				t.Fatal(err)
			}
			s.Country = country
			sessions[cols[0]] = s
		}
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		typ := parseTypeName(t, cols[1])
		v := templateValue(t, typ, unbracket(cols[2]))
		checkValue(t, typ, v)
		p := &exprParser{t: t, ops: map[string]*calcCellOperand{"a": {t: typ, v: v}}}
		x := p.parse(cols[3])
		r, err := attempt(func() (any, error) {
			if x.op == "" {
				xt, xv := x.value()
				return Embed(s, xt, xv, templateSettings(t, cols[4])...)
			}
			return EmbedCalculated(s, x.expr(), templateSettings(t, cols[4])...)
		})
		if err != nil {
			return describe(err)
		}
		return "[" + ToUTF8(r.(string)) + "]"
	})
}

// SET COUNTRY: the key is the first three code units without trailing blanks, compared as written; a blank first
// character or an empty value sets back the user's formats, and a key that is not in the setup the formats of
// unknownCountry, with sy-subrc 4. Z4 has the formats blank/4, Z5 X/5 and the user u1 blank/1.
func TestSetCountry(t *testing.T) {
	session, err := LoadUserSetup("testdata/template_setup.json", "u1")
	if err != nil {
		t.Fatal(err)
	}
	user := Country{DecimalNotation: ' ', DateFormat: '1', TimeFormat: '0'}
	z4 := session.Customizing.Countries["Z4"]
	for _, c := range []struct {
		before, value string
		subrc         int32
		formats       Country
	}{
		{"", "Z4", 0, z4},
		{"", "Z4 ", 0, z4},
		{"", "Z4        ", 0, z4},
		{"", "Z4 X", 0, z4},
		{"", "Z4XY", 4, unknownCountry},
		{"Z5", "z4", 4, unknownCountry},
		{"Z5", "XX", 4, unknownCountry},
		{"Z5", "12", 4, unknownCountry},
		{"Z5", " Z4", 0, user},
		{"Z4", "", 0, user},
		{"Z4", " ", 0, user},
		{"XX", "Z4", 0, z4},
	} {
		session.Country = c.before
		subrc := SetCountry(session, FromUTF8(c.value))
		formats := (&settings{session: session}).environmentFormats()
		if subrc != c.subrc || formats != c.formats {
			t.Errorf("%q then %q: sy-subrc %d, formats %q, want %d, %q", c.before, c.value, subrc, formats, c.subrc,
				c.formats)
		}
	}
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

// templateSession is the session the cells without a session of their own run in: the default settings and the country
// Z2 of template_setup.json, which the special values are formatted with.
func templateSession() *Session {
	z2 := Country{DecimalNotation: 'X', DateFormat: '2', TimeFormat: '0'}
	return &Session{Settings: DefaultSettings, Customizing: Customizing{Countries: map[string]Country{"Z2": z2}}}
}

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
	"EXPONENT": OptionExponent, "XSD": OptionXSD, "ALPHA": OptionAlpha, "CURRENCY": OptionCurrency,
	"NUMBER": OptionNumber, "DATE": OptionDate, "TIME": OptionTime, "TIMESTAMP": OptionTimestamp, "COUNTRY": OptionCountry,
	"TIMEZONE": OptionTimezone}

var templateKeywords = map[TemplateOption]map[string]int32{
	OptionAlign: {"LEFT": AlignLeft, "RIGHT": AlignRight, "CENTER": AlignCenter},
	OptionCase:  {"RAW": CaseRaw, "UPPER": CaseUpper, "LOWER": CaseLower},
	OptionSign: {"LEFT": SignLeft, "LEFTPLUS": SignLeftPlus, "LEFTSPACE": SignLeftSpace, "RIGHT": SignRight,
		"RIGHTPLUS": SignRightPlus, "RIGHTSPACE": SignRightSpace},
	OptionZero:   {"YES": ZeroYes, "NO": ZeroNo},
	OptionNumber: {"RAW": NumberRaw, "USER": NumberUser, "ENVIRONMENT": NumberEnvironment},
	OptionDate:   {"RAW": DateRaw, "USER": DateUser, "ISO": DateISO, "ENVIRONMENT": DateEnvironment},
	OptionTime:   {"RAW": TimeRaw, "ISO": TimeISO, "USER": TimeUser, "ENVIRONMENT": TimeEnvironment},
	OptionTimestamp: {"SPACE": TimestampSpace, "ISO": TimestampISO, "USER": TimestampUser,
		"ENVIRONMENT": TimestampEnvironment},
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
	if o == OptionCurrency || o == OptionCountry || o == OptionTimezone { // a character-like data object, a literal
		text := ""
		typ := TypeString
		if value == "space" || strings.HasPrefix(value, "'") {
			typ = TypeC(max(len(value)-2, 1))
		}
		if value != "space" {
			if len(value) < 2 || !strings.ContainsRune("'`", rune(value[0])) {
				t.Fatalf("format option value %q", value)
			}
			text = value[1 : len(value)-1]
		}
		return TemplateSetting{Option: o, Type: typ, Value: FromUTF8(text)}
	}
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

// splitTemplate splits an embedded expression into the expression and its format options, "-" for none.
func splitTemplate(text string) (x, options string) {
	for _, m := range templateOptionStart.FindAllStringSubmatchIndex(text, -1) {
		if m[4] >= 0 {
			return strings.TrimSpace(text[:m[0]]), text[m[0]:]
		}
	}
	return text, "-"
}

// MustEmbed takes a string and an i without Embed; the text is the same.
func TestMustEmbedFastPaths(t *testing.T) {
	for _, n := range []int32{0, 7, -1, -1000, math.MaxInt32, math.MinInt32} {
		want, err := Embed(nil, TypeI, n)
		if err != nil {
			t.Fatal(err)
		}
		if got := MustEmbed(TypeI, n); got != want {
			t.Errorf("MustEmbed(i, %d) = %q, want %q", n, ToUTF8(got), ToUTF8(want))
		}
	}
	for _, s := range []string{"", "a ", " \t"} {
		v := FromUTF8(s)
		want, err := Embed(nil, TypeString, v)
		if err != nil {
			t.Fatal(err)
		}
		if got := MustEmbed(TypeString, v); got != want {
			t.Errorf("MustEmbed(string, %q) = %q, want %q", s, ToUTF8(got), ToUTF8(want))
		}
	}
}

// MustEmbedWith gives the text Embed gives and raises its exception.
func TestMustEmbedWith(t *testing.T) {
	got := MustEmbedWith(nil, TypeI, int32(5), Setting(OptionWidth, 3), Setting(OptionAlign, AlignRight),
		TemplateSetting{Option: OptionPad, Type: TypeC(1), Value: FromUTF8("_")})
	if ToUTF8(got) != "__5" {
		t.Errorf("MustEmbedWith = %q", ToUTF8(got))
	}
	_, err := attempt(func() (any, error) {
		return MustEmbedWith(nil, TypeI, int32(5), TemplateSetting{Option: OptionWidth, Type: TypeC(1),
			Value: FromUTF8("x")}), nil
	})
	if describe(err) != "EXC:"+CxConversionNoNumber {
		t.Errorf("MustEmbedWith with WIDTH = 'x': %v", err)
	}
}

// MustJoin joins the texts of the parts and raises CX_SY_STRING_SIZE_TOO_LARGE beyond the longest string.
func TestMustJoin(t *testing.T) {
	if got := ToUTF8(MustJoin(FromUTF8("a "), "", FromUTF8("😀"))); got != "a 😀" {
		t.Errorf("MustJoin = %q", got)
	}
	if got := MustJoin(); got != "" {
		t.Errorf("MustJoin() = %q", got)
	}
	// two parts whose lengths together pass the limit, without allocating them: the check comes first
	half := strings.Repeat("\x00a", 1<<20)
	parts := make([]string, maxTemplateWidth/(1<<20)+1)
	for i := range parts {
		parts[i] = half
	}
	_, err := attempt(func() (any, error) { return MustJoin(parts...), nil })
	if describe(err) != "EXC:"+CxStringSizeTooLarge {
		t.Errorf("MustJoin beyond the limit: %v", err)
	}
}
