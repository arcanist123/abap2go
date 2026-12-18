# DESCRIBE FIELD

The statement `DESCRIBE FIELD` (`abapdescribe_field`) with the additions `TYPE`, `COMPONENTS`, `LENGTH … IN BYTE MODE`
or `IN CHARACTER MODE` and `DECIMALS`: what it gives for a data object of each kind and length, a subfield or a
literal, and what happens to a result that does not fit its target. Milestone 1 ([compiler_history.md](../compiler_history.md),
"Milestone 1") took the elementary data objects; milestone 2 adds structures, internal tables and data references
(see "Flat character-like structures" and "Structures, tables and references"). Not part of either: `OUTPUT-LENGTH`,
`HELP-ID` and `EDIT MASK`, the internal variant `INTO`, object references, enumerated types and boxed components. A
field symbol or a formal parameter of a generic type is a data object whose type is known only when the statement
runs: its results are those of the generic path below.

Where the keyword documentation states a result, abap2go implements that result. It states the type IDs, the lengths
in bytes and in characters, and the decimals; the cases it does not state (subfields, literals, what a result does to a
target that is too small) follow from its rules for the neighbouring cases and from the conversion table.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`describe_field.tsv`](../../runtime/go/abap/testdata/describe_field.tsv) | 778 | the three additions on every kind and many lengths (`c` and `n` up to 262143, `x` up to 524287, `p` of every length and the decimals at the borders), the length in characters, one addition at a time, values that make no difference, every subfield form on every flat kind with literals and variables as offset and length, the whole-field forms of the numeric kinds, the forms that are syntax errors, and literals and system fields |
| [`describe_targets.tsv`](../../runtime/go/abap/testdata/describe_targets.tsv) | 547 | each result stored into targets of 19 types with a start value, the results that end the program, the forms that are syntax errors, and a data object that is its own target |
| [`describe_structure.tsv`](../../runtime/go/abap/testdata/describe_structure.tsv) | 127 | structures of two components of every pair of alignments, with strings, references and tables, nested structures, includes and groups, components and subfields, tables and data references, `COMPONENTS` into targets of other types, the order of the stores, and the forms that are syntax errors |

The first two run on the generic path (`runtime/go/abap/describe_test.go`) and end to end (`test/cells/`). The cells of
literals and system fields run end to end only: their type is the compiler's. `describe_structure.tsv` runs on the
generic path (`runtime/go/abap/describe_structure_test.go`) and end to end.

## The data object

`DESCRIBE FIELD dobj` takes a variable, a constant, a subfield, a literal or a system field of an elementary type. An
expression (`i + 1`) and a function call are not data objects and are syntax errors.

A data object typed through a data element has the type the data element resolves to, and every result below is that of
the type: `DESCRIBE` sees `sy-datum` as a `d` and a data element of type `CHAR` and length 20 as a `c` of length 20.
To the compiler a data element is only its type, and `HELP-ID` and `EDIT MASK`, which are what tell a data element
from its type, are not part of the milestone. `test/ddic.test.ts` describes a data object of every dictionary type,
through a data element and through a domain.

The value of the data object makes no difference to any result, neither does the length of a `string` or an `xstring`.

## TYPE

`TYPE typ` gives one character, case-sensitive. The result is a `c` of length 1.

| Kind | `c` | `n` | `d` | `t` | `string` | `x` | `xstring` | `i` | `int8` | `b` | `s` | `p` | `f` | `decfloat16` | `decfloat34` | `utclong` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| ID | `C` | `N` | `D` | `T` | `g` | `X` | `y` | `I` | `8` | `b` | `s` | `P` | `F` | `a` | `e` | `p` |

A structure, a table and a reference have IDs of their own (see "Structures, tables and references"); an enumerated
type has `k`, outside the milestone. The data object is described by what it is: a data object declared `TYPE zbyte`
with a data element of the built-in type `INT1` is a `b`.

## LENGTH

