package abap

// READ TABLE on the generic path: a row found by its line number, by the
// primary key or by a free key, then copied into a work area, in whole or in part, or only its line number given. The
// Find functions return the position of the row found, from 0, or -1, with sy-subrc and sy-tabix; TableReadInto
// takes the row found into the work area.

import "slices"

// ReadResult is what a search of READ TABLE gives: the position of the row found in the order of the table, from 0,
// whichever key it was searched by, or -1 where none is, and
// sy-subrc and sy-tabix.
type ReadResult struct {
	At    int
	Subrc int32
	Tabix int32
}

// notFound is a search without a row, sy-subrc 4 and sy-tabix tabix.
func notFound(tabix int32) ReadResult { return ReadResult{At: -1, Subrc: 4, Tabix: tabix} }

// atEnd is a binary search that reached the end of the table: sy-subrc 8 and sy-tabix the number of rows + 1.
func atEnd(t *Table) ReadResult { return ReadResult{At: -1, Subrc: 8, Tabix: int32(len(t.rows) + 1)} }

// found is the row at position at, sy-subrc 0 and sy-tabix its line number, 0 in a hashed table.
func found(t *Table, at int) ReadResult { return foundBy(t, 0, t.rows[at], at) }

// TableOperandStore converts an operand that specifies the row of READ TABLE, line_exists( ) or line_index( ), v of
// type from, to the type to of its component, or to i for a line number, as an assignment converts it. Only a table
// with rows converts it: an empty one has no row whatever the operand holds, so it gives the initial value of to and no
// error, with which every search of the empty table ends as it does without a row. An arithmetic expression as the
// operand is calculated before, also for an empty table.
func TableOperandStore(t *Table, from Type, v any, to Type) (any, error) {
	if len(t.rows) == 0 {
		return Initial(to), nil
	}
	return StatementStore(from, v, to)
}

// TableFindIndex is READ TABLE t INDEX n: row n, or sy-subrc 4 and sy-tabix 0 where there is none.
func TableFindIndex(t *Table, n int32) ReadResult { return TableFindIndexBy(t, 0, n) }

// TableFindIndexBy is READ TABLE t INDEX n USING KEY key: the row with the line number n in the index of the key,
// which is sy-tabix.
func TableFindIndexBy(t *Table, key int, n int32) ReadResult {
	rows := t.keyRows(key)
	if n < 1 || int64(n) > int64(len(rows)) {
		return notFound(0)
	}
	return foundBy(t, key, rows[n-1], int(n-1))
}

// TableFindKey is READ TABLE t WITH TABLE KEY: values holds the values of the primary key's components, in the order of
// the key definition, each of its component's type. A standard table is searched from its first row, a sorted table by
// its key, sy-subrc 4 and sy-tabix the line number the key belongs at where it holds no such row, 8 and the number of
// rows + 1 where every key is smaller; a hashed table by its hash, sy-subrc 4 and sy-tabix 0 where it has no such row.
// A standard table with an empty key gives its first row.
func TableFindKey(t *Table, values []any) ReadResult { return TableFindKeyBy(t, 0, values) }

// TableFindKeyBy is READ TABLE t WITH TABLE KEY name COMPONENTS …: TableFindKey with the values of the components of
// that key. A sorted secondary key is searched as a sorted table by its primary key, in the order of its index, whose
// line number is sy-tabix; a hashed one as a hashed table.
func TableFindKeyBy(t *Table, key int, values []any) ReadResult {
	row, k := t.typ.Row, t.typ.KeyByNumber(key)
	cmp := func(r *Row) int { return compareKeyValues(row, k, r.Value, values) }
	switch k.Access {
	case AccessSorted:
		rows := t.keyRows(key)
		at, ok := slices.BinarySearchFunc(rows, 0, func(r *Row, _ int) int { return cmp(r) })
		switch {
		case at == len(rows):
			return atEnd(t)
		case !ok:
			return notFound(int32(at + 1))
		}
		return foundBy(t, key, rows[at], at)
	case AccessHashed:
		r, ok := t.keyHash(key)[encodeKeyValues(row, k, values)]
		if !ok {
			return notFound(0)
		}
		return foundHashed(t, r)
	}
	at := slices.IndexFunc(t.rows, func(r *Row) bool { return cmp(r) == 0 })
	if at < 0 {
		return notFound(0)
	}
	return found(t, at)
}

