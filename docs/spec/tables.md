# Structures and internal tables

What the bootstrap subset ([bootstrap_subset.md](../bootstrap_subset.md)) uses of structures and internal tables, and
nothing more: moves and `CLEAR` of a structure of `string`, `i` and `abap_bool` components and of tables of the subset
(2026-12-05), standard tables with an
empty key and sorted tables with a unique or non-unique key of such components, the statements `APPEND`, `INSERT … INTO
TABLE`, `READ TABLE … INDEX` and `… WITH TABLE KEY`, `MODIFY … INDEX`, `DELETE … INDEX`, `LOOP AT … INTO [FROM]`, the
function `lines( )`, and `SPLIT … INTO TABLE` and `concat_lines_of( )` with tables of `string`. The rest of structures
and internal tables (nested structures, tables in the rows of a table, `MOVE-CORRESPONDING`, hashed tables,
secondary keys, table expressions, field symbols and references to rows, `SORT`, `COLLECT`, the other additions) is
specified with milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), "Milestone 2"); which file each subject
goes to is planned in [milestone2_plan.md](../milestone2_plan.md).

The keyword documentation pages are `abapappend`, `abapinsert_itab_position`, `abapread_table`,
`abapread_table_index`, `abapread_table_outdesc`, `abapmodify_itab_index`, `abapdelete_itab_index`, `abaploop_at_itab`,
`abaploop_at_itab_cond`, `abapsplit` and `abenconcatenation_functions`. Where they state a result, the cells hold it;
the cases they leave open follow from the neighbouring cases.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`structure.tsv`](../../runtime/go/abap/testdata/structure.tsv) | 72 | `a = b`, `a = a`, `CLEAR` and `FREE` of a structure and of its components, with initial values, the extremes of `i` and blanks in `string`, and the copy independent of its source afterwards; the same for a structure with a standard table of a structure, a standard table of `string` and a sorted table as components, and every table statement above on such a component; the same for nested structures (2026-12-10), flat and with tables in the nested structure: the nested structure and its components as sources and targets, `CLEAR` of each level, and the table statements on a table component of a nested structure; `FREE` of each kind of structure and of a table component (2026-12-11), and the tables filled again afterwards |
| [`itab.tsv`](../../runtime/go/abap/testdata/itab.tsv) | 413 | every statement and function above on standard tables of a structure and of `string` and on sorted tables with unique and non-unique keys of `string`, of `i` and of both: the first, a middle and the last row, an empty table, positions 0, -1, one beyond the last row and the extremes of `i`, keys that differ only in case or in a blank, duplicates, the work area after a miss, rows appended inside a loop, nested loops, and `SPLIT` and `concat_lines_of( )` with separators of one and two characters, empty, absent, at the start and the end |

| [`itab_types.tsv`](../../runtime/go/abap/testdata/itab_types.tsv) | 100 | the table kinds and keys of step 4 of milestone 2: moves between standard, sorted and hashed tables with empty, default, explicit and `table_line` keys, rows that are converted, duplicates, conversion errors and tables of tables ([conversion.md](conversion.md), "Internal tables"); comparisons of tables ([comparison.md](comparison.md), "Internal tables"); `IS INITIAL`; `DESCRIBE TABLE` and the system fields of `READ TABLE` (below) |
| [`itab_insert.tsv`](../../runtime/go/abap/testdata/itab_insert.tsv) | 132 | `APPEND` and `INSERT` in every form of step 4 of milestone 2: [table_statements.md](table_statements.md) |
| [`itab_collect.tsv`](../../runtime/go/abap/testdata/itab_collect.tsv) | 85 | `COLLECT` in every form of step 4 of milestone 2: [table_statements.md](table_statements.md) |
| [`itab_read.tsv`](../../runtime/go/abap/testdata/itab_read.tsv) | 231 | `READ TABLE` in every form of step 4 of milestone 2: [table_statements.md](table_statements.md) |
| [`itab_change.tsv`](../../runtime/go/abap/testdata/itab_change.tsv) | 233 | `MODIFY` and `DELETE` in every form of step 4 of milestone 2: [table_statements.md](table_statements.md) |

The header of each file gives its notation. These are the cells of step 3 of the self-hosted compiler
([compiler_history.md](../compiler_history.md)). Every cell of both files runs on the generic path
(`runtime/go/abap/structure_test.go`); end to end (`test/cells/`) run the cells of `structure.tsv` without internal
tables, the others and `itab.tsv` wait for the ABAP compiler to compile tables.

## Structures

- `a = b` with `a` and `b` of the same structured type copies every component; `a = a` changes nothing. A `string`
  component is copied as a value: changing `a` or `b` afterwards leaves the other as it was.
- `CLEAR a` gives every component its initial value: an empty `string`, `0`, and a blank for `abap_bool`
  (`abap_false`). `CLEAR a-k` clears one component and leaves the others.
- A component may be a structure (2026-12-10), at any depth: `a-s` is a structure of its type and `a-s-k` a component
  of it, each a data object as a structure and a component above are. `a = b` copies the nested structures with the
  rest, `CLEAR a` clears them, and `CLEAR a-s` clears the nested structure only.
