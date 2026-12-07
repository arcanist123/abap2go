package abap

import "strings"

// The parts and rearrangements of text: substring( ), repeat( ), reverse( ) and insert( ), see docs/spec/functions.md,
// "Parts and rearrangements". Text is counted in UTF-16 code units, which text.go stores big-endian. The text operands
// are given by CharArgument.

// IntArgument is a numeric argument of a function (off, len, occ), a numeric expression position of type i: absent, or
// a value of the type Type that the conversion table converts to i.
type IntArgument struct {
	Given bool
	Type  Type
	Value any
}

// IntArg is the argument whose value v has the type t.
func IntArg(t Type, v any) IntArgument { return IntArgument{Given: true, Type: t, Value: v} }

// value is the argument converted to i, or def where it is absent.
func (a IntArgument) value(def int32) (int32, error) {
	if !a.Given {
		return def, nil
	}
	n, err := Convert(a.Type, a.Value, TypeI)
	if err != nil {
		return 0, err
	}
	return n.(int32), nil
}

// SubstringOf is substring( val off len ): the part of val that starts at off, 0 by default, and is len characters
// long, by default up to the end. The arguments are converted to i first, off before len; a negative off or len, an off
// beyond the end and a part that is not within val raise CX_SY_RANGE_OUT_OF_BOUNDS. An off at the end gives an empty
// string.
func SubstringOf(val string, off, length IntArgument) (string, error) {
	o, err := off.value(0)
	if err != nil {
		return "", err
	}
	l, err := length.value(-1)
	if err != nil {
		return "", err
	}
	size := int32(textLen(val))
	written := l
	if !length.Given {
		l = size - o
		written = 0
	}
	if o < 0 || o > size {
		return "", rangeError(o, written, size)
	}
	if l < 0 || l > size-o {
		return "", rangeError(o, written, size)
	}
	return val[2*int(o) : 2*int(o+l)], nil
}

// Repeat is repeat( val occ ): val occ times, empty for an empty val or an occ of 0. A negative occ raises
// CX_SY_STRG_PAR_VAL, a result longer than a string can be CX_SY_STRING_SIZE_TOO_LARGE.
func Repeat(val string, occ IntArgument) (string, error) {
	n, err := occ.value(0)
	if err != nil {
		return "", err
	}
	if n < 0 {
		return "", errStrgParVal
	}
	if n == 0 || val == "" {
		return "", nil
	}
	if int64(textLen(val))*int64(n) > maxTemplateWidth {
		return "", errStringSizeTooLarge
	}
	return repeatString(val, int(n)), nil
}

func repeatString(s string, n int) string {
	b := make([]byte, 0, len(s)*n)
	for range n {
		b = append(b, s...)
	}
	return string(b)
}

// Reverse is reverse( val ): the code units of val in the opposite order, so the two halves of a surrogate pair change
// places.
func Reverse(val string) string {
	b := make([]byte, len(val))
	for i := 0; i+1 < len(val); i += 2 {
		j := len(val) - 2 - i
		b[j], b[j+1] = val[i], val[i+1]
	}
	return string(b)
}

// Insert is insert( val sub off ): sub put into val before the character at off, 0 by default. The off is converted to
// i and must lie within val or at its end, also where sub is empty: CX_SY_RANGE_OUT_OF_BOUNDS.
func Insert(val, sub string, off IntArgument) (string, error) {
	o, err := off.value(0)
	if err != nil {
		return "", err
	}
	if o < 0 || int(o) > textLen(val) {
		return "", rangeError(o, 0, int32(textLen(val)))
	}
	return val[:2*int(o)] + sub + val[2*int(o):], nil
}

// MustSubstring is substring( val [off] [len] ) for generated code, val given by CharArgument, the numbers as the call
// has them. The arguments are evaluated before (docs/spec/functions.md, "Calling a built-in function"). An error panics.
func MustSubstring(val string, off, length IntArgument) string {
	r, err := SubstringOf(val, off, length)
	if err != nil {
		panic(err)
	}
	return r
}

// MustRepeat is repeat( val occ ) for generated code, val given by CharArgument. An error panics.
func MustRepeat(val string, occ IntArgument) string {
	r, err := Repeat(val, occ)
	if err != nil {
		panic(err)
	}
	return r
}

