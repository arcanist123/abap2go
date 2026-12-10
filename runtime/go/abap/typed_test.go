package abap

import (
	"reflect"
	"testing"
)

// A Go struct as the compiler generates it for a structure of k TYPE string, n TYPE i, and the order of a sorted key
// k n.
type typedRow struct {
	F_k string
	F_n int32
}

func typedKey(a, b *typedRow) int {
	if r := Order(a.F_k, b.F_k); r != 0 {
		return r
	}
	return Order(a.F_n, b.F_n)
}

func TestTableOfInsertAndReadKey(t *testing.T) {
	tab := &TableOf[typedRow]{}
	for _, r := range []typedRow{{"b", 1}, {"a", 2}, {"b", 0}, {"a", 2}} {
		tab.Insert(r, false, typedKey)
	}
	want := []typedRow{{"a", 2}, {"a", 2}, {"b", 0}, {"b", 1}}
	if got := rowValues(tab); !reflect.DeepEqual(got, want) {
		t.Fatalf("rows %v, want %v", got, want)
	}
	if rc := tab.Insert(typedRow{"b", 0}, true, typedKey); rc != 4 || tab.Lines() != 4 {
		t.Fatalf("unique insert of an existing key: sy-subrc %d, %d rows", rc, tab.Lines())
	}
	for _, c := range []struct {
		key  typedRow
		row  typedRow
		subrc int32
	}{{typedRow{"b", 0}, typedRow{"b", 0}, 0}, {typedRow{"a", 3}, typedRow{}, 4}, {typedRow{"c", 0}, typedRow{}, 8}} {
		row, rc := tab.ReadKey(&c.key, typedKey)
		if row != c.row || rc != c.subrc {
			t.Errorf("ReadKey(%v) = %v, %d; want %v, %d", c.key, row, rc, c.row, c.subrc)
		}
	}
}

func TestTableOfIndexOperations(t *testing.T) {
	tab := &TableOf[string]{}
	for _, s := range []string{"a", "b", "c"} {
		tab.Append(s)
	}
	if row, rc := tab.ReadIndex(2); row != "b" || rc != 0 {
		t.Fatalf("ReadIndex(2) = %q, %d", row, rc)
	}
	if row, rc := tab.ReadIndex(4); row != "" || rc != 4 {
		t.Fatalf("ReadIndex(4) = %q, %d", row, rc)
	}
	r := tab.Row(1)
	if rc, err := tab.Modify("x", 1); rc != 0 || err != nil || tab.At(1) != "x" || r.Value != "x" {
		t.Fatalf("Modify(1) = %d, %v: %v", rc, err, rowValues(tab))
	}
	if rc, err := tab.Modify("x", 4); rc != 4 || err != nil {
		t.Fatalf("Modify(4) = %d, %v", rc, err)
	}
	if _, err := tab.Delete(0); err != errInvalidIndex {
		t.Fatalf("Delete(0): %v", err)
	}
	b := RefOf[string]{P: &tab.Row(2).Value, Row: tab.Row(2)}
	if rc, err := tab.Delete(2); rc != 0 || err != nil || !reflect.DeepEqual(rowValues(tab), []string{"x", "c"}) {
		t.Fatalf("Delete(2) = %d, %v: %v", rc, err, rowValues(tab))
	}
	if b.Bound() || b.IsInitial() {
		t.Fatalf("a reference to a deleted row: bound %t, initial %t", b.Bound(), b.IsInitial())
	}
	c := CopyTableOf(tab)
	c.Row(1).Value = "y"
	if tab.At(1) != "x" || !r.In() {
		t.Fatalf("the copy shares its rows")
	}
	if err := CheckTyped(tab, c); err != nil {
		t.Fatal(err)
	}
	if err := CheckTyped(tab, tab); err == nil {
		t.Fatalf("a table twice is not found")
	}
	MoveTableOf(tab, c)
	if r.In() || tab.At(1) != "y" || tab.Lines() != 2 {
		t.Fatalf("after a move: row before in %t, rows %v", r.In(), rowValues(tab))
	}
	tab.Clear()
	if tab.Lines() != 0 || c.Lines() != 2 {
		t.Fatalf("CLEAR")
	}
	for range 200 {
		tab.Append("z")
	}
	if err := CheckTyped(tab); err != nil {
		t.Fatal(err)
	}
	var none RefOf[int32]
	if none.Bound() || !none.IsInitial() {
		t.Fatalf("the initial reference")
	}
}

func TestSplitIntoRowsAndConcatLines(t *testing.T) {
	tab := &TableOf[string]{}
	tab.Append("old")
	SplitIntoRows(FromUTF8("a,b,"), FromUTF8(","), tab)
	if got := rowValues(tab); !reflect.DeepEqual(got, []string{FromUTF8("a"), FromUTF8("b")}) {
		t.Fatalf("rows %q", got)
	}
	if s := ConcatLines(tab, FromUTF8("-")); s != FromUTF8("a-b") {
		t.Fatalf("ConcatLines = %q", s)
	}
}

func TestGeneric(t *testing.T) {
	row := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI})
	table := StandardTable(row)
	deep := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "t", Type: table})
	type typedDeep struct {
		F_k string
		F_t *TableOf[typedRow]
	}
	v := typedDeep{F_k: FromUTF8("x"), F_t: &TableOf[typedRow]{}}
	v.F_t.Append(typedRow{FromUTF8("a"), 1})
	g := Generic(deep, v)
	rows := g.(Struct)[1].(*Table).Values()
	if !reflect.DeepEqual(rows, []any{Struct{FromUTF8("a"), int32(1)}}) {
		t.Fatalf("Generic: rows %#v", rows)
	}
	if err := CheckValue(deep, g); err != nil {
		t.Fatal(err)
	}
	if s := Notation(deep, g); s != "{[x] <{[a] 1}>}" {
		t.Fatalf("Notation = %s", s)
	}
}

// rowValues is the values of the rows of t, in their order.
func rowValues[R any](t *TableOf[R]) []R {
	var out []R
	for i := 1; i <= int(t.Lines()); i++ {
		out = append(out, t.At(i))
	}
	return out
}
