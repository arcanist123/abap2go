package abap

// Moves of flat structures by their fragment views, and between a flat structure and an elementary field
// (docs/spec/conversion.md, "Structures"). The view is worked out from the types: a structure keeps its components as
// values, and no byte layout is held. The generic path does every move the rules define for valid ABAP, and compiled
// code does them too, emitted from the two types.

import "fmt"

// structLeaf is an elementary component of a structured type at any depth: its type and the positions that lead to it.
type structLeaf struct {
	t    Type
	path []int
}

// structLeaves appends the elementary components of the structured type t, in their order, nested structures
// flattened.
func structLeaves(t Type, path []int, out []structLeaf) []structLeaf {
	for i, c := range t.Struct.Components {
		p := append(append([]int(nil), path...), i)
		if c.Type.Kind == KindStruct {
			out = structLeaves(c.Type, p, out)
		} else {
			out = append(out, structLeaf{t: c.Type, path: p})
		}
	}
	return out
}

func leafGet(v Struct, path []int) any {
	for _, i := range path[:len(path)-1] {
		v = v[i].(Struct)
	}
	return v[path[len(path)-1]]
}

func leafSet(v Struct, path []int, x any) {
	for _, i := range path[:len(path)-1] {
		v = v[i].(Struct)
	}
	v[path[len(path)-1]] = x
}

// The classes of fragments: character-like, byte-like, and the numeric and time stamp kinds, each a class of its own
// (b and s one class); every p is a fragment of its own.
const (
	fragChar = iota
	fragByte
	fragP
	fragBS
	fragOther // the kind of the leaf, offset by fragOther
)

func fragClass(k Kind) int {
	switch k {
	case KindC, KindN, KindD, KindT:
		return fragChar
	case KindX:
		return fragByte
	case KindP:
		return fragP
	case KindB, KindS:
		return fragBS
	}
	return fragOther + int(k)
}

// fragment is a run of leaves of one class; length is the characters of a character-like and the bytes of a byte-like
// fragment.
type fragment struct {
	class  int
	leaves []structLeaf
	length int
}

// leafLength is the characters of a character-like and the bytes of a byte-like leaf.
func leafLength(t Type) int {
	if t.Kind == KindX {
		return t.Length
	}
	return t.textLength()
}

// fragments is the fragment view of a flat structured type, without alignment gaps: valid ABAP moves only
// structures whose gaps match, and a gap holds nothing.
func fragments(t Type) []fragment {
	var out []fragment
	for _, l := range structLeaves(t, nil, nil) {
		c := fragClass(l.t.Kind)
		if n := len(out); n > 0 && out[n-1].class == c && c != fragP {
			out[n-1].leaves = append(out[n-1].leaves, l)
			out[n-1].length += leafLength(l.t)
			continue
		}
		out = append(out, fragment{class: c, leaves: []structLeaf{l}, length: leafLength(l.t)})
	}
	return out
}

// IsFlat reports whether a type is flat: no string, xstring, table or reference at any depth.
func IsFlat(t Type) bool {
	switch t.Kind {
	case KindString, KindXString, KindTable, KindRef:
		return false
	case KindStruct:
		for _, c := range t.Struct.Components {
			if !IsFlat(c.Type) {
				return false
			}
		}
	}
	return true
}

// isCharStruct reports whether a flat structured type is character-like: every leaf c, n, d or t.
func isCharStruct(t Type) bool {
	for _, l := range structLeaves(t, nil, nil) {
		if fragClass(l.t.Kind) != fragChar {
			return false
		}
	}
	return true
}

// charFragment is the whole of a character-like structured type as one character-like fragment.
func charFragment(t Type) fragment {
	f := fragment{class: fragChar, leaves: structLeaves(t, nil, nil)}
	for _, l := range f.leaves {
		f.length += l.t.textLength()
	}
	return f
}

// CharStructText is a flat character-like structure as a field of type c of its length (docs/spec/functions.md,
// "Structures as character-like operands"): that type and the characters of the components, joined.
func CharStructText(t Type, v Struct) (Type, string) {
	f := charFragment(t)
	return TypeC(f.length), fragmentText(v, f)
}

