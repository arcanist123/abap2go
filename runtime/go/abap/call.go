package abap

// Ref is a pointer to a copy of v. A compiled static method takes each IMPORTING and CHANGING parameter by
// reference, as a pointer to the actual parameter; an actual parameter that is not a variable (a literal, a
// constant, a component) is passed as a pointer to a copy of its value.
func Ref[T any](v T) *T {
	return &v
}
