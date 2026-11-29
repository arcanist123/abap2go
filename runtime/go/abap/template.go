package abap

// String templates: the text of an embedded expression |{ x options }| (docs/spec/templates.md). Embed formats a data
// object, literal or value of a function, EmbedCalculated an arithmetic expression; the text of the numbers is made in
// template_number.go, those of XSD and ALPHA in template_text.go and what the options take from the session (CURRENCY,
// NUMBER, DATE, TIME, TIMESTAMP, COUNTRY) in template_session.go. TIMEZONE is not specified yet and does not exist
// here.

import (
	"fmt"
	"math"
	"strings"
	"unicode"
)

// TemplateOption is a format option of an embedded expression.
type TemplateOption uint8

const (
	OptionWidth TemplateOption = iota + 1
	OptionAlign
	OptionPad
	OptionCase
	OptionSign
	OptionZero
	OptionDecimals
	OptionStyle
	OptionExponent
	OptionXSD
	OptionAlpha
	OptionCurrency
	OptionNumber
	OptionDate
	OptionTime
	OptionTimestamp
	OptionCountry
	templateOptions
)

// The values the keywords of the options stand for, as the constants of CL_ABAP_FORMAT number them.
const (
	AlignLeft   int32 = 1
	AlignRight  int32 = 2
	AlignCenter int32 = 3

	CaseRaw   int32 = 0
	CaseUpper int32 = 1
	CaseLower int32 = 2

	SignLeft       int32 = 1
	SignLeftPlus   int32 = 2
	SignLeftSpace  int32 = 3
	SignRight      int32 = 4
	SignRightPlus  int32 = 5
	SignRightSpace int32 = 6

	ZeroYes int32 = 0
	ZeroNo  int32 = 1

	StyleNone                      int32 = -1 // the form without the option
	StyleSimple                    int32 = 0
	StyleSignAsPostfix             int32 = 1
	StyleScalePreserving           int32 = 2
	StyleScientific                int32 = 3
	StyleScientificWithLeadingZero int32 = 4
	StyleScalePreservingScientific int32 = 5
	StyleEngineering               int32 = 6

	XSDNo  int32 = 0
	XSDYes int32 = 1 // any other value is as XSDNo

	AlphaRaw int32 = 0
	AlphaOut int32 = 1
	AlphaIn  int32 = 2

	NumberRaw         int32 = 0 // -1 is the same
	NumberUser        int32 = 1
	NumberEnvironment int32 = 2

	DateRaw         int32 = 0
	DateUser        int32 = 1
	DateISO         int32 = 2
	DateEnvironment int32 = 3

	TimeRaw         int32 = 0
	TimeISO         int32 = 1
	TimeUser        int32 = 2
	TimeEnvironment int32 = 3

	TimestampNone        int32 = -1 // the form without the option
	TimestampRaw         int32 = 0
	TimestampSpace       int32 = 1
	TimestampUser        int32 = 2
	TimestampISO         int32 = 3
	TimestampEnvironment int32 = 4

	// ExponentPreserve is EXPONENT = cl_abap_format=>exp_preserve: the exponent of the scientific notation.
	ExponentPreserve int32 = math.MaxInt32
)

// TemplateSetting is one option of an embedded expression with its value: a data object of type Type, converted to i
// for every option but PAD, CURRENCY and COUNTRY, whose value is the ABAP text of a character-like data object. A
// keyword is the i it stands for (Setting).
type TemplateSetting struct {
	Option TemplateOption
	Type   Type
	Value  any
}

// Setting is an option set to a keyword or to another number known at build time.
func Setting(o TemplateOption, n int32) TemplateSetting {
	return TemplateSetting{Option: o, Type: TypeI, Value: n}
}

// maxTemplateWidth is the longest string in characters: 2,145,386,496 bytes.
const maxTemplateWidth = 2145386496 / 2

// settings are the options of one embedded expression, their values converted.
type settings struct {
	session *Session // of the embedded expression, nil for an operand of &&
	number  [templateOptions]int32
	given   [templateOptions]bool
	pad     string // one code unit
	// currency and country are the keys of CURRENCY and COUNTRY, without trailing blanks
	currency, country string
}

// get is the value of an option, or def without it.
func (s *settings) get(o TemplateOption, def int32) int32 {
	if s.given[o] {
		return s.number[o]
	}
	return def
}

// convertSettings converts the values to i in the order in which the options are written; the first one that does not
// convert raises its exception.
func convertSettings(list []TemplateSetting) (*settings, error) {
	s := &settings{pad: unit(' ')}
	for _, o := range list {
		if o.Option < OptionWidth || o.Option >= templateOptions {
			panic(fmt.Sprintf("abap: no format option %d", o.Option))
		}
		if o.Option == OptionPad {
			if p := o.Value.(string); p != "" {
				s.pad = p[:2]
			}
			continue
		}
		switch o.Option {
		case OptionCurrency:
			s.currency, s.given[o.Option] = customizingKey(o.Value.(string), currencyKeyLength), true
			continue
		case OptionCountry:
			s.country, s.given[o.Option] = customizingKey(o.Value.(string), countryKeyLength), true
			continue
		}
		v, err := Convert(o.Type, o.Value, TypeI)
		if err != nil {
			return nil, err
		}
		s.number[o.Option], s.given[o.Option] = v.(int32), true
	}
	return s, nil
}

