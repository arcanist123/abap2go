package abap

import (
	"fmt"
	"regexp"
	"strings"
	"testing"
)

// The cells of flat character-like structures as operands of the statements on character strings, from
// testdata/structure_operand.tsv (its header explains the format). The statements are put together from the runtime's
// functions as the compiler's generic path does it: each structure, or structured component, the statement names is
// taken as a field of type c of its length (CharStructText), the statement works on those fields as on any c field,
// and a field the statement changes is written back into its structure (CharStructFrom). A comparison with a string
// operator takes the structures on either side as those c fields, strlen( ) and numofchar( ) their argument.

func TestStructureOperandTable(t *testing.T) {
	types := cellFileTypes(t, "structure_operand.tsv")
	runTable(t, "structure_operand.tsv", 3, 1, func(t *testing.T, cols []string, want string) string {
		return structureOperandCell(t, types, cols, want)
	})
}

var (
	structOperandRef   = regexp.MustCompile(`\b\w+(?:-\w+)+\b|\b\w+\b`)
	concatenateOfCells = regexp.MustCompile(`^CONCATENATE ((?:\w+ )+)INTO (\w+)((?: SEPARATED BY \w+| RESPECTING BLANKS)*)$`)
	splitOfCells       = regexp.MustCompile(`^SPLIT (\w+) AT (\w+) INTO ((?:\w+ )*\w+)$`)
	clearWithOfCells   = regexp.MustCompile(`^CLEAR (\w+) WITH (\w+)(?: IN CHARACTER MODE)?$`)
	translateCaseCells = regexp.MustCompile(`^TRANSLATE (\w+) TO (UPPER|LOWER) CASE$`)
	stringOperatorCell = regexp.MustCompile(`^(\w+) (CO|CN|CA|NA|CS|NS|CP|NP) (\w+)$`)
	lengthOfCells      = regexp.MustCompile(`^(\w+) = (strlen|numofchar)\( (\w+) \)(?: ([+*]) (\d+))?$`)
)

// structView is a structure, or a structured component of one, taken as a c field: the operand of the statement, and
// the structure value and the path of the component, for the write back.
type structView struct {
	op    *calcCellOperand
	whole *calcCellOperand
	path  []int
	typ   Type
}

// statement, operands, expected
func structureOperandCell(t *testing.T, types map[string]Type, cols []string, want string) string {
	ops := map[string]*calcCellOperand{}
	var order []string
	for _, item := range splitItems(cols[1]) {
		name, rest, ok := strings.Cut(item, "=")
		at := strings.IndexAny(rest, "[{")
		if !ok || at < 0 {
			t.Fatalf("operand %q", item)
		}
		typ := cellFileType(t, types, rest[:at])
		var v any
		if typ.Kind == KindStruct {
			v = cellFileValue(t, typ, rest[at:])
		} else {
			v = comparisonCellValue(t, typ, rest[at:])
		}
		checkValue(t, typ, v)
		ops[name] = &calcCellOperand{t: typ, v: v}
		order = append(order, name)
	}
	// every structure the statement names becomes a c field of a name of its own, a-b written a_b_c, a a_c
	stmt := strings.TrimSuffix(cols[0], ".")
	var views []structView
	stmt = structOperandRef.ReplaceAllStringFunc(stmt, func(ref string) string {
		parts := strings.Split(ref, "-")
		whole := ops[parts[0]]
		if whole == nil || whole.t.Kind != KindStruct {
			return ref
		}
		alias := strings.Join(parts, "_") + "_c"
		if ops[alias] != nil {
			return alias
		}
		typ, path := whole.t, []int(nil)
		for _, name := range parts[1:] {
			i := typ.Struct.component(name)
			typ, path = typ.Struct.Components[i].Type, append(path, i)
		}
		if typ.Kind != KindStruct || !IsFlat(typ) || !isCharStruct(typ) {
			t.Fatalf("%s is not a flat character-like structure", ref)
		}
		v := whole.v.(Struct)
		for _, i := range path {
			v = v[i].(Struct)
		}
		tc, text := CharStructText(typ, v)
		ops[alias] = &calcCellOperand{t: tc, v: text}
		views = append(views, structView{op: ops[alias], whole: whole, path: path, typ: typ})
		return alias
	})
	if m := stringOperatorCell.FindStringSubmatch(stmt); m != nil {
		// a comparison: the structures as c fields, as the operands of the operator
		op, _ := cellOperator(m[2])
		a, b := ops[m[1]], ops[m[3]]
		if a == nil || b == nil {
			t.Fatalf("operands of %q", stmt)
		}
		sy := Sy{Fdpos: -1}
		holds, err := Operate(&sy, op, a.t, a.v, b.t, b.v)
		if err != nil {
			return describe(err)
		}
		return truth(holds) + " sy-fdpos=" + fdpos(sy)
	}
	subrc, err := stringStatementOn(t, stmt, ops)
	// the fields written back into their structures
	for _, w := range views {
		s := CharStructFrom(w.typ, w.op.v.(string))
		if len(w.path) == 0 {
			w.whole.v = s
			continue
		}
		v := w.whole.v.(Struct)
		for _, i := range w.path[:len(w.path)-1] {
			v = v[i].(Struct)
		}
		v[w.path[len(w.path)-1]] = s
	}
	var parts []string
	for _, name := range shownObjects(want) {
		op := ops[name]
		parts = append(parts, name+"="+objectNotation(op.t, op.v))
	}
	if err != nil {
		return describe(err) + " " + strings.Join(parts, " ")
	}
	out := strings.Join(parts, " ")
	if subrc >= 0 {
		out += fmt.Sprintf(" sy-subrc=%d", subrc)
	}
	return out
}

