package abap

// Exception is a class-based exception raised by a statement, such as CX_SY_CONVERSION_OVERFLOW, or by RAISE
// EXCEPTION (Raise). Generated code panics with it; a TRY that catches the class recovers it (Session.Try), otherwise
// the program ends with a runtime error.
type Exception struct {
	// Class is the exception class name, upper case.
	Class string
	// Object is the instance of the exception class, a pointer to the struct generated code declares for the class;
	// nil for an exception the runtime raises, whose instance CATCH ... INTO creates (Caught).
	Object any
	// Attributes are the values of instance attributes, by upper-case name, of an exception the runtime raises, such
	// as OFFSET, LENGTH and SIZE of CX_SY_RANGE_OUT_OF_BOUNDS; the instance CATCH ... INTO creates takes them.
	Attributes map[string]any
	// uncaught is where the exception was raised that nothing catches any more, as it left a CLEANUP block or a class
	// constructor; "" for any other.
	uncaught string
}

func (e *Exception) Error() string { return e.Class }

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
