package abap

// The programs of the runner that compiles the cells of the rule tables (test/cells): generated code calls this only
// when it is built for that runner. Each cell is run on its own, however it ends, and afterwards its data objects are
// checked against the invariants of docs/spec/storage.md and written in the notation of the tables, one line of JSON
// per cell.

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"strconv"
	"strings"
)

// CellEnd is how the statements of a cell ended.
type CellEnd struct {
	// End is "" when they ran to their end, else EXC:<class> for an exception nobody caught, DUMP:<runtime error>,
	// or PANIC:<message> for a panic of Go, which is a defect of abap2go.
	End string
}

// CellData is a data object of a cell: its name, type and value, a structure or a table as compiled code holds it
// (Generic).
type CellData struct {
	Name  string
	Type  Type
	Value any
}

// RunCell runs the statements of one cell. The session starts as that of a new program, so no cell sees another.
func RunCell(session *Session, statements func()) (end CellEnd) {
	session.Sy, session.handlers, session.loops = Sy{}, nil, nil
	checkPointers = true
	defer func() {
		switch r := recover().(type) {
		case nil:
		case error:
			var exc *Exception
			var rte *RuntimeError
			switch {
			case errors.As(r, &exc):
				end = CellEnd{End: "EXC:" + exc.Class}
			case errors.As(r, &rte):
				end = CellEnd{End: "DUMP:" + rte.Name}
			default:
				end = CellEnd{End: "PANIC:" + r.Error()}
			}
		default:
			end = CellEnd{End: fmt.Sprintf("PANIC:%v", r)}
		}
	}()
	statements()
	return CellEnd{}
}

// ReportCell writes the line of a cell to standard output.
func ReportCell(end CellEnd, data ...CellData) { reportCell(os.Stdout, end, data) }

type cellReport struct {
	End string `json:"end,omitempty"`
	// Data holds per data object its type, as TypeName names it, and its value, as Notation writes it.
	Data map[string][2]string `json:"data"`
	// Invalid holds the data objects that break an invariant, with what is wrong.
	Invalid []string `json:"invalid,omitempty"`
}

func reportCell(w io.Writer, end CellEnd, data []CellData) {
	report := cellReport{End: end.End, Data: map[string][2]string{}}
	values := make([]any, len(data))
	for i, d := range data {
		values[i] = d.Value
	}
	// the storage of compiled code: the rows of each table its own, no table shared
	if err := CheckTyped(values...); err != nil {
		report.Invalid = append(report.Invalid, err.Error())
	}
	for _, d := range data {
		// a structure or a table of compiled code is checked and written as the generic path holds it
		value, err := genericReported(d.Type, d.Value)
		if err != nil {
			report.Invalid = append(report.Invalid, fmt.Sprintf("%s: %v", d.Name, err))
			continue
		}
		// a value that breaks an invariant may not be one Notation can write
		if err := CheckValue(d.Type, value); err != nil {
			report.Invalid = append(report.Invalid, fmt.Sprintf("%s: %v", d.Name, err))
			continue
		}
		report.Data[d.Name] = [2]string{TypeName(d.Type), Notation(d.Type, value)}
	}
	line, err := json.Marshal(report)
	if err != nil {
		panic(err)
	}
	if _, err := w.Write(append(line, '\n')); err != nil {
		panic(err)
	}
}

// genericReported is Generic of a data object of a cell, or the defect a field symbol or a reference among it shows
// that points into rows a change of their table moved (checkPointers).
func genericReported(t Type, v any) (value any, err error) {
	defer func() {
		if r := recover(); r != nil {
			if r != errStalePointer {
				panic(r)
			}
			err = errStalePointer
		}
	}()
	return Generic(t, v), nil
}

// TypeName is the name of a type in the rule tables: c10, p8.2, i.
func TypeName(t Type) string {
	switch t.Kind {
	case KindC, KindN, KindX:
		return fmt.Sprintf("%s%d", t.Kind, t.Length)
	case KindP:
		return fmt.Sprintf("p%d.%d", t.Length, t.Decimals)
	}
	return t.Kind.String()
}

// Notation is a value of type t as the rule tables write it (the header of testdata/conversion.tsv): text in
// brackets, x and xstring as hex digits, f as the hex digits of its IEEE 754 bits, decfloat as its coefficient digits
// d.ddd with a four-digit exponent (+Infinity, -Infinity, NaN, -NaN), p with all its decimals, utclong as YYYY-MM-DD hh:mm:ss.fffffff.
func Notation(t Type, v any) string {
	switch t.Kind {
	case KindC, KindN, KindD, KindT, KindString:
		return "[" + ToUTF8(v.(string)) + "]"
	case KindX, KindXString:
		return strings.ToUpper(fmt.Sprintf("%x", v.(string)))
	case KindI:
		return strconv.Itoa(int(v.(int32)))
	case KindInt8:
		return strconv.FormatInt(v.(int64), 10)
	case KindB:
		return strconv.Itoa(int(v.(uint8)))
	case KindS:
		return strconv.Itoa(int(v.(int16)))
	case KindP:
		return v.(Packed).decimal(t.Decimals).plain()
	case KindF:
		return fmt.Sprintf("%016X", math.Float64bits(v.(float64)))
	case KindDecfloat16, KindDecfloat34:
		d := v.(Decfloat).decimal()
		if d.special() {
			return decfloatSpecialText(d)
		}
		c := d.digits()
		s := c[:1]
		if len(c) > 1 {
			s += "." + c[1:]
		}
		e := d.exp + len(c) - 1
		if d.isZero() {
			e = d.exp
		}
		sign := "+"
		if e < 0 {
			sign, e = "-", -e
		}
		s += fmt.Sprintf("E%s%04d", sign, e)
		if d.neg {
			s = "-" + s
		}
		return s
	case KindUtclong:
		return formatUtclong(v.(Utclong))
	case KindStruct:
		return structNotation(t, v.(Struct))
	case KindTable:
		return tableNotation(t, v.(*Table))
	case KindRef:
		return refNotation(t, v.(DataRef))
	}
	panic(t)
}
