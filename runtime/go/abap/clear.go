package abap

// CLEAR dobj WITH val [IN CHARACTER MODE|IN BYTE MODE], see docs/spec/functions.md, "CLEAR … WITH val". CLEAR without
// the addition, also of a subfield, is the initial value of the type (Initial).

import "strings"

var (
	errClearValueWrongLength = &RuntimeError{Name: "CLEAR_VALUE_WRONG_LENGTH",
		Text: `the value of "CLEAR fld WITH val" does not have length 1`}
	errClearValueByteModeWrongLength = &RuntimeError{Name: "CLEAR_VALUE_BYTEMODE_WRONG_LEN",
		Text: `the value of "CLEAR fld WITH val IN BYTE MODE" does not have length 1`}
)

// ClearWith is CLEAR v WITH val: every character of v (UTF-16 code units, see text.go), or every byte in byte mode,
// replaced by val, which has to be one character or one byte long. v keeps its length, a string or xstring its current
// one. val is the value of its data object as it is, trailing blanks included.
func ClearWith(v, val string, byteMode bool) (string, error) {
	width, wrong := 2, errClearValueWrongLength
	if byteMode {
		width, wrong = 1, errClearValueByteModeWrongLength
	}
	if len(val) != width {
		return v, wrong
	}
	return strings.Repeat(val, len(v)/width), nil
}

// MustClearWith is ClearWith for generated code: the new value of v; a runtime error panics. The subfields of the
// statement are checked before, the target's first.
func MustClearWith(v, val string, byteMode bool) string {
	r, err := ClearWith(v, val, byteMode)
	if err != nil {
		panic(err)
	}
	return r
}
