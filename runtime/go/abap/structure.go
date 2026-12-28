package abap

// Structures on the generic path: a structured type is the list of its
// components, each with a name and a type, and its groups; a value of it is a Struct, one value per component in the
// order of the type. A Struct is a Go slice whose array is the structure's storage for as long as the data object
// lives: a move writes into it (MoveStruct), a component is read and written in place, and no two data objects share
// one (CopyStruct). Compiled code holds a structure as a Go struct generated for its type (typed.go).

import (
	"fmt"
	"slices"
	"strings"
)

// StructType is the components of a structured type, in the order of its definition, its groups and its includes.
type StructType struct {
	Components []Component
	Groups     []Group
	Includes   []Group
}

// Group is a group of components, INCLUDE TYPE | STRUCTURE … AS name: its name, lower case, the position of its first
// component, the number of its components and the suffix of RENAMING WITH SUFFIX, lower case, that their names end
// with. A group has no storage: s-name is a view of the components it spans, a structure of the included type, whose
// components have the names without the suffix.
type Group struct {
	Name   string
	First  int
	Count  int
	Suffix string
}

// An include is the components of a plain INCLUDE TYPE | STRUCTURE, without AS name: a Group without a name, whose
// components belong to the structure as any other. It has no view and counts for nothing but the length in bytes: in
// memory it is a substructure, with its own alignment and trailing gap.

// component is the position of the component name, -1 where there is none.
func (st *StructType) component(name string) int {
	for i, c := range st.Components {
		if c.Name == name {
			return i
		}
	}
	return -1
}

// GroupType is the structured type of the group g of the structured type t: the components it spans, without the
// suffix of their names.
// The groups and includes within it are those of the group's type, their names and suffixes without the suffix of g
// too, so its length in bytes is that of the included type.
func GroupType(t Type, g Group) Type {
	components := make([]Component, g.Count)
	for i, c := range t.Struct.Components[g.First : g.First+g.Count] {
		components[i] = Component{Name: strings.TrimSuffix(c.Name, g.Suffix), Type: c.Type}
	}
	typ := Structure(components...)
	within := func(spans []Group) []Group {
		var in []Group
		for _, s := range spans {
			if s.First >= g.First && s.First+s.Count <= g.First+g.Count && s != g {
				s.First -= g.First
				// a group within is named as in the included type, without the suffix the group added
				if s.Name != "" {
					s.Name, s.Suffix = strings.TrimSuffix(s.Name, g.Suffix), strings.TrimSuffix(s.Suffix, g.Suffix)
				}
				in = append(in, s)
			}
		}
		return in
	}
	typ.Struct.Groups, typ.Struct.Includes = within(t.Struct.Groups), within(t.Struct.Includes)
	return typ
}

// Component is a component of a structured type: its name, lower case, and its type.
type Component struct {
	Name string
	Type Type
}

// Struct is the value of a structure: the value of each component of its type, in their order.
type Struct []any

// Structure is the structured type of the components.
func Structure(components ...Component) Type {
	return Type{Kind: KindStruct, Struct: &StructType{Components: components}}
}

// initialStruct is the initial value of a structured type: every component initial.
func initialStruct(t Type) Struct {
	s := make(Struct, len(t.Struct.Components))
	for i, c := range t.Struct.Components {
		s[i] = Initial(c.Type)
	}
	return s
}

// CopyStruct is a copy of a structure that shares nothing with it, for a move between compatible structures.
func CopyStruct(v Struct) Struct {
	c := make(Struct, len(v))
	for i, x := range v {
		c[i] = copyValue(x)
	}
	return c
}

// MoveStruct is a move of src into dst, compatible structures: each component of dst takes a copy of that of src,
// written into the storage of dst, a nested structure into its own array and a table component as a move into that
// table.
func MoveStruct(dst, src Struct) {
	for i, x := range src {
		dst[i] = moveValue(dst[i], x)
	}
}

// Compatible reports whether two types are the same technical type: equal elementary types, structures whose
// components are compatible one by one, or tables of the same kind and key with compatible row types. The names of
// the components do not count.
func Compatible(a, b Type) bool {
	if a.Kind == KindTable || b.Kind == KindTable {
		return a.Kind == b.Kind && compatibleTables(a.Table, b.Table)
	}
	if a.Kind == KindRef || b.Kind == KindRef {
		if a.Kind != b.Kind || a.Class != "" || b.Class != "" {
			return a.Kind == b.Kind && a.Class == b.Class
		}
		return Compatible(*a.Ref, *b.Ref)
	}
	if a.Kind != KindStruct || b.Kind != KindStruct {
		return a.Kind == b.Kind && a.Length == b.Length && a.Decimals == b.Decimals && a.Enum == b.Enum
	}
	if a.Struct == b.Struct {
		return true
	}
	if len(a.Struct.Components) != len(b.Struct.Components) {
		return false
	}
	for i, c := range a.Struct.Components {
		if !Compatible(c.Type, b.Struct.Components[i].Type) {
			return false
		}
	}
	return true
}

