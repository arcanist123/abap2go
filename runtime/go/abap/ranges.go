package abap

// The predicate a IN r with a ranges table r on the generic path: docs/spec/comparison.md, "IN". A ranges table is an
// internal table of any kind whose row has four components: the sign (c LENGTH 1), the option (c LENGTH 2), and low
// and high, of one type.

import "fmt"

// RangeOf is TYPE RANGE OF low: a standard table with the default key of rows sign, option, low and high.
func RangeOf(low Type) Type {
	row := Structure(
		Component{Name: "sign", Type: TypeC(1)},
		Component{Name: "option", Type: TypeC(2)},
		Component{Name: "low", Type: low},
		Component{Name: "high", Type: low},
	)
	return TableTypeOf(&TableType{Kind: KindStandard, Row: row, Primary: Key{Name: PrimaryKeyName, Components: DefaultKey(row)}})
}

var (
	signI = FromUTF8("I")
	signE = FromUTF8("E")
)

// rangeOptions is the options of a row, each by its two characters.
var rangeOptions = map[string]string{}

func init() {
	for _, o := range []string{"EQ", "NE", "GT", "GE", "LT", "LE", "BT", "NB", "CP", "NP"} {
		rangeOptions[FromUTF8(o)] = o
	}
}

// In is a IN r: a of type ta against the rows of the ranges table r of type tr, in the order of the table. A row with
// sign I is skipped once an I row was true; a true E row makes it false at once. CP and NP set sy-fdpos. The error is a
// *RuntimeError: a sign or an option that is not one, or a comparison that is not possible.
func In(sy *Sy, ta Type, a any, tr Type, r *Table) (bool, error) {
	row := tr.Table.Row.Struct.Components
	tl, th := row[2].Type, row[3].Type
	included, anyI := false, false
	for _, x := range r.rows {
		v := x.Value.(Struct)
		sign := v[0].(string)
		isI := sign == signI
		if !isI && sign != signE {
			return false, &RuntimeError{Name: "CHECK_SELOPT_ILLEGAL_SIGN",
				Text: fmt.Sprintf("the sign %q of a row of a ranges table is not I or E", ToUTF8(sign))}
		}
		if isI {
			anyI = true
			if included {
				continue
			}
		}
		option, ok := rangeOptions[v[1].(string)]
		if !ok {
			return false, &RuntimeError{Name: "CHECK_SELOPT_ILLEGAL_OPTION",
				Text: fmt.Sprintf("the option %q of a row of a ranges table is not one", ToUTF8(v[1].(string)))}
		}
		holds, err := rangeRow(sy, option, ta, a, tl, v[2], th, v[3])
		if err != nil {
			return false, err
		}
		if !holds {
			continue
		}
		if !isI {
			return false, nil
		}
		included = true
	}
	return included || !anyI, nil
}

// MustIn is In for generated code: a runtime error panics, and ends the program.
func MustIn(sy *Sy, ta Type, a any, tr Type, r *Table) bool {
	holds, err := In(sy, ta, a, tr, r)
	if err != nil {
		panic(err)
	}
	return holds
}

// rangeRow is the comparison of one row with the option, low and high.
func rangeRow(sy *Sy, option string, ta Type, a any, tl Type, low any, th Type, high any) (bool, error) {
	switch option {
	case "BT", "NB":
		if !inComparable(ta, tl) {
			return false, notComparable()
		}
		// a BETWEEN low AND high: high is not looked at when a is below low
		c, err := Compare(ta, a, tl, low)
		if err != nil {
			return false, err
		}
		between := c >= 0
		if between {
			c, err := Compare(ta, a, th, high)
			if err != nil {
				return false, err
			}
			between = c <= 0
		}
		return between == (option == "BT"), nil
	case "CP", "NP":
		ta, a = charLike(ta, a)
		tl, low = charLike(tl, low)
		th, high = charLike(th, high)
		holds, err := InPattern(sy, ta, a, tl, low, th, high)
		return holds == (option == "CP"), err
	}
	if !inComparable(ta, tl) {
		return false, notComparable()
	}
	c, err := Compare(ta, a, tl, low)
	if err != nil {
		return false, err
	}
	switch option {
	case "EQ":
		return c == 0, nil
	case "NE":
		return c != 0, nil
	case "GT":
		return c > 0, nil
	case "GE":
		return c >= 0, nil
	case "LT":
		return c < 0, nil
	}
	return c <= 0, nil
}

