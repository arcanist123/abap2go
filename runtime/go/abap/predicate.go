package abap

// The predicate expression IS INITIAL and the string, byte and bit operators: docs/spec/comparison.md, "Predicate
// expressions and comparison operators". The comparison types do not apply to the operators: nothing is converted,
// the operands must be of the kinds the operator works on.

import (
	"fmt"
	"strings"
)

// Truth is the result of boolc( ) and xsdbool( ) for a condition that holds or not: X or a blank, the value of a
// string (boolc) or of a c of length 1 (xsdbool), as ABAP text, see docs/spec/comparison.md.
func Truth(holds bool) string {
	if holds {
		return "\x00X"
	}
	return "\x00 "
}

// IsInitial is v IS INITIAL for v of type t.
func IsInitial(t Type, v any) bool {
	switch t.Kind {
	case KindC:
		return textTrimRight(v.(string), " ") == ""
	case KindN, KindD, KindT:
		return textTrimRight(v.(string), "0") == ""
	case KindString, KindXString:
		return v.(string) == ""
	case KindX:
		return strings.Count(v.(string), "\x00") == len(v.(string))
	case KindI:
		return v.(int32) == 0
	case KindInt8:
		return v.(int64) == 0
	case KindB:
		return v.(uint8) == 0
	case KindS:
		return v.(int16) == 0
	case KindP:
		p := v.(Packed)
		return p.hi == 0 && p.lo == 0
	case KindF:
		return v.(float64) == 0 // either zero, and no NaN
	case KindDecfloat16, KindDecfloat34:
		d := v.(Decfloat)
		return d.form == formFinite && d.hi == 0 && d.lo == 0 // a zero of any sign and exponent
	case KindUtclong:
		return v.(Utclong) == 0
	case KindStruct:
		// every component initial by the rules of its type, nested structures in turn: not their bytes, so a
		// decfloat component holding -0 or 0.00 is initial
		s := v.(Struct)
		for i, c := range t.Struct.Components {
			if !IsInitial(c.Type, s[i]) {
				return false
			}
		}
		return true
	case KindTable:
		return v.(*Table).Len() == 0
	case KindRef:
		return v.(DataRef).IsInitial()
	}
	panic(fmt.Sprintf("abap: no initial value for %v", t))
}

// Operator is a comparison operator for character-like operands, byte-like operands or bit patterns.
type Operator uint8

const (
	OpCO Operator = iota + 1
	OpCN
	OpCA
	OpNA
	OpCS
	OpNS
	OpCP
	OpNP
	OpByteCO
	OpByteCN
	OpByteCA
	OpByteNA
	OpByteCS
	OpByteNS
	OpO
	OpZ
	OpM
)

var operatorNames = [...]string{
	OpCO: "CO", OpCN: "CN", OpCA: "CA", OpNA: "NA", OpCS: "CS", OpNS: "NS", OpCP: "CP", OpNP: "NP",
	OpByteCO: "BYTE-CO", OpByteCN: "BYTE-CN", OpByteCA: "BYTE-CA", OpByteNA: "BYTE-NA", OpByteCS: "BYTE-CS",
	OpByteNS: "BYTE-NS", OpO: "O", OpZ: "Z", OpM: "M",
}

func (o Operator) String() string {
	if int(o) < len(operatorNames) && operatorNames[o] != "" {
		return operatorNames[o]
	}
	return fmt.Sprintf("Operator(%d)", uint8(o))
}

// negated is the operator that o is the negation of, and whether o is one of the negations.
func (o Operator) negated() (Operator, bool) {
	switch o {
	case OpCN, OpNA, OpNS, OpNP, OpByteCN, OpByteNA, OpByteNS:
		// CN stands behind CO, NA behind CA, and so on
		return o - 1, true
	}
	return o, false
}

