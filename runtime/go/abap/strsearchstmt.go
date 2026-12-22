package abap

// The statements FIND and REPLACE with a substring, in character and byte mode.
// Text is counted in UTF-16 code units (2 bytes each) in character mode and in bytes in byte mode. The data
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
// and length. The offset and length are those of the last replacement. Matches, where asked for, are the replacements
// counted, each with the length it has in the value stored (the line 0).
type ReplaceResult struct {
	Found                 bool
	Value                 string
	Subrc                 int32
	Count, Offset, Length int32
	Matches               []TableMatch
}

// ReplaceStatement is REPLACE [FIRST OCCURRENCE|ALL OCCURRENCES OF] sub IN [SECTION ... OF] t with WITH repl: the
// occurrences, the first only unless ALL, are replaced in an interim result without a length limit, which is stored in the
// data object of type t: a flat field takes it truncated on the right or padded with blanks. sy-subrc is 2 where characters
// other than blanks were cut off, 4 where there is no occurrence. The replacement count, offset and length are those of the
// replacements that begin within the stored value; the length of the last is cut where the field ends.
func ReplaceStatement(t Type, val, sub, repl string, p SearchParams) (ReplaceResult, error) {
	return replaceField(t, val, sub, repl, p, false)
}

// replaceField is ReplaceStatement, with collect every replacement counted in Matches.
func replaceField(t Type, val, sub, repl string, p SearchParams, collect bool) (ReplaceResult, error) {
	ms, err := searchMatches(val, sub, p, errReplaceInfiniteLoop)
	if err != nil {
		return ReplaceResult{}, err
	}
	return replaceText(t, val, ms, repl, p.ByteMode, collect), nil
}

// replaceText is the replacement of the occurrences ms of val, a data object of type t, by repl, as ReplaceStatement
// describes it; sy-subrc is 4 where ms is empty.
func replaceText(t Type, val string, ms []match, repl string, byteMode, collect bool) ReplaceResult {
	if len(ms) == 0 {
		return ReplaceResult{Value: val, Subrc: 4}
	}
	w := 2
	if byteMode {
		w = 1
	}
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
		if collect {
			res.Matches = append(res.Matches, TableMatch{0, res.Offset, res.Length})
		}
	}
	var cut string
	if len(out) > limit {
		cut = string(out[limit:])
	}
	res.Value, _ = StoreText(t, string(out))
	if !blankText(cut, byteMode) {
		res.Subrc = 2
	}
	return res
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

// The table forms of FIND: FIND … IN TABLE itab [FROM lin1 [OFFSET
// off1]] [TO lin2 [OFFSET off2]] with MATCH COUNT, MATCH LINE, MATCH OFFSET, MATCH LENGTH and RESULTS.

// CxTabRangeOutOfBounds is raised by a range of FIND IN TABLE that does not lie within the table.
const CxTabRangeOutOfBounds = "CX_SY_TAB_RANGE_OUT_OF_BOUNDS"

var errTabRange = &Exception{Class: CxTabRangeOutOfBounds}

// TableRange is the addition FROM lin1 [OFFSET off1] TO lin2 [OFFSET off2]: each part that is not given has Given false.
type TableRange struct {
	From, FromOffset, To, ToOffset IntArgument
}

// TableMatch is an occurrence in a table: the line, counted from 1, and the offset and length in units of the row.
type TableMatch struct {
	Line, Offset, Length int32
}

// FindTableResult is what FIND IN TABLE returns: whether the pattern was found, the number of occurrences, the line,
// offset and length of the last one, and, where asked for, every occurrence in the order found.
type FindTableResult struct {
	Found                       bool
	Count, Line, Offset, Length int32
	Matches                     []TableMatch
}

