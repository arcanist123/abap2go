package abap

import (
	"strings"
	"testing"
)

func TestRunCell(t *testing.T) {
	for _, c := range []struct {
		statements func()
		end        CellEnd
	}{
		{func() {}, CellEnd{}},
		{func() { panic(&Exception{Class: CxConversionOverflow}) }, CellEnd{End: "EXC:" + CxConversionOverflow}},
		{func() { panic(&Exception{Class: CxConversionOverflow, gap: "a value"}) },
			CellEnd{End: "EXC:" + CxConversionOverflow, Gap: true}},
		{func() { panic(&RuntimeError{Name: "ASSERTION_FAILED"}) }, CellEnd{End: "DUMP:ASSERTION_FAILED"}},
		{func() { panic("a defect") }, CellEnd{End: "PANIC:a defect"}},
	} {
		session := &Session{Sy: Sy{Index: 3}}
		end := RunCell(session, func() {
			if session.Sy.Index != 0 {
				t.Errorf("sy-index %d at the start of a cell", session.Sy.Index)
			}
			c.statements()
		})
		if end != c.end {
			t.Errorf("got %+v, want %+v", end, c.end)
		}
	}
}

// A data object that breaks an invariant is reported, whatever its value is, and not written.
func TestReportCell(t *testing.T) {
	var out strings.Builder
	reportCell(&out, CellEnd{End: "EXC:" + CxConversionOverflow}, []CellData{
		{"r_1", TypeC(3), FromUTF8("ab ")},
		{"short", TypeC(3), FromUTF8("ab")},
		{"wrong", TypeI, int64(1)},
	})
	want := `{"end":"EXC:CX_SY_CONVERSION_OVERFLOW","data":{"r_1":["c3","[ab ]"]},` +
		`"invalid":["short: c LENGTH 3: 4 bytes, not 3 code units","wrong: i: a value of Go type int64"]}` + "\n"
	if got := out.String(); got != want {
		t.Errorf("got  %swant %s", got, want)
	}
}
