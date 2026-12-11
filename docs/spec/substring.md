# Subfields: offset and length

What `dobj+off(len)`, `dobj+off` and `dobj(len)` give on the elementary kinds, as a source and as a target: which
data objects take them, the type of the subfield, the bounds, the whole-field forms, the offset and length operands and
the order of evaluation. The keyword documentation section is "Offset/Length Specifications for Substring Access"
(`abenoffset_length`); where it leaves a case open, the expected behaviour is worked out from its rules for the
neighbouring cases and from experience, and decided as "Documentation enforced behaviour" in
[aot_for_abap.md](../aot_for_abap.md) says.

Structures have a section of their own, "Structures". Not covered: field symbols, references and generically typed
operands, and `ASSIGN`, whose offsets and lengths have rules of their own.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`substring.tsv`](../../runtime/go/abap/testdata/substring.tsv) | 942 | sources: variable and literal bounds, the whole-field forms, operand types, inline declarations |
| [`substring_target.tsv`](../../runtime/go/abap/testdata/substring_target.tsv) | 583 | targets: bounds, sources of every kind, the whole-field forms, operand types, overlaps, order |
| [`structure_operand.tsv`](../../runtime/go/abap/testdata/structure_operand.tsv) | 33 of 126 | subfields of flat structures, see "Structures" |

Both run on the generic path (`runtime/go/abap/substring_table_test.go`) and end to end (`test/cells/`). The order
against a calculation and calculations into subfields are end-to-end tests (`test/substring.test.ts`).

## Data objects and forms

| Kind | Offset and length | Type of the subfield | Units |
|---|---|---|---|
| `c` | yes | `c` | characters |
| `n` | yes | `n` | characters |
| `d`, `t` | yes | `n` | characters |
| `string` | yes, as a source only | `string` | characters |
| `x` | yes | `x` | bytes |
| `xstring` | yes, as a source only | `xstring` | bytes |
| `i int8 b s p f decfloat16 decfloat34 utclong` | the whole field only | | bytes |

- A character is a UTF-16 code unit, so a subfield can cut between the two code units of a character outside the Basic
  Multilingual Plane.
- Forms: `dobj+off(len)`, `dobj+off` and `dobj(len)`; `*` as the length is the rest of the data object, as no length is.
- `off` and `len` are literals without a sign, constants or data objects. A literal of another type, an expression and
  a function call are not offsets or lengths, and neither literals nor text symbols take them.
- At a write position only a flat data object takes an offset or length: writing a subfield of a `string` or `xstring`
  is a syntax error.

## The whole field

`dobj+0`, `dobj(*)` and `dobj+0(*)`, and `dobj+off(len)`, `dobj+off` and `dobj(len)` with literals or constants whose
value is 0 for the offset or the length of `dobj` for the length, are `dobj` itself, on every kind:

- the type is that of `dobj`: `d+0(8)` is a `d`, whose value in a calculation is a number of days, not the number its
  digits spell
- a numeric field and a `utclong` take these forms and no other, `L` being their length in bytes: `b` 1, `s` 2, `i` 4,
  `int8`, `f`, `decfloat16` and `utclong` 8, `decfloat34` 16, `p` its `LENGTH` (`i+0(4)`, `p(5)`)
- a `string` and an `xstring` have no static length, so only `+0`, `(*)` and `+0(*)` are the whole field, as a source;
  `s(5)` is a subfield
- as a target the form is the field, so the source is converted into the type of `dobj`

With a variable as offset or length the type is decided when the statement runs: a subfield that turns out to cover
all of a flat `dobj`, offset 0 and its whole length, is `dobj` with its type as well. Of a `d` or `t` it is a `d` or
`t` then (`d+off` with `off` 0 is a number of days in a calculation, and a source is moved into it as into a `d`),
while any shorter subfield is an `n`. An inline declaration takes the type known when the program is built, see
"Inline declarations".

## Bounds

