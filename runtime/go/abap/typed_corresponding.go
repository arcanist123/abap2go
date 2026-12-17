package abap

import "unsafe"

// The component operator CORRESPONDING in compiled code (docs/spec/corresponding.md, "The compiled form"): what it does
// that the moves of components and CorrespondingRows do not.

// CorrespondingMode is what the additions of CORRESPONDING and the place it is built in say about the rows.
type CorrespondingMode int

const (
	// CorrKeep keeps the rows of the target, which hold the value behind BASE, and adds the new ones.
	CorrKeep CorrespondingMode = 1 << iota
	// CorrBuilt is the table the operator itself builds, not a nested one: without CorrKeep no LOOP runs over it.
	CorrBuilt
	// CorrHeld is a target that took another value behind BASE: the loops over it keep their positions.
	CorrHeld
	// CorrCopied is an operand that is a copy of the target, which a LOOP … INTO may run over.
	CorrCopied
	// CorrMapped is a MAPPING or an EXCEPT, with which the operand is not the target itself.
	CorrMapped
	// CorrDiscard is DISCARDING DUPLICATES: the rows go in one by one, and a duplicate is left out.
	CorrDiscard
)

// BuildCorresponding is CORRESPONDING between tables of compiled code, built in dst: a row per row of src, in its order,
// each initial() given the components of its source row by assign, nil where the row types have none in common. The other
// parameters and what an exception of assign leaves are those of CorrespondingRows; with CorrDiscard the row it is raised
// in is the last one. A dst that is src itself, under another name, stays as it is.
func BuildCorresponding[R, S any](dst Tab[R], src Tab[S], mode CorrespondingMode, initial func() R,
	assign func(row *R, src S), compare func(a, b *R) int, unique bool) {
	if any(dst) == any(src) {
		if mode&CorrMapped != 0 {
			panic(errCorrespondingSelf)
		}
		return
	}
	if mode&CorrKeep == 0 {
		if mode&(CorrBuilt|CorrCopied) == CorrBuilt && dst.looping().live() != nil {
			panic(errTableFreeInLoop)
		}
		defer dst.looping().hold()()
		dst.Clear()
	} else if mode&CorrHeld != 0 {
		defer dst.looping().hold()()
	}
	if assign == nil {
		return
	}
	if mode&CorrDiscard == 0 {
		CorrespondingRows(dst, src, true, initial, assign, compare, unique)
		return
	}
	for k := range src.Lines() {
		distinctRow(dst, *src.row(k), initial(), assign, compare, unique)
	}
}

// distinctRow puts row into dst behind assign, also where that raises an exception, unless it is a duplicate.
func distinctRow[R, S any](dst Tab[R], src S, row R, assign func(row *R, src S), compare func(a, b *R) int, unique bool) {
	defer func() { dst.insertDistinct(row, compare, unique) }()
	assign(&row, src)
}

// insertDistinct puts row, which the table then owns, into t as INSERT … INTO TABLE does, or leaves it out where it
// would give a unique key, primary or secondary, a duplicate.
func (t *TableOf[R]) insertDistinct(row R, compare func(a, b *R) int, unique bool) {
	if compare == nil {
		t.Append(row)
		return
	}
	t.Insert(row, unique, compare)
}

func (t *SlotTableOf[R]) insertDistinct(row R, compare func(a, b *R) int, unique bool) {
	t.unlocked()
	t.access()
	if t.duplicate(&row) {
		return
	}
	if t.hash == nil && compare == nil {
		t.appendRow(row)
		return
	}
	t.insert(row, unique, compare, false)
}

func (k *keyIndex[R]) insertDistinct(R, func(a, b *R) int, bool) {
	panic("abap: an insert by a secondary key")
}

// CorrespondingSelf ends the program where the structures dst and src, of compatible types, are one data object, which
// CORRESPONDING with a mapping reads under another name than the target's.
func CorrespondingSelf[D, S any](dst *D, src *S) {
	if unsafe.Pointer(dst) == unsafe.Pointer(src) {
		panic(errCorrespondingSelf)
	}
}
