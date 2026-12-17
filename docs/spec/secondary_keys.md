# Secondary keys

The secondary keys of internal tables: the order of their indexes, `USING KEY` and the key name in every statement and
expression that takes them, unique keys and duplicates, when an index is brought up to date, and what a `LOOP` by a
secondary key locks. Specified with step 7 of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md),
[milestone2_plan.md](../milestone2_plan.md)), from the keyword documentation (`abaptypes_secondary_key`,
`abenitab_key_secondary`, `abenitab_key_secondary_usage`, `abenitab_key_secondary_update`,
`abenitab_key_secondary_duplicates`, `abenitab_key_secondary_restrict`, `abaploop_at_itab`, `abapread_table`,
`abapmodify_itab`, `abapdelete_itab`, `abapinsert_itab`, `abapappend`). The types and the indexes themselves are in
[storage.md](storage.md), "The table type" and "The value"; the statements by the primary key are in
[table_statements.md](table_statements.md), and everything not said here is as there.

Not here: `FOR … USING KEY` ([constructors.md](constructors.md), "FOR"), `FILTER` with a key ([constructors.md](constructors.md), "FILTER"), keys named dynamically (`(name)`), and mesh
paths, the last two outside the milestone.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`secondary_key.tsv`](../../runtime/go/abap/testdata/secondary_key.tsv) | 516 | sorted secondary keys, unique and not, and hashed ones, of standard, sorted and hashed tables, of one and of two components, of `table_line`, a `string` and a component of a nested structure, several keys of one table; the order of the indexes after `APPEND`, `INSERT`, `LINES OF`, moves, `MODIFY`, `DELETE`, `SORT` and `CLEAR`; `LOOP AT … USING KEY` with `FROM`, `TO`, `STEP` and `WHERE`, and changes of the table inside it; `READ TABLE` by a line number, a work area, a full key and a part of a key, found and not found, on empty tables; `MODIFY`, `DELETE`, `DELETE ADJACENT DUPLICATES` and `LINES OF` with `USING KEY`; `loop_key`; `COLLECT` and `APPEND … SORTED BY`; duplicates of unique keys; writes into key components through field symbols and references, and which access finds the duplicate; table expressions, `line_exists( )` and `line_index( )`; the syntax errors |

The cells run on the generic path (`runtime/go/abap/reference_test.go`, `runtime/go/abap/table_secondary.go`): all 458
that are no syntax error pass. Compiled and run end to end all of these pass too, but for the ambiguous short form
`DELETE itab`, which abap2go refuses. How the keys are compiled is in [storage.md](storage.md), "The compiled form".

## The order of a key

A **sorted** key gives the rows in ascending order of its components, as the keys of rows compare
([storage.md](storage.md), "Comparing keys"). Rows of an equal key are in the reverse order in which they came into the
table, the last one first:
- It makes no difference which statement put a row in: `APPEND`, `INSERT` by the key or at a line number, a row of a
  block or of a move. The rows of a block (`LINES OF`, a move between tables) count as put in one after the other, in
  the order of the source, so the last of them comes first. The keyword documentation describes the order of the
  source for the duplicates of a block (`abenitab_key_secondary_duplicates`); for a sorted primary key that is so
  ([table_statements.md](table_statements.md), "INSERT"), for a secondary key the order here is the one to expect.
- A block that goes into a sorted table counts in the order of the source, not in that of the primary key.
- It makes no difference either whether the key was used between two changes.
- `MODIFY` and a write into a row leave the row its place among the rows of the key it then has. `SORT` does not change
  the order.

A **hashed** key gives the rows in the order in which they came into the table. A row deleted and put in again is the
last; `MODIFY` leaves a row in its place, and `SORT` does not change the order.

## Naming a key

A key is named by its name or its alias: `primary_key` is the primary key, which a statement without a key uses too.
Inside a `LOOP` over the table, `loop_key` is the key that loop runs by; with loops inside one another it is that of the
innermost. Outside a `LOOP` it is a syntax error. A secondary key is never chosen implicitly.