// stringStatementOn runs a statement on character strings in character mode on the elementary operands ops, writing
// the data objects it changes back into ops; sy-subrc, -1 for a statement that does not set it.
func stringStatementOn(t *testing.T, stmt string, ops map[string]*calcCellOperand) (int32, error) {
	operand := func(name string) *calcCellOperand {
		if op := ops[name]; op != nil {
			return op
		}
		t.Fatalf("operand %q of %q", name, stmt)
		return nil
	}
	text := func(name string) string { return operand(name).v.(string) }
	store := func(op *calcCellOperand, v string) {
		checkValue(t, op.t, v)
		op.v = v
	}
	if m := lengthOfCells.FindStringSubmatch(stmt); m != nil {
		// strlen( ) or numofchar( ) of the c field, then + or * a number, into an i
		a := operand(m[3])
		n := StrlenOf(a.t, text(m[3]))
		if m[2] == "numofchar" {
			n = Numofchar(text(m[3]))
		}
		var k int32
		fmt.Sscan(m[5], &k)
		switch m[4] {
		case "+":
			n += k
		case "*":
			n *= k
		}
		target := operand(m[1])
		checkValue(t, target.t, n)
		target.v = n
		return -1, nil
	}
	if m := concatenateOfCells.FindStringSubmatch(stmt); m != nil {
		respecting := strings.Contains(m[3], " RESPECTING BLANKS")
		var parts []string
		for _, name := range strings.Fields(m[1]) {
			if respecting {
				parts = append(parts, text(name))
			} else {
				parts = append(parts, CharArgument(operand(name).t, text(name)))
			}
		}
		sep := ""
		if s := regexp.MustCompile(` SEPARATED BY (\w+)`).FindStringSubmatch(m[3]); s != nil {
			sep = text(s[1])
		}
		target := operand(m[2])
		r, subrc := StoreText(target.t, Concatenate(parts, sep))
		store(target, r)
		return subrc, nil
	}
	if m := splitOfCells.FindStringSubmatch(stmt); m != nil {
		dobj := operand(m[1])
		var types []Type
		names := strings.Fields(m[3])
		for _, name := range names {
			types = append(types, operand(name).t)
		}
		values, subrc := Split(CharArgument(dobj.t, text(m[1])), text(m[2]), false, fixedKind(dobj.t.Kind), types)
		for i, name := range names {
			store(operand(name), values[i])
		}
		return subrc, nil
	}
	if m := clearWithOfCells.FindStringSubmatch(stmt); m != nil {
		r, err := ClearWith(text(m[1]), text(m[2]), false)
		if err != nil {
			return -1, err
		}
		store(operand(m[1]), r)
		return -1, nil
	}
	if m := translateCaseCells.FindStringSubmatch(stmt); m != nil {
		if m[2] == "UPPER" {
			store(operand(m[1]), UpperCase(text(m[1])))
		} else {
			store(operand(m[1]), LowerCase(text(m[1])))
		}
		return -1, nil
	}
	if m := findStatementForm.FindStringSubmatch(stmt); m != nil && strings.HasPrefix(stmt, "FIND ") {
		p := statementParams(m[1], m[3], m[5], ops)
		r, err := FindStatement(text(m[4]), statementText(operand(m[2]), false), p)
		if err != nil {
			return 0, err
		}
		for _, a := range regexp.MustCompile(`MATCH (COUNT|OFFSET|LENGTH) (\w+)`).FindAllStringSubmatch(m[5], -1) {
			if a[1] != "COUNT" && !r.Found {
				continue
			}
			storeCount(t, operand(a[2]), map[string]int32{"COUNT": r.Count, "OFFSET": r.Offset, "LENGTH": r.Length}[a[1]])
		}
		if r.Found {
			return 0, nil
		}
		return 4, nil
	}
	if m := replaceSectionForm.FindStringSubmatch(stmt); m != nil {
		dobj := operand(m[2])
		v, rc, err := ReplaceSection(dobj.t, text(m[2]), statementText(operand(m[3]), false), searchSection(ops, m[1]), false)
		if err != nil {
			return 0, err
		}
		store(dobj, v)
		return rc, nil
	}
	if m := replaceStatementForm.FindStringSubmatch(stmt); m != nil {
		p := statementParams(m[1], m[3], m[6], ops)
		dobj := operand(m[4])
		r, err := ReplaceStatement(dobj.t, text(m[4]), statementText(operand(m[2]), false), statementText(operand(m[5]), false), p)
		if err != nil {
			return 0, err
		}
		store(dobj, r.Value)
		for _, a := range regexp.MustCompile(`REPLACEMENT (COUNT|OFFSET|LENGTH) (\w+)`).FindAllStringSubmatch(m[6], -1) {
			if a[1] != "COUNT" && !r.Found {
				continue
			}
			storeCount(t, operand(a[2]), map[string]int32{"COUNT": r.Count, "OFFSET": r.Offset, "LENGTH": r.Length}[a[1]])
		}
		return r.Subrc, nil
	}
	// CONDENSE, TRANSLATE ... USING, OVERLAY and SHIFT: the data object is the second word
	words := strings.Fields(stmt)
	a := operand(words[1])
	var r string
	var subrc int32 = -1
	switch words[0] {
	case "CONDENSE":
		r = CondenseStatement(a.t, a.v.(string), strings.HasSuffix(stmt, " NO-GAPS"))
	case "TRANSLATE":
		r = TranslateStatement(a.v.(string), text(words[3]))
	case "OVERLAY":
		mask, only := "", len(words) > 4
		if only {
			mask = text(words[5])
		}
		r, subrc = OverlayStatement(a.v.(string), text(words[3]), only, mask)
	case "SHIFT":
		spec := ShiftSpec{Right: strings.Contains(stmt, " RIGHT"), Circular: strings.HasSuffix(stmt, " CIRCULAR")}
		if m := shiftPlaces.FindStringSubmatch(stmt); m != nil {
			n, err := StatementInteger(IntArg(operand(m[1]).t, operand(m[1]).v))
			if err != nil {
				return 0, err
			}
			spec.Places = &n
		}
		if m := shiftUpTo.FindStringSubmatch(stmt); m != nil {
			s := text(m[1])
			spec.UpTo = &s
		}
		if m := shiftDeleting.FindStringSubmatch(stmt); m != nil {
			s := text(m[2])
			spec.Deleting = &s
			spec.Right = strings.HasPrefix(m[1], "RIGHT")
		}
		r, subrc = Shift(a.t, a.v.(string), spec)
	default:
		t.Fatalf("statement %q", stmt)
	}
	store(a, r)
	return subrc, nil
}
