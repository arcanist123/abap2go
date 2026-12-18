package abap

import (
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// The cells of the table forms of the string statements and functions, from testdata/string_table.tsv, run by the runner
// of reference.tsv (TestReferenceTable): CONCATENATE LINES OF and SPLIT … INTO TABLE here, concat_lines_of( ) in
// (*expressionCell).call.

// stringTableStatement runs CONCATENATE LINES OF or SPLIT … INTO TABLE and reports whether toks was one.
func (c *refCell) stringTableStatement(toks []string) (bool, error) {
	switch {
	case len(toks) > 3 && toks[0] == "CONCATENATE" && toks[1] == "LINES" && toks[2] == "OF":
		return true, c.concatenateLines(toks)
	case len(toks) > 5 && toks[0] == "SPLIT" && slices.Contains(toks, "TABLE"):
		return true, c.splitIntoTable(toks)
	case len(toks) == 5 && toks[0] == "DESCRIBE" && toks[1] == "TABLE" && toks[3] == "KIND":
		typ, ref, err := c.place(toks[2])
		if err != nil {
			return true, err
		}
		kind, _, _ := DescribeTable(typ, ref.Value().(*Table))
		kt, kref, err := c.place(toks[4])
		if err != nil {
			return true, err
		}
		v, _ := StoreText(kt, goText(kind))
		return true, kref.Store(v)
	}
	return false, nil
}

// stringMode splits the additions IN BYTE MODE and IN CHARACTER MODE off the end of a statement, and reports byte mode.
func stringMode(toks []string) ([]string, bool) {
	byteMode := false
	if i := slices.Index(toks, "IN"); i > 0 && i+2 < len(toks) && toks[i+2] == "MODE" {
		byteMode = toks[i+1] == "BYTE"
		toks = slices.Delete(slices.Clone(toks), i, i+3)
	}
	return toks, byteMode
}

// concatenateLines is CONCATENATE LINES OF itab INTO result [IN … MODE] [SEPARATED BY sep] [RESPECTING BLANKS]: the
// table and the separator are read before the result is assigned.
func (c *refCell) concatenateLines(toks []string) error {
	toks, byteMode := stringMode(toks)
	respecting := false
	if n := len(toks); toks[n-2] == "RESPECTING" {
		toks, respecting = toks[:n-2], true
	}
	into := slices.Index(toks, "INTO")
	tab, err := c.stringTable(toks[3:into])
	if err != nil {
		return err
	}
	sep := ""
	if i := slices.Index(toks, "SEPARATED"); i > 0 {
		v, err := c.stringOperand(toks[i+2:])
		if err != nil {
			return err
		}
		// a separator is taken as it is
		sep = v.v.(string)
		toks = toks[:i]
	}
	target := toks[into+1]
	text := ConcatenateLines(tab, sep, byteMode || respecting)
	if m := expressionInline.FindStringSubmatch(target); m != nil {
		typ := TypeString
		if byteMode {
			typ = TypeXString
		}
		c.declare(m[1], typ, text, false)
		c.subrc = 0
		return nil
	}
	return c.storeText(target, text)
}

// storeText assigns text to the target a token names, a variable, a component or a subfield, as CONCATENATE does, and
// sets sy-subrc.
func (c *refCell) storeText(target string, text string) error {
	if m := stringSubfield.FindStringSubmatch(target); m != nil {
		typ, ref, err := c.place(m[1])
		if err != nil {
			return err
		}
		off, err := c.offsetOrLength(m[2])
		if err != nil {
			return err
		}
		n, err := c.offsetOrLength(m[3])
		if err != nil {
			return err
		}
		var st Type
		if _, err := attempt(func() (any, error) {
			st, _ = Substring(typ, ref.Value().(string), off, n, true)
			return nil, nil
		}); err != nil {
			return err
		}
		r, rc := StoreText(st, text)
		c.subrc = rc
		return ref.Store(Overwrite(typ, ref.Value().(string), off, r))
	}
	typ, ref, err := c.place(target)
	if err != nil {
		return err
	}
	v, rc := StoreRowText(typ, text)
	c.subrc = rc
	return ref.Store(v)
}

// stringSubfield is a subfield as a target: name+off(len) or name(len), off and len integers or variables.
var stringSubfield = regexp.MustCompile(`^([a-z][\w-]*?)(?:\+(\w+))?\((\w+)\)$`)

// offsetOrLength is an offset or a length: an integer or a variable converted to i, 0 where it is absent.
func (c *refCell) offsetOrLength(tok string) (int32, error) {
	if tok == "" {
		return 0, nil
	}
	if n, err := strconv.Atoi(tok); err == nil {
		return int32(n), nil
	}
	typ, v, _, err := c.single([]string{tok})
	if err != nil {
		return 0, err
	}
	r, err := Convert(typ, v, TypeI)
	if err != nil {
		return 0, err
	}
	return r.(int32), nil
}

// stringTable is the table operand of CONCATENATE LINES OF: a variable, a field symbol, a dereference, itab[] or a
// constructor expression.
func (c *refCell) stringTable(toks []string) (*Table, error) {
	if len(toks) == 1 {
		return c.table(strings.TrimSuffix(toks[0], "[]"))
	}
	v, err := c.expressions.value(toks, nil)
	if err != nil {
		return nil, err
	}
	return v.v.(*Table), nil
}

// stringOperand is a text, a separator or a result of these statements as a value of its type: a literal, a data
// object, a subfield, a row by a table expression, a template, a call or a concatenation with &&.
func (c *refCell) stringOperand(toks []string) (expressionValue, error) {
	if len(toks) == 1 {
		if m := stringSubfield.FindStringSubmatch(toks[0]); m != nil {
			typ, ref, err := c.place(m[1])
			if err != nil {
				return expressionValue{}, err
			}
			off, err := c.offsetOrLength(m[2])
			if err != nil {
				return expressionValue{}, err
			}
			n, err := c.offsetOrLength(m[3])
			if err != nil {
				return expressionValue{}, err
			}
			var v expressionValue
			_, err = attempt(func() (any, error) {
				v.typ, v.v = Substring(typ, ref.Value().(string), off, n, true)
				return nil, nil
			})
			return v, err
		}
	}
	if slices.Contains(toks, "&&") {
		v, err := c.expressions.source(toks, TypeString)
		return expressionValue{typ: TypeString, v: v}, err
	}
	v, err := c.expressions.value(toks, nil)
	if err == nil && v.typ.Kind == KindStruct {
		v.typ, v.v = CharStructText(v.typ, v.v.(Struct))
	}
	return v, err
}

// splitIntoTable is SPLIT dobj AT sep INTO TABLE itab [IN … MODE]: dobj and sep are read before the table is
// replaced.
func (c *refCell) splitIntoTable(toks []string) error {
	toks, byteMode := stringMode(toks)
	at, into := slices.Index(toks, "AT"), slices.Index(toks, "INTO")
	dobj, err := c.stringOperand(toks[1:at])
	if err != nil {
		return err
	}
	sep, err := c.stringOperand(toks[at+1 : into])
	if err != nil {
		return err
	}
	s := dobj.v.(string)
	trim := !byteMode && fixedKind(dobj.typ.Kind)
	if !byteMode {
		s = CharArgument(dobj.typ, s)
	}
	target := toks[into+2]
	if m := expressionInline.FindStringSubmatch(target); m != nil {
		row := TypeString
		if byteMode {
			row = TypeXString
		}
		typ := StandardTableKey(row, "table_line")
		target = m[1]
		c.declare(target, typ, Initial(typ), false)
	}
	tab, err := c.table(strings.TrimSuffix(target, "[]"))
	if err != nil {
		return err
	}
	c.subrc, err = SplitIntoTable(s, sep.v.(string), byteMode, trim, tab)
	return err
}

// concatLinesOf is concat_lines_of( [table =] itab [sep = sep] ): the table and the separator are read before the
// result is assigned.
func (e *expressionCell) concatLinesOf(toks []string) (expressionValue, error) {
	inner := toks[1 : len(toks)-1]
	tabToks, sepToks := inner, []string(nil)
	if inner[0] == "table" && inner[1] == "=" {
		tabToks = inner[2:]
		if i := slices.Index(tabToks, "sep"); i > 0 && tabToks[i+1] == "=" {
			tabToks, sepToks = tabToks[:i], tabToks[i+2:]
		}
	}
	tab, err := e.stringTable(tabToks)
	if err != nil {
		return expressionValue{typ: TypeString}, err
	}
	sep := ""
	if sepToks != nil {
		v, err := e.stringOperand(sepToks)
		if err != nil {
			return expressionValue{typ: TypeString}, err
		}
		sep = CharArgument(v.typ, v.v.(string))
	}
	return expressionValue{typ: TypeString, v: ConcatLinesOf(tab, sep)}, nil
}
