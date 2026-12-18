# The statements on internal tables

The statements that put rows into an internal table, take them out, read and change them: `APPEND`, `INSERT`,
`COLLECT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP AT` and `SORT`, and the built-in functions `lines( )`,
`line_exists( )` and `line_index( )`, a section each, specified one by one with step 4
of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)). The table
kinds, keys, moves and comparisons are in [tables.md](tables.md), "Table kinds and keys"; the rules of the bootstrap
subset in [tables.md](tables.md), "Internal tables", are a part of these and stay valid.

Not here: `USING KEY` and the secondary keys ([secondary_keys.md](secondary_keys.md)), the result additions `ASSIGNING` and
`REFERENCE INTO` (step 5, `spec/references.md`), and the control levels and groups of a `LOOP`
([grouping.md](grouping.md)). What a unique secondary key does to a row that would be a duplicate is in
[secondary_keys.md](secondary_keys.md), "Unique keys".

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`itab_insert.tsv`](../../runtime/go/abap/testdata/itab_insert.tsv) | 132 | `APPEND` and `INSERT` of a work area, an expression, `INITIAL LINE` and `LINES OF` with `FROM`, `TO` and `STEP`, into standard tables with an empty and the default key, sorted tables with a unique and a non-unique key and hashed tables; `APPEND … SORTED BY`; `INSERT` by the key and by the line number: rows in order, out of order, equal keys, duplicates, conversions of the row and their errors, indexes of 0, -1 and beyond the last row, empty blocks, a table appended or inserted into itself, a table of tables, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_collect.tsv`](../../runtime/go/abap/testdata/itab_collect.tsv) | 85 | `COLLECT` into standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key and hashed tables: a new key at the start, in the middle and at the end, an existing key, the first of several rows of a key, keys that differ in case or in a trailing blank of a `string`, a key of numeric components, rows of every numeric type and a nested structure, sums at the limits of each type and beyond them, a sum that overflows behind and in front of another component, literals and constructor expressions as the work area, the syntax errors of non-numeric components and of incompatible work areas, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_read.tsv`](../../runtime/go/abap/testdata/itab_read.tsv) | 244 | `READ TABLE` by `INDEX` (0, -1, beyond the last row, an expression), `FROM wa`, `WITH TABLE KEY` and `WITH KEY`, with and without `BINARY SEARCH`, on standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key of one and of two components and hashed tables: the first, a middle and the last row, an empty table, duplicates, keys that differ in case or in a trailing blank, operands converted to the component (also to `n`, `decfloat34`, `f`, and errors, which an empty table does not raise), arithmetic expressions, components of nested structures and subfields, free keys that give the primary key, a part of it and more, `BINARY SEARCH` on sorted and on unsorted rows, `INTO` a converted work area, `COMPARING` and `TRANSPORTING` in every form, `TRANSPORTING NO FIELDS`, the syntax errors of the forms, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_change.tsv`](../../runtime/go/abap/testdata/itab_change.tsv) | 256 | `MODIFY` by `INDEX`, by the primary key (`MODIFY TABLE`) and by `WHERE`, with and without `TRANSPORTING`; `DELETE` by `INDEX`, by the primary key (`FROM wa`, `WITH TABLE KEY`), of an interval (`FROM`, `TO`, `STEP`), by `WHERE` and `ADJACENT DUPLICATES` with and without `COMPARING`; on standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key of one and of two components and hashed tables: the first, a middle and the last row, an empty table, indexes of 0, -1 and beyond the last row, duplicates, keys that differ in case or in a trailing blank, initial keys, work areas and operands converted to the row or the component and their errors, also in an empty table, a change of a key component, components of nested structures and subfields, conditions with `AND`, `OR`, `NOT`, `IS INITIAL`, `BETWEEN` and `CP` and operands compared by the comparison rules, the short forms outside a loop, the syntax errors of the forms, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_loop.tsv`](../../runtime/go/abap/testdata/itab_loop.tsv) | 176 | `LOOP AT … INTO` and `TRANSPORTING NO FIELDS` over standard tables with an empty and the default key, sorted tables with a unique and a non-unique key and hashed tables: the order and `sy-tabix` of the passes, an empty table, work areas converted and their errors, a constructor expression as the table; `FROM` and `TO` of 0, -1, beyond the last row and changed in the body; `STEP` forwards and backwards, with `FROM` and `TO` inside and outside the rows, of 0 and with `WHERE`; `WHERE` with the operands of `MODIFY … WHERE` and operands evaluated once; `EXIT`, `CONTINUE`, and `sy-subrc` and `sy-tabix` behind `ENDLOOP`; rows appended, inserted and deleted in front of, at and behind the current row, forwards and backwards; the short forms `MODIFY itab FROM wa`, `DELETE itab` and `INSERT … INTO itab`; a nested loop over the same table; `CLEAR`, `FREE`, `SORT`, a move and `DELETE … WHERE` of the whole table in the body; the syntax errors of the forms |
| [`itab_sort.tsv`](../../runtime/go/abap/testdata/itab_sort.tsv) | 102 | `SORT` without `BY` by the primary key (an empty key, the default key of an elementary and of a structured row, one of numeric components only, explicit keys of one and of two components, `table_line`) and with `BY` (components, components of nested structures, `table_line` alone and next to a component, subfields, a component named twice, a table component), `ASCENDING` and `DESCENDING` behind the table and behind a component, `STABLE`, on standard and hashed tables, an empty table and one row; the order of text, strings with trailing blanks, upper and lower case and characters beyond ASCII, of `n`, `d`, `t`, `x`, `p`, `int8`, `f` and `decfloat34`; rows of an equal key, also in tables of 21 rows, sorted twice, and followed by `DELETE ADJACENT DUPLICATES`; `INSERT` into a hashed table after the sort; the syntax errors of a sorted table and of the components, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_functions.tsv`](../../runtime/go/abap/testdata/itab_functions.tsv) | 203 | `lines( )` of every kind, an empty table, a table of tables, a constructor expression and in a calculation; `line_exists( )` by a line number (0, -1, beyond the last row, an expression, a text, `KEY primary_key INDEX`), by a free key, by `KEY primary_key` and by `TABLE KEY primary_key`, with and without `COMPONENTS`; `line_index( )` by the same keys; on standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key of one and of two components and hashed tables: the first, a middle and the last row, an empty table, duplicates, keys that differ in case or in a trailing blank, operands converted to the component (also to `decfloat34`, `f` and from a structure) and their errors on tables with and without rows, arithmetic expressions and their exceptions, components of nested structures and subfields, free keys that give the primary key, a part of it and more, `NOT`, `AND` and `OR`; the syntax errors of the forms, and `sy-subrc` and `sy-tabix` afterwards |

The cells run on the generic path (`runtime/go/abap/itab_insert_test.go`, `itab_collect_test.go`,
`itab_read_test.go`, `itab_change_test.go`, `itab_loop_test.go`, `itab_sort_test.go`, `itab_functions_test.go`). End to
end (`test/cells/tables.ts`) the cells of `APPEND` and `INSERT` (`itabInsert`), of `COLLECT` (`itabCollect`), of
`READ TABLE` (`itabRead`), of `MODIFY` and `DELETE` (`itabChange`), of `LOOP AT` (`itabLoop`), of `SORT`
(`itabSort`) and of the table functions (`itabFunctions`) run. In compiled code the statements are the functions of
`runtime/go/abap/typed_insert.go`, `runtime/go/abap/typed_collect.go`, `runtime/go/abap/typed_read.go`,
`runtime/go/abap/typed_change.go` and `runtime/go/abap/typed_loop.go`, and `SORT` is `abap.Sort`
(`runtime/go/abap/typed_slot.go`). `line_exists( )` and `line_index( )` search with the functions of `READ TABLE`.

## The rows of a statement

`APPEND` and `INSERT` take a `line_spec` (keyword documentation, `abapappend_linespec` and `abapinsert_itab_linespec`):

- **`wa`**, a work area, or an expression in its place: one row, `wa` assigned to it. A work area compatible with the
  row type is copied. Otherwise it is converted by the conversion rules ([conversion.md](conversion.md)): a `c3` holding
  `12` gives an `i` row 12, a `string` `abcdef` a `c3` row `abc`, a `c3` a row of a flat structure through its first
  fragment as a move does. An exception of the conversion cannot be caught: the program ends with its runtime error,
  `CONVT_NO_NUMBER` for a text that is no number, `CONVT_OVERFLOW` for a value beyond the row type,
  `BCD_FIELD_OVERFLOW` for a `p` row too short for it. An arithmetic expression is calculated in the calculation type of
  the row type ([calculation.md](calculation.md)): `7 / 2` gives 4 into a table of `i` and 3.5 into one of `p`; an
  exception of the calculation is raised before anything is appended and can be caught, the table unchanged.
- **`INITIAL LINE`**: one row with the initial value of the row type.
- **`LINES OF jtab [FROM idx1] [TO idx2] [STEP n]`**: a block of the rows of `jtab`, in the order of a `LOOP` over
  it (a hashed table in the order of its rows), each converted to the row type as a work area is and with the same
  runtime errors. `FROM idx1` starts at row `idx1`, `TO idx2` stops at row `idx2`, or the last row where `idx2` is
  greater; `STEP n` takes every `n`-th row from the first one taken, so `STEP 2` of 1 2 3 takes 1 and 3, and an `n`
  beyond the rows the first only. An `idx1` beyond the last row, or greater than `idx2`, takes no row. An `idx1` or
  `idx2` of 0 or less ends the program with `TABLE_INVALID_INDEX`, unlike the same additions of `LOOP`; an `n` of 0 or
  less with `ITAB_ILLEGAL_STEP_SIZE`. The rows are read before any of them is put into the target, so `APPEND LINES OF
  t TO t` doubles `t`.

## APPEND

`APPEND line_spec TO itab` (keyword documentation, `abapappend`) adds the rows behind the last row of the primary
index of a standard or a sorted table. A hashed table is a syntax error.

- **A standard table** takes every row, whatever its key: a table with the default key takes a duplicate of it.
- **A sorted table** takes a row only where the order stays as it is: the row's key not smaller than that of the last
  row, and with a unique key greater. A single row that would break the order ends the program with
  `ITAB_ILLEGAL_SORT_ORDER`, one that would duplicate a unique key with `ITAB_DUPLICATE_KEY_IDX_OP`. A block is
  checked as a whole, row after row from the last row of the table on, and ends the program with
  `ITAB_ILLEGAL_SORT_ORDER_BLK` or `ITAB_DUPLICATE_KEY_BLK_OP`, nothing appended. A non-unique key takes a row of the
  same key as the last row behind it. `INITIAL LINE` is a row as any other: into a sorted table whose last key is
  greater than the initial value it breaks the order.
- **`sy-tabix`** is the line number of the last row appended, which is the number of rows afterwards: for a block
  without rows the number of rows of the table, 0 for an empty one. **`sy-subrc`** is not set.

**`APPEND wa TO itab SORTED BY comp`**, a standard table, `wa` compatible with its row type, `comp` a component of it
(keyword documentation, `abapappend`, "Addition"), fills a ranking list:

1. Starting from the last row, the table is searched for a row whose `comp` is greater than or equal to that of `wa`.
   `wa` goes behind the first such row, or in front of the first row where there is none: an equal `comp` comes
   behind the rows that have it. The table is not sorted first; a table filled otherwise is searched as it is.
2. Where the table held as many rows as its `INITIAL SIZE` or more before, its last row is deleted, `wa` included
   where it went to the end.

With an `INITIAL SIZE` of 0, or none, the statement changes nothing. `SORTED BY` sets `sy-subrc` to 0 and `sy-tabix`
to the line number of the new row, 0 where it is not in the table afterwards. A sorted table is a syntax error.

## INSERT

`INSERT line_spec INTO itab_position` (keyword documentation, `abapinsert_itab`, `abapinsert_itab_position`) puts the
rows in by the primary key or at a line number. **`sy-tabix`** is never set.

**`INSERT … INTO TABLE itab`**, by the primary key:
- A standard table appends each row behind the last one, whatever its key, as `APPEND` does; a duplicate of the
  default key is appended too.
- A sorted table puts a single row where its key belongs, in front of the rows of the same key ([tables.md](tables.md),
  "Internal tables"). A block goes in as a block: each row where its key belongs, the rows of the block of an equal key
  in their order and in front of the rows of that key the table held before.
- A hashed table puts each row behind the last one of its order ([tables.md](tables.md), "Table kinds and keys").
- A single row whose key a unique key already holds is not inserted, the table unchanged, and `sy-subrc` is 4;
  `INITIAL LINE` likewise. A block that would duplicate a unique key, with the table or within itself, ends the
  program with `ITAB_DUPLICATE_KEY`, nothing inserted.
- `sy-subrc` is 0 otherwise, also for a block without rows.
- The work area is to be compatible with the row type: an incompatible data object is a syntax error, a text literal
  of another length too. A constructor expression is converted to the row type, `CONV #( w )` of a `c3` holding 3 into a
  table of `i` 3. The rows of `LINES OF` are converted where their type is convertible but not compatible.

