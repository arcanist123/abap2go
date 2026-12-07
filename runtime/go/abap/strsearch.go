package abap

// Search and replace without regular expressions: the functions find( ), find_end( ), find_any_of( ),
// find_any_not_of( ), count( ), count_any_of( ), count_any_not_of( ), contains( ), contains_any_of( ),
// contains_any_not_of( ) and replace( ), see docs/spec/functions.md, "Search and replace". Text is counted in UTF-16
// code units, which text.go stores big-endian; the text operands are given by CharArgument.

// FindKind is which of the functions of the find family is meant.
type FindKind int

const (
	FindOffset   FindKind = iota // find( ): the offset of the occurrence
	FindEnd                      // find_end( ): the offset behind the occurrence
	FindAnyOf                    // find_any_of( ): the offset of a character of sub
	FindAnyNotOf                 // find_any_not_of( ): the offset of a character that is not in sub
)

// SearchArgs are the arguments of a search function that the functions have in common.
type SearchArgs struct {
	Off, Len, Occ IntArgument
	IgnoreCase    bool // case = abap_false
	// Whole is val as it is, a flat field with its trailing blanks, where val is given without them. find( ) and count( )
	// search it instead of val where an off is given or occ is negative; empty for a val that has no trailing blanks to cut.
	Whole string
}

// text is the text that find( ) and count( ) search: val, without the trailing blanks of a flat field, unless an off
// is given or the search runs from the right, where the field is searched as it is.
func (a SearchArgs) text(val string, nums searchNumbers, backwards bool) string {
	if a.Whole != "" && (nums.off > 0 || backwards) {
		return a.Whole
	}
	return val
}

// searchNumbers are the numeric arguments of a search function converted to i, in the order off, len, occ, before any
// of them is checked: an argument that does not convert raises the exception of the conversion.
type searchNumbers struct {
	off, length, occ int32
	hasOff, hasLen   bool
}

func (a SearchArgs) numbers(defOcc int32) (searchNumbers, error) {
	var n searchNumbers
	var err error
	if n.off, err = a.Off.value(0); err != nil {
		return n, err
	}
	if n.length, err = a.Len.value(0); err != nil {
		return n, err
	}
	if n.occ, err = a.Occ.value(defOcc); err != nil {
		return n, err
	}
	n.hasOff, n.hasLen = a.Off.Given, a.Len.Given
	return n, nil
}

// searchRange is the subarea [start, end) of a text of size units that off and len define. With a negative occ the
// default of off is the size and that of len is off, and the area ends at off and reaches len units back. A negative
// off or len and an area that does not lie within the text raise CX_SY_RANGE_OUT_OF_BOUNDS.
func (n searchNumbers) searchRange(size int32, backwards bool) (int32, int32, error) {
	o, l := n.off, n.length
	if !n.hasOff && backwards {
		o = size
	}
	if !n.hasLen {
		l = size - o
		if backwards {
			l = o
		}
	}
	if o < 0 || o > size || l < 0 {
		return 0, 0, rangeError(o, n.length, size)
	}
	if backwards {
		if int64(o)-int64(l) < 0 {
			return 0, 0, rangeError(o-l, l, size)
		}
		return o - l, o, nil
	}
	if int64(o)+int64(l) > int64(size) {
		return 0, 0, rangeError(o, l, size)
	}
	return o, o + l, nil
}

// occurrences returns the start offsets, in units, of the non-overlapping occurrences of sub in the area, from the
// left or, with backwards, from the right (the first of the result is then the last occurrence).
func occurrences(val, sub string, start, end int32, backwards bool) []int32 {
	var out []int32
	area := val[2*start : 2*end]
	if backwards {
		to := len(area)
		for {
			p := lastIndexUnits(area[:to], sub)
			if p < 0 {
				return out
			}
			out = append(out, start+int32(p/2))
			to = p
		}
	}
	from := 0
	for {
		p := indexUnits(area[from:], sub)
		if p < 0 {
			return out
		}
		out = append(out, start+int32((from+p)/2))
		from += p + len(sub)
	}
}

