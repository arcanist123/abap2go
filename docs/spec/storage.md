# Storage: how each elementary kind is held

Part of the rule-table specification ([compiler_roadmap.md](../compiler_roadmap.md), milestone 1, "The memory
layout"): for each of the 16 elementary kinds the Go representation, its size, the lengths and values it can have, the
initial value and the invariants every operation keeps; and the same for structures (below, "Structures"). Why values are native values and text is UTF-16 is decided in
[aot_for_abap.md](../aot_for_abap.md), "Storage".

**Status (2026-11-28): implemented**, the special values included. [`runtime/go/abap/types.go`](../../runtime/go/abap/types.go) holds the types and initial values,
[`invariants.go`](../../runtime/go/abap/invariants.go) the check (see *The check*).

## Types

A type is a kind with a length and decimals (`abap.Type`). A parameter a kind does not have is 0; `d` and `t` have
their fixed length.

| Kind | Length | Decimals | Bytes in ABAP |
|---|---|---|---|
| `c`, `n` | 1 to 262143 characters | - | 2 × length |
| `d` | 8 characters | - | 16 |
| `t` | 6 characters | - | 12 |
| `string` | - | - | 8 |
| `x` | 1 to 524287 bytes | - | length |
| `xstring` | - | - | 8 |
| `i` | - | - | 4 |
| `int8` | - | - | 8 |
| `b` | - | - | 1 |
| `s` | - | - | 2 |
| `p` | 1 to 16 bytes | 0 to 14 | length |
| `f` | - | - | 8 |
| `decfloat16` | - | - | 8 |
| `decfloat34` | - | - | 16 |
| `utclong` | - | - | 8 |

*Bytes in ABAP* is the length `DESCRIBE FIELD … LENGTH … IN BYTE MODE` is expected to give; for `string` and `xstring`
that is the reference, not the content. abap2go keeps no such layout, so a program sees these numbers only there.
Their test cases are those of `DESCRIBE FIELD` ([describe.md](describe.md), "LENGTH").

The decimals of a `p` do not depend on its length. More decimals than the 2 × length - 1 digits are expected to give
only a warning: the field holds as many digits as its length gives, so `p LENGTH 1 DECIMALS 2` takes -0.09 to 0.09.

## Values

| Kind | Go representation | Size in Go (bytes, 64-bit) | Values | Initial value |
|---|---|---|---|---|
| `c` | `string` | 16 + 2 × length | any `length` code units | blanks |
| `n` | `string` | 16 + 2 × length | any `length` code units | zeros |
| `d` | `string` | 16 + 16 | any 8 code units | `00000000` |
| `t` | `string` | 16 + 12 | any 6 code units | `000000` |
| `string` | `string` | 16 + 2 per code unit | any number of code units | empty |
| `x` | `string` | 16 + length | any `length` bytes | bytes 00 |
| `xstring` | `string` | 16 + content | any bytes | empty |
| `i` | `int32` | 4 | -2147483648 to 2147483647 | 0 |
| `int8` | `int64` | 8 | -9223372036854775808 to 9223372036854775807 | 0 |
| `b` | `uint8` | 1 | 0 to 255 | 0 |
| `s` | `int16` | 2 | -32768 to 32767 | 0 |
| `p` | `abap.Packed` | 24 | an unscaled integer of at most 2 × length - 1 digits | 0 |
| `f` | `float64` | 8 | every IEEE 754 binary64, with two NaN only | +0 |
| `decfloat16`, `decfloat34` | `abap.Decfloat` | 32 | see below | 0 with exponent 0 |
| `utclong` | `abap.Utclong` | 8 | the initial value and 0001-01-01 to 9999-12-31 | the initial value |

A Go `string` is a header of 16 bytes and the data it points to. Values are immutable: an operation gives a new value
and changes none of its operands, and a subfield assignment builds the whole new value of its field.

## Text: c, n, d, t, string

A value is a sequence of UTF-16 code units, big-endian, two bytes each ([`text.go`](../../runtime/go/abap/text.go)).

- A `c`, `n`, `d` or `t` field **always holds its full length**: a shorter value is filled up as the rule of the
  operation says (blanks or zeros, in front or behind).
- **The content is not restricted.** An `n` field is expected to hold characters other than digits, and a `d` or `t`
  field anything at all, since moves between these kinds copy characters unchecked ([conversion.md](conversion.md),
  "n" and "d and t"). No operation may take digits for granted.
- Lengths, offsets and order count code units. A surrogate without its partner is a valid content: a text can be cut
  between the two code units of a character.
- A `string` has an even number of bytes and no fixed length. No upper limit is checked; offsets and lengths beyond the
  range of `i` are specified in step 4 of the milestone.

## Bytes: x, xstring

A value is a sequence of bytes. An `x` field always holds its full length, filled with 00 bytes.

## Integers: i, int8, b, s

The Go type has the range of the kind, so a value cannot leave it. Arithmetic checks the range before it converts to
the type.

## p

`abap.Packed` is the **unscaled integer** as a sign and a magnitude of 128 bits: a `p LENGTH 8 DECIMALS 2` holding
1.50 holds 150. The decimals belong to the type.

- The magnitude is below 10^(2 × length - 1), at most 31 digits.
- **There is one zero:** no negative zero. So two values of one type are equal exactly when their Go values are.
- **Every value is a valid packed number.** The packed format can also hold a negative zero (digits of zero with the
  minus sign) and bytes that are no packed number. No operation of the milestone writes either into a `p`; only
  casting a byte field or overlaying bytes does, and those are outside the milestone (decided 2026-12-04). Cells with
  such a `p` are not run.

Interim results of a calculation, with up to 63 digits ([calculation.md](calculation.md)), are not values of a `p`.

## f

An IEEE 754 binary64, with a signed zero, subnormal numbers and infinities.

**NaN:** exactly two bit patterns, both quiet with an empty payload: `NaN` `7FF8000000000000` and `-NaN`
`FFF8000000000000`. Processors differ in the NaN an operation makes, so the runtime sets it itself and never stores
one as computed. Go's `math.NaN()` is neither of the two.

An infinity or a NaN is a value of the type; what the operations do with them is in
[special_values.md](special_values.md).

## Decimal floating point

`abap.Decfloat` is a sign, a coefficient of 128 bits and the exponent of its last digit: (-1)^neg × coef × 10^exp.

| | `decfloat16` | `decfloat34` |
|---|---|---|
| coefficient | below 10^16 | below 10^34 |
| exponent of the last digit | -398 to 369 | -6176 to 6111 |

- The **scale is part of the value**: 1.0 and 1.00 are different values that compare as equal.
- A **zero keeps its sign and its exponent** (`-0`, `0.00`, `0E+100`).
- Equal Go values are therefore the same representation; numeric equality is `abap.Compare`.

**Special values:** a further field `form` says what the value is: 0 a
finite number, 1 an infinity, 2 a NaN. `neg` is the sign of all three. For an infinity and a NaN, `coef` and `exp` are
0, so each of `+Infinity`, `-Infinity`, `NaN` and `-NaN` has one representation, the same in both formats. The field
fits into the padding of the struct, so its size stays 32 bytes. There are no other NaN: no payload, no signalling NaN.

## utclong

`abap.Utclong` is an `int64`: 0 is the initial value, any other value is 1 plus the number of ticks of 100 ns since
0001-01-01 00:00:00 on ABAP's calendar ([conversion.md](conversion.md), "d and t"). The largest is
9999-12-31 23:59:59.9999999.

## Structures

A structured type (2026-12-05, the structures of [tables.md](tables.md)) is an `abap.Type` of kind `KindStruct`
whose `Struct` lists its components in order, each with its name, lower case, and its type; length and decimals are
0. A value is an `abap.Struct`, a Go slice with the value of each component at its position, in that component's
representation. Its initial value has every component initial.

Unlike the elementary values, a `Struct` is changed in place: a move to a component writes its element. So no two
data objects share one: a move between structures copies the source (`abap.CopyStruct`), and a move is allowed only
between compatible types, the same component types in the same order (`abap.Compatible`; the names do not count).
There is no byte layout, as for the elementary kinds ([aot_for_abap.md](../aot_for_abap.md), "Storage"): what
depends on one, moves between structures of other types included, is not compiled.

## Internal tables

A table type (2026-12-05, the internal tables of [tables.md](tables.md)) is an `abap.Type` of kind `KindTable` whose
`Table` gives the row type, whether the table is sorted and, for a sorted table, its primary key: the positions of
the key components in the structured row, in the order of the key definition, and whether the key is unique. A
standard table has the empty key. Length and decimals are 0. A value is an `*abap.Table`, its rows in a Go slice in
the order the table holds them, each in the representation of the row type; the initial value has no row.

A `Table` is changed in place by the table statements (`runtime/go/abap/table.go`), so, as for a `Struct`, no two
data objects share one: a move copies it (`abap.CopyTable`), and so do reading a row into a work area and putting a
work area into the table. A table component of a structure is copied with the structure. Two table types are
compatible when they are of the same kind with the same key and compatible row types. A sorted table finds a key by
binary search over its rows; an `i` component compares by its value, a text component by its UTF-16 code units,
which the big-endian storage orders as Go orders strings.

## The check

`abap.CheckType` reports a type that no data object can have, `abap.CheckValue` a value that is not in the Go
representation of its type or breaks an invariant above:

| Kind | Checked |
|---|---|
| all | the length and decimals of the type; the Go type of the value |
| `c`, `n`, `d`, `t` | exactly `length` code units |
| `string` | an even number of bytes |
| `x` | exactly `length` bytes |
| `p` | the digits of the length; no negative zero |
| `f` | a NaN is one of the two |
| `decfloat16`, `decfloat34` | the coefficient and the exponent within the format |
| `utclong` | 0 to the largest value |
| structure | components, each with a name of its own and a type of a data object; a value per component, each checked by its type |
| table | a row type of a data object; a sorted table with a key of distinct components of type `i`, `string` or `c` of its structured row, a standard table with none; each row checked by the row type, a sorted table's rows in the order of the key, no two equal keys for a unique key |

The runners of the rule tables call it **after each cell**, for the operands of the cell and for the value it leaves,
the one a target is left with after an exception included: the Go test runners on the generic path, and the programs
of the end-to-end runner (`test/cells/`) for every data object of a cell. Generated code does not call it otherwise.
