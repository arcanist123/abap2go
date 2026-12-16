package abap

// Control levels on the generic path (docs/spec/grouping.md, "Control levels"): AT FIRST, AT LAST, AT NEW comp and
// AT END OF comp in a LOOP over an internal table, and SUM. Whether a block runs depends on the rows of the table
// around the current one, in the order the loop runs in; what it does to the work area on the key of its level.

// LevelKey is the key of a control level: of the components of a row in their order, everything up to and including
// the one at Path, or the first Length characters or bytes of that one where Length is greater than 0. An empty Path
// is table_line, the whole row.
type LevelKey struct {
	Path   []int
	Length int
}

// loopLevel is the level a LOOP is in, from the AT whose block it entered up to the ENDAT behind a block that ran:
// its key, nil for AT FIRST and AT LAST.
type loopLevel struct{ key *LevelKey }

var (
	errSumNoTable    = &RuntimeError{Name: "SUM_NO_INTERNAL_TABLE", Text: "SUM outside a LOOP over an internal table"}
	errSumNotNumeric = &RuntimeError{Name: "ITAB_NON_NUMERIC_COMPONENT", Text: "SUM over rows with a component that is a table"}
	errLevelNoRow    = &RuntimeError{Name: "TABLE_LINE_NOT_EXISTING", Text: "SUM in a control level whose current row was deleted"}
)

// AtFirst reports whether the block of AT FIRST runs: the current row is the first of the table.
func (l *Loop) AtFirst() bool { return l.Current == 1 }

// AtLast reports whether the block of AT LAST runs: the current row is the last of the table.
func (l *Loop) AtLast() bool { return l.Current == len(l.table.keyRows(l.key)) }

// AtNew reports whether the block of AT NEW comp runs: the current row is the first, or the row in front of it has
// another key of the level. Rows that FROM, TO or WHERE leave out count like the others.
func (l *Loop) AtNew(k LevelKey) bool {
	rows := l.table.keyRows(l.key)
	if l.Current < 1 || l.Current > 1 && l.Current > len(rows) {
		return false
	}
	return l.Current == 1 || !k.equal(l.table.typ.Row, rows[l.Current-2].Value, rows[l.Current-1].Value)
}

// AtEndOf reports whether the block of AT END OF comp runs: the current row is the last, or the row behind it has
// another key of the level.
func (l *Loop) AtEndOf(k LevelKey) bool {
	rows := l.table.keyRows(l.key)
	if l.Current == len(rows) {
		return true
	}
	return l.Current >= 1 && l.Current < len(rows) && !k.equal(l.table.typ.Row, rows[l.Current-1].Value, rows[l.Current].Value)
}

// EnterLevel is the start of the block of an AT, k the key of its level and nil for AT FIRST and AT LAST. It returns
// what the work area wa of LOOP … INTO holds then, a value of the row type: the key as wa has it, behind it every
// character of a component of type c, n, d or t an asterisk and every other component initial. wa is nil for a loop
// without a work area, which only enters the level.
func (l *Loop) EnterLevel(k *LevelKey, wa any) any {
	l.level = &loopLevel{k}
	if wa == nil {
		return nil
	}
	if k == nil {
		return levelMask(l.table.typ.Row)
	}
	return k.mask(l.table.typ.Row, wa, k.Path)
}

// LeaveLevel is ENDAT behind a block that ran: the loop is in no level any more, also where the AT is inside the
// block of another one. It returns a copy of the current row for the work area, and false where there is none, which
// leaves the work area as it is.
func (l *Loop) LeaveLevel() (any, bool) {
	l.level = nil
	if l.Current < 1 || l.Current > len(l.table.keyRows(l.key)) {
		return nil, false
	}
	return l.Row(), true
}

// TableSum is SUM in the loop l, the innermost LOOP, with its work area wa, a value of the row type; it returns wa with
// the sums. l nil, no LOOP, ends the program with SUM_NO_INTERNAL_TABLE, and a
// loop that runs over groups with TABLE_ILLEGAL_STATEMENT. In no level and at AT FIRST and AT LAST the
// sums are those of all rows, for every numeric component; in no level an elementary wa stays as it is. At AT NEW and
// AT END OF they are those of the rows next to each other whose key of the level is the one wa has, from the first of
// them in front of the current row on, for the numeric components behind the key.
//
// The rows are added one after the other, each in the order of its components, as COLLECT adds them. A sum beyond
// its component's type raises CX_SY_ARITHMETIC_OVERFLOW and stops there, with wa as it is then.
func TableSum(l *Loop, wa any) (any, error) {
	if l == nil {
		return wa, errSumNoTable
	}
	if l.grouped {
		return wa, errIllegalStatement
	}
	row := l.table.typ.Row
	if l.level == nil && row.Kind != KindStruct {
		return wa, nil
	}
	var key *LevelKey
	if l.level != nil {
		key = l.level.key
	}
	paths, err := sumPaths(row, key)
	if err != nil {
		return wa, err
	}
	rows := l.table.keyRows(l.key)
	if key != nil {
		if rows, err = levelRows(l, rows, *key, wa); err != nil {
			return wa, err
		}
	}
	wa = copyValue(wa)
	for _, p := range paths {
		t, _ := keyPart(row, wa, p)
		wa = withPart(wa, p, Initial(t))
	}
	for _, r := range rows {
		for _, p := range paths {
			t, sum := keyPart(row, wa, p)
			_, v := keyPart(row, r.Value, p)
			s, err := collectAdd(t, sum, v)
			wa = withPart(wa, p, s)
			if err != nil {
				return wa, err
			}
		}
	}
	return wa, nil
}

