package abap

import (
	"fmt"
	"regexp"
	"strings"
	"testing"
)

// The cells of MOVE-CORRESPONDING, from testdata/move_corresponding.tsv (its header explains the format), run on
// MoveCorresponding as the generic path calls it.

var moveCorrespondingStatement = regexp.MustCompile(
	`^MOVE-CORRESPONDING ([ab](?:-\w+)*) TO (b(?:-\w+)*)( EXPANDING NESTED TABLES)?( KEEPING TARGET LINES)?\.$`)

func TestMoveCorrespondingTable(t *testing.T) {
	types := cellFileTypes(t, "move_corresponding.tsv")
	runTable(t, "move_corresponding.tsv", 6, 1, func(t *testing.T, cols []string, want string) string {
		if want == "SYNTAX" {
			panic(notRun("a syntax error with static types"))
		}
		m := moveCorrespondingStatement.FindStringSubmatch(cols[0])
		if m == nil {
			t.Fatalf("statement %q", cols[0])
		}
		data := map[string]*structureData{}
		for k, name := range []string{"a", "b"} {
			typ := cellFileType(t, types, cols[1+2*k])
			v := cellFileValue(t, typ, cols[2+2*k])
			checkValue(t, typ, v)
			data[name] = &structureData{t: typ, v: v}
		}
		srcType, src := componentOf(t, data, m[1])
		dstType, dst := componentOf(t, data, m[2])
		err := MoveCorresponding(srcType, src, dstType, dst, m[3] != "", m[4] != "")
		b := data["b"]
		checkValue(t, b.t, b.v)
		if e := CheckDisjoint(data["a"].v, b.v); e != nil {
			t.Errorf("invariant broken: %v", e)
		}
		if err == nil {
			return Notation(b.t, b.v)
		}
		if out := describe(err); !strings.HasPrefix(out, "EXC:") {
			return out
		}
		return describe(err) + "," + Notation(b.t, b.v)
	})
}

// componentOf is the type and the storage of an operand: a data object of the cell, or a component of it, a-s-k.
func componentOf(t *testing.T, data map[string]*structureData, operand string) (Type, any) {
	parts := strings.Split(operand, "-")
	d := data[parts[0]]
	typ, v := d.t, d.v
	for _, name := range parts[1:] {
		if typ.Kind != KindStruct {
			t.Fatalf("operand %s: %v has no components", operand, typ)
		}
		i := typ.Struct.component(name)
		if i < 0 {
			panic(fmt.Sprintf("operand %s: no component %s", operand, name))
		}
		typ, v = typ.Struct.Components[i].Type, v.(Struct)[i]
	}
	return typ, v
}
