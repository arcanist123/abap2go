package abap

import "unsafe"

// Ref is a pointer to a copy of v. A compiled procedure takes its parameters by reference, as pointers to the actual
// parameters; an actual parameter that is no data object (a literal, a template) is passed as a pointer to a copy of
// its value.
func Ref[T any](v T) *T {
	return &v
}

// As is p as a pointer to the compatible structured type U, which has the same Go fields in the same order.
func As[U, T any](p *T) *U { return (*U)(unsafe.Pointer(p)) }

// errIllegalParameter is the exception of a method called with the key of a sorted or hashed table, or with a literal,
// as the actual parameter of a parameter that it can write.
var errIllegalParameter = &Exception{Class: "CX_SY_DYN_CALL_ILLEGAL_TYPE"}

// Passed is the place of the field symbol r, written at path by a method it is passed to: as W, with an exception
// instead of the runtime error, raised by the call.
func (r RefOf[T]) Passed(path string) *T {
	r.R()
	if r.Lock != nil && r.Lock.blocks(path) {
		panic(errIllegalParameter)
	}
	return r.W(path)
}

// PassedD is Passed of a dereferenced data reference, as DW.
func (r RefOf[T]) PassedD(path string) *T {
	r.D()
	if r.Lock != nil && r.Lock.blocks(path) {
		panic(errIllegalParameter)
	}
	return r.DW(path)
}

// Unhandled is RAISE exc of a method whose caller gives the exception no value: the program ends.
func Unhandled(name string) *RuntimeError {
	return &RuntimeError{Name: "RAISE_EXCEPTION", Text: "the exception " + name + " is not handled by the caller"}
}
