package abap

import (
	"fmt"
	"regexp"
	"strconv"
	"testing"
)

// The cells of the case mapping, from testdata/case_upper.tsv, case_lower.tsv, case_functions.tsv and
// case_translate.tsv (their headers explain the format). The calls are put together from the runtime's functions as
// the compiler's generic path does it: the arguments taken from their data objects, then the function.

func TestCaseUpperTable(t *testing.T) { caseMappingTable(t, "case_upper.tsv", upperUnit) }

func TestCaseLowerTable(t *testing.T) { caseMappingTable(t, "case_lower.tsv", lowerUnit) }

// caseMappingTable checks that the mapping is that of the table: every UTF-16 code unit of it, and no other.
func caseMappingTable(t *testing.T, name string, mapping func(rune) rune) {
	listed := map[rune]bool{}
	runTable(t, name, 2, 1, func(t *testing.T, cols []string, _ string) string {
		u, err := strconv.ParseUint(cols[0], 16, 16)
		if err != nil {
			t.Fatalf("code unit %q: %v", cols[0], err)
		}
		listed[rune(u)] = true
		return fmt.Sprintf("%04X", mapping(rune(u)))
	})
	for u := rune(0); u <= 0xFFFF; u++ {
		if !listed[u] && mapping(u) != u {
			t.Errorf("%04X is not in %s and is mapped", u, name)
		}
	}
}

func TestCaseFunctionsTable(t *testing.T) { runTable(t, "case_functions.tsv", 3, 1, caseFunctionCell) }

// TestMustMixedDefaults checks the defaults the compiler leaves to the runtime: sep _ and min 1.
func TestMustMixedDefaults(t *testing.T) {
	if MixedSep != FromUTF8("_") {
		t.Fatalf("MixedSep is %q", MixedSep)
	}
	if r := MustToMixed(FromUTF8("ab_c_d"), MixedSep, MixedDefault, IntArgument{}); r != FromUTF8("abCD") {
		t.Errorf("to_mixed( `ab_c_d` ) gives %q", r)
	}
	if r := MustFromMixed(FromUTF8("aBcD"), MixedSep, MixedDefault, IntArgument{}); r != FromUTF8("A_BC_D") {
		t.Errorf("from_mixed( `aBcD` ) gives %q", r)
	}
}

func TestCaseTranslateTable(t *testing.T) { runTable(t, "case_translate.tsv", 3, 1, caseTranslateCell) }

var caseCall = regexp.MustCompile(`^(to_upper|to_lower|to_mixed|from_mixed)\( (.*) \)$`)
var caseParameter = regexp.MustCompile(`(val|sep|case|min) = ([\w+()*]+)`)

// expression, operands, expected
func caseFunctionCell(t *testing.T, cols []string, _ string) string {
	call := caseCall.FindStringSubmatch(cols[0])
	if call == nil {
		t.Fatalf("expression %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	args := map[string]resolved{}
	// every argument is evaluated, a subfield checked, before the function looks at any
	for _, m := range caseParameter.FindAllStringSubmatch(call[2], -1) {
		arg, err := resolveSubfield(t, ops, m[2])
		if err != nil {
			return describe(err)
		}
		args[m[1]] = arg
	}
	text := func(a resolved) string { return CharArgument(a.t, a.v.(string)) }
	val := text(args["val"])
	var r string
	var err error
	switch call[1] {
	case "to_upper":
		r = ToUpper(val)
	case "to_lower":
		r = ToLower(val)
	default:
		sep := FromUTF8("_")
		if a, ok := args["sep"]; ok {
			sep = text(a)
		}
		mixed := MixedDefault
		if a, ok := args["case"]; ok {
			mixed = CaseArgument(text(a))
		}
		minimum := resolved{t: TypeI, v: int32(1)}
		if a, ok := args["min"]; ok {
			minimum = a
		}
		function := ToMixed
		if call[1] == "from_mixed" {
			function = FromMixed
		}
		r, err = function(val, sep, mixed, minimum.t, minimum.v)
	}
	if err != nil {
		return describe(err)
	}
	checkValue(t, TypeString, r)
	return Notation(TypeString, r)
}

var translateCase = regexp.MustCompile(`^TRANSLATE (\S+) TO (UPPER|LOWER) CASE$`)

// statement, operands, expected
func caseTranslateCell(t *testing.T, cols []string, _ string) string {
	m := translateCase.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("statement %q", cols[0])
	}
	ops := substringOperands(t, cols[1])
	target, err := resolveSubfield(t, ops, m[1])
	if err != nil {
		return describe(err) + "," + Notation(ops["a"].t, ops["a"].v)
	}
	mapping := UpperCase
	if m[2] == "LOWER" {
		mapping = LowerCase
	}
	target.write(mapping(target.v.(string)))
	return Notation(ops["a"].t, ops["a"].v)
}
