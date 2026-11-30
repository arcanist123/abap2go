package abap

// The text of a number in a string template, with DECIMALS, STYLE and EXPONENT (docs/spec/templates.md). The text has
// '-' in front of a negative number; SIGN is applied to it afterwards.

import (
	"fmt"
	"math"
	"math/big"
	"strings"
)

const (
	// maxNumberText is the longest text of a decimal floating point number with options: further decimals are
	// rounded off, and a number whose other characters are more raises CX_SY_CONVERSION_OVERFLOW.
	maxNumberText = 8200
	// maxTemplateExponent is the largest EXPONENT of a decimal floating point number or with STYLE, either sign.
	maxTemplateExponent = 9999
	// maxFloatText is the longest text of an f in mathematical notation, a '-' not counted: "0." and 325 decimal
	// places, or, with an exponent, that many characters including it.
	maxFloatText = 327
	// maxTemplateZeros are the decimals DECIMALS gives an i, int8, b, s or p at most; more end the program.
	maxTemplateZeros = 14
)

// optionalInt is the value of an option, if the number is to be formatted with it.
type optionalInt struct {
	v   int32
	set bool
}

// asteriskText is the text of a number that has none: a special value, and SCIENTIFIC_WITH_LEADING_ZERO without a
// digit after the point.
var asteriskText = strings.Repeat("*", maxNumberText)

func templateNumberText(x templateOperand, s *settings) (string, error) {
	style := s.get(OptionStyle, StyleNone)
	decimals := optionalInt{s.number[OptionDecimals], s.given[OptionDecimals]}
	exponent := optionalInt{s.number[OptionExponent], s.given[OptionExponent]}
	if style < StyleNone || style > StyleEngineering ||
		decimals.set && (style == StyleScalePreserving || style == StyleScalePreservingScientific) ||
		exponent.set && style != StyleNone && style != StyleScientific {
		return "", errStrgFormat
	}
	if x.calculated != nil {
		if style == StyleNone {
			if !decimals.set {
				return x.calculated.plain(), nil
			}
			return packedText(*x.calculated, decimals.v)
		}
		return styledText(*x.calculated, style, decimals, exponent)
	}
	switch x.t.Kind {
	case KindF:
		v := x.v.(float64)
		if isSpecialFloat(v) {
			if style == StyleNone {
				return "", errOverflow
			}
			return asteriskText, nil
		}
		d := floatDecimal(v, 17)
		if style == StyleNone {
			return floatText(d, decimals, exponent), nil
		}
		d = d.normalized()
		d.neg = math.Signbit(v) // -0 keeps its sign
		return styledText(d, style, decimals, exponent)
	case KindDecfloat16, KindDecfloat34:
		d := x.v.(Decfloat).decimal()
		if d.special() {
			return asteriskText, nil
		}
		if style != StyleNone {
			return styledText(d, style, decimals, exponent)
		}
		format := decfloat34Format
		if x.t.Kind == KindDecfloat16 {
			format = decfloat16Format
		}
		return decfloatText(d, format, decimals, exponent)
	}
	d, ok := numericDecimal(x.t, x.v)
	if !ok {
		panic(fmt.Sprintf("abap: no number %v in a string template", x.t))
	}
	if style != StyleNone {
		return styledText(d, style, decimals, exponent)
	}
	// EXPONENT without STYLE applies to f and decimal floating point numbers only
	switch {
	case !decimals.set:
		return d.plain(), nil
	case x.t.Kind == KindP:
		return packedText(d, decimals.v)
	}
	return integerText(d, decimals.v)
}

// errTooManyDecimals ends the program: DECIMALS above 14 on an i, int8, b, s or p, an uncatchable exception per the
// keyword documentation, which names no runtime error.
var errTooManyDecimals = &RuntimeError{Name: "RUNT_INTERNAL_ERROR", Text: "DECIMALS above 14"}

// signOf is '-' for a negative number other than zero. A result rounded to zero keeps the sign of the number.
func signOf(d decimal) string {
	if d.neg && !d.isZero() {
		return "-"
	}
	return ""
}