// TableFindFrom is READ TABLE t FROM wa: TableFindKey with the values of wa's key components, wa a value of the row
// type.
func TableFindFrom(t *Table, wa any) ReadResult { return TableFindFromBy(t, 0, wa) }

// TableFindFromBy is READ TABLE t FROM wa USING KEY key: TableFindKeyBy with the values of wa's components of that key.
func TableFindFromBy(t *Table, key int, wa any) ReadResult {
	k := t.typ.KeyByNumber(key)
	values := make([]any, len(k.Components))
	for i, path := range k.Components {
		_, values[i] = keyPart(t.typ.Row, wa, path)
	}
	return TableFindKeyBy(t, key, values)
}

// encodeKeyValues is encodeKey for the values of the key components.
func encodeKeyValues(row Type, k Key, key []any) string {
	var b []byte
	for i, path := range k.Components {
		t, _ := keyPart(row, Initial(row), path)
		b = encodeValue(b, t, key[i])
	}
	return string(b)
}

// FreeComponent is a component of a free key, WITH KEY comp = operand: the path of the component from the row
// (table_line the empty path) and, for a subfield comp+off(len) of a flat character-like component, its offset and
// length (Len 0 without a subfield).
type FreeComponent struct {
	Path     []int
	Off, Len int32
}

// TableFindWhere is READ TABLE t WHERE log_exp: the first row, in the order of the table, that the condition selects.
func TableFindWhere(t *Table, where Where) (ReadResult, error) { return TableFindWhereBy(t, 0, where) }

// TableFindWhereBy is READ TABLE t USING KEY key WHERE log_exp: the first row in the order of that key, sy-tabix its line
// number in the index of the key, 0 for a hashed key. Without a row sy-subrc is 4 and sy-tabix 0 for every kind of key.
// The rows behind the one found are not checked, so what the condition would raise for them is not raised.
func TableFindWhereBy(t *Table, key int, where Where) (ReadResult, error) {
	if err := TableAccess(t); err != nil {
		return notFound(0), err
	}
	for at, r := range t.keyRows(key) {
		ok, err := where(r.Value)
		if err != nil {
			return notFound(0), err
		}
		if ok {
			return foundBy(t, key, r, at), nil
		}
	}
	return notFound(0), nil
}

// FreeComponentType is the type of a component of a free key: that of the component, or of its subfield.
func FreeComponentType(row Type, c FreeComponent) Type {
	t, _ := keyPart(row, Initial(row), c.Path)
	if c.Len > 0 {
		st, _ := Substring(t, initialText(t), c.Off, c.Len, true)
		return st
	}
	return t
}

// initialText is the initial value of a flat character-like type, as a string.
func initialText(t Type) string { return Initial(t).(string) }

// freePart is the value of the component c of a row of type row: the component, or its subfield.
func freePart(row Type, v any, c FreeComponent) (Type, any) {
	t, x := keyPart(row, v, c.Path)
	if c.Len > 0 {
		return Substring(t, x.(string), c.Off, c.Len, true)
	}
	return t, x
}

// compareFree compares the components cs of a row with the values of the free key, in the order of cs.
func compareFree(row Type, v any, cs []FreeComponent, values []any) int {
	for i, c := range cs {
		t, x := freePart(row, v, c)
		if r := compareSame(t, x, values[i]); r != 0 {
			return r
		}
	}
	return 0
}

// TableFindFree is READ TABLE t WITH KEY c1 = v1 c2 = v2 … [BINARY SEARCH]: values holds the operands, each converted to
// the type of its component (FreeComponentType). The first row in the order of the table whose components equal the
// values is found; how it is searched, and the sy-subrc and sy-tabix of a search without a row, depend on the table:
//
//   - BINARY SEARCH on a standard table: a binary search by the components in the order given, as freeBinary does;
//   - a sorted table whose free key covers an initial part of its primary key (BINARY SEARCH adds nothing there): a
//     binary search by that part, then the rows of that part one after the other, as freeSorted does;
//   - a hashed table whose free key covers its whole primary key: its hash, then the other components of that one
//     row; sy-subrc 4 and sy-tabix 0 without a row;
//   - every other one row by row from the first; sy-subrc 4 and sy-tabix 0 without a row.
func TableFindFree(t *Table, cs []FreeComponent, values []any, binary bool) ReadResult {
	if binary && t.typ.Kind == KindStandard {
		return freeBinary(t, cs, values)
	}
	return TableFindFreeBy(t, 0, cs, values)
}

