package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of search and replace, from testdata/find_functions.tsv, count_functions.tsv, contains_functions.tsv,
// replace_functions.tsv, find_statement.tsv and replace_statement.tsv (their headers explain the format). The calls are put
// together from the runtime's functions as the compiler's generic path does it: the arguments are evaluated from the left,
// the text arguments taken from their data objects, then the function.

func TestFindFunctionsTable(t *testing.T) {
	runTable(t, "find_functions.tsv", 3, 1, searchFunctionCell)
}
func TestCountFunctionsTable(t *testing.T) {
	runTable(t, "count_functions.tsv", 3, 1, searchFunctionCell)
}
func TestContainsFunctionsTable(t *testing.T) {
	runTable(t, "contains_functions.tsv", 3, 1, searchFunctionCell)
}
func TestReplaceFunctionsTable(t *testing.T) {
	runTable(t, "replace_functions.tsv", 3, 1, searchFunctionCell)
}

// searchArguments are the named arguments of a call, evaluated.
func searchArguments(t *testing.T, ops map[string]*calcCellOperand, list string) (map[string]partsArg, error) {
	args := map[string]partsArg{}
	var read []string
	for _, p := range partsArgument.FindAllStringSubmatch(list, -1) {
		read = append(read, p[0])
		switch {
		case p[2] == "abap_true" || p[2] == "abap_false":
			args[p[1]] = partsArg{flag: p[2]}
		default:
			if n, err := strconv.Atoi(p[2]); err == nil {
				args[p[1]] = partsArg{r: resolved{t: TypeI, v: int32(n)}, number: true}
				continue
			}
			a, err := resolveSubfield(t, ops, p[2])
			if err != nil {
				return nil, err
			}
			args[p[1]] = partsArg{r: a}
		}
	}
	if strings.Join(read, " ") != list {
		t.Fatalf("arguments %q", list)
	}
	return args, nil
}

// expression, operands, expected
func searchFunctionCell(t *testing.T, cols []string, _ string) string {
	m := partsCall.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("expression %q", cols[0])
	}
	fn, ops := m[1], substringOperands(t, cols[1])
	args, err := searchArguments(t, ops, m[2])
	if err != nil {
		return describe(err)
	}
	text := func(name string) string {
		a := args[name]
		return CharArgument(a.r.t, a.r.v.(string))
	}
	number := func(name string) IntArgument {
		if a, ok := args[name]; ok {
			return a.integer()
		}
		return IntArgument{}
	}
	sa := SearchArgs{Off: number("off"), Len: number("len"), Occ: number("occ"), IgnoreCase: args["case"].flag == "abap_false"}
	if v := args["val"]; v.r.t.Kind != KindString {
		sa.Whole = v.r.v.(string)
	}
	kinds := map[string]FindKind{"": FindOffset, "_end": FindEnd, "_any_of": FindAnyOf, "_any_not_of": FindAnyNotOf}
	switch {
	case strings.HasPrefix(fn, "find"):
		r, err := Find(kinds[strings.TrimPrefix(fn, "find")], text("val"), text("sub"), sa)
		if err != nil {
			return describe(err)
		}
		return strconv.Itoa(int(r))
	case strings.HasPrefix(fn, "count"):
		r, err := Count(kinds[strings.TrimPrefix(fn, "count")], text("val"), text("sub"), sa)
		if err != nil {
			return describe(err)
		}
		return strconv.Itoa(int(r))
	case strings.HasPrefix(fn, "contains"):
		form, sub := ContainsSub, "sub"
		for name, f := range map[string]ContainsForm{"sub": ContainsSub, "start": ContainsStart, "end": ContainsEnd} {
			if _, ok := args[name]; ok {
				form, sub = f, name
			}
		}
		r, err := Contains(kinds[strings.TrimPrefix(fn, "contains")], form, text("val"), text(sub), sa)
		if err != nil {
			return describe(err)
		}
		return fmt.Sprint(r)
	case fn == "replace":
		var r string
		var err error
		if _, ok := args["sub"]; ok {
			r, err = ReplaceSub(text("val"), text("sub"), text("with"), sa.Occ, sa.IgnoreCase)
		} else {
			r, err = ReplaceAt(text("val"), sa.Off, sa.Len, text("with"))
		}
		if err != nil {
			return describe(err)
		}
		checkValue(t, TypeString, r)
		return Notation(TypeString, r)
	}
	t.Fatalf("function %q", fn)
	return ""
}

func TestFindStatementTable(t *testing.T) { runTable(t, "find_statement.tsv", 3, 1, findStatementCell) }
func TestReplaceStatementTable(t *testing.T) {
	runTable(t, "replace_statement.tsv", 3, 1, replaceStatementCell)
}

