package abap

import (
	"cmp"
	"errors"
	"fmt"
	"math/rand/v2"
	"reflect"
	"slices"
	"testing"
)

type modelKey struct {
	K string
	N int32
}

// keyedModel is a table with secondary keys of compiled code next to the same table on the generic path, and the
// field symbols set on rows of both.
type keyedModel struct {
	t       *testing.T
	rnd     *rand.Rand
	session *Session
	kind    TableKind
	typ     Type
	typed   *SlotTableOf[typedRow]
	generic *Table
	refs    []RefOf[typedRow]
	rows    []DataRef
	loops   []*Loop
}

const modelKeys = 3

func newKeyedModel(t *testing.T, rnd *rand.Rand, kind TableKind) *keyedModel {
	row := Structure(Component{Name: "k", Type: TypeString}, Component{Name: "n", Type: TypeI})
	var typ Type
	var typed *SlotTableOf[typedRow]
	switch kind {
	case KindSorted:
		typ, typed = SortedTable(row, false, "k"), NewSlotTableOf[typedRow](nil)
	case KindHashed:
		typ = HashedTable(row, "k", "n")
		typed = NewHashedOf(func(r *typedRow) modelKey { return modelKey{r.F_k, r.F_n} }, nil)
	default:
		typ, typed = StandardTable(row), NewSlotTableOf[typedRow](nil)
	}
	typ = KeyedTable(typ, SecondaryKey(row, "s", AccessSorted, false, "k"), SecondaryKey(row, "u", AccessSorted, true, "n"),
		SecondaryKey(row, "h", AccessHashed, true, "n", "k"))
	AddSortedKey(typed, modelK, false)
	AddSortedKey(typed, modelN, true)
	AddHashedKey(typed, func(r *typedRow) modelKey { return modelKey{r.F_k, r.F_n} })
	return &keyedModel{t: t, rnd: rnd, session: &Session{}, kind: kind, typ: typ, typed: typed, generic: NewTable(typ)}
}

func modelK(a, b *typedRow) int { return Order(a.F_k, b.F_k) }
func modelN(a, b *typedRow) int { return Order(a.F_n, b.F_n) }

func (m *keyedModel) compare() func(a, b *typedRow) int {
	if m.kind == KindSorted {
		return modelK
	}
	return nil
}

func (m *keyedModel) lock() *Lock {
	l := &Lock{Secondary: [][]string{{"k"}, {"n"}, {"n", "k"}}}
	switch m.kind {
	case KindSorted:
		l.Keys = []string{"k"}
	case KindHashed:
		l.Keys = []string{"k", "n"}
	}
	return l
}

func (m *keyedModel) by(key int) Tab[typedRow] {
	if key == 0 {
		return m.typed
	}
	return m.typed.By(key)
}

func genericRow(r typedRow) Struct { return Struct{r.F_k, r.F_n} }

// ended is how f ended: "", the runtime error or the exception.
func ended(f func() error) (end string) {
	defer func() {
		switch r := recover().(type) {
		case nil:
		case *RuntimeError:
			end = r.Name
		case *Exception:
			end = r.Class
		default:
			panic(r)
		}
	}()
	err := f()
	var exc *Exception
	var rte *RuntimeError
	switch {
	case errors.As(err, &exc):
		return exc.Class
	case errors.As(err, &rte):
		return rte.Name
	}
	return ""
}

// step does the same thing to both tables and compares how it ended and the tables afterwards. It returns whether both
// go on: after a runtime error the program would have ended.
func (m *keyedModel) step(what string, typed func(), generic func() error) bool {
	m.t.Helper()
	a, b := ended(func() error { typed(); return nil }), ended(generic)
	if a != b {
		m.t.Fatalf("%s: ended with %q, %q on the generic path; the rows are %v", what, a, b, Notation(m.typ, m.generic))
	}
	if err := CheckTyped(m.typed); err != nil {
		m.t.Fatalf("%s: %v", what, err)
	}
	return a == "" || a == CxItabDuplicateKey
}

