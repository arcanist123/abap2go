package abap

import (
	"bufio"
	"errors"
	"flag"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// The runner of a rule table whose cells the runtime need not all pass yet. A cell
//   - passes, or
//   - is pending: it runs and its outcome differs. testdata/pending/<table> lists these cells, line for line, or
//   - is unsupported: the runtime lacks the operation, or cannot hold a value of the cell, or
//   - is not run: it says nothing about the generic path (a syntax error with static types, IN).
//
// The test fails when a cell that is not listed differs, when a listed cell passes, and when a listed line is no
// pending cell any more. After a change of the runtime or of a table, `go test ./abap -update-pending` rewrites the
// lists; every line it adds is a cell that differs, so read them.

var updatePending = flag.Bool("update-pending", false, "rewrite the lists of pending cells in testdata/pending")

// unsupported is the panic of a runner for a cell it cannot run, with what is missing.
type unsupported string

// notRun is the panic of a runner for a cell that is not one of the generic path, with the reason.
type notRun string

// runTable runs the cells of testdata/<name>. A cell is a line of tab-separated columns, the last `expected` of them
// its expected outcome; cell returns the outcome of the other columns, or panics with unsupported or notRun. A panic
// with an *Exception or a *RuntimeError is an outcome as an error is.
func runTable(t *testing.T, name string, columns, expected int, cell func(t *testing.T, cols []string, want string) string) {
	t.Helper()
	pendingFile := filepath.Join("testdata", "pending", name)
	listed := map[string]bool{}
	for _, line := range tableLines(t, pendingFile, true) {
		if line != "" && !strings.HasPrefix(line, "#") {
			listed[line] = true
		}
	}
	var pending []string
	cells, passed, failed := 0, 0, 0
	missing, excluded := map[string]int{}, map[string]int{}
	report := func(format string, args ...any) {
		t.Helper()
		if failed++; failed <= 60 {
			t.Errorf(format, args...)
		}
	}
	for i, text := range tableLines(t, filepath.Join("testdata", name), false) {
		if text == "" || strings.HasPrefix(text, "#") {
			continue
		}
		cols := strings.Split(text, "\t")
		if len(cols) != columns {
			t.Fatalf("line %d: %d columns", i+1, len(cols))
		}
		cells++
		want := expandRepeats(strings.Join(cols[columns-expected:], "\t"))
		got, skip := runCell(t, cell, cols, want)
		switch reason := skip.(type) {
		case unsupported:
			missing[string(reason)]++
			continue
		case notRun:
			excluded[string(reason)]++
			continue
		}
		isListed := listed[text]
		delete(listed, text)
		switch {
		case got == want:
			passed++
			if isListed && !*updatePending {
				report("line %d: passes now, remove it from %s: %s", i+1, pendingFile, text)
			}
		default:
			pending = append(pending, text)
			if !isListed && !*updatePending {
				report("line %d: %s: got %s, want %s", i+1, strings.Join(cols[:columns-expected], " "), short(got), short(want))
			}
		}
	}
	if *updatePending {
		writePending(t, pendingFile, pending)
	} else {
		stale := make([]string, 0, len(listed))
		for line := range listed {
			stale = append(stale, line)
		}
		slices.Sort(stale)
		for _, line := range stale {
			report("%s lists a line that is no pending cell: %s", pendingFile, line)
		}
	}
	if failed > 0 {
		t.Errorf("%d findings in %d cells", failed, cells)
	}
	summary := fmt.Sprintf("%s: %d cells, %d pass, %d pending, %d unsupported, %d not run", name, cells, passed,
		len(pending), total(missing), total(excluded))
	t.Log(summary + reasons("unsupported", missing) + reasons("not run", excluded))
}

// noEndSignal is the panic of noEnd while a cell runs: the statement would not finish.
type noEndSignal struct{}

func runCell(t *testing.T, cell func(*testing.T, []string, string) string, cols []string, want string) (got string, skip any) {
	saved := noEnd
	noEnd = func() { panic(noEndSignal{}) }
	defer func() {
		noEnd = saved
		switch r := recover().(type) {
		case nil:
		case noEndSignal:
			got = "NOEND"
		case unsupported, notRun:
			skip = r
		case *Exception:
			got = describe(r)
		case *RuntimeError:
			got = describe(r)
		default:
			got = fmt.Sprintf("PANIC: %v", r)
		}
	}()
	return cell(t, cols, want), nil
}

// attempt is f, an exception or runtime error it panics with returned as its error.
func attempt(f func() (any, error)) (r any, err error) {
	defer func() {
		if p := recover(); p != nil {
			e, ok := p.(error)
			var exc *Exception
			var rte *RuntimeError
			if !ok || !errors.As(e, &exc) && !errors.As(e, &rte) {
				panic(p)
			}
			r, err = nil, e
		}
	}()
	return f()
}

// tableLines are the lines of a file, without the CR of a checkout with CRLF line ends.
func tableLines(t *testing.T, file string, optional bool) []string {
	f, err := os.Open(file)
	if optional && errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	var lines []string
	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		lines = append(lines, strings.TrimSuffix(scanner.Text(), "\r"))
	}
	if err := scanner.Err(); err != nil {
		t.Fatal(err)
	}
	return lines
}

func writePending(t *testing.T, file string, cells []string) {
	if len(cells) == 0 {
		if err := os.Remove(file); err != nil && !errors.Is(err, fs.ErrNotExist) {
			t.Fatal(err)
		}
		return
	}
	header := "# Cells of ../" + filepath.Base(file) + " that run on the generic path and differ, see table_test.go.\n" +
		"# Remove a line once its cell passes.\n"
	if err := os.MkdirAll(filepath.Dir(file), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(file, []byte(header+strings.Join(cells, "\n")+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
}

var repeated = regexp.MustCompile(`[*0]\{(\d+)\}`)

// expandRepeats writes out *{n} and 0{n}, which stand for n asterisks and n zeros.
func expandRepeats(s string) string {
	return repeated.ReplaceAllStringFunc(s, func(m string) string {
		n, _ := strconv.Atoi(m[2 : len(m)-1])
		return strings.Repeat(m[:1], n)
	})
}

// short is an outcome as a message shows it: a long one is cut.
func short(s string) string {
	if len(s) > 120 {
		return fmt.Sprintf("%s... (%d bytes)", s[:100], len(s))
	}
	return s
}

func total(counts map[string]int) (n int) {
	for _, c := range counts {
		n += c
	}
	return n
}

func reasons(heading string, counts map[string]int) string {
	keys := make([]string, 0, len(counts))
	for k := range counts {
		keys = append(keys, k)
	}
	slices.Sort(keys)
	var b strings.Builder
	for _, k := range keys {
		fmt.Fprintf(&b, "\n  %s: %d, %s", heading, counts[k], k)
	}
	return b.String()
}