// check is CX_SY_STRG_FORMAT for a value that names no format.
func (s *settings) check(o TemplateOption, first, last int32) error {
	if s.given[o] && (s.number[o] < first || s.number[o] > last) {
		return errStrgFormat
	}
	return nil
}

// Embed is the text of |{ x options }| for x of type t: ABAP text. The options that read the user settings or the
// customizing take them from the session. The error is an *Exception or a *RuntimeError.
func Embed(session *Session, t Type, v any, list ...TemplateSetting) (string, error) {
	return templateText(session, func() (templateOperand, error) { return templateOperand{t: t, v: v}, nil }, list)
}

// EmbedCalculated is the text of |{ e options }| for an arithmetic expression: calculated in the calculation type of its
// operands, a p with the decimals it would have in a string.
func EmbedCalculated(session *Session, e Expr, list ...TemplateSetting) (string, error) {
	return templateText(session, func() (templateOperand, error) { return calculatedOperand(e) }, list)
}

// templateOperand is what an embedded expression formats: a data object, or a calculated p as its exact decimal
// with the scale of the calculation.
type templateOperand struct {
	t          Type
	v          any
	calculated *decimal
}

func calculatedOperand(e Expr) (templateOperand, error) {
	var s scanState
	e.scan(&s)
	ct := s.calcType()
	n, err := evaluate(e, ct, false)
	if err != nil {
		return templateOperand{}, err
	}
	if ct == CalcP {
		d, err := pRounded(n.d)
		if err != nil {
			return templateOperand{}, err
		}
		if d.exp > 0 {
			d = d.roundAway(0)
		}
		return templateOperand{t: Type{Kind: KindP}, calculated: &d}, nil
	}
	t, v, err := valueOfType(ct, n)
	return templateOperand{t: t, v: v}, err
}

func templateText(session *Session, operand func() (templateOperand, error),
	list []TemplateSetting) (string, error) {
	x, err := operand()
	if err != nil {
		return "", err
	}
	s, err := convertSettings(list)
	if err != nil {
		return "", err
	}
	s.session = session
	// a country that is not in the customizing is reported before the values of the other options are checked
	if err := s.checkCountry(); err != nil {
		return "", err
	}
	xsd := s.get(OptionXSD, XSDNo) == XSDYes
	stamp := s.isTimestamp(x)
	// with XSD = YES and on a time stamp in a p the value of ZERO is not checked
	if !xsd && !(stamp && x.t.Kind == KindP) {
		if err := s.check(OptionZero, ZeroYes, ZeroNo); err != nil {
			return "", err
		}
	}
	alpha := s.get(OptionAlpha, AlphaRaw)
	if alpha == AlphaIn || alpha == AlphaOut {
		text, err := alphaText(x.v.(string), alpha == AlphaIn, s)
		if err != nil {
			return "", err
		}
		return caseMapped(text, s), nil // ALIGN and PAD are excluded, and the value of CASE is not checked
	}
	numeric := isNumeric(x.t.Kind)
	var text string
	if !numeric || s.get(OptionZero, ZeroYes) != ZeroNo || !x.isZero() {
		switch {
		case xsd:
			text, err = xsdText(x)
		case stamp:
			numeric = false // SIGN does not apply to a time stamp, and CASE applies to its text
			text, err = timestampText(x, s)
		case numeric:
			var n string
			if n, err = localizedNumberText(x, s); err == nil {
				text = FromUTF8(n)
			}
		case x.t.Kind == KindD && (s.given[OptionDate] || s.given[OptionCountry]):
			text, err = dateText(x.v.(string), s)
		case x.t.Kind == KindT && (s.given[OptionTime] || s.given[OptionCountry]):
			text, err = timeText(x.v.(string), s)
		default:
			text, err = characterText(x.t, x.v, s)
		}
		if err != nil {
			return "", err
		}
		if err := s.check(OptionAlign, AlignLeft, AlignCenter); err != nil {
			return "", err
		}
		if !stamp {
			if err := s.check(OptionSign, 0, SignRightSpace); err != nil {
				return "", err
			}
		}
		if numeric {
			text = signed(text, s.get(OptionSign, SignLeft))
		}
		// the Base64 text of XSD = YES keeps its case
		if !xsd || x.t.Kind != KindX && x.t.Kind != KindXString {
			// a number takes the case of its letters (the E of an exponent); a value that names no case is checked for
			// a number with XSD = YES only
			if (!numeric || xsd) && text != "" {
				if err := s.check(OptionCase, CaseRaw, CaseLower); err != nil {
					return "", err
				}
			}
			text = caseMapped(text, s)
		}
	}
	// An ALPHA that names no format is as RAW. For a c or n whose text is shorter than the field ABAP leaves the rest
	// as it was in memory, unless WIDTH gives the length
	if alpha != AlphaRaw && (x.t.Kind == KindC || x.t.Kind == KindN) && s.get(OptionWidth, 0) == 0 &&
		textLen(text) < textLen(x.v.(string)) {
		return "", &RuntimeError{Name: "RUNT_INTERNAL_ERROR", Text: "a value of ALPHA that has no result"}
	}
	return padded(text, s)
}

