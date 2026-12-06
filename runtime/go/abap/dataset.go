package abap

import (
	"bufio"
	"errors"
	"io"
	"os"
	"unicode/utf16"
)

// The dataset statements of the bootstrap subset (docs/spec/datasets.md): OPEN DATASET ... FOR INPUT or FOR OUTPUT
// IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET into a string, TRANSFER of a string with and without
// NO END OF LINE, and CLOSE DATASET. A file is named by its physical name, an ABAP text, which the operating system
// resolves; a relative name is one in the working directory of the program.

// The exceptions of the dataset statements.
const (
	CxFileOpen           = "CX_SY_FILE_OPEN"
	CxFileOpenMode       = "CX_SY_FILE_OPEN_MODE"
	CxFileIO             = "CX_SY_FILE_IO"
	CxFileClose          = "CX_SY_FILE_CLOSE"
	CxConversionCodepage = "CX_SY_CONVERSION_CODEPAGE"
)

// dataset is a file the session opened.
type dataset struct {
	file *os.File
	// reader reads a file opened FOR INPUT, writer writes one opened FOR OUTPUT; the other is nil.
	reader *bufio.Reader
	writer *bufio.Writer
}

// OpenDataset is OPEN DATASET name FOR INPUT (output false) or FOR OUTPUT (output true) IN TEXT MODE ENCODING UTF-8
// WITH UNIX LINEFEED. It returns sy-subrc: 0 when the file is open, 8 when the operating system could not open it (for
// input, a file that does not exist). FOR OUTPUT creates the file or empties the one there. A file the session has
// open already raises CX_SY_FILE_OPEN.
func OpenDataset(session *Session, name string, output bool) int32 {
	if _, ok := session.datasets[name]; ok {
		panic(&Exception{Class: CxFileOpen})
	}
	path := ToUTF8(name)
	d := &dataset{}
	var err error
	if output {
		d.file, err = os.Create(path)
		if err == nil {
			d.writer = bufio.NewWriter(d.file)
		}
	} else {
		d.file, err = os.Open(path)
		if err == nil {
			d.reader = bufio.NewReader(d.file)
		}
	}
	if err != nil {
		return 8
	}
	if session.datasets == nil {
		session.datasets = map[string]*dataset{}
	}
	session.datasets[name] = d
	return 0
}

// ReadDataset is READ DATASET name INTO target, target a string: the next line, without its line feed; a carriage
// return before the line feed stays in the line, and the end of the file ends a last line without a line feed. It
// returns sy-subrc 0, or 4 with target emptied when no line is left. A file the session has not open raises
// CX_SY_FILE_OPEN_MODE and leaves target as it was. A file opened FOR OUTPUT has its position at its end: no line.
func ReadDataset(session *Session, name string, target *string) int32 {
	d, ok := session.datasets[name]
	if !ok {
		panic(&Exception{Class: CxFileOpenMode})
	}
	if d.reader == nil {
		*target = ""
		return 4
	}
	line, err := d.reader.ReadBytes('\n')
	if err != nil && !errors.Is(err, io.EOF) {
		panic(&Exception{Class: CxFileIO})
	}
	if len(line) == 0 {
		*target = ""
		return 4
	}
	if line[len(line)-1] == '\n' {
		line = line[:len(line)-1]
	}
	*target = FromUTF8(string(line))
	return 0
}

// TransferDataset is TRANSFER text TO name, text a string, with a line feed after it unless noEndOfLine (NO END OF
// LINE). Trailing blanks stay, a line feed inside text is written as it is. sy-subrc is 0 afterwards, which the caller
// sets. A file the session has not open, or has open FOR INPUT, raises CX_SY_FILE_OPEN_MODE; a text that is not
// valid UTF-16 (a surrogate without its partner) raises CX_SY_CONVERSION_CODEPAGE and writes nothing; an error of
// the operating system raises CX_SY_FILE_IO, as it does for ReadDataset.
func TransferDataset(session *Session, name, text string, noEndOfLine bool) {
	d, ok := session.datasets[name]
	if !ok || d.writer == nil {
		panic(&Exception{Class: CxFileOpenMode})
	}
	b, ok := strictUTF8(text)
	if !ok {
		panic(&Exception{Class: CxConversionCodepage})
	}
	if !noEndOfLine {
		b = append(b, '\n')
	}
	if _, err := d.writer.Write(b); err != nil {
		panic(&Exception{Class: CxFileIO})
	}
}

// CloseDataset is CLOSE DATASET name: what was written is in the file afterwards. A file the session has not open is
// left alone. sy-subrc is 0 afterwards, which the caller sets. An error of the operating system raises CX_SY_FILE_CLOSE.
func CloseDataset(session *Session, name string) {
	d, ok := session.datasets[name]
	if !ok {
		return
	}
	delete(session.datasets, name)
	if err := d.close(); err != nil {
		panic(&Exception{Class: CxFileClose})
	}
}

// closeDatasets closes the files the session left open, as the end of a program does.
func (session *Session) closeDatasets() {
	for name, d := range session.datasets {
		delete(session.datasets, name)
		_ = d.close()
	}
}

func (d *dataset) close() error {
	var err error
	if d.writer != nil {
		err = d.writer.Flush()
	}
	if e := d.file.Close(); err == nil {
		err = e
	}
	return err
}

// strictUTF8 is the ABAP text t as UTF-8, false when t holds a surrogate without its partner.
func strictUTF8(t string) ([]byte, bool) {
	b := make([]byte, 0, len(t)/2)
	n := len(t) / 2
	for i := 0; i < n; i++ {
		u := rune(t[2*i])<<8 | rune(t[2*i+1])
		switch {
		case u < 0x80:
			b = append(b, byte(u))
			continue
		case utf16.IsSurrogate(u):
			if u >= 0xDC00 || i+1 == n {
				return nil, false
			}
			low := rune(t[2*i+2])<<8 | rune(t[2*i+3])
			if low < 0xDC00 || low > 0xDFFF {
				return nil, false
			}
			u = utf16.DecodeRune(u, low)
			i++
		}
		b = append(b, string(u)...)
	}
	return b, true
}
