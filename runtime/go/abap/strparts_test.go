package abap

import (
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of the parts and rearrangements, from testdata/parts_functions.tsv and substring_search.tsv (their headers
// explain the format). The calls are put together from the runtime's functions as the compiler's generic path does it:
// the arguments are evaluated from the left, the text arguments taken from their data objects, then the function.

func TestPartsFunctionsTable(t *testing.T) { runTable(t, "parts_functions.tsv", 3, 1, partsCell) }

func TestSubstringSearchTable(t *testing.T) { runTable(t, "substring_search.tsv", 3, 1, partsCell) }

var partsCall = regexp.MustCompile(`^(\w+)\( (.*) \)$`)
var partsArgument = regexp.MustCompile(`(\w+) = (\S+)`)

// an evaluated argument: a text, a number or a boolean constant
type partsArg struct {
	r      resolved
	number bool
	flag   string
}

func (a partsArg) integer() IntegerArgument { return IntArg(a.r.t, a.r.v) }

// IntegerArgument is IntArgument under the name the test uses.
type IntegerArgument = IntArgument

// expression, operands, expected
func partsCell(t *testing.T, cols []string, _ string) string {
	m := partsCall.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("expression %q", cols[0])
	}
	fn, list, ops := m[1], m[2], substringOperands(t, cols[1])
	args := map[string]partsArg{}
	if fn == "reverse" {
		a, err := resolveSubfield(t, ops, list)
		if err != nil {
			return describe(err)
		}
		return Notation(TypeString, Reverse(CharArgument(a.t, a.v.(string))))
	}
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
				return describe(err)
			}
			args[p[1]] = partsArg{r: a}
		}
	}
	if strings.Join(read, " ") != list {
		t.Fatalf("arguments %q", list)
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
	var r string
	var err error
	switch fn {
	case "substring":
		r, err = SubstringOf(text("val"), number("off"), number("len"))
	case "repeat":
		r, err = Repeat(text("val"), number("occ"))
	case "insert":
		r, err = Insert(text("val"), text("sub"), number("off"))
	default:
		r, err = searchCell(fn, args, text, number)
	}
	if err != nil {
		return describe(err)
	}
	checkValue(t, TypeString, r)
	return Notation(TypeString, r)
}

// searchCell is the substring_from( ), substring_after( ), substring_before( ) or substring_to( ) of a cell.
func searchCell(fn string, args map[string]partsArg, text func(string) string, number func(string) IntArgument) (string, error) {
	kinds := map[string]SearchKind{"substring_from": SubstringFrom, "substring_after": SubstringAfter,
		"substring_before": SubstringBefore, "substring_to": SubstringTo}
	kind, ok := kinds[fn]
	if !ok {
		panic("function " + fn)
	}
	return SubstringSearch(kind, text("val"), text("sub"), number("occ"), number("len"), args["case"].flag == "abap_false")
}
