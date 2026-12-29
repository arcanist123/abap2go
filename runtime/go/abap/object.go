package abap

// The objects of exceptions. An exception class is a class as every other one (objectref.go); what is special is how its
// objects travel: with the panic, and for an exception that the runtime raises only once CATCH ... INTO asks for one.

// Raise raises an exception of the runtime, of the class with that key; Session.Raise is RAISE EXCEPTION.
func Raise(class string, object any) {
	panic(&Exception{Class: class, Object: object})
}

// Shortdump is RAISE SHORTDUMP: a runtime error, which nothing catches, with the object of the exception class with that key.
func Shortdump(class string, object any) {
	e := &Exception{Class: class, Object: object}
	panic(&RuntimeError{Name: "RAISE_SHORTDUMP", Text: "the program ended itself with the exception " + e.Name()})
}

// Raised is r for RAISE EXCEPTION r and RAISE SHORTDUMP r: the initial reference ends the program.
func (r ObjectOf[T]) Raised() ObjectOf[T] {
	if r.P == nil {
		panic(errNothingRaised)
	}
	return r
}

var errNothingRaised = &RuntimeError{Name: "OBJECTS_OBJREF_NOT_ASSIGNED", Text: "RAISE with the initial reference"}

// Keep is the object, a new one for the exception x that the runtime raised, which x keeps on its way from a CLEANUP INTO
// to its handler.
func (x *Exception) Keep(object any) any {
	if x.own {
		x.Object = object
	}
	return object
}

// Attribute is the value of the attribute name (upper case) that the runtime gave the exception x, for its new object;
// initial where it gave none.
func Attribute[T any](x *Exception, name string, initial T) T {
	if v, ok := x.Attributes[name].(T); ok {
		return v
	}
	return initial
}