// integerText is an i, int8, b or s with DECIMALS: that many zeros, 14 at most, or, below zero, without its last
// digits (cut off, not rounded).
func integerText(d decimal, decimals int32) (string, error) {
	if decimals > maxTemplateZeros {
		return "", errTooManyDecimals
	}
	sign := signOf(d)
	if decimals >= 0 {
		return sign + d.abs().roundAway(-int(decimals)).plain(), nil
	}
	cut := -int64(decimals)
	if cut > 40 {
		return sign + "0", nil
	}
	return sign + new(big.Int).Quo(d.coef, pow10(int(cut))).String(), nil
}

// packedText is a p with DECIMALS, rounded half away from zero to that many decimals, 14 at most; below zero, divided by
// that power of ten and rounded to an integer. The text is complete, however long.
func packedText(d decimal, decimals int32) (string, error) {
	if decimals > maxTemplateZeros {
		return "", errTooManyDecimals
	}
	scale := int64(-d.exp)
	places := int64(decimals)
	cut := scale - places // the digits that are rounded off
	var r decimal
	switch {
	case cut > 100: // more than the digits of any p
		r = decimal{coef: new(big.Int)}
	case places < 0: // the number divided by 10^-places, as an integer
		r = decimal{coef: d.coef, exp: -int(cut)}.roundAway(0)
	default:
		r = d.abs().roundAway(-int(places))
	}
	negative := d.neg && !d.isZero()
	// A negative number rounded to zero keeps its sign when at most half of its decimals, rounded up, are cut off,
	// or when the first digit cut off, or one before it, is not zero.
	if negative && r.isZero() && cut > (scale+1)/2 {
		negative = cut-1 <= 100 && new(big.Int).Quo(d.coef, pow10(int(cut-1))).Sign() != 0
	}
	if negative {
		return "-" + r.plain(), nil
	}
	return r.plain(), nil
}

// --- f

// floatText is an f without STYLE, from its 17-digit form d.
//
// EXPONENT = e follows the keyword documentation: the mantissa is d divided by 10^e, with no exponent for e = 0. An e
// greater than the exponent of d plus 16 leaves only zeros in the mantissa. If the digits before the decimal separator
// do not fit the text, the option is ignored. A positive e of more than three digits counts with its first three
// (1234 is 123). exp_preserve is scientific notation.
func floatText(d decimal, decimals, exponent optionalInt) string {
	if !exponent.set {
		if decimals.set {
			return floatDecimals(d, decimals.v, maxFloatText)
		}
		return floatPlain(d, maxFloatText-2)
	}
	adj := 0
	if !d.isZero() {
		adj = d.adjusted()
	}
	if exponent.v != ExponentPreserve {
		e := int(exponent.v)
		for e > 999 {
			e /= 10
		}
		suffix := ""
		if e != 0 {
			suffix = exponentText(e, 2)
		}
		if e > adj+16 {
			zero := "0"
			if decimals.set {
				zero = floatDecimals(decimal{coef: new(big.Int)}, decimals.v, maxFloatText-len(suffix))
			}
			return signOf(d) + zero + suffix
		}
		m := shifted(d, e)
		if d.isZero() {
			m = decimal{coef: new(big.Int)} // a zero mantissa, whatever e is
		}
		integer := m.integerDigits()
		switch {
		case integer > maxFloatText-len(suffix):
			return floatText(d, decimals, optionalInt{}) // the option is ignored
		case decimals.set:
			return floatDecimals(m, decimals.v, maxFloatText-len(suffix)) + suffix
		}
		return floatPlain(m, max(0, maxFloatText-len(suffix)-max(1, integer)-1)) + suffix
	}
	// exp_preserve: scientific notation
	var text string
	if !decimals.set {
		text = signOf(d) + shifted(d, adj).abs().normalized().plain()
	} else {
		places := min(max(int(decimals.v), 0), 16)
		r := shifted(d, adj).abs().roundAway(-places)
		if r.integerDigits() > 1 {
			adj++
			r = shifted(d, adj).abs().roundAway(-places)
		}
		text = signOf(d) + r.plain()
	}
	return text + exponentText(adj, 2)
}