// TableFindFreeBy is READ TABLE t WITH KEY name COMPONENTS c1 = v1 …: TableFindFree by that key, a sorted secondary key
// as the primary key of a sorted table, in the order of its index, a hashed one as that of a hashed table. The free key
// names the first component of a sorted secondary key and every component of a hashed one, which the syntax check makes
// sure of.
func TableFindFreeBy(t *Table, key int, cs []FreeComponent, values []any) ReadResult {
	row, k := t.typ.Row, t.typ.KeyByNumber(key)
	match := func(r *Row) bool { return compareFree(row, r.Value, cs, values) == 0 }
	switch k.Access {
	case AccessSorted:
		if part := keyPrefix(k, cs); part > 0 {
			return freeSorted(t, key, cs, values, part)
		}
	case AccessHashed:
		if kv, ok := keyValues(k, cs, values); ok {
			r, ok := t.keyHash(key)[encodeKeyValues(row, k, kv)]
			if !ok || !match(r) {
				return notFound(0)
			}
			return foundHashed(t, r)
		}
	}
	at := slices.IndexFunc(t.rows, match)
	if at < 0 {
		return notFound(0)
	}
	return found(t, at)
}

// keyPrefix is the number of the first components of the key k that the free key cs names, each as a whole
// component: the length of the initial part of k the binary search of a sorted table uses.
func keyPrefix(k Key, cs []FreeComponent) int {
	n := 0
	for _, path := range k.Components {
		if !slices.ContainsFunc(cs, func(c FreeComponent) bool { return c.Len == 0 && slices.Equal(c.Path, path) }) {
			break
		}
		n++
	}
	return n
}

// keyValues is the values of the free key for the components of k, in the order of k, and whether the free key names
// every one of them as a whole component.
func keyValues(k Key, cs []FreeComponent, values []any) ([]any, bool) {
	key := make([]any, len(k.Components))
	for i, path := range k.Components {
		at := slices.IndexFunc(cs, func(c FreeComponent) bool { return c.Len == 0 && slices.Equal(c.Path, path) })
		if at < 0 {
			return nil, false
		}
		key[i] = values[at]
	}
	return key, true
}

// freeSorted is the search by a free key that names the first part components of the sorted key key, the primary key of
// a sorted table or a secondary one, in the order of that key, whose line numbers sy-tabix takes:
// the first row of that part by a binary search, then the rows of that part one after the other up to the first whose
// other components equal the free key's too. Without a row:
//
//   - every row's part is smaller: sy-subrc 8, sy-tabix the number of rows + 1;
//   - no row has the part: sy-subrc 4, sy-tabix the line number of the first row with a greater part;
//   - the rows of the part are the last row alone: sy-subrc 8, sy-tabix the number of rows + 1;
//   - otherwise sy-subrc 4, and sy-tabix the line number of the first row of the part where the part is the whole key,
//     -1 where it is not.
func freeSorted(t *Table, key int, cs []FreeComponent, values []any, part int) ReadResult {
	row, rows, components := t.typ.Row, t.keyRows(key), t.typ.KeyByNumber(key).Components
	prefix := Key{Components: components[:part]}
	pv := make([]any, part)
	for i, path := range prefix.Components {
		at := slices.IndexFunc(cs, func(c FreeComponent) bool { return c.Len == 0 && slices.Equal(c.Path, path) })
		pv[i] = values[at]
	}
	cmp := func(r *Row) int { return compareKeyValues(row, prefix, r.Value, pv) }
	lb, _ := slices.BinarySearchFunc(rows, 0, func(r *Row, _ int) int { return cmp(r) })
	n := len(rows)
	switch {
	case lb == n:
		return atEnd(t)
	case cmp(rows[lb]) != 0:
		return notFound(int32(lb + 1))
	}
	for at := lb; at < n && cmp(rows[at]) == 0; at++ {
		if compareFree(row, rows[at].Value, cs, values) == 0 {
			return foundBy(t, key, rows[at], at)
		}
	}
	switch {
	case lb == n-1:
		return atEnd(t)
	case part == len(components):
		return notFound(int32(lb + 1))
	}
	return notFound(-1)
}