**`INSERT … INTO itab INDEX idx`**, a standard or a sorted table, a hashed one is a syntax error: the rows go in
front of row `idx`, in their order, and the rows behind them move back; an `idx` of the number of rows plus one
appends them.
- An `idx` greater than that inserts nothing and sets `sy-subrc` to 4, also for a block without rows; an `idx` of 0
  or less ends the program with `TABLE_INVALID_INDEX`. The position is checked first, the rows after it.
- The work area is converted to the row type as for `APPEND`.
- In a sorted table the rows have to keep the order with their neighbours, and with a unique key differ from them:
  a single row that does not ends the program with `ITAB_ILLEGAL_SORT_ORDER` or `ITAB_DUPLICATE_KEY_IDX_OP`, a block
  with `ITAB_ILLEGAL_SORT_ORDER_BLK` or `ITAB_DUPLICATE_KEY_BLK_OP`, nothing inserted. A row of the same key as a
  neighbour is taken by a non-unique key on either side of it.
- `sy-subrc` is 0 otherwise, also for a block without rows. `INSERT LINES OF t INTO t INDEX 2` reads the rows of `t`
  before it puts them in.

## COLLECT

`COLLECT wa INTO itab` (keyword documentation, `abapcollect`) puts `wa` into the table as a new row, or adds its
numeric components to a row of the same primary key.

