package abap

// The objects of exceptions. An exception class is a class as every other one (objectref.go); what is special is how its
// objects travel: with the panic, and for an exception that the runtime raises only once CATCH ... INTO asks for one.

// Raise is RAISE EXCEPTION of the object, an ObjectOf, of the exception class with that key; nil where no object is wanted
// (Session.Wanted).
func Raise(class string, object any) {
	panic(&Exception{Class: class, Object: object})
}

// Raised is r for RAISE EXCEPTION r: the initial reference ends the program.
func (r ObjectOf[T]) Raised() ObjectOf[T] {
	if r.P == nil {
		panic(errNothingRaised)
	}
	return r
}

var errNothingRaised = &RuntimeError{Name: "OBJECTS_OBJREF_NOT_ASSIGNED", Text: "RAISE EXCEPTION with the initial reference"}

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