var (
	findStatementForm    = regexp.MustCompile(`^FIND (?:(FIRST OCCURRENCE|ALL OCCURRENCES) OF )?(?:SUBSTRING )?(\w+) IN (?:(SECTION(?: OFFSET \w+)?(?: LENGTH \w+)?) OF )?(\w+)(.*)$`)
	replaceStatementForm = regexp.MustCompile(`^REPLACE (?:(FIRST OCCURRENCE|ALL OCCURRENCES) OF )?(?:SUBSTRING )?(\w+) IN (?:(SECTION(?: OFFSET \w+)?(?: LENGTH \w+)?) OF )?(\w+) WITH (\w+)(.*)$`)
	replaceSectionForm   = regexp.MustCompile(`^REPLACE (SECTION(?: OFFSET \w+)?(?: LENGTH \w+)?) OF (\w+) WITH (\w+)(.*)$`)
	sectionArgs          = regexp.MustCompile(`(OFFSET|LENGTH) (\w+)`)
	statementObjects     = regexp.MustCompile(`(?:^| )(\w+)=`)
)

// shownObjects are the names of the data objects an expected column lists, in order.
func shownObjects(want string) []string {
	var names []string
	for _, m := range statementObjects.FindAllStringSubmatch(regexp.MustCompile(`\[[^\]]*\]`).ReplaceAllString(want, "[]"), -1) {
		names = append(names, m[1])
	}
	return names
}

// textObject is whether a data object of type t is shown in [].
func textObject(t Type) bool {
	switch t.Kind {
	case KindC, KindN, KindD, KindT, KindString, KindX, KindXString:
		return true
	}
	return false
}

func objectNotation(t Type, v any) string {
	if textObject(t) {
		return bracketed(t, v)
	}
	return Notation(t, v)
}

// storeCount puts n into the data object of a MATCH or REPLACEMENT addition, by the conversion table.
func storeCount(t *testing.T, op *calcCellOperand, n int32) {
	v, err := Convert(TypeI, n, op.t)
	if err != nil {
		t.Fatalf("storing %d: %v", n, err)
	}
	checkValue(t, op.t, v)
	op.v = v
}

func searchSection(ops map[string]*calcCellOperand, spec string) SearchSection {
	s := SearchSection{}
	if spec == "" {
		return s
	}
	s.Given = true
	for _, m := range sectionArgs.FindAllStringSubmatch(spec, -1) {
		a := ops[m[2]]
		if m[1] == "OFFSET" {
			s.Off = IntArg(a.t, a.v)
		} else {
			s.Len = IntArg(a.t, a.v)
		}
	}
	return s
}

func statementParams(all, section string, tail string, ops map[string]*calcCellOperand) SearchParams {
	return SearchParams{All: all == "ALL OCCURRENCES", IgnoreCase: strings.Contains(tail, "IGNORING CASE"),
		ByteMode: strings.Contains(tail, "IN BYTE MODE"), Section: searchSection(ops, section)}
}

func statementText(op *calcCellOperand, byteMode bool) string {
	if byteMode {
		return op.v.(string)
	}
	return CharArgument(op.t, op.v.(string))
}

func statementOutcome(ops map[string]*calcCellOperand, want string, err error, subrc int32) string {
	var parts []string
	for _, name := range shownObjects(want) {
		parts = append(parts, name+"="+objectNotation(ops[name].t, ops[name].v))
	}
	if _, ok := err.(*RuntimeError); ok {
		return describe(err)
	}
	if err != nil {
		return describe(err) + " " + strings.Join(parts, " ")
	}
	return fmt.Sprintf("%s sy-subrc=%d", strings.Join(parts, " "), subrc)
}

// statement, operands, expected
func findStatementCell(t *testing.T, cols []string, want string) string {
	m := findStatementForm.FindStringSubmatch(strings.TrimSuffix(cols[0], "."))
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	p := statementParams(m[1], m[3], m[5], ops)
	dobj := ops[m[4]]
	r, err := FindStatement(dobj.v.(string), statementText(ops[m[2]], p.ByteMode), p)
	if err != nil {
		return statementOutcome(ops, want, err, 0)
	}
	subrc := int32(4)
	if r.Found {
		subrc = 0
	}
	for _, a := range regexp.MustCompile(`MATCH (COUNT|OFFSET|LENGTH) (\w+)`).FindAllStringSubmatch(m[5], -1) {
		n := map[string]int32{"COUNT": r.Count, "OFFSET": r.Offset, "LENGTH": r.Length}[a[1]]
		if a[1] != "COUNT" && !r.Found {
			continue
		}
		storeCount(t, ops[a[2]], n)
	}
	return statementOutcome(ops, want, nil, subrc)
}