// freeBinary is BINARY SEARCH on a standard table, by the components of the free key in the order given: where the
// last row is smaller than the key, sy-subrc 8 and sy-tabix the number of rows + 1; otherwise a binary search from the
// whole table, which halves the rows from the middle row, (first + last) / 2, and goes on in the lower half where that
// row is not smaller than the key, keeping the last row equal to the key it meets. That row is found; without one,
// sy-subrc 4 and sy-tabix the line number of the row the search ended in front of. On a table sorted by the key this is
// its first row with the key, or where the key belongs; on one that is not, the search depends on the rows as this
// describes.
func freeBinary(t *Table, cs []FreeComponent, values []any) ReadResult {
	tt := t.typ
	n := len(t.rows)
	cmp := func(at int) int { return compareFree(tt.Row, t.rows[at].Value, cs, values) }
	if n == 0 || cmp(n-1) < 0 {
		return atEnd(t)
	}
	lo, hi, hit := 0, n-1, -1
	for lo <= hi {
		mid := (lo + hi) / 2
		if c := cmp(mid); c < 0 {
			lo = mid + 1
		} else {
			if c == 0 {
				hit = mid
			}
			hi = mid - 1
		}
	}
	if hit >= 0 {
		return found(t, hit)
	}
	return notFound(int32(lo + 1))
}

// ReadComponent is a component of COMPARING or TRANSPORTING: a path from the row (table_line the empty path) and, for a
// subfield comp+off(len), its offset and length (Len 0 without one).
type ReadComponent = FreeComponent

// ReadInto is how READ TABLE … INTO wa takes the row: Comparing, the components compared with those of wa before
// anything is taken, CompareAll for COMPARING ALL FIELDS; Transporting, the components taken, nil for the whole row
// (also TRANSPORTING ALL FIELDS).
type ReadInto struct {
	Comparing    []ReadComponent
	CompareAll   bool
	Transporting []ReadComponent
}

// TableReadInto takes the row r found by a READ TABLE into wa of type wt, and returns sy-subrc: 2 where a component
// named after COMPARING (every one for COMPARING ALL FIELDS) differs from wa's, 0 otherwise. The row is taken whatever
// the comparison gives: as a whole, copied where wa is compatible with the row type and converted otherwise (a
// conversion error ends the program, StatementStore), or the components named after TRANSPORTING only, wa then of the
// row type. It returns wa's new value.
func TableReadInto(t *Table, res ReadResult, wt Type, wa any, into ReadInto) (any, int32, error) {
	if res.At < 0 {
		return wa, res.Subrc, nil
	}
	row := t.typ.Row
	v := t.rows[res.At].Value
	subrc := res.Subrc
	if into.CompareAll && compareSame(row, v, wa) != 0 {
		subrc = 2
	}
	for _, c := range into.Comparing {
		ct, x := freePart(row, v, c)
		_, y := freePart(row, wa, c)
		if compareSame(ct, x, y) != 0 {
			subrc = 2
		}
	}
	if into.Transporting == nil {
		r, err := TableRowFrom(row, v, wt)
		if err != nil {
			return wa, subrc, err
		}
		return r, subrc, nil
	}
	w := copyValue(wa)
	for _, c := range into.Transporting {
		w = transportPart(row, w, v, c)
	}
	return w, subrc, nil
}

// transportPart is w with its component c set to that of the row v, both of type row.
func transportPart(row Type, w, v any, c ReadComponent) any {
	ct, x := keyPart(row, v, c.Path)
	if c.Len > 0 {
		_, y := keyPart(row, w, c.Path)
		ys, xs := y.(string), x.(string)
		u := unitWidth(ct.Kind)
		x = ys[:int(c.Off)*u] + xs[int(c.Off)*u:int(c.Off+c.Len)*u] + ys[int(c.Off+c.Len)*u:]
	}
	if len(c.Path) == 0 {
		return copyValue(x)
	}
	_, parent := keyPart(row, w, c.Path[:len(c.Path)-1])
	parent.(Struct)[c.Path[len(c.Path)-1]] = copyValue(x)
	return w
}
