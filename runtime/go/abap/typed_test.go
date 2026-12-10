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
	if !reflect.DeepEqual(tab.Rows, want) {
		t.Fatalf("rows %v, want %v", tab.Rows, want)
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
	if rc, err := tab.Modify("x", 1); rc != 0 || err != nil || tab.Rows[0] != "x" {
		t.Fatalf("Modify(1) = %d, %v: %v", rc, err, tab.Rows)
	}
	if rc, err := tab.Modify("x", 4); rc != 4 || err != nil {
		t.Fatalf("Modify(4) = %d, %v", rc, err)
	}
	if _, err := tab.Delete(0); err != errInvalidIndex {
		t.Fatalf("Delete(0): %v", err)
	}
	if rc, err := tab.Delete(2); rc != 0 || err != nil || !reflect.DeepEqual(tab.Rows, []string{"x", "c"}) {
		t.Fatalf("Delete(2) = %d, %v: %v", rc, err, tab.Rows)
	}
	c := CopyTableOf(tab)
	c.Rows[0] = "y"
	if tab.Rows[0] != "x" {
		t.Fatalf("the copy shares its rows")
	}
}

func TestSplitIntoRowsAndConcatLines(t *testing.T) {
	tab := &TableOf[string]{Rows: []string{"old"}}
	SplitIntoRows(FromUTF8("a,b,"), FromUTF8(","), tab)
	if !reflect.DeepEqual(tab.Rows, []string{FromUTF8("a"), FromUTF8("b")}) {
		t.Fatalf("rows %q", tab.Rows)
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
	v := typedDeep{F_k: FromUTF8("x"), F_t: &TableOf[typedRow]{Rows: []typedRow{{FromUTF8("a"), 1}}}}
	g := Generic(deep, v)
	want := Struct{FromUTF8("x"), &Table{Rows: []any{Struct{FromUTF8("a"), int32(1)}}}}
	if !reflect.DeepEqual(g, want) {
		t.Fatalf("Generic = %#v, want %#v", g, want)
	}
	if err := CheckValue(deep, g); err != nil {
		t.Fatal(err)
	}
	if s := Notation(deep, g); s != "{[x] <{[a] 1}>}" {
		t.Fatalf("Notation = %s", s)
	}
}
