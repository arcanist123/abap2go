# DESCRIBE FIELD

The statement `DESCRIBE FIELD` (`abapdescribe_field`) with the additions `TYPE`, `LENGTH … IN BYTE MODE` or `IN
CHARACTER MODE` and `DECIMALS`: what it gives for a data object of each kind and length, a subfield or a literal, and
what happens to a result that does not fit its target. The rest of the statement is not part of milestone 1
([compiler_history.md](../compiler_history.md), "Milestone 1"): `COMPONENTS`, `OUTPUT-LENGTH`, `HELP-ID` and `EDIT
MASK`, the internal variant `INTO`, and data objects that are not elementary (structures, internal tables, references,
objects), with one exception of milestone 2: `LENGTH … IN CHARACTER MODE` of a flat character-like structure (see
"Flat character-like structures"). A field symbol or a formal parameter of a generic type is a data object whose type is known only when the
statement runs: its results are those of the generic path below.

Where the keyword documentation states a result, abap2go implements that result. It states the type IDs, the lengths
in bytes and in characters, and the decimals; the cases it does not state (subfields, literals, what a result does to a
target that is too small) follow from its rules for the neighbouring cases and from the conversion table.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`describe_field.tsv`](../../runtime/go/abap/testdata/describe_field.tsv) | 778 | the three additions on every kind and many lengths (`c` and `n` up to 262143, `x` up to 524287, `p` of every length and the decimals at the borders), the length in characters, one addition at a time, values that make no difference, every subfield form on every flat kind with literals and variables as offset and length, the whole-field forms of the numeric kinds, the forms that are syntax errors, and literals and system fields |
| [`describe_targets.tsv`](../../runtime/go/abap/testdata/describe_targets.tsv) | 547 | each result stored into targets of 19 types with a start value, the results that end the program, the forms that are syntax errors, and a data object that is its own target |

Both run on the generic path (`runtime/go/abap/describe_test.go`) and end to end (`test/cells/`). The cells of literals
and system fields run end to end only: their type is the compiler's.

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

The kinds outside the milestone have their own IDs (`k` for an enumerated type, `l` and `r` for references, `u`, `v`
and `h` for structures and tables). The data object is described by what it is: a data object declared `TYPE zbyte`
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
- The other additions on a structure, `TYPE` (`u` for a flat structure, `v` for a deep one), `LENGTH … IN BYTE MODE`
  (alignment gaps included), `DECIMALS` and `COMPONENTS`, come with `DESCRIBE FIELD` of structures, tables and
  references ([compiler_roadmap.md](../compiler_roadmap.md), milestone 2, step 10).

The cells are in [`structure_operand.tsv`](../../runtime/go/abap/testdata/structure_operand.tsv), with the other
cells of flat character-like structures as operands: a structure, a nested one, a structured component of a
character-like and of a not character-like structure, a structure of a `d` and a `t`, and targets of type `i`, `n`,
`c` and `string`. They run on the generic path (`runtime/go/abap/structure_operand_test.go`, the structure taken as
its `c` field) and end to end.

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
`LENGTH`, then `TYPE`, then `DECIMALS`. It shows where one data object is the target of two additions: after
`DESCRIBE FIELD p DECIMALS r LENGTH r IN BYTE MODE` for a `p LENGTH 6 DECIMALS 3`, `r` is expected to hold 3, and
after `DESCRIBE FIELD p TYPE c LENGTH c IN BYTE MODE` `c` is expected to hold `P`. A subfield with a variable offset or
length, of the data object or of a target, is checked before any result is stored.

## sy-subrc

`DESCRIBE FIELD` leaves `sy-subrc` as it is.

## The generic path

`runtime/go/abap/describe.go`: `TypeID`, `FieldLength` and `FieldDecimals` give the results for a type known at run
time, `StatementStore` stores one into a target as above. With static types the compiler computes each result when
it builds the program and the statement is a constant move.

## Inline declarations

`DESCRIBE FIELD a TYPE DATA(t)`, `LENGTH DATA(l) IN BYTE MODE` and `DECIMALS DATA(d)` declare a `c` of length 1 for
`TYPE` and an `i` for the others. They are not part of the cells: `test/describe.test.ts` runs them.

## Compiler status

Compiled (step 10 of the milestone): `DESCRIBE FIELD` with `TYPE`, `LENGTH … IN BYTE MODE` or `IN CHARACTER MODE` and
`DECIMALS`, of a literal, a constant, a variable, a component, a system field of the table above or a subfield, into
variables, components, subfields and inline declarations, and `LENGTH … IN CHARACTER MODE` alone of a flat
character-like structure (2026-12-11), which the lowering wraps as a source of kind `structure_text`, a `c` of its
length, so its length is fixed when the program is built; `TYPE`, `DECIMALS` and `IN BYTE MODE` of a structure are
refused until step 10. `sy-tabix`, `sy-datum`, `sy-uzeit`, `sy-langu` and
`sy-mandt` are described by their type only: they are not compiled as operands anywhere else, and `DESCRIBE FIELD`
never reads their values. Each result is that of the type of the data object (`abap.TypeID`,
`abap.FieldLength`, `abap.FieldDecimals`), with a static type fixed when the program is built; a subfield with a
variable offset or length is described as it turns out when the statement runs. Each result is stored as
"Targets" says (`abap.DescribeMove`), in the order of "Order".

End to end, 766 of the 778 cells of `describe_field.tsv` pass and 534 of the 547 of `describe_targets.tsv`. The
other 25 are syntax errors that abaplint does not report (arcanist123/abaplint#106): an offset or length on a `string`
or an `xstring`, and a target of `TYPE` that is not character-like or of `LENGTH` or `DECIMALS` of type `utclong`.
They are invalid ABAP, whose result is undefined ([aot_for_abap.md](../aot_for_abap.md), "Valid input is assumed"), so
they are not run end to end.
