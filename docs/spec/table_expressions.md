# Table expressions

`itab[ … ]` as an operand and as a target, chained, and in `VALUE #( … )` and `REF #( … )` with `OPTIONAL` and
`DEFAULT`. Specified with step 6 of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md),
[milestone2_plan.md](../milestone2_plan.md)), from the keyword documentation (`abentable_expressions`,
`abentable_exp_itab_line`, `abentable_exp_result`, `abentable_exp_chaining`, `abentable_exp_lhs`,
`abentable_exp_optional_default`).

Not here: `line_exists( itab[ … ] )` and `line_index( itab[ … ] )` of a table that is a variable
([table_statements.md](table_statements.md), "Table functions"; their chained form is here); `KEY` with a secondary
key ([secondary_keys.md](secondary_keys.md)); `VALUE` with anything but one operand in the parentheses ([constructors.md](constructors.md)), and `LET` ([constructors.md](constructors.md)). Outside the milestone:
components and keys named dynamically, generic tables and mesh paths.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`itab_expression.tsv`](../../runtime/go/abap/testdata/itab_expression.tsv) | 285 | the row by a line number, a free key, `KEY primary_key` and `TABLE KEY primary_key` in tables of every kind, found and not found, on empty tables; the conversions of the operands; rows, components, nested components and subfields as operands of moves, calculations, comparisons, `IS INITIAL`, `strlen( )`, `lines( )`, `LOOP AT` and `READ TABLE`; inline declarations; writes into rows, components and subfields, `+=`, `CLEAR`, writes into keys; chains through table components, tables of tables, field symbols and references; `line_exists( )` and `line_index( )` of a chain; `ASSIGN`; `VALUE` and `REF` with and without `OPTIONAL` and `DEFAULT`; the syntax errors |

The cells run on the generic path (`runtime/go/abap/itab_expression_test.go`, `runtime/go/abap/table_expression.go`).
The end-to-end runner is `itabExpression` in `test/cells/tables.ts`; it runs the cells that read or write a table
expression or point at its row, the others once the compiler compiles them. `test/table_expressions.test.ts` has them in
other statements and in methods, `ASSIGN` and `REF` of chains and of tables that grow.

## The row

The row is specified in the brackets, the opening one directly behind the table, in one of these forms. Inside them a
blank follows `[` and precedes `]`.

- **A line number** `itab[ idx ]` or `itab[ KEY primary_key INDEX idx ]`: the row of that number, as `READ TABLE …
  INDEX` reads it. `idx` is a numeric expression position of type `i`: `t[ '2' ]`, `t[ lines( t ) ]`, `t[ 1 + 1 ]`.
  0, a negative number and one beyond the last row give no row. For a hashed table both forms are a syntax error.
