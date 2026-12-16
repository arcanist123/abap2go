package abap

// Secondary keys on the generic path (docs/spec/secondary_keys.md): the use of a table key by a statement or an
// expression (USING KEY, WITH [TABLE] KEY name, KEY name), the indexes of the secondary keys brought up to date, and
// what a unique one does to a duplicate. A key of a table is given by its number: 0 for the primary key, i for the
// i-th secondary key of the type. The functions of the table statements that end in By take one; those without it are
// the same statement by the primary key.

import "slices"

// CxItabDuplicateKey is the class of the exception of a single row that gives a unique secondary key a duplicate.
const CxItabDuplicateKey = "CX_SY_ITAB_DUPLICATE_KEY"

var errItabDuplicateKey = &Exception{Class: CxItabDuplicateKey}

// KeyNumber is the number of the key called name, lower case, by its name or its alias, -1 where the type has none.
func (tt *TableType) KeyNumber(name string) int {
	if name == PrimaryKeyName || name == tt.Primary.Alias && name != "" {
		return 0
	}
	for i, k := range tt.Secondary {
		if name == k.Name || name == k.Alias && name != "" {
			return i + 1
		}
	}
	return -1
}

// KeyByNumber is the key of that number.
func (tt *TableType) KeyByNumber(key int) Key {
	if key == 0 {
		return tt.Primary
	}
	return tt.Secondary[key-1]
}

// keyRows is the rows in the order of the key: the order of the table for the primary key, the index of a secondary
// one, brought up to date.
func (t *Table) keyRows(key int) []*Row {
	if key == 0 {
		return t.rows
	}
	return t.SecondaryIndex(key - 1)
}

// keyHash is the hash index of a hashed key, brought up to date.
func (t *Table) keyHash(key int) map[string]*Row {
	if key == 0 {
		return t.hash
	}
	ix := t.secondary[key-1]
	if ix.stale {
		t.SecondaryIndex(key - 1)
	}
	return ix.hash
}

// position is the position of the row in the order of the table.
func (t *Table) position(r *Row) int { return slices.Index(t.rows, r) }

// foundBy is the row r found at position at of the order of the key: sy-tabix is its line number in the index of the
// key, 0 for a hashed key.
func foundBy(t *Table, key int, r *Row, at int) ReadResult {
	res := ReadResult{At: at}
	if key != 0 {
		res.At = t.position(r)
	}
	if t.typ.KeyByNumber(key).Access != AccessHashed {
		res.Tabix = int32(at + 1)
	}
	return res
}

// foundHashed is the row r found by the hash of a hashed key: sy-tabix 0.
func foundHashed(t *Table, r *Row) ReadResult { return ReadResult{At: t.position(r)} }

// touches reports whether a write at path from the row reaches a component of the key k: the component itself, a part
// of it or a structure that holds it.
func (k Key) touches(path []int) bool {
	return slices.ContainsFunc(k.Components, func(comp []int) bool {
		n := min(len(comp), len(path))
		return slices.Equal(comp[:n], path[:n])
	})
}

// inUse reports whether a LOOP by the secondary key i (from 0) runs over the table: the components of that key are
// read only then.
func (t *Table) inUse(i int) bool {
	return slices.ContainsFunc(t.loops, func(l *Loop) bool { return l.key == i+1 })
}

// markStale makes the index of the secondary key i (from 0) stale.
func (t *Table) markStale(i int) {
	ix := t.secondary[i]
	ix.stale, ix.sorted, ix.hash = true, nil, nil
}

// duplicate reports whether the row v would give a unique secondary key a duplicate with a row other than except.
func (t *Table) duplicate(v any, except *Row) bool {
	row := t.typ.Row
	for i, k := range t.typ.Secondary {
		if !k.Unique {
			continue
		}
		if k.Access == AccessHashed {
			if r, ok := t.keyHash(i + 1)[encodeKey(row, k, v)]; ok && r != except {
				return true
			}
			continue
		}
		rows := t.SecondaryIndex(i)
		at, ok := slices.BinarySearchFunc(rows, v, func(r *Row, v any) int { return compareRows(row, k, r.Value, v) })
		if ok && rows[at] != except {
			return true
		}
	}
	return false
}

// put is insertRow of a single row or of one of a block, with the error of a duplicate of a unique secondary key, which
// is not inserted, and that of a table whose rows are grouped.
func (t *Table) put(at int, v any, block bool) error {
	if err := t.grouped(); err != nil {
		return err
	}
	switch {
	case !t.duplicate(v, nil):
		t.insertRow(at, v)
		return nil
	case block:
		return errDuplicateKey
	}
	return errItabDuplicateKey
}

// TableAccess is what every access to a table does first, a statement or an expression that reads or changes it and
// the next pass of a LOOP over it: the index of a unique secondary key whose components were written through a field
// symbol or a data reference is brought up to date (delayed update), and where two rows have the same key by then the
// program ends with ITAB_DUPLICATE_KEY. IS INITIAL and the write through another field symbol or reference are no
// access.
func TableAccess(t *Table) error {
	for i, k := range t.typ.Secondary {
		if !k.Unique || !t.secondary[i].stale {
			continue
		}
		rows := t.SecondaryIndex(i)
		twice := len(rows) < len(t.rows) // a hash map holds one of two rows of a key
		for at := 1; !twice && k.Access == AccessSorted && at < len(rows); at++ {
			twice = compareRows(t.typ.Row, k, rows[at-1].Value, rows[at].Value) == 0
		}
		if twice {
			t.markStale(i)
			return errDuplicateKey
		}
	}
	return nil
}

// written marks the secondary keys stale that a write through r reached: a non-unique key until it is next used, a
// unique one until the next access to the table (TableAccess).
func (r DataRef) written() {
	if r.row == nil || r.row.table == nil {
		return
	}
	for i, k := range r.row.table.typ.Secondary {
		if k.touches(r.path) {
			r.row.table.markStale(i)
		}
	}
}