// Operate is a <op> b, a of type ta and b of type tb. The string and byte operators set sy-fdpos, whatever their
// result; O, Z and M leave it. The error is a *RuntimeError: an operand of a kind the operator does not work on (a
// syntax error with static types).
func Operate(sy *Sy, op Operator, ta Type, a any, tb Type, b any) (bool, error) {
	base, not := op.negated()
	switch {
	case base <= OpNP:
		if !isText(ta.Kind) || !isText(tb.Kind) {
			return false, &RuntimeError{Name: "UC_OBJECTS_NOT_CHARLIKE",
				Text: fmt.Sprintf("an operand of %s is not character-like", op)}
		}
	case base <= OpByteNS:
		if !isByteLike(ta.Kind) || !isByteLike(tb.Kind) {
			return false, notByteLike(op)
		}
	default:
		if !isByteLike(ta.Kind) {
			return false, notByteLike(op)
		}
		if !isByteLike(tb.Kind) {
			return false, &RuntimeError{Name: "BITS_WRONG_TYPE",
				Text: fmt.Sprintf("the bit pattern of %s is not byte-like", op)}
		}
		return bitPattern(op, a.(string), b.(string)), nil
	}
	x, y := a.(string), b.(string)
	var holds bool
	var fdpos int
	switch base {
	case OpCO:
		fdpos = firstUnit(x, y, 2, false)
		holds = fdpos == textLen(x)
	case OpCA:
		fdpos = firstUnit(x, y, 2, true)
		holds = fdpos < textLen(x)
	case OpCS:
		if tb.Kind != KindString {
			y = textTrimRight(y, " ")
		}
		x, y = mapUnits(x, upperUnit), mapUnits(y, upperUnit)
		fdpos, holds = find(x, y, 2)
	case OpCP:
		fdpos, holds = matchPattern(ta.Kind != KindString, x, tb.Kind != KindString, y)
	case OpByteCO:
		fdpos = firstUnit(x, y, 1, false)
		holds = fdpos == len(x)
	case OpByteCA:
		fdpos = firstUnit(x, y, 1, true)
		holds = fdpos < len(x)
	case OpByteCS:
		fdpos, holds = find(x, y, 1)
	default:
		panic("abap: no operator " + op.String())
	}
	sy.Fdpos = int32(fdpos)
	return holds != not, nil
}

// MustOperate is Operate for generated code: a runtime error panics, and ends the program.
func MustOperate(sy *Sy, op Operator, ta Type, a any, tb Type, b any) bool {
	holds, err := Operate(sy, op, ta, a, tb, b)
	if err != nil {
		panic(err)
	}
	return holds
}

func isByteLike(k Kind) bool { return k == KindX || k == KindXString }

func notByteLike(op Operator) error {
	return &RuntimeError{Name: "OBJECTS_NOT_BYTELIKE", Text: fmt.Sprintf("an operand of %s is not byte-like", op)}
}

// firstUnit is the offset of the first unit of x, a code unit (width 2) or a byte (width 1), that occurs in set
// (occurs) or does not occur in it, else the number of units of x.
func firstUnit(x, set string, width int, occurs bool) int {
	// the units below 256 as a bit set; the others are searched
	var low [4]uint64
	var others map[string]bool
	for i := 0; i+width <= len(set); i += width {
		if u := set[i : i+width]; width == 1 || u[0] == 0 {
			c := u[width-1]
			low[c>>6] |= 1 << (c & 63)
		} else {
			if others == nil {
				others = map[string]bool{}
			}
			others[u] = true
		}
	}
	for i := 0; i+width <= len(x); i += width {
		u := x[i : i+width]
		var in bool
		if width == 1 || u[0] == 0 {
			c := u[width-1]
			in = low[c>>6]&(1<<(c&63)) != 0
		} else {
			in = others[u]
		}
		if in == occurs {
			return i / width
		}
	}
	return len(x) / width
}

// find is the offset, in units of width bytes, of the first occurrence of sub in x, and whether there is one;
// without one the offset is the number of units of x. An empty sub occurs at offset 0.
func find(x, sub string, width int) (int, bool) {
	for from := 0; ; {
		i := strings.Index(x[from:], sub)
		if i < 0 {
			return len(x) / width, false
		}
		i += from
		if i%width == 0 {
			return i / width, true
		}
		from = i + 1 // found across two code units
	}
}

// bitPattern is a O b, a Z b or a M b: of the bits that are 1 in the pattern b, all are 1 in a (O), all are 0 (Z),
// or at least one is 1 and one is 0 (M). The bytes are aligned on the left, those a lacks counting as 00.
func bitPattern(op Operator, a, b string) bool {
	var ones, zeros byte // not 0 once a bit of the pattern is 1 respectively 0 in a
	for i := 0; i < len(b); i++ {
		var x byte
		if i < len(a) {
			x = a[i]
		}
		ones |= x & b[i]
		zeros |= b[i] &^ x
	}
	switch op {
	case OpO:
		return zeros == 0
	case OpZ:
		return ones == 0
	}
	return ones != 0 && zeros != 0
}

