package abap

import (
	"strconv"
	"strings"
)

// The function escape( val format ), see docs/spec/functions.md, "Escaping". val is given by CharArgument; the format
// is a data object of type i (a value of CL_ABAP_FORMAT, the constants E_*). Text is counted in UTF-16 code units, which
// text.go stores big-endian.

// CxConversionCodepageEx is the exception of a character that cannot be converted to UTF-8.
const CxConversionCodepageEx = "CX_SY_CONVERSION_CODEPAGE_EX"

var errCodepage = &Exception{Class: CxConversionCodepageEx}

// The values of the formats, as CL_ABAP_FORMAT has them.
const (
	EXMLText         = 0
	EXMLAttr         = 1
	EXMLAttrDQ       = 2
	EXMLAttrSQ       = 3
	EHTMLText        = 4
	EHTMLAttr        = 5
	EHTMLAttrDQ      = 6
	EHTMLAttrSQ      = 7
	EHTMLJS          = 8
	EHTMLJSHTML      = 10
	EURL             = 12
	EURLFull         = 14
	EURI             = 16
	EURILatin        = 17 // no constant of CL_ABAP_FORMAT
	EURIFull         = 18
	EXSSURL7B        = 19
	ERegex           = 20
	EXSSCSS7B        = 21
	EStringTpl       = 22
	EXSSJS7B         = 23
	EJSONString      = 24
	EXSSML7B         = 25
	EXSSML           = 26
	EXSSMLNU         = 27
	EXSSJS           = 28
	EXSSJSNU         = 29
	EXSSCSS          = 30
	EXSSCSSNU        = 31
	EXSSURL          = 32
	EURI1            = 33
	EURI1Full        = 34 // no constant of CL_ABAP_FORMAT
	EURILC           = 35
	EURIFullLC       = 36
	EURI1LC          = 37 // no constant of CL_ABAP_FORMAT
	EURI1FullLC      = 38 // no constant of CL_ABAP_FORMAT
	EJSONStringNU    = 39
	EPCRE            = 40
	EPCREExtended    = 41
	escapeFormatLast = 41
)

// escapeFormats are the valid values of format.
var escapeFormats = func() map[int32]bool {
	m := map[int32]bool{}
	for _, f := range []int32{0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41} {
		m[f] = true
	}
	return m
}()

