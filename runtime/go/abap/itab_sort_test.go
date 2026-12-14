package abap

import (
	"fmt"
	"strings"
	"testing"
)

// The cells of SORT, from testdata/itab_sort.tsv (its header explains the format), run on the generic path. The code
// of a cell is one or more statements: SORT, INSERT … INTO TABLE t and DELETE ADJACENT DUPLICATES, the last one by the
// runner of itab_change.tsv.

func TestItabSortTable(t *testing.T) {
	types := cellFileTypes(t, "itab_sort.tsv")
	runTable(t, "itab_sort.tsv", 4, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		tt := cellFileType(t, types, cols[1])
		tab := cellFileValue(t, tt, cols[2]).(*Table)
		subrc := int32(99)
		for _, toks := range loopStatements(cols[0]) {
			var err error
			switch toks[0] {
			case "SORT":
				err = sortStatement(t, tab, toks)
			case "INSERT":
				lt, lv := TypeI, cellFileValue(t, TypeI, toks[1])
				var row any
				if row, err = TableRowFrom(lt, lv, tt.Table.Row); err == nil {
					subrc, err = TableInsert(tt, tab, row)
				}
			case "DELETE":
				c := &changeCell{t: t, tab: tab, row: tt.Table.Row, toks: toks}
				subrc, err = c.run()
			default:
				t.Fatalf("statement %q", strings.Join(toks, " "))
			}
			checkValue(t, tt, tab)
			if err != nil {
				return describe(err)
			}
		}
		return fmt.Sprintf("%s sy-subrc=%d sy-tabix=99", Notation(tt, tab), subrc)
	})
}

// sortStatement runs SORT t [STABLE] [ASCENDING|DESCENDING] [BY comp [ASCENDING|DESCENDING] …], given as its tokens
// without the period.
func sortStatement(t *testing.T, tab *Table, toks []string) error {
	descending := false
	var by []SortComponent
	inBy := false
	for _, tok := range toks[2:] {
		switch {
		case tok == "STABLE":
		case tok == "BY":
			inBy, by = true, []SortComponent{}
		case tok == "ASCENDING" || tok == "DESCENDING":
			if inBy {
				by[len(by)-1].Descending = tok == "DESCENDING"
			} else {
				descending = tok == "DESCENDING"
			}
		case inBy:
			c := (&changeCell{t: t, row: tab.typ.Row}).component(tok)
			by = append(by, SortComponent{FreeComponent: c, Descending: descending})
		default:
			t.Fatalf("SORT addition %q", tok)
		}
	}
	return TableSort(tab, by, descending)
}