// patternPart is one element of a CP pattern.
type patternPart struct {
	kind  uint8
	exact bool // a code unit behind #, which stands for itself, case counting
	unit  rune // the code unit, in upper case unless exact
}

const (
	partUnit uint8 = iota
	partAnyOne
	partAnySequence
)

// parsePattern reads a pattern, its trailing blanks already treated. It is false for a # at the very end, which
// escapes nothing.
func parsePattern(pattern string) ([]patternPart, bool) {
	parts := make([]patternPart, 0, textLen(pattern))
	for i := 0; i < textLen(pattern); i++ {
		switch u := unitAt(pattern, i); u {
		case '*':
			parts = append(parts, patternPart{kind: partAnySequence})
		case '+':
			parts = append(parts, patternPart{kind: partAnyOne})
		case '#':
			if i++; i == textLen(pattern) {
				return nil, false
			}
			parts = append(parts, patternPart{exact: true, unit: unitAt(pattern, i)})
		default:
			parts = append(parts, patternPart{unit: upperUnit(u)})
		}
	}
	return parts, true
}

// flatPattern is the pattern a c, n, d or t holds: without its trailing blanks, except one that a # precedes, and a
// single blank if it holds blanks only.
func flatPattern(field string) string {
	p := textTrimRight(field, " ")
	if p == "" {
		return unit(' ')
	}
	escapes := 0 // a # escapes the blank behind it unless another # escapes the # itself
	for escapes < textLen(p) && unitAt(p, textLen(p)-1-escapes) == '#' {
		escapes++
	}
	if escapes%2 == 1 && len(p) < len(field) {
		return field[:len(p)+2]
	}
	return p
}

// matchPattern is x CP pattern: sy-fdpos and whether x as a whole matches. A flat x (c, n, d, t) may have blanks left
// behind what the pattern matched. A pattern with a # that escapes nothing matches nothing.
func matchPattern(flatText bool, x string, flat bool, pattern string) (int, bool) {
	n := textLen(x)
	if flat {
		pattern = flatPattern(pattern)
	}
	parts, ok := parsePattern(pattern)
	if !ok {
		return n, false
	}
	stars := 0 // at the start of the pattern
	for stars < len(parts) && parts[stars].kind == partAnySequence {
		stars++
	}
	end := n                        // what the pattern has to match at least
	if flatText && len(parts) > 0 { // the empty pattern matches an empty x only
		end = textLen(textTrimRight(x, " "))
	}
	if x == "" && stars > 0 && stars < len(parts) {
		x, end = unit(' '), 1
	}
	upper := mapUnits(x, upperUnit)
	if !matchParts(parts, x, upper, 0, end) {
		return n, false
	}
	if stars == 0 || stars == len(parts) {
		return 0, true
	}
	// The whole pattern matches, so its rest matches somewhere. An offset before the first one fails at the part in
	// front of the next *, so the search does not scan the text again for each offset.
	offset := 0
	for !matchParts(parts[stars:], x, upper, offset, end) {
		offset++
	}
	return offset, true
}

// matchParts reports whether the pattern matches the text from the offset from up to end or behind it. upper is the
// text in upper case.
func matchParts(parts []patternPart, text, upper string, from, end int) bool {
	n := textLen(text)
	p, i := 0, from
	star, resume := -1, 0 // the last * passed, and where the text behind it is tried next
	for {
		if p < len(parts) && parts[p].kind == partAnySequence {
			if p == len(parts)-1 {
				return true // it takes the rest
			}
			star, resume = p, i
			p++
			continue
		}
		if p == len(parts) && i >= end {
			return true
		}
		if p < len(parts) && i < n {
			part := parts[p]
			matches := part.kind == partAnyOne
			if !matches {
				if part.exact {
					matches = unitAt(text, i) == part.unit
				} else {
					matches = unitAt(upper, i) == part.unit
				}
			}
			if matches {
				p, i = p+1, i+1
				continue
			}
		} else if p < len(parts) {
			return false // the text is used up, and a later start of the part behind the * leaves even less
		}
		if star < 0 || resume >= n {
			return false
		}
		resume++
		p, i = star+1, resume
	}
}
