package abap

// Structures (docs/spec/tables.md, "Structures"): a structured type is the list of its components, each with a name
// and a type, and a value of it is a Struct, one value per component in the order of the type. A Struct is a Go
// slice, so it is never shared: every move copies it (CopyStruct), and a component is read and written in place.

import (
	"fmt"
	"strings"
)

// StructType is the components of a structured type, in the order of its definition.
type StructType struct {
	Components []Component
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

// Compatible reports whether two types are the same technical type: equal elementary types, structures whose
// components are compatible one by one, or tables of the same kind and key with compatible row types. The names of
// the components do not count.
func Compatible(a, b Type) bool {
	if a.Kind == KindTable || b.Kind == KindTable {
		return a.Kind == b.Kind && compatibleTables(a.Table, b.Table)
	}
	if a.Kind != KindStruct || b.Kind != KindStruct {
		return a.Kind == b.Kind && a.Length == b.Length && a.Decimals == b.Decimals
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

// convertStruct is a move where one of the types is a structure or a table: only between compatible types, which
// copies. The other moves of structures and tables are not compiled, so reaching one is a defect of abap2go.
func convertStruct(src Type, v any, dst Type) (any, error) {
	if !Compatible(src, dst) {
		panic(fmt.Sprintf("abap: no conversion from %v to %v", src, dst))
	}
	return copyValue(v), nil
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

// checkStructType: a structure has components, each of them with a name of its own and the type of a data object.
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
