package abap

import (
	"runtime"
	"slices"
	"strings"
)

// RAISING of the procedures. A procedure that an exception leaves must declare it, else the caller gets CX_SY_NO_HANDLER.
// Calls keep no record of that: the procedures are read from the Go stack where an exception is raised, so a call
// that raises nothing costs nothing.

// Declared is what the procedures of a program declare, a constant of the generated code.
type Declared struct {
	// Supers are the superclasses of the exception classes, by their keys.
	Supers map[string]string
	// Procedures are the Go functions of the procedures, by their names without the package.
	Procedures map[string]Raising
}

// Raising is the RAISING of a procedure: the classes named, by their keys, which stand for their subclasses too.
type Raising struct {
	Classes []string
	// Resumable are those named with RESUMABLE; an exception of another class cannot be resumed behind the procedure.
	Resumable []string
}

// passes tells whether every procedure declares the class.
func (d *Declared) passes(class string) bool {
	return class == CxNoHandler || class == CxIllegalHandler || d.names(noCheck, class)
}

var noCheck = []string{"CX_NO_CHECK"}

// names tells whether classes has the class or a superclass of it.
func (d *Declared) names(classes []string, class string) bool {
	for ; class != "" && len(classes) > 0; class = d.Supers[class] {
		if slices.Contains(classes, class) {
			return true
		}
	}
	return false
}

// place is what a call on the Go stack is to the search for a handler.
type place struct {
	kind    int
	raising *Raising
}

const (
	placeOther     = iota
	placeProcedure // a procedure of the program
	placeTry       // Session.tryBlock
	placeHandling  // Session.handling, below a CATCH BEFORE UNWIND block
)

// callStack is the calls that the search has yet to look at, innermost first.
type callStack struct {
	session *Session
	calls   []uintptr
}

func (s *Session) callStack() *callStack {
	calls := make([]uintptr, 64)
	for {
		n := runtime.Callers(3, calls)
		if n < len(calls) {
			return &callStack{s, calls[:n]}
		}
		calls = make([]uintptr, 4*len(calls))
	}
}

// next takes the next call off the stack that matters; false at its end.
func (c *callStack) next() (place, bool) {
	for len(c.calls) > 0 {
		p := c.session.placeOf(c.calls[0])
		c.calls = c.calls[1:]
		if p.kind != placeOther {
			return p, true
		}
	}
	return place{}, false
}

// leave goes on to the next TRY, or with skip to the mark of a CATCH BEFORE UNWIND block and past the TRYs below it. It is
// false where a procedure on the way does not declare the exception e; one that does not declare it with RESUMABLE
// makes it one that cannot be resumed.
func (c *callStack) leave(e *Exception, skip int) bool {
	for {
		p, ok := c.next()
		switch {
		case !ok:
			return true
		case p.kind == placeTry:
			return true
		case p.kind == placeHandling:
			for skip > 0 {
				if p, ok = c.next(); !ok {
					return true
				}
				if p.kind == placeTry {
					skip--
				}
			}
			return true
		case !c.session.Declared.names(p.raising.Classes, e.Class):
			return false
		case !c.session.Declared.names(p.raising.Resumable, e.Class):
			e.resumable = false
		}
	}
}

// placeOf is the place of the call that returns to pc, kept by pc as its name takes longer to find.
func (s *Session) placeOf(pc uintptr) place {
	if p, ok := s.places[pc]; ok {
		return p
	}
	frames := runtime.CallersFrames([]uintptr{pc})
	call, _ := frames.Next()
	name := call.Function[strings.LastIndexByte(call.Function, '/')+1:]
	var p place
	switch pack, function, _ := strings.Cut(name, "."); {
	case pack == "abap" && function == "(*Session).tryBlock":
		p.kind = placeTry
	case pack == "abap" && function == "(*Session).handling":
		p.kind = placeHandling
	default:
		if raising, ok := s.Declared.Procedures[function]; ok && pack != "abap" {
			p = place{placeProcedure, &raising}
		}
	}
	if s.places == nil {
		s.places = map[uintptr]place{}
	}
	s.places[pc] = p
	return p
}
