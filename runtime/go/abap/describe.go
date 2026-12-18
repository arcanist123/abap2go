package abap

import "slices"

// DESCRIBE FIELD with TYPE, LENGTH ... IN BYTE MODE or IN CHARACTER MODE and DECIMALS, see docs/spec/describe.md.
// With static types every result is a constant of the build; these functions are the generic path, for a data object
// whose type is known only when the statement runs.

// TypeID is the ID DESCRIBE FIELD ... TYPE gives for a data object of type t: one character, case-sensitive.
func TypeID(t Type) string {
	switch t.Kind {
	case KindC:
		return "C"
	case KindN:
		return "N"
	case KindD:
		return "D"
	case KindT:
		return "T"
	case KindString:
		return "g"
	case KindX:
		return "X"
	case KindXString:
		return "y"
	case KindI:
		return "I"
	case KindInt8:
		return "8"
	case KindB:
		return "b"
	case KindS:
		return "s"
	case KindP:
		return "P"
	case KindF:
		return "F"
	case KindDecfloat16:
		return "a"
	case KindDecfloat34:
		return "e"
	case KindUtclong:
		return "p"
	case KindStruct:
		if IsFlat(t) {
			return "u"
		}
		return "v"
	case KindTable:
		return "h"
	case KindRef:
		return "l"
	}
	panic("no type ID of " + t.String())
}

// FieldComponents is DESCRIBE FIELD ... TYPE ... COMPONENTS: the number of the direct components of a structure, those
// of an include among them, a group not counted; 0 for every other type.
func FieldComponents(t Type) int32 {
	if t.Kind == KindStruct {
		return int32(len(t.Struct.Components))
	}
	return 0
}

var (
	errNotCharacter      = &RuntimeError{Name: "OBJECTS_NOT_CHAR", Text: "the data object is not character-like"}
	errNotCharacterBytes = &RuntimeError{Name: "UC_OBJECTS_NOT_CHAR", Text: "the data object is of type x, not character-like"}
)

// FieldLength is DESCRIBE FIELD ... LENGTH ... IN BYTE MODE (characters false) or IN CHARACTER MODE for a data object
// of type t: its length in memory, 2 bytes to a character, 8 for a string, an xstring, a table or a reference, and for
// a structure that of its components with the alignment gaps (StructLength). A data object that is not flat and
// character-like has no length in characters: with static types that is a syntax error; the generic path ends the
// program, with UC_OBJECTS_NOT_CHAR for an x and a flat structure and OBJECTS_NOT_CHAR for the others.
func FieldLength(t Type, characters bool) (int32, error) {
	if characters {
		switch t.Kind {
		case KindC, KindN:
			return int32(t.Length), nil
		case KindD:
			return 8, nil
		case KindT:
			return 6, nil
		case KindX:
			return 0, errNotCharacterBytes
		case KindStruct:
			if !IsFlat(t) {
				return 0, errNotCharacter
			}
			if !isCharStruct(t) {
				return 0, errNotCharacterBytes
			}
			return StructLength(t) / 2, nil
		}
		return 0, errNotCharacter
	}
	if t.Kind == KindStruct {
		return StructLength(t), nil
	}
	return int32(elementLayout(t).size), nil
}

// layout is the length in bytes of a data object and the alignment of its address, both as a component of a structure.
type layout struct{ size, align int }

// elementLayout is the layout of a type other than a structure (docs/spec/describe.md, "Structures"): a string, an
// xstring and a reference are 8 bytes aligned to 4, a table 8 bytes aligned to 8.
func elementLayout(t Type) layout {
	switch t.Kind {
	case KindC, KindN:
		return layout{2 * t.Length, 2}
	case KindD:
		return layout{16, 2}
	case KindT:
		return layout{12, 2}
	case KindX, KindP:
		return layout{t.Length, 1}
	case KindB:
		return layout{1, 1}
	case KindS:
		return layout{2, 2}
	case KindI:
		return layout{4, 4}
	case KindString, KindXString, KindRef:
		return layout{8, 4}
	case KindInt8, KindF, KindDecfloat16, KindUtclong, KindTable:
		return layout{8, 8}
	case KindDecfloat34:
		return layout{16, 16}
	case KindStruct:
		return structLayout(t.Struct.Components, slices.Concat(t.Struct.Groups, t.Struct.Includes))
	}
	panic("no length of " + t.String())
}

// StructLength is the length in bytes of a structure of type t: each component at the next offset its alignment allows,
// a substructure, an include and a group aligned to the strictest of their components, and the whole padded to a
// multiple of its own alignment, the trailing gap.
func StructLength(t Type) int32 {
	return int32(elementLayout(t).size)
}