// InPattern is the option CP of a row: a CP low, where low of a fixed length takes high behind it, both in their full
// length. A flat character-like structure is taken as a c of its length before (charLike, or a structure_text in compiled
// code). It sets sy-fdpos; an operand that is not character-like is the error UC_OBJECTS_NOT_CHARLIKE.
func InPattern(sy *Sy, ta Type, a any, tl Type, low any, th Type, high any) (bool, error) {
	if !isText(tl.Kind) || tl.Kind == KindString || !isText(th.Kind) {
		// a string is the pattern alone; another type fails as an operand of CP
		return Operate(sy, OpCP, ta, a, tl, low)
	}
	// low and high in their full length, a pattern of their kind
	return Operate(sy, OpCP, ta, a, Type{Kind: tl.Kind, Length: tl.Length + th.Length}, low.(string)+high.(string))
}

// MustInPattern is InPattern for generated code: a runtime error panics, and ends the program.
func MustInPattern(sy *Sy, ta Type, a any, tl Type, low any, th Type, high any) bool {
	holds, err := InPattern(sy, ta, a, tl, low, th, high)
	if err != nil {
		panic(err)
	}
	return holds
}

// The options a row of a ranges table of compiled code is compared by (InTable): NE, LE, GE, NB and NP are the
// negations of EQ, GT, LT, BT and CP.
const (
	InEQ = iota
	InGT
	InLT
	InBT
	InCP
)

// inOptions is each option by its two characters: what InTable compares by, and whether it negates the result.
var inOptions = map[string]struct {
	by     int
	negate bool
}{}

func init() {
	for o, by := range map[string]int{"EQ": InEQ, "GT": InGT, "LT": InLT, "BT": InBT, "CP": InCP} {
		inOptions[FromUTF8(o)] = struct {
			by     int
			negate bool
		}{by, false}
	}
	for o, by := range map[string]int{"NE": InEQ, "LE": InGT, "GE": InLT, "NB": InBT, "NP": InCP} {
		inOptions[FromUTF8(o)] = struct {
			by     int
			negate bool
		}{by, true}
	}
}

// InTable is a IN r of compiled code, r a ranges table of any kind (docs/spec/comparison.md, "IN"): the rules of In
// over the rows of r in its order. parts gives the sign and the option of a row; holds compares the operand, evaluated
// once before, with low, or low and high, of a row by InEQ … InCP, and ends the program where that comparison is not
// possible. A sign or an option that is not one ends the program where its row is reached.
func InTable[R any](r Tab[R], parts func(*R) (string, string), holds func(*R, int) bool) bool {
	included, anyI := false, false
	for i := range r.Lines() {
		p := r.row(i)
		sign, option := parts(p)
		isI := sign == signI
		if !isI && sign != signE {
			panic(&RuntimeError{Name: "CHECK_SELOPT_ILLEGAL_SIGN",
				Text: fmt.Sprintf("the sign %q of a row of a ranges table is not I or E", ToUTF8(sign))})
		}
		if isI {
			anyI = true
			if included {
				continue
			}
		}
		o, ok := inOptions[option]
		if !ok {
			panic(&RuntimeError{Name: "CHECK_SELOPT_ILLEGAL_OPTION",
				Text: fmt.Sprintf("the option %q of a row of a ranges table is not one", ToUTF8(option))})
		}
		if holds(p, o.by) == o.negate {
			continue
		}
		if !isI {
			return false
		}
		included = true
	}
	return included || !anyI
}

// InFails ends the program with the runtime error name, for a row of a ranges table whose comparison with the operand
// the static types already rule out: UC_OBJECTS_NOT_COMPARABLE or UC_OBJECTS_NOT_CHARLIKE.
func InFails(name string) bool {
	if name == "UC_OBJECTS_NOT_COMPARABLE" {
		panic(notComparable())
	}
	panic(&RuntimeError{Name: name, Text: "Only character-like data objects are supported at the argument position."})
}

// charLike is a flat character-like structure as a c of its length, any other operand as it is.
func charLike(t Type, v any) (Type, any) {
	if t.Kind == KindStruct && IsFlat(t) && isCharStruct(t) {
		return CharStructText(t, v.(Struct))
	}
	return t, v
}

// inComparable reports whether a structure and an elementary field can be compared: a character-like structure with any
// field, another flat structure with a c at most as long as its first fragment, which is character-like. The syntax check
// lets the others pass behind IN (a warning), and the program ends when a row is compared.
func inComparable(ta, tb Type) bool {
	if ta.Kind == KindStruct && tb.Kind == KindStruct || ta.Kind != KindStruct && tb.Kind != KindStruct {
		return true
	}
	if tb.Kind == KindStruct {
		ta, tb = tb, ta
	}
	if tb.Kind == KindTable || tb.Kind == KindRef || !IsFlat(ta) {
		return false
	}
	if isCharStruct(ta) {
		return true
	}
	f := fragments(ta)[0]
	return tb.Kind == KindC && f.class == fragChar && tb.Length <= f.length
}

func notComparable() error {
	return &RuntimeError{Name: "UC_OBJECTS_NOT_COMPARABLE", Text: "Data objects in Unicode programs cannot be compared."}
}