- **The work area is compatible with the row type.** Another data object is a syntax error, and so is a table whose
  row type has a component outside the primary key that is not numeric (`i`, `int8`, `p`, `f`, `decfloat16`,
  `decfloat34`, also `b` and `s`). A component of a nested structure counts by its elementary components. `wa` is a
  functional operand position: a numeric literal into a table of `i` is taken (`COLLECT 5 INTO t`), as is a
  constructor expression of the row type (`VALUE r( … )`, `CONV i( … )`); `VALUE #( … )`, which has no type to
  derive, and an arithmetic expression such as `2 + 3` are syntax errors.
- **The row of the same key** is searched by the primary key: in a standard table the first row in the order of the
  table whose key equals that of `wa`, in a sorted table the first row of that key (a non-unique key may hold more),
  in a hashed table the row of that key. Keys compare as in a `READ TABLE … WITH TABLE KEY`: `a` and `A` are two keys,
  and so are the `string` keys `a` and `a ` (with a trailing blank); a numeric key component compares by its value.
  Compiled code finds the row of a standard table with a key by an index of its keys instead of a search, which
  gives the same row ([storage.md](storage.md), *The compiled form*).
- **Where there is one**, each component outside the key is added to the row's, one after the other in the order of the
  row type, and the row stays where it is. Every component of the key keeps its value; where every component is part
  of the key (`table_line` of an elementary row, or the default key of a table of `i`) the row is not changed at all.
- **Where there is none**, `wa` is put in as `INSERT wa INTO TABLE itab` puts it: behind the last row of a standard
  table and of the order of a hashed table, where its key belongs in a sorted one.
- **A standard table with an empty primary key** (also the default key of a row whose components are all numeric) has
  every row of the same key: `wa` is added to the first row, and goes in as a row only into an empty table. The syntax
  check warns of this.
- **`sy-tabix`** is the line number of the row added to or put in, for a standard and a sorted table; 0 for a hashed
  table. **`sy-subrc`** is 0.

**The sums.** Each sum is calculated in the type of its component, not in a calculation type: a `b` 200 + 55 is 255,
an `int8` sum is exact over the full range of `int8`, a `p` sum keeps the decimals of the component, `f` adds as
binary floating point (0.1 + 0.2 is `0.30000000000000004`), a decimal floating point sum is rounded to the precision
of its type half away from zero (`decfloat16` 1234567890123456 + 0.5 is 1234567890123457) and has the larger scale
of the two (`decfloat34` 1.0 + 1.00 is 2.00, -1.10 + 0.35 is -0.75). A sum beyond the range of the component's type
raises `CX_SY_ARITHMETIC_OVERFLOW`, which can be caught. As far as we know, the kernel then leaves the row as follows,
and abap2go keeps to it (the keyword documentation does not say what the row holds):

- the components before the one that overflows hold their sums, the components behind it their values;
- an `i`, `int8`, `b` or `s` component holds the sum wrapped around the range of its type, as two's complement:
  `i` 2147483647 + 1 gives -2147483648, `b` 200 + 56 gives 0, `s` -32768 + -1 gives 32767;
- an `f`, `decfloat16` or `decfloat34` component holds the infinity of the sign of the sum
  ([special_values.md](special_values.md));
- a `p` component keeps its value.

A unique secondary key that a new row or a sum would give a duplicate ends the program
([secondary_keys.md](secondary_keys.md), "Unique keys").
The additions `ASSIGNING` and `REFERENCE INTO` come with step 5.

## READ TABLE

`READ TABLE itab result { INDEX idx | FROM wa | WITH TABLE KEY … | WITH KEY … [BINARY SEARCH] }` (keyword
documentation, `abapread_table`, `abapread_table_index`, `abapread_table_key`, `abapread_table_free`,
`abapread_table_outdesc`, `abapread_table_transport_options`) searches one row, the first that fits, and takes it into a
work area or only reports where it is. `itab` is a functional operand position: a constructor expression such as
`VALUE t( … )` is read as a table that exists only for the statement. The order of the additions is free (`INTO wa`
before or behind the row's specification).

Not here: `ASSIGNING` and `REFERENCE INTO` (step 5), `USING KEY` and `WITH [TABLE] KEY keyname COMPONENTS` (step 7),
components named dynamically (`(name)`), which milestone 2 leaves out, and `READ TABLE … WHERE`, which is not among the
forms milestone 2 names.

**The row's specification.**

- **`INDEX idx`**: the row with line number `idx`, `idx` a numeric expression position of type `i` (`INDEX 1 - 2`,
  `INDEX lines( t )`). An `idx` of 0 or less or beyond the last row reads no row: `sy-subrc` 4, `sy-tabix` 0. Not for a
  hashed table, where it is a syntax error.
- **`FROM wa`**: the values of the primary key's components in `wa`, which is compatible with the row type (another
  data object is a syntax error), searched as `WITH TABLE KEY` searches them. A standard table with an empty primary
  key gives its first row, or `sy-subrc` 4 and `sy-tabix` 0 where it has none. `wa` is a functional operand position
  (`FROM VALUE r( k = 'b' )`).
- **`WITH TABLE KEY c1 = v1 …`**: every component of the primary key once, in any order; a missing, a doubled or another
  component is a syntax error, and so is any for an empty key. `table_line` is the component of a key that is the whole
  row. Each operand is a general expression position: it is converted to the type of its component before the search,
  and a conversion error ends the program with its runtime error (`CONVT_NO_NUMBER`, `CONVT_OVERFLOW`); an arithmetic
  expression is calculated in the calculation type of its operands and the component (`7 / 2` gives 4 for an `i`
  component). So `k = 'abcd'` finds the `c3` row `abc`, the text literal `'b '` finds the `string` row `b` but not `b `
  (the conversion to `string` drops the trailing blank), and `'12'` and `12` find the `n3` row `012`. The values then
  compare by value as the keys do ([tables.md](tables.md), "Table kinds and keys"): `decfloat34` 1.0 is found by
  `'1.00'`, 0 by `'-0'`.