`LENGTH len IN BYTE MODE` gives the length of the data object in memory, `IN CHARACTER MODE` its length in characters.
The result is an `i`. The lengths in bytes are those of [storage.md](storage.md), "Types":

| Kind | In bytes | In characters |
|---|---|---|
| `c`, `n` of length *L* | 2 × *L* | *L* |
| `d` | 16 | 8 |
| `t` | 12 | 6 |
| `string`, `xstring` | 8 | syntax error |
| `x` of length *L* | *L* | syntax error |
| `i` | 4 | syntax error |
| `int8`, `f`, `decfloat16`, `utclong` | 8 | syntax error |
| `decfloat34` | 16 | syntax error |
| `b` | 1 | syntax error |
| `s` | 2 | syntax error |
| `p` of length *L* | *L* | syntax error |

- The length of a `string` or an `xstring` in bytes is the length of the reference, 8, not that of its content.
- Trailing blanks count: the length is that of the data object, not that of its content.
- A `LENGTH` addition without `IN BYTE MODE` or `IN CHARACTER MODE`, and two of them, are syntax errors.
- A data object whose type is known only when the statement runs and that is not character-like (a `string`, an `x`,
  an `xstring` or a numeric kind) ends the program with a runtime error on `IN CHARACTER MODE`: `UC_OBJECTS_NOT_CHAR`
  for an `x`, `OBJECTS_NOT_CHAR` for the other kinds.

## DECIMALS

`DECIMALS dec` gives the decimals of a `p`, and 0 for every other kind. The result is an `i`. The decimals of a `p`
do not depend on its length (`p LENGTH 1 DECIMALS 14` has 14).

## Subfields

A subfield `dobj+off(len)` is the data object of the subfield's type and length ([substring.md](substring.md), "Kinds"
and "The whole field"), and `DESCRIBE FIELD` describes that:

| Data object | A subfield that is not the whole field | The whole field |
|---|---|---|
| `c` | `c` of the length of the subfield | `c` of the length of the field |
| `n` | `n` | `n` |
| `d`, `t` | `n` of the length of the subfield | the field: `D` with 16 bytes, `T` with 12 |
| `x` | `x` of the length of the subfield | `x` |
| `string`, `xstring` | syntax error | syntax error |
| `i int8 b s p f decfloat16 decfloat34 utclong` | syntax error | the field |

- The whole field is `dobj+0`, `dobj(*)`, `dobj+0(*)`, `dobj(L)` and `dobj+0(L)` with *L* the length of the field in
  characters for `c`, `n`, `d` and `t` and in bytes for `x` and the numeric kinds. With a variable as offset or length the type is decided when the
  statement runs, and a subfield that covers a flat field from offset 0 to its end is the field.
- A `string` and an `xstring` take no offset and no length, `dobj+0` and `dobj(*)` included.
- `IN CHARACTER MODE` of a subfield is its length in characters: 2 for `c+1(2)`.
- The bounds are those of [substring.md](substring.md), "Bounds": a static bound that cannot hold is a syntax error;
  a variable one that does not hold raises `CX_SY_RANGE_OUT_OF_BOUNDS` when the statement runs, and no target is
  changed. The offset and the length are converted to `i` first.

## Flat character-like structures

A flat structure whose components are all of type `c`, `n`, `d` or `t`, at any depth, is a flat character-like
structure ([functions.md](functions.md), "Structures as character-like operands"). The keyword documentation lets `IN
CHARACTER MODE` describe a data object whose type is flat and character-like, and so such a structure: `LENGTH len IN
CHARACTER MODE` gives its length in characters, the sum of the lengths of its components (8 for a `d`, 6 for a `t`),
as it gives that of a `c` field of that length. A structured component (`s-sub`) that is flat and character-like is
described the same way, also where the structure around it is not.