// statement, operands, expected
func replaceStatementCell(t *testing.T, cols []string, want string) string {
	stmt := strings.TrimSuffix(cols[0], ".")
	ops := substringOperands(t, cols[1])
	if m := replaceSectionForm.FindStringSubmatch(stmt); m != nil {
		byteMode := strings.Contains(m[4], "IN BYTE MODE")
		dobj := ops[m[2]]
		v, rc, err := ReplaceSection(dobj.t, dobj.v.(string), statementText(ops[m[3]], byteMode), searchSection(ops, m[1]), byteMode)
		if err != nil {
			return statementOutcome(ops, want, err, 0)
		}
		checkValue(t, dobj.t, v)
		dobj.v = v
		return statementOutcome(ops, want, nil, rc)
	}
	m := replaceStatementForm.FindStringSubmatch(stmt)
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	p := statementParams(m[1], m[3], m[6], ops)
	dobj := ops[m[4]]
	r, err := ReplaceStatement(dobj.t, dobj.v.(string), statementText(ops[m[2]], p.ByteMode), statementText(ops[m[5]], p.ByteMode), p)
	if err != nil {
		return statementOutcome(ops, want, err, 0)
	}
	checkValue(t, dobj.t, r.Value)
	dobj.v = r.Value
	for _, a := range regexp.MustCompile(`REPLACEMENT (COUNT|OFFSET|LENGTH) (\w+)`).FindAllStringSubmatch(m[6], -1) {
		n := map[string]int32{"COUNT": r.Count, "OFFSET": r.Offset, "LENGTH": r.Length}[a[1]]
		if a[1] != "COUNT" && !r.Found {
			continue
		}
		storeCount(t, ops[a[2]], n)
	}
	return statementOutcome(ops, want, nil, r.Subrc)
}

// MustFindOf, MustReplaceSub and MustReplaceAt give what Find, ReplaceSub and ReplaceAt give and panic with their
// exception. MustFindOf takes the trailing blanks of a flat val where find( ) does.
func TestMustFindReplace(t *testing.T) {
	val, sub := FromUTF8("abcabc"), FromUTF8("bc")
	none := IntArgument{}
	if got := MustFindOf(FindOffset, TypeString, val, sub, none, none, none, false); got != 1 {
		t.Errorf("MustFindOf = %d", got)
	}
	if got := MustFindOf(FindOffset, TypeString, val, sub, IntArg(TypeI, int32(2)), none, none, false); got != 4 {
		t.Errorf("MustFindOf off 2 = %d", got)
	}
	c8 := FromUTF8("abcabc  ")
	if got := MustFindOf(FindOffset, TypeC(8), c8, FromUTF8(" "), none, none, IntArg(TypeI, int32(-1)), false); got != 7 {
		t.Errorf("MustFindOf of a blank from the right in c8 = %d", got)
	}
	if got := MustFindOf(FindOffset, TypeString, val, FromUTF8("BC"), none, none, none, true); got != 1 {
		t.Errorf("MustFindOf ignoring case = %d", got)
	}
	if got := ToUTF8(MustReplaceSub(val, sub, FromUTF8("X"), none, false)); got != "aXabc" {
		t.Errorf("MustReplaceSub = %q", got)
	}
	if got := ToUTF8(MustReplaceSub(val, sub, FromUTF8("X"), IntArg(TypeI, int32(0)), false)); got != "aXaX" {
		t.Errorf("MustReplaceSub occ 0 = %q", got)
	}
	if got := ToUTF8(MustReplaceAt(val, IntArg(TypeI, int32(1)), IntArg(TypeI, int32(2)), FromUTF8("X"))); got != "aXabc" {
		t.Errorf("MustReplaceAt = %q", got)
	}
	_, err := attempt(func() (any, error) { return MustFindOf(FindOffset, TypeString, val, "", none, none, none, false), nil })
	if describe(err) != "EXC:"+CxStrgParVal {
		t.Errorf("MustFindOf of an empty sub: %v", err)
	}
	_, err = attempt(func() (any, error) {
		return MustFindOf(FindOffset, TypeString, val, sub, IntArg(TypeI, int32(7)), none, none, false), nil
	})
	if describe(err) != "EXC:"+CxRangeOutOfBounds {
		t.Errorf("MustFindOf beyond the text: %v", err)
	}
	_, err = attempt(func() (any, error) {
		return MustReplaceAt(val, IntArg(TypeString, FromUTF8("abc")), none, sub), nil
	})
	if describe(err) != "EXC:"+CxConversionNoNumber {
		t.Errorf("MustReplaceAt of an off that is no number: %v", err)
	}
}
