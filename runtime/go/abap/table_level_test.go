package abap

import (
	"regexp"
	"strconv"
	"strings"
)

// The statements of control_level.tsv that the cells of reference.tsv do not have (docs/spec/grouping.md, "Control
// levels"): AT … ENDAT and SUM, with the trace of the loops, and what their code needs besides.

// loopTarget is the target of a LOOP: its type and its value, and for a work area how it is written; the zero value
// for TRANSPORTING NO FIELDS. assigned is set for a field symbol that may point at nothing.
type loopTarget struct {
	typ      Type
	value    func() any
	store    func(any) error
	assigned func() bool
}

// target sets the target of the innermost LOOP.
func (c *refCell) target(t loopTarget) { c.targets[len(c.targets)-1] = t }

// logLevel adds an entry to the trace: tag and what the target of the innermost LOOP holds.
func (c *refCell) logLevel(tag string) {
	if t := c.targets[len(c.targets)-1]; t.assigned != nil && !t.assigned() {
		tag += ":unassigned"
	} else if t.value != nil {
		checkValue(c.t, t.typ, t.value())
		tag += ":" + Notation(t.typ, t.value())
	}
	c.trace = append(c.trace, tag)
}

// at is AT FIRST, AT LAST, AT NEW comp or AT END OF comp and its block.
func (c *refCell) at(n loopNode) (flow, error) {
	l, target := c.loops[len(c.loops)-1], c.targets[len(c.targets)-1]
	comp := n.toks[len(n.toks)-1]
	var key *LevelKey
	var runs bool
	var tag string
	switch n.toks[1] {
	case "FIRST":
		runs, tag = l.AtFirst(), "FIRST"
	case "LAST":
		runs, tag = l.AtLast(), "LAST"
	case "NEW":
		k := levelKeyOf(l.table.typ.Row, comp)
		key, runs, tag = &k, l.AtNew(k), "NEW("+comp+")"
	case "END":
		k := levelKeyOf(l.table.typ.Row, comp)
		key, runs, tag = &k, l.AtEndOf(k), "END("+comp+")"
	}
	if c.groups {
		// the trace of group_by.tsv has the passes only
		if !runs {
			return flowNext, nil
		}
		return c.run(n.body)
	}
	if runs {
		if target.store == nil {
			l.EnterLevel(key, nil)
		} else if err := target.store(l.EnterLevel(key, target.value())); err != nil {
			return flowNext, err
		}
		c.logLevel(tag)
		if f, err := c.run(n.body); err != nil || f != flowNext {
			return f, err
		}
		if row, ok := l.LeaveLevel(); ok && target.store != nil {
			if err := target.store(row); err != nil {
				return flowNext, err
			}
		}
	}
	c.logLevel("ENDAT")
	return flowNext, nil
}

// sum is SUM; a loop without a work area has none it could change.
func (c *refCell) sum() error {
	if len(c.loops) == 0 {
		_, err := TableSum(nil, nil)
		return err
	}
	if target := c.targets[len(c.targets)-1]; target.store != nil {
		v, err := TableSum(c.loops[len(c.loops)-1], target.value())
		if serr := target.store(v); serr != nil {
			return serr
		}
		if err != nil {
			return err
		}
	}
	c.logLevel("SUM")
	return nil
}

var levelSubfield = regexp.MustCompile(`^([^+(]+)(?:\+(\d+))?(?:\((\d+)\))?$`)

// levelKeyOf is the key of AT NEW name or AT END OF name in rows of type row: name a component, a-b for one of a
// nested structure, or table_line, and a subfield of it.
func levelKeyOf(row Type, name string) LevelKey {
	m := levelSubfield.FindStringSubmatch(name)
	k := LevelKey{Path: KeyPaths(row, m[1])[0]}
	if m[3] != "" {
		off, _ := strconv.Atoi(m[2])
		n, _ := strconv.Atoi(m[3])
		k.Length = off + n
	}
	return k
}

// levelStatement runs the statements only control_level.tsv has and reports whether n was one. In the others it
// puts the values of sy-subrc and sy-tabix in place.
func (c *refCell) levelStatement(n *loopNode) (bool, error) {
	toks := n.toks
	if len(toks) == 3 && toks[1] == "=" && strings.HasPrefix(toks[0], "sy-") {
		v := c.integer(toks[2])
		if toks[0] == "sy-subrc" {
			c.subrc = v
		} else {
			c.tabix = v
		}
		return true, nil
	}
	if len(toks) == 6 && toks[2] == "NEW" {
		// w-q = NEW #( 1 )
		_, dst, err := c.place(toks[0])
		if err != nil {
			return true, err
		}
		var v any = c.integer(toks[4])
		return true, dst.Store(RefToVariable(&v, false))
	}
	toks = append([]string(nil), toks...)
	for i, tok := range toks {
		switch tok {
		case "sy-subrc":
			toks[i] = strconv.Itoa(int(c.subrc))
		case "sy-tabix":
			toks[i] = strconv.Itoa(int(c.tabix))
		}
	}
	if len(toks) == 7 && toks[3] == "*" && toks[5] == "+" {
		// x = x * 10 + n, the one calculation of two steps
		_, dst, err := c.place(toks[0])
		if err != nil {
			return true, err
		}
		return true, dst.Store(c.integer(toks[2])*c.integer(toks[4]) + c.integer(toks[6]))
	}
	if at := len(toks) - 2; at > 1 && toks[at] == "+" && toks[at-2] == "INDEX" {
		toks = append(toks[:at-1], strconv.Itoa(int(c.integer(toks[at-1])+c.integer(toks[at+1]))))
	}
	n.toks = toks
	if toks[0] == "DELETE" && toks[1] == "TABLE" && toks[4] == "VALUE" {
		tab, err := c.table(toks[2])
		if err != nil {
			return true, err
		}
		c.subrc, err = TableDeleteFrom(tab, (&loopCell{t: c.t, row: tab.typ.Row}).valueRow(toks[4:]))
		return true, err
	}
	return false, nil
}

// valueTable is VALUE type( ( comp = literal … ) … ), a table with structured rows.
func (c *refCell) valueTable(toks []string) (*Table, error) {
	typ := c.typeOf(strings.TrimSuffix(toks[1], "("))
	tab := NewTable(typ)
	var rows []any
	for at := 2; toks[at] == "("; {
		end := closing(toks, at)
		rows = append(rows, (&loopCell{t: c.t, row: typ.Table.Row}).valueRow(append([]string{""}, toks[at:end+1]...)))
		at = end + 1
	}
	return tab, insertBlock(tab, rows)
}
