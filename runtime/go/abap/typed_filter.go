package abap

// The constructor operator FILTER in compiled code (docs/spec/constructors.md, "FILTER"): the rows are selected here by
// a key of one of the tables, and go into the result as a block, as those of LINES OF do (typed_insert.go). What the
// compiled code gives for the condition:
//
//   - part orders a row of the table searched by the comparisons with an initial part of its sorted key: negative for a
//     row in front of those that meet them, 0 for one that does, positive for one behind;
//   - meets is the comparisons that part does not cover, nil for none;
//   - a hashed key is compared as a whole, with a key row.

// Selected is rows of a table, read as a table of their own until that table changes: the ones FILTER takes.
type Selected[R any] struct {
	Tab[R]             // the table they are in
	rows         []*R  // the rows, or nil for
	first, count int32 // count rows next to each other from row first on
}

func (s *Selected[R]) Lines() int32 {
	if s.rows != nil {
		return int32(len(s.rows))
	}
	return s.count
}

func (s *Selected[R]) row(i int32) *R {
	if s.rows != nil {
		return s.rows[i]
	}
	return s.Tab.row(s.first + i)
}

func (s *Selected[R]) At(i int) R { return *s.row(int32(i - 1)) }

// hashedRows is a table with a hashed key, or in the order of a hashed secondary key.
type hashedRows[R any] interface {
	Tab[R]
	hashed(key *R) *R
}

// partOf is the rows lo up to, not including, hi of t for which part is 0, all of them for a nil part. n is t.Lines(),
// which brings the index of a secondary key up to date.
func partOf[R any](t Tab[R], n int32, part func(*R) int) (lo, hi int32) {
	if part == nil {
		return 0, n
	}
	hi = n
	for lo < hi {
		mid := int32(uint32(lo+hi) >> 1)
		if part(t.row(mid)) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	first := lo
	hi = n
	for lo < hi {
		mid := int32(uint32(lo+hi) >> 1)
		if part(t.row(mid)) <= 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return first, hi
}

// FilterSorted is FILTER … WHERE by a sorted key, src the table in the order of that key.
func FilterSorted[R any](src Tab[R], except bool, part func(*R) int, meets func(*R) bool) *Selected[R] {
	n := src.Lines()
	lo, hi := partOf(src, n, part)
	if meets == nil && !except {
		return &Selected[R]{Tab: src, first: lo, count: hi - lo}
	}
	var rows []*R
	if except {
		rows = make([]*R, 0, n-(hi-lo))
		for i := range lo {
			rows = append(rows, src.row(i))
		}
	}
	if meets != nil {
		for i := lo; i < hi; i++ {
			if r := src.row(i); meets(r) != except {
				rows = append(rows, r)
			}
		}
	}
	if except {
		for i := hi; i < n; i++ {
			rows = append(rows, src.row(i))
		}
	}
	return &Selected[R]{Tab: src, rows: rows}
}

// FilterHashed is FILTER … WHERE by a hashed key, key the key row.
func FilterHashed[R any](src hashedRows[R], except bool, key *R) *Selected[R] {
	found := src.hashed(key)
	if !except {
		if found == nil {
			return &Selected[R]{Tab: src}
		}
		return &Selected[R]{Tab: src, rows: []*R{found}}
	}
	return selectRows(src, func(r *R) bool { return r != found })
}

// selectRows is the rows of src that take holds for, in their order.
func selectRows[R any](src Tab[R], take func(*R) bool) *Selected[R] {
	var rows []*R
	for i := range src.Lines() {
		if r := src.row(i); take(r) {
			rows = append(rows, r)
		}
	}
	return &Selected[R]{Tab: src, rows: rows}
}

// FilterBySorted is FILTER … IN by a sorted key of the filter table by: part and meets compare a row of it with one of
// src.
func FilterBySorted[R, F any](src Tab[R], by Tab[F], except bool, part func(f *F, r *R) int, meets func(f *F, r *R) bool) *Selected[R] {
	n := by.Lines()
	return selectRows(src, func(r *R) bool {
		lo, hi := int32(0), n
		if part != nil {
			// the first row of the part is enough where nothing else is compared
			for lo < hi {
				mid := int32(uint32(lo+hi) >> 1)
				if part(by.row(mid), r) < 0 {
					lo = mid + 1
				} else {
					hi = mid
				}
			}
		}
		for i := lo; i < n; i++ {
			f := by.row(i)
			if part != nil && part(f, r) != 0 {
				break
			}
			if meets == nil || meets(f, r) {
				return !except
			}
		}
		return except
	})
}

// FilterByHashed is FILTER … IN by the hashed key of the filter table by: fill sets its key components in a key row from
// a row of src.
func FilterByHashed[R, F any](src Tab[R], by hashedRows[F], except bool, initial func() F, fill func(f *F, r *R)) *Selected[R] {
	key := initial()
	return selectRows(src, func(r *R) bool {
		fill(&key, r)
		return (by.hashed(&key) != nil) != except
	})
}

// FilterSortedBy is FILTER … IN by a sorted key of src, the table in the order of that key: part and meets compare a
// row of it with one of the filter table by.
func FilterSortedBy[R, F any](src Tab[R], by Tab[F], except bool, part func(r *R, f *F) int, meets func(r *R, f *F) bool) *Selected[R] {
	n := src.Lines()
	taken := make([]bool, n)
	// without meets, how many more rows of by take row i than row i - 1
	starts := make([]int32, n+1)
	for k := range by.Lines() {
		f := by.row(k)
		lo, hi := int32(0), n
		if part != nil {
			lo, hi = partOf(src, n, func(r *R) int { return part(r, f) })
		}
		if meets == nil {
			starts[lo]++
			starts[hi]--
			continue
		}
		for i := lo; i < hi; i++ {
			if !taken[i] {
				taken[i] = meets(src.row(i), f)
			}
		}
	}
	var rows []*R
	var open int32
	for i := range n {
		open += starts[i]
		if (open > 0 || taken[i]) != except {
			rows = append(rows, src.row(i))
		}
	}
	return &Selected[R]{Tab: src, rows: rows}
}

// FilterHashedBy is FILTER … IN by a hashed key of src: fill sets its key components in a key row from a row of the
// filter table by.
func FilterHashedBy[R, F any](src hashedRows[R], by Tab[F], except bool, initial func() R, fill func(r *R, f *F)) *Selected[R] {
	key := initial()
	found := make(map[*R]struct{})
	for k := range by.Lines() {
		fill(&key, by.row(k))
		if r := src.hashed(&key); r != nil {
			found[r] = struct{}{}
		}
	}
	return selectRows(src, func(r *R) bool {
		_, ok := found[r]
		return ok != except
	})
}