func (m *keyedModel) same(what string) bool {
	m.t.Helper()
	if !m.step(what+", then an access", func() { m.typed.Lines() }, func() error { return TableAccess(m.generic) }) {
		return false
	}
	for key := range modelKeys + 1 {
		var got, want []typedRow
		by := m.by(key)
		for i := range by.Lines() {
			got = append(got, *by.row(i))
		}
		for _, r := range m.generic.keyRows(key) {
			s := r.Value.(Struct)
			want = append(want, typedRow{s[0].(string), s[1].(int32)})
		}
		if !reflect.DeepEqual(got, want) {
			m.t.Fatalf("%s: key %d gives %v, want %v", what, key, got, want)
		}
	}
	return true
}

func (m *keyedModel) row() typedRow {
	return typedRow{string(rune('a'+m.rnd.IntN(6))) + "  ", m.rnd.Int32N(80)}
}

// act does one random thing and returns whether the program goes on.
func (m *keyedModel) act(depth int) bool {
	m.t.Helper()
	rnd := m.rnd
	row := m.row()
	key := rnd.IntN(modelKeys + 1)
	n := int32(rnd.IntN(int(m.typed.lines)+2)) + 1
	index := m.kind != KindHashed
	standard := m.kind == KindStandard
	what := ""
	goes := true
	step := func(name string, typed func(), generic func() error) {
		m.t.Helper()
		what = fmt.Sprintf("%v, depth %d: %s", m.kind, depth, name)
		goes = m.step(what, typed, generic)
	}
	op := rnd.IntN(21)
	if op < 16 {
		// a statement is an access to the table, which its caller does first on the generic path
		statement := step
		step = func(name string, typed func(), generic func() error) {
			m.t.Helper()
			statement(name, typed, func() error { return cmp.Or(TableAccess(m.generic), generic()) })
		}
	}
	switch op {
	case 0, 1, 2, 3, 4:
		step(fmt.Sprintf("INSERT %v", row), func() {
			if standard {
				m.typed.Append(row)
			} else {
				m.typed.Insert(row, false, m.compare())
			}
		}, func() error { _, err := TableInsert(m.typ, m.generic, genericRow(row)); return err })
	case 5:
		if !standard || n > m.typed.lines+1 {
			return true
		}
		step(fmt.Sprintf("INSERT %v INDEX %d", row, n), func() { InsertIndexRow(m.typed, row, n, nil, false) },
			func() error { _, err := TableInsertIndex(m.generic, []any{genericRow(row)}, n, false); return err })
	case 6:
		var rows []typedRow
		var values []any
		for range rnd.IntN(4) {
			r := m.row()
			r.F_n += 80 * int32(rnd.IntN(3))
			rows, values = append(rows, r), append(values, genericRow(r))
		}
		// a block that would end the program is not put in
		twice := false
		for i, r := range rows {
			twice = twice || slices.ContainsFunc(rows[:i], func(x typedRow) bool { return x.F_n == r.F_n })
			for s := range m.typed.lines {
				twice = twice || m.typed.row(s).F_n == r.F_n
			}
		}
		if twice {
			return true
		}
		step(fmt.Sprintf("INSERT LINES OF %v", rows), func() { InsertRows(m.typed, rows, m.compare(), false) },
			func() error { _, err := TableInsertRows(m.generic, values); return err })
	case 7, 8:
		if key == 3 || key == 0 && !index {
			return true
		}
		step(fmt.Sprintf("DELETE INDEX %d by key %d", n, key), func() { m.by(key).Delete(n) },
			func() error { _, err := TableDeleteBy(m.generic, key, n); return err })
	case 9:
		iv := Interval{}
		letter := row.F_k
		step(fmt.Sprintf("DELETE WHERE k = %q by key %d", letter, key),
			func() { DeleteRows(m.by(key), iv, func(r *typedRow) bool { return r.F_k == letter }) },
			func() error {
				_, err := TableDeleteLinesBy(m.generic, key, iv, func(v any) (bool, error) { return v.(Struct)[0] == letter, nil })
				return err
			})
	case 10:
		step(fmt.Sprintf("DELETE by the hashed key %v", row), func() { m.typed.By(3).DeleteKey(&row) },
			func() error { _, err := TableDeleteFromBy(m.generic, 3, genericRow(row)); return err })
	case 11:
		if m.kind == KindSorted {
			return true
		}
		step("SORT", func() {
			Sort(m.typed, func(r *typedRow) int32 { return r.F_n % 7 }, func(a, b *int32) int { return Order(*a, *b) })
		}, func() error {
			if err := m.generic.freeInLoop(); err != nil {
				return err
			}
			slices.SortStableFunc(m.generic.rows, func(a, b *Row) int {
				return Order(a.Value.(Struct)[1].(int32)%7, b.Value.(Struct)[1].(int32)%7)
			})
			return nil
		})
	case 12, 13:
		if key == 3 || key == 0 && !index {
			return true
		}
		// the whole row, or n alone
		whole := rnd.IntN(2) == 0
		var transporting []ReadComponent
		keys := []int{1, 2, 3}
		if !whole {
			transporting, keys = []ReadComponent{{Path: []int{1}}}, []int{2, 3}
		}
		step(fmt.Sprintf("MODIFY INDEX %d by key %d from %v, whole %v", n, key, row, whole), func() {
			by := m.by(key)
			if r := RowAt(by, n); r != nil {
				ChangeRow(m.typed, r, func(r *typedRow) {
					wa := row
					if !whole {
						wa.F_k = r.F_k
					}
					primary := m.compare()
					if m.kind == KindHashed {
						primary = func(a, b *typedRow) int { return cmp.Or(modelK(a, b), modelN(a, b)) }
					}
					PutRow(by, r, wa, primary)
				}, keys...)
			}
		}, func() error {
			_, err := TableModifyIndexBy(m.generic, key, n, genericRow(row), transporting)
			return err
		})
	case 14, 15:
		if n > m.typed.lines {
			return true
		}
		step(fmt.Sprintf("READ INDEX %d by key %d ASSIGNING", n, key), func() {
			m.refs = append(m.refs, RefRow(m.by(key), m.by(key).Lines()+1-n, m.lock()))
		}, func() error {
			if err := TableAccess(m.generic); err != nil {
				return err
			}
			rows := m.generic.keyRows(key)
			m.rows = append(m.rows, RefToRow(rows[len(rows)-int(n)]))
			return nil
		})
	case 16, 17, 18:
		if len(m.refs) == 0 {
			return true
		}
		i := rnd.IntN(len(m.refs))
		if a, b := m.refs[i].Bound(), m.rows[i].Bound(); a != b {
			m.t.Fatalf("a field symbol assigned %v, %v on the generic path", a, b)
		} else if !a {
			return true
		}
		path, at, v := "k", 0, any(row.F_k)
		if op < 18 {
			path, at, v = "n", 1, any(row.F_n+int32(rnd.IntN(4))*80)
		}
		late := rnd.IntN(4) == 0 // the value is worked out with the table between W and the write
		step(fmt.Sprintf("<f>-%s = %v", path, v), func() {
			p := m.refs[i].W(path)
			if late {
				m.typed.By(rnd.IntN(modelKeys) + 1).Lines()
			}
			if at == 0 {
				p.F_k = v.(string)
			} else {
				p.F_n = v.(int32)
			}
			m.refs[i].Written(path)
		}, func() error {
			c := m.rows[i].Component(at)
			if err := c.Writable(); err != nil {
				return err
			}
			if late {
				if err := TableAccess(m.generic); err != nil {
					return err
				}
			}
			return c.Store(v)
		})
		if goes && rnd.IntN(2) == 0 {
			return true // a key left for later
		}
	case 19:
		if rnd.IntN(8) != 0 {
			return true
		}
		step("CLEAR", m.typed.Clear, func() error { return ClearTable(m.generic) })
	case 20:
		if depth == 2 {
			return true
		}
		return m.loop(depth, key)
	}
	return goes && m.same(what)
}

