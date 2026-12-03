package abap

import "testing"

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
		{TypeF, 2.5, TypeInt8, CxConversionRounding},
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