// floatPlain is mathematical notation: at most places decimal places, rounded half away from zero, without trailing
// zeros. Zero is 0.
func floatPlain(d decimal, places int) string {
	r := d.abs()
	if -r.exp > places {
		r = r.roundAway(-places)
	}
	return signOf(d) + r.normalized().plain()
}

// floatDecimals is mathematical notation with DECIMALS, rounded from the 17 digits: 0 to 16 decimal places, zeros
// appended where the 17 digits have fewer, and fewer places where the text without its '-' would be longer than room.
func floatDecimals(d decimal, decimals int32, room int) string {
	places := min(max(int(decimals), 0), 16, max(0, room-max(1, d.integerDigits())-1))
	return signOf(d) + d.abs().roundAway(-places).plain()
}

// shifted is d divided by 10^e.
func shifted(d decimal, e int) decimal {
	return decimal{neg: d.neg, coef: d.coef, exp: d.exp - e}
}

// --- decimal floating point

// decimalPlaces is DECIMALS of a decimal floating point number or with STYLE: not given, or the number of decimals,
// below zero 0. No text holds more than maxNumberText of them, so a larger value counts as that.
func decimalPlaces(decimals optionalInt) (places int, given bool) {
	if !decimals.set {
		return 0, false
	}
	return min(max(int(decimals.v), 0), maxNumberText), true
}

// fitted is text(places) with places reduced, if need be, to keep it within maxNumberText characters: the decimals
// of a text with options are rounded off to fit.
func fitted(text func(places int) string, places int) string {
	t := text(places)
	if over := len(t) - maxNumberText; over > 0 && places > 0 {
		t = text(max(0, places-over))
	}
	return t
}

// decfloatText is a decimal floating point number without STYLE.
func decfloatText(d decimal, format decfloatFormat, decimals, exponent optionalInt) (string, error) {
	places, given := decimalPlaces(decimals)
	if !given {
		places = -1
	}
	switch {
	case !exponent.set:
		return limited(signOf(d), d.abs(), places, "")
	case exponent.v == ExponentPreserve:
		return scientific(reduced(d, format.maxExp), places), nil
	}
	return withExponent(d, exponent.v, places)
}

// withExponent is mathematical notation of d divided by 10^e, followed by the exponent; places is the number of
// decimals, or -1 for all without trailing zeros.
func withExponent(d decimal, e int32, places int) (string, error) {
	if e < -maxTemplateExponent || e > maxTemplateExponent {
		return "", errOverflow
	}
	return limited(signOf(d), shifted(d, int(e)).abs(), places, exponentText(int(e), 2))
}

// limited is sign, the magnitude m in mathematical notation and suffix, with places decimals (-1: all, without
// trailing zeros), at most maxNumberText characters in all.
func limited(sign string, m decimal, places int, suffix string) (string, error) {
	text := func(places int) string {
		if places < 0 {
			return m.normalized().plain()
		}
		return m.roundAway(-places).plain()
	}
	t := text(places)
	room := maxNumberText - len(sign) - len(suffix)
	if len(t) > room {
		integer, _, _ := strings.Cut(t, ".")
		if len(integer) > room {
			return "", errOverflow
		}
		t = text(max(0, room-len(integer)-1))
	}
	return sign + t + suffix, nil
}

// reduced drops the trailing zeros of the coefficient as far as the exponent stays at most maxExp; zero is 0.
func reduced(d decimal, maxExp int) decimal {
	r := d.normalized()
	if r.isZero() {
		return r
	}
	if r.exp > maxExp {
		r = r.roundAway(maxExp)
	}
	return r
}

// --- STYLE

