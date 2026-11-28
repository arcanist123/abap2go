package abap

import (
	"strings"
	"testing"
)

// The cells of the comparison table, from testdata/comparison.tsv (its header explains the format), the random cells
// of comparison_random.tsv, held out while the rules were worked out, and those of the special values, from
// special_comparison.tsv.
func TestComparisonTable(t *testing.T) { runTable(t, "comparison.tsv", 5, 1, comparisonCell) }

func TestComparisonRandom(t *testing.T) { runTable(t, "comparison_random.tsv", 5, 1, comparisonCell) }

func TestSpecialComparisonTable(t *testing.T) {
	runTable(t, "special_comparison.tsv", 5, 1, comparisonCell)
}

func comparisonCell(t *testing.T, cols []string, _ string) string {
	ta, tb := parseTypeName(t, cols[0]), parseTypeName(t, cols[2])
	a, b := comparisonCellValue(t, ta, cols[1]), comparisonCellValue(t, tb, cols[3])
	checkValue(t, ta, a)
	checkValue(t, tb, b)
	return comparisonOutcome(Compare(ta, a, tb, b))
}

func comparisonCellValue(t *testing.T, typ Type, col string) any {
	value := strings.TrimSuffix(strings.TrimPrefix(col, "["), "]")
	if typ.Kind == KindUtclong {
		v, err := Convert(TypeString, FromUTF8(value), typ)
		if err != nil {
			t.Fatalf("utclong %q: %v", value, err)
		}
		return v
	}
	v, err := cellValue(typ, value)
	if err != nil {
		t.Fatalf("%v %q: %v", typ, value, err)
	}
	return v
}

func comparisonOutcome(r int, err error) string {
	if err != nil {
		switch e := err.(type) {
		case *RuntimeError:
			return "DUMP:" + e.Name
		case *Exception:
			return "EXC:" + e.Class
		}
		return err.Error()
	}
	return [...]string{"<", "=", ">"}[r+1]
}