// findRows is FIND [FIRST OCCURRENCE|ALL OCCURRENCES OF] sub IN TABLE over n rows, row giving the text of the row at k
// (from 0) as the statement takes it: a field of fixed length with its trailing blanks, a flat character-like structure
// as its field of type c, bytes in byte mode. p.Section is not used. The parts of the range are converted first, in the
// order lin1, off1, lin2, off2 (one that does not convert ends the program); then a range that does not lie within the
// table raises CX_SY_TAB_RANGE_OUT_OF_BOUNDS; then an empty sub with ALL OCCURRENCES raises CX_SY_FIND_INFINITE_LOOP,
// also where the table is empty. Each row of the range is searched as FIND searches its data object, the first row
// from off1, the last up to off2; an occurrence does not span rows. With collect, every occurrence is returned.
func findRows(n int, row func(k int) string, sub string, p SearchParams, r TableRange, collect bool) (FindTableResult, error) {
	w := p.width()
	lin1, off1, lin2, off2, err := tableBounds(n, func(line int32) int32 { return int32(len(row(int(line)-1)) / w) }, r)
	if err != nil {
		return FindTableResult{}, err
	}
	needle := sub
	if p.IgnoreCase && !p.ByteMode {
		needle = UpperCase(sub)
	}
	if needle == "" && p.All {
		return FindTableResult{}, errFindInfiniteLoop
	}
	var res FindTableResult
	add := func(line int32, m match) {
		res.Found = true
		res.Count++
		res.Line, res.Offset, res.Length = line, int32(m.off), int32(m.length)
		if collect {
			res.Matches = append(res.Matches, TableMatch{res.Line, res.Offset, res.Length})
		}
	}
	if n == 0 {
		return res, nil
	}
	if needle == "" {
		add(lin1, match{int(off1), 0})
		return res, nil
	}
	for line := lin1; line <= lin2; line++ {
		text := row(int(line) - 1)
		start, end := 0, len(text)/w
		if line == lin1 {
			start = int(off1)
		}
		if line == lin2 && off2 >= 0 {
			end = int(off2)
		}
		if p.IgnoreCase && !p.ByteMode {
			text = UpperCase(text)
		}
		from, limit := start*w, end*w
		for from <= limit {
			q := indexAligned(text[from:limit], needle, w)
			if q < 0 {
				break
			}
			add(line, match{(from + q) / w, len(needle) / w})
			if !p.All {
				return res, nil
			}
			from += q + len(needle)
		}
	}
	return res, nil
}

// FindInTable is FIND … IN TABLE t on the generic path, t a standard table of character-like rows, of byte-like rows in
// byte mode: findRows over its rows, each taken as it is.
func FindInTable(t *Table, sub string, p SearchParams, r TableRange, collect bool) (FindTableResult, error) {
	return findRows(len(t.rows), func(k int) string { return LineText(t.typ.Row, t.rows[k].Value, true) }, sub, p, r, collect)
}

// FindRows is FIND … IN TABLE t for generated code, text giving the text of a row as it is: sy-subrc is set to 0 where
// an occurrence is found, 4 otherwise. An exception or a runtime error panics.
func FindRows[R any](sy *Sy, t Tab[R], text func(row *R) string, sub string, p SearchParams, r TableRange, collect bool) FindTableResult {
	res, err := findRows(int(t.Lines()), func(k int) string { return text(t.row(int32(k))) }, sub, p, r, collect)
	if err != nil {
		panic(err)
	}
	sy.Subrc = 4
	if res.Found {
		sy.Subrc = 0
	}
	return res
}

// FieldMatches are the occurrences of FIND in a data object as RESULTS takes them, the line 0: those of FindStatement
// with ALL OCCURRENCES, the first otherwise.
func FieldMatches(val, sub string, p SearchParams) ([]TableMatch, error) {
	ms, err := searchMatches(val, sub, p, errFindInfiniteLoop)
	if err != nil {
		return nil, err
	}
	out := make([]TableMatch, len(ms))
	for i, m := range ms {
		out[i] = TableMatch{0, int32(m.off), int32(m.length)}
	}
	return out, nil
}

// FindFieldInto is FIND in a data object with RESULTS for generated code: FindInto with every occurrence.
func FindFieldInto(sy *Sy, val, sub string, p SearchParams) FindTableResult {
	ms, err := FieldMatches(val, sub, p)
	if err != nil {
		panic(err)
	}
	res := FindTableResult{Matches: ms}
	sy.Subrc = 4
	if len(ms) > 0 {
		last := ms[len(ms)-1]
		res.Found, res.Count, res.Line, res.Offset, res.Length = true, int32(len(ms)), last.Line, last.Offset, last.Length
		sy.Subrc = 0
	}
	return res
}

