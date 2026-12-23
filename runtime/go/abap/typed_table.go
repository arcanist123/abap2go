package abap

// What the two forms of a table of compiled code share: the operations on
// whole tables, written once for both.

// Tab is a table of compiled code of either form, rows next to each other (TableOf) or in slots (SlotTableOf).
type Tab[R any] interface {
	Lines() int32
	At(i int) R
	Clear()
	// Delete is DELETE t INDEX n (TableOf.Delete).
	Delete(n int32) (int32, error)
	// row is the place of row i, counting from 0.
	row(i int32) *R
	// insertAt puts row, which the table then owns, in front of row i, counting from 0, of a standard or a sorted
	// table; i of Lines() appends it.
	insertAt(i int32, row R)
	// single is the check of the unique secondary keys for a single row that goes in next, and adding what COLLECT does
	// to them around the sums (typed_key.go).
	single(row *R)
	adding(p *R) func()
	// copyRow is a copy of a row that shares no table with it.
	copyRow(row R) R
	// endRow ends the rows of the tables that a row about to be deleted or written over holds (typed_end.go).
	endRow(p *R)
	written(p, by *R) bool
	// insertBlock puts rows the table then owns into it as a block (TableOf.insertBlock).
	insertBlock(rows []R, compare func(a, b *R) int, unique bool) error
	// insertDistinct puts a row in unless it is a duplicate (typed_corresponding.go).
	insertDistinct(row R, compare func(a, b *R) int, unique bool)
	// rearranged puts the table in the order of its keys behind a change of any components of its rows (typed_lookup.go).
	rearranged(compare func(a, b *R) int, unique bool)
	// removeRows deletes the rows at the positions gone, counting from 0 in ascending order (typed_change.go).
	removeRows(gone []int32)
	// collecting is the COLLECT index of a standard table (collectIndex), which every change of the rows other than
	// COLLECT drops, as does every way to a row that a write could go through.
	collecting() *collectIndex[R]
	// looping is the LOOPs over the table (typed_loop.go).
	looping() *loopList
	// unlocked ends the program where a loop over groups of the rows lets none in or out (typed_group.go).
	unlocked()
	// refAt is a field symbol or a reference to row i, counting from 0; refOf one to the row at p that a search has
	// just found.
	refAt(i int32) RefOf[R]
	refOf(p *R) RefOf[R]
	StartLoop(s *Session, from int32, hasFrom bool, step int32, hasStep bool, where bool) *TabLoop
	NextWhere(l *TabLoop, to int32, hasTo bool, where func(*R) bool) bool
	NextSorted(l *TabLoop, to int32, hasTo bool, part func(*R) int, where func(*R) bool) bool
	EndLoop(l *TabLoop)
	CurrentLine() int32
}

// ConvertRows is the move of src into dst, tables of row types that are not compatible:
// each row of src converted to a new row by convert, which starts from initial(), and the rows put into dst, cleared
// before, as a block. An exception of a conversion stops it: dst takes the rows converted before, and then the
// exception is raised again. A unique key that would hold a duplicate ends the program (ITAB_DUPLICATE_KEY).
func ConvertRows[R, S any](dst Tab[R], src Tab[S], initial func() R, convert func(row *R, src S),
	compare func(a, b *R) int, unique bool) {
	block := make([]R, 0, src.Lines())
	var failed any
	func() {
		defer func() { failed = recover() }()
		for k := range src.Lines() {
			row := initial()
			convert(&row, *src.row(k))
			block = append(block, row)
		}
	}()
	defer dst.looping().hold()()
	dst.Clear()
	if err := dst.insertBlock(block, compare, unique); err != nil {
		panic(err)
	}
	if failed != nil {
		panic(failed)
	}
}

// CompareTables compares two tables of compiled code whose rows compare:
// the one with more rows is the greater; with as many rows, the first pair of rows that differs, each table in its
// own order, decides. No row is compared where the numbers of rows differ.
func CompareTables[R, S any](a Tab[R], b Tab[S], compare func(a *R, b *S) int) int {
	if n, m := a.Lines(), b.Lines(); n != m {
		return cmpInt(int64(n), int64(m))
	}
	for k := range a.Lines() {
		if r := compare(a.row(k), b.row(k)); r != 0 {
			return r
		}
	}
	return 0
}

// DecfloatKey is the value of a decfloat16 or decfloat34 as a component of a hashed key: equal exactly where the
// values are, whatever their scale (1.0 and 1.00, 0 and -0 are one key).
func DecfloatKey(d Decfloat) string { return string(encodeValue(nil, TypeDecfloat34, d)) }
