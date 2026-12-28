package abap

// TRY ... CATCH ... CLEANUP ... ENDTRY, and the statements whose exception leaves a value in their target.
//
// An exception is a panic with an *Exception. Each TRY that is running has a frame on the session's handler stack:
// its CATCH clauses. Whether anything handles an exception is decided before any CLEANUP runs, as
// ABAP decides it where the exception is raised: an exception no frame catches ends the program without running a
// CLEANUP block, and one that is caught further out runs the CLEANUP blocks of the TRYs it leaves, innermost first,
// before its CATCH block. A runtime error (*RuntimeError) is never caught and runs no CLEANUP.

// Catch is a CATCH clause. The generated code creates those of a TRY once.
type Catch struct {
	// Into tells whether the clause takes the object of the exception, CATCH ... INTO.
	Into bool
	// Classes are the exception classes it catches: the classes named and all their subclasses, by their keys: the
	// name of a global class, upper case, and <object>=<name> for a local one.
	Classes []string
}

// frame is a TRY that is running.
type frame struct {
	catches []Catch
	// seen tells whether its CLEANUP block takes the object of the exception, CLEANUP INTO.
	seen bool
}

// Retry is the jump a CATCH block returns for RETRY: the TRY block runs again.
const Retry = "retry"

// Try runs one TRY control structure and returns the jump that left it ("" when it ended normally).
//
// body is the TRY block. catches holds the CATCH clauses in order. handler runs CATCH clause k with the exception x;
// cleanup is the CLEANUP block, nil without one, and seen tells whether it takes the object of the exception. body and
// handler return "" to go on after ENDTRY, Retry (handler only) to run the TRY block again, or a jump of the generated
// code (EXIT, CONTINUE or CHECK of a loop outside the TRY), which Try returns.
//
// sy-index is set back to its value at the start of the TRY block before a CATCH or CLEANUP block runs, and when
// RETRY runs it again: an exception or a RETRY that leaves a loop sets it back as the end of the loop does, and only
// loops change it.
func (s *Session) Try(body func() string, catches []Catch, handler func(k int, x *Exception) string, cleanup func(x *Exception), seen bool) string {
	index := s.Sy.Index
	for {
		k, x, jump := s.tryBlock(body, catches, cleanup, seen)
		if k < 0 {
			return jump
		}
		if jump = handler(k, x); jump != Retry {
			return jump
		}
		s.Sy.Index = index
	}
}

// tryBlock runs the TRY block: k is the CATCH clause that caught the exception x, -1 if none was raised.
func (s *Session) tryBlock(body func() string, catches []Catch, cleanup func(x *Exception), seen bool) (k int, x *Exception, jump string) {
	index := s.Sy.Index
	depth := len(s.handlers)
	loops := len(s.loops)
	s.handlers = append(s.handlers, frame{catches, seen})
	defer func() {
		s.handlers = s.handlers[:depth]
		r := recover()
		if r == nil {
			return
		}
		e, ok := r.(*Exception)
		if !ok || e.uncaught != "" {
			panic(r)
		}
		k, x = catching(catches, e.Class), e
		if k < 0 && !s.handled(e.Class) {
			panic(e) // nobody catches it: the program ends, no CLEANUP runs
		}
		s.Sy.Index = index
		// the LOOPs the exception left end
		s.endLoops(loops, false)
		if k < 0 {
			if cleanup != nil {
				if seen && e.Object == nil {
					// the object that the CLEANUP block creates is the one that the handler gets
					own := *e
					own.own = true
					e = &own
				}
				s.closed(func() { cleanup(e) }, " in a CLEANUP block")
			}
			panic(e)
		}
	}()
	return -1, nil, body()
}

// Construct runs a class constructor. As no user of a class knows whether it is the first one, no TRY around the use
// catches an exception that leaves the constructor: it ends the program.
func (s *Session) Construct(constructor func()) {
	s.closed(constructor, " in a class constructor")
}

// closed runs a block that no exception leaves: the handlers of the TRYs around it do not apply inside it, and an
// exception it does not handle itself ends the program. where says so in the message.
func (s *Session) closed(block func(), where string) {
	saved := s.handlers
	s.handlers = nil
	defer func() {
		s.handlers = saved
		if r := recover(); r != nil {
			if e, ok := r.(*Exception); ok {
				if e.uncaught == "" {
					e = &Exception{Class: e.Class, Object: e.Object, uncaught: where}
				}
				panic(e)
			}
			panic(r)
		}
	}()
	block()
}

// handled tells whether a running TRY catches class.
func (s *Session) handled(class string) bool {
	for _, f := range s.handlers {
		if catching(f.catches, class) >= 0 {
			return true
		}
	}
	return false
}

// Wanted tells whether RAISE EXCEPTION TYPE creates the object of the exception class: per the ABAP keyword documentation
// (abapraise_exception_class), only where the CATCH clause that catches it or a CLEANUP on the way there takes it into a
// reference, or where nothing catches it.
func (s *Session) Wanted(class string) bool {
	for i := len(s.handlers) - 1; i >= 0; i-- {
		f := s.handlers[i]
		if k := catching(f.catches, class); k >= 0 {
			return f.catches[k].Into
		}
		if f.seen {
			return true
		}
	}
	return true
}

// catching is the first CATCH clause that catches class, -1 if none does.
func catching(catches []Catch, class string) int {
	for k := range catches {
		for _, c := range catches[k].Classes {
			if c == class {
				return k
			}
		}
	}
	return -1
}

// Move is dst = v for a variable of type t: v of type src converted by the conversion rules. When the conversion
// raises an exception, the value it leaves is stored
// first.
func Move[T any](dst *T, src Type, v any, t Type) {
	r, err := Convert(src, v, t)
	store(dst, r, err)
}

// MoveTo is Move for a target known as a setter, such as a subfield.
func MoveTo[T any](set func(T), src Type, v any, t Type) {
	r, err := Convert(src, v, t)
	storeTo(set, r, err)
}

// Compute is dst = e for a result field of type t, storing the value an exception leaves first, as Move does.
func Compute[T any](dst *T, e Expr, t Type) {
	r, err := Calculate(e, t)
	store(dst, r, err)
}

// ComputeTo is Compute for a target known as a setter, such as a subfield.
func ComputeTo[T any](set func(T), e Expr, t Type) {
	r, err := Calculate(e, t)
	storeTo(set, r, err)
}

func store[T any](dst *T, r any, err error) {
	if r != nil {
		*dst = r.(T)
	}
	if err != nil {
		panic(err)
	}
}

func storeTo[T any](set func(T), r any, err error) {
	if r != nil {
		set(r.(T))
	}
	if err != nil {
		panic(err)
	}
}