- **`WITH KEY c1 = v1 … [BINARY SEARCH]`**, a free key: any components, each once (a doubled one is a syntax error), a
  component of a nested structure (`s-a`), a whole substructure (`s = VALUE …`), `table_line`, or a subfield `c+off(len)`
  or `c(len)` of a flat character-like component, compared as a field of its length. The operands are converted as for
  `WITH TABLE KEY`, to the type of the component or the subfield, and compared by value: an `f` component 0 is found by
  `'-0'`.

**The operands of an empty table.** The operands of `INDEX`, `WITH TABLE KEY` and `WITH KEY` are converted only where
the table has rows. An empty table is searched without converting them, so an operand that would end the program
with `CONVT_NO_NUMBER` or `CONVT_OVERFLOW` gives the result of a search without a row there: `READ TABLE t WITH KEY n =
'x'` of an empty table sets `sy-subrc` 4 and `sy-tabix` 0, of an empty sorted table by its key or an initial part of it,
and with `BINARY SEARCH`, 8 and 1. A table with rows converts every operand before the search, also one that the search
would compare with no row. An arithmetic expression is calculated either way, and its exception raised: `WITH KEY n =
2147483647 + 1` raises `CX_SY_ARITHMETIC_OVERFLOW` for an empty table too.

**The search.** The first row in the order of the table whose values fit is read: in a standard table the first one
from the top, in a sorted table the first one of an equal key, in a hashed table the only one. `sy-tabix` is its line
number, 0 in a hashed table; `sy-subrc` is 0. Without a row:

- **`INDEX`, a standard table by its key or by a free key, a hashed table**: the rows one by one from the first, or the
  hash where the key or free key gives every component of the primary key (other components of the free key are then
  compared on that one row). `sy-subrc` 4, `sy-tabix` 0.
- **A sorted table by its key**, also by `FROM wa`: a binary search. `sy-subrc` 4 and `sy-tabix` the line number of the
  first row whose key is greater, where the row would be inserted; `sy-subrc` 8 and `sy-tabix` the number of rows + 1
  where every key is smaller, also in an empty table.
- **A sorted table by a free key that gives an initial part of its primary key** (the first component of the key, the
  first two, …, or all of them, in any order in the statement): a binary search by that part for its first row, then the
  rows of that part one by one until one fits the other components of the free key too. Without a row:
  - no row has that part: as a sorted table by its key, `sy-subrc` 4 and the line number of the first greater row, or
    8 and the number of rows + 1;
  - the rows of that part are just the last row of the table: `sy-subrc` 8, `sy-tabix` the number of rows + 1;
  - otherwise `sy-subrc` 4, and `sy-tabix` the line number of the first row of that part where the part is the whole
    key, -1 where it is a shorter part.

  A free key that does not give the first key component is searched row by row, as in a standard table.
- **`BINARY SEARCH`**, on a standard table, by the components of the free key in the order of the statement: where the
  last row is smaller than the free key, `sy-subrc` 8 and `sy-tabix` the number of rows + 1. Otherwise the search
  starts on the whole table and halves it at its middle row, (first + last) / 2 counted from 0: where that row is
  smaller it goes on behind it, where it is not, in front of it, and an equal row is noted. The last equal row noted is
  read; without one `sy-subrc` is 4 and `sy-tabix` the line number of the row in front of which the search ended. On a
  table sorted by the free key this is the first row of the key, or where it would be inserted; on one that is not, it
  is what the search described meets (`BINARY SEARCH` for 1 in the rows 5 4 3 2 1 ends at row 1 with `sy-subrc` 4, for
  3 it gives 8, as the last row 1 is smaller). On a sorted table `BINARY SEARCH` is only valid with an initial part of
  the primary key, and changes nothing; on a hashed table it is a syntax error.

**The result.**

- **`INTO wa`**: the row, copied where `wa` is compatible with the row type, converted by the conversion rules
  otherwise (a row `{ab 1}` into a `c3` gives `ab`, an `i` 12 into a `c3` `12 `, a `string` into a `c3` its first three
  characters). A conversion error ends the program with its runtime error (`CONVT_NO_NUMBER`, `CONVT_OVERFLOW`); a work
  area that the row type does not convert to (a structure from a table of `i`, a table) is a syntax error. Without a
  row, `wa` keeps its value.
- **`COMPARING c1 c2 … | ALL FIELDS | NO FIELDS`**, behind `INTO wa` with `wa` compatible with the row type: the
  components named, a subfield or a substructure among them, or all of them, compared between the row found and `wa`
  before anything is taken. Where one differs `sy-subrc` is 2, otherwise 0; the row is taken either way. `NO FIELDS`
  compares nothing. Without a row `sy-subrc` stays 4 or 8 and nothing is compared.
- **`TRANSPORTING c1 c2 … | ALL FIELDS`**, behind `INTO wa` (and behind `COMPARING`) with `wa` compatible with the row
  type: only the components named are taken, each into the same component of `wa`, a subfield `c+off(len)` into the
  same characters of `wa`'s component; the rest of `wa` keeps its value. `ALL FIELDS` takes the whole row.
- **`TRANSPORTING NO FIELDS`**: only `sy-subrc` and `sy-tabix`. Behind `INTO wa` (an obsolete form the syntax check
  warns of) `wa` keeps its value.

`READ TABLE` also sets `sy-tfill` to the number of rows of the table and `sy-tleng` to the length of a row, as
`DESCRIBE TABLE` sets them, whether it finds a row or not ([tables.md](tables.md), "Table kinds and keys").

## The WHERE condition

`MODIFY … WHERE` and `DELETE … WHERE` (keyword documentation, `abapmodify_itab_multiple`, `abapdelete_itab_lines`)
change or delete every row a logical expression selects, in the order of the table. The expression is made of
relational expressions joined by `AND`, `OR`, `NOT` and parentheses, with the precedence of any logical expression
([comparison.md](comparison.md)); in each, the first operand is a component of the row (`table_line` the whole row,
`s-a` a component of a nested structure), and an operand in front of it that is not one (`2 = n`) is a syntax error.
The relational expressions are the comparisons, `BETWEEN` and the string operators such as `CP`, `IS [NOT] INITIAL` and
`[NOT] IN` a ranges table, which is read for each row ([comparison.md](comparison.md), "IN").

- **The comparison rules apply**, not a conversion to the component's type as in `WITH TABLE KEY`
  ([comparison.md](comparison.md)): `k = 'abcd'` does not select the `c3` row `abc`, which `WITH TABLE KEY k = 'abcd'`
  finds; the text literal `'a '` selects the `string` row `a`, the string literal `` `a ` `` the row `a `; an `i`
  component compares with `'2'` as with 2, and a text that is no number ends the program with `CONVT_NO_NUMBER`.
- **The other operands are evaluated once**, before any row: `DELETE t WHERE table_line = lines( t )` on the rows 3 2 1
  deletes the row 3 only. An arithmetic expression is calculated in its calculation type (`n > 1 + 1`).
