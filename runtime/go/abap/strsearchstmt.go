package abap

// The statements FIND and REPLACE with a substring, in character and byte mode, see docs/spec/functions.md, "Search and
// replace". Text is counted in UTF-16 code units (2 bytes each) in character mode and in bytes in byte mode. The data
// object is taken as it is, a flat field with its trailing blanks; a substring and a replacement text of a flat field
// are taken without them in character mode, and as they are in byte mode.

// SearchSection is the addition SECTION OFFSET off LENGTH len OF: Given is false without the addition.
type SearchSection struct {
	Given    bool
	Off, Len IntArgument
}

// SearchParams are the additions of FIND and REPLACE that the two have in common.
type SearchParams struct {
	All, IgnoreCase, ByteMode bool
	Section                   SearchSection
}

func (p SearchParams) width() int {
	if p.ByteMode {
		return 1
	}
	return 2
}

// sectionRange is the area [start, end), in units, of a data object of size units that SECTION names: off is 0 by
// default, len up to the end of the data object, and a len of -1 is no len. A negative off, an off beyond the end and a
// section that does not lie within the data object raise CX_SY_RANGE_OUT_OF_BOUNDS. off and len are converted first.
func sectionRange(s SearchSection, size int) (int, int, error) {
	if !s.Given {
		return 0, size, nil
	}
	off, err := statementNumber(s.Off, 0)
	if err != nil {
		return 0, 0, err
	}
	length, err := statementNumber(s.Len, -1)
	if err != nil {
		return 0, 0, err
	}
	if off < 0 || int(off) > size || length < -1 {
		return 0, 0, rangeError(off, length, int32(size))
	}
	if length == -1 {
		return int(off), size, nil
	}
	if int(off)+int(length) > size {
		return 0, 0, rangeError(off, length, int32(size))
	}
	return int(off), int(off) + int(length), nil
}

// The exceptions of the statements FIND and REPLACE.
const (
	CxFindInfiniteLoop    = "CX_SY_FIND_INFINITE_LOOP"
	CxReplaceInfiniteLoop = "CX_SY_REPLACE_INFINITE_LOOP"
)

var (
	errFindInfiniteLoop    = &Exception{Class: CxFindInfiniteLoop}
	errReplaceInfiniteLoop = &Exception{Class: CxReplaceInfiniteLoop}
)

// statementNumber is the value of a numeric operand of a statement, def where it is absent: one that does not convert to i
// ends the program with the runtime error of the conversion, see StatementInteger.
func statementNumber(a IntArgument, def int32) (int32, error) {
	if !a.Given {
		return def, nil
	}
	return StatementInteger(a)
}

// match is one occurrence: its start and length in units of the data object.
type match struct{ off, length int }

