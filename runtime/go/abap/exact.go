package abap

import "strings"

// EXACT of a data object, a lossless assignment (docs/spec/calculation.md, "EXACT"; docs/spec/special_values.md): the
// move of a value into a type of its own, raising an exception where the move would lose something.

// ConvertExact is EXACT dst( v ) for v of type src. A move between the same kind of type is not checked. A decimal
// floating point special value raises CX_SY_CONVERSION_NO_NUMBER into any other type; an f special value raises
// CX_SY_CONVERSION_NO_NUMBER into a decimal floating point type and CX_SY_CONVERSION_OVERFLOW into any other. A
// numeric value that the move rounds raises CX_SY_CONVERSION_ROUNDING. The exceptions of the plain conversion stay.
func ConvertExact(src Type, v any, dst Type) (any, error) {
	if src.Kind == dst.Kind {
		return Convert(src, v, dst)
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
	r, err := Convert(src, v, dst)
	if err != nil {
		return r, err
	}
	from, ok := numericDecimal(src, v)
	if !ok && (src.Kind == KindC || src.Kind == KindString) {
		from, ok = parseNumber(strings.TrimSpace(ToUTF8(v.(string))), true)
	}
	if ok {
		if to, ok := numericDecimal(dst, r); ok && dst.Kind != KindF && !decimalEqual(from, to) {
			return nil, &Exception{Class: CxConversionRounding}
		}
	}
	return r, nil
}

// decimalEqual compares two finite values by value, scale and the sign of a zero aside.
func decimalEqual(a, b decimal) bool {
	if a.isZero() || b.isZero() {
		return a.isZero() && b.isZero()
	}
	a, b = a.withoutTrailingZeros(), b.withoutTrailingZeros()
	return a.neg == b.neg && a.exp == b.exp && a.coef.Cmp(b.coef) == 0
}
