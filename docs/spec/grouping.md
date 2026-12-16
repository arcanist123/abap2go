# Control levels and groups

The control levels of a `LOOP` over an internal table: `AT FIRST`, `AT LAST`, `AT NEW comp`, `AT END OF comp` and `SUM`.
Specified with step 8 of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md),
[milestone2_plan.md](../milestone2_plan.md)), from the keyword documentation (`abapat_itab`, `abapendat`, `abapsum`).
The `LOOP` itself is in [table_statements.md](table_statements.md), "LOOP AT", one by a secondary key in
[secondary_keys.md](secondary_keys.md).

Not here yet: `LOOP AT … GROUP BY` and `LOOP AT GROUP`, the second part of step 8, and `FOR GROUPS` (step 9). Outside
the milestone: a component named dynamically, `AT NEW (name)`, and the obsolete `AT NEW <fs>`.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`control_level.tsv`](../../runtime/go/abap/testdata/control_level.tsv) | 421 | the four levels, alone and together, on standard, sorted and hashed tables and by secondary keys; what the work area holds in a block, for components of every type, nested structures, tables and references; elementary rows; subfields; `SUM` in every level and outside of them, for every numeric type and beyond its range; `FROM`, `TO` and `WHERE`; work areas changed in the loop and in a block; `EXIT`, `CONTINUE` and `CHECK` in a block; nested blocks and loops; `ASSIGNING`, `REFERENCE INTO` and `TRANSPORTING NO FIELDS`; rows inserted, changed and deleted in the loop; the syntax errors |

The cells run on the generic path (`runtime/go/abap/table_level.go`): all 389 that are no syntax error pass. End to end
as compiled programs (`runtime/go/abap/typed_level.go`) 378 cells run and pass. The other 11 hold a `VALUE` or `NEW`
expression, which the compiler does not compile yet; `test/control_levels.test.ts` has levels over references without
them.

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

## Open

- `SUM` over a table whose rows are tables themselves.
- Whether an `AT` or a `SUM` is an access that brings a delayed unique secondary key up to date
  ([secondary_keys.md](secondary_keys.md), "When an index is brought up to date").
