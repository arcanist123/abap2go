package abap

// TRY ... CATCH ... CLEANUP ... ENDTRY, and the statements whose exception leaves a value in their target.
//
// An exception is a panic with an *Exception. Each TRY that is running has a frame on the session's handler stack:
// its CATCH clauses. Which one handles an exception is decided once (Session.search), before any CLEANUP runs, as
// ABAP decides it where the exception is raised: an exception no frame catches ends the program without running a
// CLEANUP block, and one that is caught further out runs the CLEANUP blocks of the TRYs it leaves, innermost first,
// before its CATCH block. A runtime error (*RuntimeError) is never caught and runs no CLEANUP.
//
// A CATCH BEFORE UNWIND block runs while the procedures that the exception leaves still exist: on top of the Go stack,
// from RAISE EXCEPTION, or for an exception of the runtime from the deferred function of the innermost TRY. RESUME
// returns from it to the RAISE; otherwise the panic that leaves the TRY begins, or goes on, behind it.

// Catch is a CATCH clause. The generated code creates those of a TRY once.
type Catch struct {
	// Into tells whether the clause takes the object of the exception, CATCH ... INTO.
	Into bool
	// Before is BEFORE UNWIND.
	Before bool
	// Classes are the exception classes it catches: the classes named and all their subclasses, by their keys: the
	// name of a global class, upper case, and <object>=<name> for a local one.
	Classes []string
}

// frame is a TRY that is running, or the mark of a CATCH BEFORE UNWIND block that is running.
type frame struct {
	catches []Catch
	// seen tells whether its CLEANUP block takes the object of the exception, CLEANUP INTO.
	seen bool
	// handler runs its CATCH clauses.
	handler func(k int, x *Exception) string
	// handling is set while its CATCH BEFORE UNWIND block runs: an exception that leaves the block runs no CLEANUP of
	// this TRY.
	handling bool
	// skip is the number of TRYs on the Go stack below the mark that the block does not belong to: those that the
	// exception it handles leaves, and its own. 0 for a TRY.
	skip int
}

// route is the way of an exception, decided where it was raised.
type route struct {
	// at is the frame that handles it, by its place on the handler stack, -1 for none; k is the CATCH clause.
	at, k int
	// wanted tells whether a reference takes its object on the way, or nothing handles it.
	wanted bool
	// before: its CATCH clause is BEFORE UNWIND. done: that block has run, and jump left it.
	before, done bool
	jump         string
	// second is the exception of the class CX_SY_NO_HANDLER that the frames up to border see, as a procedure in front of them
	// does not declare the exception; border is -1 without one.
	second *Exception
	border int
}

// seen is the exception e as the frame at the place depth sees it.
func (e *Exception) seen(depth int) *Exception {
	if depth <= e.route.border {
		return e.route.second
	}
	return e
}

// Retry is the jump a CATCH block returns for RETRY: the TRY block runs again.
const Retry = "retry"

// Resumed is the jump a CATCH BEFORE UNWIND block returns for RESUME (Session.Resume).
const Resumed = "resume"

// Try runs one TRY control structure and returns the jump that left it ("" when it ended normally).
//
// body is the TRY block. catches holds the CATCH clauses in order. handler runs CATCH clause k with the exception x;
// cleanup is the CLEANUP block, nil without one, and seen tells whether it takes the object of the exception. body and
// handler return "" to go on after ENDTRY, Retry (handler only) to run the TRY block again, or a jump of the generated
// code (EXIT, CONTINUE or CHECK of a loop outside the TRY), which Try returns.
//
// sy-index is set back to its value at the start of the TRY block before a CATCH or CLEANUP block runs, and when
// RETRY runs it again: an exception or a RETRY that leaves a loop sets it back as the end of the loop does, and only
// loops change it. So does sy-tabix, for the LOOPs the exception left. A CATCH BEFORE UNWIND block still finds both as they
// were where the exception was raised.
func (s *Session) Try(body func() string, catches []Catch, handler func(k int, x *Exception) string, cleanup func(x *Exception), seen bool) string {
	index := s.Sy.Index
	for {
		k, x, jump := s.tryBlock(body, catches, handler, cleanup, seen)
		if k >= 0 {
			jump = handler(k, x)
		}
		if jump != Retry {
			return jump
		}
		s.Sy.Index = index
	}
}

