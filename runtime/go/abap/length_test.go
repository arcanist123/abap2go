package abap

import (
	"errors"
	"math/rand/v2"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of the length functions, the extremum functions and distance( ), from testdata/length_functions.tsv,
// extremum_functions.tsv and distance.tsv (their headers explain the format). The calls are put together from the
// runtime's functions as the compiler's generic path does it: the arguments taken from their data objects, then the
// function.

func TestLengthFunctionsTable(t *testing.T) { runTable(t, "length_functions.tsv", 3, 1, lengthCell) }

func TestExtremumFunctionsTable(t *testing.T) { runTable(t, "extremum_functions.tsv", 3, 1, extremumCell) }

func TestDistanceTable(t *testing.T) { runTable(t, "distance.tsv", 3, 1, distanceCell) }

var lengthCall = regexp.MustCompile(`^(strlen|numofchar|charlen|xstrlen)\( (\S+) \)$`)

// expression, operands, expected
func lengthCell(t *testing.T, cols []string, _ string) string {
	m := lengthCall.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("expression %q", cols[0])
	}
	a, err := resolveSubfield(t, substringOperands(t, cols[1]), m[2])
	if err != nil {
		return describe(err)
	}
	v := a.v.(string)
	var r int32
	switch m[1] {
	case "strlen":
		_, n := MustValueOf(Strlen(a.t, v))
		r = n.(int32)
	case "numofchar":
		r = Numofchar(v)
	case "charlen":
		r = Charlen(v)
	case "xstrlen":
		r = Xstrlen(v)
	}
	return Notation(TypeI, r)
}

var extremumCall = regexp.MustCompile(`^(cmax|cmin)\( (.*) \)$`)

// an argument: a data object, a subfield, a number or CONV type( data object )
var argument = regexp.MustCompile(`(val\d|max) = (CONV \w+\( \w+ \)|[\w+()*]+)`)
var conversion = regexp.MustCompile(`^CONV (\w+)\( (\w+) \)$`)

// arguments evaluates every argument of a call, in the order they are written, before the function looks at any.
func arguments(t *testing.T, ops map[string]*calcCellOperand, list string) (map[string]resolved, error) {
	args := map[string]resolved{}
	var read []string
	for _, m := range argument.FindAllStringSubmatch(list, -1) {
		read = append(read, m[0])
		if c := conversion.FindStringSubmatch(m[2]); c != nil {
			// a result that is not character-like is the text a string template gives for it
			target, source := parseTypeName(t, c[1]), ops[c[2]]
			v, err := Convert(source.t, source.v, target)
			if err != nil {
				return nil, err
			}
			text, err := Embed(templateSession(), target, v)
			if err != nil {
				return nil, err
			}
			args[m[1]] = resolved{t: TypeString, v: text}
			continue
		}
		if n, err := strconv.Atoi(m[2]); err == nil { // a number literal
			args[m[1]] = resolved{t: TypeI, v: int32(n)}
			continue
		}
		a, err := resolveSubfield(t, ops, m[2])
		if err != nil {
			return nil, err
		}
		args[m[1]] = a
	}
	if strings.Join(read, " ") != list {
		t.Fatalf("arguments %q", list)
	}
	return args, nil
}

func charArgument(a resolved) string { return CharArgument(a.t, a.v.(string)) }

// expression, operands, expected
func extremumCell(t *testing.T, cols []string, _ string) string {
	m := extremumCall.FindStringSubmatch(cols[0])
	if m == nil {
		t.Fatalf("expression %q", cols[0])
	}
	args, err := arguments(t, substringOperands(t, cols[1]), m[2])
	if err != nil {
		return describe(err)
	}
	var texts []string
	for _, name := range []string{"val1", "val2", "val3", "val4", "val5", "val6", "val7", "val8", "val9"} {
		if a, ok := args[name]; ok {
			texts = append(texts, charArgument(a))
		}
	}
	function := CMax
	if m[1] == "cmin" {
		function = CMin
	}
	r := function(texts[0], texts[1:]...)
	checkValue(t, TypeString, r)
	return Notation(TypeString, r)
}

