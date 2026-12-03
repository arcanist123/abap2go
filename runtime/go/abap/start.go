package abap

import "math/big"

// MustStart is the start value of a data object declared with VALUE literal, for generated code (docs/spec/conversion.md,
// "The literal of VALUE"): what a move of the literal gives, with three exceptions here, and a fourth in the compiler. An xstring takes the digits of a
// number literal as hexadecimal digits, a zero in f or decimal floating point is the initial value without the sign
// and the exponent a move keeps, and an empty string literal gives a d of blanks. The compiler starts a t declared with the empty text field literal '' with its
// initial value (the literal holds one blank, as ' ' does). An error panics, as in MustConvert.
func MustStart[T any](src Type, v any, dst Type) T {
	switch {
	case dst.Kind == KindXString && (src.Kind == KindI || src.Kind == KindP):
		d, _ := numericDecimal(src, v)
		digits := new(big.Int).Abs(d.integer()).String()
		if len(digits)%2 == 1 {
			digits += "0"
		}
		return MustConvert[T](TypeString, FromUTF8(digits), dst)
	case dst.Kind == KindD && src.Kind == KindString && v.(string) == "":
		return any(repeatText(' ', 8)).(T)
	}
	r := MustConvert[T](src, v, dst)
	switch dst.Kind {
	case KindF:
		if any(r).(float64) == 0 {
			return any(Initial(dst)).(T)
		}
	case KindDecfloat16, KindDecfloat34:
		if any(r).(Decfloat).decimal().isZero() {
			return any(Initial(dst)).(T)
		}
	}
	return r
}
