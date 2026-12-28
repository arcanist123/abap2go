package abap

// Groups in compiled code, what table_group.go does on the generic path.
// The compiler runs the LOOP over the rows as any other, with the key evaluated in its body and given to Groups.Add;
// then it starts the loop over the groups (StartGroups), whose body runs once per group. A member of a group is kept by
// its position in the order the loop read the table by. The positions hold until the loop ends: the table takes and
// loses no row as long as the groups have members (loopList.unlocked).

import "slices"

// Groups is the groups of a LOOP … GROUP BY: K is the type of the key, H a Go value of a key that is equal exactly
// where the keys are.
type Groups[K any, H comparable] struct {
	hash   func(*K) H
	found  map[H]int32
	groups []keyGroup[K]
	// rows is the position of each row read, counting from 1, and of the group it is in, for groups with members;
	// Finish puts them into members, those of a group next to each other.
	rows, of []int32
	members  []int32
	keep     bool
	at       int
}

// keyGroup is a group: its key, the value the first row read gives it; its number by that row, from 1; the number of
// its rows; and where its members begin in those of all groups.
type keyGroup[K any] struct {
	key    K
	number int32
	size   int32
	from   int32
}

// NewGroups is no group yet, hash the Go value of a key; members is false for WITHOUT MEMBERS.
func NewGroups[K any, H comparable](hash func(*K) H, members bool) *Groups[K, H] {
	return &Groups[K, H]{hash: hash, found: map[H]int32{}, keep: members}
}

// Add puts the row at position row into the group with the key *key, a new one where no row before had it.
func (g *Groups[K, H]) Add(key *K, row int32) {
	h := g.hash(key)
	n, ok := g.found[h]
	if !ok {
		n = int32(len(g.groups))
		g.found[h] = n
		g.groups = append(g.groups, keyGroup[K]{key: *key, number: n + 1})
	}
	g.groups[n].size++
	if g.keep {
		g.rows = append(g.rows, row)
		g.of = append(g.of, n)
	}
}

// Finish ends the reading of the rows: the members of each group in ascending order of their positions, whichever way
// the loop ran; set, unless nil, writes GROUP SIZE and GROUP INDEX into a key; compare, unless nil, is the order of the
// keys that ASCENDING, or with descending DESCENDING, gives the groups, otherwise they stay in that of the first row of
// each.
func (g *Groups[K, H]) Finish(set func(key *K, size, number int32), compare func(a, b *K) int, descending bool) {
	g.found = nil
	if g.keep {
		g.members = make([]int32, len(g.rows))
		next := make([]int32, len(g.groups))
		from := int32(0)
		for n := range g.groups {
			g.groups[n].from, next[n] = from, from
			from += g.groups[n].size
		}
		last := len(g.rows) - 1
		backwards := last > 0 && g.rows[0] > g.rows[last]
		for i := range g.rows {
			if backwards {
				i = last - i
			}
			n := g.of[i]
			g.members[next[n]] = g.rows[i]
			next[n]++
		}
		g.rows, g.of = nil, nil
	}
	if set != nil {
		for n := range g.groups {
			x := &g.groups[n]
			set(&x.key, x.size, x.number)
		}
	}
	if compare != nil {
		slices.SortStableFunc(g.groups, func(a, b keyGroup[K]) int {
			if descending {
				return compare(&b.key, &a.key)
			}
			return compare(&a.key, &b.key)
		})
	}
}

// FinishText is Finish for an order AS TEXT: text gives the
// sort keys of the components of a key that compare as text (TextKey), once per group; compare is the order of two
// keys with those sort keys.
func FinishText[K any, H comparable, S any](g *Groups[K, H], set func(key *K, size, number int32), text func(key *K) S,
	compare func(a, b *K, x, y *S) int, descending bool) {
	g.Finish(set, nil, false)
	keys := make([]S, len(g.groups))
	order := make([]int32, len(g.groups))
	for n := range g.groups {
		keys[n] = text(&g.groups[n].key)
		order[n] = int32(n)
	}
	slices.SortStableFunc(order, func(i, j int32) int {
		if descending {
			i, j = j, i
		}
		return compare(&g.groups[i].key, &g.groups[j].key, &keys[i], &keys[j])
	})
	groups := make([]keyGroup[K], len(order))
	for i, n := range order {
		groups[i] = g.groups[n]
	}
	g.groups = groups
}

// Next moves the loop over the groups to the next one and reports whether there is one.
func (g *Groups[K, H]) Next() bool {
	if g.at >= len(g.groups) {
		return false
	}
	g.at++
	return true
}

// Pass is the number of the pass, sy-tabix where the loop binds the key of the group.
func (g *Groups[K, H]) Pass() int32 { return int32(g.at) }

// Key is the key of the current group.
func (g *Groups[K, H]) Key() *K { return &g.groups[g.at-1].key }

// First is the position of the first member of the current group, which represents it where the loop binds no key.
func (g *Groups[K, H]) First() int32 { return g.members[g.groups[g.at-1].from] }

// Members is the members of the current group, for LOOP AT GROUP.
func (g *Groups[K, H]) Members() *Members {
	x := &g.groups[g.at-1]
	return &Members{rows: g.members[x.from : x.from+x.size]}
}

