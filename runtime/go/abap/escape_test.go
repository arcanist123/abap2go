package abap

import (
	"bufio"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// The cells of escape( ), from testdata/escape_units.tsv and escape_functions.tsv (their headers explain the format).

var unitNotation = regexp.MustCompile(`\\u\{([0-9A-Fa-f]{1,4})\}`)

// escapeText is a text of a cell as UTF-16 code units: \u{hhhh} is the code unit, anything else stands for itself.
func escapeText(s string) string {
	var out strings.Builder
	last := 0
	for _, m := range unitNotation.FindAllStringSubmatchIndex(s, -1) {
		out.WriteString(FromUTF8(s[last:m[0]]))
		u, _ := strconv.ParseUint(s[m[2]:m[3]], 16, 16)
		out.WriteString(string([]byte{byte(u >> 8), byte(u)}))
		last = m[1]
	}
	out.WriteString(FromUTF8(s[last:]))
	return out.String()
}

// escapeNotation is the text of a result in the notation of the cells, in [].
func escapeNotation(t string) string {
	var out strings.Builder
	out.WriteByte('[')
	for i := 0; i < len(t); i += 2 {
		u := rune(t[i])<<8 | rune(t[i+1])
		switch {
		case u >= 0xD800 && u <= 0xDBFF && i+3 < len(t) && t[i+2]&0xFC == 0xDC:
			out.WriteString(ToUTF8(t[i : i+4]))
			i += 2
		case u < 32 || u >= 127 && u <= 159 || u == 0x2028 || u == 0x2029 || u == 0xFEFF || u == 0xFFFE || u == 0xFFFF || u >= 0xD800 && u <= 0xDFFF:
			out.WriteString(`\u{` + strings.ToUpper(strconv.FormatInt(int64(u)+0x10000, 16)[1:]) + `}`)
		default:
			out.WriteString(ToUTF8(t[i : i+2]))
		}
	}
	out.WriteByte(']')
	return out.String()
}

// The measured code units: every code unit of the formats of the line `# full:`, the sampled ones of the others.
func TestEscapeUnitsTable(t *testing.T) {
	file, err := os.Open(filepath.Join("testdata", "escape_units.tsv"))
	if err != nil {
		t.Fatal(err)
	}
	defer file.Close()
	full := map[int32]bool{}
	listed := map[int32]map[int]string{}
	sc := bufio.NewScanner(file)
	sc.Buffer(make([]byte, 1<<20), 1<<20)
	for sc.Scan() {
		line := sc.Text()
		if rest, ok := strings.CutPrefix(line, "# full: "); ok {
			for _, f := range strings.Fields(rest) {
				n, _ := strconv.Atoi(f)
				full[int32(n)] = true
			}
			continue
		}
		if line == "" || line[0] == '#' {
			continue
		}
		cols := strings.Split(line, "\t")
		if len(cols) != 3 {
			t.Fatalf("line %q", line)
		}
		f, _ := strconv.Atoi(cols[0])
		u, _ := strconv.ParseUint(cols[1], 16, 16)
		if listed[int32(f)] == nil {
			listed[int32(f)] = map[int]string{}
		}
		listed[int32(f)][int(u)] = cols[2]
	}
	sampled := func(u int) bool {
		return u < 768 || u%61 == 0 || u >= 2032 && u <= 2064 || u >= 8224 && u <= 8240 || u >= 55280 && u <= 57360 || u >= 65520
	}
	failed := 0
	for f, rows := range listed {
		for u := 0; u < 65536; u++ {
			if !full[f] && !sampled(u) {
				continue
			}
			unit := string([]byte{byte(u >> 8), byte(u)})
			want, ok := rows[u]
			if !ok {
				want = escapeNotation(unit)
			}
			r, err := Escape(unit, f)
			got := ""
			if err != nil {
				got = describe(err)
			} else {
				got = escapeNotation(r)
			}
			if got != want {
				if failed++; failed <= 40 {
					t.Errorf("format %d, code unit %04X: got %s, want %s", f, u, got, want)
				}
			}
		}
	}
	if len(listed) < 30 {
		t.Errorf("%d formats", len(listed))
	}
}

func TestEscapeFunctionsTable(t *testing.T) { runTable(t, "escape_functions.tsv", 3, 1, escapeCell) }

var (
	escapeOperand = regexp.MustCompile(`(\w+)=([\w.]+)\[([^\]]*)\]`)
	escapeCall    = regexp.MustCompile(`^escape\( (.*) \)$`)
)

// expression, operands, expected
func escapeCell(t *testing.T, cols []string, _ string) string {
	ops := map[string]*calcCellOperand{}
	var read []string
	for _, m := range escapeOperand.FindAllStringSubmatch(cols[1], -1) {
		typ := parseTypeName(t, m[2])
		var v any
		if isText(typ.Kind) {
			if unprogrammable(escapeText(m[3])) {
				panic(notRun("a text with U+0000, U+FEFF or half a pair of surrogates, which no text of a program holds"))
			}
			v = textLeft(escapeText(m[3]), typ.textLength(), ' ')
			if typ.Kind == KindString {
				v = escapeText(m[3])
			}
		} else {
			v = comparisonCellValue(t, typ, m[3])
		}
		ops[m[1]] = &calcCellOperand{t: typ, v: v}
		read = append(read, m[0])
	}
	if strings.Join(read, " ") != cols[1] {
		t.Fatalf("operands %q", cols[1])
	}
	r, err := escapeEval(t, ops, cols[0])
	if err != nil {
		return describe(err)
	}
	checkValue(t, TypeString, r)
	return escapeNotation(r)
}

// unprogrammable is whether a text, as UTF-16 code units, holds U+0000, U+FEFF or half a pair of surrogates. No text of
// a program holds them, so a cell with such an operand is not run (docs/spec/functions.md, "Escaping").
func unprogrammable(t string) bool {
	for i := 0; i < len(t); i += 2 {
		u := rune(t[i])<<8 | rune(t[i+1])
		switch {
		case u == 0 || u == 0xFEFF:
			return true
		case u >= 0xD800 && u <= 0xDBFF:
			if i+3 >= len(t) || t[i+2]&0xFC != 0xDC {
				return true
			}
			i += 2
		case u >= 0xDC00 && u <= 0xDFFF:
			return true
		}
	}
	return false
}

// splitTop splits at the separator where it is outside of parentheses, quotes and a template.
func splitTop(s, sep string) []string {
	var parts []string
	depth, start := 0, 0
	var quote byte
	for i := 0; i < len(s); i++ {
		c := s[i]
		switch {
		case quote != 0:
			if c == quote || quote == '|' && c == '|' {
				quote = 0
			}
		case c == '\'' || c == '`' || c == '|':
			quote = c
		case c == '(':
			depth++
		case c == ')':
			depth--
		case depth == 0 && strings.HasPrefix(s[i:], sep):
			parts = append(parts, s[start:i])
			start = i + len(sep)
			i += len(sep) - 1
		}
	}
	return append(parts, s[start:])
}

// escapeEval evaluates the expressions of the cells: escape( ), to_upper( ), strlen( ), && and the operands: data objects,
// subfields, text field and string literals and templates with data objects.
func escapeEval(t *testing.T, ops map[string]*calcCellOperand, expr string) (string, error) {
	expr = strings.TrimSpace(expr)
	if parts := splitTop(expr, " && "); len(parts) > 1 {
		var out string
		for _, p := range parts {
			r, err := escapeEval(t, ops, p)
			if err != nil {
				return "", err
			}
			out += r
		}
		return out, nil
	}
	if m := escapeCall.FindStringSubmatch(expr); m != nil {
		var val, format string
		for _, a := range splitNamed(m[1]) {
			switch a[0] {
			case "val":
				val = a[1]
			case "format":
				format = a[1]
			default:
				t.Fatalf("argument %q", a[0])
			}
		}
		text, err := escapeEval(t, ops, val)
		if err != nil {
			return "", err
		}
		n, err := strconv.Atoi(format)
		if err != nil {
			op := ops[format]
			if op == nil {
				t.Fatalf("format %q", format)
			}
			r, err := Convert(op.t, op.v, TypeI)
			if err != nil {
				return "", err
			}
			n = int(r.(int32))
		}
		return Escape(text, int32(n))
	}
	if m := regexp.MustCompile(`^to_upper\( (.*) \)$`).FindStringSubmatch(expr); m != nil {
		r, err := escapeEval(t, ops, m[1])
		return ToUpper(r), err
	}
	if m := regexp.MustCompile(`^strlen\( (.*) \)$`).FindStringSubmatch(expr); m != nil {
		r, err := escapeEval(t, ops, m[1])
		if err != nil {
			return "", err
		}
		s, err := Convert(TypeI, int32(textLen(r)), TypeString)
		return s.(string), err
	}
	switch {
	case strings.HasPrefix(expr, "|") && strings.HasSuffix(expr, "|"):
		var out string
		pieces, isExpr := templatePieces(expr[1 : len(expr)-1])
		for i, piece := range pieces {
			if !isExpr[i] {
				out += FromUTF8(piece)
				continue
			}
			r, err := escapeEval(t, ops, piece)
			if err != nil {
				return "", err
			}
			out += r
		}
		return out, nil
	case strings.HasPrefix(expr, "'") && strings.HasSuffix(expr, "'"):
		return textTrimRight(FromUTF8(expr[1:len(expr)-1]), " "), nil
	case strings.HasPrefix(expr, "`") && strings.HasSuffix(expr, "`"):
		return FromUTF8(expr[1 : len(expr)-1]), nil
	}
	r, err := resolveSubfield(t, ops, expr)
	if err != nil {
		return "", err
	}
	return CharArgument(r.t, r.v.(string)), nil
}

// splitNamed splits the arguments `name = value name = value` of a call at the names outside parentheses, quotes and
// templates; the values are expressions.
func splitNamed(s string) [][2]string {
	var out [][2]string
	depth := 0
	var quote byte
	var starts []int
	for i := 0; i < len(s); i++ {
		c := s[i]
		switch {
		case quote != 0:
			if c == quote {
				quote = 0
			}
		case c == '\'' || c == '`' || c == '|':
			quote = c
		case c == '(':
			depth++
		case c == ')':
			depth--
		case depth == 0 && (i == 0 || s[i-1] == ' ') && (strings.HasPrefix(s[i:], "val = ") || strings.HasPrefix(s[i:], "format = ")):
			starts = append(starts, i)
		}
	}
	for i, st := range starts {
		end := len(s)
		if i+1 < len(starts) {
			end = starts[i+1]
		}
		name, value, _ := strings.Cut(s[st:end], " = ")
		out = append(out, [2]string{name, strings.TrimSpace(value)})
	}
	return out
}

// templatePieces splits the inside of a template into its text and the expressions of its { } pairs.
func templatePieces(s string) (pieces []string, isExpr []bool) {
	for len(s) > 0 {
		i := strings.Index(s, "{ ")
		if i < 0 {
			return append(pieces, s), append(isExpr, false)
		}
		if i > 0 {
			pieces, isExpr = append(pieces, s[:i]), append(isExpr, false)
		}
		depth, j := 0, i
		for ; j < len(s); j++ {
			if s[j] == '{' {
				depth++
			} else if s[j] == '}' {
				if depth--; depth == 0 {
					break
				}
			}
		}
		pieces, isExpr = append(pieces, strings.TrimSpace(s[i+1:j])), append(isExpr, true)
		s = s[j+1:]
	}
	return
}
