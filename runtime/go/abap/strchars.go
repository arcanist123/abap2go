package abap

import "strings"

// Moving and exchanging characters: condense( ), shift_left( ), shift_right( ) and translate( ), and the statements
// CONDENSE, SHIFT, TRANSLATE ... USING and OVERLAY, see docs/spec/functions.md. Text is counted in UTF-16 code units,
// which text.go stores big-endian; byte strings are counted in bytes.
//
// The functions take their text arguments by CharArgument (the trailing blanks of a flat field cut off). The statements
// take the raw value of the data object: a flat field respects its trailing blanks, as do the operands of the statements
// (mask, substring, text2).

// unitSet is the set of the units of s, w bytes each.
func unitSet(s string, w int) map[string]bool {
	set := make(map[string]bool, len(s)/w)
	for i := 0; i+w <= len(s); i += w {
		set[s[i:i+w]] = true
	}
	return set
}

// blank is the blank, the unit that pads text.
const blank = "\x00 "

// Condense is condense( val del from to ): the characters of del removed from both ends of val, then every run of
// characters of from in the rest replaced by the first character of to, by nothing where to is empty. The arguments are
// given by CharArgument; one that is absent is a blank.
func Condense(val, del, from, to string) string {
	d := unitSet(del, 2)
	lo, hi := 0, len(val)
	for lo < hi && d[val[lo:lo+2]] {
		lo += 2
	}
	for hi > lo && d[val[hi-2:hi]] {
		hi -= 2
	}
	body := val[lo:hi]
	f := unitSet(from, 2)
	if len(f) == 0 {
		return body
	}
	var b strings.Builder
	for i := 0; i < len(body); i += 2 {
		if !f[body[i:i+2]] {
			b.WriteString(body[i : i+2])
			continue
		}
		for i+2 < len(body) && f[body[i+2:i+4]] {
			i += 2
		}
		if to != "" {
			b.WriteString(to[:2])
		}
	}
	return b.String()
}

// ShiftPlaces is shift_left( val places ) with right false and shift_right( val places ) with right true: val without
// its first or last places characters. A places beyond the length of val, or negative, raises
// CX_SY_RANGE_OUT_OF_BOUNDS.
func ShiftPlaces(val string, places IntArgument, right bool) (string, error) {
	n, err := places.value(0)
	if err != nil {
		return "", err
	}
	if n < 0 || int(n) > textLen(val) {
		return "", rangeError(0, n, int32(textLen(val)))
	}
	if right {
		return val[:len(val)-2*int(n)], nil
	}
	return val[2*int(n):], nil
}

// ShiftCircular is shift_left( val circular ) and shift_right( val circular ): as ShiftPlaces, the characters removed put
// at the other end.
func ShiftCircular(val string, places IntArgument, right bool) (string, error) {
	n, err := places.value(0)
	if err != nil {
		return "", err
	}
	if n < 0 || int(n) > textLen(val) {
		return "", rangeError(0, n, int32(textLen(val)))
	}
	if right {
		return val[len(val)-2*int(n):] + val[:len(val)-2*int(n)], nil
	}
	return val[2*int(n):] + val[:2*int(n)], nil
}

// ShiftSub is shift_left( val sub ) and shift_right( val sub ): val without the copies of sub at its start or end. An
// empty sub removes nothing.
func ShiftSub(val, sub string, right bool) string {
	if sub == "" {
		return val
	}
	if right {
		for strings.HasSuffix(val, sub) {
			val = val[:len(val)-len(sub)]
		}
		return val
	}
	for strings.HasPrefix(val, sub) {
		val = val[len(sub):]
	}
	return val
}

// TranslateFunction is translate( val from to ): every character of val that occurs in from replaced by the character at
// the same place in to, removed where to is shorter. The first place of a character in from counts.
func TranslateFunction(val, from, to string) string {
	var b strings.Builder
	for i := 0; i+2 <= len(val); i += 2 {
		u := val[i : i+2]
		p := indexUnits(from, u)
		switch {
		case p < 0:
			b.WriteString(u)
		case p+2 <= len(to):
			b.WriteString(to[p : p+2])
		}
	}
	return b.String()
}

// fixedKind is true for the kinds of fixed length, which a statement keeps at their length.
func fixedKind(k Kind) bool { return k != KindString && k != KindXString }