// MustInsert is insert( val sub [off] ) for generated code, the texts given by CharArgument. An error panics.
func MustInsert(val, sub string, off IntArgument) string {
	r, err := Insert(val, sub, off)
	if err != nil {
		panic(err)
	}
	return r
}

// MustSubstringSearch is substring_from( ), substring_after( ), substring_before( ) or substring_to( ) for generated
// code, the texts given by CharArgument and ignoreCase for case = abap_false. An error panics.
func MustSubstringSearch(kind SearchKind, val, sub string, occ, length IntArgument, ignoreCase bool) string {
	r, err := SubstringSearch(kind, val, sub, occ, length, ignoreCase)
	if err != nil {
		panic(err)
	}
	return r
}

// SearchKind is which of substring_from( ), substring_after( ), substring_before( ) and substring_to( ) is meant.
type SearchKind int

const (
	SubstringFrom   SearchKind = iota // from the occurrence on
	SubstringAfter                    // after the occurrence
	SubstringBefore                   // up to the occurrence
	SubstringTo                       // up to the end of the occurrence
)

// SubstringSearch is substring_from( ), substring_after( ), substring_before( ) or substring_to( ) with val and sub,
// both given by CharArgument. The checks are made in this order: an empty sub, occ converted to i and 0, len
// converted to i and negative. A search that finds no occurrence gives an empty string.
//
// The occ-th occurrence is looked for from the left, from the right for a negative occ; occurrences do not overlap,
// each direction starting at its own end. With ignoreCase both texts are mapped to upper case first. The result of
// substring_from( ) and substring_after( ) starts at the occurrence or behind it and is len characters long, by
// default up to the end; that of substring_before( ) and substring_to( ) ends at the occurrence or behind it and is
// len characters long, by default from the start. A len beyond the part there is CX_SY_RANGE_OUT_OF_BOUNDS.
func SubstringSearch(kind SearchKind, val, sub string, occ, length IntArgument, ignoreCase bool) (string, error) {
	if sub == "" {
		return "", errStrgParVal
	}
	n, err := occ.value(1)
	if err != nil {
		return "", err
	}
	if n == 0 {
		return "", errStrgParVal
	}
	l, err := length.value(-1)
	if err != nil {
		return "", err
	}
	if length.Given && l < 0 {
		return "", rangeError(0, l, int32(textLen(val)))
	}
	haystack, needle := val, sub
	if ignoreCase {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	p := findOccurrence(haystack, needle, n)
	if p < 0 {
		return "", nil
	}
	end := p + len(sub)
	switch kind {
	case SubstringFrom, SubstringAfter:
		start := p
		if kind == SubstringAfter {
			start = end
		}
		if !length.Given {
			return val[start:], nil
		}
		if int64(l)*2 > int64(len(val)-start) {
			return "", rangeError(int32(start/2), l, int32(textLen(val)))
		}
		return val[start : start+2*int(l)], nil
	}
	if kind == SubstringBefore {
		end = p
	}
	if !length.Given {
		return val[:end], nil
	}
	if int64(l)*2 > int64(end) {
		return "", rangeError(int32(end/2)-l, l, int32(textLen(val)))
	}
	return val[end-2*int(l) : end], nil
}

// findOccurrence is the byte position of the n-th non-overlapping occurrence of sub in val, from the left, or from the
// right for a negative n, or -1. Both are texts of whole code units.
func findOccurrence(val, sub string, n int32) int {
	if n > 0 {
		from := 0
		for {
			p := indexUnits(val[from:], sub)
			if p < 0 {
				return -1
			}
			from += p
			if n--; n == 0 {
				return from
			}
			from += len(sub)
		}
	}
	to := len(val)
	for {
		p := lastIndexUnits(val[:to], sub)
		if p < 0 {
			return -1
		}
		if n++; n == 0 {
			return p
		}
		to = p
	}
}

// indexUnits is the first position of sub in s that lies on a code unit.
func indexUnits(s, sub string) int {
	for from := 0; ; from += 2 {
		p := strings.Index(s[from:], sub)
		if p < 0 {
			return -1
		}
		if p%2 == 0 {
			return from + p
		}
		from += p - p%2 // the match is across two units: go on behind its start
	}
}

// lastIndexUnits is the last position of sub in s that lies on a code unit.
func lastIndexUnits(s, sub string) int {
	for {
		p := strings.LastIndex(s, sub)
		if p < 0 || p%2 == 0 {
			return p
		}
		s = s[:p+len(sub)-1]
	}
}
