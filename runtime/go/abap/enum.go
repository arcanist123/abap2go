package abap

import "strings"

// Enumerated types: a value of one is a value of its base type. The Type is that of the base type with the enumerated
// constants, so everything that works on the value itself, such as a comparison, a key or a length, sees the base
// type; Convert and ConvertExact tell the two apart.

// CxConversionNoEnumValue is the exception of a value that no enumerated constant has.
const CxConversionNoEnumValue = "CX_SY_CONVERSION_NO_ENUM_VALUE"

var errNoEnumValue = &Exception{Class: CxConversionNoEnumValue}

// Enum is the constants of an enumerated type, in the order of their declaration.
type Enum struct {
	names  []string
	values []any
	// numbered: i values that are the positions of their constants, 0, 1, 2 …, as without VALUE
	numbered bool
}

// EnumType is the enumerated type with the base type, whose constants have the names, separated by blanks, and the
// values.
func EnumType(base Type, names string, values ...any) Type {
	e := &Enum{values: values, numbered: base.Kind == KindI}
	for i, name := range strings.Fields(names) {
		e.names = append(e.names, FromUTF8(strings.ToUpper(name)))
		if v, ok := values[i].(int32); !ok || int(v) != i {
			e.numbered = false
		}
	}
	base.Enum = e
	return base
}

// base is the base type of an enumerated type, any other type as it is.
func (t Type) base() Type {
	t.Enum = nil
	return t
}

// position is that of the constant with the value v of the base type, -1 without one.
func (e *Enum) position(base Type, v any) int {
	if e.numbered {
		if i := int(v.(int32)); i >= 0 && i < len(e.values) {
			return i
		}
		return -1
	}
	for i, value := range e.values {
		if value == v {
			return i
		}
	}
	// one number in two representations
	if base.Kind == KindDecfloat16 || base.Kind == KindDecfloat34 {
		for i, value := range e.values {
			if CompareDecfloat(value.(Decfloat), v.(Decfloat)) == 0 {
				return i
			}
		}
	}
	return -1
}

// convertEnum converts between an enumerated type and another type with convert, Convert or ConvertExact: a value into
// text gives the name of its constant; into an enumerated type, the value converted to the base type must be that of
// a constant, and the target keeps its value otherwise.
func convertEnum(src Type, v any, dst Type, convert func(Type, any, Type) (any, error)) (any, error) {
	if dst.Enum == nil {
		i := src.Enum.position(src.base(), v)
		if i < 0 {
			return nil, errNoEnumValue
		}
		return convert(TypeString, src.Enum.names[i], dst)
	}
	if src.Kind == dst.Kind && (src.Kind == KindP || src.Kind == KindN) && src.base() != dst.base() {
		// a p or n of another length or other decimals: the constant of the same number, the operand not rounded or cut
		for _, value := range dst.Enum.values {
			if c, err := Compare(src.base(), v, dst.base(), value); err == nil && c == 0 {
				return value, nil
			}
		}
		return nil, errNoEnumValue
	}
	r, err := convert(src.base(), v, dst.base())
	if err != nil {
		return nil, err
	}
	return dst.enumValue(r)
}

// enumValue is the value of the constant of the enumerated type t that r is, a value of its base type.
func (t Type) enumValue(r any) (any, error) {
	i := t.Enum.position(t.base(), r)
	if i < 0 {
		return nil, errNoEnumValue
	}
	return t.Enum.values[i], nil
}