// Find is find( ), find_end( ), find_any_of( ) or find_any_not_of( ): the offset, in the whole of val, of the occ-th
// occurrence of sub in the area, or -1.
func Find(kind FindKind, val, sub string, a SearchArgs) (int32, error) {
	set := kind == FindAnyOf || kind == FindAnyNotOf
	nums, err := a.numbers(1)
	if err != nil {
		return 0, err
	}
	n := nums.occ
	if (!set && sub == "") || n == 0 {
		return 0, errStrgParVal
	}
	val = a.text(val, nums, n < 0)
	start, end, err := nums.searchRange(int32(textLen(val)), n < 0)
	if err != nil {
		return 0, err
	}
	if set {
		return findSet(kind == FindAnyNotOf, val, sub, start, end, n), nil
	}
	haystack, needle := val, sub
	if a.IgnoreCase {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	list := occurrences(haystack, needle, start, end, n < 0)
	k := n
	if k < 0 {
		k = -k
	}
	if int(k) > len(list) {
		return -1, nil
	}
	p := list[k-1]
	if kind == FindEnd {
		p += int32(textLen(sub))
	}
	return p, nil
}

// MustFindOf is find( ), find_end( ), find_any_of( ) or find_any_not_of( ) for generated code: val of the
// character-like type valType as it is, sub given by CharArgument, the numeric arguments as the call has them and
// ignoreCase for case = abap_false. The arguments are evaluated before (docs/spec/functions.md, "Calling a built-in
// function"); Find converts and checks them. An error panics, to be caught by a TRY or end the program.
func MustFindOf(kind FindKind, valType Type, val, sub string, off, length, occ IntArgument, ignoreCase bool) int32 {
	a := SearchArgs{Off: off, Len: length, Occ: occ, IgnoreCase: ignoreCase}
	if valType.Kind != KindString {
		a.Whole = val
	}
	r, err := Find(kind, CharArgument(valType, val), sub, a)
	if err != nil {
		panic(err)
	}
	return r
}

// MustCountOf is count( ), count_any_of( ) or count_any_not_of( ) for generated code (kind FindOffset, FindAnyOf or
// FindAnyNotOf), the arguments as MustFindOf takes them. An error panics.
func MustCountOf(kind FindKind, valType Type, val, sub string, off, length IntArgument, ignoreCase bool) int32 {
	a := SearchArgs{Off: off, Len: length, IgnoreCase: ignoreCase}
	if valType.Kind != KindString {
		a.Whole = val
	}
	r, err := Count(kind, CharArgument(valType, val), sub, a)
	if err != nil {
		panic(err)
	}
	return r
}

// MustContains is contains( ), contains_any_of( ) or contains_any_not_of( ) for generated code (kind FindOffset,
// FindAnyOf or FindAnyNotOf), with sub, start or end as form says; val and sub given by CharArgument. An error panics.
func MustContains(kind FindKind, form ContainsForm, val, sub string, off, length, occ IntArgument, ignoreCase bool) bool {
	r, err := Contains(kind, form, val, sub, SearchArgs{Off: off, Len: length, Occ: occ, IgnoreCase: ignoreCase})
	if err != nil {
		panic(err)
	}
	return r
}

// MustReplaceSub is replace( val sub with [case] [occ] ) for generated code, the texts given by CharArgument. An error
// panics.
func MustReplaceSub(val, sub, with string, occ IntArgument, ignoreCase bool) string {
	r, err := ReplaceSub(val, sub, with, occ, ignoreCase)
	if err != nil {
		panic(err)
	}
	return r
}

// MustReplaceAt is replace( val [off] [len] with ) for generated code, the texts given by CharArgument. An error panics.
func MustReplaceAt(val string, off, length IntArgument, with string) string {
	r, err := ReplaceAt(val, off, length, with)
	if err != nil {
		panic(err)
	}
	return r
}

// findSet is the offset of the n-th character in the area that is in sub, or with not that is not in it; -1 where
// there is none, and for an empty sub.
func findSet(not bool, val, sub string, start, end, n int32) int32 {
	if sub == "" && !not {
		return -1
	}
	set := unitSet(sub, 2)
	hits := setPositions(val, set, not, start, end, n < 0)
	k := n
	if k < 0 {
		k = -k
	}
	if int(k) > len(hits) {
		return -1
	}
	if sub == "" {
		// every character is not in an empty set; the offset is then counted from the start of the area
		return hits[k-1] - start
	}
	return hits[k-1]
}

// setPositions are the offsets of the units of the area that are (or with not are not) in set, from the left or from
// the right.
func setPositions(val string, set map[string]bool, not bool, start, end int32, backwards bool) []int32 {
	var out []int32
	add := func(i int32) {
		if set[val[2*i:2*i+2]] != not {
			out = append(out, i)
		}
	}
	if backwards {
		for i := end - 1; i >= start; i-- {
			add(i)
		}
	} else {
		for i := start; i < end; i++ {
			add(i)
		}
	}
	return out
}

// Count is count( ), count_any_of( ) or count_any_not_of( ): the number of occurrences of sub in the area, or of the
// characters that are (not) in sub. kind is FindOffset for count( ), FindAnyOf or FindAnyNotOf.
func Count(kind FindKind, val, sub string, a SearchArgs) (int32, error) {
	set := kind == FindAnyOf || kind == FindAnyNotOf
	nums, err := a.numbers(1)
	if err != nil {
		return 0, err
	}
	if !set && sub == "" {
		return 0, errStrgParVal
	}
	val = a.text(val, nums, false)
	start, end, err := nums.searchRange(int32(textLen(val)), false)
	if err != nil {
		return 0, err
	}
	if set {
		if sub == "" {
			return 0, nil
		}
		return int32(len(setPositions(val, unitSet(sub, 2), kind == FindAnyNotOf, start, end, false))), nil
	}
	haystack, needle := val, sub
	if a.IgnoreCase {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	return int32(len(occurrences(haystack, needle, start, end, false))), nil
}

// ContainsForm is the place of the occurrences that contains( ) asks for.
type ContainsForm int

const (
	ContainsSub   ContainsForm = iota // sub: anywhere in the area
	ContainsStart                     // start: directly one after another at the start of the area
	ContainsEnd                       // end: directly one after another at the end of the area
)

// Contains is contains( ), contains_any_of( ) or contains_any_not_of( ) with sub, start or end: whether the area has
// at least occ matches. For the set functions a match is one character of (or not of) sub.
func Contains(kind FindKind, form ContainsForm, val, sub string, a SearchArgs) (bool, error) {
	set := kind == FindAnyOf || kind == FindAnyNotOf
	nums, err := a.numbers(1)
	if err != nil {
		return false, err
	}
	n := nums.occ
	if (!set && sub == "") || n <= 0 {
		return false, errStrgParVal
	}
	start, end, err := nums.searchRange(int32(textLen(val)), form == ContainsEnd)
	if err != nil {
		return false, err
	}
	if set {
		if sub == "" && kind == FindAnyOf {
			return false, nil
		}
		hits := setPositions(val, unitSet(sub, 2), kind == FindAnyNotOf, start, end, false)
		switch form {
		case ContainsSub:
			return int32(len(hits)) >= n, nil
		case ContainsStart:
			return int32(len(hits)) >= n && hits[n-1] == start+n-1, nil
		}
		return int32(len(hits)) >= n && hits[int32(len(hits))-n] == end-n, nil
	}
	haystack, needle := val, sub
	if a.IgnoreCase {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	list := occurrences(haystack, needle, start, end, false)
	w := int32(textLen(sub))
	switch form {
	case ContainsSub:
		return int32(len(list)) >= n, nil
	case ContainsStart:
		for i := int32(0); i < n; i++ {
			if int(i) >= len(list) || list[i] != start+i*w {
				return false, nil
			}
		}
		return true, nil
	}
	// the occurrences that end the area: counted from the end, so searched from the right
	back := occurrences(haystack, needle, start, end, true)
	for i := int32(0); i < n; i++ {
		if int(i) >= len(back) || back[i] != end-(i+1)*w {
			return false, nil
		}
	}
	return true, nil
}

// ReplaceSub is replace( val sub with occ ): the occ-th occurrence of sub, from the right for a negative occ, replaced
// by with; all of them for an occ of 0. Occurrences do not overlap. Where there is none, val is returned.
func ReplaceSub(val, sub, with string, occ IntArgument, ignoreCase bool) (string, error) {
	n, err := occ.value(1)
	if err != nil {
		return "", err
	}
	if sub == "" {
		return "", errStrgParVal
	}
	haystack, needle := val, sub
	if ignoreCase {
		haystack, needle = UpperCase(val), UpperCase(sub)
	}
	size := int32(textLen(val))
	if n == 0 {
		list := occurrences(haystack, needle, 0, size, false)
		out, from := "", 0
		for _, p := range list {
			out += val[from:2*int(p)] + with
			from = 2*int(p) + len(sub)
		}
		return out + val[from:], nil
	}
	list := occurrences(haystack, needle, 0, size, n < 0)
	k := n
	if k < 0 {
		k = -k
	}
	if int(k) > len(list) {
		return val, nil
	}
	p := 2 * int(list[k-1])
	return val[:p] + with + val[p+len(sub):], nil
}

// ReplaceAt is replace( val off len with ): the len characters from off replaced by with. An off alone replaces
// nothing, it inserts; a len alone replaces the first len characters.
func ReplaceAt(val string, off, length IntArgument, with string) (string, error) {
	nums, err := SearchArgs{Off: off, Len: length}.numbers(1)
	if err != nil {
		return "", err
	}
	start, end, err := nums.searchRange(int32(textLen(val)), false)
	if err != nil {
		return "", err
	}
	if !length.Given {
		end = start
	}
	return val[:2*start] + with + val[2*end:], nil
}
