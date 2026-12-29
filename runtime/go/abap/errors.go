package abap

import "strings"

// Exception is a class-based exception raised by a statement, such as CX_SY_CONVERSION_OVERFLOW, or by RAISE
// EXCEPTION (Raise). Generated code panics with it; a TRY that catches the class recovers it (Session.Try), otherwise
// the program ends with a runtime error.
type Exception struct {
	// Class is the key of the exception class: its name, upper case, for a local class <object>=<name>.
	Class string
	// Object is the object of the exception, an ObjectOf; nil for an exception the runtime raises, whose object
	// CATCH ... INTO and CLEANUP INTO create, and for one that nothing takes into a reference (Session.Wanted).
	Object any
	// Attributes are the values of instance attributes, by upper-case name, of an exception the runtime raises, such
	// as OFFSET, LENGTH and SIZE of CX_SY_RANGE_OUT_OF_BOUNDS or CLASSNAME of CX_SY_NO_HANDLER; the object that is created takes them.
	Attributes map[string]any
	// uncaught is where the exception was raised that nothing catches any more, as it left a CLEANUP block or a class
	// constructor; "" for any other.
	uncaught string
	// own is set for a copy made for this one raise, as those of the runtime are shared: it can keep its object.
	own bool
	// Previous is the exception whose object is the attribute PREVIOUS of one that the runtime raises, nil for none.
	Previous *Exception
	// resumable tells whether RESUME can go on behind the raise.
	resumable bool
	// route is the way to its handler, nil until it is decided (Session.search).
	route *route
}

func (e *Exception) Error() string { return e.Name() }

// Name is the name of the exception class, without the object of a local one.
func (e *Exception) Name() string { return e.Class[strings.IndexByte(e.Class, '=')+1:] }

// RuntimeError ends the program and cannot be caught, such as MOVE_NOT_SUPPORTED.
type RuntimeError struct {
	// Name is the runtime error, upper case.
	Name string
	// Text describes the cause.
	Text string
}

func (e *RuntimeError) Error() string { return e.Name + ": " + e.Text }

// The exceptions of the conversion rules.
const (
	CxConversionNoNumber     = "CX_SY_CONVERSION_NO_NUMBER"
	CxConversionOverflow     = "CX_SY_CONVERSION_OVERFLOW"
	CxConversionNoDateTime   = "CX_SY_CONVERSION_NO_DATE_TIME"
	CxConversionNotSupported = "CX_SY_CONVERSION_NOT_SUPPORTED"
)

var (
	errNoNumber     = &Exception{Class: CxConversionNoNumber}
	errOverflow     = &Exception{Class: CxConversionOverflow}
	errNoDateTime   = &Exception{Class: CxConversionNoDateTime}
	errNotSupported = &Exception{Class: CxConversionNotSupported}
)

// The exceptions of handling exceptions: one that a procedure does not declare, and RESUME of one that is not resumable.
const (
	CxNoHandler      = "CX_SY_NO_HANDLER"
	CxIllegalHandler = "CX_SY_ILLEGAL_HANDLER"
)

// The exceptions of string templates.
const (
	CxStrgFormat         = "CX_SY_STRG_FORMAT"
	CxStringSizeTooLarge = "CX_SY_STRING_SIZE_TOO_LARGE"
)

var (
	errStrgFormat         = &Exception{Class: CxStrgFormat}
	errStringSizeTooLarge = &Exception{Class: CxStringSizeTooLarge}
)

// The exceptions of arithmetic expressions.
const (
	CxArithmeticOverflow  = "CX_SY_ARITHMETIC_OVERFLOW"
	CxZerodivide          = "CX_SY_ZERODIVIDE"
	CxArgOutOfDomain      = "CX_SY_ARG_OUT_OF_DOMAIN"
	CxConversionRounding  = "CX_SY_CONVERSION_ROUNDING"
	CxOperationFailure    = "CX_SY_OPERATION_FAILURE"
	CxUnsupportedFunction = "CX_SY_UNSUPPORTED_FUNCTION"
)

var (
	errArithmeticOverflow  = &Exception{Class: CxArithmeticOverflow}
	errZerodivide          = &Exception{Class: CxZerodivide}
	errArgOutOfDomain      = &Exception{Class: CxArgOutOfDomain}
	errRounding            = &Exception{Class: CxConversionRounding}
	errOperationFailure    = &Exception{Class: CxOperationFailure}
	errUnsupportedFunction = &Exception{Class: CxUnsupportedFunction}
)
