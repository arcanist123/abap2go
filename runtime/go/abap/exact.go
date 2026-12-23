package abap

import (
	"math/big"
	"strings"
)

// EXACT of a data object, a lossless assignment: the move of a value into a type of its own,
// checked first, so that an exception leaves the target as it was.

// The exceptions of lossless assignments.
const (
	CxConversionExactNotSup = "CX_SY_CONVERSION_EXACT_NOT_SUP"
	CxConversionNoDate      = "CX_SY_CONVERSION_NO_DATE"
	CxConversionNoTime      = "CX_SY_CONVERSION_NO_TIME"
	CxConversionDataLoss    = "CX_SY_CONVERSION_DATA_LOSS"
	CxConversionNoRaw       = "CX_SY_CONVERSION_NO_RAW"
	CxConversionSrcTooShort = "CX_SY_CONVERSION_SRC_TOO_SHORT"
	CxConversionInexactFltp = "CX_SY_CONVERSION_INEXACT_FLTP"
)

var (
	errExactNotSup = &Exception{Class: CxConversionExactNotSup}
	errNoDate      = &Exception{Class: CxConversionNoDate}
	errNoTime      = &Exception{Class: CxConversionNoTime}
	errDataLoss    = &Exception{Class: CxConversionDataLoss}
	errNoRaw       = &Exception{Class: CxConversionNoRaw}
	errSrcTooShort = &Exception{Class: CxConversionSrcTooShort}
	errInexactFltp = &Exception{Class: CxConversionInexactFltp}
)

// MustConvertExact is ConvertExact for generated code, EXACT dst( v ) calculated ahead of its use: an error panics.
func MustConvertExact[T any](src Type, v any, dst Type) T {
	r, err := ConvertExact(src, v, dst)
	if err != nil {
		panic(err)
	}
	return r.(T)
}

// ConvertExact is EXACT dst( v ) for v of type src. A pair of the same type is the move, unchecked. A pair whose
// values are always lost raises CX_SY_CONVERSION_EXACT_NOT_SUP; otherwise the source must hold a valid value, one
// that suits the target, and the move must keep it. On an exception the value is nil: the target keeps its value.
func ConvertExact(src Type, v any, dst Type) (any, error) {
	if src == dst {
		return Convert(src, v, dst)
	}
	if src.Enum != dst.Enum {
		return convertEnum(src, v, dst, ConvertExact)
	}
	if !exactSupported(src, dst) {
		return nil, errExactNotSup
	}
	switch src.Kind {
	case KindF:
		if isSpecialFloat(v.(float64)) {
			if dst.Kind == KindDecfloat16 || dst.Kind == KindDecfloat34 {
				return nil, errNoNumber
			}
			return nil, errOverflow
		}
	case KindDecfloat16, KindDecfloat34:
		if v.(Decfloat).decimal().special() {
			return nil, errNoNumber
		}
	}
	if err := exactValid(src, v, dst); err != nil {
		return nil, err
	}
	// an f that is no integer of at most 15 digits is not valid, CX_SY_CONVERSION_INEXACT_FLTP, unless its value is
	// beyond what the target takes: that is the overflow it is
	inexact := src.Kind == KindF && !isInteger15(exactFloat(v.(float64)))
	if err := exactSuits(src, v, dst); err != nil {
		if inexact && err == errRounding {
			return nil, errInexactFltp
		}
		return nil, err
	}
	r, err := Convert(src, v, dst)
	if err != nil {
		return nil, err
	}
	if err := exactKept(src, v, dst, r); err != nil && (!inexact || err != errRounding) {
		return nil, err
	}
	if inexact {
		return nil, errInexactFltp
	}
	return r, nil
}

func isBytesKind(k Kind) bool { return k == KindX || k == KindXString }

func isNumericKind(k Kind) bool {
	switch k {
	case KindI, KindInt8, KindB, KindS, KindP, KindF, KindDecfloat16, KindDecfloat34:
		return true
	}
	return false
}

