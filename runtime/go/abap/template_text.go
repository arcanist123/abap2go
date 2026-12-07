package abap

// The texts of a string template that are made from the characters of a value: the XML Schema form of XSD = YES and the
// conversion ALPHA = IN and OUT (docs/spec/templates.md), and the chaining operator &&.

import (
	"encoding/base64"
	"fmt"
	"math"
	"strconv"
	"strings"
	"unicode"
)

// ChainOperand is a data object, literal or value of a function that && chains.
type ChainOperand struct {
	Type  Type
	Value any
}

// Chain is a && b && …: ABAP text, the value of a string. Each operand gives the text of |{ x }|, so a c, n, d or t
// loses its trailing blanks and a number is formatted. The error is an *Exception or a *RuntimeError.
func Chain(operands ...ChainOperand) (string, error) {
	var b strings.Builder
	for _, o := range operands {
		text, err := Embed(nil, o.Type, o.Value) // without options nothing of a session is read
		if err != nil {
			return "", err
		}
		if textLen(text) > maxTemplateWidth-b.Len()/2 {
			return "", errStringSizeTooLarge
		}
		b.WriteString(text)
	}
	return b.String(), nil
}

// MustEmbed is the text of |{ x }| without format options, for generated code: ABAP text. An error panics, to be
// caught by a TRY or end the program.
func MustEmbed(t Type, v any) string {
	switch t.Kind {
	case KindString:
		return v.(string)
	case KindI:
		return FromUTF8(strconv.FormatInt(int64(v.(int32)), 10))
	}
	text, err := Embed(nil, t, v) // without options nothing of a session is read
	if err != nil {
		panic(err)
	}
	return text
}

// MustEmbedWith is the text of |{ x options }| for generated code: ABAP text, as Embed gives it. An error panics, to
// be caught by a TRY or end the program.
func MustEmbedWith(session *Session, t Type, v any, list ...TemplateSetting) string {
	text, err := Embed(session, t, v, list...)
	if err != nil {
		panic(err)
	}
	return text
}

// MustEmbedCalculated is the text of |{ e options }| for an arithmetic expression, for generated code: ABAP text, as
// EmbedCalculated gives it. An error panics, to be caught by a TRY or end the program.
func MustEmbedCalculated(session *Session, e Expr, list ...TemplateSetting) string {
	text, err := EmbedCalculated(session, e, list...)
	if err != nil {
		panic(err)
	}
	return text
}

// MustJoin is the text of a string template or of a chain of &&, for generated code: the texts of its parts, each the
// ABAP text of a literal part or of an operand, one after the other. A text longer than a string can hold raises
// CX_SY_STRING_SIZE_TOO_LARGE, which panics, to be caught by a TRY or end the program.
func MustJoin(parts ...string) string {
	length := 0
	for _, p := range parts {
		if textLen(p) > maxTemplateWidth-length {
			panic(errStringSizeTooLarge)
		}
		length += textLen(p)
	}
	var b strings.Builder
	b.Grow(2 * length)
	for _, p := range parts {
		b.WriteString(p)
	}
	return b.String()
}

// xsdText is the XML Schema form of a value. The XML characters of a text are not escaped.
func xsdText(x templateOperand) (string, error) {
	if x.calculated != nil {
		return FromUTF8(shortestFraction(x.calculated.plain())), nil
	}
	switch x.t.Kind {
	case KindC:
		return textTrimRight(x.v.(string), " "), nil
	case KindString:
		return x.v.(string), nil
	case KindN:
		// every character of the field is to be a digit
		s := x.v.(string)
		if len(textDigits(s)) != len(s) {
			return "", errNoNumber
		}
		return s, nil
	case KindD:
		s := x.v.(string)
		return s[:8] + unit('-') + s[8:12] + unit('-') + s[12:], nil
	case KindT:
		s := x.v.(string)
		return s[:4] + unit(':') + s[4:8] + unit(':') + s[8:], nil
	case KindX, KindXString:
		b := x.v.(string)
		if x.t.Kind == KindX {
			b = strings.TrimRight(b, "\x00") // as the trailing blanks of a c
		}
		return FromUTF8(base64.StdEncoding.EncodeToString([]byte(b))), nil
	case KindUtclong:
		u := x.v.(Utclong)
		if u == 0 {
			return "", nil
		}
		s := formatUtclong(u)
		return FromUTF8(s[:10] + "T" + strings.TrimSuffix(strings.TrimRight(s[11:], "0"), ".") + "Z"), nil
	case KindI, KindInt8, KindB, KindS, KindP:
		d, ok := numericDecimal(x.t, x.v)
		if !ok {
			panic(fmt.Sprintf("abap: no number %v in a string template", x.t))
		}
		return FromUTF8(shortestFraction(d.plain())), nil
	case KindF:
		return FromUTF8(xsdFloat(x.v.(float64))), nil
	case KindDecfloat16, KindDecfloat34:
		d := x.v.(Decfloat).decimal()
		if !d.special() {
			return FromUTF8(decfloatString(d)), nil
		}
		switch {
		case d.isInf() && !d.neg:
			return FromUTF8("Infinity"), nil
		case d.isInf():
			return FromUTF8("-Infinity"), nil
		case d.neg:
			return FromUTF8("-NaN"), nil
		}
		return FromUTF8("NaN"), nil
	}
	panic(fmt.Sprintf("abap: no XML Schema text of %v", x.t))
}