// Subrc is sy-subrc behind the loop over the groups: 0 where there was a group, 4 otherwise.
func (g *Groups[K, H]) Subrc() int32 {
	if len(g.groups) == 0 {
		return 4
	}
	return 0
}

// Members is a LOOP AT GROUP: Current is the position of its current row in the order the table was read by.
type Members struct {
	Current int32
	rows    []int32
}

// Again is a loop over the same members from the first one on, for FOR … IN GROUP, which may run in a function that
// does not see the groups.
func (m *Members) Again() *Members { return &Members{rows: m.rows} }

// Next moves the loop to the next member and reports whether there is one, for a loop without WHERE.
func (m *Members) Next() bool {
	if len(m.rows) == 0 {
		return false
	}
	m.Current, m.rows = m.rows[0], m.rows[1:]
	return true
}

// nextMember is Next for a loop with WHERE over the rows row(i), counting from 0: a member the condition where does not
// select is skipped. An exception of the condition ends the program with its runtime error.
func nextMember[R any](row func(i int32) *R, m *Members, where func(*R) bool) bool {
	defer conditionFailed()
	for m.Next() {
		if where(row(m.Current - 1)) {
			return true
		}
	}
	return false
}

// NextMember is nextMember over the rows of t.
func (t *TableOf[R]) NextMember(m *Members, where func(*R) bool) bool {
	return nextMember(t.row, m, where)
}
func (t *SlotTableOf[R]) NextMember(m *Members, where func(*R) bool) bool {
	return nextMember(t.row, m, where)
}
func (k *keyIndex[R]) NextMember(m *Members, where func(*R) bool) bool {
	return nextMember(k.row, m, where)
}

// startGroups starts the loop over groups with members of the rows of the table of ls: until it ends, the table is
// locked. leave runs as the loop ends, also by an EXIT or an exception the procedure catches, but not where a RETURN or an
// exception leaves the procedure: the target keeps the key then. nil for nothing to do.
func (ls *loopList) startGroups(s *Session, leave func()) *TabLoop {
	l := s.newLoop()
	*l = TabLoop{grouped: true, leave: leave, outer: ls.live(), session: s, depth: len(s.loops) - 1, tabix: s.Sy.Tabix}
	ls.inner = l
	return l
}

// StartGroups starts the loop over groups with members of rows of t (loopList.startGroups); TabLoop.End ends it.
func (t *TableOf[R]) StartGroups(s *Session, leave func()) *TabLoop {
	return t.loops.startGroups(s, leave)
}
func (t *SlotTableOf[R]) StartGroups(s *Session, leave func()) *TabLoop {
	return t.loops.startGroups(s, leave)
}
func (k *keyIndex[R]) StartGroups(s *Session, leave func()) *TabLoop {
	return k.loops.startGroups(s, leave)
}

// StartGroups starts a loop over groups that locks no table: one WITHOUT MEMBERS, one over the members of another group,
// whose loop has the table locked, and LOOP AT GROUP.
func (s *Session) StartGroups(leave func()) *TabLoop {
	l := s.newLoop()
	*l = TabLoop{leave: leave, session: s, depth: len(s.loops) - 1, tabix: s.Sy.Tabix}
	return l
}

// In reports whether the loop over groups l runs: the key of a group is a data object only as long as it does, so a
// reference to it is freed behind the loop (RefOf.Row).
func (l *TabLoop) In() bool { return !l.ended }

// Return ends the loop over groups l as a RETURN leaves it.
func (l *TabLoop) Return() {
	l.leave = nil
	l.End()
}

// Loops is the number of loops that run, and LeaveLoops, deferred in a procedure with a loop over groups with what
// Loops was as it started, lets the targets of its loops over groups keep their keys where an exception leaves it.
func (s *Session) Loops() int { return len(s.loops) }

func (s *Session) LeaveLoops(from int) {
	for _, l := range s.loops[min(from, len(s.loops)):] {
		l.leave = nil
	}
}

// unlocked is the check of a statement that inserts or deletes rows of the table of ls: TABLE_ILLEGAL_STATEMENT as long
// as a loop over groups of its rows runs that have their members, also by a secondary key.
func (ls *loopList) unlocked() {
	if ls.inner == nil && ls.secondary == nil {
		return
	}
	ls.checkUnlocked()
	for _, k := range ls.secondary {
		k.checkUnlocked()
	}
}

func (ls *loopList) checkUnlocked() {
	for l := ls.live(); l != nil; l = l.outer {
		if l.grouped {
			panic(errIllegalStatement)
		}
	}
}

func (t *TableOf[R]) unlocked()     { t.loops.unlocked() }
func (t *SlotTableOf[R]) unlocked() { t.loops.unlocked() }
func (k *keyIndex[R]) unlocked()    { k.t.loops.unlocked() }

// GroupSymbolAssigned is ASSIGN to or UNASSIGN of a field symbol that a loop around the statement binds to the key of
// its group, GroupReferenceChanged a change of such a reference variable, and SumInGroups a SUM in the body of a loop
// over groups. They end the program.
func GroupSymbolAssigned()   { panic(errGroupFieldSymbol) }
func GroupReferenceChanged() { panic(errGroupReference) }
func SumInGroups()           { panic(errIllegalStatement) }
