package abap

// The conversion rules for elementary data objects: a table of source and target kinds,
// one Go function per cell on native values (decision "Static operands" in docs/aot_for_abap.md). Compiled code with
// static operands calls a cell directly, abap.To(&target).Set(abap.ConvIC(v, from, to)); Convert, for generic
// operands and the runtime's own conversions, dispatches to the same functions, so the two paths cannot drift.
//
// A cell is named Conv<source><target>. The sources come in families that share their rules, the type of the source
// telling them apart where they differ:
//   - Text: c and string, copied or read as a number, hex digits or a time stamp, depending on the target;
//   - N: copied to text targets, read as a number (c's rules) for the others;
//   - D, T: copied to text targets, their day or second count for numeric targets;
//   - Bytes: x and xstring, hex digits for text targets, an integer (the last 4 bytes, 8 for int8) for numeric
//     targets;
//   - Int: i, int8, b and s as an int64, an exact integer;
//   - P: an exact decimal; F: its 17-digit decimal form; Decfloat: decfloat16 and decfloat34, an exact decimal;
//   - Utclong: only text and utclong.
//
// The targets are the 16 elementary kinds, each with its Go type (types.go). The cells a static move cannot reach,
// utclong with anything but text and utclong, are no functions: Convert raises CX_SY_CONVERSION_NOT_SUPPORTED for
// them before it dispatches.
//
// d, t, x and xstring targets take an integer: a decimal source is rounded into the range of i first, so a
// number beyond it is an overflow there even where int8 would hold it.
//
// The target after an exception: a cell that raises an
// exception returns it as it is when the target keeps its value, and wrapped by left when the target is left with
// the value the cell returns. Target.Set and Convert unwrap it.

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// leftValue is the error of a cell that leaves its result in the target (see left).
type leftValue struct{ error }

func (l leftValue) Unwrap() error { return l.error }

// left marks err as the exception of a cell whose result the target is left with.
func left(err error) error { return leftValue{err} }

// unwrapLeft is the exception of a cell and whether the target takes the cell's result with it.
func unwrapLeft(err error) (error, bool) {
	if l, ok := err.(leftValue); ok {
		return l.error, true
	}
	return err, false
}

// Target is the target of a move in compiled code: abap.To(&v).Set(abap.ConvIC(...)) writes the result of a cell,
// or raises its exception, after writing the value the target is left with.
type Target[T any] struct{ p *T }

// To is the target p.
func To[T any](p *T) Target[T] { return Target[T]{p} }

// Set stores the result of a cell into the target, or panics with its exception.
func (t Target[T]) Set(r T, err error) {
	if err == nil {
		*t.p = r
		return
	}
	err, l := unwrapLeft(err)
	if l {
		*t.p = r
	}
	panic(err)
}

// Must is the result of a cell whose target is a temporary, such as CONV type( x ): its exception panics.
func Must[T any](r T, err error) T {
	if err != nil {
		err, _ = unwrapLeft(err)
		panic(err)
	}
	return r
}

// boxed is the result of a cell for Convert: nil with an exception that keeps the target.
func boxed[T any](r T, err error) (any, error) {
	if err == nil {
		return r, nil
	}
	err, l := unwrapLeft(err)
	if l {
		return r, err
	}
	return nil, err
}

// Convert converts v of type src into type dst. The error is an *Exception (catchable) or a *RuntimeError. On an
// exception the value is nil when the target keeps its value, and otherwise the value it is left with.
func Convert(src Type, v any, dst Type) (any, error) {
	if src.Enum != dst.Enum && !isComposite(src.Kind) && !isComposite(dst.Kind) {
		return convertEnum(src, v, dst, Convert)
	}
	if src.Kind == KindRef || dst.Kind == KindRef {
		// a reference moves only into a reference of a compatible type; any other move is a syntax error
		return v, nil
	}
	if src.Kind == KindStruct || dst.Kind == KindStruct || src.Kind == KindTable || dst.Kind == KindTable {
		return convertStruct(src, v, dst)
	}
	if (src.Kind == KindUtclong) != (dst.Kind == KindUtclong) && !isCharacterTarget(src.Kind, dst.Kind) {
		return nil, errNotSupported
	}
	switch src.Kind {
	case KindC, KindString:
		return fromText(v.(string), src, dst)
	case KindN:
		return fromN(v.(string), src, dst)
	case KindD:
		return fromD(v.(string), src, dst)
	case KindT:
		return fromT(v.(string), src, dst)
	case KindX, KindXString:
		return fromBytes(v.(string), src, dst)
	case KindI:
		return fromInteger(int64(v.(int32)), false, dst)
	case KindB:
		return fromInteger(int64(v.(uint8)), false, dst)
	case KindS:
		return fromInteger(int64(v.(int16)), false, dst)
	case KindInt8:
		return fromInteger(v.(int64), true, dst)
	case KindP:
		return fromPacked(v.(Packed).decimal(src.Decimals), dst)
	case KindF:
		return fromFloat(v.(float64), dst)
	case KindDecfloat16, KindDecfloat34:
		return fromDecfloat(v.(Decfloat).decimal(), dst)
	case KindUtclong:
		return fromUtclong(v.(Utclong), src, dst)
	}
	panic(fmt.Sprintf("abap: no conversion from %v", src))
}

// isComposite is true for the kinds that are not elementary.
func isComposite(k Kind) bool { return k == KindStruct || k == KindTable || k == KindRef }

// isCharacterTarget is true where utclong meets c or string, the only kinds it converts with.
func isCharacterTarget(a, b Kind) bool {
	return a == KindC || a == KindString || b == KindC || b == KindString
}

// convert8 is Convert with text as UTF-8 (see text.go), for the rules of the calculation and the comparison that
// read text as UTF-8.
func convert8(src Type, v any, dst Type) (any, error) {
	if isText(src.Kind) {
		v = FromUTF8(v.(string))
	}
	r, err := Convert(src, v, dst)
	if r != nil && isText(dst.Kind) {
		r = ToUTF8(r.(string))
	}
	return r, err
}

// MustConvert is Convert for generated code: an error panics.
func MustConvert[T any](src Type, v any, dst Type) T {
	r, err := Convert(src, v, dst)
	if err != nil {
		panic(err)
	}
	return r.(T)
}

