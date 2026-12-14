package abap

import (
	"fmt"
	"math"
	"strings"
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
	StandardTable(TypeString), HashedTable(TypeI, "table_line"), RefType(TypeString),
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
		{StandardTable(TypeString), rowsOf(StandardTable(TypeString), text("b"), text("a"), text("a")), true},
		{StandardTable(TypeString), rowsOf(StandardTable(TypeString), "a"), false},
		{StandardTable(TypeString), (*Table)(nil), false},
		{StandardTable(TypeString), &Table{}, false}, // no table type
		{StandardTable(TypeString), Struct{}, false},
		{StandardTable(TypeString), rowsOf(StandardTable(TypeI)), false},
		{SortedTable(cellS, false, "k"), rowsOf(SortedTable(cellS, false, "k"), sa(2), sa(1)), true},
		{SortedTable(cellS, true, "k"), rowsOf(SortedTable(cellS, true, "k"), sa(2), sa(1)), false},
		{SortedTable(cellS, false, "n"), rowsOf(SortedTable(cellS, false, "n"), sa(2), sa(1)), false},
		{SortedTable(TypeI, true, "table_line"), rowsOf(SortedTable(TypeI, true, "table_line"), int32(1), int32(2)), true},
		{SortedTable(TypeI, true, "table_line"), rowsOf(SortedTable(TypeI, true, "table_line"), int32(2), int32(1)), false},
		{hashedS, rowsOf(hashedS, sa(1), sb(1)), true},
		{hashedS, rowsOf(hashedS, sa(1), sa(2)), false}, // the key a twice
		{hashedS, brokenHash(), false},
		{secondaryS, rowsOf(secondaryS, sb(1), sa(2)), true},
		{secondaryS, rowsOf(secondaryS, sa(1), sb(1)), false}, // the unique sorted key n twice
		{secondaryS, unsortedSecondary(), false},
		{secondaryS, staleSecondary(), true},
		{nestedS, Initial(nestedS), true},
		{groupS, Initial(groupS), true},
		{RefType(TypeI), DataRef{}, true},
		{RefType(TypeI), RefToVariable(anyOf(int32(3)), false), true},
		{RefType(TypeI), RefToVariable(anyOf("3"), false), false},
		{RefType(TypeI), int32(3), false},
		{RefType(TypeString), RefToRow(rowsOf(StandardTable(TypeString), text("a")).RowAt(1)), true},
		{RefType(TypeString), deletedRow(), true}, // not bound, still a valid value
		{RefType(TypeI), RefToRow(rowsOf(StandardTable(cellS), sa(1)).RowAt(1)).Component(1), true},
		{RefType(TypeString), RefToRow(rowsOf(StandardTable(cellS), sa(1)).RowAt(1)).Component(1), false},
		{RefType(cellS), RefToVariable(anyOf(Initial(groupS)), false).Group(groupS.Struct.Groups[0]), true},
		{RefType(cellS), RefToVariable(anyOf(Initial(groupS)), false).Group(Group{Name: "g", First: 2, Count: 3}), false},
		// types
		{TypeC(0), "", false},
		{TypeC(maxTextLength + 1), "", false},
		{TypeX(maxByteLength + 1), "", false},
		{TypeP(17, 0), Packed{}, false},
		{TypeP(8, 15), Packed{}, false},
		{Type{Kind: KindI, Length: 4}, int32(0), false},
		{Type{Kind: KindD}, text(""), false},
		{Type{Kind: KindTable}, &Table{}, false},
		{badTable(func(tt *TableType) { tt.Kind = KindSorted }), nil, false},
		{badTable(func(tt *TableType) { tt.Primary.Components = [][]int{{0}}; tt.Primary.Unique = true }), nil, false},
		{badTable(func(tt *TableType) { tt.Primary.Components = [][]int{{0}, {0}} }), nil, false},
		{badTable(func(tt *TableType) { tt.Primary.Components = [][]int{{}, {0}} }), nil, false},
		{badTable(func(tt *TableType) { tt.Primary.Components = [][]int{{3}} }), nil, false},
		{badTable(func(tt *TableType) { tt.Primary.Name = "k" }), nil, false},
		{badTable(func(tt *TableType) { tt.Row = TypeC(0) }), nil, false},
		{badTable(func(tt *TableType) { tt.Kind, tt.Primary.Access = KindHashed, AccessHashed }), nil, false},
		{badTable(func(tt *TableType) { tt.Secondary = []Key{{Name: "s", Access: AccessHashed, Components: [][]int{{0}}}} }), nil, false},
		{badTable(func(tt *TableType) { tt.Secondary = []Key{{Name: "s", Access: AccessSorted}} }), nil, false},
		{badTable(func(tt *TableType) {
			tt.Secondary = []Key{{Name: "s", Alias: "s", Access: AccessSorted, Components: [][]int{{0}}}}
		}), nil, false},
		{badTable(func(tt *TableType) {
			tt.Secondary = []Key{{Name: PrimaryKeyName, Access: AccessSorted, Components: [][]int{{0}}}}
		}), nil, false},
		{badTable(func(tt *TableType) { tt.Secondary = []Key{{Name: "s", Access: AccessNone, Components: [][]int{{0}}}} }), nil, false},
		{badTable(func(tt *TableType) {
			tt.Row, tt.Kind, tt.Primary = cellDs, KindSorted, Key{Name: PrimaryKeyName, Access: AccessSorted, Components: [][]int{{1}}}
		}), nil, false},
		{Type{Kind: KindRef}, DataRef{}, false},
		{RefType(TypeC(0)), DataRef{}, false},
		{Type{Kind: KindStruct, Struct: &StructType{Components: cellS.Struct.Components, Groups: []Group{{Name: "k", First: 0, Count: 1}}}}, nil, false},
		{Type{Kind: KindStruct, Struct: &StructType{Components: cellS.Struct.Components, Groups: []Group{{Name: "g", First: 2, Count: 2}}}}, nil, false},
		// the components a group spans end with its suffix, and have a name beyond it
		{Type{Kind: KindStruct, Struct: &StructType{Components: cellS.Struct.Components, Groups: []Group{{Name: "g", First: 0, Count: 2, Suffix: "_g"}}}}, nil, false},
		{Type{Kind: KindStruct, Struct: &StructType{Components: cellS.Struct.Components, Groups: []Group{{Name: "g", First: 0, Count: 1, Suffix: "k"}}}}, nil, false},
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

// Types and values of TestCheckValue.
var (
	hashedS    = HashedTable(cellS, "k")
	secondaryS = TableTypeOf(&TableType{Kind: KindStandard, Row: cellS, Primary: Key{Name: PrimaryKeyName}, Secondary: []Key{
		SecondaryKey(cellS, "n", AccessSorted, true, "n"),
		SecondaryKey(cellS, "kh", AccessHashed, true, "k", "n"),
		SecondaryKey(cellS, "f", AccessSorted, false, "f"),
	}})
	nestedS = Structure(Component{Name: "a", Type: cellS}, Component{Name: "t", Type: hashedS},
		Component{Name: "r", Type: RefType(TypeI)})
	groupS = Type{Kind: KindStruct, Struct: &StructType{Components: cellS.Struct.Components,
		Groups: []Group{{Name: "g", First: 0, Count: 3}}}}
)

// sa and sb are rows of cellS with the key a and b and n as given.
func sa(n int32) Struct { return Struct{FromUTF8("a"), n, FromUTF8(" ")} }
func sb(n int32) Struct { return Struct{FromUTF8("b"), n, FromUTF8(" ")} }

// rowsOf is a table of type t with the rows given, in their order, whatever the order of its key: the check is to
// find what is wrong.
func rowsOf(t Type, rows ...any) *Table {
	tab := NewTable(t)
	for _, r := range rows {
		tab.insertRow(len(tab.rows), r)
	}
	return tab
}

// brokenHash is a hashed table whose map misses its row.
func brokenHash() *Table {
	tab := rowsOf(hashedS, sa(1))
	tab.hash = map[string]*Row{}
	return tab
}

// unsortedSecondary is a table whose unique sorted secondary index is out of order.
func unsortedSecondary() *Table {
	tab := rowsOf(secondaryS, sa(1), sb(2))
	ix := tab.secondary[0]
	ix.sorted[0], ix.sorted[1] = ix.sorted[1], ix.sorted[0]
	return tab
}

// staleSecondary is a table whose non-unique index is stale: it is not checked.
func staleSecondary() *Table {
	tab := rowsOf(secondaryS, sa(1), sb(2))
	if !tab.secondary[2].stale {
		panic("a non-unique index is not marked stale by an insert")
	}
	return tab
}

// deletedRow is a reference to a row that was deleted.
func deletedRow() DataRef {
	tab := rowsOf(StandardTable(TypeString), FromUTF8("a"))
	r := RefToRow(tab.RowAt(1))
	must(TableDelete(tab, 1))
	if r.Bound() || r.IsInitial() {
		panic("a reference to a deleted row is bound or initial")
	}
	return r
}

func anyOf(v any) *any { return &v }

// badTable is a valid standard table of cellS changed by change.
func badTable(change func(*TableType)) Type {
	tt := *StandardTable(cellS).Table
	change(&tt)
	return TableTypeOf(&tt)
}

// The secondary indexes follow inserts and deletes: a unique key at once, a non-unique one when it is next used.
func TestSecondaryIndexes(t *testing.T) {
	tab := NewTable(secondaryS)
	TableAppend(tab, sb(2))
	TableAppend(tab, sa(1))
	TableAppend(tab, sa(3))
	checkValue(t, secondaryS, tab)
	names := func(rows []*Row) string {
		var out []string
		for _, r := range rows {
			out = append(out, Notation(cellS, r.Value))
		}
		return strings.Join(out, " ")
	}
	for i, want := range []string{
		"{[a] 1 [ ]} {[b] 2 [ ]} {[a] 3 [ ]}", // by n
		"{[b] 2 [ ]} {[a] 1 [ ]} {[a] 3 [ ]}", // hashed: the order of insertion
		"{[a] 3 [ ]} {[a] 1 [ ]} {[b] 2 [ ]}", // by f, all equal: the last inserted first
	} {
		if got := names(tab.SecondaryIndex(i)); got != want {
			t.Errorf("index %d: %s, want %s", i, got, want)
		}
	}
	must(TableDelete(tab, 1))
	checkValue(t, secondaryS, tab)
	if got := names(tab.SecondaryIndex(0)); got != "{[a] 1 [ ]} {[a] 3 [ ]}" {
		t.Errorf("after DELETE: %s", got)
	}
	if err := ClearTable(tab); err != nil || tab.Len() != 0 {
		t.Fatalf("CLEAR: %v", err)
	}
	checkValue(t, secondaryS, tab)
}

// A secondary key is found by its name and by its alias.
func TestKeyNumber(t *testing.T) {
	tt := *StandardTable(cellS).Table
	k := SecondaryKey(cellS, "s", AccessSorted, false, "k")
	k.Alias = "other"
	tt.Primary.Alias, tt.Secondary = "first", []Key{k}
	if err := CheckType(TableTypeOf(&tt)); err != nil {
		t.Fatal(err)
	}
	for name, want := range map[string]int{"primary_key": 0, "first": 0, "s": 1, "other": 1, "k": -1, "": -1} {
		if got := tt.KeyNumber(name); got != want {
			t.Errorf("%q: %d, want %d", name, got, want)
		}
	}
}

// A hashed table keeps the order of insertion; a row inserted after a DELETE goes to the end.
func TestHashedOrder(t *testing.T) {
	tab := rowsOf(hashedS, sb(1), sa(2))
	r := tab.RowAt(1)
	must(TableDelete(tab, 1))
	tab.insertRow(tab.Len(), sb(3))
	checkValue(t, hashedS, tab)
	if got := tableNotation(hashedS, tab); got != "<{[a] 2 [ ]} {[b] 3 [ ]}>" {
		t.Errorf("rows %s", got)
	}
	if r.In() {
		t.Errorf("a deleted row is still in its table")
	}
}

// A move writes into the target's storage: a reference to a structure stays on it, the rows of a table before the
// move are deleted, and nothing is shared afterwards.
func TestMovesInPlace(t *testing.T) {
	var dst any = Initial(nestedS)
	ref := RefToVariable(&dst, false).Component(0)
	src := Initial(nestedS).(Struct)
	src[0].(Struct)[1] = int32(7)
	TableAppend(src[1].(*Table), sa(1))
	old := RefToRow(rowsOf(hashedS, sb(1)).RowAt(1))
	TableAppend(dst.(Struct)[1].(*Table), sb(1))
	inDst := RefToRow(dst.(Struct)[1].(*Table).RowAt(1))
	MoveStruct(dst.(Struct), src)
	if ref.Value().(Struct)[1] != int32(7) {
		t.Errorf("the reference does not see the move")
	}
	if inDst.Bound() || !old.Bound() {
		t.Errorf("rows before the move: bound %t, another table's %t", inDst.Bound(), old.Bound())
	}
	checkValue(t, nestedS, dst)
	if err := CheckDisjoint(dst, src); err != nil {
		t.Errorf("after the move: %v", err)
	}
	if err := CheckDisjoint(dst, dst); err == nil {
		t.Errorf("one structure twice is not found")
	}
	l := dst.(Struct)[1].(*Table).StartLoop()
	l.HoldsRow = true
	if err := MoveTable(dst.(Struct)[1].(*Table), src[1].(*Table)); err != errTableFreeInLoop {
		t.Errorf("a move into a table in a LOOP: %v", err)
	}
	l.End()
}

// The default key (abenitab_standard_key).
func TestDefaultKey(t *testing.T) {
	row := Structure(Component{Name: "i", Type: TypeI}, Component{Name: "a", Type: cellS},
		Component{Name: "x", Type: TypeXString}, Component{Name: "t", Type: StandardTable(TypeI)})
	for _, c := range []struct {
		row  Type
		want string
	}{
		{row, "[[1 0] [1 2] [2]]"},
		{TypeI, "[[]]"},
		{RefType(TypeI), "[[]]"},
		{StandardTable(TypeI), "[]"},
		{Structure(Component{Name: "i", Type: TypeI}), "[]"},
	} {
		if got := fmt.Sprint(DefaultKey(c.row)); got != c.want {
			t.Errorf("%v: %s, want %s", c.row, got, c.want)
		}
	}
}