With `off` 0 when not given, and the length the rest of the data object when not given or `*`:

| Data object | Valid | Length 0 |
|---|---|---|
| flat (`c n d t x`) of length `L` | `0 <= off`, `1 <= len`, `off + len <= L` | not valid, so `off = L` is not either |
| `string`, `xstring` of current length `L` | `0 <= off <= L`, `0 <= len <= L - off` | valid: an empty subfield |

- Bounds outside these that can be known statically are a syntax error: on a flat field a static offset at or beyond
  the end without a length, a static length beyond the field or of 0, and an offset and length that exceed it together.
  With a variable offset or length the other bound is checked when the statement runs, also where it alone is already
  beyond the field (`c+5(len)` of a `c` of length 5).
- The bounds of a `string` and an `xstring` are checked when the statement runs.
- Otherwise `CX_SY_RANGE_OUT_OF_BOUNDS`. A target is left unchanged. Its attributes hold the subfield as written and
  the data object: `OFFSET` the offset, `LENGTH` the length, each 0 where not given (`c+o` has the length 0, not the
  rest), `SIZE` the length of the data object in characters, or in bytes for `x` and `xstring`, of a `string` its
  current length. `c+9(1)` of a `c` of length 5 gives 9, 1 and 5, `c+1(-1)` 1, -1 and 5.

## Offset and length operands

Both are operand positions of type `i`. A data object of another type is converted to `i` by the conversion table
([conversion.md](conversion.md)), with its rounding and its exceptions, and the result is checked against the bounds.
An operand of type `f`, `decfloat16` or `decfloat34` at build time is refused as out of scope; abap2go wants it written
as `CONV i( … )` ([aot_for_abap.md](../aot_for_abap.md), "Integer operands"). The table below holds for every type,
and for these three it is what an operand of a generic type gets:

| Operand | Examples |
|---|---|
| rounds, half away from zero | `p` and `f` 1.5 give 2, -0.4 gives 0, -0.5 gives -1 (out of bounds) |
| `c`, `string` | `' 1 '` and `+2` as numbers, blank and empty 0, `1-` -1; `abc` and `1E0` raise `CX_SY_CONVERSION_NO_NUMBER` |
| `d`, `t` | the days and the seconds |
| `x`, `xstring` | the integer of the bytes |
| beyond the range of `i` | `CX_SY_CONVERSION_OVERFLOW` |
| `f` infinity or NaN | `CX_SY_CONVERSION_OVERFLOW` |
| decimal floating point infinity or NaN | `CX_SY_CONVERSION_NO_NUMBER` |
| `utclong` | syntax error |

The offset is converted first, then the length, then the bounds are checked: an offset beyond the data object and a
length that does not convert raise the conversion's exception.

## Targets

A subfield of a flat field is a data object of the subfield's type and length. A source is converted into it by the
conversion table, as into a field of that type, with the same exceptions and the same value left after one
(`c+1(3) = -12345` stores `*5-`), and the other characters or bytes of the field stay. An assignment operator takes
the subfield as both operand and target.

`CLEAR` and `FREE` of a subfield give it the initial value of its type and leave the rest of the field: blanks of a
`c` subfield, zeros of an `n` (also of a `d` or `t`), zero bytes of an `x` (`CLEAR d+4(2)` of `20261208` gives
`20260008`). `CLEAR … WITH val` fills only the subfield ([functions.md](functions.md), "CLEAR … WITH val").

A source that overlaps its target is read before the target is written: `c+1(5) = c+0(5)` shifts five characters one
to the right.

## Order

In a statement that writes a subfield or reads some:

1. the offset and length of the target, converted and checked
2. those of the sources, from left to right, each converted and checked
3. the calculation, if there is one, and the conversion into the target

So `c+off(1) = 1 / zero` raises `CX_SY_RANGE_OUT_OF_BOUNDS` for an offset outside `c`, and so does
`i = 1 / zero + n+off(1)`. The rules of the operand of `CASE` are in [comparison.md](comparison.md), "CASE".