// levelRows is the rows SUM adds in a level with the key k.
func levelRows(l *Loop, rows []*Row, k LevelKey, wa any) ([]*Row, error) {
	row := l.table.typ.Row
	from := l.Current
	if from < 1 {
		return nil, errLevelNoRow
	}
	for ; from > 1; from-- {
		if from-1 > len(rows) {
			return nil, errLevelNoRow
		}
		if !k.equal(row, rows[from-2].Value, wa) {
			break
		}
	}
	to := from
	for to <= len(rows) && k.equal(row, rows[to-1].Value, wa) {
		to++
	}
	if to == from {
		return nil, nil
	}
	return rows[from-1 : to-1], nil
}

// sumPaths is the paths of the numeric components SUM adds: those behind the key k, all for nil. A table among the
// components behind the key ends the program.
func sumPaths(row Type, k *LevelKey) ([][]int, error) {
	var paths [][]int
	var walk func(t Type, path, key []int, inKey bool) error
	// inKey: path is the start of the path of the key
	walk = func(t Type, path, key []int, inKey bool) error {
		if inKey && len(key) == 0 {
			return nil
		}
		switch t.Kind {
		case KindStruct:
			for i, c := range t.Struct.Components {
				if inKey && i < key[0] {
					continue
				}
				on := inKey && i == key[0]
				var rest []int
				if on {
					rest = key[1:]
				}
				if err := walk(c.Type, append(path[:len(path):len(path)], i), rest, on); err != nil {
					return err
				}
			}
		case KindTable:
			return errSumNotNumeric
		case KindI, KindInt8, KindB, KindS, KindP, KindF, KindDecfloat16, KindDecfloat34:
			paths = append(paths, path)
		}
		return nil
	}
	var key []int
	if k != nil {
		key = k.Path
	}
	err := walk(row, nil, key, k != nil)
	return paths, err
}

// withPart is the value v with its component at path, v itself for an empty path, replaced by x.
func withPart(v any, path []int, x any) any {
	if len(path) == 0 {
		return x
	}
	s := v.(Struct)
	s[path[0]] = withPart(s[path[0]], path[1:], x)
	return s
}

// equal reports whether two rows have the same key of the level, its components compared as those of a table key.
func (k LevelKey) equal(row Type, a, b any) bool {
	for _, at := range k.Path {
		x, y := a.(Struct), b.(Struct)
		for i, c := range row.Struct.Components[:at] {
			if compareSame(c.Type, x[i], y[i]) != 0 {
				return false
			}
		}
		a, b, row = x[at], y[at], row.Struct.Components[at].Type
	}
	if k.Length > 0 {
		n := k.Length * unitWidth(row.Kind)
		return a.(string)[:n] == b.(string)[:n]
	}
	return compareSame(row, a, b) == 0
}

// mask is v, of type t, with everything behind the key masked, path the rest of the key's path from v.
func (k LevelKey) mask(t Type, v any, path []int) any {
	if len(path) == 0 {
		if k.Length == 0 {
			return copyValue(v)
		}
		n := k.Length * unitWidth(t.Kind)
		return v.(string)[:n] + levelMask(t).(string)[n:]
	}
	s := v.(Struct)
	out := make(Struct, len(s))
	for i, c := range t.Struct.Components {
		switch {
		case i < path[0]:
			out[i] = copyValue(s[i])
		case i == path[0]:
			out[i] = k.mask(c.Type, s[i], path[1:])
		default:
			out[i] = levelMask(c.Type)
		}
	}
	return out
}

// levelMask is what a component of type t behind the key of a level holds: asterisks for c, n, d and t, the initial
// value for the others, a structure component by component.
func levelMask(t Type) any {
	switch t.Kind {
	case KindC, KindN, KindD, KindT:
		return repeatText('*', t.textLength())
	case KindStruct:
		s := make(Struct, len(t.Struct.Components))
		for i, c := range t.Struct.Components {
			s[i] = levelMask(c.Type)
		}
		return s
	}
	return Initial(t)
}