- A component may be an internal table (2026-12-05). `a = b` copies it as `t = u` below does: the copy is
  independent, so a statement on `a-t` afterwards leaves `b-t` as it was, and the other way round. `CLEAR a` leaves no
  row in it. A table component is an operand of every statement and function below as a table of its type is.
- `FREE a` and `FREE a-k` leave what `CLEAR` leaves (keyword documentation, `abapfree_dataobject`): `FREE` works as
  `CLEAR` on every data object but an internal table, and on a table, and on the table components of a structure, it
  releases the memory of the rows as well, which no program can observe. A table freed is filled again as one cleared.
- `INCLUDE TYPE s AS g [RENAMING WITH SUFFIX _x]` makes the components of `s` components of their own, with the
  suffix, and the group `g` (2026-12-11; keyword documentation, `abapinclude_type`): `a-g` is a structure of type
  `s`, a view of those components with the names of `s`, so `a-g-k` is `a-k_x`. `a-g = w` writes the components it
  spans, `w = a-g` reads them, `CLEAR a-g` and `FREE a-g` clear them and leave the others; a move afterwards into one
  of `a-g` and `b-g` leaves the other as it was. A dictionary include with a group name is the same group.

## Internal tables

**The order of the rows.** A standard table holds its rows in the order they were appended. A sorted table holds them
in the order of its primary key, ascending, component by component in the order of the key definition: an `i` by its
value, a `string` by its UTF-16 code units, so `B` comes before `a`, an empty string before every other and `a`
before `a ` (the order of `string` with `string` in [comparison.md](comparison.md)). Rows with an equal key in a
non-unique key are in the order of the rules of `INSERT` below. The line number of a row (the index) counts from 1
in this order, for every statement below.

**Moves and `CLEAR`.** `t = u` with `t` and `u` of the same table type makes `t` a copy of `u`: the rows in the same
order, whatever `t` held before. The copy is independent: `APPEND`, `INSERT`, `MODIFY`, `DELETE` and `CLEAR` on one
of them leave the other as it was. `t = t` changes nothing. `CLEAR t` leaves no row.

**`lines( t )`** is the number of rows, 0 for an empty table.

The rest of `APPEND` and `INSERT` (sorted and hashed tables, `INITIAL LINE`, `LINES OF`, `INDEX`, `SORTED BY`,
conversions of the work area, `sy-tabix`) is in [table_statements.md](table_statements.md).

**`APPEND wa TO t`** (standard tables) adds a copy of `wa` as the last row; `wa` is unchanged and a later change of
`wa` does not reach the row. `wa` may be a row read from `t` before.

**`INSERT wa INTO TABLE t`** (sorted tables) puts a copy of `wa` where its key belongs.
- Unique key: when a row with the same key exists, nothing is inserted, the existing row keeps its other components
  and `sy-subrc` is 4; otherwise `sy-subrc` is 0.
- Non-unique key: the row is always inserted, in front of the rows that have the same key, as the documentation
  says, and `sy-subrc` is 0. Inserting `x1`, `x2`, `x3` with
  the same key one after the other gives `x3 x2 x1`.
- `wa` is unchanged.

**`READ TABLE t INTO wa INDEX n`** copies row `n` into `wa`, `sy-subrc` 0. For `n` of 0 or less, or greater than
`lines( t )`, no row is read: `wa` keeps its value and `sy-subrc` is 4. With `TRANSPORTING NO FIELDS` instead of
`INTO wa` only `sy-subrc` is set.