// Escape is escape( val format ): val with the special characters of the format replaced. A format that is not a value of
// CL_ABAP_FORMAT raises CX_SY_STRG_PAR_VAL, checked before val is read; a character that the URL formats cannot convert
// to UTF-8, a surrogate that is not half of a pair, CX_SY_CONVERSION_CODEPAGE_EX.
func Escape(val string, format int32) (string, error) {
	if !escapeFormats[format] {
		return "", errStrgParVal
	}
	n := textLen(val)
	var out []byte
	put := func(s string) {
		for _, r := range s {
			out = append(out, byte(r>>8), byte(r))
		}
	}
	for i := 0; i < n; i++ {
		u := rune(val[2*i])<<8 | rune(val[2*i+1])
		var next rune = -1
		if i+1 < n {
			next = rune(val[2*i+2])<<8 | rune(val[2*i+3])
		}
		if isUnitHigh(u) && isUnitLow(next) && escapeURL(format) {
			cp := 0x10000 + (u-0xD800)<<10 + (next - 0xDC00)
			put(escapeUTF8(cp, format))
			i++
			continue
		}
		if escapeURL(format) && u >= 0xD800 && u <= 0xDFFF {
			return "", errCodepage
		}
		r, keep := escapeUnit(format, u)
		if keep {
			out = append(out, byte(u>>8), byte(u))
			continue
		}
		put(r)
		if escapeCSS(format) && next >= 0 && next < 128 && isHexDigit(byte(next)) && strings.HasPrefix(r, `\`) {
			put(" ")
		}
	}
	return string(out), nil
}

// MustEscape is escape( val format ) for generated code, val given by CharArgument, format as the call has it. The
// arguments are evaluated before (docs/spec/functions.md, "Calling a built-in function"). An error panics.
func MustEscape(val string, format IntArgument) string {
	f, err := format.value(0)
	if err != nil {
		panic(err)
	}
	r, err := Escape(val, f)
	if err != nil {
		panic(err)
	}
	return r
}

func isUnitHigh(u rune) bool { return u >= 0xD800 && u <= 0xDBFF }
func isUnitLow(u rune) bool  { return u >= 0xDC00 && u <= 0xDFFF }

func isHexDigit(c byte) bool {
	return c >= '0' && c <= '9' || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F'
}

func escapeURL(f int32) bool {
	switch f {
	case EURL, EURLFull, EURI, EURILatin, EURIFull, EXSSURL, EURI1, EURI1Full, EURILC, EURIFullLC, EURI1LC, EURI1FullLC:
		return true
	}
	return false
}

func escapeCSS(f int32) bool { return f == EXSSCSS || f == EXSSCSS7B || f == EXSSCSSNU }

// escapeUTF8 is the UTF-8 bytes of the code point as %hh, in the case of the format.
func escapeUTF8(cp rune, f int32) string {
	b := []byte(string(cp))
	var sb strings.Builder
	for _, x := range b {
		sb.WriteString(percent(x, f))
	}
	return sb.String()
}

func percent(x byte, f int32) string {
	s := strings.ToUpper(strconv.FormatInt(int64(x)+256, 16)[1:])
	switch f {
	case EURILatin, EXSSURL, EXSSURL7B, EURILC, EURIFullLC, EURI1LC, EURI1FullLC:
		s = strings.ToLower(s)
	}
	return "%" + s
}

func hexLower(u rune, width int) string {
	s := strconv.FormatInt(int64(u), 16)
	for len(s) < width {
		s = "0" + s
	}
	return s
}

func hexUpper(u rune, width int) string { return strings.ToUpper(hexLower(u, width)) }

func isAlnum(u rune) bool {
	return u >= '0' && u <= '9' || u >= 'a' && u <= 'z' || u >= 'A' && u <= 'Z'
}

// escapeUnit is the result for one code unit: its replacement text (ASCII), or keep for the unit itself.
func escapeUnit(f int32, u rune) (string, bool) {
	switch f {
	case EXMLText, EXMLAttr, EXMLAttrDQ, EXMLAttrSQ, EHTMLText, EHTMLAttr, EHTMLAttrDQ, EHTMLAttrSQ:
		return escapeMarkup(f, u)
	case EHTMLJS:
		return escapeJS(u, true)
	case EHTMLJSHTML:
		switch u {
		case '&':
			return "&amp;", false
		case '<':
			return "&lt;", false
		case '>':
			return "&gt;", false
		case '"':
			return "&quot;", false
		case '\'':
			return "&#39;", false
		}
		return escapeJS(u, false)
	case EURL:
		return escapePercent(u, "!$'()*+,-._&/:;=?@", f)
	case EURLFull:
		return escapePercent(u, "!$'()*+,-._", f)
	case EURI:
		return escapePercent(u, "!$'()*+,-._&/:;=?@~#[]", f)
	case EURIFull:
		return escapePercent(u, "-._~", f)
	case EURILC:
		return escapePercent(u, "!$'()*+,-._&/:;=?@~#[]", f)
	case EURIFullLC:
		return escapePercent(u, "-._~", f)
	case EURI1, EURI1LC:
		if u == '\'' {
			return "''", false
		}
		return escapePercent(u, "!$()*+,-._;=@~[]", f)
	case EURI1Full, EURI1FullLC:
		if u == '\'' {
			return "''", false
		}
		return escapePercent(u, "-._~", f)
	case EURILatin:
		// from 0x80 to 0xFF one byte, from 0x100 on UTF-8
		if u > 127 && u < 256 {
			return percent(byte(u), f), false
		}
		return escapeXSSURL(u, false, f)
	case EXSSURL:
		return escapeXSSURL(u, false, f)
	case EXSSURL7B:
		return escapeXSSURL(u, true, f)
	case ERegex, EPCRE:
		return escapeRegex(u, false)
	case EPCREExtended:
		return escapeRegex(u, true)
	case EStringTpl:
		switch u {
		case '\t':
			return `\t`, false
		case '\n':
			return `\n`, false
		case '\r':
			return `\r`, false
		case '\\', '{', '|', '}':
			return `\` + string(u), false
		}
		return "", true
	case EJSONString:
		return escapeJSON(u, false)
	case EJSONStringNU:
		return escapeJSON(u, true)
	case EXSSML:
		return escapeXSSML(u, false, false)
	case EXSSML7B:
		return escapeXSSML(u, false, true)
	case EXSSMLNU:
		return escapeXSSML(u, true, false)
	case EXSSJS:
		return escapeXSSJS(u, false, false)
	case EXSSJS7B:
		return escapeXSSJS(u, false, true)
	case EXSSJSNU:
		return escapeXSSJS(u, true, false)
	case EXSSCSS:
		return escapeXSSCSS(u, false, false)
	case EXSSCSS7B:
		return escapeXSSCSS(u, false, true)
	case EXSSCSSNU:
		return escapeXSSCSS(u, true, false)
	}
	return "", true
}

func escapeMarkup(f int32, u rune) (string, bool) {
	if u == 0 {
		// a NUL character is dropped
		return "", false
	}
	amp, lt, gt, dq, sq, ctl := false, false, false, false, false, false
	switch f {
	case EXMLText:
		amp, lt = true, true
	case EXMLAttr:
		amp, lt, dq, sq, ctl = true, true, true, true, true
	case EXMLAttrDQ:
		amp, lt, dq, ctl = true, true, true, true
	case EXMLAttrSQ:
		amp, lt, sq, ctl = true, true, true, true
	case EHTMLText:
		amp, lt, gt = true, true, true
	case EHTMLAttr:
		amp, lt, gt, dq, sq = true, true, true, true, true
	case EHTMLAttrDQ:
		amp, lt, gt, dq = true, true, true, true
	case EHTMLAttrSQ:
		amp, lt, gt, sq = true, true, true, true
	}
	switch {
	case u == '&' && amp:
		return "&amp;", false
	case u == '<' && lt:
		return "&lt;", false
	case u == '>' && gt:
		return "&gt;", false
	case u == '"' && dq:
		return "&quot;", false
	case u == '\'' && sq:
		if f == EHTMLAttr || f == EHTMLAttrSQ {
			return "&#39;", false
		}
		return "&apos;", false
	case ctl && u == '\t':
		return "&#9;", false
	case ctl && u == '\n':
		return "&#xA;", false
	case ctl && u == '\r':
		return "&#xD;", false
	}
	return "", true
}

func escapeJS(u rune, quotes bool) (string, bool) {
	switch u {
	case '"', '\'':
		if quotes {
			return `\` + string(u), false
		}
	case '\t':
		return `\t`, false
	case '\n':
		return `\n`, false
	case '\r':
		return `\r`, false
	case '\b':
		return `\b`, false
	case '\f':
		return `\f`, false
	case '\\':
		return `\\`, false
	}
	if u < 32 {
		return `\x` + hexUpper(u, 2), false
	}
	return "", true
}

func escapePercent(u rune, keep string, f int32) (string, bool) {
	if isAlnum(u) || u < 128 && strings.ContainsRune(keep, u) {
		return "", true
	}
	if u < 128 {
		return percent(byte(u), f), false
	}
	return escapeUTF8(u, f), false
}

func escapeXSSURL(u rune, b7 bool, f int32) (string, bool) {
	if isAlnum(u) || u < 128 && strings.ContainsRune("*-._", u) || b7 && u > 127 {
		return "", true
	}
	if u < 128 {
		return percent(byte(u), f), false
	}
	return escapeUTF8(u, f), false
}

func escapeRegex(u rune, extended bool) (string, bool) {
	switch u {
	case '\b':
		return `\b`, false
	case '\t':
		return `\t`, false
	case '\n':
		return `\n`, false
	case '\v':
		return `\v`, false
	case '\f':
		return `\f`, false
	case '\r':
		return `\r`, false
	case '$', '(', ')', '*', '+', '.', '?', '[', '\\', ']', '^', '{', '|', '}':
		return `\` + string(u), false
	}
	if extended && (u == ' ' || u == '#' || u == 0x85 || u == 0x200E || u == 0x200F || u == 0x2028 || u == 0x2029) {
		// the pattern white space of the extended mode is escaped, as the character itself
		return `\` + string(u), false
	}
	return "", true
}

func escapeJSON(u rune, nu bool) (string, bool) {
	switch u {
	case '"':
		return `\"`, false
	case '\\':
		return `\\`, false
	case '\b':
		return `\b`, false
	case '\t':
		return `\t`, false
	case '\n':
		return `\n`, false
	case '\f':
		return `\f`, false
	case '\r':
		return `\r`, false
	}
	if u < 32 || nu && u > 127 {
		return `\u` + hexUpper(u, 4), false
	}
	return "", true
}

func escapeXSSML(u rune, nu, b7 bool) (string, bool) {
	switch {
	case u == '&':
		return "&amp;", false
	case u == '<':
		return "&lt;", false
	case u == '>':
		return "&gt;", false
	case isAlnum(u) || u < 128 && strings.ContainsRune(",-._", u) || escapeKeepHigh(u, nu, b7):
		return "", true
	case u < 32 && u != '\t' && u != '\n' && u != '\r' || u >= 127 && u <= 159:
		return "&#xfffd;", false
	}
	return "&#x" + hexLower(u, hexWidth(u)) + ";", false
}

func hexWidth(u rune) int {
	switch {
	case u < 16:
		return 1
	case u < 256:
		return 2
	}
	return 4
}

func escapeKeepHigh(u rune, nu, b7 bool) bool {
	return b7 && u > 127 || u > 255 && !nu && u != 0x2028 && u != 0x2029
}

func escapeXSSJS(u rune, nu, b7 bool) (string, bool) {
	if isAlnum(u) || u < 128 && strings.ContainsRune(",._", u) || escapeKeepHigh(u, nu, b7) {
		return "", true
	}
	if u < 256 {
		return `\x` + hexLower(u, 2), false
	}
	return `\u` + hexLower(u, 4), false
}

func escapeXSSCSS(u rune, nu, b7 bool) (string, bool) {
	if isAlnum(u) || escapeKeepHigh(u, nu, b7) {
		return "", true
	}
	if u < 256 {
		return `\` + hexLower(u, 2), false
	}
	return `\` + hexLower(u, 4), false
}