// shortestFraction drops the trailing zeros of the decimals, one decimal staying: 1.50 is 1.5, 7.00 is 7.0.
func shortestFraction(number string) string {
	if !strings.Contains(number, ".") {
		return number
	}
	number = strings.TrimRight(number, "0")
	if strings.HasSuffix(number, ".") {
		number += "0"
	}
	return number
}

// xsdFloat is an f in scientific notation, its 17 digits without trailing zeros, one decimal staying: 1.5E0,
// 9.9999999999999995E-8. Zero is 0.
func xsdFloat(v float64) string {
	switch {
	case math.IsNaN(v):
		return "NaN"
	case math.IsInf(v, 1):
		return "INF"
	case math.IsInf(v, -1):
		return "-INF"
	case v == 0:
		return "0"
	}
	digits, adj := significant(floatDecimal(v, 17), 17)
	fraction := strings.TrimRight(digits[1:], "0")
	if fraction == "" {
		fraction = "0"
	}
	sign := ""
	if v < 0 {
		sign = "-"
	}
	return fmt.Sprintf("%s%s.%sE%d", sign, digits[:1], fraction, adj)
}

// isAlphaBlank is true for the characters ALPHA = IN and OUT take for blanks: the white space of Unicode and the four
// separators U+001C to U+001F.
func isAlphaBlank(u rune) bool { return unicode.IsSpace(u) || u >= 0x1C && u <= 0x1F }

func unitAt(t string, i int) rune { return rune(t[2*i])<<8 | rune(t[2*i+1]) }

// alphaText is ALPHA = IN (in) or OUT of the characters of a c, n or string, with its length: WIDTH, or without it or
// with 0 that of the c, d or t target field where it applies (OptionTargetLength other than 0) and else that of the
// operand. The characters that are kept are cut only at the length of a target field.
//
// A text of digits only, blanks around it aside, loses its leading zeros, one digit staying, and is filled to the
// length with zeros on the left (IN) or with blanks on the right (OUT). Any other text loses its trailing blanks only
// and is filled with blanks.
func alphaText(value string, in bool, s *settings) (string, error) {
	first, end := 0, textLen(value)
	for end > 0 && isAlphaBlank(unitAt(value, end-1)) {
		end--
	}
	for first < end && isAlphaBlank(unitAt(value, first)) {
		first++
	}
	kept := value[:2*end]
	digits := first < end && len(textDigits(value[2*first:2*end])) == 2*(end-first)
	if digits {
		for first < end-1 && unitAt(value, first) == '0' {
			first++
		}
		kept = value[2*first : 2*end]
	}
	length := int64(textLen(value))
	if width := int64(s.get(OptionWidth, 0)); width != 0 {
		length = width
	} else if s.given[OptionTargetLength] && s.number[OptionTargetLength] > 0 {
		length = int64(s.number[OptionTargetLength])
		kept = kept[:2*min(int64(textLen(kept)), length)]
	}
	if length > maxTemplateWidth {
		return "", errStringSizeTooLarge
	}
	fill := int(max(length-int64(textLen(kept)), 0))
	if digits && in {
		return repeatText('0', fill) + kept, nil
	}
	return kept + repeatText(' ', fill), nil
}