// CharStructFrom is the value of a flat character-like structure of type t holding the characters of text, the value
// of a c field of its length, cut at the lengths of the components without a conversion.
func CharStructFrom(t Type, text string) Struct {
	r := initialStruct(t)
	setFragmentText(r, charFragment(t), text)
	return r
}

// blankStruct is the value a structure gets where a move gives a component nothing: blanks for the character-like
// components, which the fragment view fills as text, and the initial value for every other.
func blankStruct(t Type) Struct {
	s := initialStruct(t)
	for _, l := range structLeaves(t, nil, nil) {
		if fragClass(l.t.Kind) == fragChar {
			leafSet(s, l.path, repeatText(' ', l.t.textLength()))
		}
	}
	return s
}

// fragmentText is the characters (or bytes) of a character-like (or byte-like) fragment of v, joined.
func fragmentText(v Struct, f fragment) string {
	s := ""
	for _, l := range f.leaves {
		s += leafGet(v, l.path).(string)
	}
	return s
}

// setFragmentText cuts text, left-aligned in the length of the fragment, at the lengths of its leaves: padded with
// blanks, or with bytes 00 for a byte-like fragment.
func setFragmentText(v Struct, f fragment, text string) {
	if f.class == fragByte {
		if len(text) < f.length {
			text += string(make([]byte, f.length-len(text)))
		}
		for _, l := range f.leaves {
			leafSet(v, l.path, text[:l.t.Length])
			text = text[l.t.Length:]
		}
		return
	}
	text = textLeft(text, f.length, ' ')
	for _, l := range f.leaves {
		n := 2 * l.t.textLength()
		leafSet(v, l.path, text[:n])
		text = text[n:]
	}
}

// moveFragments is a move between flat structures of different types: fragment by fragment as long as both have one,
// a character-like or byte-like fragment as its text, left-aligned, the numeric components as their values (a p as
// its digits, so the decimal point moves with the decimals of the target); the components behind them blank or
// initial (blankStruct).
func moveFragments(src Type, v Struct, dst Type) Struct {
	r := blankStruct(dst)
	fs, fd := fragments(src), fragments(dst)
	for i := 0; i < len(fs) && i < len(fd); i++ {
		a, b := fs[i], fd[i]
		if a.class != b.class {
			panic(fmt.Sprintf("abap: no conversion from %v to %v: fragment %d differs", src, dst, i+1))
		}
		switch a.class {
		case fragChar, fragByte:
			setFragmentText(r, b, fragmentText(v, a))
		default:
			for j := 0; j < len(a.leaves) && j < len(b.leaves); j++ {
				leafSet(r, b.leaves[j].path, leafGet(v, a.leaves[j].path))
			}
		}
	}
	return r
}

// fieldToStruct is a move of an elementary field into a flat structure: a character-like structure takes the field
// converted to a c of its length; any other structure takes a c field in its first fragment, which is character-like
// and at least as long, its other components blank or initial.
func fieldToStruct(src Type, v any, dst Type) (any, error) {
	r := blankStruct(dst)
	f := fragments(dst)
	if isCharStruct(dst) {
		f = []fragment{charFragment(dst)}
	} else if src.Kind != KindC || f[0].class != fragChar || src.Length > f[0].length {
		panic(fmt.Sprintf("abap: no conversion from %v to %v", src, dst))
	}
	c, err := Convert(src, v, TypeC(f[0].length))
	if err != nil {
		return nil, err
	}
	setFragmentText(r, f[0], c.(string))
	return r, nil
}

// structToField is a move of a flat structure into an elementary field: a character-like structure as a c of its
// length, any other structure as its first fragment, character-like, into a c field at most as long.
func structToField(src Type, v Struct, dst Type) (any, error) {
	f := fragments(src)[0]
	if isCharStruct(src) {
		f = charFragment(src)
	} else if dst.Kind != KindC || f.class != fragChar || dst.Length > f.length {
		panic(fmt.Sprintf("abap: no conversion from %v to %v", src, dst))
	}
	return Convert(TypeC(f.length), fragmentText(v, f), dst)
}
