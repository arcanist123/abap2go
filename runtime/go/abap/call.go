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

// IllegalParameter is the exception of the method of the class called with the key of a sorted or hashed table, or with a
// literal, as the actual parameter of a parameter that it can write.
func IllegalParameter(class, method string) *Exception {
	return &Exception{Class: "CX_SY_DYN_CALL_ILLEGAL_TYPE", Attributes: map[string]any{
		"CLASSNAME": FromUTF8(class), "METHODNAME": FromUTF8(method)}}
}

// Passed is the place of the field symbol r, written at path by the method of the class it is passed to: as W, with an
// exception instead of the runtime error, raised by the call.
func (r RefOf[T]) Passed(class, method, path string) *T {
	r.R()
	if r.Lock != nil && r.Lock.blocks(path) {
		panic(IllegalParameter(class, method))
	}
	return r.W(path)
}

// PassedD is Passed of a dereferenced data reference, as DW.
func (r RefOf[T]) PassedD(class, method, path string) *T {
	r.D()
	if r.Lock != nil && r.Lock.blocks(path) {
		panic(IllegalParameter(class, method))
	}
	return r.DW(path)
}

// PassedTo is Passed for a method called with an object, which is checked first: it sets illegal, which Accept reads.
func (r RefOf[T]) PassedTo(illegal *bool, path string) *T {
	r.R()
	if r.Lock != nil && r.Lock.blocks(path) {
		*illegal = true
		return r.P
	}
	return r.W(path)
}

// PassedToD is PassedTo of a dereferenced data reference.
func (r RefOf[T]) PassedToD(illegal *bool, path string) *T {
	r.D()
	if r.Lock != nil && r.Lock.blocks(path) {
		*illegal = true
		return r.P
	}
	return r.DW(path)
}

// Accept is the object that the method of the class is called with, behind its actual parameters: it raises the exception
// of one that PassedTo found illegal.
func Accept[R any](object R, illegal *bool, class, method string) R {
	if *illegal {
		panic(IllegalParameter(class, method))
	}
	return object
}

// AcceptOf is Accept where the class of the object decides which class has the method.
func AcceptOf[R any](object R, illegal *bool, class func(R) string, method string) R {
	if *illegal {
		panic(IllegalParameter(class(object), method))
	}
	return object
}

// Unhandled is RAISE exc of a method whose caller gives the exception no value: the program ends.
func Unhandled(name string) *RuntimeError {
	return &RuntimeError{Name: "RAISE_EXCEPTION", Text: "the exception " + name + " is not handled by the caller"}
}
