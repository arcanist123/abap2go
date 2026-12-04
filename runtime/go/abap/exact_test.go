package abap

import (
	"strings"
	"testing"
)

// EXACT of a data object outside the special values of special_calculation.tsv: a move that rounds raises
// CX_SY_CONVERSION_ROUNDING, one that does not is the move.
func TestConvertExact(t *testing.T) {
	text := func(s string) any { return FromUTF8(s) }
	for _, c := range []struct {
		src  Type
		v    any
		dst  Type
		want string // the exception, or "" for the move
	}{
		{TypeString, text("2.5"), TypeI, CxConversionRounding},
		{TypeString, text("2.0"), TypeI, ""},
		{TypeF, 2.5, TypeInt8, CxConversionInexactFltp},
		{TypeP(8, 2), PackedFromInt64(150), TypeInt8, ""},
		{TypeT, FromUTF8("120000"), TypeI, ""},
		{TypeF, 3.0, TypeInt8, ""},
		{TypeI, int32(7), TypeP(8, 2), ""},
		{TypeDecfloat34, mustParse(t, TypeDecfloat34, "1.005"), TypeP(8, 2), CxConversionRounding},
		{TypeDecfloat34, mustParse(t, TypeDecfloat34, "1.50"), TypeP(8, 2), ""},
		{TypeI, int32(5), TypeI, ""},
	} {
		r, err := ConvertExact(c.src, c.v, c.dst)
		if got := errorClass(err); got != c.want {
			t.Errorf("EXACT %v( %v ) raises %q, want %q", c.dst, c.v, got, c.want)
		} else if err == nil {
			if want, _ := Convert(c.src, c.v, c.dst); want != r {
				t.Errorf("EXACT %v( %v ) = %v, the move gives %v", c.dst, c.v, r, want)
			}
		}
	}
}

func mustParse(t *testing.T, typ Type, s string) any {
	r, err := Convert(TypeString, FromUTF8(s), typ)
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func errorClass(err error) string {
	if e, ok := err.(*Exception); ok {
		return e.Class
	}
	if err != nil {
		return err.Error()
	}
	return ""
}

// The cells of EXACT, from testdata/exact_*.tsv (exact_conversion.tsv's header explains the format): the cells of the
// conversion table under EXACT, more values, and what the target holds after the exception.
func TestExactTables(t *testing.T) {
	for _, name := range []string{"exact_conversion.tsv", "exact_extra.tsv", "exact_target.tsv"} {
		t.Run(name, func(t *testing.T) { runTable(t, name, 4, 1, exactCell) })
	}
	t.Run("exact_syntax.tsv", func(t *testing.T) {
		runTable(t, "exact_syntax.tsv", 3, 1, func(*testing.T, []string, string) string {
			panic(notRun("the syntax check of statically typed operands"))
		})
	})
}

func exactCell(t *testing.T, cols []string, _ string) string {
	dstName, start, withStart := strings.Cut(strings.TrimSuffix(cols[2], "]"), "[")
	src, dst := parseTypeName(t, cols[0]), parseTypeName(t, dstName)
	var before any
	if withStart {
		var err error
		if before, err = Convert(TypeString, FromUTF8(start), dst); err != nil {
			t.Fatalf("start value %q of %s: %v", start, dstName, err)
		}
	}
	value := unbracket(cols[1])
	var v any
	if hex, ok := strings.CutPrefix(value, "@x"); ok {
		v = packedFromBCD(t, src, hex)
	} else {
		var err error
		if v, err = sourceValue(src, value); err != nil {
			return "SET:" + describe(err)
		}
	}
	checkValue(t, src, v)
	r, err := attempt(func() (any, error) { return ConvertExact(src, v, dst) })
	if err != nil {
		if withStart {
			return describe(err) + "," + Notation(dst, before)
		}
		return describe(err)
	}
	checkValue(t, dst, r)
	return Notation(dst, r)
}

// packedFromBCD is the value of a p field holding the bytes given in hex. Bytes that are no valid packed number, or a
// negative zero, can only be written into a p by casting or overlaying bytes, which is outside the milestone
// (docs/spec/storage.md): those cells are not run.
func packedFromBCD(t *testing.T, typ Type, hex string) any {
	if typ.Kind != KindP || len(hex) != 2*typ.Length {
		t.Fatalf("bytes %s for %v", hex, typ)
	}
	digits, sign := hex[:len(hex)-1], hex[len(hex)-1]
	if strings.Trim(digits, "0") == "" && (sign == 'B' || sign == 'D') {
		panic(notRun("a p field holding a negative zero, outside the milestone"))
	}
	if strings.Trim(digits, "0123456789") != "" || !strings.ContainsRune("ABCDEF", rune(sign)) {
		panic(notRun("a p field with invalid contents, outside the milestone"))
	}
	text := strings.TrimLeft(digits, "0")
	if text == "" {
		text = "0"
	}
	if typ.Decimals > 0 {
		text = strings.Repeat("0", max(0, typ.Decimals+1-len(text))) + text
		text = text[:len(text)-typ.Decimals] + "." + text[len(text)-typ.Decimals:]
	}
	if sign == 'B' || sign == 'D' {
		text = "-" + text
	}
	v, err := Convert(TypeString, FromUTF8(text), typ)
	if err != nil {
		t.Fatal(err)
	}
	return v
}
