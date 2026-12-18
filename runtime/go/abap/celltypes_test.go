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
// the notation of conversion.tsv (c3, n3, p8.2, i, string, ...), the name of a type declared before it, a structure
// {name:definition name:definition ...} of components, nested structures written in place, or a table <kind key row>
// or <kind key row size:n name=key ...>: kind std, sorted or hashed; key empty, default, unique:c,c,... or nonunique:c,c,... (a
// component, a-b for one of a nested structure, or table_line); row the name of a type declared before it or an
// elementary type; n the INITIAL SIZE; name=nonunique:c,c,... and name=unique:c,c,... a sorted secondary key,
// name=hashed:c,c,... a hashed one, in their order, size:n and they each optional; &definition a data reference to the
// type of the definition. Among the components of a structure, *:definition is a plain INCLUDE TYPE of the structured
// type of the definition and *name:definition an INCLUDE TYPE ... AS name: its components are those of the structure,
// spliced in. The end-to-end
// runner reads the same lines (test/cells/types.ts) and declares the types with TYPES.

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
		st := &StructType{}
		for _, item := range splitItems(unwrap(def, "{", "}")) {
			name, typ, ok := strings.Cut(item, ":")
			if !ok {
				t.Fatalf("component %q of %s", item, def)
			}
			ct := parseCellType(t, types, typ)
			group, include := strings.CutPrefix(name, "*")
			if !include {
				st.Components = append(st.Components, Component{Name: name, Type: ct})
				continue
			}
			if ct.Kind != KindStruct {
				t.Fatalf("include %q of %s: not a structure", item, def)
			}
			// the components spliced in, with the groups and includes of the included type
			at := len(st.Components)
			st.Components = append(st.Components, ct.Struct.Components...)
			shift := func(spans []Group) []Group {
				out := make([]Group, len(spans))
				for i, g := range spans {
					g.First += at
					out[i] = g
				}
				return out
			}
			st.Groups = append(st.Groups, shift(ct.Struct.Groups)...)
			st.Includes = append(st.Includes, shift(ct.Struct.Includes)...)
			span := Group{Name: group, First: at, Count: len(ct.Struct.Components)}
			if group == "" {
				st.Includes = append(st.Includes, span)
			} else {
				st.Groups = append(st.Groups, span)
			}
		}
		typ := Type{Kind: KindStruct, Struct: st}
		if err := CheckType(typ); err != nil {
			t.Fatalf("structure %s: %v", def, err)
		}
		return typ
	}
	if strings.HasPrefix(def, "<") {
		return parseCellTableType(t, types, def)
	}
	if ref, ok := strings.CutPrefix(def, "&"); ok {
		return RefType(parseCellType(t, types, ref))
	}
	if typ, ok := types[def]; ok {
		return typ
	}
	return parseTypeName(t, def)
}

// parseCellTableType is the type of a table definition <kind key row>.
func parseCellTableType(t *testing.T, types map[string]Type, def string) Type {
	items := splitItems(unwrap(def, "<", ">"))
	if len(items) < 3 || strings.HasPrefix(items[2], "{") || strings.HasPrefix(items[2], "<") {
		t.Fatalf("table type %s", def)
	}
	row := parseCellType(t, types, items[2])
	size := 0
	var secondary []Key
	for i, item := range items[3:] {
		if n, ok := strings.CutPrefix(item, "size:"); ok && i == 0 {
			if _, err := fmt.Sscan(n, &size); err != nil {
				t.Fatalf("table type %s: %s", def, item)
			}
			continue
		}
		name, key, _ := strings.Cut(item, "=")
		kind, names, ok := strings.Cut(key, ":")
		access, known := map[string]KeyAccess{"nonunique": AccessSorted, "unique": AccessSorted, "hashed": AccessHashed}[kind]
		if !ok || !known {
			t.Fatalf("table type %s: %s", def, item)
		}
		secondary = append(secondary, SecondaryKey(row, name, access, kind != "nonunique", strings.Split(names, ",")...))
	}
	kinds := map[string]TableKind{"std": KindStandard, "sorted": KindSorted, "hashed": KindHashed}
	kind, ok := kinds[items[0]]
	if !ok {
		t.Fatalf("table kind %s of %s", items[0], def)
	}
	key := Key{Name: PrimaryKeyName}
	switch k, names, _ := strings.Cut(items[1], ":"); k {
	case "empty":
	case "default":
		key.Components = DefaultKey(row)
	case "unique", "nonunique":
		key.Unique = k == "unique"
		key.Components = KeyPaths(row, strings.Split(names, ",")...)
	default:
		t.Fatalf("table key %s of %s", items[1], def)
	}
	switch kind {
	case KindSorted:
		key.Access = AccessSorted
	case KindHashed:
		key.Access = AccessHashed
	}
	typ := TableTypeOf(&TableType{Kind: kind, Row: row, Primary: key, Secondary: secondary, InitialSize: size})
	if err := CheckType(typ); err != nil {
		t.Fatalf("table type %s: %v", def, err)
	}
	return typ
}

// cellFileValue is a value of a cell in the notation of Notation: an elementary value as the conversion table writes a
// source (text in brackets, a c, n, d or t holding exactly the characters given), a structure as {value value ...}, a
// table as <row row ...> in the order the table holds its rows, one with secondary keys in the order they are inserted.
func cellFileValue(t *testing.T, typ Type, text string) any {
	if typ.Kind == KindTable {
		tab := NewTable(typ)
		var rows []any
		for _, item := range splitItems(unwrap(text, "<", ">")) {
			rows = append(rows, cellFileValue(t, typ.Table.Row, item))
		}
		if len(typ.Table.Secondary) > 0 {
			// one by one in the order given, which the order of equal secondary keys depends on
			for _, r := range rows {
				if subrc, err := TableInsert(typ, tab, r); subrc != 0 || err != nil {
					t.Fatalf("table %q: sy-subrc %d, %v", text, subrc, err)
				}
			}
			return tab
		}
		if err := insertBlock(tab, rows); err != nil {
			// as a block: a sorted table puts rows of an equal key in their order
			t.Fatalf("table %q: %v", text, err)
		}
		given := make([]string, len(rows))
		for i, r := range rows {
			given[i] = Notation(typ.Table.Row, r)
		}
		if got, want := Notation(typ, tab), "<"+strings.Join(given, " ")+">"; got != want {
			t.Fatalf("table %q is not in the order of its key: %s", text, got)
		}
		return tab
	}
	if typ.Kind == KindRef {
		// a value given before the code holds the initial reference only
		if text != "initial" {
			t.Fatalf("reference %q", text)
		}
		return DataRef{}
	}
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
