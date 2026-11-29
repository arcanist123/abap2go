package abap

import (
	"strings"
	"testing"
)

// Thousands separators fill a decimal floating point number up to the longest text, from the right.
func TestTemplateLongNumberSeparators(t *testing.T) {
	for _, c := range []struct {
		value      string
		decimals   int32
		length     int
		start, end string
	}{
		{"1E+6144", -1, 8193, "1.000.000.", ".000.000"},
		{"1E+6144", 10, 8200, "1000000000000.000.", ".000,0000000000"},
		{"1E+6144", 50, 8200, "1000000000000000", "000,"},
		{"-1E+6100", -1, 8135, "-10.000.", ".000.000"},
		{"-1E+6100", 100, 8200, "-1000000000", ""},
	} {
		v, err := Convert(TypeString, FromUTF8(c.value), TypeDecfloat34)
		if err != nil {
			t.Fatal(err)
		}
		options := []TemplateSetting{Setting(OptionNumber, NumberUser)}
		if c.decimals >= 0 {
			options = append(options, Setting(OptionDecimals, c.decimals))
		}
		r, err := Embed(templateSession(), TypeDecfloat34, v, options...)
		got := ToUTF8(r)
		if c.end == "000," { // the decimals end the text
			c.end = "," + strings.Repeat("0", 50)
		}
		if err != nil || len(got) != c.length || !strings.HasPrefix(got, c.start) || !strings.HasSuffix(got, c.end) {
			t.Errorf("%s DECIMALS %d: %v, %d characters %.40q … %q", c.value, c.decimals, err, len(got), got,
				got[max(0, len(got)-60):])
		}
	}
}