// styledText is a number with STYLE; d has its own scale and sign, -0 included.
func styledText(d decimal, style int32, decimals, exponent optionalInt) (string, error) {
	places, given := decimalPlaces(decimals)
	if !given {
		places = -1
	}
	if exponent.set { // SCIENTIFIC only
		if exponent.v == ExponentPreserve {
			return scientific(reduced(d, decfloat34Format.maxExp), places), nil
		}
		return withExponent(d, exponent.v, places)
	}
	r := reduced(d, decfloat34Format.maxExp)
	switch style {
	case StyleSimple:
		return limited(signOf(d), r.abs(), places, "")
	case StyleSignAsPostfix:
		postfix := " "
		if signOf(d) != "" {
			postfix = "-"
		}
		return limited("", r.abs(), places, postfix)
	case StyleScalePreserving:
		return decfloatString(d), nil
	case StyleScientific:
		return scientific(r, places), nil
	case StyleScientificWithLeadingZero:
		return leadingZero(r, places), nil
	case StyleScalePreservingScientific:
		digits := d.digits()
		if len(digits) > 1 {
			digits = digits[:1] + "." + digits[1:]
		}
		sign := ""
		if d.neg {
			sign = "-"
		}
		return sign + digits + exponentText(d.adjusted(), 4), nil
	}
	return engineering(r, places), nil
}

// zeroWith is a zero with places decimals (-1: none) and the exponent 0.
func zeroWith(places int) string {
	return decimal{coef: new(big.Int), exp: -max(places, 0)}.plain() + "E+00"
}

// rounded is the coefficient of a non-zero r with digits significant digits at least, rounded half away from zero;
// a rounding that carries into one more digit gives digits+1 of them. adj is the exponent of the first digit.
func rounded(r decimal, digits int) (coefficient string, adj int) {
	adj = r.adjusted()
	coefficient = r.roundAway(adj - digits + 1).digits()
	if len(coefficient) > digits {
		adj++
	}
	return coefficient, adj
}

// scientific is d.dddE+nn, with places decimals (-1: the digits of the coefficient). A rounding that carries into
// one more digit keeps it: 9.995 with 2 decimals is 1.000E+01.
func scientific(r decimal, places int) string {
	if places > 0 {
		return fitted(func(places int) string { return scientificText(r, places) }, places)
	}
	return scientificText(r, places)
}

func scientificText(r decimal, places int) string {
	if r.isZero() {
		return zeroWith(places)
	}
	digits, adj := r.digits(), r.adjusted()
	if places >= 0 {
		digits, adj = rounded(r, places+1)
	}
	if len(digits) > 1 {
		digits = digits[:1] + "." + digits[1:]
	}
	return signOf(r) + digits + exponentText(adj, 2)
}

// leadingZero is 0.dddE+nn with places digits after the point (-1: those of the coefficient). Without a digit there
// is no text: asterisks.
func leadingZero(r decimal, places int) string {
	if places > 0 {
		return fitted(func(places int) string { return leadingZeroText(r, places) }, places)
	}
	return leadingZeroText(r, places)
}

func leadingZeroText(r decimal, places int) string {
	switch {
	case places == 0:
		return asteriskText
	case r.isZero():
		return zeroWith(places)
	}
	digits, adj := r.digits(), r.adjusted()
	if places > 0 {
		digits, adj = rounded(r, places)
		digits = digits[:places]
	}
	return signOf(r) + "0." + digits + exponentText(adj+1, 2)
}

// engineering has an exponent that is a multiple of 3 and a mantissa from 1 to below 1000.
func engineering(r decimal, places int) string {
	if places > 0 {
		return fitted(func(places int) string { return engineeringText(r, places) }, places)
	}
	return engineeringText(r, places)
}

func engineeringText(r decimal, places int) string {
	if r.isZero() {
		return zeroWith(places)
	}
	e := r.adjusted() / 3 * 3
	if r.adjusted() < e {
		e -= 3
	}
	m := shifted(r, e).abs()
	if places >= 0 {
		m = m.roundAway(-places)
		if m.integerDigits() > 3 {
			e += 3
			m = shifted(r, e).abs().roundAway(-places)
		}
	}
	return signOf(r) + m.plain() + exponentText(e, 2)
}