- **A free key** `itab[ c1 = v1 … ]`: the search of `READ TABLE … WITH KEY` without `BINARY SEARCH`
  ([table_statements.md](table_statements.md#read-table)): the first row that fits in the order of the table, with
  components of nested structures, `table_line` and subfields (`k+1(1) = 'b'`).
- **`itab[ KEY primary_key [COMPONENTS] c1 = v1 … ]`**: the same search, the name restricting the components: for a
  sorted key they give an initial part of it, for a hashed key all of its components, other components may follow in
  both; for the key of a standard table, also an empty one, any components.
- **`itab[ TABLE KEY primary_key [COMPONENTS] c1 = v1 … ]`**: the search of `READ TABLE … WITH TABLE KEY`, with exactly
  the components of the key, in any order. A component missing, one beyond the key, and an empty key are syntax
  errors. This is stricter than inside `line_exists( )` and `line_index( )`, where `TABLE KEY` takes what `KEY` takes.

A component named `key` or `components` is a component wherever `=` follows it. A component named twice and the name of
a key the table does not have are syntax errors.

**The operands** are evaluated before the search, from the outer table of a chain to the inner one, and are functional
or arithmetic expressions, table expressions among them. An arithmetic expression is calculated on an empty table
too: `t[ table_line = 1 / 0 ]` raises `CX_SY_ZERODIVIDE`. The operands are converted, to the types of their components
or a line number to `i`, as `READ TABLE` converts them, with its runtime errors (`CONVT_NO_NUMBER`, `CONVT_OVERFLOW`),
and as there only where the table has rows: an empty table has no row whatever an operand holds, so `t[ 'x' ]` raises
`CX_SY_ITAB_LINE_NOT_FOUND` on an empty table and ends the program with `CONVT_NO_NUMBER` on one with rows.

## A row that does not exist

Reading or writing it raises the catchable exception `CX_SY_ITAB_LINE_NOT_FOUND`; the target of the statement keeps
its value. It is no exception in these places:
- `line_exists( )` is false, `line_index( )` 0;
- `ASSIGN` sets `sy-subrc` (below);
- `VALUE #( … )` and `REF #( … )` with `OPTIONAL` or `DEFAULT` give their other result (below).

This holds for every row of the chain of that table expression, but not for a table expression inside its brackets,
which is an operand of its own: `line_exists( t[ t[ 9 ] ] )` and `VALUE #( t[ t[ 9 ] ] OPTIONAL )` raise the exception
where `t[ 9 ]` does not exist.

`AND` and `OR` evaluate a table expression only where the operands before it do not decide: `1 = 2 AND t[ 4 ] = 6`
raises nothing.

**`sy-subrc` and `sy-tabix`** keep their values in every table expression but one after `ASSIGN`.

## As an operand

`itab[ … ]` is the row, `itab[ … ]-comp` a component of it at any depth, `itab[ … ]-comp+off(len)` a subfield of a
component. An offset or length directly behind the bracket is a syntax error. They stand in a functional operand
position: the source of a move, a calculation, a comparison, `IS INITIAL`, an argument of a function, the table of `LOOP
AT`, `READ TABLE` and `lines( )` (`LOOP AT t[ 2 ]-t INTO wa`). `DATA(v) = itab[ … ]` and `FINAL(v) = itab[ … ]` take
the type of the row or component, and `v` is a copy.

**The conversion** into the target follows the conversion rules, its error depends on what is read:
- A **component** raises the exception of the conversion with the target a move from a variable leaves: `x = t[ 1 ]-k`
  of a text that is no number raises `CX_SY_CONVERSION_NO_NUMBER` and leaves 0. A row or a component in a calculation
  does the same.
- A **whole row** is taken over as a work area takes it from `READ TABLE … INTO`: an error ends the program, with
  `CONVT_NO_NUMBER` or `CONVT_OVERFLOW`; so does `VALUE #( itab[ … ] )` of a whole row.

A comparison converts by the rules of [comparison.md](comparison.md), as that of any other operand.

## As a target

A table expression stands where a value is assigned to it (`abentable_exp_lhs`, `abenresult_positions`): on the left of
`=` and of the calculation assignments (`+=` …), in `CLEAR`, as the byte string of `SET BIT`, and as an actual parameter
that a method writes. It stands neither in `MOVE … TO`, `COMPUTE` and `FREE` nor in a multiple assignment. `itab[ … ]`,
a component, a nested component and a subfield of a component can be written. Statements that change a table or fill a target
otherwise do not take it: `APPEND`, `INSERT`, `DELETE`, `MODIFY`, `SORT` of `t[ 2 ]-t`, and `CONCATENATE … INTO t[ 1 ]`,
are syntax errors.

- **The order**: the row is found, and checked to be writable, before the source is evaluated. `t[ 4 ] = 1 / 0` raises
  `CX_SY_ITAB_LINE_NOT_FOUND` where row 4 does not exist.
- **The conversion** of the source is that of a move: `t[ 2 ] = 'x'` into an `i` raises `CX_SY_CONVERSION_NO_NUMBER` and
  leaves 0 in the row.
- **The primary key** of a sorted or hashed table is read-only, as through a field symbol
  ([references.md](references.md), "Table rows"): a write into a key component or the whole row, `CLEAR` included, ends
  the program with `MOVE_TO_LIT_NOTALLOWED_NODATA`. Other components can be written, and everything in a standard table.

## Chains

What a table expression gives can be gone on from, reading and writing (`abentable_exp_chaining`):
- a table component: `t[ 2 ]-t[ 3 ]`, and a row that is a table: `t[ 2 ][ 3 ]`;
- a reference, as the row or a component: `t[ 1 ]->*`, `t[ 1 ]->n`; the initial reference ends the program with
  `DATREF_NOT_ASSIGNED`.

It starts from any table: a variable, a component (`w-t[ 2 ]`), a field symbol (`<f>[ 2 ]`) or a dereference
(`d->*[ 2 ]`). Every row of the chain is searched in turn, and the first that does not exist ends the search.
`line_exists( )` and `line_index( )` of a chain answer for the last row, false and 0 also where an earlier one does
not exist. The calculations and the table expressions in all brackets are evaluated first, also those behind a row that
does not exist: `line_exists( t[ 9 ]-t[ 1 / 0 ] )` raises `CX_SY_ZERODIVIDE`.

## ASSIGN

`ASSIGN itab[ … ] TO <fs>`, also of a component and of a chain, points `<fs>` at the row or component
([references.md](references.md) says what becomes of it when the table changes). It sets `sy-subrc` and `sy-tabix` as
`READ TABLE` does, for a chain those of the last row searched:

| | `sy-subrc` | `sy-tabix` |
|---|---|---|
| found | 0 | the line number, 0 in a hashed table |
| not found in a standard or a hashed table, or by a line number | 4 | 0 |
| not found in a sorted table by a part of its key | 4 | the line number the row would be inserted at |
| the same, every row before it | 8 | the number of rows + 1 |

The calculations and the table expressions in all brackets are evaluated first. Then the rows are searched in turn, each
search setting both fields before the next one reads its other operands: `ASSIGN t[ 1 ]-t[ sy-tabix ]` takes row 1 of the
inner table, `ASSIGN t[ 1 ]-t[ sy-tabix + 1 ]` the row that the `sy-tabix` from before the statement gives. Behind a
dereference (`t[ 1 ]->*`, `t[ 1 ]-d->n`) the fields are those of the row in front of it, and the initial reference ends
the program with `DATREF_NOT_ASSIGNED`, unlike `ASSIGN dref->*`.

Where no row is found `<fs>` keeps its state, unless `ELSE UNASSIGN` follows, which makes it unassigned. A write through
`<fs>` into the key of a sorted or hashed table ends the program as any other does. A subfield, and a constructor
expression around the table expression, are syntax errors here, as is a field symbol whose type does not fit.

## VALUE and REF

**`VALUE type( itab[ … ] )`** (`abentable_exp_optional_default`), also of a component or a chain, is the row or component as
a value of `type`, for `#` the type the operand position has, or its own type where there is none, as behind `DATA(v)
=`. The value is converted to `type`: `VALUE string( t[ 2 ] )` of the number 6 is `6 `.
- Without an addition a missing row raises `CX_SY_ITAB_LINE_NOT_FOUND`.
- **`OPTIONAL`**: the initial value of `type`.
- **`DEFAULT def`**: `def`, a general expression position, converted to `type`. It is evaluated only where the row is
  missing: `VALUE #( t[ 2 ] DEFAULT 1 / 0 )` raises nothing where row 2 exists. A conversion error of `def` is the
  catchable exception of a move, and a missing row in `def` raises the exception, so `def` can be a `VALUE` with an
  addition of its own.
- Where `type` is the type of the target, the result is assigned to the target as by a move: `x = VALUE #( t[ 9 ] DEFAULT
  'x' )` leaves 0 in an `x` of type `i`. Elsewhere, as in a calculation, the target keeps its value.

The additions stand directly behind a table expression; behind a calculation they are a syntax error. They cover a missing
row only: an operand that cannot be converted, or whose calculation fails, fails with them as without. In a chain the
calculations and the table expressions in all brackets are evaluated first, also those behind a row that does not exist:
`VALUE #( t[ 9 ]-t[ 1 / 0 ] OPTIONAL )` raises `CX_SY_ZERODIVIDE`. `REF` sets neither `sy-subrc` nor `sy-tabix`.

`GET REFERENCE OF` takes no table expression, and `REF` none that ends behind a dereference (`t[ 1 ]->n`).

**`REF type( itab[ … ] )`** (`abenconstructor_expression_ref`) is a reference to the row or component, in which a later
write shows, and which is no longer bound once the row is deleted. A write through it into the key of a sorted or hashed
table ends the program. A missing row raises the exception; with `OPTIONAL` the result is the initial reference, with
`DEFAULT dref` the reference `dref`. A subfield, and a target whose static type does not fit, are syntax errors.

## The compiled form

**Read**, a table expression is a Go function without parameters, declared once behind the variables of the procedure:
it evaluates the operands in the brackets, searches the row with the functions of `READ TABLE` in compiled code
(`runtime/go/abap/typed_read.go`) and returns a pointer to it, or raises `CX_SY_ITAB_LINE_NOT_FOUND`
(`abap.ExistingRow`). The operand is what the pointer points at, so reading a component copies only the component, and
a chain searches the table that the function before it gives.
- The function runs each time the operand is evaluated, and may run more than once where the Go of a statement names the
  operand more than once. A method call inside the brackets is therefore refused for now.
- `LOOP AT` and `READ TABLE` take their table once, as they start.
- A table expression that is an operand in the brackets of another one is evaluated for an empty table too, while other
  operands are converted only where the table has rows.
- The operands of `WHERE` are taken once, before the first row, into variables of their types
  ([table_statements.md](table_statements.md), "The WHERE condition").
- Passed to a method, it is a pointer into the row, so its table type gets slots where rows can move, as for a field
  symbol ([storage.md](storage.md), "The compiled form").

**Written**, it is a temporary field symbol, as the keyword documentation has it (`abentable_exp_lhs`): an `abap.RefOf` that
the statement points at the row, which the same function searches, before it evaluates anything else, under the lock of
the key. For a sorted or hashed table, and behind a dereference, the write is checked right then too, so that it fails
before the source does.
- Of a chain only the last row is written into; those before it are read.
- `itab[ … ] += x` takes its left operand through the same field symbol, so the row is searched once.
- Where the source calls a method, which may change the table, the table type gets slots as for any other field symbol: the
  row written is the one found before the call. Without a call the rows cannot move, and the table keeps its form.
- An actual parameter that a method writes is refused for now.

**Pointed at** by `REF #( )`, the row is the same temporary field symbol, and the reference points where it does. By
`ASSIGN` it is searched by functions of another form, one for each row of the chain: each sets `sy-subrc` and `sy-tabix`
and returns an `abap.RefOf` of the row, the initial one where the row or one in front of it does not exist, and raises
nothing. The table expressions in the brackets are functions of the first form.
- The pointer is kept beyond the statement, so the table type gets slots where rows can move, as for `READ TABLE …
  ASSIGNING`. Of a chain only the table of the last row does, and behind a dereference none.

**`VALUE` and `REF`** with `OPTIONAL` or `DEFAULT` search the row by functions of a third form, which return the pointer or
`nil` and raise nothing for a missing row; the table expressions in the brackets are functions of the first form. The
statement is an `if` over that pointer: the move of the row, or the reference to it, and otherwise the initial value or
the assignment of `def`.
- `VALUE` of the type of the target (`#` in an assignment) is written into the target directly. In any other operand
  position it is a Go function declared like that of a table expression, which fills a variable of the procedure and
  returns a pointer to it. It runs each time the operand is evaluated, so a method call behind `DEFAULT` is refused there
  for now.
- As an operand in the brackets of a table expression it is evaluated for an empty table too, the table expressions
  inside it only where it needs them.
- `VALUE` of anything but a table expression is refused until step 9.

**`line_exists( )` and `line_index( )`** of a chain search the rows in front of the last one by functions of the third form,
and return false or 0 where one of them gives `nil`; the last row is searched where the function stands, as without a
chain ([table_statements.md](table_statements.md), "Table functions"). A method call in the brackets is refused for now.