// structLayout is the layout of the components, with spans (groups and includes, as positions into components) laid
// out as substructures.
func structLayout(components []Component, spans []Group) layout {
	offset, align := 0, 1
	for i := 0; i < len(components); {
		var part layout
		next := i + 1
		if outer, ok := outermostSpan(spans, i); ok {
			var inner []Group
			for _, s := range spans {
				if s.First >= outer.First && s.First+s.Count <= outer.First+outer.Count && s != outer {
					s.First -= outer.First
					inner = append(inner, s)
				}
			}
			part, next = structLayout(components[i:i+outer.Count], inner), i+outer.Count
		} else {
			part = elementLayout(components[i].Type)
		}
		offset = roundUp(offset, part.align) + part.size
		align = max(align, part.align)
		i = next
	}
	return layout{roundUp(offset, align), align}
}

// outermostSpan is the longest span that starts at the component i.
func outermostSpan(spans []Group, i int) (Group, bool) {
	var best Group
	for _, s := range spans {
		if s.First == i && s.Count > best.Count {
			best = s
		}
	}
	return best, best.Count > 0
}

func roundUp(n, to int) int { return (n + to - 1) / to * to }

// FieldDecimals is DESCRIBE FIELD ... DECIMALS: the decimals of a p, 0 for every other type.
func FieldDecimals(t Type) int32 {
	if t.Kind == KindP {
		return int32(t.Decimals)
	}
	return 0
}

// StatementStore is the value v of type from, a result of DESCRIBE FIELD, converted into a target of type to as the
// conversion table says. Where the table raises an exception the statement ends the program: CONVT_OVERFLOW,
// BCD_FIELD_OVERFLOW for a p that is too short, CONVT_NO_NUMBER.
func StatementStore(from Type, v any, to Type) (any, error) {
	r, err := Convert(from, v, to)
	if err == nil {
		return r, nil
	}
	if exc, ok := err.(*Exception); ok {
		if rt := statementError(exc, to.Kind == KindP); rt != nil {
			return nil, rt
		}
	}
	return nil, err
}

// statementError is the runtime error that ends the program where a statement converts a value and the conversion
// raises exc, packed telling whether the target is of type p; nil for an exception that stays one.
func statementError(exc *Exception, packed bool) error {
	switch {
	case exc.Class == CxConversionNoNumber:
		return &RuntimeError{Name: "CONVT_NO_NUMBER", Text: "not a number"}
	case exc.Class == CxConversionOverflow && packed:
		return &RuntimeError{Name: "BCD_FIELD_OVERFLOW", Text: "a packed number is too short for the value"}
	case exc.Class == CxConversionOverflow:
		return &RuntimeError{Name: "CONVT_OVERFLOW", Text: "overflow of a conversion"}
	}
	return nil
}

// DescribeMove is the store of a result of DESCRIBE FIELD into a variable of type to (StatementStore): a conversion
// that raises an exception ends the program, and the variable keeps its value.
func DescribeMove[T any](dst *T, from Type, v any, to Type) {
	r, err := StatementStore(from, v, to)
	store(dst, r, err)
}

// DescribeMoveTo is DescribeMove for a target known as a setter, such as a subfield.
func DescribeMoveTo[T any](set func(T), from Type, v any, to Type) {
	r, err := StatementStore(from, v, to)
	storeTo(set, r, err)
}

// MustFieldLength is FieldLength for generated code: the runtime error panics.
func MustFieldLength(t Type, characters bool) int32 {
	n, err := FieldLength(t, characters)
	if err != nil {
		panic(err)
	}
	return n
}

// DescribeTable is DESCRIBE TABLE of a table of type t (docs/spec/tables.md, "DESCRIBE TABLE"): the KIND (T, S or H),
// the LINES and the OCCURS, the INITIAL SIZE of the type or 0. sy-tfill is the LINES as well.
func DescribeTable(t Type, v *Table) (kind string, lines, occurs int32) {
	kinds := map[TableKind]string{KindStandard: "T", KindSorted: "S", KindHashed: "H"}
	return kinds[t.Table.Kind], int32(v.Len()), int32(t.Table.InitialSize)
}

// TableRowLength is the sy-tleng DESCRIBE TABLE sets for a table of type t: the length of a row in bytes, for an
// elementary row type that of DESCRIBE FIELD ... IN BYTE MODE. ok is false for a structured row type, whose length
// in bytes depends on the alignment of its components (step 10 of milestone 2).
func TableRowLength(t Type) (length int32, ok bool) {
	row := t.Table.Row
	if row.Kind == KindStruct || row.Kind == KindTable || row.Kind == KindRef {
		return 0, false
	}
	n, _ := FieldLength(row, false)
	return n, true
}
