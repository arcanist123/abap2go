# Control levels and groups

The control levels of a `LOOP` over an internal table: `AT FIRST`, `AT LAST`, `AT NEW comp`, `AT END OF comp` and `SUM`;
and its groups: `LOOP AT … GROUP BY` and `LOOP AT GROUP`. Specified with step 8 of milestone 2
([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)), from the keyword
documentation (`abapat_itab`, `abapendat`, `abapsum`, `abaploop_at_itab_group_by` with `_key` and `_binding`,
`abaploop_at_group`).
The `LOOP` itself is in [table_statements.md](table_statements.md), "LOOP AT", one by a secondary key in
[secondary_keys.md](secondary_keys.md).

`FOR GROUPS` and `FOR … IN GROUP` are in [constructors.md](constructors.md), "FOR". Outside the milestone: a component named dynamically, `AT NEW (name)`, the obsolete
`AT NEW <fs>`, and groups in an order `AS TEXT` or of references.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`control_level.tsv`](../../runtime/go/abap/testdata/control_level.tsv) | 421 | the four levels, alone and together, on standard, sorted and hashed tables and by secondary keys; what the work area holds in a block, for components of every type, nested structures, tables and references; elementary rows; subfields; `SUM` in every level and outside of them, for every numeric type and beyond its range; `FROM`, `TO` and `WHERE`; work areas changed in the loop and in a block; `EXIT`, `CONTINUE` and `CHECK` in a block; nested blocks and loops; `ASSIGNING`, `REFERENCE INTO` and `TRANSPORTING NO FIELDS`; rows inserted, changed and deleted in the loop; the syntax errors |
| [`group_by.tsv`](../../runtime/go/abap/testdata/group_by.tsv) | 532 | `LOOP AT … GROUP BY` over standard, sorted and hashed tables and by secondary keys, with `FROM`, `TO`, `STEP` and `WHERE`; keys of every type, structured ones, `GROUP SIZE` and `GROUP INDEX`, calculations, texts, functions and table expressions; `ASCENDING` and `DESCENDING`; the representative and the key binding with `INTO`, `ASSIGNING` and `REFERENCE INTO`, and targets of other types; `WITHOUT MEMBERS`; `LOOP AT GROUP` with every target and `WHERE`; groups of groups; what the targets, `sy-subrc` and `sy-tabix` hold in the loop and behind it, also after `EXIT` and an exception; changes of the rows, the table and the targets in the loop; the syntax errors |

The cells of `control_level.tsv` run on the generic path (`runtime/go/abap/table_level.go`): all 389 that are no syntax
error pass. End to end
as compiled programs (`runtime/go/abap/typed_level.go`) 378 cells run and pass. The other 11 hold a `VALUE` or `NEW`
expression, which the compiler does not compile yet; `test/control_levels.test.ts` has levels over references without
them.

Those of `group_by.tsv` run on the generic path (`runtime/go/abap/table_group.go`): of the 532, 90 are syntax errors and 8
out of scope, and the other 434 pass. End to end as compiled programs (`runtime/go/abap/typed_group.go`) 427 cells run
and pass. Of the other 7, 3 hold a `VALUE` or `NEW` expression, and 4 have a calculation with type `p` as the key of a
`DATA(k)`, which the compiler refuses. `test/groups.test.ts` has what the cells do not reach: groups in methods, `RETURN`
and exceptions out of them, and references as keys.

## The levels

`AT … ENDAT` stands in a `LOOP` over an internal table, in any place of its body, also inside an `IF`, a `DO` or the block
of another `AT`, and belongs to the innermost `LOOP`. Its block runs as often as control reaches it while its condition
holds:

| Statement | The block runs where the current row |
|---|---|
| `AT FIRST` | is the first row of the table |
| `AT LAST` | is the last row of the table |
| `AT NEW comp` | is the first row, or has another key of the level than the row in front of it |
| `AT END OF comp` | is the last row, or has another key of the level than the row behind it |

- **The key of a level** is every component of the row from the first one up to and including `comp`, whatever keys the
  table has: with the components `a`, `b` and `n`, a new `a` is a new `b` too. Of a nested structure `s`, `s` takes the
  whole of it and `s-a` the part up to `a`. `table_line` is the whole row, and the only component of an elementary row.
