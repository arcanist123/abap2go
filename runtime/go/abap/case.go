package abap

// The case mapping and the case functions to_upper( ), to_lower( ), to_mixed( ) and from_mixed( ), see
// docs/spec/functions.md. The mapping takes one UTF-16 code unit to one, whatever the language, so TRANSLATE ... TO
// UPPER CASE and TO LOWER CASE keep the length of their data object.

import (
	"strings"
	"unicode"
)

// CxStrgParVal is the exception of a parameter value a string function does not take.
const CxStrgParVal = "CX_SY_STRG_PAR_VAL"

var errStrgParVal = &Exception{Class: CxStrgParVal}

// upperUnit and lowerUnit are the case mappings: the simple case mappings of Unicode, without the letters of its
// version 17 (testdata/case_upper.tsv and case_lower.tsv).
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

// mapUnits maps every UTF-16 code unit of the text; the halves of a surrogate pair stay.
func mapUnits(text string, m func(rune) rune) string {
	b := []byte(text)
	for i := 0; i+1 < len(b); i += 2 {
		u := m(rune(b[i])<<8 | rune(b[i+1]))
		b[i], b[i+1] = byte(u>>8), byte(u)
	}
	return string(b)
}

// UpperCase is the text of a character-like data object after TRANSLATE ... TO UPPER CASE.
func UpperCase(text string) string { return mapUnits(text, upperUnit) }

// LowerCase is the text of a character-like data object after TRANSLATE ... TO LOWER CASE.
func LowerCase(text string) string { return mapUnits(text, lowerUnit) }

// CharArgument is the text a string function takes from an argument of the character-like type t: without the
// trailing blanks of a flat field (c, n, d, t), with those of a string.
func CharArgument(t Type, v string) string {
	if t.Kind != KindString {
		return textTrimRight(v, " ")
	}
	return v
}

// ToUpper is to_upper( val ), val given by CharArgument.
func ToUpper(val string) string { return UpperCase(val) }

// ToLower is to_lower( val ), val given by CharArgument.
func ToLower(val string) string { return LowerCase(val) }

// MixedCase is what the argument case of to_mixed( ) and from_mixed( ) asks for.
type MixedCase int

const (
	MixedDefault MixedCase = iota // no argument
	MixedUpper
	MixedLower
)

// CaseArgument is the MixedCase of the argument case, a c, n, d or t: upper if its first character is an upper case
// letter, one that has a lower case, and lower otherwise, also if it is blank.
func CaseArgument(v string) MixedCase {
	if len(v) >= 2 {
		if u := rune(v[0])<<8 | rune(v[1]); lowerUnit(u) != u {
			return MixedUpper
		}
	}
	return MixedLower
}

// mixedParameters checks sep, converts min and checks it, in this order. The separator is the whole of sep.
func mixedParameters(sep string, minType Type, min any) (string, int32, error) {
	if sep == "" {
		return "", 0, errStrgParVal
	}
	n, err := Convert(minType, min, TypeI)
	if err != nil {
		return "", 0, err
	}
	if n.(int32) < 0 {
		return "", 0, errStrgParVal
	}
	return sep, n.(int32), nil
}

// ToMixed is to_mixed( val sep case min ). val and sep are given by CharArgument, sep being "_" where the call has
// none; min is a value of type minType, the i 1 where the call has none.
//
// The first character is kept, or mapped as mixed asks. From the second one, the separator, all of sep as it is, that
// follows at least min characters (counted from the start, or from the last separator removed) and has a character
// behind it is removed, and that character is mapped to upper case; every other character is mapped to lower case.
func ToMixed(val, sep string, mixed MixedCase, minType Type, min any) (string, error) {
	sep, n, err := mixedParameters(sep, minType, min)
	if err != nil || val == "" {
		return "", err
	}
	var r strings.Builder
	r.Grow(len(val))
	first := val[:2]
	switch mixed {
	case MixedUpper:
		first = UpperCase(first)
	case MixedLower:
		first = LowerCase(first)
	}
	r.WriteString(first)
	count, raise := int32(1), false
	for i := 2; i < len(val); i += 2 {
		if count >= n && strings.HasPrefix(val[i:], sep) && i+len(sep) < len(val) {
			count, raise = 0, true
			i += len(sep) - 2
			continue
		}
		u := rune(val[i])<<8 | rune(val[i+1])
		if raise {
			u, raise = upperUnit(u), false
		} else {
			u = lowerUnit(u)
		}
		r.WriteByte(byte(u >> 8))
		r.WriteByte(byte(u))
		if count < n { // counted up to min only, which keeps count in the range of i
			count++
		}
	}
	return r.String(), nil
}

// MixedSep is the separator of to_mixed( ) and from_mixed( ) where the call has none: _.
const MixedSep = "\x00_"

// mixedMin is the argument min of to_mixed( ) and from_mixed( ), the i 1 where the call has none.
func mixedMin(min IntArgument) (Type, any) {
	if !min.Given {
		return TypeI, int32(1)
	}
	return min.Type, min.Value
}

// MustToMixed is to_mixed( val [sep] [case] [min] ) for generated code: sep MixedSep where the call has none, mixed
// MixedDefault without case. An error panics.
func MustToMixed(val, sep string, mixed MixedCase, min IntArgument) string {
	t, v := mixedMin(min)
	r, err := ToMixed(val, sep, mixed, t, v)
	if err != nil {
		panic(err)
	}
	return r
}

// MustFromMixed is from_mixed( val [sep] [case] [min] ) for generated code, the arguments as for MustToMixed.
func MustFromMixed(val, sep string, mixed MixedCase, min IntArgument) string {
	t, v := mixedMin(min)
	r, err := FromMixed(val, sep, mixed, t, v)
	if err != nil {
		panic(err)
	}
	return r
}

// FromMixed is from_mixed( val sep case min ), the arguments as for ToMixed.
//
// From the second character, a separator is inserted before an upper case letter, one that has a lower case, that
// follows at least min characters (counted from the start, or from the last separator inserted). The characters of val
// are mapped to upper case, or to lower case where mixed asks for it; the separator is inserted as it is.
func FromMixed(val, sep string, mixed MixedCase, minType Type, min any) (string, error) {
	sep, n, err := mixedParameters(sep, minType, min)
	if err != nil {
		return "", err
	}
	mapping := upperUnit
	if mixed == MixedLower {
		mapping = lowerUnit
	}
	var r strings.Builder
	r.Grow(len(val))
	count := int32(0)
	for i := 0; i+1 < len(val); i += 2 {
		u := rune(val[i])<<8 | rune(val[i+1])
		if i > 0 && count >= n && lowerUnit(u) != u {
			r.WriteString(sep)
			count = 0
		}
		m := mapping(u)
		r.WriteByte(byte(m >> 8))
		r.WriteByte(byte(m))
		if count < n {
			count++
		}
	}
	return r.String(), nil
}