## Inline declarations

`DATA(r) = <subfield>.` declares `r` with the type of the subfield. The length of a subfield of a flat field has to be
known statically, so the offset and length are literals or constants: `DATA(r) = c+1(2).` is a `c` of length 2,
`DATA(r) = d+4(2).` an `n` of length 2, and the whole-field forms declare the type of the field (`DATA(r) = d+0(8).`
is a `d`). A subfield of a `string` or `xstring` declares a `string` or `xstring`, with variables too.

## Structures

A flat structure takes an offset and a length (`abenoffset_length`) where it is character-like, every component `c`,
`n`, `d` or `t` at any depth, or where its first fragment is character-like and the subfield lies within that fragment
([conversion.md](conversion.md), "Structures", for the fragment view). A structured component (`m-h+1(2)`) is a
structure here like any other.

- The subfield is one of the field of type `c` that holds the characters of the first fragment, the components
  joined; of a character-like structure that is all of it. Its bounds are those of a flat field of that length, and
  the subfield has type `c`, whatever the types of the components it covers.
- `p+0`, `p(*)` and `p+0(*)` are `p` itself, the structure with its type, also where `p` takes no offset or length at
  all; so is `p(L)` and `p+0(L)` of a character-like structure, `L` its length. The rules of the position then decide,
  such as those of a move between a structure and an elementary field. Of a structure that is not character-like
  `p(L)` with `L` the length of the first fragment is a `c` field of that length, not the structure.
- Bounds outside the first fragment that can be known statically are a syntax error, as is a subfield of a structure
  that is not flat or whose first fragment is not character-like. Without a length, or with `*`, a subfield from an
  offset other than 0 reaches to the end of the structure, so it is valid only for a character-like structure.
- With a variable offset or length the bounds are checked when the statement runs: outside a character-like structure
  `CX_SY_RANGE_OUT_OF_BOUNDS`, as for a flat field; outside the first fragment of a structure that is not
  character-like the program ends with the runtime error `DATA_UC_STRUCT_C_OFFSET_LENGTH`.
- As a target the subfield takes the source converted into its `c` type, and the characters of the fragment are cut at
  its components without a conversion: `p+2(2) = 7` of a `c2` and an `n2` component stores `7` and a blank in the `n`
  component. The components behind the first fragment keep their values. `CLEAR` gives the subfield blanks.
- Order and overlaps are those of a flat field.

Compiled (2026-12-11): the lowering takes a structure with an offset or length as a whole and, for any form other
than the structure itself, makes the subfield one of a source of kind `structure_text` over the first fragment
(`ZABAP2G_IR`). The emitter reads it as the characters of the fragment's components joined, takes the subfield with
`abap.Substring`, or with `abap.FragmentSubstring` for a structure that is not character-like, and writes a value back
into the components of the fragment only. The 33 cells pass on the generic path and end to end.

## Compiler status

Compiled: literals, constants and variables as offset and length, `*`, the whole-field forms with literals and
constants, and inline declarations from a subfield. A constant is known when the program is built where ABAP is
expected to know it: its `VALUE` a number literal or a text literal of digits only, `IS INITIAL`, or another such
constant. Only such a constant gives the whole field of a numeric field or the length of a subfield; any other
constant is read when the statement runs, as a variable is. With a value of 0 written otherwise (`VALUE '0.0'` of a
`p`, `VALUE ' '` of a `c`), the whole-field form of a numeric field is expected to be a syntax error, although the
keyword documentation speaks of the value.

In the patch, not released yet: an inline declaration from `d+0(8)`, `d(8)` or `t+0(6)` typed `n` instead of the type
of the field (arcanist123/abaplint#100, PR abaplint#4968), and `u(8)` and `u+0(8)` of a `utclong` reported although
they are the field itself (PR abaplint#4903).