- The value makes no difference: a structure of blanks has the length of any other.
- The result is an `i`, stored into the target as "Targets" says: `n3` takes `006` for a structure of two `c3`.
- `IN CHARACTER MODE` of a structure that is not flat and character-like is a syntax error.
- The other additions on a structure are those of "Structures, tables and references".

The cells are in [`structure_operand.tsv`](../../runtime/go/abap/testdata/structure_operand.tsv), with the other
cells of flat character-like structures as operands: a structure, a nested one, a structured component of a
character-like and of a not character-like structure, a structure of a `d` and a `t`, and targets of type `i`, `n`,
`c` and `string`. They run on the generic path (`runtime/go/abap/structure_operand_test.go`, the structure taken as
its `c` field) and end to end.

## Structures, tables and references

A structure, an internal table and a data reference are described as a whole. The keyword documentation states the IDs
and the alignment of each kind (`abenalignment`); the length in bytes of a structure follows from them.

| Data object | `TYPE` | `COMPONENTS` | `LENGTH … IN BYTE MODE` | `DECIMALS` |
|---|---|---|---|---|
| a flat structure | `u` | its direct components | its components with the alignment gaps | 0 |
| a deep structure (a `string`, an `xstring`, a table or a reference at any depth) | `v` | its direct components | its components with the alignment gaps | 0 |
| an internal table | `h` | 0 | 8 | 0 |
| a data reference | `l` | 0 | 8 | 0 |
| an elementary data object | as "TYPE" | 0 | as "LENGTH" | as "DECIMALS" |

An object reference has the ID `r` and is 8 bytes long like a data reference; it is not part of the milestone.

**COMPONENTS.** `COMPONENTS com` comes only behind `TYPE typ`: alone, or before `TYPE`, it is a syntax error. Its
result is an `i`, the number of the components of the top level: a nested structure counts as one, the components of
an `INCLUDE TYPE | STRUCTURE` count one by one, with `AS name` too, and the name of a group does not count. It is
stored as "Targets" says, into any target but a `utclong`: 2 is `  2 ` in a `c4`, `002` in an `n3`, `00010103` in a `d`.

**The length in bytes.** The components lie in the order of the type, each at the next offset that is a multiple of
its alignment, and the length of the structure is that of its components with the gaps, padded at the end to a
multiple of the alignment of the structure, the strictest of its components:

| Component | Bytes | Alignment |
|---|---|---|
| `x`, `p` of length *L* | *L* | 1 |
| `b` | 1 | 1 |
| `c`, `n` of length *L* | 2 × *L* | 2 |
| `d`, `t` | 16, 12 | 2 |
| `s` | 2 | 2 |
| `i` | 4 | 4 |
| `string`, `xstring`, a reference | 8 | 4 |
| `int8`, `f`, `decfloat16`, `utclong`, an internal table | 8 | 8 |
| `decfloat34` | 16 | 16 |
| a structure | its length | the strictest of its components |

- `{x1 i}` and `{i x1}` are 8 bytes, `{c1 x1}` 4, `{x1 decfloat34 x1}` 48, `{x1 string}` 12, `{x9 table}` 24.
- `{c3 x3}` is 10 bytes: 6 for the `c`, 3 for the `x`, and one byte of trailing gap to a multiple of 2. The keyword
  documentation gives 9 for it in an example of `abapdescribe_field`, against its own alignment rules, which give 10.
- A nested structure is a component with its own length, trailing gap included, and its own alignment:
  `{x1 {x1 c6} i}` is 20 bytes, its substructure 14; `{{i x1} x1}` 12.
- An `INCLUDE TYPE | STRUCTURE`, with `AS name` or without, is laid out as a nested structure of the included type
  (`abenalignment`): `{x1 INCLUDE {c1 i} x1}` is 16 bytes, `{INCLUDE {i c1} c1}` 12. A group, `s-name`, is described
  as a structure of the included type (8 bytes for `{c1 i}`).
- The length of a table or a string component is that of its reference, whatever it holds.

