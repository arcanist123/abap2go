package abap

import (
	"math"
	"testing"
	"unsafe"
)

// checkValue fails the test when v breaks an invariant of its type (docs/spec/storage.md). Every runner of a rule
// table calls it for the operands of a cell and for the value the cell leaves.
func checkValue(t *testing.T, typ Type, v any) {
	t.Helper()
	if err := CheckValue(typ, v); err != nil {
		t.Errorf("invariant broken: %v", err)
	}
}

// checkLeft is checkValue for the result of an operation, which is nil when an exception leaves the target as it
// was. Without an error there must be a value.
func checkLeft(t *testing.T, typ Type, v any, err error) {
	t.Helper()
	if v != nil || err == nil {
		checkValue(t, typ, v)
	}
}

// storageTypes holds a type of every kind, the ones with a length at both ends of it.
var storageTypes = []Type{
	TypeC(1), TypeC(maxTextLength), TypeN(1), TypeN(maxTextLength), TypeD, TypeT, TypeString,
	TypeX(1), TypeX(maxByteLength), TypeXString, TypeI, TypeInt8, TypeB, TypeS,
	TypeP(1, 0), TypeP(1, 14), TypeP(16, 0), TypeP(16, 14), TypeF, TypeDecfloat16, TypeDecfloat34, TypeUtclong,
	Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI}, Component{Name: "f", Type: TypeC(1)}),
	StandardTable(TypeString),
}

func TestInitialValues(t *testing.T) {
	seen := map[Kind]bool{}
	for _, typ := range storageTypes {
		seen[typ.Kind] = true
		checkValue(t, typ, Initial(typ))
	}
	if len(seen) != len(kindNames) {
		t.Errorf("%d of %d kinds", len(seen), len(kindNames))
	}
	for typ, want := range map[Type]string{TypeC(3): "   ", TypeN(3): "000", TypeD: "00000000", TypeT: "000000"} {
		if got := ToUTF8(Initial(typ).(string)); got != want {
			t.Errorf("%v: initial value [%s], want [%s]", typ, got, want)
		}
	}
}

// The sizes of the Go representations, as docs/spec/storage.md gives them for a 64-bit target. A string is its
// header here; the characters or bytes come on top.
func TestStorageSizes(t *testing.T) {
	if unsafe.Sizeof(uintptr(0)) != 8 {
		t.Skip("not a 64-bit target")
	}
	for name, c := range map[string]struct{ got, want uintptr }{
		"string":   {unsafe.Sizeof(""), 16},
		"i":        {unsafe.Sizeof(int32(0)), 4},
		"int8":     {unsafe.Sizeof(int64(0)), 8},
		"b":        {unsafe.Sizeof(uint8(0)), 1},
		"s":        {unsafe.Sizeof(int16(0)), 2},
		"p":        {unsafe.Sizeof(Packed{}), 24},
		"f":        {unsafe.Sizeof(float64(0)), 8},
		"decfloat": {unsafe.Sizeof(Decfloat{}), 32},
		"utclong":  {unsafe.Sizeof(Utclong(0)), 8},
	} {
		if c.got != c.want {
			t.Errorf("%s: %d bytes, want %d", name, c.got, c.want)
		}
	}
}