- **A subfield** `comp+off(len)` of a component of type `c`, `n`, `d`, `t` or `x` ends the key behind its last character
  or byte: `a+1(1)` takes the first two characters of `a`. Without a length it goes to the end of the component.
- **The rows** are those of the table in the order the loop runs in, that of the key behind `USING KEY`. Rows that
  `FROM`, `TO` or `WHERE` leave out count as the row in front or behind like the others: `FROM 2` never runs the block of
  `AT FIRST`, and runs that of `AT NEW` in its first pass only where row 2 starts a level. The table need not be
  sorted: a key that comes back later starts a new level.
- **Keys compare** as the components of table keys do ([storage.md](storage.md), "Comparing keys"): `a` and `a ` are two
  values of a `string`, 1.0 and 1.00 one of a decimal floating point type. Tables compare row by row, references by
  what they point at.
- The values compared are those the table holds when control reaches the `AT`, also where the loop changed them, and
  never those of the work area.

`AT`, `ENDAT` and `SUM` leave `sy-subrc` and `sy-tabix` as they are.

**Syntax errors**: an `AT NEW` or `AT END OF` outside a `LOOP`; any `AT` in a `LOOP` with `STEP`, `STEP 1` included; a
work area that is not compatible with the row type; a name that is no component of the row (the names are those of
the row type, also where the work area has others); a subfield of a `string`, an `xstring` or a number, of length 0 or
beyond the component.

## The work area

In a `LOOP … INTO wa` the block of an `AT` sees `wa` changed:
- The components of the key of the level keep what `wa` holds. That is the value of the row, unless the loop has
  written into `wa` before.
- Behind the key every component of type `c`, `n`, `d` or `t` has an asterisk in each place, every other one its
  initial value, an `x`, a `string`, a table and a reference among them. Nested structures go component by component. A
  component whose subfield ends the key is filled from there on: `a+0(1)` of `ax` gives `a*`, and an `x` zero bytes.
- At `AT FIRST` and `AT LAST` there is no key, so that holds for the whole of `wa`, an elementary one included.

`ENDAT` behind a block that ran puts the current row of the table into `wa`, whatever the block wrote into it. Behind a
block that did not run `wa` keeps its value, changes made before the `AT` included. A block left by `EXIT`, `CONTINUE` or
`CHECK` does not reach its `ENDAT`: behind the loop `wa` still holds the asterisks.

With `ASSIGNING`, `REFERENCE INTO` and `TRANSPORTING NO FIELDS` the levels are the same, and no row changes.

## SUM

`SUM` puts sums into the numeric components (`i`, `int8`, `b`, `s`, `p`, `f`, `decfloat16`, `decfloat34`) of the work area
of the innermost `LOOP`, those of nested structures included. The others keep their values.

| Where | Components | Rows |
|---|---|---|
| `AT NEW comp`, `AT END OF comp` | behind the key of the level | those of the level |
| `AT FIRST`, `AT LAST` | all, also an elementary work area | all rows of the table |
| in no level | all; an elementary work area keeps its value | all rows of the table |

- Rows that `FROM`, `TO` or `WHERE` leave out are added like the others.
- **The rows of a level** are found by the key that `wa` holds: from the current row back as long as the row in front
  has that key, and from there on as long as the rows have it. A block that changes the key in `wa` so changes the
  sum, down to 0 where the row it starts at does not have the key.
- **The level** is that of the `AT` whose block was entered last in this loop. The `ENDAT` of a block that ran ends it:
  a `SUM` behind it adds all rows, also where that `AT` is inside the block of another one. An inner block that did not
  run changes nothing, nor does another `LOOP` inside the block. A `CONTINUE` out of a block leaves the loop in its level
  until the next `AT` or `ENDAT` that runs.
- **The additions** are those of `COLLECT` ([table_statements.md](table_statements.md), "The sums"): starting with 0, row
  by row and in a row component by component, each in the type of its component. A sum beyond that type raises
  `CX_SY_ARITHMETIC_OVERFLOW` and stops there: `wa` holds the sums so far, and the component itself what `COLLECT` would
  leave in it.
- In a `LOOP … TRANSPORTING NO FIELDS` it has no effect.