**Components and subfields.** A component `s-comp` is described by its own type, a structure as above. `s+0`, `s(*)`
and `s+0(*)` are the structure itself, also where it is deep or not character-like at its start. Any other subfield
is one of a flat structure whose first fragment is character-like ([substring.md](substring.md), "Structures"), a
`c` of the length of the subfield: `TYPE` gives `C`, 4 bytes for `s+1(2)`. A subfield of a structure that is not
character-like at its start, or of a deep one, is a syntax error.

**IN CHARACTER MODE.** A flat character-like structure has a length in characters (see "Flat character-like
structures"). Of any other structure, a table or a reference `IN CHARACTER MODE` is a syntax error; where the type is
known only when the statement runs the program ends with a runtime error: `UC_OBJECTS_NOT_CHAR` for a flat structure,
`OBJECTS_NOT_CHAR` for a deep one, a table and a reference.

Through a field symbol of a generic type the results are those of the data object it points at.

## Literals, constants and system fields

The type of a literal is that of the literal, and `DESCRIBE FIELD` gives its length as it gives that of a data object of
the type. A constant is a data object of its type.

| | Type | Bytes |
|---|---|---|
| a text field literal `'abc'` | `c` of the number of characters, trailing blanks included | 6 |
| `''` and `' '` | `c` of length 1 | 2 |
| a string literal `` `abc` `` and ``` `` ``` | `string` | 8 |
| an integer literal | `i` | 4 |
| an integer literal beyond the range of `i` | `p`, expected of length 8 for 2147483648 and 9999999999 and of length 16 for 9223372036854775807 and 1234567890123456789012 | 8 and 16 |
| `sy-subrc`, `sy-tabix`, `sy-index` | `i` | 4 |
| `sy-datum`, `sy-uzeit` | `d`, `t` | 16, 12 |
| `sy-langu`, `sy-mandt` | `c` of length 1 and 3 | 2, 6 |

Which of these a literal is, is up to the typing of literals ([calculation.md](calculation.md), "2. Operands"). The cells
run end to end only.

## Targets

Each addition has a target, a data object the result can be converted to, or an inline declaration (see "Inline
declarations").
The result of `TYPE` is a `c` of length 1, that of `LENGTH` and `DECIMALS` an `i`, and it is stored as an assignment of
that value stores it, by the conversion table ([conversion.md](conversion.md)): `c5` takes `  10 ` for the length 10,
`n5` takes `00010`, `d` takes `00010109` for the length 8, a `string` takes `10 `, `f` the number 10 and `x4` the bytes
0000000A.

- `TYPE` takes a target of type `c`, `n`, `d`, `t` or `string`; a numeric, a byte-like or a `utclong` target is a syntax
  error. A `n` target keeps the digits of the ID and nothing else (`C` gives `0`, `8` gives `8`).
- `LENGTH` and `DECIMALS` take a target of any elementary type but `utclong`, which a number cannot be converted to.
- Where the conversion raises an exception the statement ends the program with a runtime error, as the statements
  `SET BIT`, `GET BIT` and `SHIFT` do: `CONVT_OVERFLOW` where the number does not fit the target (a length of 600 in a
  `b`, one of 40000 in an `s`), `BCD_FIELD_OVERFLOW` where it does not fit a `p`. A conversion that wraps does not
  raise: 600 is `58` in an `x1`. The data objects keep the values they had.
- The data object can be its own target (`DESCRIBE FIELD r LENGTH r IN BYTE MODE`): the result is that of the type the
  data object has, before it is stored.
- A target that is not touched keeps its value: `DESCRIBE FIELD a TYPE t` leaves the targets of the other additions
  alone.

## Order

The additions can be written in any order, but the results are stored in one order whatever the order written:
`COMPONENTS`, then `LENGTH`, then `TYPE`, then `DECIMALS`. It shows where one data object is the target of two
additions: after `DESCRIBE FIELD p DECIMALS r LENGTH r IN BYTE MODE` for a `p LENGTH 6 DECIMALS 3`, `r` is expected to
hold 3, after `DESCRIBE FIELD p TYPE c LENGTH c IN BYTE MODE` `c` is expected to hold `P`, and after `DESCRIBE FIELD s
TYPE t COMPONENTS r LENGTH r IN BYTE MODE` for a structure of 10 bytes `r` holds 10. A subfield with a variable offset or
length, of the data object or of a target, is checked before any result is stored.

## sy-subrc

`DESCRIBE FIELD` leaves `sy-subrc` as it is.

## The generic path

`runtime/go/abap/describe.go`: `TypeID`, `FieldComponents`, `FieldLength` and `FieldDecimals` give the results for a
type known at run time, `StatementStore` stores one into a target as above. The length of a structure
(`abap.StructLength`) is worked out from its type, whose includes (`abap.StructType`, `Includes`) and groups are laid
out as nested structures; no value holds it. With static types the compiler computes each result when
it builds the program and the statement is a constant move. The type values of the compiled program list the groups
and includes of each structure ([storage.md](storage.md), "The compiled form"), so a structure whose type is known only
when the statement runs is laid out as the compiler lays it out.

## Inline declarations

`DESCRIBE FIELD a TYPE DATA(t)`, `COMPONENTS DATA(n)`, `LENGTH DATA(l) IN BYTE MODE` and `DECIMALS DATA(d)` declare
a `c` of length 1 for `TYPE` and an `i` for the others. They are not part of the cells: `test/describe.test.ts` runs them.

## Compiler status

Compiled (step 10 of the milestone): `DESCRIBE FIELD` with `TYPE`, `LENGTH … IN BYTE MODE` or `IN CHARACTER MODE` and
`DECIMALS`, of a literal, a constant, a variable, a component, a system field of the table above or a subfield, into
variables, components, subfields and inline declarations, and `LENGTH … IN CHARACTER MODE` alone of a flat
character-like structure (2026-12-11), which the lowering wraps as a source of kind `structure_text`, a `c` of its
length, so its length is fixed when the program is built. "Structures, tables and references" is compiled too
(2026-12-18): `TYPE`, `COMPONENTS`, `LENGTH … IN BYTE MODE` or `IN CHARACTER MODE` and `DECIMALS` of a structure, a
component, a group, a subfield, a table or a data reference, each result a constant of the build (`zabap2g_ir=>layout`
gives the length in bytes, by the alignment of "The length in bytes"). A plain `INCLUDE TYPE | STRUCTURE` leaves no
trace in the type abaplint gives a structure, so the dump reads it from the declaration, or from the fields of a
dictionary structure ([dump_format.md](../dump_format.md), "components.tsv"), and the compiler lays it out as a
substructure. A field symbol or a parameter of a generic type, whose results are those of the generic path, is not
compiled yet ([references.md](references.md)). `sy-tabix`, `sy-datum`, `sy-uzeit`, `sy-langu` and
`sy-mandt` are described by their type only: they are not compiled as operands anywhere else, and `DESCRIBE FIELD`
never reads their values. Each result is that of the type of the data object (`abap.TypeID`,
`abap.FieldLength`, `abap.FieldDecimals`), with a static type fixed when the program is built; a subfield with a
variable offset or length is described as it turns out when the statement runs. Each result is stored as
"Targets" says (`abap.DescribeMove`), in the order of "Order".

End to end, 766 of the 778 cells of `describe_field.tsv` pass and 534 of the 547 of `describe_targets.tsv`. The
other 25 are syntax errors that abaplint does not report (arcanist123/abaplint#106): an offset or length on a `string`
or an `xstring`, and a target of `TYPE` that is not character-like or of `LENGTH` or `DECIMALS` of type `utclong`.
They are invalid ABAP, whose result is undefined ([aot_for_abap.md](../aot_for_abap.md), "Valid input is assumed"), so
they are not run end to end. Of `describe_structure.tsv` the 118 cells that are not syntax errors pass end to end.
