package abap

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
	"unicode"
	"unicode/utf8"
)

// The cells of the dataset statements, from testdata/datasets.tsv (its header explains the format), run on the
// runtime's functions as the compiler's generic path calls them, each cell in a folder of its own. A small interpreter
// runs the statements of a cell.

func TestDatasetTable(t *testing.T) { runTable(t, "datasets.tsv", 4, 1, datasetCell) }

var (
	datasetOperand = regexp.MustCompile(`^(\w+)=string\[(.*)\]$`)
	datasetFile    = regexp.MustCompile(`^(\w+)=(-|\[(.*)\])$`)
	datasetOpen    = regexp.MustCompile(`^OPEN DATASET (\w+) FOR (INPUT|OUTPUT) IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED$`)
	datasetRead    = regexp.MustCompile(`^READ DATASET (\w+) INTO (\w+)$`)
	datasetSend    = regexp.MustCompile(`^TRANSFER (\w+) TO (\w+)( NO END OF LINE)?$`)
	datasetClose   = regexp.MustCompile(`^CLOSE DATASET (\w+)$`)
	datasetLiteral = regexp.MustCompile("^(\\w+) = `([^`]*)`$")
	datasetPrefix  = regexp.MustCompile(`^(\w+) = (\w+)\((\d+)\)$`)
)

// statements, operands, files, expected
func datasetCell(t *testing.T, cols []string, want string) string {
	dir := t.TempDir()
	session := &Session{Sy: Sy{Subrc: 99}}
	defer session.closeDatasets()
	values := map[string]string{}
	var names, files []string
	for _, op := range splitOperands(cols[1]) {
		m := datasetOperand.FindStringSubmatch(op)
		if m == nil {
			panic(fmt.Sprintf("operand %q", op))
		}
		values[m[1]] = FromUTF8(string(unescapeBytes(m[2])))
		names = append(names, m[1])
	}
	path := func(file string) string { return filepath.Join(dir, file+".txt") }
	dataset := func(file string) string { return FromUTF8(path(file)) }
	for _, f := range splitOperands(cols[2]) {
		m := datasetFile.FindStringSubmatch(f)
		if m == nil {
			panic(fmt.Sprintf("file %q", f))
		}
		files = append(files, m[1])
		if m[2] != "-" {
			if err := os.WriteFile(path(m[1]), unescapeBytes(m[3]), 0o644); err != nil {
				t.Fatal(err)
			}
		}
	}
	show := func() string {
		var out []string
		for _, name := range names {
			out = append(out, fmt.Sprintf("%s=[%s]", name, escapeBytes([]byte(ToUTF8(values[name])))))
		}
		// what was written reaches the file when the program ends
		session.closeDatasets()
		for _, f := range files {
			b, err := os.ReadFile(path(f))
			if os.IsNotExist(err) {
				out = append(out, f+"=-")
				continue
			}
			if err != nil {
				t.Fatal(err)
			}
			out = append(out, fmt.Sprintf("%s=[%s]", f, escapeBytes(b)))
		}
		return strings.Join(out, " ")
	}
	end := func() (end string) {
		defer func() {
			if r := recover(); r != nil {
				e, ok := r.(*Exception)
				if !ok {
					panic(r)
				}
				end = "EXC:" + e.Class
			}
		}()
		for _, s := range splitStatements(cols[0]) {
			session.runDataset(s, values, dataset)
		}
		return ""
	}()
	if end != "" {
		return end + " " + show()
	}
	return show() + " sy-subrc=" + strconv.Itoa(int(session.Sy.Subrc))
}

// runDataset runs one statement of a cell, without its period.
func (session *Session) runDataset(s string, values map[string]string, dataset func(string) string) {
	if m := datasetOpen.FindStringSubmatch(s); m != nil {
		session.Sy.Subrc = OpenDataset(session, dataset(m[1]), m[2] == "OUTPUT")
	} else if m := datasetRead.FindStringSubmatch(s); m != nil {
		v := values[m[2]]
		session.Sy.Subrc = ReadDataset(session, dataset(m[1]), &v)
		values[m[2]] = v
	} else if m := datasetSend.FindStringSubmatch(s); m != nil {
		TransferDataset(session, dataset(m[2]), values[m[1]], m[3] != "")
		session.Sy.Subrc = 0
	} else if m := datasetClose.FindStringSubmatch(s); m != nil {
		CloseDataset(session, dataset(m[1]))
		session.Sy.Subrc = 0
	} else if m := datasetLiteral.FindStringSubmatch(s); m != nil {
		values[m[1]] = FromUTF8(m[2])
	} else if m := datasetPrefix.FindStringSubmatch(s); m != nil {
		n, _ := strconv.Atoi(m[3])
		values[m[1]] = values[m[2]][:2*n]
	} else {
		panic(fmt.Sprintf("statement %q", s))
	}
}

// unescapeBytes is the bytes of the notation of testdata/datasets.tsv.
func unescapeBytes(s string) []byte {
	var b []byte
	for i := 0; i < len(s); i++ {
		if s[i] != '\\' {
			b = append(b, s[i])
			continue
		}
		i++
		switch s[i] {
		case 'n':
			b = append(b, '\n')
		case 'r':
			b = append(b, '\r')
		case 't':
			b = append(b, '\t')
		case '\\':
			b = append(b, '\\')
		case 'x':
			v, err := strconv.ParseUint(s[i+1:i+3], 16, 8)
			if err != nil {
				panic(fmt.Sprintf("escape in %q", s))
			}
			b = append(b, byte(v))
			i += 2
		default:
			panic(fmt.Sprintf("escape in %q", s))
		}
	}
	return b
}

// escapeBytes is b in the notation of testdata/datasets.tsv.
func escapeBytes(b []byte) string {
	var out strings.Builder
	for len(b) > 0 {
		r, size := utf8.DecodeRune(b)
		switch {
		case r == '\n':
			out.WriteString(`\n`)
		case r == '\r':
			out.WriteString(`\r`)
		case r == '\t':
			out.WriteString(`\t`)
		case r == '\\':
			out.WriteString(`\\`)
		case r != ']' && (r != utf8.RuneError || size > 1) && unicode.IsGraphic(r):
			out.Write(b[:size])
		default:
			for _, c := range b[:size] {
				fmt.Fprintf(&out, `\x%02X`, c)
			}
		}
		b = b[size:]
	}
	return out.String()
}