**A table among the components** behind the key ends the program with `ITAB_NON_NUMERIC_COMPONENT`, also in no level; in
front of the end of the key it does not matter. A `SUM` outside a `LOOP` ends the program with `SUM_NO_INTERNAL_TABLE`.

**Syntax errors**: `SUM` in a `LOOP … ASSIGNING`, in a `LOOP … INTO <fs>`, in a `LOOP … REFERENCE INTO`, and with a work area
that is not compatible with the row type.

## Changes of the table in the loop

The keyword documentation advises against them. The conditions, `ENDAT` and `SUM` go by the position of the loop, which
inserts and deletes move ([table_statements.md](table_statements.md), "LOOP AT"), and by the rows the table holds then:
- A row inserted in front of row 1 in the first pass makes the current row the second: an `AT FIRST` behind it does not
  run.
- The current row deleted leaves the row in front of it as the current one: `AT NEW` and `AT END OF` compare that row, and
  `ENDAT` puts it into `wa`.
- With row 1 deleted as the current row there is none until the next pass. `AT FIRST` and `AT NEW` do not run, `AT LAST` and
  `AT END OF` only where the table is empty now; `ENDAT` leaves `wa` as it is; `SUM` in an `AT NEW` or `AT END OF` ends the
  program with `TABLE_LINE_NOT_EXISTING`, in the other places it adds the rows left.
- `CLEAR itab` does not move the position: in the first pass `AT FIRST` and `AT NEW` still run, in a later one no level
  does. A `SUM` in an `AT NEW` or `AT END OF` is 0 in the first pass and ends the program with `TABLE_LINE_NOT_EXISTING`
  in a later one.

## LOOP AT … GROUP BY

    LOOP AT itab result [cond] GROUP BY key [ASCENDING|DESCENDING] [WITHOUT MEMBERS] [group].
    LOOP AT GROUP name result [WHERE …] [GROUP BY …].

`result` and `group` are `INTO`, `ASSIGNING` or `REFERENCE INTO`. The loop runs in two phases:
1. It reads the rows that `cond` (`USING KEY`, `FROM`, `TO`, `STEP`, `WHERE`) selects, in the order of any `LOOP`, gives each to
   the target in `result`, sets `sy-tabix` to its line number, and evaluates the key. Rows with an equal key are
   one group. The body does not run.
2. The body runs once for each group. `EXIT`, `CONTINUE` and `CHECK` work on the groups.

### The key

The key is a single operand of any type but a table or a structure that holds one, or a structure built in place,
`( comp = operand … )`, its components in the order written. An operand is a data object, a literal, an arithmetic or
string expression, a string template, a function or a table expression.
- **Its type** is the one `DATA(…) = operand` declares: `w-n + 1` of an `i` is an `i`, a packed calculation
  `p LENGTH 8 DECIMALS 0`, `w-a && w-b` a `string` ([calculation.md](calculation.md)).
- `GROUP SIZE` and `GROUP INDEX` as components of a structured key are of type `i`: the number of rows of the group, and
  the number of the group in the order of the first rows, also where the groups are sorted. They do not take part in
  comparing or sorting keys.
- **Keys compare** as the components of table keys do ([storage.md](storage.md), "Comparing keys"): `a` and `a ` are two
  values of a `string`, 1.0 and 1.00 one of a decimal floating point type, references equal where they point at the same
  object. The group keeps the value of the first row read.
- An exception of the key ends the loop before any pass. The target of the rows still holds the row it failed for,
  and that of the group what it held before the loop.

### The order

- **Groups** run in the order their first rows were read. `ASCENDING` and `DESCENDING` sort them by the key, as `SORT`
  does ([table_statements.md](table_statements.md), "SORT"), component by component without `GROUP SIZE` and `GROUP INDEX`.
- **Members** are in ascending order of their line numbers in the index the loop runs by. A negative `STEP` turns the
  order of the groups around, not that of the members in them.

### The bindings