// exactSupported is false for the pairs EXACT never allows: the kinds whose values are always lost, and the lengths
// too short for any value of the source.
func exactSupported(src, dst Type) bool {
	s, d := src.Kind, dst.Kind
	other := func(k Kind) bool {
		return k == KindN || k == KindD || k == KindT || k == KindUtclong || isNumericKind(k)
	}
	switch {
	case isBytesKind(s) && other(d), isBytesKind(d) && other(s):
		return false
	case (s == KindD || s == KindT) && (d == KindB || d == KindS):
		return false
	case s == KindD && d == KindT, s == KindT && d == KindD:
		return false
	case s == KindUtclong && d != KindC && d != KindString:
		return false
	case d == KindUtclong && s != KindC && s != KindString:
		return false
	}
	switch s {
	case KindC:
		switch d {
		case KindD:
			return src.Length >= 8
		case KindT:
			return src.Length >= 6
		case KindX:
			return src.Length >= 2*dst.Length
		}
	case KindX:
		switch d {
		case KindX:
			return src.Length == dst.Length
		case KindC:
			return dst.Length >= 2*src.Length
		}
	case KindN:
		switch d {
		case KindC:
			return src.Length <= dst.Length
		case KindD:
			return src.Length == 8
		case KindT:
			return src.Length == 6
		}
	case KindD, KindT:
		width, count := 8, 7 // the digits of yyyymmdd and of the largest day number, 3652060
		if s == KindT {
			width, count = 6, 5 // hhmmss and 86399
		}
		switch d {
		case KindC:
			return dst.Length >= width
		case KindN:
			return dst.Length == width
		case KindP:
			return dst.pDigits()-dst.Decimals >= count
		}
	}
	return true
}

// exactValid checks that the source holds a valid value of its type, and that a text going into an f is a number.
func exactValid(src Type, v any, dst Type) error {
	switch src.Kind {
	case KindC, KindString:
		if dst.Kind == KindF {
			// one token: no blank between a sign and the number
			s := strings.Trim(ToUTF8(v.(string)), " ")
			if _, ok := parseNumber(s, true); !ok || strings.Contains(s, " ") {
				return errNoNumber
			}
		}
	case KindN:
		if !allDigits(ToUTF8(v.(string))) {
			return errNoNumber
		}
	case KindD:
		if !exactDate(ToUTF8(v.(string))) {
			return errNoDate
		}
	case KindT:
		if !exactTime(ToUTF8(v.(string))) {
			return errNoTime
		}
	}
	return nil
}

func allDigits(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return s != ""
}

// exactDate: a date from 0001-01-02 on outside the days the calendar reform left out, or 00000000.
func exactDate(s string) bool {
	if s == "00000000" {
		return true
	}
	return dDayNumber(s) > 0 && !(s[:6] == "158210" && s[6:] >= "05" && s[6:] <= "14")
}

// exactTime: hhmmss with hours 00 to 23, minutes and seconds 00 to 59.
func exactTime(s string) bool {
	if len(s) != 6 || !allDigits(s) {
		return false
	}
	h, _ := digitsValue(s[:2])
	m, _ := digitsValue(s[2:4])
	sec, _ := digitsValue(s[4:])
	return h < 24 && m < 60 && sec < 60
}

// exactNumber is the value of a source as a number: ok false when it is none.
func exactNumber(src Type, v any) (decimal, bool) {
	switch src.Kind {
	case KindC, KindString:
		return parseNumber(ToUTF8(v.(string)), true)
	case KindN:
		return parseNumber(ToUTF8(v.(string)), false)
	case KindD:
		return decimalFromInt64(int64(dDayNumber(ToUTF8(v.(string))))), true
	case KindT:
		return decimalFromInt64(int64(tSeconds(ToUTF8(v.(string))))), true
	}
	return numericDecimal(src, v)
}

// isInteger15: an integer of at most 15 digits, what EXACT takes as an f.
func isInteger15(d decimal) bool {
	r := d.rat()
	return r.IsInt() && new(big.Int).Abs(r.Num()).Cmp(pow10(15)) < 0
}

func isIntegral(d decimal) bool { return d.rat().IsInt() }

// rat is the value of a finite decimal.
func (d decimal) rat() *big.Rat {
	r := new(big.Rat).SetInt(d.coef)
	if d.exp > 0 {
		r.Mul(r, new(big.Rat).SetInt(pow10(d.exp)))
	} else if d.exp < 0 {
		r.Quo(r, new(big.Rat).SetInt(pow10(-d.exp)))
	}
	if d.neg {
		r.Neg(r)
	}
	return r
}

// exactSuits checks the source against what the target type takes, before the move.
func exactSuits(src Type, v any, dst Type) error {
	switch dst.Kind {
	case KindC:
		switch src.Kind {
		case KindC, KindString:
			s := v.(string)
			if src.Kind == KindC {
				s = textTrimRight(s, " ")
			}
			if textLen(s) > dst.Length {
				return errDataLoss
			}
		case KindXString:
			if 2*len(v.(string)) > dst.Length {
				return errDataLoss
			}
		case KindUtclong:
			if dst.Length < len("yyyy-mm-dd hh:mm:ss.fffffff") {
				return errDataLoss
			}
		case KindDecfloat16, KindDecfloat34:
			// a number the move writes with a positive exponent where there is room overflows when not even one
			// digit with that exponent fits (1E+2 into c3, though 100 would); otherwise the move rounds it, which
			// is CX_SY_CONVERSION_ROUNDING after the move
			wide, _ := Convert(src, v, TypeC(64))
			s := strings.TrimSpace(ToUTF8(wide.(string)))
			if _, exp, ok := strings.Cut(s, "E+"); ok && len("1E+")+len(exp)+strings.Count(s[:1], "-") > dst.Length {
				return errOverflow
			}
		}
	case KindN:
		return exactSuitsN(src, v, dst)
	case KindX, KindXString:
		return exactSuitsX(src, v, dst)
	case KindD, KindT:
		return exactSuitsDateTime(src, v, dst)
	}
	return nil
}

