package abap

// Offset/length access (dobj+off(len), dobj+off, dobj(len)) and strlen( ). Offsets and lengths count characters
// (UTF-16 code units, see text.go) for the text kinds and bytes for x and xstring.
//
// The subfield of c is a c, of n, d and t an n, of x an x, of string a string and of xstring an xstring; a subfield
// that is the whole of a flat field has the field's type, so a whole d or t stays a d or t. A
// subfield of a flat field must lie within it and be at least one character or byte long; a subfield of a string
// or xstring lies within its current length and may be empty. Anything else raises CX_SY_RANGE_OUT_OF_BOUNDS.

// CxRangeOutOfBounds is the exception of a subfield outside its data object.
const CxRangeOutOfBounds = "CX_SY_RANGE_OUT_OF_BOUNDS"

// rangeError is CX_SY_RANGE_OUT_OF_BOUNDS with its attributes: OFFSET and LENGTH of the part asked for, as written
// (0 where not given), SIZE the length of the data object, in characters or bytes.
func rangeError(off, length, size int32) *Exception {
	return &Exception{Class: CxRangeOutOfBounds, Attributes: map[string]any{"OFFSET": off, "LENGTH": length, "SIZE": size}}
}

// unitWidth is the number of bytes of one character (text) or byte (x, xstring) of a value of kind k.
func unitWidth(k Kind) int {
	if isText(k) {
		return 2
	}
	return 1
}

// Substring is the subfield v+off(length) of v of type t, or v+off (the rest) when hasLength is false: its type
// and value. It panics with CX_SY_RANGE_OUT_OF_BOUNDS when the subfield is not within v.
func Substring(t Type, v string, off, length int32, hasLength bool) (Type, string) {
	w := unitWidth(t.Kind)
	size := int32(len(v) / w)
	flat := t.Kind != KindString && t.Kind != KindXString
	written := length
	if !hasLength {
		length = size - off
		written = 0
	}
	minLength := int32(0)
	if flat {
		minLength = 1
	}
	if off < 0 || length < minLength || off > size || length > size-off {
		panic(rangeError(off, written, size))
	}
	if flat && off == 0 && length == size {
		return t, v // the whole field keeps its type, also when variables give the bounds: a d stays a d
	}
	sub := v[int(off)*w : int(off+length)*w]
	switch t.Kind {
	case KindC:
		return TypeC(int(length)), sub
	case KindN, KindD, KindT:
		return TypeN(int(length)), sub
	case KindX:
		return TypeX(int(length)), sub
	case KindString, KindXString:
		return t, sub
	}
	panic("abap: no subfields of " + t.String())
}

// errStructOffsetLength ends the program where a subfield of a flat structure that is not character-like reaches
// beyond its first fragment.
var errStructOffsetLength = &RuntimeError{Name: "DATA_UC_STRUCT_C_OFFSET_LENGTH",
	Text: "the offset or length of a subfield of a structure is too large"}

// FragmentSubstring is Substring of the first fragment of a flat structure that is not character-like, v its
// characters as a c field of type t (docs/spec/substring.md, "Structures"). A subfield not within that fragment ends
// the program with DATA_UC_STRUCT_C_OFFSET_LENGTH, not with CX_SY_RANGE_OUT_OF_BOUNDS.
func FragmentSubstring(t Type, v string, off, length int32, hasLength bool) (st Type, sv string) {
	defer func() {
		if r := recover(); r != nil {
			if e, ok := r.(*Exception); ok && e.Class == CxRangeOutOfBounds {
				panic(errStructOffsetLength)
			}
			panic(r)
		}
	}()
	return Substring(t, v, off, length, hasLength)
}

// Overwrite is v of flat type t with the subfield starting at off replaced by sub, which has the subfield's type
// (Substring gives it and checks the bounds).
func Overwrite(t Type, v string, off int32, sub string) string {
	start := int(off) * unitWidth(t.Kind)
	return v[:start] + sub + v[start+len(sub):]
}

// Strlen is strlen( v ) for v of the character-like type t, as an operand of type i: the number of characters,
// without the trailing blanks of a flat field (c, n, d, t), with those of a string.
func Strlen(t Type, v string) Expr { return Operand(TypeI, StrlenOf(t, v)) }

// StrlenOf is the value of strlen( v ).
func StrlenOf(t Type, v string) int32 {
	if t.Kind != KindString {
		v = textTrimRight(v, " ")
	}
	return int32(textLen(v))
}