// expression, operands, expected
func distanceCell(t *testing.T, cols []string, _ string) string {
	list, ok := strings.CutPrefix(cols[0], "distance( ")
	if list, ok = strings.CutSuffix(list, " )"); !ok {
		t.Fatalf("expression %q", cols[0])
	}
	args, err := arguments(t, substringOperands(t, cols[1]), list)
	if err != nil {
		return describe(err)
	}
	val1, val2 := charArgument(args["val1"]), charArgument(args["val2"])
	maximum, ok := args["max"]
	if !ok {
		return Notation(TypeI, Distance(val1, val2))
	}
	r, err := DistanceMax(val1, val2, maximum.t, maximum.v)
	if err != nil {
		return describe(err)
	}
	return Notation(TypeI, r)
}

// Halves of a surrogate pair, which the tables cannot write: only a high one followed by a low one is one character.
func TestCharlenSurrogates(t *testing.T) {
	high, low := "\xD8\x3D", "\xDC\x7D"
	for _, c := range []struct {
		text string
		want int32
	}{{high, 1}, {low, 1}, {high + low, 2}, {low + high, 1}, {high + high, 1}, {low + low, 1}, {high + "\x00a", 1},
		{high + low + high, 2}} {
		if got := Charlen(c.text); got != c.want {
			t.Errorf("charlen of % X: %d, want %d", c.text, got, c.want)
		}
	}
}

// The banded distance against the whole table, over small alphabets, with and without max.
func TestDistanceBand(t *testing.T) {
	whole := func(a, b []rune) int32 {
		row := make([]int32, len(b)+1)
		for j := range row {
			row[j] = int32(j)
		}
		for i := 1; i <= len(a); i++ {
			diagonal := row[0]
			row[0] = int32(i)
			for j := 1; j <= len(b); j++ {
				d := diagonal
				if a[i-1] != b[j-1] {
					d++
				}
				diagonal = row[j]
				row[j] = min(d, row[j]+1, row[j-1]+1)
			}
		}
		return row[len(b)]
	}
	random := rand.New(rand.NewPCG(1, 2))
	word := func(letters int) []rune {
		w := make([]rune, random.IntN(30))
		for i := range w {
			w[i] = rune('a' + random.IntN(letters))
		}
		return w
	}
	for range 20000 {
		letters := 1 + random.IntN(4)
		a, b := word(letters), word(letters)
		x, y := FromUTF8(string(a)), FromUTF8(string(b))
		want := whole(a, b)
		if got := Distance(x, y); got != want {
			t.Fatalf("distance %q %q: %d, want %d", string(a), string(b), got, want)
		}
		limit := int32(1 + random.IntN(32))
		got, err := DistanceMax(x, y, TypeI, limit)
		if err != nil || got != min(want, limit) {
			t.Fatalf("distance %q %q max %d: %d %v, want %d", string(a), string(b), limit, got, err, min(want, limit))
		}
	}
	long := FromUTF8(strings.Repeat("a", 100000))
	if got, err := DistanceMax(long, FromUTF8(strings.Repeat("b", 100000)), TypeI, int32(5)); err != nil || got != 5 {
		t.Errorf("long distance with max: %d %v", got, err)
	}
}

// TestMustDistance checks what the compiler leaves to the runtime: no max, max converted to i, and max 0 or less.
func TestMustDistance(t *testing.T) {
	a, b := FromUTF8("kitten"), FromUTF8("sitting")
	if r := MustDistance(a, b, IntArgument{}); r != 3 {
		t.Errorf("distance( ) without max gives %d", r)
	}
	if r := MustDistance(a, b, IntArg(TypeString, FromUTF8("2"))); r != 2 {
		t.Errorf("distance( ) with max `2` gives %d", r)
	}
	defer func() {
		var e *Exception
		if err, ok := recover().(error); !ok || !errors.As(err, &e) || e.Class != CxStrgParVal {
			t.Errorf("distance( ) with max 0 does not raise %s", CxStrgParVal)
		}
	}()
	MustDistance(a, b, IntArg(TypeI, int32(0)))
}