// MatchRows is RESULTS result_tab for generated code: the rows of t replaced by one for each occurrence, as row makes it.
func MatchRows[R any](t Tab[R], ms []TableMatch, row func(m TableMatch) R) {
	defer t.looping().hold()()
	t.Clear()
	for _, m := range ms {
		t.insertAt(t.Lines(), row(m))
	}
}

// tableBounds is the range FROM lin1 [OFFSET off1] TO lin2 [OFFSET off2] of FIND and REPLACE IN TABLE over n rows, size
// giving the length of a row (from 1) in units: its parts converted in the order lin1, off1, lin2, off2 (one that does
// not convert ends the program), each part not given by its default (1, 0, n, and -1 for the end of row lin2), then
// checked: CX_SY_TAB_RANGE_OUT_OF_BOUNDS where a line given is not a row of the table, where lin2 is below lin1, where
// an offset given is negative or beyond its row, or where off2 is below off1 in the same row.
func tableBounds(n int, size func(line int32) int32, r TableRange) (lin1, off1, lin2, off2 int32, err error) {
	if lin1, err = statementNumber(r.From, 1); err != nil {
		return
	}
	if off1, err = statementNumber(r.FromOffset, 0); err != nil {
		return
	}
	if lin2, err = statementNumber(r.To, int32(n)); err != nil {
		return
	}
	if off2, err = statementNumber(r.ToOffset, -1); err != nil {
		return
	}
	if r.From.Given && (lin1 < 1 || lin1 > int32(n)) || r.To.Given && (lin2 < 1 || lin2 > int32(n)) || lin2 < lin1 && n > 0 {
		err = errTabRange
		return
	}
	if r.FromOffset.Given && (off1 < 0 || n == 0 || off1 > size(lin1)) ||
		r.ToOffset.Given && (off2 < 0 || n == 0 || off2 > size(lin2)) ||
		r.ToOffset.Given && lin1 == lin2 && off2 < off1 {
		err = errTabRange
	}
	return
}

// The table form of REPLACE: REPLACE … IN TABLE itab [FROM lin1
// [OFFSET off1]] [TO lin2 [OFFSET off2]] WITH new with REPLACEMENT COUNT, LINE, OFFSET, LENGTH and RESULTS.

// ReplaceTableResult is what REPLACE IN TABLE returns: whether the pattern was found, sy-subrc, the number of
// replacements counted, the line, offset and length of the last of them (0 where none is counted), and, where asked
// for, every replacement counted in the order made.
type ReplaceTableResult struct {
	Found                       bool
	Subrc                       int32
	Count, Line, Offset, Length int32
	Matches                     []TableMatch
}

// replaceRows is REPLACE [FIRST OCCURRENCE|ALL OCCURRENCES OF] sub IN TABLE over n rows WITH repl, row giving the text
// of the row at k (from 0) as the statement takes it (a flat character-like structure as its field of type c), view the
// type of that text, store putting the text replaced back into the row. The range is converted and checked as
// tableBounds does; then an empty table gives sy-subrc 4, and an empty sub with ALL OCCURRENCES raises
// CX_SY_REPLACE_INFINITE_LOOP. Each row of the range is searched as FIND IN TABLE searches it, in the row as it was,
// and its occurrences replaced as REPLACE replaces those of a data object of type view; without ALL OCCURRENCES only
// the first occurrence of the table. sy-subrc is 4 where nothing is found, 2 where a row was cut off after a character
// other than a blank (any byte in byte mode), 0 otherwise. The count adds those of the rows; the line, offset and
// length are those of the last replacement counted.
func replaceRows(n int, view Type, row func(k int) string, store func(k int, s string), sub, repl string, p SearchParams,
	r TableRange, collect bool) (ReplaceTableResult, error) {
	w := p.width()
	lin1, off1, lin2, off2, err := tableBounds(n, func(line int32) int32 { return int32(len(row(int(line)-1)) / w) }, r)
	if err != nil {
		return ReplaceTableResult{}, err
	}
	res := ReplaceTableResult{Subrc: 4}
	if n == 0 {
		return res, nil
	}
	needle := sub
	if p.IgnoreCase && !p.ByteMode {
		needle = UpperCase(sub)
	}
	if needle == "" && p.All {
		return ReplaceTableResult{}, errReplaceInfiniteLoop
	}
	cut := false
	for line := lin1; line <= lin2; line++ {
		text := row(int(line) - 1)
		start, end := 0, len(text)/w
		if line == lin1 {
			start = int(off1)
		}
		if line == lin2 && off2 >= 0 {
			end = int(off2)
		}
		var ms []match
		if needle == "" {
			ms = []match{{start, 0}}
		} else {
			haystack := text
			if p.IgnoreCase && !p.ByteMode {
				haystack = UpperCase(text)
			}
			for from, limit := start*w, end*w; from <= limit; {
				q := indexAligned(haystack[from:limit], needle, w)
				if q < 0 {
					break
				}
				ms = append(ms, match{(from + q) / w, len(needle) / w})
				if !p.All {
					break
				}
				from += q + len(needle)
			}
		}
		if len(ms) == 0 {
			continue
		}
		rr := replaceText(view, text, ms, repl, p.ByteMode, collect)
		store(int(line)-1, rr.Value)
		res.Found = true
		res.Count += rr.Count
		if rr.Count > 0 {
			res.Line, res.Offset, res.Length = line, rr.Offset, rr.Length
		}
		for _, m := range rr.Matches {
			res.Matches = append(res.Matches, TableMatch{line, m.Offset, m.Length})
		}
		cut = cut || rr.Subrc == 2
		if !p.All {
			break
		}
	}
	switch {
	case !res.Found:
		res.Subrc = 4
	case cut:
		res.Subrc = 2
	default:
		res.Subrc = 0
	}
	return res, nil
}