**`READ TABLE t INTO wa WITH TABLE KEY k1 = v1 …`** (sorted tables, every component of the key, operands of the
components' types) searches by the key. Found: the first row with that key in the order of the table, with a
non-unique key the first of the duplicates, is copied into `wa`, `sy-subrc` 0. Not found: `wa` keeps its value and
`sy-subrc` is 4 where a row with a greater key exists, and 8 where every key is smaller or the table is empty (the
search reached the end of the table). Equal means equal in every code unit: case and blanks count. With `TRANSPORTING
NO FIELDS` only `sy-subrc` is set.

**`MODIFY t FROM wa INDEX n`** (standard tables) replaces row `n` with a copy of `wa`, `sy-subrc` 0. For `n` greater
than `lines( t )` nothing changes and `sy-subrc` is 4. For `n` of 0 or less the program ends with the runtime error
`TABLE_INVALID_INDEX`, which cannot be caught.

**`DELETE t INDEX n`** removes row `n`; the rows behind it move up by one, `sy-subrc` 0. For `n` greater than
`lines( t )` nothing changes and `sy-subrc` is 4. For `n` of 0 or less the program ends with `TABLE_INVALID_INDEX`.

**`LOOP AT t INTO wa [FROM n]` … `ENDLOOP`** copies the rows into `wa` one by one, in the order of the table, and runs
the body for each.
- `FROM n` starts at row `n`; `n` of 0 or less starts at row 1, `n` beyond the last row runs no pass. `n` is read
  once, when the loop starts: changing it in the body changes nothing.
- The loop reads row by row up to the current last row, so rows appended to a standard table in the body are
  reached by the same loop.
- `wa` is a copy: changing it changes no row. After the loop `wa` holds the last row that was read; without a pass
  it keeps its value.
- `EXIT` leaves the loop, `CONTINUE` goes on with the next row. A nested `LOOP` over the same table runs on its own.
- After `ENDLOOP`, `sy-subrc` is 0 when the body ran at least once and 4 otherwise.

**`SPLIT s AT sep INTO TABLE t`** (`s` and `sep` of type `string`, `t` a standard table of `string`) follows the rules of
`SPLIT` into fields ([functions.md](functions.md), "Joining and splitting"), with a row per segment instead of a target
per segment:
- `t` is cleared first, then each segment is appended as a row, `sy-subrc` 0.
- The segments are those before the first copy of `sep`, between the copies and behind the last one. A copy at the
  start or two in direct succession give an empty segment; a copy at the end gives none behind it, so `a,` gives one
  row and `,` one empty row. Copies do not overlap: `aaa` at `aa` gives an empty row and `a`.
- An empty `sep`, or one that is not found, gives one row, `s` as it is. An empty `s` gives no row.
- The blanks of `s`, of its segments and of `sep` count, as everywhere with `string`.

**`concat_lines_of( table = t sep = sep )`** (`t` a standard table of `string`, `sep` a `string`) returns the rows one
behind the other with `sep` between two of them, as a `string`: an empty table gives an empty string, one row the row
itself, and empty rows contribute nothing but their separators. The blanks of the rows and of `sep` count. The
arguments are read before the result is assigned, so the target may be one of them.

Both, and `CONCATENATE LINES OF`, with rows of the other character-like and byte-like kinds, other tables and every
addition are specified with step 10 of milestone 2: [functions.md](functions.md), "The table forms".

## Table kinds and keys

Step 4 of milestone 2 (2026-12-11), after the keyword documentation pages *itab - Primary Table Key*, *itab - Standard
Key*, *itab - Empty Table Key*, *Conversion Rules for Internal Tables* and *DESCRIBE TABLE*.

**Kinds and primary keys.** A table is a standard, a sorted or a hashed table. Its primary key is
- empty (`WITH EMPTY KEY`, standard tables only);
- the standard key (`WITH DEFAULT KEY`, and a standard table declared with `DATA` without a key): for a structured row
  every character-like and byte-like component, nested structures resolved, in their order; for an elementary row
  the whole row; empty for a structured row without such components and for a row that is a table, which only a
  standard table may have;
- the components named (`WITH [UNIQUE | NON-UNIQUE] KEY c1 c2 …`), or the whole row (`table_line`), a structured one
  included.
A sorted table's key is unique or non-unique, a hashed table's always unique; neither is ever empty.

**The order of a hashed table** is that in which its rows were inserted, or that of its last `SORT`; a move into one
keeps the source's order ([conversion.md](conversion.md), "Internal tables").

**Keys compare by value**, by the comparison rules of their types: `decfloat34` 1.0 and 1.00 are one key, and so are
0 and -0. Whether `f` +0 and -0 are one key is open ([storage.md](storage.md), "Open, settled by cells").

**Moves** between tables of other kinds, keys or convertible row types: [conversion.md](conversion.md), "Internal
tables". **Comparisons**: [comparison.md](comparison.md), "Internal tables". **`IS INITIAL`**: a table without rows,
whatever its kind; one row, initial or not, makes it not initial.

**`DESCRIBE TABLE itab [KIND k] [LINES l] [OCCURS o]`** sets
- `KIND`: `T` for a standard, `S` for a sorted and `H` for a hashed table, into a target of type `c` length 1;
- `LINES`: the number of rows, as `lines( )`;
- `OCCURS`: the `INITIAL SIZE` of the table type, 0 where it has none;
- always `sy-tfill`, the number of rows, and `sy-tleng`, the length of a row in bytes, that of `DESCRIBE FIELD …
  LENGTH … IN BYTE MODE` of a row ([describe.md](describe.md)): 4 for `i`, 6 for `c3`, 8 for `string`, 16 for
  `decfloat34`; for a structured row type the components with their alignment gaps (12 for `{k:c3 n:i}`, 16 for
  `{k:c3 s:string}`, 6 for `{k:c1 p:p3.0}`, whose trailing gap pads it to its alignment of 2); 8 for a row that is
  a table or a reference.
Without an addition only `sy-tfill` and `sy-tleng` are set. `READ TABLE` sets the same two, also where it finds no
row or the table is empty ([table_statements.md](table_statements.md)).

The cells of this section run on the generic path (`runtime/go/abap/itab_types_test.go`) and end to end
(`test/cells/tables.ts`, `itabTypes`). The compiler writes `sy-tleng` of a structured, table or reference row as a
constant of the build, the structure laid out as for `DESCRIBE FIELD` (`zabap2g_ir=>layout`).
