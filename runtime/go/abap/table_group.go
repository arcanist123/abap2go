package abap

// Groups on the generic path: the rows a LOOP reads are put into groups
// by a key evaluated for each of them, and the body runs once per group. LOOP AT GROUP reads the members of a group,
// and can group them again.

import "slices"

// GroupSpec is what GROUP BY says behind the key: the type of the key; the positions of the components GROUP SIZE and
// GROUP INDEX in a structured one, from 1, 0 for none; the order of the groups, 1 for ASCENDING, -1 for DESCENDING and 0
// for that of the first row of each; whether that order is AS TEXT, which compares the components of type c and string
// by the order of texts; and WITHOUT MEMBERS.
type GroupSpec struct {
	Key            Type
	Size, Index    int
	Order          int
	AsText         bool
	WithoutMembers bool
}

// RowSource is where a grouping reads its rows: a LOOP over a table, or one over the members of a group.
type RowSource interface {
	CurrentRow() *Row
	Tabix() int32
}

// Grouping is the groups of a LOOP … GROUP BY, while the rows are read and while the body runs.
type Grouping struct {
	spec   GroupSpec
	rows   RowSource
	groups []*TableGroup
}

// TableGroup is a group: its key, the value the first row read gives it, and its members in ascending order of the
// index the loop runs by, whichever way it ran.
type TableGroup struct {
	key     any
	members []groupMember
}

// groupMember is a row of a group with sy-tabix of the loop that read it.
type groupMember struct {
	row   *Row
	tabix int32
}

var (
	errGroupFieldSymbol = &RuntimeError{Name: "ITAB_ILLEGAL_REG", Text: "the field symbol of a group was assigned in its loop"}
	errGroupReference   = &RuntimeError{Name: "MOVE_TO_LOOP_REF", Text: "the reference variable of a group was changed in its loop"}
)

// GroupRows starts the grouping of the rows that rows reads. The caller runs that loop to its end, with the target of
// the rows and sy-tabix set for each row, evaluates the key and gives it to Add; then it calls Groups. A key that fails
// ends the loop, and there is no group.
func GroupRows(rows RowSource, spec GroupSpec) *Grouping { return &Grouping{spec: spec, rows: rows} }

// Add puts the current row of the loop into the group with the key key, a value of the type of the key, which is a new
// one where no row before had it. The components GROUP SIZE and GROUP INDEX hold 0. Keys compare as those of tables.
func (g *Grouping) Add(key any) {
	m := groupMember{g.rows.CurrentRow(), g.rows.Tabix()}
	l, _ := g.rows.(*Loop)
	for _, x := range g.groups {
		if compareSame(g.spec.Key, x.key, key) != 0 {
			continue
		}
		if l != nil && l.step < 0 {
			x.members = slices.Insert(x.members, 0, m)
		} else {
			x.members = append(x.members, m)
		}
		return
	}
	g.groups = append(g.groups, &TableGroup{key: copyValue(key), members: []groupMember{m}})
}

// Groups ends the reading of the rows and gives the groups in the order the body runs for them, with GROUP SIZE and
// GROUP INDEX, the number a group has by its first row, in their keys. The loop over the table stays registered until
// the caller ends it, so that the table keeps its rows (Table.grouped); WITHOUT MEMBERS it ends here. The body runs with
// sy-subrc 0 at first; behind the loop sy-subrc is 0 where there was a group and 4 otherwise.
func (g *Grouping) Groups() []*TableGroup {
	if l, ok := g.rows.(*Loop); ok {
		l.grouped = true
		if g.spec.WithoutMembers {
			l.End()
		}
	}
	for i, x := range g.groups {
		if at := g.spec.Size; at > 0 {
			x.key.(Struct)[at-1] = int32(len(x.members))
		}
		if at := g.spec.Index; at > 0 {
			x.key.(Struct)[at-1] = int32(i + 1)
		}
	}
	if g.spec.Order != 0 {
		slices.SortStableFunc(g.groups, func(a, b *TableGroup) int { return g.spec.Order * g.compare(a.key, b.key) })
	}
	return g.groups
}