// loop runs a LOOP by the key with random changes inside.
func (m *keyedModel) loop(depth, key int) bool {
	step := int32(1 - 2*m.rnd.IntN(2))
	by := m.by(key)
	a := by.StartLoop(m.session, 0, false, step, true, false)
	b, err := TableLoopBy(m.generic, key, LoopSpec{Step: step, HasStep: true})
	if err != nil {
		m.t.Fatal(err)
	}
	defer b.End()
	defer by.EndLoop(a)
	for pass := 0; pass < 30; pass++ {
		what := fmt.Sprintf("%v: pass %d of a LOOP by key %d, step %d", m.kind, pass, key, step)
		var x, y bool
		if !m.step(what, func() { x = a.Next(by.Lines(), 0, false) }, func() error {
			var err error
			y, err = b.Next(0, false)
			return err
		}) {
			return false
		}
		if x != y || x && (int(a.Current) != b.Current || !reflect.DeepEqual(genericRow(by.At(int(a.Current))), b.CurrentRow().Value)) {
			m.t.Fatalf("%s: %v at %d, want %v at %d", what, x, a.Current, y, b.Current)
		}
		if !x {
			break
		}
		for range m.rnd.IntN(3) {
			if !m.act(depth + 1) {
				return false
			}
		}
	}
	return true
}