- They are evaluated in the order below, after the work area of `MODIFY` and after `FROM` and `TO`, and all of them, whatever
  `AND` and `OR` decide, also where the table is empty or the interval has no row: `WHERE n = 1 AND n = l[ 9 ]` raises
  `CX_SY_ITAB_LINE_NOT_FOUND` where `l` has no row 9, with `sy-subrc` and the table as they were, and so does
  `DELETE t FROM 0 WHERE n = l[ 9 ]`, before 0 is checked as an index. `WHERE n = 1 / 0` raises `CX_SY_ZERODIVIDE` in an
  empty table too, an exception that can be caught.
- The order: the subfields of data objects first, then the other operands from left to right, the subfields of table
  expressions among them. So where `s+5(1)` is out of bounds, `n = 1 / 0 OR n = s+5(1)` raises
  `CX_SY_RANGE_OUT_OF_BOUNDS`, and `n = 1 / 0 OR n = l[ 9 ]` `CX_SY_ZERODIVIDE`. The table expressions in a calculation
  are read before it is calculated: `n = 1 / 0 + l[ 9 ]` raises `CX_SY_ITAB_LINE_NOT_FOUND`.
- A data object next to a calculation is converted to the calculation type for each row it is compared with: `n BETWEEN c
  AND 1 + 1` raises nothing in an empty table where `c` holds `x`, while `n = c + 1` raises
  `CX_SY_CONVERSION_NO_NUMBER`.
- What they give does not change while the statement runs: `MODIFY t FROM 7 TRANSPORTING table_line WHERE table_line =
  <f>` with `<f>` pointing at the first row changes every row equal to it.
- **The compiled form** takes the operands into variables before the first row, in `MODIFY` and `DELETE` only those that
  could change or raise an exception. An arithmetic expression is calculated into a Go variable in the calculation type
  of the whole comparison, the row's component included, and a subfield is cut out into one.

Not here: `IS BOUND` and `IS INSTANCE OF` (step 5), and a condition given dynamically, `WHERE (cond_syntax)`, which
milestone 2 leaves out.

## MODIFY

`MODIFY itab …` (keyword documentation, `abapmodify_itab`, `abapmodify_itab_single`, `abapmodify_itab_index`,
`abapmodify_itab_table_key`, `abapmodify_itab_multiple`) changes one row given by its line number or its primary key,
or the rows a `WHERE` condition selects. **`sy-tabix`** is never set; **`sy-subrc`** is 0 where a row was changed, 4
where none was.

**`MODIFY itab FROM wa INDEX idx [TRANSPORTING c1 c2 …]`** (`INDEX idx` may also stand in front of `FROM wa`), a
standard or a sorted table, a hashed one is a syntax error: row `idx` takes `wa`. `idx` is a numeric expression position
of type `i` (`INDEX 1 + 1`); an `idx` beyond the last row changes nothing, `sy-subrc` 4, and one of 0 or less ends the
program with `TABLE_INVALID_INDEX`.