// rowView is the type a row of type t is replaced as: a flat character-like structure as the field of type c of its
// length, any other row as it is.
func rowView(t Type) Type {
	if t.Kind == KindStruct {
		return TypeC(charFragment(t).length)
	}
	return t
}

// ReplaceInTable is REPLACE … IN TABLE t on the generic path, t a standard table of character-like rows, of byte-like
// rows in byte mode: replaceRows over its rows, each taken as it is.
func ReplaceInTable(t *Table, sub, repl string, p SearchParams, r TableRange, collect bool) (ReplaceTableResult, error) {
	rt := t.typ.Row
	return replaceRows(len(t.rows), rowView(rt), func(k int) string { return LineText(rt, t.rows[k].Value, true) },
		func(k int, s string) {
			if rt.Kind == KindStruct {
				t.rows[k].Value = CharStructFrom(rt, s)
			} else {
				t.rows[k].Value = s
			}
		}, sub, repl, p, r, collect)
}

// ReplaceRows is REPLACE … IN TABLE t for generated code: replaceRows, view the type a row is replaced as (rowView),
// text giving the text of a row as it is and store putting a text of type view back into it. sy-subrc is set; the
// COLLECT index of t is dropped where a row is changed. An exception or a runtime error panics.
func ReplaceRows[R any](sy *Sy, t Tab[R], view Type, text func(row *R) string, store func(row *R, s string), sub, repl string,
	p SearchParams, r TableRange, collect bool) ReplaceTableResult {
	res, err := replaceRows(int(t.Lines()), view, func(k int) string { return text(t.row(int32(k))) },
		func(k int, s string) {
			t.collecting().drop()
			store(t.row(int32(k)), s)
		}, sub, repl, p, r, collect)
	if err != nil {
		panic(err)
	}
	sy.Subrc = res.Subrc
	return res
}

// ReplaceFieldResult is what REPLACE in a data object with RESULTS returns to generated code: the result in the form of
// REPLACE IN TABLE's (the line 0) and the new content of the data object.
type ReplaceFieldResult struct {
	ReplaceTableResult
	Value string
}

// ReplaceFieldInto is REPLACE in a data object with RESULTS for generated code: ReplaceInto with every replacement
// counted in Matches.
func ReplaceFieldInto(sy *Sy, t Type, val, sub, repl string, p SearchParams) ReplaceFieldResult {
	r, err := replaceField(t, val, sub, repl, p, true)
	if err != nil {
		panic(err)
	}
	sy.Subrc = r.Subrc
	return ReplaceFieldResult{ReplaceTableResult{Found: r.Found, Subrc: r.Subrc, Count: r.Count, Offset: r.Offset,
		Length: r.Length, Matches: r.Matches}, r.Value}
}
