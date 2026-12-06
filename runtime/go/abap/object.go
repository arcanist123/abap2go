package abap

// The instances of exception classes: RAISE EXCEPTION, CATCH ... INTO and the attributes read through a reference
// (docs/bootstrap_subset.md, "The exception class"). Generated code declares a struct for each exception class it
// raises or catches into a reference, with the class's instance attributes as fields; an object reference is a
// pointer to it, nil for the initial reference.

// Raise is RAISE EXCEPTION of the instance object of the exception class, upper case.
func Raise(class string, object any) {
	panic(&Exception{Class: class, Object: object})
}

// Caught is the instance of the exception class that x holds, for CATCH ... INTO a reference to that class. An
// exception the runtime raised has none yet: then a new one, made by create, with its attributes initial.
func Caught[T any](x *Exception, create func() *T) *T {
	if o, ok := x.Object.(*T); ok {
		return o
	}
	return create()
}

// Deref is the object a reference points to, for an attribute read through it. The initial reference ends the
// program: per the ABAP keyword documentation, an attribute accessed through the null reference raises the
// uncatchable OBJECTS_OBJREF_NOT_ASSIGNED.
func Deref[T any](ref *T) *T {
	if ref == nil {
		panic(&RuntimeError{Name: "OBJECTS_OBJREF_NOT_ASSIGNED", Text: "an attribute is accessed through the initial reference"})
	}
	return ref
}