| Statement or expression | The key |
|---|---|
| `LOOP AT itab … USING KEY key` | the order of the rows; `FROM` and `TO` are line numbers in its index |
| `READ TABLE itab INDEX idx USING KEY key` | `idx` is a line number in its index |
| `READ TABLE itab FROM wa USING KEY key` | its components are compared with those of `wa` |
| `READ TABLE itab WITH TABLE KEY key COMPONENTS c1 = v1 …` | every component of the key, in any order |
| `READ TABLE itab WITH KEY key COMPONENTS c1 = v1 …` | an initial part of a sorted key or all of a hashed one, and any other components |
| `MODIFY itab … INDEX idx USING KEY key`, `MODIFY TABLE itab FROM wa USING KEY key`, `MODIFY itab FROM wa USING KEY key TRANSPORTING … WHERE …` | as in `READ TABLE` and `LOOP AT` |
| `DELETE itab INDEX idx USING KEY key`, `DELETE TABLE itab FROM wa USING KEY key`, `DELETE TABLE itab WITH TABLE KEY key COMPONENTS …`, `DELETE itab USING KEY key FROM … TO … WHERE …` | as in `READ TABLE` and `LOOP AT` |
| `DELETE ADJACENT DUPLICATES FROM itab USING KEY key` | the order in which rows are next to each other, and without `COMPARING` the components compared |
| `APPEND LINES OF jtab … USING KEY key TO itab`, `INSERT LINES OF jtab … USING KEY key INTO …` | a key of the source `jtab`: the order of the rows taken; `FROM` and `TO` are line numbers in its index |
| `itab[ KEY key INDEX idx ]`, `itab[ KEY key c1 = v1 … ]`, `itab[ TABLE KEY key c1 = v1 … ]` | as in `READ TABLE`; `COMPONENTS` in front of the components is optional |

A hashed key has no index: `INDEX`, `FROM` and `TO` with one, and `loop_key` for a row of a `LOOP` by one, are syntax
errors. `STEP` is allowed, as for a hashed table.

The position at which `INSERT` and `APPEND` put a row depends on the primary key or the primary index only.

## LOOP AT

`LOOP AT itab … USING KEY key` runs through the rows in the order of the key. `FROM`, `TO` and `STEP`, a negative one
included, work as in a loop by the primary index. `sy-tabix` is the line number of the row in the index of a sorted
key, 0 for a hashed key; behind `ENDLOOP` it has the value from before the loop.

**`WHERE`** selects rows as without `USING KEY`. The syntax check wants a condition that the key can speed up: for a
hashed key `=` with every component of it; for a sorted key comparisons that `AND` joins and that bound its first
components by `=`, `<`, `<=`, `>`, `>=`, `BETWEEN` or `IS INITIAL`, with operands that compare in the type of the
component, and no component by `=` twice. Further conditions can be joined by `AND`, an `OR` in parentheses among them.

**Changes of the table inside the loop** move its position as in a loop by the primary index
([table_statements.md](table_statements.md), "LOOP AT"), but by the places in the index of the key: a row deleted in
front of the current one, or the current one itself, moves the position back by one, a row that goes in front of it
moves it on, and a row that goes behind it is still visited. It makes no difference by which key or line number the row
was deleted.

**The current row.** The short forms `MODIFY itab FROM wa` and `DELETE itab` need the addition `USING KEY loop_key` in a
loop that has a `USING KEY`, `primary_key` included; without it they are syntax errors there.

**The key in use is read only** as long as a loop by a secondary key runs:
- A write into one of its components through a field symbol or a reference, into a structure that holds one or into the
  whole row, ends the program with `MOVE_TO_LIT_NOTALLOWED_NODATA`, as a write into the primary key of a sorted table
  does. That holds for every field symbol and reference into the table, also one that was set before the loop, and for
  `LOOP … INTO` as well. Other components can be written, and behind the loop all of them.
- `MODIFY` of the whole row or with such a component behind `TRANSPORTING` is a syntax error where it names the table of
  the loop. Where it reaches the table in another way, through a field symbol for the table or in a procedure, it ends
  the program with `ITAB_ACTIVE_KEY_VIOLATION`, also where the component keeps its value.
- `SORT`, `CLEAR`, `FREE` and a move into the whole table are syntax errors or end the program with `TABLE_FREE_IN_LOOP`
  in the same way, also in a `LOOP … INTO`.

## READ TABLE and table expressions

A search by a secondary key gives the same results as one by the primary key of a sorted or a hashed table
([table_statements.md](table_statements.md), "READ TABLE"), with line numbers in the index of the key:

| Search | Found | Not found |
|---|---|---|
| `INDEX idx USING KEY key` | `sy-subrc` 0, `sy-tabix` `idx` | 4 and 0 |
| by a sorted key, whole or an initial part | the first row in the order of the key: 0 and its line number | 4 and the line number in front of which the key belongs; 8 and the number of rows + 1 where every key is smaller |
| by a sorted key with further components in `WITH KEY` | the first row of the key part that fits: 0 and its line number | as in [table_statements.md](table_statements.md): 4 and -1, 4 and the line number of the first row of the key, or 8 and the number of rows + 1 |
| by a hashed key | 0 and 0 | 4 and 0 |