// Tables with secondary keys of compiled code against those of the generic path, through random statements, loops by
// each key and writes through field symbols, each program up to its first runtime error.
func TestSecondaryKeysAgainstGeneric(t *testing.T) {
	rnd := rand.New(rand.NewPCG(5, 6))
	for program := range 1500 {
		m := newKeyedModel(t, rnd, []TableKind{KindStandard, KindSorted, KindHashed}[program%3])
		for range 200 {
			if !m.act(0) {
				break
			}
		}
	}
}

// A copy and a move keep the keys of the target and give the rows in the order of the source.
func TestSecondaryKeysCopied(t *testing.T) {
	m := newKeyedModel(t, nil, KindStandard)
	for i := range int32(3000) {
		m.typed.Append(typedRow{string(rune('a' + i%5)), i * 7 % 3001})
	}
	Sort(m.typed, func(r *typedRow) int32 { return r.F_n }, func(a, b *int32) int { return Order(*a, *b) })
	c := CopySlotTableOf(m.typed)
	moved := CopySlotTableOf(m.typed)
	moved.Clear()
	MoveSlotTableOf(moved, m.typed)
	for _, x := range []*SlotTableOf[typedRow]{c, moved} {
		x.By(1).Lines()
		mustCheck(t, "a copy", x)
		if got := x.By(1).At(1); got != (typedRow{"a", m.typed.lastOf("a")}) {
			t.Fatalf("the first row by k is %v", got)
		}
		if r, subrc, tabix := ReadSorted(x.By(2), func(r *typedRow) int { return Order(r.F_n, 6) }, nil, true); r == nil || r.F_n != 6 || subrc != 0 || tabix != 7 {
			t.Fatalf("READ by n: %v %d %d", r, subrc, tabix)
		}
		if r, subrc, _ := ReadHashed(x.By(3), &typedRow{"b", 7}, nil); r == nil || subrc != 0 {
			t.Fatal("READ by the hashed key")
		}
	}
}

func (t *SlotTableOf[R]) lastOf(k string) int32 {
	var n int32
	for _, r := range t.values() {
		if r := r.(typedRow); r.F_k == k {
			n = r.F_n
		}
	}
	return n
}

// The lock of a component keeps the parts of the secondary keys that lie in it, by key.
func TestLockSecondary(t *testing.T) {
	l := &Lock{Keys: []string{"a"}, Secondary: [][]string{{"s-x", "b"}, {"s"}, {"s-y-z"}}}
	want := &Lock{Secondary: [][]string{{"x"}, {""}, {"y-z"}}}
	if got := l.sub("s"); !reflect.DeepEqual(got, want) {
		t.Errorf("sub(s) is %v, want %v", got, want)
	}
	if got := l.sub("c"); got != nil {
		t.Errorf("sub(c) is %v", got)
	}
	if got := l.sub("a"); got != Constant {
		t.Errorf("sub(a) is %v", got)
	}
}