| | Without `group`: the representative | With `group`: the key |
|---|---|---|
| In a pass | the target in `result` has the first member | the target in `group` has the key of the group, that in `result` is initial: a work area and a reference initial, a field symbol unassigned |
| `sy-tabix` | the line number of that member, 0 for a hashed key | the number of the pass: 1, 2, … |
| The name of the group | the target in `result` | the target in `group` |
| Behind the loop | the target keeps the last group, and where there was no row its value from before | the target in `group` is initial or unassigned, also after an `EXIT` or an exception of the body, and that in `result` holds what the body left in it; both are initial where there was no row. A `RETURN`, or an exception that leaves the procedure, keeps the key in a variable of the caller; a reference to it is not bound then |

- `INTO` a variable of another type converts the key, and a value that does not convert ends the program. A structure has to
  have the components of the key, with the same names in the same order.
- The target in `result` is initialised once, before the first pass: what the body puts into it stays for the next.
- The key behind `ASSIGNING` and `REFERENCE INTO` is read only: a write ends the program with
  `MOVE_TO_LIT_NOTALLOWED_NODATA`. Neither may the body make such a target point elsewhere or at nothing:
  for a field symbol that ends the program with `ITAB_ILLEGAL_REG`, for a reference variable with `MOVE_TO_LOOP_REF`.
- `sy-subrc` is 0 as the first pass starts, and behind the loop 0 where there was a group, 4 otherwise. `sy-tabix` behind
  the loop is what it was before it.
- A `SUM` in the body ends the program with `TABLE_ILLEGAL_STATEMENT`.

### The members

`LOOP AT GROUP name` in the body reads the members of the current group.
- `name` stands for the group until its loop ends, whatever the body writes into the variable, also inside other loops.
  A loop over groups in the body that binds the same name hides it until that loop ends.
- `sy-tabix` is the line number the row had in the first phase, 0 for a hashed key. `WHERE` selects among the members.
- Behind the loop `sy-subrc` is 0, also where `WHERE` selected none, and `sy-tabix` is what it was before.
- The rows are those of the table, with what it holds in them by then. A row keeps its group where the body changes the
  components of its key.
- `LOOP AT GROUP … GROUP BY` groups the members again, by every rule above; its `sy-subrc` is 4 where no member was read.

`WITHOUT MEMBERS` keeps the keys only, with `GROUP SIZE` and `GROUP INDEX`; there is no `LOOP AT GROUP` then.

A table that a table expression or a dereference gives, `LOOP AT t[ 1 ]-l … GROUP BY`, is grouped like any other. Where it is
a table expression, `LOOP AT GROUP` is a syntax error.

### Changes of the table in the loop

As long as the groups have members, up to the end of the loop:
- A statement that inserts or deletes rows ends the program with `TABLE_ILLEGAL_STATEMENT`, also where it would not
  change anything: `DELETE` by an index or an interval beyond the rows, `DELETE ADJACENT DUPLICATES` without duplicates,
  `LINES OF` an empty table, `COLLECT` into a row that exists. Two do not where they change nothing: `DELETE … WHERE` that
  selects no row, and `INSERT … INTO TABLE` of a row whose unique primary key exists, with `sy-subrc` 4.
- `CLEAR`, `FREE`, `SORT` and a move into the table end it with `TABLE_FREE_IN_LOOP`. A move of the table into itself is
  nothing.
- `MODIFY` and writes into rows through field symbols, references and table expressions are possible. The components of a
  sorted or hashed primary key stay read only, and so do those of the key behind `USING KEY`, in the member loops too.

Where the statement names the table as the `LOOP` does, the first two are syntax errors. `WITHOUT MEMBERS` allows every
change.

**Syntax errors**: `TRANSPORTING NO FIELDS` with `GROUP BY` and without `WHERE`; `GROUP SIZE` or `GROUP INDEX` as the whole key,
twice, without another component, or without `group`; an empty key; a component twice; a table in the key; `WITHOUT
MEMBERS` without `group`, or in front of the order; `AS TEXT` without an order or for a single key that is no text; `AT` in a
loop over groups or over members, and `SUM` in one over members; a `group` of a generic type; `LOOP AT GROUP` with a
name that is no group there, with `USING KEY`, `FROM`, `TO` or `STEP`, or `TRANSPORTING NO FIELDS` with `WHERE`.

## Open

- `SUM` over a table whose rows are tables themselves.
- Whether an `AT` or a `SUM` is an access that brings a delayed unique secondary key up to date
  ([secondary_keys.md](secondary_keys.md), "When an index is brought up to date").