// fit is the content s of a data object of type t after a statement: padded with blanks (or, for byte strings, 0 bytes)
// to the length of a flat field.
func fit(t Type, s string) string {
	if !fixedKind(t.Kind) {
		return s
	}
	w := unitWidth(t.Kind)
	pad := blank
	if w == 1 {
		pad = "\x00"
	}
	if n := t.Length*w - len(s); n > 0 {
		return s + strings.Repeat(pad, n/w)
	}
	return s
}

// CondenseStatement is CONDENSE on the field of type t holding v: leading and trailing blanks removed, each run of blanks
// in the rest one blank, with noGaps none. A flat field is padded to its length with blanks.
func CondenseStatement(t Type, v string, noGaps bool) string {
	r := Condense(v, blank, blank, blank)
	if noGaps {
		r = Condense(v, blank, blank, "")
	}
	return fit(t, r)
}

// TranslateStatement is TRANSLATE text USING mask: each character of v that is the first of a pair of characters of mask
// replaced by the second. Each character is replaced once; where a character is the first of several pairs, the first
// pair counts. The last character of a mask of an odd length is ignored.
func TranslateStatement(v, mask string) string {
	pairs := len(mask) / 4 * 4
	var b strings.Builder
	for i := 0; i+2 <= len(v); i += 2 {
		u := v[i : i+2]
		r := u
		for p := 0; p < pairs; p += 4 {
			if mask[p:p+2] == u {
				r = mask[p+2 : p+4]
				break
			}
		}
		b.WriteString(r)
	}
	return b.String()
}

// OverlayStatement is OVERLAY text1 WITH text2 [ONLY mask] on the field of type t holding v: over the length of the
// shorter, each blank of v (each character of mask, with only) replaced by the character of text2 at its place.
// sy-subrc is 0 where at least one character was replaced, 4 otherwise.
func OverlayStatement(v, text2 string, only bool, mask string) (string, int32) {
	set := unitSet(mask, 2)
	n := len(v)
	if len(text2) < n {
		n = len(text2)
	}
	b := []byte(v)
	subrc := int32(4)
	for i := 0; i+2 <= n; i += 2 {
		u := v[i : i+2]
		if (only && set[u]) || (!only && u == blank) {
			copy(b[i:i+2], text2[i:i+2])
			subrc = 0
		}
	}
	return string(b), subrc
}

// ShiftSpec says what a SHIFT does: BY places (Places), UP TO a substring (UpTo) or DELETING (Mask), to the left or to the
// right, circular or not. Where none of the three is given it is BY 1 PLACES.
type ShiftSpec struct {
	Right, Circular bool
	// Places, UpTo and Deleting: only one of them is set. Deleting is the mask of DELETING LEADING (left) or DELETING
	// TRAILING (right).
	Places   *int32
	UpTo     *string
	Deleting *string
}

// Shift is SHIFT on the field of type t holding v, in character mode for the text kinds and in byte mode for x and
// xstring (with the substring and mask byte strings). It returns the new value and sy-subrc: 4 where UP TO finds nothing,
// 0 otherwise.
func Shift(t Type, v string, spec ShiftSpec) (string, int32) {
	w := unitWidth(t.Kind)
	pad := blank
	if w == 1 {
		pad = "\x00"
	}
	size := len(v) / w
	fixed := fixedKind(t.Kind)
	// move is v shifted by n places
	move := func(n int, right, circular bool) string {
		if n <= 0 {
			return v
		}
		switch {
		case circular:
			if size == 0 {
				return v
			}
			k := n % size
			if right {
				k = size - k
			}
			return v[k*w:] + v[:k*w]
		case right && !fixed:
			return strings.Repeat(pad, n) + v
		case right:
			if n >= size {
				return strings.Repeat(pad, size)
			}
			return strings.Repeat(pad, n) + v[:(size-n)*w]
		case n >= size:
			if !fixed {
				return ""
			}
			return strings.Repeat(pad, size)
		case fixed:
			return v[n*w:] + strings.Repeat(pad, n)
		}
		return v[n*w:]
	}
	switch {
	case spec.Deleting != nil:
		mask := unitSet(*spec.Deleting, w)
		k := 0
		if spec.Right {
			for k < size && mask[v[len(v)-(k+1)*w:len(v)-k*w]] {
				k++
			}
			// a string is not lengthened by a shift to the right
			return move(k, true, false)[:len(v)], 0
		}
		for k < size && mask[v[k*w:(k+1)*w]] {
			k++
		}
		return move(k, false, false), 0
	case spec.UpTo != nil:
		p := indexAligned(v, *spec.UpTo, w)
		if p < 0 {
			return v, 4
		}
		places := p / w
		if spec.Right {
			places = size - (p+len(*spec.UpTo))/w
		}
		return move(places, spec.Right, spec.Circular), 0
	}
	n := int32(1)
	if spec.Places != nil {
		n = *spec.Places
	}
	return move(int(n), spec.Right, spec.Circular), 0
}