// errMoveDT and errMoveTD end the program: d and t do not convert into each other.
var (
	errMoveDT = &RuntimeError{Name: "MOVE_NOT_SUPPORTED", Text: `Assigning type "D" to type "T" is not supported.`}
	errMoveTD = &RuntimeError{Name: "MOVE_NOT_SUPPORTED", Text: `Assigning type "T" to type "D" is not supported.`}
)

// --- Text: c (with its trailing blanks) and string

func fromText(v string, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvTextC(v, from, to))
	case KindN:
		return boxed(ConvTextN(v, from, to))
	case KindD:
		return boxed(ConvTextD(v, from, to))
	case KindT:
		return boxed(ConvTextT(v, from, to))
	case KindString:
		return boxed(ConvTextString(v, from, to))
	case KindX:
		return boxed(ConvTextX(v, from, to))
	case KindXString:
		return boxed(ConvTextXString(v, from, to))
	case KindI:
		return boxed(ConvTextI(v, from, to))
	case KindInt8:
		return boxed(ConvTextInt8(v, from, to))
	case KindB:
		return boxed(ConvTextB(v, from, to))
	case KindS:
		return boxed(ConvTextS(v, from, to))
	case KindP:
		return boxed(ConvTextP(v, from, to))
	case KindF:
		return boxed(ConvTextF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvTextDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvTextDecfloat34(v, from, to))
	case KindUtclong:
		return boxed(ConvTextUtclong(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func ConvTextC(v string, _, to Type) (string, error) { return textLeft(v, to.Length, ' '), nil }

func ConvTextN(v string, _, to Type) (string, error) {
	return textRight(textDigits(v), to.Length, '0'), nil
}

func ConvTextD(v string, from, _ Type) (string, error) {
	if from.Kind == KindString && v == "" {
		return repeatText('0', 8), nil
	}
	return textLeft(v, 8, ' '), nil
}

func ConvTextT(v string, _, _ Type) (string, error) { return textLeft(v, 6, '0'), nil }

func ConvTextString(v string, from, _ Type) (string, error) {
	if from.Kind == KindC {
		return textTrimRight(v, " "), nil
	}
	return v, nil
}

func ConvTextX(v string, _, to Type) (string, error) {
	return fitBytesLeft(hexPrefix(ToUTF8(v)), to.Length), nil
}

func ConvTextXString(v string, _, _ Type) (string, error) { return hexPrefix(ToUTF8(v)), nil }

// An integer or p target: a text that is not a number leaves the initial value, one that does not fit leaves its
// sign (1 or -1, b 255 for -1; p the initial value).

func ConvTextI(v string, _, _ Type) (int32, error)    { return textInteger(v, fitsI, decimalI) }
func ConvTextInt8(v string, _, _ Type) (int64, error) { return textInteger(v, fitsInt8, decimalInt8) }
func ConvTextB(v string, _, _ Type) (uint8, error)    { return textInteger(v, fitsB, decimalB) }
func ConvTextS(v string, _, _ Type) (int16, error)    { return textInteger(v, fitsS, decimalS) }

func ConvTextP(v string, _, to Type) (Packed, error) {
	d, ok := parseNumber(ToUTF8(v), false)
	if !ok {
		return Packed{}, left(errNoNumber)
	}
	if r, ok := decimalP(d, to); ok {
		return r, nil
	}
	return Packed{}, left(errOverflow)
}

func textInteger[T int32 | int64 | uint8 | int16](v string, fits func(int64) (T, bool),
	fromDecimal func(decimal) (T, bool)) (T, error) {
	s := ToUTF8(v)
	if n, ok := smallInteger(s); ok {
		if r, ok := fits(n); ok {
			return r, nil
		}
	}
	d, ok := parseNumber(s, false)
	if !ok {
		return 0, left(errNoNumber)
	}
	if r, ok := fromDecimal(d); ok {
		return r, nil
	}
	one := T(1)
	if d.neg {
		return 0 - one, left(errOverflow)
	}
	return one, left(errOverflow)
}

// ConvTextF: also the value read so far is left after an exception (parseFloat).
func ConvTextF(v string, _, _ Type) (float64, error) {
	r, err := parseFloat(ToUTF8(v))
	if err != nil {
		return r, left(err)
	}
	return r, nil
}

func ConvTextDecfloat16(v string, _, _ Type) (Decfloat, error) {
	return textDecfloat(v, decfloat16Format)
}

func ConvTextDecfloat34(v string, _, _ Type) (Decfloat, error) {
	return textDecfloat(v, decfloat34Format)
}

func textDecfloat(v string, f decfloatFormat) (Decfloat, error) {
	d, ok := parseNumber(ToUTF8(v), true)
	if !ok {
		return Decfloat{}, errNoNumber
	}
	if r, ok := f.toDecfloat(d); ok {
		return r, nil
	}
	return Decfloat{}, errOverflow
}

func ConvTextUtclong(v string, _, _ Type) (Utclong, error) { return parseUtclong(ToUTF8(v)) }

// --- N: copied to text targets (zeros in front for n, zeros behind for t), read as a number otherwise; unlike a
// text, n keeps an integer or p target when it is not a number or does not fit

func fromN(v string, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvNC(v, from, to))
	case KindN:
		return boxed(ConvNN(v, from, to))
	case KindD:
		return boxed(ConvND(v, from, to))
	case KindT:
		return boxed(ConvNT(v, from, to))
	case KindString:
		return boxed(ConvNString(v, from, to))
	case KindX:
		return boxed(ConvNX(v, from, to))
	case KindXString:
		return boxed(ConvNXString(v, from, to))
	case KindI:
		return boxed(ConvNI(v, from, to))
	case KindInt8:
		return boxed(ConvNInt8(v, from, to))
	case KindB:
		return boxed(ConvNB(v, from, to))
	case KindS:
		return boxed(ConvNS(v, from, to))
	case KindP:
		return boxed(ConvNP(v, from, to))
	case KindF:
		return boxed(ConvNF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvNDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvNDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func ConvNC(v string, _, to Type) (string, error)     { return textLeft(v, to.Length, ' '), nil }
func ConvNN(v string, _, to Type) (string, error)     { return textRight(v, to.Length, '0'), nil }
func ConvND(v string, _, _ Type) (string, error)      { return textLeft(v, 8, ' '), nil }
func ConvNT(v string, _, _ Type) (string, error)      { return textLeft(v, 6, '0'), nil }
func ConvNString(v string, _, _ Type) (string, error) { return textTrimRight(v, " "), nil }
func ConvNF(v string, from, to Type) (float64, error) { return ConvTextF(v, TypeString, to) }

func ConvNDecfloat16(v string, _, _ Type) (Decfloat, error) {
	return textDecfloat(v, decfloat16Format)
}

func ConvNDecfloat34(v string, _, _ Type) (Decfloat, error) {
	return textDecfloat(v, decfloat34Format)
}

// nNumber is the number of an n source.
func nNumber(v string) (decimal, error) {
	d, ok := parseNumber(ToUTF8(v), false)
	if !ok {
		return decimal{}, errNoNumber
	}
	return d, nil
}

// nI is an n source as an i, for the targets that take one.
func nI(v string) (int64, error) {
	d, err := nNumber(v)
	if err != nil {
		return 0, err
	}
	i, ok := d.int32()
	if !ok {
		return 0, errOverflow
	}
	return int64(i), nil
}

func ConvNX(v string, _, to Type) (string, error) {
	i, err := nI(v)
	if err != nil {
		return "", err
	}
	return integerX(i, false, to), nil
}

func ConvNXString(v string, _, _ Type) (string, error) {
	i, err := nI(v)
	if err != nil {
		return "", err
	}
	return integerXString(i, false), nil
}

func ConvNI(v string, _, _ Type) (int32, error)    { return nInteger(v, decimalI) }
func ConvNInt8(v string, _, _ Type) (int64, error) { return nInteger(v, decimalInt8) }

func nInteger[T int32 | int64](v string, fromDecimal func(decimal) (T, bool)) (T, error) {
	d, err := nNumber(v)
	if err != nil {
		return 0, err
	}
	if r, ok := fromDecimal(d); ok {
		return r, nil
	}
	return 0, errOverflow
}

// ConvNB and ConvNS take the number as an i, whose lower bytes are left.
func ConvNB(v string, _, _ Type) (uint8, error) {
	i, err := nI(v)
	if err != nil {
		return 0, err
	}
	return integerB(i)
}

func ConvNS(v string, _, _ Type) (int16, error) {
	i, err := nI(v)
	if err != nil {
		return 0, err
	}
	return integerS(i)
}

func ConvNP(v string, _, to Type) (Packed, error) {
	d, err := nNumber(v)
	if err != nil {
		return Packed{}, err
	}
	if r, ok := decimalP(d, to); ok {
		return r, nil
	}
	return Packed{}, errOverflow
}

// --- D and T: copied to text targets (n gets zeros behind); numeric targets take the day number or the number of
// seconds (0 for an invalid date or time)

func fromD(v string, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvDC(v, from, to))
	case KindN:
		return boxed(ConvDN(v, from, to))
	case KindD:
		return boxed(ConvDD(v, from, to))
	case KindT:
		return boxed(ConvDT(v, from, to))
	case KindString:
		return boxed(ConvDString(v, from, to))
	case KindX:
		return boxed(ConvDX(v, from, to))
	case KindXString:
		return boxed(ConvDXString(v, from, to))
	case KindI:
		return boxed(ConvDI(v, from, to))
	case KindInt8:
		return boxed(ConvDInt8(v, from, to))
	case KindB:
		return boxed(ConvDB(v, from, to))
	case KindS:
		return boxed(ConvDS(v, from, to))
	case KindP:
		return boxed(ConvDP(v, from, to))
	case KindF:
		return boxed(ConvDF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvDDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvDDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func fromT(v string, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvTC(v, from, to))
	case KindN:
		return boxed(ConvTN(v, from, to))
	case KindD:
		return boxed(ConvTD(v, from, to))
	case KindT:
		return boxed(ConvTT(v, from, to))
	case KindString:
		return boxed(ConvTString(v, from, to))
	case KindX:
		return boxed(ConvTX(v, from, to))
	case KindXString:
		return boxed(ConvTXString(v, from, to))
	case KindI:
		return boxed(ConvTI(v, from, to))
	case KindInt8:
		return boxed(ConvTInt8(v, from, to))
	case KindB:
		return boxed(ConvTB(v, from, to))
	case KindS:
		return boxed(ConvTS(v, from, to))
	case KindP:
		return boxed(ConvTP(v, from, to))
	case KindF:
		return boxed(ConvTF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvTDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvTDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func dDays(v string) int64      { return int64(dDayNumber(ToUTF8(v))) }
func tSecondsOf(v string) int64 { return int64(tSeconds(ToUTF8(v))) }

func ConvDC(v string, _, to Type) (string, error)     { return textLeft(v, to.Length, ' '), nil }
func ConvDN(v string, _, to Type) (string, error)     { return textLeft(v, to.Length, '0'), nil }
func ConvDD(v string, _, _ Type) (string, error)      { return v, nil }
func ConvDT(v string, _, _ Type) (string, error)      { return "", errMoveDT }
func ConvDString(v string, _, _ Type) (string, error) { return textTrimRight(v, " "), nil }

func ConvDX(v string, _, to Type) (string, error)      { return integerX(dDays(v), false, to), nil }
func ConvDXString(v string, _, _ Type) (string, error) { return integerXString(dDays(v), false), nil }
func ConvDI(v string, _, _ Type) (int32, error)        { return integerI(dDays(v)) }
func ConvDInt8(v string, _, _ Type) (int64, error)     { return dDays(v), nil }
func ConvDB(v string, _, _ Type) (uint8, error)        { return integerB(dDays(v)) }
func ConvDS(v string, _, _ Type) (int16, error)        { return integerS(dDays(v)) }
func ConvDP(v string, _, to Type) (Packed, error)      { return integerP(dDays(v), to) }
func ConvDF(v string, _, _ Type) (float64, error)      { return float64(dDays(v)), nil }

func ConvDDecfloat16(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(dDays(v), decfloat16Format)
}

func ConvDDecfloat34(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(dDays(v), decfloat34Format)
}

func ConvTC(v string, _, to Type) (string, error)     { return textLeft(v, to.Length, ' '), nil }
func ConvTN(v string, _, to Type) (string, error)     { return textLeft(v, to.Length, '0'), nil }
func ConvTD(v string, _, _ Type) (string, error)      { return "", errMoveTD }
func ConvTT(v string, _, _ Type) (string, error)      { return v, nil }
func ConvTString(v string, _, _ Type) (string, error) { return textTrimRight(v, " "), nil }

func ConvTX(v string, _, to Type) (string, error) { return integerX(tSecondsOf(v), false, to), nil }
func ConvTXString(v string, _, _ Type) (string, error) {
	return integerXString(tSecondsOf(v), false), nil
}
func ConvTI(v string, _, _ Type) (int32, error)    { return integerI(tSecondsOf(v)) }
func ConvTInt8(v string, _, _ Type) (int64, error) { return tSecondsOf(v), nil }
func ConvTB(v string, _, _ Type) (uint8, error)    { return integerB(tSecondsOf(v)) }
func ConvTS(v string, _, _ Type) (int16, error)    { return integerS(tSecondsOf(v)) }
func ConvTP(v string, _, to Type) (Packed, error)  { return integerP(tSecondsOf(v), to) }
func ConvTF(v string, _, _ Type) (float64, error)  { return float64(tSecondsOf(v)), nil }

func ConvTDecfloat16(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(tSecondsOf(v), decfloat16Format)
}

func ConvTDecfloat34(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(tSecondsOf(v), decfloat34Format)
}

// --- Bytes: x and xstring. Text targets get the hex digits; int8 takes the last 8 bytes, other numeric targets
// the last 4 bytes as a signed i (shorter values are filled with zero bytes in front).

func fromBytes(v string, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvBytesC(v, from, to))
	case KindN:
		return boxed(ConvBytesN(v, from, to))
	case KindD:
		return boxed(ConvBytesD(v, from, to))
	case KindT:
		return boxed(ConvBytesT(v, from, to))
	case KindString:
		return boxed(ConvBytesString(v, from, to))
	case KindX:
		return boxed(ConvBytesX(v, from, to))
	case KindXString:
		return boxed(ConvBytesXString(v, from, to))
	case KindI:
		return boxed(ConvBytesI(v, from, to))
	case KindInt8:
		return boxed(ConvBytesInt8(v, from, to))
	case KindB:
		return boxed(ConvBytesB(v, from, to))
	case KindS:
		return boxed(ConvBytesS(v, from, to))
	case KindP:
		return boxed(ConvBytesP(v, from, to))
	case KindF:
		return boxed(ConvBytesF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvBytesDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvBytesDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

// hexText is the bytes b as upper case hex digits, ABAP text.
func hexText(b string) string { return FromUTF8(strings.ToUpper(fmt.Sprintf("%x", b))) }

// bytesI is the last 4 bytes of b as a signed i.
func bytesI(b string) int64 {
	var u uint32
	for _, c := range []byte(fitBytesRight(b, 4)) {
		u = u<<8 | uint32(c)
	}
	return int64(int32(u))
}

func ConvBytesC(v string, _, to Type) (string, error) {
	return textLeft(hexText(v), to.Length, ' '), nil
}
func ConvBytesString(v string, _, _ Type) (string, error)  { return hexText(v), nil }
func ConvBytesX(v string, _, to Type) (string, error)      { return fitBytesLeft(v, to.Length), nil }
func ConvBytesXString(v string, _, _ Type) (string, error) { return v, nil }

func ConvBytesInt8(v string, _, _ Type) (int64, error) {
	var u uint64
	for _, c := range []byte(fitBytesRight(v, 8)) {
		u = u<<8 | uint64(c)
	}
	return int64(u), nil
}

func ConvBytesN(v string, _, to Type) (string, error) { return integerN(bytesI(v), to), nil }
func ConvBytesD(v string, _, _ Type) (string, error)  { return integerD(bytesI(v)), nil }
func ConvBytesT(v string, _, _ Type) (string, error)  { return integerT(bytesI(v)), nil }
func ConvBytesI(v string, _, _ Type) (int32, error)   { return integerI(bytesI(v)) }
func ConvBytesB(v string, _, _ Type) (uint8, error)   { return integerB(bytesI(v)) }
func ConvBytesS(v string, _, _ Type) (int16, error)   { return integerS(bytesI(v)) }
func ConvBytesP(v string, _, to Type) (Packed, error) { return integerP(bytesI(v), to) }
func ConvBytesF(v string, _, _ Type) (float64, error) { return float64(bytesI(v)), nil }
func ConvBytesDecfloat16(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(bytesI(v), decfloat16Format)
}
func ConvBytesDecfloat34(v string, _, _ Type) (Decfloat, error) {
	return integerDecfloat(bytesI(v), decfloat34Format)
}

// --- Int: i, b, s and int8 as an int64; also the integer that d, t, x and decimal sources pass to the targets d,
// t, x and xstring. from tells int8 (its 8 bytes for x and xstring) from the others.

// fromInteger is the cell of an integer source, wide for int8.
func fromInteger(v int64, wide bool, to Type) (any, error) {
	from := TypeI
	if wide {
		from = TypeInt8
	}
	switch to.Kind {
	case KindC:
		return boxed(ConvIntC(v, from, to))
	case KindN:
		return boxed(ConvIntN(v, from, to))
	case KindD:
		return boxed(ConvIntD(v, from, to))
	case KindT:
		return boxed(ConvIntT(v, from, to))
	case KindString:
		return boxed(ConvIntString(v, from, to))
	case KindX:
		return boxed(ConvIntX(v, from, to))
	case KindXString:
		return boxed(ConvIntXString(v, from, to))
	case KindI:
		return boxed(ConvIntI(v, from, to))
	case KindInt8:
		return boxed(ConvIntInt8(v, from, to))
	case KindB:
		return boxed(ConvIntB(v, from, to))
	case KindS:
		return boxed(ConvIntS(v, from, to))
	case KindP:
		return boxed(ConvIntP(v, from, to))
	case KindF:
		return boxed(ConvIntF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvIntDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvIntDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func ConvIntC(v int64, _, to Type) (string, error) { return integerC(v, to.Length), nil }

func ConvIntString(v int64, _, _ Type) (string, error) { return integerString(v), nil }

func ConvIntN(v int64, _, to Type) (string, error) { return integerN(v, to), nil }
func ConvIntD(v int64, _, _ Type) (string, error)  { return integerD(v), nil }
func ConvIntT(v int64, _, _ Type) (string, error)  { return integerT(v), nil }

func ConvIntX(v int64, from, to Type) (string, error) {
	return integerX(v, from.Kind == KindInt8, to), nil
}

func ConvIntXString(v int64, from, _ Type) (string, error) {
	return integerXString(v, from.Kind == KindInt8), nil
}

func ConvIntI(v int64, _, _ Type) (int32, error)    { return integerI(v) }
func ConvIntInt8(v int64, _, _ Type) (int64, error) { return v, nil }
func ConvIntB(v int64, _, _ Type) (uint8, error)    { return integerB(v) }
func ConvIntS(v int64, _, _ Type) (int16, error)    { return integerS(v) }
func ConvIntP(v int64, _, to Type) (Packed, error)  { return integerP(v, to) }
func ConvIntF(v int64, _, _ Type) (float64, error)  { return float64(v), nil }

func ConvIntDecfloat16(v int64, _, _ Type) (Decfloat, error) {
	return integerDecfloat(v, decfloat16Format)
}

func ConvIntDecfloat34(v int64, _, _ Type) (Decfloat, error) {
	return integerDecfloat(v, decfloat34Format)
}

// integerN is the absolute value of v in n LENGTH to.Length: zeros in front, cut on the left.
func integerN(v int64, to Type) string {
	var buf [20]byte
	digits := integerDigits(&buf, v)
	n := to.Length
	b := make([]byte, 2*n)
	k := min(len(digits), n)
	for i := 0; i < n-k; i++ {
		b[2*i+1] = '0'
	}
	for i, c := range digits[len(digits)-k:] {
		b[2*(n-k+i)+1] = c
	}
	return string(b)
}

// integerD is the date of day number v; an int8 counts with its lower four bytes as an i.
func integerD(v int64) string { return FromUTF8(dFromDayNumber(int64(int32(v)))) }

// integerT is the time of v seconds, modulo one day.
func integerT(v int64) string { return FromUTF8(tFromSeconds(v)) }

// integerX is the two's complement of v, 4 bytes (8 if wide), right-aligned in x LENGTH to.Length.
func integerX(v int64, wide bool, to Type) string {
	return fitBytesRight(integerBytes(v, wide), to.Length)
}

// integerXString is the two's complement of v without leading zero bytes, at least one byte.
func integerXString(v int64, wide bool) string {
	b := strings.TrimLeft(integerBytes(v, wide), "\x00")
	if b == "" {
		b = "\x00"
	}
	return b
}

// integerBytes is the two's complement of v, big-endian, in 4 bytes (8 if wide).
func integerBytes(v int64, wide bool) string {
	if !wide {
		u := uint32(int32(v))
		return string([]byte{byte(u >> 24), byte(u >> 16), byte(u >> 8), byte(u)})
	}
	u := uint64(v)
	b := make([]byte, 8)
	for i := 7; i >= 0; i-- {
		b[i] = byte(u)
		u >>= 8
	}
	return string(b)
}

// integerI, integerB and integerS: beyond the range of the target, its lower bytes are left.
func integerI(v int64) (int32, error) {
	if v != int64(int32(v)) {
		return int32(v), left(errOverflow)
	}
	return int32(v), nil
}

func integerB(v int64) (uint8, error) {
	if v < 0 || v > 255 {
		return uint8(v), left(errOverflow)
	}
	return uint8(v), nil
}

func integerS(v int64) (int16, error) {
	if v != int64(int16(v)) {
		return int16(v), left(errOverflow)
	}
	return int16(v), nil
}

func integerP(v int64, to Type) (Packed, error) {
	if r, ok := decimalP(decimalFromInt64(v), to); ok {
		return r, nil
	}
	return Packed{}, errOverflow
}

func integerDecfloat(v int64, f decfloatFormat) (Decfloat, error) {
	if r, ok := f.toDecfloat(decimalFromInt64(v)); ok {
		return r, nil
	}
	return Decfloat{}, errOverflow
}

// fitsI, fitsInt8, fitsB and fitsS are v as a value of the integer target, false when it is out of its range.
func fitsI(v int64) (int32, bool)    { return int32(v), v == int64(int32(v)) }
func fitsInt8(v int64) (int64, bool) { return v, true }
func fitsB(v int64) (uint8, bool)    { return uint8(v), v >= 0 && v <= 255 }
func fitsS(v int64) (int16, bool)    { return int16(v), v == int64(int16(v)) }

// --- an exact decimal into a numeric target, rounded half away from zero

func decimalI(d decimal) (int32, bool)    { return d.int32() }
func decimalInt8(d decimal) (int64, bool) { return d.int64() }

func decimalB(d decimal) (uint8, bool) {
	if v := d.integer(); v.Sign() >= 0 && v.Cmp(bigOf(255)) <= 0 {
		return uint8(v.Int64()), true
	}
	return 0, false
}

func decimalS(d decimal) (int16, bool) {
	if v := d.integer(); v.Cmp(bigOf(-32768)) >= 0 && v.Cmp(bigOf(32767)) <= 0 {
		return int16(v.Int64()), true
	}
	return 0, false
}

func decimalP(d decimal, to Type) (Packed, bool) {
	r := d.roundAway(-to.Decimals)
	if len(r.digits()) <= to.pDigits() || r.isZero() {
		return packedFromBig(r.signed()), true
	}
	return Packed{}, false
}

// decimalF is d as the nearest f; beyond the range of f +Inf or -Inf is left.
func decimalF(d decimal) (float64, error) {
	f, err := strconv.ParseFloat(d.plainOrScientific(), 64)
	if math.IsInf(f, 0) {
		return f, left(errOverflow)
	}
	if err != nil && !strings.Contains(err.Error(), "range") {
		return 0, errOverflow
	}
	return f, nil
}

// decimalN is the absolute value of d, rounded, in n LENGTH to.Length; more digits than fit are an overflow if
// overflow is set (decfloat sources), and cut on the left otherwise.
func decimalN(d decimal, to Type, overflow bool) (string, error) {
	digits := d.roundAway(0).digits()
	if overflow && len(digits) > to.Length {
		return "", errOverflow
	}
	return FromUTF8(fitRight(digits, to.Length, "0")), nil
}

// decimalInteger is d rounded to an i, for the targets d, t, x and xstring.
func decimalInteger(d decimal) (int64, error) {
	v, ok := d.int32()
	if !ok {
		return 0, errOverflow
	}
	return int64(v), nil
}

// --- P: an exact decimal. Text targets get the digits with the point and the sign character. The cells of a p
// result of a calculation, which has more digits than any p field, are those of a p data object (pResult).

func ConvPC(v Packed, from, to Type) (string, error) { return decimalPC(v.decimal(from.Decimals), to) }
func ConvPN(v Packed, from, to Type) (string, error) { return decimalPN(v.decimal(from.Decimals), to) }
func ConvPD(v Packed, from, to Type) (string, error) { return decimalPD(v.decimal(from.Decimals), to) }
func ConvPT(v Packed, from, to Type) (string, error) { return decimalPT(v.decimal(from.Decimals), to) }
func ConvPString(v Packed, from, to Type) (string, error) {
	return decimalPString(v.decimal(from.Decimals), to)
}
func ConvPX(v Packed, from, to Type) (string, error) { return decimalPX(v.decimal(from.Decimals), to) }
func ConvPXString(v Packed, from, to Type) (string, error) {
	return decimalPXString(v.decimal(from.Decimals), to)
}
func ConvPI(v Packed, from, to Type) (int32, error) { return decimalPI(v.decimal(from.Decimals), to) }
func ConvPInt8(v Packed, from, to Type) (int64, error) {
	return decimalPInt8(v.decimal(from.Decimals), to)
}
func ConvPB(v Packed, from, to Type) (uint8, error)   { return decimalPB(v.decimal(from.Decimals), to) }
func ConvPS(v Packed, from, to Type) (int16, error)   { return decimalPS(v.decimal(from.Decimals), to) }
func ConvPP(v Packed, from, to Type) (Packed, error)  { return decimalPP(v.decimal(from.Decimals), to) }
func ConvPF(v Packed, from, to Type) (float64, error) { return decimalPF(v.decimal(from.Decimals), to) }
func ConvPDecfloat16(v Packed, from, to Type) (Decfloat, error) {
	return decimalPDecfloat(v.decimal(from.Decimals), decfloat16Format)
}
func ConvPDecfloat34(v Packed, from, to Type) (Decfloat, error) {
	return decimalPDecfloat(v.decimal(from.Decimals), decfloat34Format)
}

// fromPacked is the cell of a p source holding d.
func fromPacked(d decimal, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(decimalPC(d, to))
	case KindN:
		return boxed(decimalPN(d, to))
	case KindD:
		return boxed(decimalPD(d, to))
	case KindT:
		return boxed(decimalPT(d, to))
	case KindString:
		return boxed(decimalPString(d, to))
	case KindX:
		return boxed(decimalPX(d, to))
	case KindXString:
		return boxed(decimalPXString(d, to))
	case KindI:
		return boxed(decimalPI(d, to))
	case KindInt8:
		return boxed(decimalPInt8(d, to))
	case KindB:
		return boxed(decimalPB(d, to))
	case KindS:
		return boxed(decimalPS(d, to))
	case KindP:
		return boxed(decimalPP(d, to))
	case KindF:
		return boxed(decimalPF(d, to))
	case KindDecfloat16:
		return boxed(decimalPDecfloat(d, decfloat16Format))
	case KindDecfloat34:
		return boxed(decimalPDecfloat(d, decfloat34Format))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func decimalPC(d decimal, to Type) (string, error)     { return FromUTF8(numberToC(d, to.Length)), nil }
func decimalPString(d decimal, _ Type) (string, error) { return FromUTF8(numberToString(d)), nil }
func decimalPN(d decimal, to Type) (string, error)     { return decimalN(d, to, false) }

func decimalPD(d decimal, _ Type) (string, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return "", err
	}
	return integerD(v), nil
}

func decimalPT(d decimal, _ Type) (string, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return "", err
	}
	return integerT(v), nil
}

func decimalPX(d decimal, to Type) (string, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return "", err
	}
	return integerX(v, false, to), nil
}

func decimalPXString(d decimal, _ Type) (string, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return "", err
	}
	return integerXString(v, false), nil
}

func decimalPI(d decimal, _ Type) (int32, error) {
	if v, ok := d.int32(); ok {
		return v, nil
	}
	return 0, errOverflow
}

func decimalPInt8(d decimal, _ Type) (int64, error) {
	if v, ok := d.int64(); ok {
		return v, nil
	}
	return 0, errOverflow
}

// decimalPB and decimalPS round to an i, whose lower bytes are left; beyond i the target is kept.
func decimalPB(d decimal, _ Type) (uint8, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return 0, err
	}
	return integerB(v)
}

func decimalPS(d decimal, _ Type) (int16, error) {
	v, err := decimalInteger(d)
	if err != nil {
		return 0, err
	}
	return integerS(v)
}

func decimalPP(d decimal, to Type) (Packed, error) {
	if r, ok := decimalP(d, to); ok {
		return r, nil
	}
	return Packed{}, errOverflow
}

func decimalPF(d decimal, _ Type) (float64, error) { return decimalF(d) }

func decimalPDecfloat(d decimal, f decfloatFormat) (Decfloat, error) {
	if r, ok := f.toDecfloat(d); ok {
		return r, nil
	}
	return Decfloat{}, errOverflow
}

// --- F: text targets get scientific notation; decfloat targets the 17 (decfloat16: 16) digit decimal form without
// trailing zeros; other numeric targets round the 17-digit form. +Inf, -Inf and NaN
// go into a decimal floating point target as they are; anything else overflows, as no special value
// is within its range, b and s being left 0.

// fromFloat is the cell of an f source.
func fromFloat(v float64, to Type) (any, error) {
	from := TypeF
	switch to.Kind {
	case KindC:
		return boxed(ConvFC(v, from, to))
	case KindN:
		return boxed(ConvFN(v, from, to))
	case KindD:
		return boxed(ConvFD(v, from, to))
	case KindT:
		return boxed(ConvFT(v, from, to))
	case KindString:
		return boxed(ConvFString(v, from, to))
	case KindX:
		return boxed(ConvFX(v, from, to))
	case KindXString:
		return boxed(ConvFXString(v, from, to))
	case KindI:
		return boxed(ConvFI(v, from, to))
	case KindInt8:
		return boxed(ConvFInt8(v, from, to))
	case KindB:
		return boxed(ConvFB(v, from, to))
	case KindS:
		return boxed(ConvFS(v, from, to))
	case KindP:
		return boxed(ConvFP(v, from, to))
	case KindF:
		return boxed(ConvFF(v, from, to))
	case KindDecfloat16:
		return boxed(ConvFDecfloat16(v, from, to))
	case KindDecfloat34:
		return boxed(ConvFDecfloat34(v, from, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

func ConvFC(v float64, _, to Type) (string, error) {
	if isSpecialFloat(v) {
		return "", errOverflow
	}
	return FromUTF8(floatToC(v, to.Length)), nil
}

func ConvFString(v float64, _, _ Type) (string, error) {
	if isSpecialFloat(v) {
		return "", errOverflow
	}
	return FromUTF8(floatToString(v)), nil
}

func ConvFF(v float64, _, _ Type) (float64, error) { return v, nil }

func ConvFDecfloat16(v float64, _, _ Type) (Decfloat, error) {
	return floatDecfloat(v, 16, decfloat16Format)
}
func ConvFDecfloat34(v float64, _, _ Type) (Decfloat, error) {
	return floatDecfloat(v, 17, decfloat34Format)
}

func floatDecfloat(v float64, sig int, f decfloatFormat) (Decfloat, error) {
	if math.IsNaN(v) {
		return decfloatFromDecimal(specialDecimal(formNaN, math.Signbit(v))), nil
	}
	if math.IsInf(v, 0) {
		return decfloatFromDecimal(specialDecimal(formInf, v < 0)), nil
	}
	d := floatDecimal(v, sig)
	for d.coef.Sign() != 0 && d.digits()[len(d.digits())-1] == '0' {
		d.coef.Quo(d.coef, bigTen)
		d.exp++
	}
	if d.coef.Sign() == 0 {
		d = decimal{coef: d.coef}
	}
	if r, ok := f.toDecfloat(d); ok {
		return r, nil
	}
	return Decfloat{}, errOverflow
}

// ConvFInt8 checks the range on the value itself: 2^63 is an overflow although its 17-digit form fits.
func ConvFInt8(v float64, _, _ Type) (int64, error) {
	if isSpecialFloat(v) {
		return 0, errOverflow
	}
	if _, ok := exactFloat(v).int64(); !ok {
		return 0, errOverflow
	}
	return decimalPInt8(floatDecimal(v, 17), TypeInt8)
}

// floatI is f rounded to an i for b and s, whose lower bytes are left; a value beyond i becomes -2^31, which
// leaves 0.
func floatI(v float64) int64 {
	i, ok := floatDecimal(v, 17).int32()
	if !ok {
		i = math.MinInt32
	}
	return int64(i)
}

func ConvFB(v float64, _, _ Type) (uint8, error) {
	if isSpecialFloat(v) {
		return 0, left(errOverflow)
	}
	return integerB(floatI(v))
}

func ConvFS(v float64, _, _ Type) (int16, error) {
	if isSpecialFloat(v) {
		return 0, left(errOverflow)
	}
	return integerS(floatI(v))
}

// floatCell is a cell of an f source that rounds its 17-digit form as a decimal source does.
func floatCell[T any](v float64, to Type, cell func(decimal, Type) (T, error)) (T, error) {
	if isSpecialFloat(v) {
		var zero T
		return zero, errOverflow
	}
	return cell(floatDecimal(v, 17), to)
}

func ConvFN(v float64, _, to Type) (string, error)       { return floatCell(v, to, decimalPN) }
func ConvFD(v float64, _, to Type) (string, error)       { return floatCell(v, to, decimalPD) }
func ConvFT(v float64, _, to Type) (string, error)       { return floatCell(v, to, decimalPT) }
func ConvFX(v float64, _, to Type) (string, error)       { return floatCell(v, to, decimalPX) }
func ConvFXString(v float64, _, to Type) (string, error) { return floatCell(v, to, decimalPXString) }
func ConvFI(v float64, _, to Type) (int32, error)        { return floatCell(v, to, decimalPI) }
func ConvFP(v float64, _, to Type) (Packed, error)       { return floatCell(v, to, decimalPP) }

// --- Decfloat: decfloat16 and decfloat34. Text targets get the IEEE string form (c: fitted, see decfloatToC); n
// raises an overflow when the digits do not fit; f keeps a negative zero; a decfloat16 too small for the value is
// left with an infinity of its sign. An infinity or a NaN is a number for decimal floating point targets only.

func ConvDecfloatC(v Decfloat, _, to Type) (string, error)      { return decfloatC(v.decimal(), to) }
func ConvDecfloatN(v Decfloat, _, to Type) (string, error)      { return decfloatN(v.decimal(), to) }
func ConvDecfloatD(v Decfloat, _, to Type) (string, error)      { return decfloatD(v.decimal(), to) }
func ConvDecfloatT(v Decfloat, _, to Type) (string, error)      { return decfloatT(v.decimal(), to) }
func ConvDecfloatString(v Decfloat, _, to Type) (string, error) { return decfloatStr(v.decimal(), to) }
func ConvDecfloatX(v Decfloat, _, to Type) (string, error)      { return decfloatX(v.decimal(), to) }
func ConvDecfloatXString(v Decfloat, _, to Type) (string, error) {
	return decfloatXString(v.decimal(), to)
}
func ConvDecfloatI(v Decfloat, _, to Type) (int32, error)    { return decfloatI(v.decimal(), to) }
func ConvDecfloatInt8(v Decfloat, _, to Type) (int64, error) { return decfloatInt8(v.decimal(), to) }
func ConvDecfloatB(v Decfloat, _, to Type) (uint8, error)    { return decfloatB(v.decimal(), to) }
func ConvDecfloatS(v Decfloat, _, to Type) (int16, error)    { return decfloatS(v.decimal(), to) }
func ConvDecfloatP(v Decfloat, _, to Type) (Packed, error)   { return decfloatP(v.decimal(), to) }
func ConvDecfloatF(v Decfloat, _, to Type) (float64, error)  { return decfloatF(v.decimal(), to) }
func ConvDecfloatDecfloat16(v Decfloat, _, to Type) (Decfloat, error) {
	return decfloat16(v.decimal(), to)
}
func ConvDecfloatDecfloat34(v Decfloat, _, to Type) (Decfloat, error) {
	return decfloat34(v.decimal(), to)
}

// fromDecfloat is the cell of a decfloat16 or decfloat34 source holding d.
func fromDecfloat(d decimal, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(decfloatC(d, to))
	case KindN:
		return boxed(decfloatN(d, to))
	case KindD:
		return boxed(decfloatD(d, to))
	case KindT:
		return boxed(decfloatT(d, to))
	case KindString:
		return boxed(decfloatStr(d, to))
	case KindX:
		return boxed(decfloatX(d, to))
	case KindXString:
		return boxed(decfloatXString(d, to))
	case KindI:
		return boxed(decfloatI(d, to))
	case KindInt8:
		return boxed(decfloatInt8(d, to))
	case KindB:
		return boxed(decfloatB(d, to))
	case KindS:
		return boxed(decfloatS(d, to))
	case KindP:
		return boxed(decfloatP(d, to))
	case KindF:
		return boxed(decfloatF(d, to))
	case KindDecfloat16:
		return boxed(decfloat16(d, to))
	case KindDecfloat34:
		return boxed(decfloat34(d, to))
	}
	panic(fmt.Sprintf("abap: no conversion to %v", to))
}

// decfloatCell is a cell of a decfloat source into a target other than decfloat: a special value is no number.
func decfloatCell[T any](d decimal, to Type, cell func(decimal, Type) (T, error)) (T, error) {
	if d.special() {
		var zero T
		return zero, errNoNumber
	}
	return cell(d, to)
}

func decfloatC(d decimal, to Type) (string, error) {
	return decfloatCell(d, to, func(d decimal, to Type) (string, error) {
		c, err := decfloatToC(d, to.Length)
		if err != nil {
			return "", err // the target is kept
		}
		return FromUTF8(c), nil
	})
}

func decfloatStr(d decimal, to Type) (string, error) {
	return decfloatCell(d, to, func(d decimal, _ Type) (string, error) { return FromUTF8(decfloatString(d)), nil })
}

// decfloatN: the absolute value as for a c target is left after the overflow, if it fits.
func decfloatN(d decimal, to Type) (string, error) {
	return decfloatCell(d, to, func(d decimal, to Type) (string, error) {
		r, err := decimalN(d, to, true)
		if err == nil {
			return r, nil
		}
		abs := d
		abs.neg = false
		if s, err := decfloatToC(abs, to.Length); err == nil {
			return FromUTF8(s), left(errOverflow)
		}
		return "", errOverflow
	})
}

func decfloatD(d decimal, to Type) (string, error)       { return decfloatCell(d, to, decimalPD) }
func decfloatT(d decimal, to Type) (string, error)       { return decfloatCell(d, to, decimalPT) }
func decfloatX(d decimal, to Type) (string, error)       { return decfloatCell(d, to, decimalPX) }
func decfloatXString(d decimal, to Type) (string, error) { return decfloatCell(d, to, decimalPXString) }
func decfloatI(d decimal, to Type) (int32, error)        { return decfloatCell(d, to, decimalPI) }
func decfloatInt8(d decimal, to Type) (int64, error)     { return decfloatCell(d, to, decimalPInt8) }
func decfloatP(d decimal, to Type) (Packed, error)       { return decfloatCell(d, to, decimalPP) }

// decfloatB and decfloatS: unlike p, the range of the target itself, and the target is kept beyond it.
func decfloatB(d decimal, to Type) (uint8, error) {
	return decfloatCell(d, to, func(d decimal, _ Type) (uint8, error) {
		if r, ok := decimalB(d); ok {
			return r, nil
		}
		return 0, errOverflow
	})
}

func decfloatS(d decimal, to Type) (int16, error) {
	return decfloatCell(d, to, func(d decimal, _ Type) (int16, error) {
		if r, ok := decimalS(d); ok {
			return r, nil
		}
		return 0, errOverflow
	})
}

func decfloatF(d decimal, to Type) (float64, error) {
	return decfloatCell(d, to, func(d decimal, _ Type) (float64, error) {
		if d.isZero() {
			if d.neg {
				return math.Copysign(0, -1), nil
			}
			return 0, nil
		}
		return decimalF(d)
	})
}

func decfloat16(d decimal, _ Type) (Decfloat, error) {
	if d.special() {
		return decfloatFromDecimal(d), nil
	}
	if r, ok := decfloat16Format.toDecfloat(d); ok {
		return r, nil
	}
	return decfloatFromDecimal(specialDecimal(formInf, d.neg)), left(errOverflow) // the infinity is left
}

func decfloat34(d decimal, _ Type) (Decfloat, error) {
	if d.special() {
		return decfloatFromDecimal(d), nil
	}
	if r, ok := decfloat34Format.toDecfloat(d); ok {
		return r, nil
	}
	return Decfloat{}, errOverflow
}

// --- Utclong: converts only to c, string and utclong.

func fromUtclong(v Utclong, from, to Type) (any, error) {
	switch to.Kind {
	case KindC:
		return boxed(ConvUtclongC(v, from, to))
	case KindString:
		return boxed(ConvUtclongString(v, from, to))
	case KindUtclong:
		return boxed(ConvUtclongUtclong(v, from, to))
	}
	return nil, errNotSupported
}

func ConvUtclongC(v Utclong, _, to Type) (string, error) {
	return FromUTF8(fitLeft(formatUtclong(v), to.Length, " ")), nil
}

func ConvUtclongString(v Utclong, _, _ Type) (string, error)   { return FromUTF8(formatUtclong(v)), nil }
func ConvUtclongUtclong(v Utclong, _, _ Type) (Utclong, error) { return v, nil }
