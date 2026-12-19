# Storage: how each kind of data object is held

Part of the rule-table specification: for each of the 16 elementary kinds the Go representation, its size, the
lengths and values it can have, the initial value and the invariants every operation keeps ([compiler_history.md](../compiler_history.md),
milestone 1, "The memory layout"); and the same for structures, the three kinds of internal table with their primary
and secondary keys, field symbols and data references ([compiler_roadmap.md](../compiler_roadmap.md), milestone 2,
"The memory layout"). Why values are native values and text is UTF-16 is decided in
[aot_for_abap.md](../aot_for_abap.md), "Storage".

**Status.** The elementary kinds (2026-11-28): implemented, the special values included.
[`runtime/go/abap/types.go`](../../runtime/go/abap/types.go) holds the types and initial values,
[`invariants.go`](../../runtime/go/abap/invariants.go) the check (see *The check*). Structures, tables, field symbols
and data references (specified 2026-12-09, implemented 2026-12-10 with step 2.3 of milestone 2): the generic path in
[`structure.go`](../../runtime/go/abap/structure.go), [`table.go`](../../runtime/go/abap/table.go) and
[`reference.go`](../../runtime/go/abap/reference.go), every invariant below checked; compiled code in
[`typed.go`](../../runtime/go/abap/typed.go), see *The compiled form*. The statements on them are the steps after
it: what of a table a statement does not touch yet (secondary keys, hashed tables, `LOOP` positions) is kept in step by
the runtime's primitives and checked, not yet used.

**Two forms, one model** (decided 2026-12-09, [aot_for_abap.md](../aot_for_abap.md), "Typed structures in compiled
code"). The sections below describe the representation of the runtime's generic path (`abap.Struct`, `abap.Table`,
`abap.DataRef`), which the Go runners of the rule tables use. Compiled code holds the same model typed: a structure
as a Go struct generated for its type, a table as an `abap.TableOf` of those, field symbols and references as typed
Go pointers (*The compiled form*). The rules (what stays where, what a row is, when an index is stale) hold for both.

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

## Storage that stays

Milestone 2 brings field symbols and data references, which point at a data object, a component of one or a row of a
table (below, *Field symbols and data references*). So that what they point at stays the same, the storage of a
data object is **never replaced while it lives; it is written into**:

- An elementary value is immutable and lives in a place of its own: a Go variable, the element of a `Struct`, or the
  cell of a table row (below). An operation writes a new value into that place.
- A structure is a `Struct`, a slice whose array is the structure's storage for as long as the data object lives. A
  move into a structure writes component by component into that array, a nested structure into its own array and a
  table component as a move into that table. Nothing assigns a new slice to a structure that exists.
- A table is a `*Table` for as long as the data object lives. A move into a table replaces its rows, not the
  pointer.

No two data objects share storage, as before: a move copies the source into the target, and so do reading a row into
a work area and putting a work area into a table. Only a field symbol or a data reference reaches the storage of
another data object.

A move into the existing storage is `abap.MoveStruct(dst, src)` and `abap.MoveTable(dst, src)`; `abap.CopyStruct`
and `abap.CopyTable` make new storage, for a new data object.

## Structures

A structured type (2026-12-05, the structures of [tables.md](tables.md)) is an `abap.Type` of kind `KindStruct`
whose `Struct` lists its components in order, each with its name, lower case, and its type; length and decimals are
0. A value is an `abap.Struct`, a Go slice with the value of each component at its position, in that component's
representation. Its initial value has every component initial.

**Nested and deep structures.** A component of a structured type holds a `Struct` of its own, a component of a table
type a `*Table`, a component of a reference type an `abap.DataRef`. The classes the conversion and comparison rules use
follow from the type, recursively through the nested structures:

- *flat*: no component of type `string`, `xstring`, a table type or a reference type, at any depth; otherwise *deep*
- *character-like flat*: flat, and every elementary component of type `c`, `n`, `d` or `t`

**Included components.** `INCLUDE TYPE | STRUCTURE`, with or without `RENAMING WITH SUFFIX`, adds the components of
the included structure as components of their own, at its place, with the suffix appended to their names; a dictionary
structure with an `.INCLUDE` is typed the same way. Their storage is that of any component. `AS name` adds a *group*,
and so does a dictionary include with a group name: `StructType.Groups` lists each with its name, the position of its
first component, the number of its components and the suffix their names end with.
A group has no storage: `s-name` is a view of the components it spans, a structure of the included type, whose
components have the names without the suffix (`abap.GroupType`), so `s-name-k` is the component `k` with the suffix.
Reading it copies them, writing it writes them, and a field symbol or a reference to it points at the span (below).
`MOVE-CORRESPONDING` does not see the name of a group, only the components it spans, by their names with the suffix
(keyword documentation, `abapinclude_type`). Groups do not
count for the components, for compatibility or for the fragment view. An include without `AS name` is listed in
`StructType.Includes`, a group without a name: it counts for nothing but the length in bytes, where an include, with a
name or without, is laid out as a nested structure (below).

