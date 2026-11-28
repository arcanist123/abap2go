package abap

import (
	"errors"
	"fmt"
	"math"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of the conversion table, from testdata/conversion*.tsv (conversion.tsv's header explains the format),
// and those of the special values, from special_conversion.tsv.
func TestConversionTable(t *testing.T) {
	files, err := filepath.Glob("testdata/conversion*.tsv")
	if err != nil || len(files) == 0 {
		t.Fatalf("no test data: %v", err)
	}
	for _, file := range files {
		name := filepath.Base(file)
		t.Run(name, func(t *testing.T) { runTable(t, name, 4, 1, conversionCell) })
	}
}

func TestSpecialConversionTable(t *testing.T) {
	runTable(t, "special_conversion.tsv", 4, 1, conversionCell)
}

func conversionCell(t *testing.T, cols []string, _ string) string {
	if dst, start, ok := strings.Cut(strings.TrimSuffix(cols[2], "]"), "["); ok {
		return convertTargetCell(t, cols[0], unbracket(cols[1]), dst, start)
	}
	return convertCell(t, cols[0], unbracket(cols[1]), cols[2])
}

// sourceValue is the source of a conversion cell: a text field holds the characters given, any other type gets the
// text converted to it, and f also a special value.
func sourceValue(src Type, value string) (any, error) {
	switch {
	case strings.HasPrefix(value, "@"):
		return specialValue(src, value), nil
	case src.Kind == KindC || src.Kind == KindN || src.Kind == KindD || src.Kind == KindT:
		return textLeft(FromUTF8(value), src.textLength(), ' '), nil
	}
	return Convert(TypeString, FromUTF8(value), src)
}

func unbracket(s string) string { return strings.TrimSuffix(strings.TrimPrefix(s, "["), "]") }

var typeName = regexp.MustCompile(`^(?:([cnx])(\d+)|p(\d+)\.(\d+)|(d|t|string|xstring|i|int8|b|s|f|decfloat16|decfloat34|utclong))$`)

func parseTypeName(t *testing.T, name string) Type {
	m := typeName.FindStringSubmatch(name)
	if m == nil {
		t.Fatalf("unknown type %q", name)
	}
	switch {
	case m[1] != "":
		n, _ := strconv.Atoi(m[2])
		return map[string]func(int) Type{"c": TypeC, "n": TypeN, "x": TypeX}[m[1]](n)
	case m[3] != "":
		l, _ := strconv.Atoi(m[3])
		d, _ := strconv.Atoi(m[4])
		return TypeP(l, d)
	}
	return map[string]Type{"d": TypeD, "t": TypeT, "string": TypeString, "xstring": TypeXString, "i": TypeI,
		"int8": TypeInt8, "b": TypeB, "s": TypeS, "f": TypeF, "decfloat16": TypeDecfloat16,
		"decfloat34": TypeDecfloat34, "utclong": TypeUtclong}[m[5]]
}

func convertCell(t *testing.T, srcName, value, dstName string) string {
	src, dst := parseTypeName(t, srcName), parseTypeName(t, dstName)
	v, err := sourceValue(src, value)
	if err != nil {
		return "SET:" + describe(err)
	}
	checkValue(t, src, v)
	r, err := Convert(src, v, dst)
	checkLeft(t, dst, r, err)
	if err != nil {
		return describe(err)
	}
	return readout(dst, r)
}

// convertTargetCell is a cell of conversion_target.tsv: the target holds start before the conversion; after an
// exception, the result is the exception and the value the target holds (Convert's value, or start if nil).
func convertTargetCell(t *testing.T, srcName, value, dstName, start string) string {
	src, dst := parseTypeName(t, srcName), parseTypeName(t, dstName)
	before, err := Convert(TypeString, FromUTF8(start), dst)
	if err != nil {
		t.Fatalf("start value %q of %s: %v", start, dstName, err)
	}
	checkValue(t, dst, before)
	v, err := sourceValue(src, value)
	if err != nil {
		return "SET:" + describe(err)
	}
	checkValue(t, src, v)
	r, err := Convert(src, v, dst)
	checkLeft(t, dst, r, err)
	if err == nil {
		return readout(dst, r)
	}
	if r == nil {
		r = before
	}
	return describe(err) + "," + readout(dst, r)
}

func describe(err error) string {
	var exc *Exception
	var rte *RuntimeError
	switch {
	case errors.As(err, &exc):
		return "EXC:" + exc.Class
	case errors.As(err, &rte):
		return "DUMP:" + rte.Name
	}
	return "ERR:" + err.Error()
}

func readout(t Type, v any) string {
	switch t.Kind {
	case KindC, KindN, KindD, KindT, KindString:
		return "[" + ToUTF8(v.(string)) + "]"
	case KindX, KindXString:
		return strings.ToUpper(fmt.Sprintf("%x", v.(string)))
	case KindI:
		return strconv.Itoa(int(v.(int32)))
	case KindInt8:
		return strconv.FormatInt(v.(int64), 10)
	case KindB:
		return strconv.Itoa(int(v.(uint8)))
	case KindS:
		return strconv.Itoa(int(v.(int16)))
	case KindP:
		return v.(Packed).decimal(t.Decimals).plain()
	case KindF:
		return fmt.Sprintf("%016X", math.Float64bits(v.(float64)))
	case KindDecfloat16, KindDecfloat34:
		d := v.(Decfloat).decimal()
		c := d.digits()
		s := c[:1]
		if len(c) > 1 {
			s += "." + c[1:]
		}
		e := d.exp + len(c) - 1
		if d.isZero() {
			e = d.exp
		}
		sign := "+"
		if e < 0 {
			sign, e = "-", -e
		}
		s += fmt.Sprintf("E%s%04d", sign, e)
		if d.neg {
			s = "-" + s
		}
		return s
	case KindUtclong:
		return formatUtclong(v.(Utclong))
	}
	panic(t)
}