// exactSuitsN: a non-negative integer, or a closed run of digits, of no more digits than the target has.
func exactSuitsN(src Type, v any, dst Type) error {
	var digits string
	switch src.Kind {
	case KindC, KindString, KindN:
		s := strings.Trim(ToUTF8(v.(string)), " ")
		if s != "" && !allDigits(s) {
			return errNoNumber
		}
		digits = s
	case KindD, KindT:
		return nil
	default:
		d, _ := exactNumber(src, v)
		r := d.roundAway(0)
		if r.neg && !r.isZero() {
			return errOverflow
		}
		digits = r.integer().String()
		if len(strings.TrimLeft(digits, "0")) <= dst.Length && !isIntegral(d) {
			return errRounding
		}
	}
	if len(strings.TrimLeft(digits, "0")) > dst.Length {
		return errOverflow
	}
	return nil
}

// exactSuitsX: hex digits for exactly the bytes of an x target, for any number of bytes of an xstring.
func exactSuitsX(src Type, v any, dst Type) error {
	var n int // the number of bytes
	switch src.Kind {
	case KindX, KindXString:
		n = len(v.(string))
	case KindC:
		// a character that is no hex digit, then more digits than the target takes (an odd number too), then an odd
		// number or fewer digits
		s := strings.TrimRight(ToUTF8(v.(string)), " ")
		switch {
		case strings.Trim(s, "0123456789ABCDEF") != "":
			return errNoRaw
		case dst.Kind == KindX && len(s) > 2*dst.Length:
			return errDataLoss
		case len(s)%2 != 0 || dst.Kind == KindX && len(s) < 2*dst.Length:
			return errNoRaw
		}
		return nil
	default:
		s := ToUTF8(v.(string))
		if len(s)%2 != 0 || strings.Trim(s, "0123456789ABCDEF") != "" {
			return errNoRaw
		}
		n = len(s) / 2
	}
	switch {
	case dst.Kind == KindXString:
	case n < dst.Length:
		return errSrcTooShort
	case n > dst.Length:
		return errDataLoss
	}
	return nil
}

// exactSuitsDateTime: a valid date or time as text, left-aligned; a day or second count as a number.
func exactSuitsDateTime(src Type, v any, dst Type) error {
	valid, fail, top := exactDate, errNoDate, int64(maxDayNumber)
	if dst.Kind == KindT {
		valid, fail, top = exactTime, errNoTime, 86399
	}
	switch src.Kind {
	case KindC, KindString, KindN:
		s := ToUTF8(v.(string))
		if src.Kind == KindC {
			s = strings.TrimRight(s, " ")
		}
		if !valid(s) {
			return fail
		}
		return nil
	}
	d, _ := exactNumber(src, v)
	r := d.roundAway(0)
	if r.neg && !r.isZero() || r.integer().Cmp(big.NewInt(top)) > 0 {
		return errOverflow
	}
	if !isIntegral(d) {
		return errRounding
	}
	return nil
}

// exactKept checks after the move that the target holds the source's value: a number is not rounded and fits.
func exactKept(src Type, v any, dst Type, r any) error {
	switch dst.Kind {
	case KindI, KindInt8, KindB, KindS, KindP, KindDecfloat16, KindDecfloat34:
		if src.Kind == KindP && dst.Kind == KindInt8 {
			return nil // a p into int8 is not checked for rounding
		}
		from, ok := exactNumber(src, v)
		to, _ := numericDecimal(dst, r)
		if ok && !decimalEqual(from, to) {
			return errRounding
		}
	case KindF:
		switch src.Kind {
		case KindI, KindB, KindS, KindD, KindT:
		default:
			if d, ok := exactNumber(src, v); ok && !isInteger15(d) {
				return errInexactFltp
			}
		}
	case KindC:
		if !isNumericKind(src.Kind) {
			return nil
		}
		s := strings.TrimSpace(ToUTF8(r.(string)))
		if strings.Contains(s, "*") {
			return errOverflow
		}
		to, ok := parseNumber(s, true)
		from, _ := numericDecimal(src, v)
		if !ok || !decimalEqual(from, to) {
			return errRounding
		}
	}
	return nil
}

// decimalEqual compares two finite values by value: scale and the sign of a zero aside.
func decimalEqual(a, b decimal) bool { return a.rat().Cmp(b.rat()) == 0 }
