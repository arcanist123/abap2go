# Field symbols and data references

Field symbols and data references to complete types: what they point at, the statements that set them, how they are
read and written through, and what becomes of them when the table they point into changes. Specified with step 5 of
milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)). How they are
held is in [storage.md](storage.md), "Field symbols and data references" and "The compiled form"; this file says what
they do.

Not here, as outside the milestone: generic field symbols and references (`TYPE any`, `REF TO data`, generic table
types), `CASTING`, `RANGE`, offsets and lengths in `ASSIGN`, the dynamic forms of `ASSIGN` (`(name)`, `COMPONENT`,
dynamic access), `NEW` and `CREATE DATA`, and object references. Table expressions after `ASSIGN` and in `REF #( )`
are in [table_expressions.md](table_expressions.md); `USING KEY` is in [secondary_keys.md](secondary_keys.md).

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`reference.tsv`](../../runtime/go/abap/testdata/reference.tsv) | 193 | `ASSIGN` of a variable, a component at any depth, a structure, a table, a literal, a constant and a field symbol; `FIELD-SYMBOLS` and `FIELD-SYMBOL( )`; `UNASSIGN`, `CLEAR` and `IS ASSIGNED`; an unassigned field symbol read and written; `LOOP AT … ASSIGNING` and `REFERENCE INTO`, `READ TABLE … ASSIGNING` (with `ELSE UNASSIGN`) and `REFERENCE INTO` on standard tables with an empty and the default key, sorted tables with a unique and a non-unique key and hashed tables, found and not found; writes through them into rows, into key components and whole rows of sorted and hashed tables; `GET REFERENCE`, `REF #( )`, `->*`, `->comp`, `ASSIGN dref->*`, moves and comparisons of references, `IS BOUND` and `IS INITIAL`; a table of references; what field symbols and references point at after `APPEND`, `INSERT`, `COLLECT`, `MODIFY`, `DELETE` of the row and of others, `DELETE … WHERE`, `DELETE ADJACENT DUPLICATES`, `SORT`, `CLEAR`, `FREE` and a move into the table, inside and after a `LOOP`; changes of the whole table inside a `LOOP … ASSIGNING`; inline declarations in `IF` and `DO` used after them; the syntax errors of the typing |
| [`reference_component.tsv`](../../runtime/go/abap/testdata/reference_component.tsv) | 55 | data references as components of structures, nested structures and table rows: moves, `->*` and `->comp` through a component, a reference to a structure that holds a reference; `=` and `<>` of structures and tables that hold references, `IS INITIAL`, `CLEAR`, `FREE` and `MOVE-CORRESPONDING`; `READ TABLE … WITH KEY`, `WITH TABLE KEY` of a hashed key, `LOOP AT … WHERE`, `MODIFY … TRANSPORTING … WHERE` and `DELETE ADJACENT DUPLICATES … COMPARING` by a reference component; the default key without it; references to a deleted row in all of these; the orders of references, refused |

The cells run on the generic path (`runtime/go/abap/reference_test.go`) and end to end (`test/cells/tables.ts`,
`reference`).

## Field symbols

A field symbol is declared with `FIELD-SYMBOLS <fs> TYPE type` (or `LIKE dobj`) or inline with `FIELD-SYMBOL(<fs>)`,
which takes the type of what is assigned (`abapfield-symbols`, `abenfield-symbol_inline`). It starts unassigned. An
inline declaration in an `IF` or `DO` block is the field symbol of the whole procedure from its declaration on, as an
inline `DATA( )` is: assigned in the block, it can be used behind it.

- **`ASSIGN dobj TO <fs>`**, the static form (`abapassign_mem_area_static_dobj`): `<fs>` points at `dobj`, a variable,
  a component at any depth, a structure, a table, a literal, a constant or what another field symbol points at.
  `sy-subrc` is not set. A field symbol as `dobj` must be assigned: an unassigned one ends the program with
  `GETWA_NOT_ASSIGNED`, as any use of it as an operand does.
- **The typing** of `<fs>` must fit `dobj` (`abentyping_check_general`): the same elementary type (a `TYPES` of it
  fits, as `ii TYPE i` does `i`); for a structure, a structure of the same components with the same types, also one of
  another type declared the same way. Anything else is a syntax error: a `c3` into `<fs> TYPE i`, a row of a structure
  into `<fs> TYPE i`.
- **Reading and writing** `<fs>` reads and writes what it points at: `<fs> = 7` writes the variable, `CLEAR <fs>`
  clears it, a later move into the variable shows through `<fs>`. A conversion error raises its exception as a move
  into the data object would, with the same target afterwards (`<fs> = 'x'` for an `i` raises
  `CX_SY_CONVERSION_NO_NUMBER` and leaves 0).
