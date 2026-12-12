package abap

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
	}
	panic("no type ID of " + t.String())
}

var (
	errNotCharacter      = &RuntimeError{Name: "OBJECTS_NOT_CHAR", Text: "the data object is not character-like"}
	errNotCharacterBytes = &RuntimeError{Name: "UC_OBJECTS_NOT_CHAR", Text: "the data object is of type x, not character-like"}
)

// FieldLength is DESCRIBE FIELD ... LENGTH ... IN BYTE MODE (characters false) or IN CHARACTER MODE for a data object
// of type t: its length in memory, 2 bytes to a character, 8 for a string or an xstring (the reference). A string, a
// byte-like or a numeric data object has no length in characters: with static types that is a syntax error; the
// generic path ends the program, with UC_OBJECTS_NOT_CHAR for an x and OBJECTS_NOT_CHAR for the others.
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
		}
		return 0, errNotCharacter
	}
	switch t.Kind {
	case KindC, KindN:
		return int32(2 * t.Length), nil
	case KindD:
		return 16, nil
	case KindT:
		return 12, nil
	case KindX, KindP:
		return int32(t.Length), nil
	case KindString, KindXString, KindInt8, KindF, KindDecfloat16, KindUtclong:
		return 8, nil
	case KindI:
		return 4, nil
	case KindS:
		return 2, nil
	case KindB:
		return 1, nil
	case KindDecfloat34:
		return 16, nil
	}
	panic("no length of " + t.String())
}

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
