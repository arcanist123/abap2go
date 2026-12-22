package abap

// READ TABLE in compiled code, on both forms of a table (Tab): the search
// of the row, as the generic path's Find functions do it (table_read.go). Each Read function returns the row found, a
// pointer into the table that the compiled code copies from at once, or nil, with sy-subrc and sy-tabix. The values
// that a search compares with are those of a row of the row type, the key row, which the compiled code fills with the
// operands converted to their components; a match or part function compares a row with it.

// ReadIndex is READ TABLE t INDEX n: row n, or sy-subrc 4 and sy-tabix 0 where there is none.
func ReadIndex[R any](t Tab[R], n int32) (*R, int32, int32) {
	if n < 1 || n > t.Lines() {
		return nil, 4, 0
	}
	return t.row(n - 1), 0, n
}

// ReadLinear is the search of the rows one by one from the first: the first row for which match holds, every row for
// a nil match (a standard table by its empty key), or sy-subrc 4 and sy-tabix 0. sy-tabix of a row found is its line
// number, 0 in a hashed table.
func ReadLinear[R any](t Tab[R], match func(*R) bool, hashed bool) (*R, int32, int32) {
	n := t.Lines()
	for i := range n {
		r := t.row(i)
		if match == nil || match(r) {
			if hashed {
				return r, 0, 0
			}
			return r, 0, i + 1
		}
	}
	return nil, 4, 0
}

// ReadSorted is the search of a sorted table by its key or by an initial part of it (freeSorted on the generic path):
// part compares a row's part with the key row's, match the other components of a free key (nil for none), whole tells
// whether the part is the whole key. The first row of the part by a binary search, then the rows of the part one after
// the other up to the first that match takes. Without a row:
//
//   - every row's part is smaller: sy-subrc 8, sy-tabix the number of rows + 1;
//   - no row has the part: sy-subrc 4, sy-tabix the line number of the first row with a greater part;
//   - the rows of the part are the last row alone: sy-subrc 8, sy-tabix the number of rows + 1;
//   - otherwise sy-subrc 4, and sy-tabix the line number of the first row of the part where it is the whole key, -1
//     where it is not.
func ReadSorted[R any](t Tab[R], part func(*R) int, match func(*R) bool, whole bool) (*R, int32, int32) {
	n := t.Lines()
	lo, hi := int32(0), n
	for lo < hi {
		mid := int32(uint32(lo+hi) >> 1)
		if part(t.row(mid)) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	switch {
	case lo == n:
		return nil, 8, n + 1
	case part(t.row(lo)) != 0:
		return nil, 4, lo + 1
	}
	for at := lo; at < n; at++ {
		r := t.row(at)
		if at > lo && part(r) != 0 {
			break
		}
		if match == nil || match(r) {
			return r, 0, at + 1
		}
	}
	switch {
	case lo == n-1:
		return nil, 8, n + 1
	case whole:
		return nil, 4, lo + 1
	}
	return nil, 4, -1
}

// ReadSortedWhere is READ TABLE ... WHERE on a sorted table whose condition gives an initial part of the key: part compares
// a row's part with the key row's, match is the whole condition. The first row of the part by a binary search, then the
// rows of the part up to the first that match takes; without one sy-subrc 4 and sy-tabix 0, as for the search row by row.
func ReadSortedWhere[R any](t Tab[R], part func(*R) int, match func(*R) bool) (*R, int32, int32) {
	n := t.Lines()
	lo, hi := int32(0), n
	for lo < hi {
		mid := int32(uint32(lo+hi) >> 1)
		if part(t.row(mid)) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	for at := lo; at < n; at++ {
		r := t.row(at)
		if part(r) != 0 {
			break
		}
		if match(r) {
			return r, 0, at + 1
		}
	}
	return nil, 4, 0
}

// hashedTab is a hashed table, or a table in the order of a hashed secondary key: hashed is the row whose key is that of
// key, nil for none.
type hashedTab[R any] interface{ hashed(key *R) *R }

func (t *SlotTableOf[R]) hashed(key *R) *R {
	if t.Lines() == 0 {
		return nil
	}
	if s, ok := t.hash.find(key); ok {
		return t.slot(s)
	}
	return nil
}

// ReadHashed is the search of a hashed table, or by a hashed secondary key, by its hash, key the key row; match the other components of a free key,
// nil for none. sy-tabix is 0; sy-subrc 4 without a row.
func ReadHashed[R any](t hashedTab[R], key *R, match func(*R) bool) (*R, int32, int32) {
	r := t.hashed(key)
	if r == nil || match != nil && !match(r) {
		return nil, 4, 0
	}
	return r, 0, 0
}

// ReadBinary is BINARY SEARCH on a standard table (freeBinary on the generic path), compare comparing a row with the
// key row by the components of the free key in the order written: where the last row is smaller, sy-subrc 8 and
// sy-tabix the number of rows + 1; otherwise a binary search from the whole table that halves it at its middle row,
// (first + last) / 2, goes on behind a smaller row and in front of any other, and keeps the last equal row it meets.
// That row is found; without one, sy-subrc 4 and sy-tabix the line number of the row the search ended in front of.
func ReadBinary[R any](t Tab[R], compare func(*R) int) (*R, int32, int32) {
	n := t.Lines()
	if n == 0 || compare(t.row(n-1)) < 0 {
		return nil, 8, n + 1
	}
	lo, hi, hit := int32(0), n-1, int32(-1)
	for lo <= hi {
		mid := (lo + hi) / 2
		if c := compare(t.row(mid)); c < 0 {
			lo = mid + 1
		} else {
			if c == 0 {
				hit = mid
			}
			hi = mid - 1
		}
	}
	if hit >= 0 {
		return t.row(hit), 0, hit + 1
	}
	return nil, 4, lo + 1
}

// ExistingRow is the row of a table expression, r what its search found:
// CX_SY_ITAB_LINE_NOT_FOUND where it found none.
func ExistingRow[R any](r *R) *R {
	if r == nil {
		Raise(CxItabLineNotFound, nil)
	}
	return r
}