// searchMatches are the occurrences of sub in the section of val, the first only unless all, from the left and not
// overlapping. An empty sub is found before the first unit of the section, once; with all it raises err.
func searchMatches(val, sub string, p SearchParams, err error) ([]match, error) {
	w := p.width()
	start, end, e := sectionRange(p.Section, len(val)/w)
	if e != nil {
		return nil, e
	}
	haystack, needle := val, sub
	if p.IgnoreCase && !p.ByteMode {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	if needle == "" {
		if p.All {
			return nil, err
		}
		return []match{{start, 0}}, nil
	}
	var out []match
	from := start * w
	limit := end * w
	for {
		q := indexAligned(haystack[from:limit], needle, w)
		if q < 0 {
			break
		}
		out = append(out, match{(from + q) / w, len(needle) / w})
		if !p.All {
			break
		}
		from += q + len(needle)
	}
	return out, nil
}

// FindResult is what FIND returns: whether the pattern was found, the number of occurrences and the offset and length of
// the last one that was looked for (the first one without ALL OCCURRENCES).
type FindResult struct {
	Found                 bool
	Count, Offset, Length int32
}

// FindStatement is FIND [FIRST OCCURRENCE|ALL OCCURRENCES OF] sub IN [SECTION ... OF] val. val and sub are given as the statement
// takes them. An empty sub with ALL OCCURRENCES raises CX_SY_FIND_INFINITE_LOOP.
func FindStatement(val, sub string, p SearchParams) (FindResult, error) {
	ms, err := searchMatches(val, sub, p, errFindInfiniteLoop)
	if err != nil {
		return FindResult{}, err
	}
	if len(ms) == 0 {
		return FindResult{}, nil
	}
	last := ms[len(ms)-1]
	return FindResult{true, int32(len(ms)), int32(last.off), int32(last.length)}, nil
}

// ReplaceResult is what REPLACE returns: the new content of the data object, sy-subrc, and the replacement count, offset
// and length. The offset and length are those of the last replacement.
type ReplaceResult struct {
	Found                 bool
	Value                 string
	Subrc                 int32
	Count, Offset, Length int32
}

// ReplaceStatement is REPLACE [FIRST OCCURRENCE|ALL OCCURRENCES OF] sub IN [SECTION ... OF] t with WITH repl: the
// occurrences, the first only unless ALL, are replaced in an interim result without a length limit, which is stored in the
// data object of type t: a flat field takes it truncated on the right or padded with blanks. sy-subrc is 2 where characters
// other than blanks were cut off, 4 where there is no occurrence. The replacement count, offset and length are those of the
// replacements that begin within the stored value; the length of the last is cut where the field ends.
func ReplaceStatement(t Type, val, sub, repl string, p SearchParams) (ReplaceResult, error) {
	ms, err := searchMatches(val, sub, p, errReplaceInfiniteLoop)
	if err != nil {
		return ReplaceResult{}, err
	}
	if len(ms) == 0 {
		return ReplaceResult{Value: val, Subrc: 4}, nil
	}
	w := p.width()
	var out []byte
	from := 0
	starts := make([]int, len(ms))
	for i, m := range ms {
		out = append(out, val[from:m.off*w]...)
		starts[i] = len(out)
		out = append(out, repl...)
		from = (m.off + m.length) * w
	}
	out = append(out, val[from:]...)
	res := ReplaceResult{Found: true}
	limit := len(out)
	fixed := fixedKind(t.Kind)
	if fixed {
		limit = len(val)
	}
	for _, q := range starts {
		if fixed && q >= limit {
			break
		}
		res.Count++
		res.Offset, res.Length = int32(q/w), int32(len(repl)/w)
		if fixed {
			res.Length = int32(min(len(repl), limit-q) / w)
		}
	}
	var cut string
	if len(out) > limit {
		cut = string(out[limit:])
	}
	res.Value, _ = StoreText(t, string(out))
	if !blankText(cut, p.ByteMode) {
		res.Subrc = 2
	}
	return res, nil
}

// FindInto is FIND for generated code, the operands given as FindStatement takes them: sy-subrc is set to 0 where an
// occurrence is found, 4 otherwise. An exception or a runtime error panics, to be caught by a TRY or end the program.
func FindInto(sy *Sy, val, sub string, p SearchParams) FindResult {
	r, err := FindStatement(val, sub, p)
	if err != nil {
		panic(err)
	}
	sy.Subrc = 4
	if r.Found {
		sy.Subrc = 0
	}
	return r
}

// ReplaceInto is REPLACE with a substring for generated code, as ReplaceStatement; sy-subrc is set. An exception or a
// runtime error panics.
func ReplaceInto(sy *Sy, t Type, val, sub, repl string, p SearchParams) ReplaceResult {
	r, err := ReplaceStatement(t, val, sub, repl, p)
	if err != nil {
		panic(err)
	}
	sy.Subrc = r.Subrc
	return r
}

// ReplaceSectionInto is REPLACE SECTION for generated code, as ReplaceSection: the new value of the data object;
// sy-subrc is set. An exception or a runtime error panics.
func ReplaceSectionInto(sy *Sy, t Type, val, repl string, s SearchSection, byteMode bool) string {
	v, rc, err := ReplaceSection(t, val, repl, s, byteMode)
	if err != nil {
		panic(err)
	}
	sy.Subrc = rc
	return v
}

// blankText is whether what a replacement cut off from the end of a flat field holds no character that is not a blank. In
// byte mode every byte cut off counts, also a 0.
func blankText(s string, byteMode bool) bool {
	if byteMode {
		return s == ""
	}
	return textTrimRight(s, " ") == ""
}

// ReplaceSection is REPLACE SECTION OFFSET off LENGTH len OF t WITH repl.
func ReplaceSection(t Type, val, repl string, s SearchSection, byteMode bool) (string, int32, error) {
	w := 2
	if byteMode {
		w = 1
	}
	start, end, err := sectionRange(s, len(val)/w)
	if err != nil {
		return "", 0, err
	}
	whole := val[:start*w] + repl + val[end*w:]
	v, rc := StoreText(t, whole)
	if rc != 0 && blankText(whole[len(v):], byteMode) {
		rc = 0
	}
	if rc != 0 {
		rc = 2
	}
	return v, rc, nil
}
