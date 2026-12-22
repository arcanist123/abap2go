package abap

// The lookup form of the component operator CORRESPONDING on the generic path:
// CORRESPONDING type( itab FROM lookup_tab USING … ) assigns to every row of a table the components of the row
// of another table that a key finds.

import "slices"

// LookupPair is an element of USING: the component Key of the key of the lookup table and the component Row of the
// table changed that gives its value.
type LookupPair struct{ Key, Row FreeComponent }

// CorrespondingLookup assigns to every row of t the components of the first row of by, in the order of the key with
// number key, whose components equal those of the row that using names; a row none is found for stays as it is. The
// components are assigned as c says, nested tables row by row. The rows stay the rows they are: field symbols, data
// references and the positions of LOOPs over t are kept. Behind the last row, and behind a row whose conversion raises
// an exception, t is put into the order of its keys again (rearranged). by may not be t.
func CorrespondingLookup(t, by *Table, key int, using []LookupPair, c *Correspondence) error {
	if t == by {
		return errCorrespondingSelf
	}
	row, other := t.typ.Row, by.typ.Row
	rows := by.keyRows(key)
	var failed error
	for _, r := range t.rows {
		at := slices.IndexFunc(rows, func(f *Row) bool {
			for _, p := range using {
				ct, x := freePart(other, f.Value, p.Key)
				_, y := freePart(row, r.Value, p.Row)
				if compareSame(ct, x, y) != 0 {
					return false
				}
			}
			return true
		})
		if at < 0 {
			continue
		}
		if failed = correspondingStruct(other, rows[at].Value, row, RefToVariable(&r.Value, false), c, false); failed != nil {
			break
		}
	}
	if err := t.rearranged(); err != nil {
		return err
	}
	return failed
}

// rearranged puts t into the order of its keys behind a change of any components of its rows: the rows of a sorted
// table by its key, those of an equal key in the order they had, and every index built again. Two rows of the same
// unique key end the program.
func (t *Table) rearranged() error {
	tt := t.typ
	switch tt.Kind {
	case KindSorted:
		compare := func(a, b *Row) int { return compareRows(tt.Row, tt.Primary, a.Value, b.Value) }
		slices.SortStableFunc(t.rows, compare)
		for i := 1; tt.Primary.Unique && i < len(t.rows); i++ {
			if compare(t.rows[i-1], t.rows[i]) == 0 {
				return errDuplicateKey
			}
		}
	case KindHashed:
		clear(t.hash)
		for _, r := range t.rows {
			t.hash[encodeKey(tt.Row, tt.Primary, r.Value)] = r
		}
		if len(t.hash) < len(t.rows) {
			return errDuplicateKey
		}
	}
	for i := range tt.Secondary {
		t.markStale(i)
	}
	return TableAccess(t)
}
