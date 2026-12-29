package abap

import (
	"reflect"
	"unsafe"
)

// Objects of compiled code (docs/aot_for_abap.md, "Objects"). The generated code declares a struct for each class with
// its instance attributes as fields; an object reference is a pointer to it. How the object of an
// exception gets to its handler is in object.go.

// ObjectOf is a reference to an object whose attributes are T, nil for the initial reference.
type ObjectOf[T any] struct{ P *T }

// CxRefIsInitial is the class of the exception of a method called with the initial reference.
const CxRefIsInitial = "CX_SY_REF_IS_INITIAL"

// CxDynCallIllegalMethod is the class of the exception of an abstract method called while the constructor of its class
// runs.
const CxDynCallIllegalMethod = "CX_SY_DYN_CALL_ILLEGAL_METHOD"

// ErrIllegalMethod is raised by a call that finds no implementation for the class of the object.
var ErrIllegalMethod = &Exception{Class: CxDynCallIllegalMethod}

// IllegalMethod is ErrIllegalMethod with the names of the method and of the class that leaves it without an implementation.
func IllegalMethod(class, method string) *Exception {
	return &Exception{Class: CxDynCallIllegalMethod, Attributes: map[string]any{
		"CLASSNAME": FromUTF8(class), "METHODNAME": FromUTF8(method)}}
}

var (
	errRefIsInitial = &Exception{Class: CxRefIsInitial}
	// per the ABAP keyword documentation (abenobject_component_selector), an attribute accessed through the null
	// reference ends the program
	errObjectNotAssigned = &RuntimeError{Name: "OBJECTS_OBJREF_NOT_ASSIGNED", Text: "an attribute is accessed through the initial reference"}
)

// ObjectType is the type REF TO the class name, whose attributes it does not describe.
func ObjectType(name string) Type { return Type{Kind: KindRef, Class: name} }

// Bound is IS BOUND.
func (r ObjectOf[T]) Bound() bool { return r.P != nil }

// IsInitial is IS INITIAL.
func (r ObjectOf[T]) IsInitial() bool { return r.P == nil }

// D is the object r points at, for an attribute r->attr: OBJECTS_OBJREF_NOT_ASSIGNED for the initial reference.
func (r ObjectOf[T]) D() *T {
	if r.P == nil {
		panic(errObjectNotAssigned)
	}
	return r.P
}

// DW is D for an attribute that is written: nothing of an object is locked.
func (r ObjectOf[T]) DW(string) *T { return r.D() }

// PassedD is D for an attribute that a method it is passed to writes.
func (r ObjectOf[T]) PassedD(_, _, _ string) *T { return r.D() }

// PassedToD is PassedD where the method is called with an object: nothing of an object is locked.
func (r ObjectOf[T]) PassedToD(*bool, string) *T { return r.D() }

// Receiver is r for the call of an instance method with it: CX_SY_REF_IS_INITIAL for the initial reference.
func (r ObjectOf[T]) Receiver() ObjectOf[T] {
	if r.P == nil {
		panic(errRefIsInitial)
	}
	return r
}

// ObjectAs is the object o as one of T: T is the struct of a subclass, whose fields begin with those of B, or the other way
// round. The caller knows that the object is one of T, as the type of the reference says so.
func ObjectAs[T, B any](o *B) *T { return (*T)(unsafe.Pointer(o)) }

// Constructed, deferred while the constructor of a superclass runs, during which the object counts as one of that
// class, makes it one of the class it was before, also where an exception leaves the constructor.
func Constructed(place *int32, class int32) { *place = class }

// DropObject, deferred while the constructor that CREATE OBJECT calls runs, makes the target place initial where an
// exception leaves the constructor.
func DropObject[R any](place *R) {
	if r := recover(); r != nil {
		var initial R
		*place = initial
		panic(r)
	}
}

// ByObject is a, a static attribute of the class of r named as r->attr: OBJECTS_OBJREF_NOT_ASSIGNED for the initial
// reference, although no object is needed for it.
func ByObject[T, A any](r ObjectOf[T], a *A) *A {
	r.D()
	return a
}

// SameObject is a = b of object references: both initial, or both pointing at one object.
func SameObject[A, B any](a ObjectOf[A], b ObjectOf[B]) bool {
	return unsafe.Pointer(a.P) == unsafe.Pointer(b.P)
}

// CompareObject is SameObject inside a structure, a table or a key, as CompareRef: 0 or +1.
func CompareObject[A, B any](a ObjectOf[A], b ObjectOf[B]) int {
	if SameObject(a, b) {
		return 0
	}
	return 1
}

// ObjectKey is the object r points at as the key of a hashed table, nil for the initial reference.
func ObjectKey[T any](r ObjectOf[T]) Place { return Place(r.P) }

// genericObject is the value of the generic path for the object reference v: initial, or a place that holds nothing
// of the object, as the check of a cell looks at values only.
func genericObject(v reflect.Value) DataRef {
	if v.FieldByName("P").IsNil() {
		return DataRef{}
	}
	return DataRef{place: new(any)}
}

// CxMoveCast is the class of the exception of a cast to a class that the object is none of.
const CxMoveCast = "CX_SY_MOVE_CAST_ERROR"

// MoveCastError is CX_SY_MOVE_CAST_ERROR of an object of the class source cast to target, both absolute type names.
func MoveCastError(source, target string) *Exception {
	return &Exception{Class: CxMoveCast, Attributes: map[string]any{
		"SOURCE_TYPENAME": FromUTF8(source), "TARGET_TYPENAME": FromUTF8(target)}}
}
