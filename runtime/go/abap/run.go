package abap

import (
	"errors"
	"fmt"
	"io"
	"os"
)

// Usage is the command line of a compiled root.
const Usage = "usage: <program> [--user-setup <file> [--user <name>]]"

// Run runs a compiled root in session, which it sets up for the user the command line names (the default settings
// without arguments). The session is the one embedded in the session type of the program (docs/aot_for_abap.md,
// "Data-dependent differences", item 9). An exception nobody catches, or a runtime error, ends the program as a
// runtime error does in ABAP: what was already written stays written, also the output of a list line not yet
// finished, a message goes to standard error and the exit code is 1. A command line or user setup that cannot be
// used ends it with exit code 2 before the root runs.
func Run(session *Session, root func()) {
	user, err := sessionFromArgs(os.Args[1:])
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n%s\n", err, Usage)
		os.Exit(2)
	}
	*session = *user
	if err := run(root, session); err != nil {
		reportRuntimeError(os.Stderr, err)
		os.Exit(1)
	}
}

func run(root func(), session *Session) (err error) {
	// the files left open are closed when the program ends, also by a runtime error
	defer session.closeDatasets()
	defer func() {
		if r := recover(); r != nil {
			var exc *Exception
			var rte *RuntimeError
			if e, ok := r.(error); ok && (errors.As(e, &exc) || errors.As(e, &rte)) {
				err = e
				if session.List != nil {
					session.List.End()
				}
				return
			}
			panic(r)
		}
	}()
	session.Sy.start(session.Settings, now())
	root()
	return nil
}

func reportRuntimeError(w io.Writer, err error) {
	var exc *Exception
	if errors.As(err, &exc) {
		fmt.Fprintf(w, "runtime error: exception %s not caught%s\n", exc.Name(), exc.uncaught)
		return
	}
	fmt.Fprintf(w, "runtime error: %v\n", err)
}