// indexAligned is the first position of sub in s that lies on a unit of w bytes, or -1.
func indexAligned(s, sub string, w int) int {
	if w == 1 {
		return strings.Index(s, sub)
	}
	return indexUnits(s, sub)
}

// StatementInteger is a data object in a numeric expression position of type i of a statement, the number of places of
// SHIFT ... BY num PLACES and the n of DO n TIMES, converted to i. A value that does not convert ends the program with
// the runtime error of the conversion: CONVT_OVERFLOW, BCD_OVERFLOW for a packed number, CONVT_NO_NUMBER.
func StatementInteger(a IntArgument) (int32, error) {
	n, err := a.value(0)
	if err == nil {
		return n, nil
	}
	if exc, ok := err.(*Exception); ok {
		switch {
		case exc.Class == CxConversionNoNumber:
			return 0, &RuntimeError{Name: "CONVT_NO_NUMBER", Text: "not a number"}
		case a.Type.Kind == KindP:
			return 0, &RuntimeError{Name: "BCD_OVERFLOW", Text: "overflow of a packed number"}
		case exc.Class == CxConversionOverflow:
			return 0, &RuntimeError{Name: "CONVT_OVERFLOW", Text: "overflow of a conversion"}
		}
	}
	return 0, err
}

// MustStatementInteger is StatementInteger of the data object v of type t; a runtime error ends the program.
func MustStatementInteger(t Type, v any) int32 {
	n, err := StatementInteger(IntArg(t, v))
	if err != nil {
		panic(err)
	}
	return n
}

// Blank is the blank as ABAP text: the default of del, from and to of condense( ) and of sub of shift_left( ) and
// shift_right( ), for generated code.
const Blank = blank

// MustShiftPlaces is shift_left( val places ) and shift_right( val places ) for generated code, val given by
// CharArgument. An error panics.
func MustShiftPlaces(val string, places IntArgument, right bool) string {
	r, err := ShiftPlaces(val, places, right)
	if err != nil {
		panic(err)
	}
	return r
}

// MustShiftCircular is shift_left( val circular ) and shift_right( val circular ) for generated code. An error panics.
func MustShiftCircular(val string, places IntArgument, right bool) string {
	r, err := ShiftCircular(val, places, right)
	if err != nil {
		panic(err)
	}
	return r
}

// ShiftBy is SHIFT ... [BY places PLACES] on the data object of type t holding v for generated code, places 1 where the
// statement has none: the new value; sy-subrc is set to 0.
func ShiftBy(sy *Sy, t Type, v string, places int32, right, circular bool) string {
	r, rc := Shift(t, v, ShiftSpec{Right: right, Circular: circular, Places: &places})
	sy.Subrc = rc
	return r
}

// ShiftUpTo is SHIFT ... UP TO sub for generated code: the new value; sy-subrc is set to 4 where sub is not found.
func ShiftUpTo(sy *Sy, t Type, v, sub string, right, circular bool) string {
	r, rc := Shift(t, v, ShiftSpec{Right: right, Circular: circular, UpTo: &sub})
	sy.Subrc = rc
	return r
}

// ShiftDeleting is SHIFT ... LEFT DELETING LEADING mask and, with right, RIGHT DELETING TRAILING mask for generated
// code: the new value; sy-subrc is set to 0.
func ShiftDeleting(sy *Sy, t Type, v, mask string, right bool) string {
	r, rc := Shift(t, v, ShiftSpec{Right: right, Deleting: &mask})
	sy.Subrc = rc
	return r
}

// Overlay is OVERLAY text1 WITH text2 [ONLY mask] for generated code, v the value of text1: the new value; sy-subrc is
// set to 0 where a character was replaced, 4 otherwise.
func Overlay(sy *Sy, v, text2 string, only bool, mask string) string {
	r, rc := OverlayStatement(v, text2, only, mask)
	sy.Subrc = rc
	return r
}
