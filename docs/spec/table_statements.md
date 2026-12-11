# The statements on internal tables

The statements that put rows into an internal table, take them out, read and change them: `APPEND`, `INSERT`,
`COLLECT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP AT` and `SORT`, a section each, specified one by one with step 4
of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)). The table
kinds, keys, moves and comparisons are in [tables.md](tables.md), "Table kinds and keys"; the rules of the bootstrap
subset in [tables.md](tables.md), "Internal tables", are a part of these and stay valid.

Not here: `USING KEY` and the secondary keys (step 7, `spec/secondary_keys.md`), the result additions `ASSIGNING` and
`REFERENCE INTO` (step 5, `spec/references.md`), and `INSERT … INTO itab` without `INDEX` inside a `LOOP` (with `LOOP
AT`). A unique secondary key that a row would give a duplicate raises `CX_SY_ITAB_DUPLICATE_KEY` for a single row and
ends the program for a block; that comes with the secondary keys.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`itab_insert.tsv`](../../runtime/go/abap/testdata/itab_insert.tsv) | 132 | `APPEND` and `INSERT` of a work area, an expression, `INITIAL LINE` and `LINES OF` with `FROM`, `TO` and `STEP`, into standard tables with an empty and the default key, sorted tables with a unique and a non-unique key and hashed tables; `APPEND … SORTED BY`; `INSERT` by the key and by the line number: rows in order, out of order, equal keys, duplicates, conversions of the row and their errors, indexes of 0, -1 and beyond the last row, empty blocks, a table appended or inserted into itself, a table of tables, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_collect.tsv`](../../runtime/go/abap/testdata/itab_collect.tsv) | 85 | `COLLECT` into standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key and hashed tables: a new key at the start, in the middle and at the end, an existing key, the first of several rows of a key, keys that differ in case or in a trailing blank of a `string`, a key of numeric components, rows of every numeric type and a nested structure, sums at the limits of each type and beyond them, a sum that overflows behind and in front of another component, literals and constructor expressions as the work area, the syntax errors of non-numeric components and of incompatible work areas, and `sy-subrc` and `sy-tabix` afterwards |
| [`itab_read.tsv`](../../runtime/go/abap/testdata/itab_read.tsv) | 231 | `READ TABLE` by `INDEX` (0, -1, beyond the last row, an expression), `FROM wa`, `WITH TABLE KEY` and `WITH KEY`, with and without `BINARY SEARCH`, on standard tables with an empty, the default and an explicit key, sorted tables with a unique and a non-unique key of one and of two components and hashed tables: the first, a middle and the last row, an empty table, duplicates, keys that differ in case or in a trailing blank, operands converted to the component (also to `n`, `decfloat34`, `f`, and errors), arithmetic expressions, components of nested structures and subfields, free keys that give the primary key, a part of it and more, `BINARY SEARCH` on sorted and on unsorted rows, `INTO` a converted work area, `COMPARING` and `TRANSPORTING` in every form, `TRANSPORTING NO FIELDS`, the syntax errors of the forms, and `sy-subrc` and `sy-tabix` afterwards |

The cells run on the generic path (`runtime/go/abap/itab_insert_test.go`, `itab_collect_test.go`,
`itab_read_test.go`); end to end they wait for the compiler to compile these statements (`test/cells/tables.ts`,
`itabInsert`, `itabCollect`, `itabRead`).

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

A unique secondary key that a new row would give a duplicate ends the program; that comes with the secondary keys.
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
`DESCRIBE TABLE` sets them ([tables.md](tables.md), "Table kinds and keys").