- **Read-only places**: a write through `<fs>` into a literal or a constant ends the program with
  `MOVE_TO_LIT_NOTALLOWED_NODATA`; reading them is fine.
- **`UNASSIGN <fs>`** makes `<fs>` unassigned; what it pointed at keeps its value. `CLEAR <fs>` clears that instead.
- **`<fs> IS [NOT] ASSIGNED`** tests whether `<fs>` points at a data object (`abenlogexp_assigned`).
- **Unassigned**: reading, writing or clearing an unassigned field symbol ends the program with `GETWA_NOT_ASSIGNED`.
- **`ASSIGN <fs1> TO <fs2>`** points `<fs2>` at what `<fs1>` points at; changing `<fs1>` later does not move `<fs2>`.

## Data references

A data reference variable of type `REF TO type` holds the initial (null) reference or points at a data object
(`abendata_reference_type`).

- **`GET REFERENCE OF dobj INTO dref`** and **`dref = REF #( dobj )`** (`abapget_reference`,
  `abenconstructor_expression_ref`) point `dref` at `dobj`, a variable, a component, a structure, a table, a constant,
  or what a field symbol points at. `DATA(dref) = REF #( dobj )` and `GET REFERENCE OF dobj INTO DATA(dref)` declare
  `dref` as `REF TO` the type of `dobj`. The static type of `dref` must be that of `dobj`: an elementary type with the
  same type, length and decimals, however declared; for a structure the same structured type. Anything else is a
  syntax error.
- **`dref->*`** is the data object `dref` points at, in any operand position; **`dref->comp`** a component of it
  (`abendereferencing_operator`). Through the initial reference both end the program with `DATREF_NOT_ASSIGNED`;
  through a reference whose row is deleted with `SYSTEM_DATA_ALREADY_FREE`. A write into a constant ends it with
  `MOVE_TO_LIT_NOTALLOWED_NODATA`.
- **`ASSIGN dref->* TO <fs>`** is the dynamic form (`abapassign_mem_area_static_dobj`) and sets `sy-subrc`: 0 and `<fs>`
  assigned where `dref` is bound, 4 where it is initial or its row is deleted, the program going on. On 4 `<fs>` keeps
  its state, unless `ELSE UNASSIGN` is given, which makes it unassigned (`abapassign_else_unassign`). `ASSIGN
  dref->comp TO <fs>` is a static form: it does not set `sy-subrc`, and through the initial reference it ends the
  program with `DATREF_NOT_ASSIGNED`.
- **Moves** of references copy the reference: both point at the same data object. A reference moves into a
  reference variable of the same static type, or of an elementary type with the same technical properties (`REF TO
  i` into `REF TO ii`); any other move is a syntax error (`REF TO i` into `REF TO int8`, `REF TO r` into `REF TO r2`
  of the same components) (`abenconversion_references_data`). `CLEAR dref` makes it initial.
- **`dref IS [NOT] BOUND`** tests whether `dref` points at a data object; **`IS [NOT] INITIAL`** whether it is the
  initial reference (`abenlogexp_bound`). A reference to a deleted row is not bound and not initial.
- **Comparisons** (`abenlogexp_rules_operands_ref`): two references are equal when they point at the same data object
  with the same type, also when declared as different elementary types of the same technical properties; a reference
  to a structure and one to its first component are not equal. Two initial references are equal. A comparison with
  a reference to a deleted row ends the program with `SYSTEM_DATA_ALREADY_FREE`.
- A **table of references** holds each reference as a row: `APPEND dref TO refs` stores where `dref` points, and a
  `LOOP AT refs INTO dref` writes through each one to its own data object.

## Table rows: ASSIGNING and REFERENCE INTO

`LOOP AT itab ASSIGNING <fs>` and `READ TABLE itab … ASSIGNING <fs>` point `<fs>` at a row of `itab`, `REFERENCE INTO
dref` points `dref` at it (`abaploop_at_itab_result`, `abapread_table_outdesc`). The typing of `<fs>` and the static
type of `dref` must fit the row type as above; the inline forms take the row type.

- A write through them writes the row in the table.
- **Not found**: a `READ TABLE` that finds no row sets `sy-subrc` 4 and `sy-tabix` 0 (as with `INTO`) and leaves
  `<fs>` and `dref` as they were, unless `ELSE UNASSIGN` follows `ASSIGNING <fs>`, which makes `<fs>` unassigned.
  `ELSE UNASSIGN` directly follows `ASSIGNING <fs> [CASTING]` (`abapread_table_outdesc`), before or after `INDEX` or
  the key, never behind them; `LOOP`, `INSERT` and `MODIFY` take it in the same place, `APPEND` and `COLLECT` do not.
  A `LOOP` that passes no row leaves them as they were.
