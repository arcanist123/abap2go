package abap

// The invariants of the values: what holds for every type of a data object and for every value of it,
// whichever operation made the value, the one a target is left with after an exception included. The test runners
// check them after each cell; generated code does not, except the programs of the end-to-end runner (cells.go).

import (
	"fmt"
	"math"
)

// The largest lengths of c and n (characters) and of x and p (bytes), and the most decimals of a p.
const (
	maxTextLength     = 262143
	maxByteLength     = 524287
	maxPackedLength   = 16
	maxPackedDecimals = 14
)

// The two NaN an f can hold: quiet, with an empty payload, of either sign.
const (
	bitsNaN         = 0x7FF8000000000000
	bitsNegativeNaN = 0xFFF8000000000000
)

// maxUtclong is 9999-12-31T23:59:59.9999999.
const maxUtclong = Utclong((maxDayNumber + 1) * ticksPerDay)

// CheckType reports whether t is the type of a data object: a known kind with a length and decimals it can have.
func CheckType(t Type) error {
	minLength, maxLength, maxDecimals := 0, 0, 0
	switch t.Kind {
	case KindC, KindN:
		minLength, maxLength = 1, maxTextLength
	case KindD:
		minLength, maxLength = 8, 8
	case KindT:
		minLength, maxLength = 6, 6
	case KindX:
		minLength, maxLength = 1, maxByteLength
	case KindP:
		// the decimals do not depend on the length: more of them than digits leave a value below 1
		minLength, maxLength, maxDecimals = 1, maxPackedLength, maxPackedDecimals
	case KindString, KindXString, KindI, KindInt8, KindB, KindS, KindF, KindDecfloat16, KindDecfloat34, KindUtclong:
	case KindStruct:
		if t.Length != 0 || t.Decimals != 0 || t.Table != nil || t.Ref != nil {
			return fmt.Errorf("a structure with length %d and decimals %d", t.Length, t.Decimals)
		}
		return checkStructType(t)
	case KindTable:
		if t.Length != 0 || t.Decimals != 0 || t.Struct != nil || t.Ref != nil {
			return fmt.Errorf("a table with length %d and decimals %d", t.Length, t.Decimals)
		}
		return checkTableType(t)
	case KindRef:
		if t.Class != "" && t.Ref == nil {
			return nil
		}
		if t.Length != 0 || t.Decimals != 0 || t.Struct != nil || t.Table != nil || t.Ref == nil {
			return fmt.Errorf("a reference with length %d and decimals %d or without a referenced type", t.Length, t.Decimals)
		}
		if err := CheckType(*t.Ref); err != nil {
			return fmt.Errorf("REF TO: %w", err)
		}
		return nil
	default:
		return fmt.Errorf("%v is not an elementary kind", t.Kind)
	}
	if t.Length < minLength || t.Length > maxLength {
		return fmt.Errorf("%v: length %d is outside %d to %d", t.Kind, t.Length, minLength, maxLength)
	}
	if t.Decimals < 0 || t.Decimals > maxDecimals {
		return fmt.Errorf("%v: decimals %d are outside 0 to %d", t.Kind, t.Decimals, maxDecimals)
	}
	return nil
}