// tryBlock runs the TRY block: k is the CATCH clause that caught the exception x and has yet to run, -1 if there is none.
func (s *Session) tryBlock(body func() string, catches []Catch, handler func(k int, x *Exception) string, cleanup func(x *Exception), seen bool) (k int, x *Exception, jump string) {
	index := s.Sy.Index
	depth := len(s.handlers)
	loops := len(s.loops)
	s.handlers = append(s.handlers, frame{catches: catches, seen: seen, handler: handler})
	defer func() {
		r := recover()
		if r == nil {
			s.handlers = s.handlers[:depth]
			return
		}
		e, ok := r.(*Exception)
		if !ok || e.uncaught != "" {
			s.handlers = s.handlers[:depth]
			panic(r)
		}
		e = s.routed(e)
		handling := s.handlers[depth].handling
		s.handlers = s.handlers[:depth]
		way := e.route
		if way.at < 0 {
			panic(e) // nobody catches it: the program ends, no CLEANUP runs
		}
		s.Sy.Index = index
		// the LOOPs the exception left end
		s.abandonLoops(loops)
		if way.at == depth {
			k, x, jump = way.k, e.seen(depth), way.jump
			if way.done {
				k = -1
			}
			return
		}
		if cleanup != nil && !handling {
			s.closed(func() { cleanup(e.seen(depth)) }, " in a CLEANUP block")
		}
		panic(e)
	}()
	return -1, nil, body()
}

// Raise is RAISE EXCEPTION of the object, an ObjectOf, of the exception class with that key, nil where no object is
// wanted (Session.Wanted). It returns only for RAISE RESUMABLE EXCEPTION, once a handler has left with RESUME.
func (s *Session) Raise(class string, object any, resumable bool) {
	e := &Exception{Class: class, Object: object, resumable: resumable, own: true}
	s.search(e)
	if e.route.before {
		if e = s.before(e); e == nil {
			return
		}
	}
	panic(e)
}

// Resume is RESUME in a CATCH BEFORE UNWIND block for the exception x: CX_SY_ILLEGAL_HANDLER where x is not resumable. The
// block then returns Resumed.
func (s *Session) Resume(x *Exception) string {
	if !x.resumable {
		e := &Exception{Class: CxIllegalHandler, own: true}
		if x.Object != nil {
			e.Previous = x
		}
		panic(e)
	}
	return Resumed
}

// Resumable tells whether RESUME is possible for x, the attribute IS_RESUMABLE of its object.
func (e *Exception) Resumable() bool { return e.resumable }

// routed is the exception that goes on from here: e with its route, once its CATCH BEFORE UNWIND block has run if it has
// one, or the exception that left that block. Those of the runtime are shared, so e becomes a copy that can keep its object.
func (s *Session) routed(e *Exception) *Exception {
	if e.route != nil {
		return e
	}
	own := *e
	own.own = true
	s.search(&own)
	if own.route.before {
		return s.before(&own)
	}
	return &own
}

// before runs the CATCH BEFORE UNWIND block that handles e. It returns nil for RESUME, otherwise the exception that
// leaves the procedures now: e, or the one that left the block.
func (s *Session) before(e *Exception) (out *Exception) {
	saved, loops := s.handlers, len(s.loops)
	way := e.route
	skip := 0
	for _, f := range saved[way.at:] {
		skip += max(f.skip, 1)
	}
	try := &saved[way.at]
	try.handling = true
	s.handlers = append(saved[:way.at:way.at], frame{skip: skip})
	defer func() {
		if r := recover(); r != nil {
			x, ok := r.(*Exception)
			if !ok || x.uncaught != "" {
				panic(r)
			}
			out = s.routed(x)
		}
		s.abandonLoops(loops)
		s.handlers = saved
	}()
	way.jump = s.handling(try.handler, way.k, e.seen(way.at))
	if way.jump == Resumed {
		try.handling = false
		return nil
	}
	way.done = true
	return e
}

// handling calls the CATCH BEFORE UNWIND block. The search finds it on the Go stack by its name.
//
//go:noinline
func (s *Session) handling(handler func(k int, x *Exception) string, k int, x *Exception) string {
	return handler(k, x)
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

// Wanted tells whether RAISE EXCEPTION TYPE creates the object of the exception class: per the ABAP keyword documentation
// (abapraise_exception_class), only where the CATCH clause that catches it or a CLEANUP on the way there takes it into a
// reference, or where nothing catches it.
func (s *Session) Wanted(class string) bool {
	e := &Exception{Class: class}
	s.search(e)
	return e.route.wanted
}

// search gives e its route: the first CATCH clause that catches it, from the innermost TRY outwards. A procedure that it
// leaves on the way and that does not declare it makes CX_SY_NO_HANDLER of it.
func (s *Session) search(e *Exception) {
	way := &route{at: -1, border: -1}
	e.route = way
	now := e
	var calls *callStack
	if s.Declared != nil && !s.Declared.passes(e.Class) {
		calls = s.callStack()
	}
	for i := len(s.handlers) - 1; i >= 0; i-- {
		f := s.handlers[i]
		if calls != nil {
			if !calls.leave(e, f.skip) {
				now = &Exception{Class: CxNoHandler, Previous: e, own: true, route: way,
					Attributes: map[string]any{"CLASSNAME": FromUTF8(e.Name())}}
				way.second, way.border = now, i
				calls = nil // of a class that every procedure declares
			}
		}
		if k := catching(f.catches, now.Class); k >= 0 {
			way.at, way.k, way.before = i, k, f.catches[k].Before
			way.wanted = way.wanted || f.catches[k].Into
			return
		}
		way.wanted = way.wanted || f.seen
	}
	way.wanted = true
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