// compare is the order of two keys: that of their components one after the other, without GROUP SIZE and GROUP INDEX.
func (g *Grouping) compare(a, b any) int {
	if g.spec.Key.Kind != KindStruct {
		return g.compareComponent(g.spec.Key, a, b)
	}
	x, y := a.(Struct), b.(Struct)
	for i, c := range g.spec.Key.Struct.Components {
		if i+1 == g.spec.Size || i+1 == g.spec.Index {
			continue
		}
		if n := g.compareComponent(c.Type, x[i], y[i]); n != 0 {
			return n
		}
	}
	return 0
}

// compareComponent compares a key or a component of one: as text where the order is AS TEXT and it is of type c or
// string.
func (g *Grouping) compareComponent(t Type, a, b any) int {
	if g.spec.AsText && (t.Kind == KindC || t.Kind == KindString) {
		return CompareAsText(a.(string), b.(string))
	}
	return compareSame(t, a, b)
}

// Key is a copy of the key of the group, for INTO.
func (x *TableGroup) Key() any { return copyValue(x.key) }

// KeyRef points at the key of the group, which cannot be written, for ASSIGNING and REFERENCE INTO.
func (x *TableGroup) KeyRef() DataRef { return RefToVariable(&x.key, true) }

// CurrentRow is the first member, which a group without a key binding gives the target of the rows.
func (x *TableGroup) CurrentRow() *Row { return x.members[0].row }

// Tabix is sy-tabix of the first member. With a key binding sy-tabix counts the groups instead.
func (x *TableGroup) Tabix() int32 { return x.members[0].tabix }

// MemberLoop is LOOP AT GROUP over the members of a group that the WHERE condition selects, nil for every one. sy-subrc
// behind it is 0, also where it read no row.
type MemberLoop struct {
	group *TableGroup
	where Where
	at    int
}

// Members starts LOOP AT GROUP.
func (x *TableGroup) Members(where Where) *MemberLoop {
	return &MemberLoop{group: x, where: where}
}

// Next moves the loop to the next member and reports whether there is one.
func (m *MemberLoop) Next() (bool, error) {
	for m.at < len(m.group.members) {
		m.at++
		if m.where == nil {
			return true, nil
		}
		if ok, err := m.where(m.CurrentRow().Value); ok || err != nil {
			return ok, err
		}
	}
	return false, nil
}

// CurrentRow is the current member itself, with what the table holds in it now.
func (m *MemberLoop) CurrentRow() *Row { return m.group.members[m.at-1].row }

// Tabix is sy-tabix in a pass: that of the row in the loop over the table, 0 for a hashed key.
func (m *MemberLoop) Tabix() int32 { return m.group.members[m.at-1].tabix }

// GroupKeyInto is INTO of a key, v of type from, for a target of type to: the value itself for a compatible one, a
// structure component by component, anything else converted, where a value that does not convert ends the program.
func GroupKeyInto(from Type, v any, to Type) (any, error) {
	if Compatible(from, to) {
		return copyValue(v), nil
	}
	if from.Kind != KindStruct || to.Kind != KindStruct {
		return StatementStore(from, v, to)
	}
	out := make(Struct, len(to.Struct.Components))
	for i, c := range to.Struct.Components {
		x, err := GroupKeyInto(from.Struct.Components[i].Type, v.(Struct)[i], c.Type)
		if err != nil {
			return nil, err
		}
		out[i] = x
	}
	return out, nil
}

// grouped is the runtime error of a statement that inserts or deletes rows of t, TABLE_ILLEGAL_STATEMENT, where the
// groups of a LOOP over it keep their members, nil otherwise.
func (t *Table) grouped() error {
	if slices.ContainsFunc(t.loops, func(l *Loop) bool { return l.grouped }) {
		return errIllegalStatement
	}
	return nil
}