**Compatibility.** A move is allowed between compatible types, the same component types in the same order
(`abap.Compatible`; the names and the groups do not count). Moves between flat structures by their fragment views, and
between a flat structure and an elementary field, are rules of [conversion.md](conversion.md) (step 3 of milestone 2):
the fragment view is worked out from the types, so the values stay as above, with no byte layout
([aot_for_abap.md](../aot_for_abap.md), "Fragment views without a layout"). Every valid move is compiled, also
between structures whose components end at other places within a fragment (2026-12-10).

**Bytes in ABAP.** A structure has a length in bytes, with the alignment gaps of its components, only as far as
`DESCRIBE FIELD … LENGTH` and the fragment views need it. Both are worked out from the type: no value is held in it.
The alignment of each kind and the layout of nested structures and includes are those of `DESCRIBE FIELD`
([describe.md](describe.md), "Structures, tables and references"; `abap.StructLength`).

## Internal tables

### The table type

A table type is an `abap.Type` of kind `KindTable` whose `Table` (`abap.TableType`) gives:

- the **table kind**: standard, sorted or hashed
- the **row type**: any type of a data object, elementary, structured or a table type
- the **primary key**: an `abap.Key`
- the **secondary keys**: up to 15 `abap.Key`, in the order of their declaration
- the **initial size** of `INITIAL SIZE`, 0 without it. It has no effect on the rows; `DESCRIBE TABLE … OCCURS`
  gives it.

Length and decimals are 0. A key (`abap.Key`) is:

- its **name**: `primary_key` for the primary key, else the name of the secondary key, lower case, and its alias name,
  if any
- its **access**: sorted or hashed; none for the primary key of a standard table, which is never optimised
- whether it is **unique**
- its **components**, in the order of the key definition, each a path of component positions from the row: `s-a-b`
  as the positions of `a` in the row and of `b` in `a`. `table_line` is the one component with the empty path. The
  **empty key** has no component.

The rules every table type keeps (*The check*):
- The primary key of a standard table has no access and is not unique; it may be empty. That of a sorted table is
  sorted, that of a hashed table hashed and unique; neither is empty.
- A secondary key is sorted or hashed, a hashed one unique; it is not empty; its name and its alias are none of
  the other keys' names and aliases and not `primary_key`.
- A key component is not of a table type, nor a structure with a table component; no component is in a key twice.

**The default key** is resolved to its components when the type is built: the dump resolves it, and so does the
lowering for `DATA … TYPE STANDARD TABLE OF …` without a key addition, which has the standard key (milestone2_plan.md,
"What the dump lacks"). Per the keyword documentation (`abenitab_standard_key`):
- a structured row: every elementary component of type `c`, `n`, `d`, `t`, `string`, `x` or `xstring`, at any depth
  of the nested structures, in their order; none of them gives the empty key
- an elementary row or a row of a reference type: `table_line`
- a row of a table type: the empty key

An empty default key of a sorted or hashed table is no type a data object can have. A type keeps no mark that its key
was the default key: two types whose keys have the same components are the same.

**Compatibility.** Two table types are compatible when they are of the same kind, with compatible row types and keys
of the same access, uniqueness and components, the secondary keys included in their order. Whether the key names
count is a rule of the moves of tables ([conversion.md](conversion.md), step 4); the storage does not depend on it.

**Ranges tables** (`TYPE RANGE OF`) are standard tables of a row `sign` (`c LENGTH 1`), `option` (`c LENGTH 2`),
`low` and `high` (the type given), with the standard key: nothing of their own.

### The value

A value is an `*abap.Table`:

| Field | What it holds |
|---|---|
| rows | `[]*abap.Row`, the rows in the order of the primary index (standard and sorted tables) or of the table (hashed tables), below |
| hash | for a hashed table, a Go map from the *encoded key* (below) of each row to its row |
| secondary | one index per secondary key of the type, in their order (below) |
| next | the insertion number the next inserted row gets |
| loops | the `LOOP`s running over the table, each with the position of its current row |