// convertStruct is a move where one of the types is a structure or a table: between compatible types a copy, between
// flat structures and between a flat structure and an elementary field by the fragment views (fragment.go), between
// tables of compatible row types and another kind or key row by row (convertTable). Valid ABAP has no other move of
// structures, and the other moves of tables are not compiled yet, so reaching one is a defect of abap2go.
func convertStruct(src Type, v any, dst Type) (any, error) {
	switch {
	case Compatible(src, dst):
		return copyValue(v), nil
	case src.Kind == KindTable && dst.Kind == KindTable:
		return convertTable(src, v.(*Table), dst)
	case src.Kind == KindStruct && !IsFlat(src) || dst.Kind == KindStruct && !IsFlat(dst):
	case src.Kind == KindStruct && dst.Kind == KindStruct:
		return moveFragments(src, v.(Struct), dst), nil
	case dst.Kind == KindStruct:
		return fieldToStruct(src, v, dst)
	case src.Kind == KindStruct:
		return structToField(src, v.(Struct), dst)
	}
	panic(fmt.Sprintf("abap: no conversion from %v to %v", src, dst))
}

// checkStruct: a Struct with a valid value per component.
func checkStruct(t Type, v any) error {
	s, ok := v.(Struct)
	if !ok {
		return fmt.Errorf("%v: a value of Go type %T", t, v)
	}
	if len(s) != len(t.Struct.Components) {
		return fmt.Errorf("%v: %d values for %d components", t, len(s), len(t.Struct.Components))
	}
	for i, c := range t.Struct.Components {
		if err := CheckValue(c.Type, s[i]); err != nil {
			return fmt.Errorf("component %s: %w", c.Name, err)
		}
	}
	return nil
}

// checkStructType: a structure has components, each of them with a name of its own and the type of a data object,
// and groups within its components, each with a name of its own.
func checkStructType(t Type) error {
	if t.Struct == nil || len(t.Struct.Components) == 0 {
		return fmt.Errorf("a structure without components")
	}
	names := map[string]bool{}
	for _, c := range t.Struct.Components {
		if c.Name == "" || names[c.Name] {
			return fmt.Errorf("a structure with the component name %q twice or empty", c.Name)
		}
		names[c.Name] = true
		if err := CheckType(c.Type); err != nil {
			return fmt.Errorf("component %s: %w", c.Name, err)
		}
	}
	for _, g := range t.Struct.Groups {
		if g.Name == "" || names[g.Name] {
			return fmt.Errorf("a structure with the name %q of a group twice or empty", g.Name)
		}
		names[g.Name] = true
		if g.First < 0 || g.Count < 1 || g.First+g.Count > len(t.Struct.Components) {
			return fmt.Errorf("the group %s outside the components", g.Name)
		}
		for _, c := range t.Struct.Components[g.First : g.First+g.Count] {
			if !strings.HasSuffix(c.Name, g.Suffix) || len(c.Name) == len(g.Suffix) {
				return fmt.Errorf("the group %s: the component %s without the suffix %q", g.Name, c.Name, g.Suffix)
			}
		}
	}
	for _, g := range t.Struct.Includes {
		if g.Name != "" || g.First < 0 || g.Count < 1 || g.First+g.Count > len(t.Struct.Components) {
			return fmt.Errorf("an include with a name or outside the components: %+v", g)
		}
	}
	spans := append(slices.Clone(t.Struct.Groups), t.Struct.Includes...)
	for _, a := range spans {
		for _, b := range spans {
			if a.First < b.First && b.First < a.First+a.Count && a.First+a.Count < b.First+b.Count {
				return fmt.Errorf("the groups or includes at %d and %d overlap", a.First, b.First)
			}
		}
	}
	return nil
}

// structNotation is a structure as the rule tables write it: the components in braces, separated by blanks.
func structNotation(t Type, v Struct) string {
	parts := make([]string, len(v))
	for i, c := range t.Struct.Components {
		parts[i] = Notation(c.Type, v[i])
	}
	return "{" + strings.Join(parts, " ") + "}"
}