// Values at the ends of their ranges hold, and the first ones beyond them do not.
func TestCheckValue(t *testing.T) {
	text := func(s string) string { return FromUTF8(s) }
	packed := PackedFromInt64
	df := func(neg bool, coef string, exp int) Decfloat {
		d := parseDecimalDigits(neg, coef, exp)
		return decfloatFromDecimal(d)
	}
	nines := func(n int) string {
		s := make([]byte, n)
		for i := range s {
			s[i] = '9'
		}
		return string(s)
	}
	float := math.Float64frombits
	cases := []struct {
		t     Type
		v     any
		holds bool
	}{
		{TypeC(2), text("a "), true},
		{TypeC(2), text("a"), false},
		{TypeC(2), text("abc"), false},
		{TypeC(2), "ab", false},      // UTF-8, not code units
		{TypeN(2), text("  "), true}, // a field of n, d or t holds any characters
		{TypeD, text("abcdefgh"), true},
		{TypeD, text("2024"), false},
		{TypeString, "", true},
		{TypeString, "a", false},
		{TypeX(2), "\x00\xff", true},
		{TypeX(2), "\x00", false},
		{TypeXString, "\x00", true},
		{TypeI, int32(math.MinInt32), true},
		{TypeI, int64(0), false},
		{TypeI, nil, false},
		{TypeP(1, 0), packed(-9), true},
		{TypeP(1, 0), packed(10), false},
		{TypeP(1, 2), packed(9), true}, // 0.09: more decimals than digits
		{TypeP(1, 2), packed(10), false},
		{TypeP(8, 2), packed(-999999999999999), true},
		{TypeP(8, 2), packed(1000000000000000), false},
		{TypeP(8, 0), Packed{neg: true}, false},
		{TypeF, math.Inf(-1), true},
		{TypeF, math.Copysign(0, -1), true},
		{TypeF, float(bitsNaN), true},
		{TypeF, float(bitsNegativeNaN), true},
		{TypeF, math.NaN(), false}, // Go's NaN has a payload
		{TypeDecfloat16, df(true, nines(16), 369), true},
		{TypeDecfloat16, df(false, "1"+nines(16), 0), false},
		{TypeDecfloat16, df(false, "1", 370), false},
		{TypeDecfloat16, df(true, "0", -398), true},
		{TypeDecfloat16, df(false, "0", -399), false},
		{TypeDecfloat34, df(false, nines(34), 6111), true},
		{TypeDecfloat34, df(false, "1"+nines(34), 0), false},
		{TypeDecfloat34, df(false, "1", -6177), false},
		{TypeUtclong, maxUtclong, true},
		{TypeUtclong, maxUtclong + 1, false},
		{TypeUtclong, Utclong(-1), false},
		{StandardTable(TypeString), &Table{Rows: []any{text("b"), text("a"), text("a")}}, true},
		{StandardTable(TypeString), &Table{Rows: []any{"a"}}, false},
		{StandardTable(TypeString), (*Table)(nil), false},
		{StandardTable(TypeString), Struct{}, false},
		{SortedTable(cellS, false, "k"), &Table{Rows: []any{
			Struct{text("a"), int32(2), text(" ")}, Struct{text("a"), int32(1), text(" ")}}}, true},
		{SortedTable(cellS, true, "k"), &Table{Rows: []any{
			Struct{text("a"), int32(2), text(" ")}, Struct{text("a"), int32(1), text(" ")}}}, false},
		{SortedTable(cellS, false, "n"), &Table{Rows: []any{
			Struct{text("a"), int32(2), text(" ")}, Struct{text("a"), int32(1), text(" ")}}}, false},
		// types
		{TypeC(0), "", false},
		{TypeC(maxTextLength + 1), "", false},
		{TypeX(maxByteLength + 1), "", false},
		{TypeP(17, 0), Packed{}, false},
		{TypeP(8, 15), Packed{}, false},
		{Type{Kind: KindI, Length: 4}, int32(0), false},
		{Type{Kind: KindD}, text(""), false},
		{Type{Kind: KindTable}, &Table{}, false},
		{Type{Kind: KindTable, Table: &TableType{Row: TypeString, Sorted: true}}, &Table{}, false},
		{Type{Kind: KindTable, Table: &TableType{Row: TypeString, Key: []int{0}}}, &Table{}, false},
		{Type{Kind: KindTable, Table: &TableType{Row: cellS, Sorted: true, Key: []int{0, 0}}}, &Table{}, false},
		{Type{Kind: KindTable, Table: &TableType{Row: TypeC(0)}}, &Table{}, false},
		{Type{}, nil, false},
	}
	for _, c := range cases {
		if err := CheckValue(c.t, c.v); (err == nil) != c.holds {
			t.Errorf("%v %#v: %v, want it to hold: %t", c.t, c.v, err, c.holds)
		}
	}
	if u := MustConvert[Utclong](TypeString, text("9999-12-31T23:59:59.9999999"), TypeUtclong); u != maxUtclong {
		t.Errorf("the last time stamp is %d, want %d", u, maxUtclong)
	}
}

// A p with more decimals than digits takes the values its digits reach: p LENGTH 1 DECIMALS 2 up to 0.09.
func TestPackedDecimalsBeyondDigits(t *testing.T) {
	typ := TypeP(1, 2)
	for text, want := range map[string]string{
		"0.09": "0.09", "-0.09": "-0.09", "0.1": "EXC:CX_SY_CONVERSION_OVERFLOW", "1": "EXC:CX_SY_CONVERSION_OVERFLOW",
	} {
		r, err := Convert(TypeString, FromUTF8(text), typ)
		checkLeft(t, typ, r, err)
		var got string
		if err != nil {
			got = describe(err)
		} else {
			got = Notation(typ, r)
		}
		if got != want {
			t.Errorf("%s into %v: got %s, want %s", text, typ, got, want)
		}
	}
}