- **After the loop** `<fs>` and `dref` point at the row of the last pass.
- **Keys**: the primary key of a sorted or hashed table is read-only (`abenitab_key_primary`). A write through a field
  symbol or a reference into a key component, `table_line` of such a table, or the whole row (also `<fs> = <fs>` and
  `CLEAR <fs>`) ends the program with `MOVE_TO_LIT_NOTALLOWED_NODATA`; other components can be written. The key of a
  standard table can be written.

## What they point at after the table changes

A field symbol or a reference to a row follows the row, not its line number (storage.md, "Rows stay where they
are"):
- `APPEND`, `INSERT` (by the line number or by the key, also of the row itself, which inserts a copy), `COLLECT`,
  `MODIFY` of the row or of others (also `… WHERE` and by the key), `DELETE` of other rows (by the line number, the key
  or `WHERE`), `SORT` outside a loop over the table, and a move of the table into itself: they point at the same row,
  with its current value, wherever it now is.
- `DELETE` of the row itself (by the line number, the key, `WHERE`, `ADJACENT DUPLICATES`, or of the current row of a
  `LOOP`), `CLEAR`, `FREE`, and a move of another table into the table: the row is gone. A field symbol is unassigned;
  a reference is not bound and not initial. Inside a `LOOP … ASSIGNING`, `<fs>` is unassigned for the rest of the pass
  in which its row is deleted, and points at the next row with the next pass.
- A field symbol or a reference to a whole table, or to a table component, stays on the table through all of these.
  One to a row of a table component is gone when the structure holding the table is cleared.

## Changes of the whole table in a LOOP

While a `LOOP AT itab ASSIGNING` or `LOOP AT itab REFERENCE INTO` runs, a `SORT`, `CLEAR` or `FREE` of `itab`, or a
move into it, ends the program with `TABLE_FREE_IN_LOOP`, also where an inner `LOOP … INTO` over `itab` ran and ended
in the same pass. `DELETE … WHERE` is not such a change: it deletes rows as `DELETE` does. A `LOOP … INTO` allows them
([table_statements.md](table_statements.md), "LOOP AT"), also while a field symbol from `READ TABLE` points into the
table.

## References in structures and tables

A data reference is a component of a structure, at any depth, or the row or a component of a row of a table, as any
other data object (`abenreference_type_glosry`); a structure that holds one is deep. The rules of the reference
variable above hold for it, and the operations on the structure or table treat it as follows.

- **Moves** of compatible structures and tables copy the reference: both point at the same data object. `CLEAR` and
  `FREE` of the structure make it initial. `MOVE-CORRESPONDING` moves it into the component of the same name, which is
  a reference of a compatible type (any other pairing is a syntax error), an initial one included.
- **Dereferencing through a component**: `s-d->*` and `s-d->comp`, also `s-sub-d->*`, `<fs>-d->*` and `d->d->*`
  through a reference to a structure that holds one, are data objects in any operand and target position, with the
  runtime errors of `dref->*`.
- **Comparisons** of structures compare the components in order and the first that differs decides
  ([comparison.md](comparison.md), "Structures"); a reference component compares by the rules of references above.
  Tables compare row by row. A comparison that reaches a reference to a deleted row ends the program with
  `SYSTEM_DATA_ALREADY_FREE` (`abenlogexp_rules_operands_ref`), also where both operands hold the same reference;
  one that an earlier component decides does not reach it. The same holds for the comparisons inside statements:
  `READ TABLE … WITH KEY`, `LOOP AT … WHERE`, `DELETE ADJACENT DUPLICATES … COMPARING`.
- **`IS INITIAL`** of a structure: every component initial by the rules of its type
  ([comparison.md](comparison.md), "Structures"); a reference component is initial where it is the initial
  reference. A reference to a deleted row is not initial and raises nothing, in a structure as in a variable.
- **Keys**: the standard key of a structured row leaves reference components out (`abenitab_standard_key`); that of a
  table of references is the reference itself (`table_line`). A hashed key may name a reference component: two rows
  have the same key where the references are equal, and a row whose reference points at a deleted row stays where it
  is until a comparison reaches it.

## No order of references

The keyword documentation leaves the order of two references to the kernel ("defined internally",
`abenlogexp_rules_operands_ref`) and calls sorting by references questionable (`abapsort_itab`). abap2go gives them no
order and refuses at build time, as out of scope, every operation that needs one: `<`, `>`, `<=`, `>=` and `BETWEEN` of
references and of structures and tables that hold them, `SORT` by a reference component or by a key that holds one
(also `SORT` of a table of references by its standard key), a sorted key with a reference component, and `READ TABLE …
BINARY SEARCH` and `WHERE` conditions that order by one. Equality is complete without an order: `=` and `<>`, hashed
keys, `DELETE ADJACENT DUPLICATES` and free keys compare references for equality only.
