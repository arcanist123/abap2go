package abap

import "slices"

// The cells of the component operator CORRESPONDING, from testdata/corresponding.tsv (its header explains the format), run
// on the generic path (docs/spec/corresponding.md) by the runner of reference.tsv (TestReferenceTable). Where the value
// is built, in the target or aside, is decided as for VALUE (assignConstructed in value_constructor_test.go).

// corresponding builds CORRESPONDING type( … ) in the data object r of type t, which the code calls name.
func (e *expressionCell) corresponding(r DataRef, t Type, toks []string, name string) error {
	c := &Correspondence{}
	inner := toks[2 : len(toks)-1]
	skip := func(word string) bool {
		if inner[0] != word {
			return false
		}
		inner = inner[1:]
		return true
	}
	if skip("EXACT") {
		panic(notRun("EXACT is not part of the milestone"))
	}
	c.Deep = skip("DEEP")
	c.Appending = skip("APPENDING")
	var base []string
	if skip("BASE") || c.Appending {
		end := parenEnd(inner, 0)
		base, inner = inner[1:end], inner[end+1:]
	}
	n := extent(inner)
	operand, rest := inner[:n], inner[n:]
	if len(rest) > 0 && rest[0] == "DISCARDING" {
		c.Discard, rest = true, rest[2:]
	}
	srcType := e.typeOfOperand(operand, nil)
	if err := e.mapping(c, rest, srcType, t); err != nil {
		return err
	}

	self := len(operand) == 1 && operand[0] == name
	var src any
	evaluate := func() error {
		v, err := e.value(operand, nil)
		src = v.v
		if err == nil && self && c.Mapped {
			src = copyValue(src)
		}
		return err
	}
	if base == nil {
		if self && !c.Mapped {
			return nil
		}
		if err := evaluate(); err != nil {
			return err
		}
		done, err := CorrespondingStart(r, t, src, self)
		if err != nil {
			return err
		}
		defer done()
		return Corresponding(srcType, src, t, r, c)
	}
	// the start value is assigned before the operand is evaluated
	kept, err := e.startValue(r, t, base, name)
	if err != nil {
		return err
	}
	if err := evaluate(); err != nil {
		return err
	}
	if self && !c.Mapped {
		return nil
	}
	if !kept {
		defer e.held(r, t)()
	}
	return Corresponding(srcType, src, t, r, c)
}

// mapping reads [MAPPING …] [EXCEPT …] of one level into c and evaluates the operands behind DEFAULT; src and dst are
// the types of the two structures or tables.
func (e *expressionCell) mapping(c *Correspondence, toks []string, src, dst Type) error {
	row := func(t Type) Type {
		if t.Kind == KindTable {
			return t.Table.Row
		}
		return t
	}
	src, dst = row(src), row(dst)
	component := func(t Type, name string) Type {
		if t.Kind != KindStruct {
			return t
		}
		return t.Struct.Components[t.Struct.component(name)].Type
	}
	c.Mapped = len(toks) > 0
	if len(toks) > 0 && toks[0] == "MAPPING" {
		toks = toks[1:]
		for len(toks) > 0 && toks[0] != "EXCEPT" {
			if toks[0] == "(" {
				// ( t = s [DISCARDING DUPLICATES] [MAPPING …] [EXCEPT …] )
				end := parenEnd(toks, 0)
				p := MappedComponent{Target: toks[1], Source: toks[3], Nested: &Correspondence{Deep: true}}
				level := toks[4:end]
				if len(level) > 0 && level[0] == "DISCARDING" {
					p.Nested.Discard, level = true, level[2:]
				}
				if err := e.mapping(p.Nested, level, component(src, p.Source), component(dst, p.Target)); err != nil {
					return err
				}
				c.Pairs, toks = append(c.Pairs, p), toks[end+1:]
				continue
			}
			// t = [s] [DEFAULT operand] or t = s DISCARDING DUPLICATES
			p := MappedComponent{Target: toks[0]}
			if toks = toks[2:]; toks[0] != "DEFAULT" {
				p.Source, toks = toks[0], toks[1:]
			}
			if len(toks) > 0 && toks[0] == "DEFAULT" {
				n := 1 + operandExtent(toks[1:])
				v, err := e.source(toks[1:n], component(dst, p.Target))
				if err != nil {
					return err
				}
				p.HasDefault, p.Default, toks = true, copyValue(v), toks[n:]
			} else if len(toks) > 0 && toks[0] == "DISCARDING" {
				p.Nested, toks = &Correspondence{Deep: true, Discard: true}, toks[2:]
			}
			c.Pairs = append(c.Pairs, p)
		}
	}
	if len(toks) > 0 {
		c.Except = toks[1:]
		c.ExceptAll = slices.Contains(c.Except, "*")
	}
	return nil
}