and a row (`abap.Row`) is:

| Field | What it holds |
|---|---|
| value | the row, in the representation of the row type |
| number | its insertion number: the rows in the order they came into the table |
| table | the table it is a row of; nil once the row is deleted |

The initial value is a `Table` with no row and every index empty.

**The order of the rows.** A standard table holds its rows in the order of its index, which the statements give
them. A sorted table holds them in the order of its primary key, ascending, component by component; rows with an
equal key under a non-unique key are in the order the statements give them ([tables.md](tables.md), `INSERT`;
`abenitab_key_secondary_duplicates`). A hashed table holds them in the order they were inserted, or in the order of
its last `SORT`; a row inserted later goes to the end, also after a `DELETE` of a row of the same key and after a
`SORT`; `MODIFY` and `COLLECT` into an existing row leave the row in its place; a move into a hashed table, and from
one into an index table, keeps the order of the source ([milestone2_plan.md](../milestone2_plan.md), "What the runtime
lacks"). This order is the one a `LOOP` without `USING KEY` runs through, so a hashed table keeps a list and not only
a map.

**Rows stay where they are.** A row is one `Row` for as long as it is in the table, so that a field symbol or a
reference to it stays on it:
- `MODIFY`, `COLLECT`, a write through a field symbol or a reference, and every statement that changes a row write
  into its value (*Storage that stays*), never put a new `Row` in its place.
- `SORT`, `INSERT … INDEX` and `DELETE` of other rows move `Row` pointers in the list; the rows themselves stay.
- `DELETE` takes the row out of the list and every index and sets its table to nil. So do `CLEAR`, `FREE` and a move
  into the table for every row the table held.

**Comparing keys.** The keys of two rows, or of a row and the values of a search, compare component by component in
the order of the key definition, each component as two operands of its type compare
([comparison.md](comparison.md)): a `c` by its code units, all of them, `n`, `d` and `t` the same way, a `string`
and an `xstring` by their units with the shorter first where one is a prefix of the other, `x` by its bytes, the
numeric kinds by their values. `table_line` compares the whole row, a structure component by component.

**The encoded key** of a hash index is the key's components in the order of the key definition, each encoded so that
two values of the type have the same encoding exactly when they compare as equal. For every kind but `f`,
`decfloat16` and `decfloat34` that is the Go value as it is held, a `string` and an `xstring` with their length in
front. For `f` and the decimal floating point types (+0 and -0, the scale of 1.0 and 1.00, NaN) it is open whether
a hash key compares by value or by representation; step 4 settles it by cells before a hash key of those kinds is
compiled.

**Secondary indexes.** Per secondary key the table keeps an index of all its rows:
- a sorted key: the rows in the order of the key, `[]*abap.Row`, found by binary search; of rows with an equal key the
  last inserted first, by the row's insertion number, which a block gives its rows in the order of the source
  ([secondary_keys.md](secondary_keys.md), "The order of a key").
- a hashed key: a Go map from the encoded key to the row, and the rows in the order they were inserted into the
  table; `SORT` does not change this order.

An index is **up to date** or **stale**, per the keyword documentation (`abenitab_key_secondary_update`):
- A unique key is updated by every insert and delete as part of the statement (direct update), so a duplicate is found
  then.
- A non-unique key is marked stale by inserts and deletes, and by writes into its key components through `MODIFY`, a
  field symbol or a reference; it is brought up to date when the key is next used explicitly (`USING KEY`, `WITH
  [TABLE] KEY name`, `KEY name`) (lazy update).
- A unique key whose components were written through a field symbol or a reference is marked stale and brought up to
  date at the next access to the table, where a duplicate raises the runtime error (delayed update). `MODIFY` updates
  it directly.

Which access brings a delayed index up to date, and so where a duplicate shows, is in
[secondary_keys.md](secondary_keys.md), "When an index is brought up to date".

**The `LOOP`s over a table.** A table knows the loops running over it, each with the position of its current row in
the order it runs through, that of its key, so that an insert or a delete before the current row moves the position as
`abenitab_loop_change` says ([table_statements.md](table_statements.md), "LOOP AT"), and so that replacing the whole
table inside a loop that holds its current row (`ASSIGNING`, `REFERENCE INTO`) or runs by a secondary key can raise
`TABLE_FREE_IN_LOOP`; another `LOOP … INTO` goes on from its position. A loop registers when it starts and is removed when it ends, also by `EXIT`,
`RETURN` or an exception.

**Costs.** Every row is a heap allocation of its own (the `Row`), on top of what its value needs. `DELETE` of one row
moves the pointers behind it in the list and in every sorted index, as `DELETE INDEX` does today for a standard table;
in a hashed table it also finds the row's position in the list. Should a program show these costs, the list can become
a structure with cheaper deletes without changing any value.

The key's alias (`primary_key ALIAS name`) is part of the type, but the dump does not carry it yet
([dump_format.md](../dump_format.md), "types.tsv"); it comes with the first statement that names a key.

## Field symbols and data references

**Types.** A data reference type is an `abap.Type` of kind `KindRef` whose `Ref` is the referenced type, a complete
type of the above (milestone 2 has no generic types); length and decimals are 0. A field symbol is no type: it is a
variable of the compiled code with the static type of its declaration, which the dump gives with the field symbol.

**Values.** A data reference and a field symbol hold the same value, an `abap.DataRef`:

| Field | What it holds |
|---|---|
| place | a pointer to the place of the data object pointed at (`*any`); nil for the initial reference and an unassigned field symbol |
| row | the table row the place lies in, the row itself or a component of it; nil outside a table |
| path | the component positions from the row to the place, empty for the row itself |
| span | for a group (`INCLUDE … AS name`), the first component and the number of components it spans in the structure at the place; else none |
| constant | the place is a constant, which a write through the reference must not change |

The initial value is the `DataRef` with no place. A field symbol is unassigned exactly when it holds that value.

**Places.** What a field symbol or a reference can point at has a place of type `any`:
- an element of a `Struct`, for a component, at any depth
- the value of a `Row`, for a row of a table, and the elements of its `Struct` for its components
- a variable of the program: a variable whose place is taken anywhere in the program (`ASSIGN`, `REF #( )`, `DATA( )`
  of a reference to it) is held as a Go variable of type `any`; the compiler finds them from the source, as every
  field symbol and reference names its target statically in milestone 2. Every other variable stays a variable of its
  native Go type, so a program pays for this only where it uses it.

A place holding a structure or a table holds its `Struct` or its `*Table`, which stay its storage (*Storage that
stays*): a write through the reference writes into them. A place holding an elementary value gets the new value.

**What they point at.**
- A field symbol is assigned and a reference is bound when the place is not nil and the row, if any, is still in its
  table. `IS ASSIGNED` and `IS BOUND` test this.
- A reference with a place is not initial, also when its row was deleted: `IS NOT INITIAL` tests the place only
  (`abenlogexp_bound`).
- A move of a reference, and `ASSIGN <fs1> TO <fs2>`, copy the `DataRef`: both point at the same place.
- After a `DELETE` of the row, or `CLEAR`, `FREE` or a move into its table, the row's table is nil: the field symbol
  is unassigned and the reference not bound (`abapdelete_itab`). After `SORT`, `INSERT` and `DELETE` of other rows,
  and `MODIFY` of the row, they point at the same row with its current value.
- The variables of `START-OF-SELECTION` live as long as the program, so in milestone 2 only rows stop existing. Stack
  references to the variables of procedures come with the milestone that compiles procedures.

**Writes through a reference.** A write into a place in a row goes through the row and the path, so that the table
keeps its invariants:
- into a component of the primary key of a sorted or hashed table: refused, as the key is read-only
  (`abenitab_key_primary`); also for `table_line` of such a table
- into a component of a secondary key: the index is marked stale, a unique one for the delayed update; refused while a
  `LOOP` by that key runs over the table ([secondary_keys.md](secondary_keys.md), "LOOP AT")
- into a constant: refused

A refused write through a field symbol or a reference ends the program with `MOVE_TO_LIT_NOTALLOWED_NODATA`
([references.md](references.md)).

On the generic path the variables whose place is taken are held as `any`; compiled code needs no such variables, as
its references are typed pointers (*The compiled form*).

## The compiled form

Compiled code holds the model of the sections above typed, without boxing a component in an interface
([`typed.go`](../../runtime/go/abap/typed.go), 2026-12-10):

- **A structure** of structured type n is a value of the Go struct `sn`, one field `F_name` per component in its Go
  representation, a table component as the pointer to its table. A Go variable or field keeps its address for as long
  as it lives, so the storage stays as *Storage that stays* asks: a move into a structure is `moveSn(&dst, src)`, which
  assigns the elementary components and moves each table component into the target's table (`abap.MoveTableOf`), and
  `CLEAR` is `clearSn(&v)`, which keeps the tables and clears them. `copySn` makes new storage, for a new data object.
  A nested structure of type m is a field of type `sm` in place (2026-12-10), so `a-s-k` is `v_a.F_s.F_k`; where it
  holds a table at some depth, `initSn`, `copySn`, `moveSn` and `clearSn` call those of `sm` for it, as for a table
  component, and otherwise it is assigned as a value. A row may hold tables (2026-12-12): a table of tables, or of
  structures with table components; the table copies every row that comes into it with the copy of the row type
  (`copyTn` or `copySn`, given to `abap.NewTableOf` and its siblings), so that it owns its tables, and a row read
  into a work area is moved into it (`abap.MoveTableOf`, `moveSn`), which keeps the work area's tables. A group is no field (2026-12-11): `a-g-k` is the field of
  the component it views, `a-g` read is the value `sm{…}` of the included type m built from the fields it spans, and a
  move into it, `CLEAR`, `FREE` and `MOVE-CORRESPONDING` write that value back into them, field by field. Other
  statements do not take a group as a target yet, nor a subfield of one. The type value `structn` of a structured
  type lists its groups and its includes, those of its groups and includes at any depth with them (2026-12-18),
  so that the runtime lays them out as the compiler does (`abap.StructLength`); the suffix of a group is not carried.
- **A table** of table type n is a `*tn` of one of three forms, chosen per table type at build time (decided
  2026-12-11, below; the third 2026-12-18): `abap.TableOf` of the Go type of its row, its rows as Go values next to
  each other, `abap.SlotTableOf`, its rows in slots that never move, or `abap.PagedTableOf`, its rows next to each
  other in pages (*Rows in pages*). All have the same methods, and compiled code calls only them, never reaching the
  rows itself. A move into a table is `abap.MoveTableOf(dst, src)` and `CLEAR` is `Clear()`, both
  keeping the table, so a reference to the table stays on it; a move between compatible table types of two forms
  copies the rows.
- **Why two forms** (decided 2026-12-11; it replaces "row cells only where a row is pointed at" of 2026-12-10). The
  rows of a table stay where they are (*Rows stay where they are*): a field symbol or a reference to a row is expected
  to follow it through inserts, deletes, `SORT` and `MODIFY`, and to be unassigned once the row is deleted, the table
  cleared or moved into. A Go pointer into rows next to each other cannot be kept: an insert or a delete before the row
  shifts it, `SORT` permutes it, and an `append` beyond the capacity copies every row into a new array, after which the
  old pointer reads and writes a stale copy, silently. The rule of 2026-12-10 gave row cells (an object per row) to the
  table types whose rows a field symbol or a reference points at; but `LOOP AT … ASSIGNING` is the usual way ABAP loops
  over a table, so almost every table type would have had them, at the cost measured for them (about 30% on the
  compiler, twice the collector's time at a million rows). open-steamgate's Go backend takes that road: every table of a
  row type that an `ASSIGNING` or a `REFERENCE INTO` names holds its rows as `[]*T`. The measurements
  ([compiler_performance.md](../compiler_performance.md), "The forms of a compiled table") show each form ahead where
  the other is behind: rows next to each other on small tables that nothing points into (the compiler's own tables,
  15–20% faster than slots) and for reading at random; slots on everything that moves rows or keeps a reference, by two
  to three orders of magnitude at a million rows, and on building a large table (five times faster, a sixth of the
  memory allocated). So the question is narrower than whether anything points at the rows: **whether a pointer into
  the rows may still be used after the rows were inserted, deleted, sorted, cleared or moved into.**
- **The rule.** A table type gets slots when
  - a field symbol or a data reference into its rows may be used after such a change of a table of the type: a field
    symbol of `LOOP AT … ASSIGNING` whose loop changes the table or calls what may, or that is used after the loop
    while the table may have changed; a `REFERENCE INTO`, `REF #( )`, `ASSIGN` or `READ TABLE … ASSIGNING` whose
    target outlives such a change, the target stored in a table, an attribute or a returning parameter counting as
    living for the whole program;
  - it is a hashed table: its index points at slots, which no change moves;
  - it has secondary keys, whose indexes point at slots too (2026-12-15);
  - rows are deleted one by one inside a `LOOP` over a table of the type, which moves the rows behind each one again
    and again.
  Otherwise it keeps its rows next to each other, and a field symbol into them is a plain Go pointer. The analysis
  works on table types, not variables: the types that moves, parameters passed by reference and field symbols or
  references to whole tables connect have one form, so a parameter never takes both; a change through a reference, a
  field symbol or a parameter counts for every table of its type; a call counts as a change where the method, or
  anything it calls, may change a table of the type. Where the analysis cannot tell, the type gets slots: that costs
  speed, while the other mistake writes into a stale copy. In the cells, a table of rows next to each other counts its
  changes, and each pointer into it checks that the count did not move while it was used, so a wrong proof fails a
  cell (2026-12-14: `TableOf` counts every change that inserts, deletes, sorts, clears or takes rows, not a change of
  a row in place; under `RunCell` a pointer from `refAt` or `refOf` carries the count, and a use after it moved is a Go
  panic of abap2go, in the report of the cell's data objects a broken invariant). The rows deleted in a loop are a
  rule of speed, to be tuned by measurement as programs show it. As compiled (2026-12-13): a `DELETE` of one row (`INDEX`, `TABLE … FROM`, `WITH TABLE KEY`) in the body of a `LOOP AT` of the
  same procedure, at any depth, over a table of a compatible type; `DELETE … WHERE`, of an interval and `ADJACENT
  DUPLICATES` remove their rows in one pass and do not count, nor does a delete in a method the loop calls. Field
  symbols as compiled (2026-12-13): a table type that a `LOOP AT … ASSIGNING` or `READ TABLE … ASSIGNING` points into
  gets slots where the root changes a table of a compatible type anywhere (any statement on a table but `READ TABLE`,
  `LOOP AT`, `MODIFY` and `DESCRIBE TABLE`, also through a field symbol), writes a structure holding a table as a
  whole, or calls a method; it does not yet look at where the change stands relative to the field symbol. The loop
  on its own (2026-12-19): a field symbol of `LOOP AT … ASSIGNING` used nowhere but in the body of its loop needs no
  slots where the loop, its operands and its body at any depth, changes no table of a compatible type, writes no
  structure holding a table as a whole, calls no method, raises no exception and takes no pointer from the field
  symbol (`ASSIGN`, `GET REFERENCE` or `REF #( )` of it or a part of it), whatever the root does to such tables
  elsewhere. A use anywhere else, before the loop or after it, and a loop inside the body that assigns the same field
  symbol count as uses outside. A loop over groups or over the members of a group keeps the rule above. By position
  (2026-12-19): a field symbol or a data reference variable of the procedure that `READ TABLE … ASSIGNING | REFERENCE
  INTO` or `ASSIGN itab[ … ]` points into the rows needs slots only where a change of a table of a compatible type (as
  above, or a call, `RAISE` or a write of a structure holding a table) may follow the statement and a use of the field
  symbol or variable may follow the change. The procedure is read as a sequence of statements: a statement may be
  followed by every statement behind it and, inside a loop (`LOOP AT`, `DO`, `WHILE`, a `TRY` with `RETRY`), by every
  statement of the outermost loop around it; a use in the statement of the change counts as following it. The target
  of such a statement is no use, and no statement points the field symbol elsewhere for the analysis, as one that finds
  no row leaves it as it was. The rule above stays where the target is a parameter, an attribute, a component or a
  field symbol or variable used in another procedure, where `ASSIGN`, `GET REFERENCE` or `REF #( )` takes a pointer
  from it, from a part of it or from what a reference points at, and where a data reference variable is used otherwise
  than declared, written, dereferenced, compared or asked whether it is bound or initial. A write through such a
  pointer is checked against the keys either way.
- **Rows in pages** (`abap.PagedTableOf`, 2026-12-18). A sorted table type without slots gets rows in pages where
  the root, or a method it calls, inserts single rows by the key into a table of a compatible type: `INSERT … INTO
  TABLE`, a row of `VALUE` (`FOR` included) or `COLLECT`. In one slice each such insert moves every row behind it, so
  a table filled out of the order of its key takes time quadratic in its rows. In pages the rows lie next to each
  other in slices of up to 8 KB (16 to 1024 rows): an insert moves the rows of its page only, a full page splits into
  two halves, and a row inserted behind the last one opens a new page, so a table filled in the order of its key has
  full pages. The first line of each page is kept beside it and worked out again, from the first page that changed,
  only where a row is read by its position; reading by the key searches the last rows of the pages, then one page; a
  loop reads on in the page of the row it read last. Rows still move, as in one slice: a pointer into them is a plain
  Go pointer under the same proof, and a type whose pointers would outlive a change gets slots instead, which come
  first. `INSERT LINES OF` and the other blocks into a sorted table of rows next to each other, in one slice or in
  pages, are merged with its rows in one pass where they hold more than 16 rows and no `LOOP` runs over the table.
  The timings are in [compiler_performance.md](../compiler_performance.md), "Sorted tables that grow out of order".
- **Slots** (`abap.SlotTableOf`). The rows lie in blocks of 8, 16, … 512 and then 1024 rows each, which never move,
  with a generation per slot that a delete raises. A deleted slot goes to a free list for the next row; the blocks are
  never compacted, as no reference into them can be ruled out. `CLEAR` keeps the blocks for the next rows, `FREE` drops
  them; both raise the generation of every slot first. A field symbol or a data reference into a row is a Go pointer
  to the row with its slot's generation and the value of it when the pointer was taken: unchanged, the row is the
  same; changed, the row was deleted. The order of the rows:
  - *the identity*, while nothing deleted a row, inserted one in the middle or sorted: row i is slot i, and the table
    has no order of its own;
  - *a paged order* of a standard or sorted table after its first such change: the slot numbers in pages of up to
    2048 (a full page splits into two of 1024, an empty one goes), the first row index of each page beside them and a
    directory per 1024 rows for reading by index. A delete or an insert moves at most one page and then the starts of
    the pages behind it (under a microsecond at a million rows); the first change builds the pages (2.3 ms at a million
    rows, once);
  - *the order of insertion with gaps* of a hashed table, which nothing reads by index: each slot knows its place in
    the order, a delete leaves a gap that a `LOOP` skips, and the order is compacted once half of it is gaps, or
    before a row is read by its position, which counts rows, not places. `SORT` of a hashed table makes the order
    again.
  A hash index and a sorted secondary index point at slot numbers, which no insert, delete or `SORT` changes.
- **`LOOP AT`** (2026-12-12) is an `abap.TabLoop`: the position of its current row, which every insert and delete
  of a row moves as on the generic path ([table_statements.md](table_statements.md), "LOOP AT"). A table links the
  loops over it, innermost first, through the loops themselves, and the session keeps them in the order they started;
  a loop holds no pointer to its table, so a table that compiled code only loops over stays where Go's escape analysis
  put it. `ENDLOOP` and `EXIT` end a loop through its table, and so does a `RETURN`, for every loop it leaves; an
  exception that a `TRY` outside a loop catches ends it there, and its table skips it from then on. The session takes
  a loop ended through its table again for the next one, so that a loop allocates nothing.
- **`SORT`**, in both forms, copies the key of each row out with its position, sorts these pairs with Go's
  unstable sort, the position breaking ties, which makes the result stable, and then puts the rows in that order: a
  table of slots takes it as its order, rows next to each other move once each along the permutation. A comparison
  reads the pairs, next to each other, instead of two rows somewhere in the table (0.35 s for a million rows with a
  string key, against 1.4 s comparing the rows themselves).
- **Keys.** The order of a sorted primary key is the generated function `keyTn(a, b *row) int`, its components one
  after the other, a `table_line` key of a structure as its components. A hashed primary key (2026-12-12) is the
  generated `hashTn(r *row) K`, the Go value of its components, a Go struct `hTn` where it has more than one: equal
  exactly where the keys are, a decfloat by its value (`abap.DecfloatKey`), so `abap.NewHashedOf` keeps it in a Go
  map over slot numbers; a hashed key of type `f` stays refused until the cells settle it. Each table type has its
  constructor `newTn()`, the table empty with its key and the copy of its rows, and `copyTn`. `COLLECT` into a
  standard table with a key (2026-12-12) passes the Go value of the key the same way, as a function literal, and the
  table keeps a *COLLECT index* from it: a Go map from each key to the line of its first row, the counterpart of the
  temporary hash administration that the keyword documentation describes for a standard table filled by `COLLECT`
  only (`abapcollect`). `COLLECT` keeps it up to date; every other change of the rows drops it, and so does every way
  to a row that a write could go through (`Ref`, later a field symbol), since the index cannot see such a write. After
  a drop the next `COLLECT` searches the rows from the first, and the one after it builds the index again, so a table
  changed between every two `COLLECT`s costs no more than that search. The index finds the row the search finds, so it
  changes only the time `COLLECT` takes; `abap.CheckTyped` checks it against the rows.
- **Secondary keys** (2026-12-15). The constructor of a table type with secondary keys gives the table an index per
  key, `AddSortedKey` with a generated order or `AddHashedKey` with a generated Go value, as for the primary key: a
  paged order of slot numbers, or a hash index with the order of insertion. An index of a non-unique key is built when
  the table is first read by it, and only the rows changed since then are put in place again at the next read; a unique
  one is kept in step by every insert, as its duplicates are found there. `t.By(n)` is the table by its n-th key, with
  the same methods as the table itself, so one search, loop or delete serves every key. `MODIFY` goes through
  `abap.ChangeRow` with the numbers of the keys it can change, and a write through a field symbol or a reference tells
  the table which component it wrote (`Written`, emitted only in programs with such tables): a key with that component
  is brought up to date at the next access to the table, where a duplicate of a unique key ends the program.
  `abap.CheckTyped` checks every index against the rows.
- **Field symbols and data references** are `abap.RefOf[T]`: `P`, a typed pointer to the place (a Go variable or
  a field of a struct), `Row`, which tells whether the row the place lies in is still in its table, nil outside a
  table, and `Lock`, what a write must not change: all of a literal or a constant, which the field symbol points at a
  copy of, or the key components of a sorted or hashed table (2026-12-13). Into a table of slots it gains the
  generation, as above. `Bound` and `IsInitial` follow *What they point at*. A field symbol `<fs>` is the Go variable
  `fs_fs_`; it is read as `*fs_fs_.R()`, which ends the program where it is not assigned, and written as
  `*fs_fs_.W(path)`, which also checks the lock for the component written, so `<fs>-n = 1` is
  `(*fs_fs_.W("n")).F_n = 1`. A field symbol to a component of what another one points at keeps its row and the part
  of its lock that lies in the component (`abap.Into`). A data reference type `REF TO T` is the Go type `r<n> =
  abap.RefOf[T]`, one per type pointed to, so references to the same type are one Go type; `dref->*` is read as
  `*dref.D()`, which ends the program for the initial reference (`DATREF_NOT_ASSIGNED`) and for one whose row is
  deleted (`SYSTEM_DATA_ALREADY_FREE`), and written as `*dref.DW(path)`, with the lock as for `W`. `GET REFERENCE`,
  `REF #( )` and `REFERENCE INTO` take the pointer as `ASSIGN` and `ASSIGNING` do; `ASSIGN dref->*` is the dynamic
  form, which sets `sy-subrc` where `dref` points at nothing; `=` of references is `abap.SameRef`, the same place
  and the same type (2026-12-13).
  A reference to a group is a pointer to the structure with the span, and a reference to a constant is refused at
  build time where it is written through; both come with step 5, as do the writes into key components.

The cells of the end-to-end runner check the compiled values with `abap.CheckTyped` (no table reached twice, and the
invariants of the form of the table once it has some of its own) and then their generic form (`abap.Generic`) with `abap.CheckValue`.

## Open, settled by cells

These depend on what ABAP does and are settled by the cells of the step named, before what depends on them is
compiled:
- whether a hash key of type `f` compares by value or by representation, +0 and -0 in particular (step 4). A key of
  `decfloat16` or `decfloat34` compares by value (2026-12-11, [tables.md](tables.md), "Table kinds and keys"): 1.0 and
  1.00 are one key, and so are 0 and -0
- the byte length of structures with their alignment (step 10)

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
| structure | components, each with a name of its own and a type of a data object; groups within the components, each with a name of its own; a value per component, each checked by its type |
| table | a row type of a data object; keys by the rules of *The table type*; each row a `Row` of this table, none twice, its value checked by the row type; a sorted table's rows in the order of the key, no two equal keys for a unique key; a hashed table's map holding exactly its rows under their encoded keys; every secondary index that is up to date holding exactly the rows, in the order of its key or under its encoded keys, no two equal keys for a unique key; a stale index is not checked; insertion numbers below `next`, none twice; no loop position outside the table |
| reference | a referenced type of a data object; the initial reference, or a place holding a value of the referenced type, with a row whose table is nil (deleted) or holds it, and a path that leads from the row to the place; a group within its structure |

Across the data objects of a cell, the runners also check that no two of them share storage (`abap.CheckDisjoint`,
and `abap.CheckTyped` for compiled code): no `Struct` array, `*Table` or `Row` is reached from two data objects other
than through a reference or a field symbol.

The runners of the rule tables call it **after each cell**, for the operands of the cell and for the value it leaves,
the one a target is left with after an exception included: the Go test runners on the generic path, and the programs
of the end-to-end runner (`test/cells/`) for every data object of a cell. Generated code does not call it otherwise.
