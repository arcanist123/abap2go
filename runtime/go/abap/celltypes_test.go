package abap

import (
	"fmt"
	"path/filepath"
	"strings"
	"testing"
)

// The types a cell file declares for itself (docs/milestone2_plan.md, "The cells, by file"): a line
//
//	#type <name> <definition>
//
// in the file declares the type name for the cells of that file. A definition is the name of an elementary type in
// the notation of conversion.tsv (c3, n3, p8.2, i, string, ...), the name of a type declared before it, or a structure
// {name:definition name:definition ...} of components, nested structures written in place. The end-to-end runner reads
// the same lines (test/cells/types.ts) and declares the types with TYPES.

// cellFileTypes reads the types declared in a cell file of testdata.
func cellFileTypes(t *testing.T, file string) map[string]Type {
	types := map[string]Type{}
	for _, line := range tableLines(t, filepath.Join("testdata", file), false) {
		rest, ok := strings.CutPrefix(line, "#type ")
		if !ok {
			continue
		}
		name, def, ok := strings.Cut(rest, " ")
		if !ok || types[name].Kind != 0 || typeName.MatchString(name) {
			t.Fatalf("%s: type line %q", file, line)
		}
		types[name] = parseCellType(t, types, def)
	}
	return types
}

// parseCellType is the type of a definition of a #type line.
func parseCellType(t *testing.T, types map[string]Type, def string) Type {
	if strings.HasPrefix(def, "{") {
		var components []Component
		for _, item := range splitItems(unwrap(def, "{", "}")) {
			name, typ, ok := strings.Cut(item, ":")
			if !ok {
				t.Fatalf("component %q of %s", item, def)
			}
			components = append(components, Component{Name: name, Type: parseCellType(t, types, typ)})
		}
		return Structure(components...)
	}
	if typ, ok := types[def]; ok {
		return typ
	}
	return parseTypeName(t, def)
}

// cellFileValue is a value of a cell in the notation of Notation: an elementary value as the conversion table writes a
// source (text in brackets, a c, n, d or t holding exactly the characters given), a structure as {value value ...}.
func cellFileValue(t *testing.T, typ Type, text string) any {
	if typ.Kind == KindStruct {
		items := splitItems(unwrap(text, "{", "}"))
		if len(items) != len(typ.Struct.Components) {
			t.Fatalf("structure %q: %d values for %d components", text, len(items), len(typ.Struct.Components))
		}
		s := make(Struct, len(items))
		for i, c := range typ.Struct.Components {
			s[i] = cellFileValue(t, c.Type, items[i])
		}
		return s
	}
	v, err := sourceValue(typ, unbracket(text))
	if err != nil {
		panic(fmt.Sprintf("value %q of %v: %v", text, typ, err))
	}
	return v
}

// cellFileType is a type of a cell: one the file declares or an elementary type.
func cellFileType(t *testing.T, types map[string]Type, name string) Type {
	if typ, ok := types[name]; ok {
		return typ
	}
	return parseTypeName(t, name)
}