// caseMapped applies CASE; a value that names no case changes nothing.
func caseMapped(text string, s *settings) string {
	switch s.get(OptionCase, CaseRaw) {
	case CaseUpper:
		return mapUnits(text, upperUnit)
	case CaseLower:
		return mapUnits(text, lowerUnit)
	}
	return text
}

var errNoWidthResult = &RuntimeError{Name: "RUNT_INTERNAL_ERROR", Text: "a width of a string template that has no result"}

// padded applies WIDTH, ALIGN and PAD.
func padded(text string, s *settings) (string, error) {
	if !s.given[OptionWidth] {
		return text, nil
	}
	width, length := int64(s.number[OptionWidth]), int64(textLen(text))
	align := s.get(OptionAlign, AlignLeft)
	// two widths give no result in ABAP, which ends the session or does not return
	if width < 0 && align == AlignCenter || width-length < math.MinInt32 {
		return "", errNoWidthResult
	}
	if width <= length {
		return text, nil
	}
	if width > maxTemplateWidth {
		return "", errStringSizeTooLarge
	}
	n := int(width - length)
	left := 0
	switch align {
	case AlignRight:
		left = n
	case AlignCenter:
		left = n / 2
	}
	return strings.Repeat(s.pad, left) + text + strings.Repeat(s.pad, n-left), nil
}

// signed gives the text of a number its sign; a text without '-' in front counts as positive.
func signed(text string, sign int32) string {
	if text == "" {
		return text
	}
	magnitude, negative := strings.CutPrefix(text, unit('-'))
	plus := func(c byte) string {
		if negative {
			return unit('-')
		}
		return unit(c)
	}
	switch sign {
	case SignLeftPlus:
		return plus('+') + magnitude
	case SignLeftSpace:
		return plus(' ') + magnitude
	case SignRight:
		if negative {
			return magnitude + unit('-')
		}
		return magnitude
	case SignRightPlus:
		return magnitude + plus('+')
	case SignRightSpace:
		return magnitude + plus(' ')
	}
	return text
}

// characterText is the text of a value that is no number. DECIMALS applies to a utclong.
func characterText(t Type, v any, s *settings) (string, error) {
	switch t.Kind {
	case KindC, KindN, KindD, KindT:
		return textTrimRight(v.(string), " "), nil
	case KindString:
		return v.(string), nil
	case KindX, KindXString:
		return FromUTF8(fmt.Sprintf("%X", v.(string))), nil
	case KindUtclong:
		u := v.(Utclong)
		d := s.get(OptionDecimals, math.MinInt32)
		switch {
		case d == math.MinInt32 && u == 0:
			return repeatText(' ', 27), nil
		case d == math.MinInt32:
			return FromUTF8(formatUtclong(u)), nil
		case d < 0 || d > 7:
			return "", errNoDateTime
		}
		length := 19
		if d > 0 {
			length += 1 + int(d)
		}
		if u == 0 {
			return repeatText(' ', length), nil
		}
		return FromUTF8(formatUtclong(u)[:length]), nil // the further decimals are cut off
	}
	panic(fmt.Sprintf("abap: no text of %v in a string template", t))
}

// isNumeric is true for the kinds that take the options of numbers.
func isNumeric(k Kind) bool {
	switch k {
	case KindI, KindInt8, KindB, KindS, KindP, KindF, KindDecfloat16, KindDecfloat34:
		return true
	}
	return false
}

// isZero reports a number that is zero, of either sign; an infinity or a NaN is none.
func (x templateOperand) isZero() bool {
	if x.calculated != nil {
		return x.calculated.isZero()
	}
	if x.t.Kind == KindF {
		return x.v.(float64) == 0
	}
	d, ok := numericDecimal(x.t, x.v)
	return ok && d.isZero()
}

// mapUnits maps every UTF-16 code unit of the text; the halves of a surrogate pair stay.
func mapUnits(text string, m func(rune) rune) string {
	b := []byte(text)
	for i := 0; i+1 < len(b); i += 2 {
		u := m(rune(b[i])<<8 | rune(b[i+1]))
		b[i], b[i+1] = byte(u>>8), byte(u)
	}
	return string(b)
}

// upperUnit and lowerUnit are the case mappings of to_upper( ) and to_lower( ): the simple case mappings of Unicode,
// without the letters of its version 17 (case_upper.tsv holds the upper case).
func upperUnit(u rune) rune {
	if u == 0xA7CF || u == 0xA7D3 || u == 0xA7D5 {
		return u
	}
	return unicode.ToUpper(u)
}

func lowerUnit(u rune) rune {
	if u == 0xA7CE || u == 0xA7D2 || u == 0xA7D4 {
		return u
	}
	return unicode.ToLower(u)
}