- **Without `TRANSPORTING`** the whole row is taken. Into a standard table `wa` is converted to the row type where it is
  not compatible, as `APPEND` converts it ([The rows of a statement](#the-rows-of-a-statement)): a `c3` holding `12`
  gives an `i` row 12, an `i` 42 a `c3` row `42 `, a `c3` a row of a flat structure through its first fragment, and a
  conversion error ends the program (`CONVT_NO_NUMBER`); a work area the row type does not convert to (a structure into
  a table of `i`) is a syntax error. An arithmetic expression is calculated in the calculation type of the row type
  (`FROM 7 / 2` gives 4 into a table of `i`); an exception of the calculation is raised before the row changes and can
  be caught. `idx` is converted to `i` first, in an empty table too: `MODIFY t INDEX 'x' FROM 1` ends the program with
  `CONVT_NO_NUMBER` whether `t` has rows or not, before anything happens to `wa`. `wa` is converted only where row `idx`
  exists: an `idx` beyond the last row gives `sy-subrc` 4 and one of 0 or less `TABLE_INVALID_INDEX` whatever `wa`
  holds, so `MODIFY t INDEX 1 FROM 'x'` of an empty table of `i` changes nothing, while an arithmetic expression is
  calculated in any case. Into a sorted table `wa` is to be compatible with the row type; another data object is a
  syntax error.
- **`TRANSPORTING c1 c2 …`** takes only the components named, each into the same component of the row: a component of
  a nested structure (`s-a`), a whole substructure (`s`), `table_line`, or a subfield `c+off(len)` into the same
  characters of the row's component; the rest of the row keeps its value. `wa` is then to be compatible with the row
  type, another data object is a syntax error.
- **The primary key of a sorted table** (and of a hashed one, by `TABLE` or `WHERE`) cannot change: a component of it
  named after `TRANSPORTING` is a syntax error, and a whole row whose key differs from the row's ends the program with
  `ITAB_ACTIVE_KEY_VIOLATION`, the row unchanged, also where the new key would keep the order (`b` into `bb` between `b`
  and `c`). A key component given the value it holds is no change. A standard table's key may change.

**`MODIFY TABLE itab FROM wa [TRANSPORTING c1 c2 …]`**: the row whose primary key equals that of `wa`, searched as `READ
TABLE … FROM wa` searches it ([READ TABLE](#read-table)), takes `wa` as above: the first row of that key in a standard
and a sorted table, the row of that key in a hashed table, the first row in a standard table with an empty key. Where
there is none `sy-subrc` is 4. A key whose components are all initial is searched as any other: the row with the initial
key is changed. `wa` is to be compatible with the row type (another data object is a syntax error), in a functional
operand position: `VALUE #( … )` and `VALUE r( … )` are taken. As the key of the row found equals that of `wa`, the row
keeps its key and its place.

**`MODIFY itab FROM wa TRANSPORTING c1 c2 … WHERE log_exp`**: every row the condition selects ([The WHERE
condition](#the-where-condition)) takes the components named from `wa`, in every kind of table; `sy-subrc` 4 where it
selects none, also in an empty table, whose condition is then never evaluated: `WHERE n = 'x'` with an `i` component
`n` ends the program with `CONVT_NO_NUMBER` only where the table has rows. `TRANSPORTING` is required with `WHERE`, `INDEX` and `WHERE` together are a
syntax error, and so is a component of the primary key of a sorted or hashed table after `TRANSPORTING`. `wa` is
compatible with the row type.

## DELETE

`DELETE …` (keyword documentation, `abapdelete_itab`, `abapdelete_itab_line`, `abapdelete_itab_index`,
`abapdelete_itab_key`, `abapdelete_itab_lines`, `abapdelete_duplicates`) deletes one row given by its line number or its
primary key, the rows of an interval or of a `WHERE` condition, or adjacent duplicates. The rows behind a deleted row
move up; the order of the rest, that of a hashed table too, stays as it was. **`sy-tabix`** is never set;
**`sy-subrc`** is 0 where a row was deleted, 4 where none was.

**`DELETE itab INDEX idx`**, a standard or a sorted table, a hashed one is a syntax error: row `idx` is deleted, `idx` a
numeric expression position of type `i` (`INDEX lines( t )`, `INDEX 1 + 1`). An `idx` beyond the last row deletes
nothing, `sy-subrc` 4; one of 0 or less ends the program with `TABLE_INVALID_INDEX`. Unlike the operands of `READ
TABLE` ([READ TABLE](#read-table), "The operands of an empty table"), `idx` is converted to `i` in an empty table too:
`DELETE t INDEX 'x'` ends the program with `CONVT_NO_NUMBER` whether `t` has rows or not, and so do `FROM 'x'` and
`TO 'x'` of an interval.

**`DELETE TABLE itab FROM wa`**: the row of the primary key of `wa`, searched as `READ TABLE … FROM wa` searches it,
is deleted: the first row of that key in a standard and a sorted table, the first row of a standard table with an empty
key; only the key components of `wa` count. `wa` is compatible with the row type (another data object is a syntax
error), in a functional operand position (`FROM VALUE r( k = 'b' )`, `FROM 1` for a table of `i`). A key whose
components are all initial is searched as any other.

**`DELETE TABLE itab WITH TABLE KEY c1 = v1 …`**: every component of the primary key once, in any order; a missing or
another component is a syntax error, and so is any for an empty key. Each operand is converted to the type of its
component and the row searched as `READ TABLE … WITH TABLE KEY` searches it: `k = 'abcd'` deletes the `c3` row `abc`,
`n = '2'` the `i` row 2, `` k = `a ` `` the `string` row `a ` and not `a`. For `table_line`, the component of a key that
is the whole row, the operand is to be compatible with the row type: `table_line = '2'` for a table of `i` is a syntax
error, `table_line = 2` and `table_line = 1 + 1` are not. The operands are converted before the search, in an empty
table too, unlike those of `READ TABLE … WITH TABLE KEY`: `n = 'x'` for an `i` component ends the program with
`CONVT_NO_NUMBER` in an empty standard, sorted or hashed table, and in one with rows also where the search would not
reach a row (a sorted table without the first component's value, a hashed table without the key).

**`DELETE itab [FROM idx1] [TO idx2] [STEP n] [WHERE log_exp]`**, at least one of them: the rows from row `idx1`, or the
first, up to row `idx2`, or the last where `idx2` is greater or absent, every `n`-th from the first of them, that the
condition selects ([The WHERE condition](#the-where-condition)), or all of them without one. `idx1`, `idx2` and `n` are
numeric expression positions of type `i`.

- `FROM` and `TO` are for a standard or a sorted table, a syntax error for a hashed one; `STEP` and `WHERE` are for
  every kind (`STEP 2` of a hashed table deletes the first, the third, … row of its order).
- An `idx1` beyond the last row, or greater than `idx2`, deletes nothing, `sy-subrc` 4.
- An `idx1` or `idx2` of 0 or less ends the program with `TABLE_INVALID_INDEX`, also with `WHERE` and where `idx1`
  is beyond the last row (`FROM 6 TO 0`), unlike the same additions of `LOOP`.
- `STEP n` takes rows `idx1`, `idx1 + n`, `idx1 + 2n`, … (`STEP 2` of 1 2 3 4 5 deletes 1, 3 and 5, `FROM 2 STEP 2`
  deletes 2 and 4, `STEP 9` the first row only). An `n` of 0 or less ends the program with `ITAB_ILLEGAL_STEP_SIZE`,
  also where no row is in the interval; a constant `n` of 0 or less, or an arithmetic expression, is a syntax error, and
  so is `STEP` together with `WHERE`.
- With `WHERE`, the condition is applied to the rows of the interval (`FROM 2 WHERE table_line > 3` on 5 4 3 2 1
  deletes 4), row by row: an empty table never evaluates it, so `WHERE n = 'x'` with an `i` component `n` ends the
  program with `CONVT_NO_NUMBER` only where the table has rows.

**`DELETE ADJACENT DUPLICATES FROM itab [COMPARING c1 c2 … | ALL FIELDS]`**: of each run of rows next to each other in
the order of the table whose compared components are equal, every row but the first is deleted. The table is not sorted
first: 1 1 2 2 2 1 gives 1 2 1.

- **Compared** are the components named after `COMPARING`, in any order (a component of a nested structure, a subfield
  `c+off(len)` as a field of its length, `table_line` as the whole row; a name that is no component is a syntax error),
  the whole row for `ALL FIELDS`, and without `COMPARING` the components of the primary key: of a sorted table with a
  unique key, or a hashed table, no row is then deleted.
- **A standard table with an empty primary key** compares the whole row where the row type is elementary (1 1 2 of a
  table of `i` with an empty key gives 1 2), and deletes no row where it is a structure, also where the default key of
  a row of numeric components only is empty.
- The components compare as the keys do ([tables.md](tables.md), "Table kinds and keys"): `a` and `a ` are two values
  of a `string`, numbers by their value.

## LOOP AT

`LOOP AT itab result [FROM idx1] [TO idx2] [STEP n] [WHERE log_exp]. … ENDLOOP.` (keyword documentation,
`abaploop_at_itab`, `abaploop_at_itab_result`, `abaploop_at_itab_cond`, `abenitab_loop_change`) runs the body once for
each row it reads, one after the other. The additions after `itab` may stand in any order. `itab` is a functional
operand position: a constructor expression such as `VALUE t( … )` is read as a table that exists only for the loop.

Not here: `ASSIGNING` and `REFERENCE INTO` (step 5), `USING KEY` (step 7), `AT … ENDAT` and `GROUP BY` (step 8), and a
condition given dynamically, `WHERE (cond_syntax)`, which milestone 2 leaves out.

**The result.**

- **`INTO wa`**: each row is taken into `wa` as the pass starts, as `READ TABLE … INTO wa` takes it
  ([READ TABLE](#read-table)): copied where `wa` is compatible with the row type, converted otherwise (an `i` row 5 into
  a `c3` gives ` 5 `, a `string` row `abcd` `abc`, a row `{a 1}` of a flat structure `a  `). A conversion error ends the
  program with its runtime error (`CONVT_NO_NUMBER`); a work area the row type does not convert to (a structure from a
  table of `i`) is a syntax error. `wa` is a copy: changing it changes no row. Behind the loop `wa` holds what the body
  left in it, the last row read where the body does not change it; without a pass it keeps its value.
- **`TRANSPORTING NO FIELDS`**, only together with `WHERE` (without it a syntax error): no row is taken; the body sees
  `sy-tabix`.

**The order.** A standard and a sorted table are read by ascending line number, and `sy-tabix` is the line number of
the row in each pass. A hashed table is read in the order of its rows ([tables.md](tables.md), "Table kinds and
keys"), and `sy-tabix` is 0.

**`FROM idx1` and `TO idx2`**, numeric expression positions of type `i`, for a standard or a sorted table; for a
hashed table they are a syntax error. The loop reads the rows from row `idx1` up to row `idx2`:

- an `idx1` of 0 or less starts at row 1, an `idx2` beyond the last row stops at the last row;
- an `idx1` beyond the last row, an `idx2` of 0 or less, or an `idx2` smaller than `idx1` reads no row. Unlike the
  same additions of `APPEND`, `INSERT` and `DELETE`, no index ends the program.
- `idx1` is evaluated once, as the loop starts; `idx2` before every pass, so changing it in the body moves the end
  (`x = 3. LOOP AT t INTO w TO x. x = 1. ENDLOOP.` passes once).

**`STEP n`**, a numeric expression position of type `i` (`STEP 1 + 1` too), for every kind of table, evaluated once:

- `n` greater than 0 reads every `n`-th row of the interval from its first row: `STEP 2` of 1 2 3 4 5 reads 1, 3 and 5,
  `STEP 9` the first row only.
- `n` less than 0 reads the interval backwards, every `|n|`-th row from its last one: `STEP -2` reads 5, 3 and 1; a
  hashed table is read in the reverse of its order. `idx1` is then the upper end of the interval and `idx2` the lower
  one, each clamped as the other is forwards: the loop starts at row `idx1`, or the last row where `idx1` is greater or
  absent, and stops at row `idx2`, or row 1 where `idx2` is 0 or less or absent. An `idx1` of 0 or less, an `idx2`
  beyond the last row, or an `idx1` smaller than `idx2` reads no row (`FROM 3 TO 1 STEP -1` reads 3 2 1, `FROM 9 STEP
  -1` of five rows 5 4 3 2 1, `TO 9 STEP -1` none, `FROM 1 TO 3 STEP -1` none).
- A constant 0 is a syntax error; a 0 at run time ends the program with `ITAB_ILLEGAL_STEP_SIZE`, also where the table
  has no row or the interval none. With `WHERE` only 1 and -1 are allowed: another constant is a syntax error, another
  value at run time ends the program with `ITAB_ILLEGAL_STEP_SIZE`.

**`WHERE log_exp`**, for every kind of table: the rows the condition selects, by the rules of [The WHERE
condition](#the-where-condition), among the rows `FROM`, `TO` and `STEP` give. Its operands are evaluated once, as the
loop starts: `LOOP AT t INTO w WHERE n > w-n` compares with `w-n` as it was before the loop, whatever the passes put
into `w`. The rows themselves are tested one by one as the loop reaches them, so a row appended in the body that the
condition selects is read, and a comparison that ends the program (`n = 'x'`, `CONVT_NO_NUMBER`) does so only where
the table has a row to test.

**Behind `ENDLOOP`.** The loop does not set `sy-subrc` as it starts. Behind `ENDLOOP` `sy-subrc` is 0 where the body ran
at least once and 4 otherwise, whatever the body set it to, and `sy-tabix` has the value it had before the loop. `EXIT`
leaves the loop, `CONTINUE` goes on with the next row; a nested `LOOP`, also over the same table, runs on its own.

**Changing the table in the loop.** The loop keeps the position of its current row in the order it reads, and the
next row it reads is the one at that position plus `n` (minus `|n|` backwards), in the rows the table holds then:

- A row inserted at or in front of the current row raises the position by one: inserted in front of row 2 in the
  pass of row 2, the next pass reads the old row 3 as row 4. A row inserted behind it is read by a forward loop, so a
  loop that appends a row in every pass does not end.
- A row deleted in front of the current row lowers the position by one. Deleting the current row does so in a
  forward loop, so that the next pass reads the row that moved up into its place (`LOOP AT t INTO w. DELETE t INDEX
  sy-tabix. ENDLOOP.` reads every row as row 1 and leaves `t` empty), and keeps the position in a backward loop, so
  that the next pass reads the row in front (`STEP -1` reads 3 2 1 and leaves `t` empty). A row deleted behind the
  current row is not read any more by a forward loop.
- `TO idx2` is compared with the position, so a loop that deletes rows may read more rows than `idx2 - idx1 + 1`
  (`FROM 1 TO 2` deleting its current row reads all four rows of 1 2 3 4).
- A hashed table counts the position in its order in the same way; `INSERT … INTO TABLE` puts a row where it belongs
  ([INSERT](#insert)), which in a sorted table may be in front of the current row.
- The whole table replaced in the body, by `CLEAR`, `FREE`, a move into it, `SORT` or `DELETE … WHERE`, does not end
  a `LOOP … INTO` or `… TRANSPORTING NO FIELDS`: it goes on from the position of its current row in the rows the table
  holds then. `CLEAR t` ends it (no row behind position 1), a move of the rows 7 8 9 in the pass of row 1 reads 8 and
  9 next, `SORT t BY table_line DESCENDING` of 1 2 3 in the first pass reads 2 and then 1. The syntax check warns of
  these statements. A loop with `ASSIGNING` or `REFERENCE INTO` ends the program with `TABLE_FREE_IN_LOOP` instead
  (step 5).

**The short forms**, inside a `LOOP` over the same table, for a standard or a sorted table (over a hashed table they are
syntax errors, as they work on a line number); each works on the current row of the innermost `LOOP` over the table:

- **`MODIFY itab FROM wa [TRANSPORTING c1 c2 …]`**: the current row takes `wa` as `MODIFY itab FROM wa INDEX` gives it
  to the row of its line number ([MODIFY](#modify)), with the same conversions and the same runtime errors
  (`ITAB_ACTIVE_KEY_VIOLATION` for a change of the key of a sorted table).
- **`DELETE itab`**: the current row is deleted, as by `DELETE itab INDEX sy-tabix`, and the position changes as above.
- **`INSERT line_spec INTO itab`**: the rows go in front of the current row, as `INSERT … INTO itab INDEX` puts them
  ([INSERT](#insert)), and the position rises by one per row; into a sorted table they have to keep its order.

Outside a `LOOP` over the table, `MODIFY itab FROM wa` and `DELETE itab` end the program with `TABLE_ILLEGAL_STATEMENT`.
What a short form does after the current row was deleted in the same pass is not specified.

## SORT

`SORT itab [STABLE] [ASCENDING|DESCENDING] [BY comp1 [ASCENDING|DESCENDING] comp2 [ASCENDING|DESCENDING] …]`
(keyword documentation, `abapsort_itab`, `abenitab_components`) puts the rows of a standard table in a new order of
its index, and those of a hashed table in a new order of the table, the one a later `LOOP` reads them in and that rows
inserted later are appended to ([tables.md](tables.md), "Table kinds and keys"). The rows themselves stay as they are:
no row is copied, converted or deleted.

Not here: `AS TEXT` and `SET LOCALE`, which milestone 2 leaves out; the dynamic forms `BY (name)`, `BY (otab)` and
`BY expr`; components of reference types, which have no order and are refused ([references.md](references.md), "No
order of references"); the secondary indexes, which `SORT` leaves as they are (step 7).

**The sort key.**

- **Without `BY`** the table is sorted by its primary key, its components in the order of the key: the components
  named in the declaration, the whole row for `table_line`, and for the default key the character-like and byte-like
  components of a structured row in their order in the row, the whole row of an elementary one. A standard table
  with an empty primary key is not sorted, and neither is one whose default key is empty because its row has numeric
  components only.
- **`BY comp1 comp2 …`** sorts by the components named, in this order of priority, whatever the primary key. A
  component is a component of the row, of a nested structure (`s-a`), `table_line` for the whole row, also next to
  other components, or a subfield `comp+off(len)` of a flat character-like component with numbers as offset and length,
  compared as a field of its length. A component may be named more than once, and parts may overlap; a component
  named again adds nothing to the order, as rows it would tell apart are told apart by its first naming. A name that is no component, a subfield of a component
  that is not flat and character-like, and a subfield beyond its component are syntax errors. Components of any type
  can be named, structures and tables included.
- **The direction**: `ASCENDING`, or nothing, behind `itab` sorts every component of the key ascending, `DESCENDING`
  descending; `ASCENDING` or `DESCENDING` behind a component of `BY` sets the direction of that component alone.

**The order.** Two rows are compared component by component of the sort key, each pair of components by the
comparison of two operands of their type ([comparison.md](comparison.md)), the first that differs decides:

- text of the types `c`, `n`, `d` and `t` by its code units, so `c` values that differ in trailing blanks only are
  equal; a `string` by its code units, shorter first where one is the start of the other, so `a` comes in front of
  `a ` (`a` and a blank); upper case letters in front of lower case ones (`B` in front of `a`), and characters by
  their UTF-16 code units, not by a language (`z` in front of `ä`, and a character outside the Basic Multilingual Plane
  in front of `～` U+FF5E);
- bytes byte by byte, numbers by their values (`decfloat34` 1.0, 1.00 and 1 are equal, and so are 0 and -0);
- structures component by component, tables by the rules of [comparison.md](comparison.md), "Internal tables": the
  table with fewer rows first, then row by row.

**Rows of an equal sort key.** The keyword documentation leaves their order open without `STABLE`: it may differ by
platform and from one `SORT` to the next. abap2go keeps them in the order they had before the statement, with and
without `STABLE`, also for `DESCENDING`: `SORT t BY k DESCENDING` of `{b 1} {a 2} {b 3}` gives `{b 1} {b 3} {a 2}`.
So `SORT … BY a` followed by `DELETE ADJACENT DUPLICATES … COMPARING a` keeps, of each value of `a`, the row that came
first, and sorting a table again by the same key changes nothing.

**Table kinds.** A standard and a hashed table are sorted; a sorted table is a syntax error, with and without `BY`.
After `SORT` of a hashed table its key finds each row as before, and a row inserted afterwards is appended behind the
last row of the new order.

`SORT` sets neither `sy-subrc` nor `sy-tabix`. Inside a `LOOP` over the table it does not end the loop, which goes on
from the position of its current row in the new order ([LOOP AT](#loop-at), "Changing the table in the loop").

## Table functions

`lines( itab )`, `line_exists( itab[ … ] )` and `line_index( itab[ … ] )` (keyword documentation,
`abenitab_functions`, `abendescriptive_functions_table`, `abenline_exists_function`, `abenline_index_function`,
`abentable_exp_itab_line`). Neither function sets `sy-subrc` or `sy-tabix`.

Not here: table expressions in other positions and chained ones ([table_expressions.md](table_expressions.md)), `KEY` with a secondary key (step 7),
components and keys named dynamically, which milestone 2 leaves out, and mesh paths.

**`lines( itab )`** is the number of rows of the table, of type `i`, for every kind. `itab` is a functional operand
position: a constructor expression such as `VALUE t( … )` is a table that exists only for the call. An argument that
is no internal table is a syntax error. `lines( )` stands where a number of type `i` may stand, in a calculation too:
`lines( t ) / 2` of three rows is 2, calculated in `i`.

**The row of `line_exists( )` and `line_index( )`** is specified in `itab[ … ]` in one of these forms:

- **a line number `idx`**, or **`KEY primary_key INDEX idx`**, for `line_exists( )` only: the row of that line number,
  as `READ TABLE … INDEX` reads it ([READ TABLE](#read-table)); `idx` is a numeric expression position of type `i`, so
  `t[ '2' ]` takes the text as the number 2. An `idx` of 0 or less or beyond the last row gives no row. In a hashed
  table, and in `line_index( )`, the form is a syntax error.
- **a free key `c1 = v1 …`**: the search of `READ TABLE … WITH KEY` without `BINARY SEARCH`, with the same components
  (components of nested structures, `table_line`, subfields), the same conversions of the operands and the same
  comparison by value: the first row in the order of the table that fits, in a sorted table by a binary search where the
  free key gives an initial part of the key, in a hashed table by the hash where it gives the whole key.
- **`KEY primary_key [COMPONENTS] c1 = v1 …`** and **`TABLE KEY primary_key [COMPONENTS] c1 = v1 …`**: inside these two
  functions both are a free key that names the key, searched as a free key without the name. The name only restricts
  the components: for a sorted key they give an initial part of it, for a hashed key all of its components, and other
  components may follow in both; for the key of a standard table, also an empty one, any components. So `TABLE KEY`
  takes a part of a sorted key and components beyond the key here. A component missing from that part, `TABLE KEY`
  without a key name and the name of a key the table does not have are syntax errors.

A component named twice, a name that is no component, and an operand that cannot be converted to its component (a
number for a `table_line` that is a table) are syntax errors.

**The operands.** Each operand is evaluated before the search, an arithmetic expression calculated in the calculation
type of its operands and the component, and an exception of the calculation is raised on an empty table too:
`t[ table_line = 1 / 0 ]` raises `CX_SY_ZERODIVIDE`. The operands are then converted to the types of their components,
and a line number to `i`, as `READ TABLE` converts them and with the same runtime errors (`CONVT_NO_NUMBER`,
`CONVT_OVERFLOW`), and as there only where the table has rows ([READ TABLE](#read-table), "The operands of an empty
table"): on an empty table the function finds no row without converting anything, so `line_exists( t[ table_line = 'x' ] )` of an empty table of `i` is false, while on a table with rows it ends
the program with `CONVT_NO_NUMBER`, also where the search would compare that component with no row.

**`line_exists( … )`** is a predicate function: true where the row exists, false otherwise. It is a logical expression
of its own, with `NOT`, `AND` and `OR` like any other.

**`line_index( … )`** is the line number of the row found, of type `i`: in the primary index for a standard and a sorted
table, -1 for a hashed table; 0 where no row is found, also in a sorted table, where `READ TABLE` would set `sy-tabix`
to the line number the row would be inserted at. In a string template it is an embedded expression and the value of a
format option as the other numeric functions are ([templates.md](templates.md)); it is no operand of `&&`. As the first row that fits is found, a standard table gives the first
of several equal rows, and a sorted table searched by a part of its key and other components the first row of that part
that fits all of them.
