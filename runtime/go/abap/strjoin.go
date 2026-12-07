package abap

import "strings"

// Joining and splitting: the statements CONCATENATE and SPLIT and the function segment( ), see docs/spec/functions.md.
// Text is counted in UTF-16 code units, which text.go stores big-endian; byte strings are counted in bytes.
//
// CONCATENATE and SPLIT take their operands as the other statements of string processing do: character mode takes a
// source as CharArgument gives it (a flat field without its trailing blanks, a string as it is), RESPECTING BLANKS and
// byte mode take it as it is, a separator is always taken as it is.

// Concatenate is CONCATENATE parts INTO result [SEPARATED BY sep]: the parts one behind the other, sep between two of them.
// An empty sep is none. The parts and the separator are given in the form the mode asks for.
func Concatenate(parts []string, sep string) string {
	return strings.Join(parts, sep)
}

// StoreText is s moved into a data object of type t by a statement of string processing (CONCATENATE, SPLIT): a flat
// field takes s truncated on the right or padded with blanks, or with the byte 0 in byte mode; a string takes it as it is.
// The second result is the sy-subrc of the statement: 4 where s was truncated, 0 otherwise.
func StoreText(t Type, s string) (string, int32) {
	if !fixedKind(t.Kind) {
		return s, 0
	}
	if size := t.Length * unitWidth(t.Kind); len(s) > size {
		return s[:size], 4
	}
	return fit(t, s), 0
}

// Split is SPLIT v AT sep INTO the fields of the types targets: v cut at each occurrence of sep, from the left, into as
// many segments as there are targets, the last one with the rest of v, which is not cut. An sep that is empty or not found
// leaves v whole as the first segment. It returns the new values of the targets, those without a segment cleared, and
// sy-subrc: 4 where a segment did not fit in its field, 0 otherwise. v is given by CharArgument in character mode, sep as it
// is; byteMode counts bytes. With trim, the trailing blanks of each segment are ignored: v is a flat field, in character mode.
func Split(v, sep string, byteMode, trim bool, targets []Type) ([]string, int32) {
	w := 2
	if byteMode {
		w = 1
	}
	values := make([]string, len(targets))
	subrc := int32(0)
	rest, more := v, true
	for i, t := range targets {
		segment := ""
		if more {
			segment, rest = rest, ""
			if i < len(targets)-1 && sep != "" {
				if p := indexAligned(segment, sep, w); p >= 0 {
					segment, rest = segment[:p], segment[p+len(sep):]
				} else {
					more = false
				}
			} else {
				more = false
			}
		}
		if trim {
			segment = textTrimRight(segment, " ")
		}
		var rc int32
		values[i], rc = StoreText(t, segment)
		if rc != 0 {
			subrc = rc
		}
	}
	return values, subrc
}


// Segment is segment( val index sep|space ): the index-th segment of val, counted from the right where index is negative.
// With sep (space false) delim is the limit between two segments, found from the left, and two limits in a row enclose an
// empty segment; with space, each character of delim is a limit, and a run of them encloses none. val and delim are given
// by CharArgument; where neither argument is given, delim is a blank (the argument sep). An index that does not convert raises the exception
// of the conversion, an empty delim, an index of 0 and a segment that does not exist CX_SY_STRG_PAR_VAL.
func Segment(val string, index IntArgument, delim string, space bool) (string, error) {
	idx, err := index.value(0)
	if err != nil {
		return "", err
	}
	if delim == "" || idx == 0 {
		return "", errStrgParVal
	}
	var segments []string
	if val == "" {
		// an empty text has no segment
	} else if space {
		set := unitSet(delim, 2)
		start := -1
		for i := 0; i < len(val); i += 2 {
			if set[val[i:i+2]] {
				if start >= 0 {
					segments = append(segments, val[start:i])
					start = -1
				}
			} else if start < 0 {
				start = i
			}
		}
		if start >= 0 {
			segments = append(segments, val[start:])
		}
	} else {
		rest := val
		for {
			p := indexAligned(rest, delim, 2)
			if p < 0 {
				break
			}
			segments = append(segments, rest[:p])
			rest = rest[p+len(delim):]
		}
		segments = append(segments, rest)
	}
	// counted in int64: -idx of the smallest i does not fit in an int32
	n, k := int64(len(segments)), int64(idx)
	switch {
	case k > 0 && k <= n:
		return segments[k-1], nil
	case k < 0 && -k <= n:
		return segments[n+k], nil
	}
	return "", errStrgParVal
}

// ConcatenateInto is CONCATENATE parts INTO result [SEPARATED BY sep] for generated code, result of type t: the new value
// of result, as StoreText gives it; sy-subrc is set to 4 where the result was truncated, 0 otherwise. The parts and the
// separator are given in the form the mode asks for.
func ConcatenateInto(sy *Sy, t Type, parts []string, sep string) string {
	r, rc := StoreText(t, Concatenate(parts, sep))
	sy.Subrc = rc
	return r
}

// SplitInto is SPLIT v AT sep INTO result1 result2 ... for generated code, the results of the types targets: their new
// values, as Split gives them; sy-subrc is set.
func SplitInto(sy *Sy, v, sep string, byteMode, trim bool, targets ...Type) []string {
	values, rc := Split(v, sep, byteMode, trim, targets)
	sy.Subrc = rc
	return values
}

// MustSegment is segment( ) for generated code, val and delim given by CharArgument. An error panics.
func MustSegment(val string, index IntArgument, delim string, space bool) string {
	r, err := Segment(val, index, delim, space)
	if err != nil {
		panic(err)
	}
	return r
}
