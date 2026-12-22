//go:build ignore

// Generates textorder_data.go, the tables of the order of texts, from two files of Unicode
// data:
//
//	FractionalUCA.txt of ICU 76, https://raw.githubusercontent.com/unicode-org/icu/release-76-1/icu4c/source/data/unidata/FractionalUCA.txt
//	UnicodeData.txt of Unicode 16.0.0, https://www.unicode.org/Public/16.0.0/ucd/UnicodeData.txt
//
// Run in runtime/go/abap: go run textorder_gen.go FractionalUCA.txt UnicodeData.txt > textorder_data.go
package main

import (
	"bufio"
	"bytes"
	"fmt"
	"go/format"
	"os"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// ce is a collation element: the primary weight left-aligned in 32 bits, the secondary and the tertiary weights
// left-aligned in 16 bits each.
type ce struct {
	p    uint32
	s, t uint16
}

func (c ce) pack() uint64 { return uint64(c.p)<<32 | uint64(c.s)<<16 | uint64(c.t) }

type entry struct {
	prefix []rune // a prefix context: the code point that must stand in front
	runes  []rune
	ces    []ce
}

var (
	lineRe = regexp.MustCompile(`^([0-9A-F ]+?)\s*(?:\|\s*([0-9A-F ]+?)\s*)?;\s*((?:\[[^\]]*\])+)`)
	ceRe   = regexp.MustCompile(`\[([^\]]*)\]`)
	hanRe  = regexp.MustCompile(`^\[radical [^=]+=[^:]*:(.*)\]$`)
)

func main() {
	fu, ud := lines(os.Args[1]), lines(os.Args[2])

	// Han ideographs in the order of the radical-stroke lists: the n-th gets the primary FA 02 02 plus 2n in the
	// three-byte primaries of a lead byte without compression.
	hanIndex := map[rune]int{}
	var hanOrder []rune
	for _, l := range fu {
		m := hanRe.FindStringSubmatch(l)
		if m == nil {
			continue
		}
		s := []rune(m[1])
		for i := 0; i < len(s); i++ {
			if i+2 < len(s) && s[i+1] == '-' {
				for c := s[i]; c <= s[i+2]; c++ {
					hanOrder = append(hanOrder, c)
				}
				i += 2
			} else {
				hanOrder = append(hanOrder, s[i])
			}
		}
	}
	for i, c := range hanOrder {
		if _, dup := hanIndex[c]; dup {
			panic(fmt.Sprintf("Han %X twice", c))
		}
		hanIndex[c] = i
	}

	compressible := map[byte]bool{0xFE: true}
	var entries []entry
	for _, l := range fu {
		if strings.HasPrefix(l, "[top_byte") && strings.Contains(l, "COMPRESS") {
			f := strings.Fields(l)
			b, _ := strconv.ParseUint(f[1], 16, 8)
			compressible[byte(b)] = true
			continue
		}
		if l == "" || l[0] == '#' || l[0] == '[' {
			continue
		}
		m := lineRe.FindStringSubmatch(l)
		if m == nil {
			panic("line " + l)
		}
		e := entry{}
		if m[2] != "" {
			e.prefix, e.runes = hexRunes(m[1]), hexRunes(m[2])
		} else {
			e.runes = hexRunes(m[1])
		}
		if (e.runes[0] == 0xFDD0 || e.runes[0] == 0xFDD1) && len(e.runes) > 1 {
			continue // the boundaries of the reordering groups
		}
		for _, w := range ceRe.FindAllStringSubmatch(m[3], -1) {
			e.ces = append(e.ces, parseCE(w[1], hanIndex))
		}
		entries = append(entries, e)
	}

	// lccc and tccc of the code points whose canonical decomposition starts with a non-starter
	ccc := map[rune]int{}
	decomp := map[rune][]rune{}
	for _, l := range ud {
		f := strings.Split(l, ";")
		c := hexRunes(f[0])[0]
		if n, _ := strconv.Atoi(f[3]); n != 0 {
			ccc[c] = n
		}
		if f[5] != "" && f[5][0] != '<' {
			decomp[c] = hexRunes(f[5])
		}
	}
	var full func(c rune) []rune
	full = func(c rune) []rune {
		d, ok := decomp[c]
		if !ok {
			return []rune{c}
		}
		var out []rune
		for _, x := range d {
			out = append(out, full(x)...)
		}
		return out
	}
	var fcd []uint64
	for c := rune(0); c < 0x110000; c++ {
		d := full(c)
		if l := ccc[d[0]]; l != 0 {
			fcd = append(fcd, uint64(c)<<16|uint64(l)<<8|uint64(ccc[d[len(d)-1]]))
		}
	}

	// the values of single code points, the CEs of expansions, and the special entries of contraction starters and
	// prefix contexts
	var ces []uint64
	ceAt := func(list []ce) uint32 {
		if len(list) >= 64 {
			panic("expansion too long")
		}
		off := len(ces)
		for _, c := range list {
			ces = append(ces, c.pack())
		}
		return 2<<30 | uint32(len(list))<<24 | uint32(off)
	}
	value := map[rune]uint32{}
	type suffix struct {
		runes []rune
		val   uint32
	}
	type special struct {
		def      uint32
		suffixes []suffix // contractions: the code points behind the starter
		prefixes []suffix // prefix contexts: the code point in front
	}
	specials := map[rune]*special{}
	for _, e := range entries {
		var v uint32
		if len(e.ces) == 1 && e.ces[0].s == 0x0500 && e.ces[0].t == 0x0500 && e.ces[0].p != 0 && e.ces[0].p&0xFF == 0 {
			v = 1<<30 | e.ces[0].p>>8
		} else {
			v = ceAt(e.ces)
		}
		c := e.runes[0]
		switch {
		case e.prefix != nil:
			if len(e.prefix) != 1 || len(e.runes) != 1 {
				panic("prefix")
			}
			sp := specials[c]
			if sp == nil {
				sp = &special{}
				specials[c] = sp
			}
			sp.prefixes = append(sp.prefixes, suffix{e.prefix, v})
		case len(e.runes) > 1:
			sp := specials[c]
			if sp == nil {
				sp = &special{}
				specials[c] = sp
			}
			sp.suffixes = append(sp.suffixes, suffix{e.runes[1:], v})
		default:
			if _, dup := value[c]; dup {
				panic(fmt.Sprintf("%X twice", c))
			}
			value[c] = v
		}
	}
	starters := make([]rune, 0, len(specials))
	for c := range specials {
		starters = append(starters, c)
	}
	slices.Sort(starters)
	var specialList []*special
	for _, c := range starters {
		sp := specials[c]
		v, ok := value[c]
		if !ok {
			panic(fmt.Sprintf("special %X without a value of its own", c))
		}
		sp.def = v
		slices.SortFunc(sp.suffixes, func(a, b suffix) int { return slices.Compare(a.runes, b.runes) })
		value[c] = 3<<30 | uint32(len(specialList))
		specialList = append(specialList, sp)
	}

	// the two-stage table of the code points of the Basic Multilingual Plane, blocks of 64, and the sorted list of the
	// others
	var stage1 [1024]uint16
	var blocks []uint32
	blockAt := map[string]uint16{}
	for b := 0; b < 1024; b++ {
		blk := make([]uint32, 64)
		for i := range blk {
			blk[i] = value[rune(b*64+i)]
		}
		key := fmt.Sprint(blk)
		at, ok := blockAt[key]
		if !ok {
			at = uint16(len(blocks) / 64)
			blockAt[key] = at
			blocks = append(blocks, blk...)
		}
		stage1[b] = at
	}
	var supp []uint64
	for c, v := range value {
		if c > 0xFFFF {
			supp = append(supp, uint64(c)<<32|uint64(v))
		}
	}
	slices.Sort(supp)

	// the runs of consecutive code points of the Han order, sorted by code point: start, length, index
	var han []uint64
	for i := 0; i < len(hanOrder); {
		j := i + 1
		for j < len(hanOrder) && hanOrder[j] == hanOrder[j-1]+1 {
			j++
		}
		han = append(han, uint64(hanOrder[i])<<40|uint64(j-i)<<20|uint64(i))
		i = j
	}
	slices.Sort(han)

	var out bytes.Buffer
	w := bufio.NewWriter(&out)
	defer func() {
		w.Flush()
		src, err := format.Source(out.Bytes())
		if err != nil {
			panic(err)
		}
		os.Stdout.Write(src)
	}()
	fmt.Fprint(w, header)
	fmt.Fprintf(w, "// collCompressible: the lead bytes of primaries that the sort key compresses.\nvar collCompressible = [256]bool{")
	for b := 0; b < 256; b++ {
		if compressible[byte(b)] {
			fmt.Fprintf(w, "0x%02X: true, ", b)
		}
	}
	fmt.Fprint(w, "}\n\n")
	fmt.Fprint(w, "// collStage1 gives the block of collBlocks of each 64 code points of the Basic Multilingual Plane.\n")
	writeInts(w, "collStage1", "uint16", stage1[:], "%d")
	fmt.Fprint(w, "// collBlocks holds the value of each code point (see collValue).\n")
	writeInts(w, "collBlocks", "uint32", blocks, "0x%X")
	fmt.Fprint(w, "// collSupplementary holds, sorted, the code point above U+FFFF in the high 32 bits and its value in the low ones.\n")
	writeInts(w, "collSupplementary", "uint64", supp, "0x%X")
	fmt.Fprint(w, "// collCEs holds the collation elements of the expansions: primary << 32 | secondary << 16 | tertiary.\n")
	writeInts(w, "collCEs", "uint64", ces, "0x%X")
	fmt.Fprint(w, "// collSpecials are the contraction starters and the code points with a prefix context.\nvar collSpecials = [...]collSpecial{\n")
	for _, sp := range specialList {
		fmt.Fprintf(w, "\t{0x%X, []collSuffix{", sp.def)
		for _, s := range sp.suffixes {
			fmt.Fprintf(w, "{%s, 0x%X}, ", runeList(s.runes), s.val)
		}
		fmt.Fprint(w, "}, []collSuffix{")
		for _, s := range sp.prefixes {
			fmt.Fprintf(w, "{%s, 0x%X}, ", runeList(s.runes), s.val)
		}
		fmt.Fprint(w, "}},\n")
	}
	fmt.Fprint(w, "}\n\n")
	fmt.Fprint(w, "// collHan holds the runs of consecutive code points in the order of the Han ideographs, sorted by code point:\n"+
		"// the first code point << 40 | the length << 20 | the position of the first in the order.\n")
	writeInts(w, "collHan", "uint64", han, "0x%X")
	fmt.Fprint(w, "// collFCD holds, sorted, the code points whose canonical decomposition starts with a non-starter:\n"+
		"// code point << 16 | combining class of the first character << 8 | combining class of the last.\n")
	writeInts(w, "collFCD", "uint64", fcd, "0x%X")
}

func parseCE(s string, hanIndex map[rune]int) ce {
	f := strings.Split(s, ",")
	for i := range f {
		f[i] = strings.TrimSpace(f[i])
	}
	if strings.HasPrefix(f[0], "U+") {
		c := hexRunes(f[0][2:])[0]
		i, ok := hanIndex[c]
		if !ok {
			panic(fmt.Sprintf("U+%X is no Han ideograph of the order", c))
		}
		r := ce{p: hanPrimary(i), s: 0x0500, t: 0x0500}
		switch len(f) {
		case 2:
			r.t = weight16(f[1])
		case 3:
			r.s, r.t = weight16(f[1]), weight16(f[2])
		}
		return r
	}
	if len(f) != 3 {
		panic("CE " + s)
	}
	r := ce{s: weight16(f[1]), t: weight16(f[2])}
	var p uint32
	b := strings.Fields(f[0])
	for i, x := range b {
		v, _ := strconv.ParseUint(x, 16, 8)
		p |= uint32(v) << (24 - 8*i)
	}
	// U+FFFD and U+FFFF: the fractional weights EF FD and EF FF are FF FD and FF FF in the sort key
	if p == 0xEFFD0000 || p == 0xEFFF0000 {
		p |= 0x10000000
	}
	r.p = p
	return r
}

// hanPrimary is the primary of the Han ideograph at position i of the order.
func hanPrimary(i int) uint32 {
	offset := 2 * i
	third := offset%254 + 2
	offset /= 254
	second := offset%254 + 2
	offset /= 254
	return uint32(0xFA+offset)<<24 | uint32(second)<<16 | uint32(third)<<8
}

func weight16(s string) uint16 {
	var w uint16
	for i, x := range strings.Fields(s) {
		v, _ := strconv.ParseUint(x, 16, 8)
		w |= uint16(v) << (8 - 8*i)
	}
	return w
}

func hexRunes(s string) []rune {
	var r []rune
	for _, x := range strings.Fields(s) {
		v, err := strconv.ParseUint(x, 16, 32)
		if err != nil {
			panic(err)
		}
		r = append(r, rune(v))
	}
	return r
}

func runeList(r []rune) string {
	var b strings.Builder
	b.WriteString("[]rune{")
	for i, c := range r {
		if i > 0 {
			b.WriteString(", ")
		}
		fmt.Fprintf(&b, "0x%X", c)
	}
	b.WriteString("}")
	return b.String()
}

func writeInts[T uint16 | uint32 | uint64](w *bufio.Writer, name, typ string, v []T, format string) {
	fmt.Fprintf(w, "var %s = [...]%s{", name, typ)
	for i, x := range v {
		if i%16 == 0 {
			w.WriteString("\n\t")
		} else {
			w.WriteString(" ")
		}
		fmt.Fprintf(w, format+",", x)
	}
	fmt.Fprint(w, "\n}\n\n")
}

func lines(file string) []string {
	f, err := os.Open(file)
	if err != nil {
		panic(err)
	}
	defer f.Close()
	var out []string
	s := bufio.NewScanner(f)
	s.Buffer(make([]byte, 1<<20), 1<<24)
	for s.Scan() {
		out = append(out, strings.TrimRight(s.Text(), "\r"))
	}
	if err := s.Err(); err != nil {
		panic(err)
	}
	return out
}

const header = `// Code generated by textorder_gen.go from FractionalUCA.txt of ICU 76 and UnicodeData.txt of Unicode 16.0.0;
// DO NOT EDIT.
//
// The tables of the order of texts (textorder.go), derived from those data files under the following licence.
//
// Copyright © 1991-2026 Unicode, Inc.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of data files and any associated
// documentation (the "Data Files") or software and any associated documentation (the "Software") to deal in the Data
// Files or Software without restriction, including without limitation the rights to use, copy, modify, merge,
// publish, distribute, and/or sell copies of the Data Files or Software, and to permit persons to whom the Data Files
// or Software are furnished to do so, provided that either (a) this copyright and permission notice appear with all
// copies of the Data Files or Software, or (b) this copyright and permission notice appear in associated
// Documentation.
//
// THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF THIRD
// PARTY RIGHTS.
//
// IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL
// INDIRECT OR CONSEQUENTIAL DAMAGES, OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN
// AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
// PERFORMANCE OF THE DATA FILES OR SOFTWARE.
//
// Except as contained in this notice, the name of a copyright holder shall not be used in advertising or otherwise to
// promote the sale, use or other dealings in these Data Files or Software without prior written authorization of the
// copyright holder.

package abap

`