So `WITH TABLE KEY` by a non-unique key finds, of several rows of the key, the one that came into the table last.

`itab[ … ]` raises `CX_SY_ITAB_LINE_NOT_FOUND` where the row is missing, and `ASSIGN itab[ … ]` sets `sy-subrc` and
`sy-tabix` as `READ TABLE` does ([table_expressions.md](table_expressions.md)). `line_index( )` is the line number in the
index of the key named, -1 for a hashed key and 0 where there is no row; it takes no `INDEX`. A row that a table expression finds by a
secondary key can be written, its secondary key components included; the primary key of a sorted or hashed table stays
read only.

## MODIFY and DELETE

The row or rows are found by the key, then changed or deleted as by the primary key:
- `INDEX` of 0 or less ends the program with `TABLE_INVALID_INDEX`, as do `FROM` and `TO` in `DELETE` and `LINES OF`; an
  `INDEX` beyond the last row gives `sy-subrc` 4.
- `MODIFY` must not overwrite the components of the key it uses, which the syntax check makes sure of. `MODIFY TABLE
  itab FROM wa USING KEY key` can take the whole row, whose key is that of `wa` anyway.
- `DELETE ADJACENT DUPLICATES … USING KEY key` keeps, of each run in the order of the key, its first row: by a
  non-unique key and without `COMPARING` the row of each key that came into the table last.

## Unique keys

A row that would give a unique secondary key, sorted or hashed, a duplicate is not put in:

| Statement | Result |
|---|---|
| a single row: `APPEND wa`, `APPEND INITIAL LINE`, `APPEND … SORTED BY`, `INSERT wa INTO TABLE`, `INSERT wa … INDEX` | raises `CX_SY_ITAB_DUPLICATE_KEY`, the table unchanged (but see `SORTED BY` below) |
| a block: `APPEND LINES OF`, `INSERT LINES OF`, a move into the table | ends the program with `ITAB_DUPLICATE_KEY` |
| `COLLECT`, of a new row and where a sum changes the key | ends the program with `ITAB_DUPLICATE_KEY` |
| `MODIFY` | ends the program with `ITAB_DUPLICATE_KEY` |

- **The primary key comes first.** Where a unique primary key has the row already, `INSERT` gives `sy-subrc` 4 and no
  exception, whatever the secondary keys hold; a row that breaks the order of a sorted table ends the program with
  `ITAB_ILLEGAL_SORT_ORDER`; an `INDEX` too large gives `sy-subrc` 4.
- **`APPEND wa TO itab SORTED BY comp`** on a table of `INITIAL SIZE` rows or more deletes the last row first: a
  duplicate of that row alone is none, and where the new row is refused because of another one the last row is gone.

## When an index is brought up to date

Inserts, deletes and `MODIFY` keep a unique key up to date as a part of the statement. A non-unique key follows when it
is next used; a program cannot tell the difference, as it has no duplicates that could fail.

A write into a component of a **unique** key through a field symbol or a reference is checked later, at the next
access to the table (`abenitab_key_secondary_update`). Until then two rows can have the same key, and a program can put
that right by further writes. Where a duplicate is left at the next access, the program ends with
`ITAB_DUPLICATE_KEY`.

An **access** is every statement and expression that uses the table:
- `READ TABLE`, `LOOP AT` and each further pass of a running loop, `MODIFY`, `DELETE`, `INSERT`, `APPEND` and `SORT`,
  by whichever key and whichever row they take
- the table as the source of `LINES OF` or of a move, and in a comparison
- `lines( )`, `line_exists( )`, `line_index( )` and table expressions, as a target too

No access are `IS INITIAL` and the write through another field symbol or reference. So two rows can exchange their
keys through two field symbols set before, but not through the same field symbol in a loop, whose next pass is an access.

## Moves and comparisons

Tables with and without secondary keys, or with different ones, can be moved into each other where their rows allow it;
the target keeps its own keys. The rows go in in the order of the source table, not in that of one of its secondary
keys. `=` and `<>` compare tables row by row in that order too; secondary keys do not matter.

## Open

- Whether other uses of a table are an access that brings a delayed key up to date: passing it to a procedure, the end
  of a procedure, `DESCRIBE TABLE`, `CLEAR` and a move into it. The cells of the statements that come later decide.
- `COLLECT` inside a loop by a secondary key whose components it would add to.