// CheckValue reports whether t is the type of a data object and v a value of it in its Go representation.
func CheckValue(t Type, v any) error {
	if err := CheckType(t); err != nil {
		return err
	}
	switch t.Kind {
	case KindStruct:
		return checkStruct(t, v)
	case KindTable:
		return checkTable(t, v)
	case KindRef:
		return checkRef(t, v)
	}
	ok := false
	switch t.Kind {
	case KindC, KindN, KindD, KindT:
		var s string
		if s, ok = v.(string); ok && len(s) != 2*t.Length {
			return fmt.Errorf("%v: %d bytes, not %d code units", t, len(s), t.Length)
		}
	case KindString:
		var s string
		if s, ok = v.(string); ok && len(s)%2 != 0 {
			return fmt.Errorf("%v: %d bytes, half a code unit", t, len(s))
		}
	case KindX:
		var s string
		if s, ok = v.(string); ok && len(s) != t.Length {
			return fmt.Errorf("%v: %d bytes", t, len(s))
		}
	case KindXString:
		_, ok = v.(string)
	case KindI:
		_, ok = v.(int32)
	case KindInt8:
		_, ok = v.(int64)
	case KindB:
		_, ok = v.(uint8)
	case KindS:
		_, ok = v.(int16)
	case KindP:
		var p Packed
		if p, ok = v.(Packed); ok {
			return checkPacked(t, p)
		}
	case KindF:
		var f float64
		if f, ok = v.(float64); ok && math.IsNaN(f) {
			if b := math.Float64bits(f); b != bitsNaN && b != bitsNegativeNaN {
				return fmt.Errorf("%v: NaN %016X has a payload or is signalling", t, b)
			}
		}
	case KindDecfloat16, KindDecfloat34:
		var d Decfloat
		if d, ok = v.(Decfloat); ok {
			return checkDecfloat(t, d)
		}
	case KindUtclong:
		var u Utclong
		if u, ok = v.(Utclong); ok && (u < 0 || u > maxUtclong) {
			return fmt.Errorf("%v: %d is outside 0 to %d", t, u, maxUtclong)
		}
	}
	if !ok {
		return fmt.Errorf("%v: a value of Go type %T", t, v)
	}
	return nil
}

// checkPacked: at most the digits of the length, and one zero.
func checkPacked(t Type, p Packed) error {
	v := p.big()
	if v.CmpAbs(pow10(t.pDigits())) >= 0 {
		return fmt.Errorf("%v: %v has more than %d digits", t, v, t.pDigits())
	}
	if p.neg && v.Sign() == 0 {
		return fmt.Errorf("%v: a negative zero", t)
	}
	return nil
}

// checkDecfloat: the coefficient and the exponent lie within the format. A zero keeps its sign and exponent. An
// infinity and a NaN have a zero coefficient and exponent.
func checkDecfloat(t Type, v Decfloat) error {
	f := decfloat16Format
	if t.Kind == KindDecfloat34 {
		f = decfloat34Format
	}
	if v.form != formFinite {
		if v.form > formNaN || v.hi != 0 || v.lo != 0 || v.exp != 0 {
			return fmt.Errorf("%v: an infinity or NaN with form %d, coefficient and exponent", t, v.form)
		}
		return nil
	}
	d := v.decimal()
	if d.coef.CmpAbs(pow10(f.digits)) >= 0 {
		return fmt.Errorf("%v: the coefficient %v has more than %d digits", t, d.coef, f.digits)
	}
	if d.exp < f.minExp || d.exp > f.maxExp {
		return fmt.Errorf("%v: the exponent %d is outside %d to %d", t, d.exp, f.minExp, f.maxExp)
	}
	return nil
}

// CheckDisjoint reports storage that two data objects share: a Struct array, a *Table or a Row that is reached from
// two of the values, or twice from one, other than through a reference or a field symbol.
// The values are those of the generic path.
func CheckDisjoint(values ...any) error {
	seen := map[any]bool{}
	var walk func(v any) error
	walk = func(v any) error {
		switch x := v.(type) {
		case Struct:
			if len(x) > 0 {
				if seen[&x[0]] {
					return fmt.Errorf("a structure reached twice")
				}
				seen[&x[0]] = true
			}
			for _, c := range x {
				if err := walk(c); err != nil {
					return err
				}
			}
		case *Table:
			if seen[x] {
				return fmt.Errorf("a table reached twice")
			}
			seen[x] = true
			for _, r := range x.rows {
				if seen[r] {
					return fmt.Errorf("a row reached twice")
				}
				seen[r] = true
				if err := walk(r.Value); err != nil {
					return err
				}
			}
		}
		return nil
	}
	for _, v := range values {
		if err := walk(v); err != nil {
			return err
		}
	}
	return nil
}
