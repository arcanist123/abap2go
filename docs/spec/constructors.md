# Constructor expressions

`VALUE` for structures and internal tables, and the initial value of any type; `COND` and `SWITCH`; `LET`; `FOR` and `REDUCE`; `FILTER`. Specified with
step 9 of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)), from the keyword
documentation (`abenconstructor_expression_value`, `abenvalue_constructor_params_init`,
`abenvalue_constructor_params_struc`, `abenvalue_constructor_params_itab`, `abenvalue_constructor_params_lspc`,
`abenconditional_expression_cond`, `abenconditional_expression_switch`, `abenconditional_expression_result`,
`abaplet`, `abenfor`, `abenfor_itab`, `abenfor_in_itab`, `abenfor_cond`, `abenfor_groups_of`, `abenfor_in_group`,
`abenconstructor_expression_reduce`, `abenconstructor_expression_filter`, `abenconstructor_expr_filter_basic`,
`abenconstructor_expr_filter_table`).
`VALUE` with one table expression in the parentheses, also with `OPTIONAL` or `DEFAULT`, is in
[table_expressions.md](table_expressions.md).

`CORRESPONDING` is in [corresponding.md](corresponding.md), "The component operator CORRESPONDING".

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`value_constructor.tsv`](../../runtime/go/abap/testdata/value_constructor.tsv) | 732 | initial values of every kind of type; structures with components of every elementary type, nested ones, tables and references; `BASE` with structures, texts, numbers, table expressions and tables of other types; rows of standard, sorted and hashed tables and of tables with secondary keys, given by components, as data objects and as expressions; the short form; `LINES OF` with `FROM`, `TO`, `STEP` and `USING KEY`; duplicates of unique keys; a right side that reads the target; exceptions in the middle; targets that are variables, components, rows, field symbols and dereferences, also in a loop over the table; `VALUE` as an operand of the statements on tables, of comparisons and of functions; the syntax errors |
| [`cond_switch.tsv`](../../runtime/go/abap/testdata/cond_switch.tsv) | 737 | `COND` and `SWITCH` with elementary types, structures, tables and references; the type of `#` in every operand position; the order of evaluation; which target is written and what it holds after an exception; constants of `SWITCH`; nested ones, and in and around `VALUE`; as operands of statements, conditions, functions and string templates; rows with protected keys, loops over the target; `LET` in `COND`, `SWITCH`, `VALUE`, `CONV` and `EXACT`, its types, scope and field symbols; `THROW`; the syntax errors |
| [`for_reduce.tsv`](../../runtime/go/abap/testdata/for_reduce.tsv) | 976 | `FOR` over tables of every kind, with each addition and each kind of operand, with `UNTIL` and `WHILE` for every elementary type, nested ones, with `LET`, `BASE`, several rows, `LINES OF` and the short form; the target read in its own `FOR`, also while rows go into it; exceptions in the middle; `FOR GROUPS` and `IN GROUP` with every kind of key and binding, nested and inside a `LOOP … GROUP BY`; `REDUCE` with elementary types, structures, tables and field symbols, the type of `#` in every operand position, the conversion of the result and what the target holds after an exception; names, scope and references; the system fields; the syntax errors |
| [`filter.tsv`](../../runtime/go/abap/testdata/filter.tsv) | 1624 | `FILTER` by sorted and hashed keys, primary and secondary, of one and of several components, with each operator, `EXCEPT` and `IS INITIAL`, for components of every elementary type and as a structure; with `IN`, by the key of either table, with no, one and several fitting rows; results of every kind of table and of another row type, duplicates of unique keys and conversion errors; operands of every kind and the order in which they are evaluated; the target as its own operand, inside a loop over it and in a `VALUE`; field symbols and references to replaced rows; the type of `#` in every operand position; the syntax errors |

The cells of `value_constructor.tsv` run on the generic path (`runtime/go/abap/value_constructor.go`): 133 are syntax errors, and the other 599 pass.
End to end 597 run, all passing. Not run besides the syntax errors: an ambiguous statement, which abap2go refuses
([abaplint_ambiguous_parsing.md](../abaplint_ambiguous_parsing.md)), and `t = w = VALUE #( x = … )`, where abaplint
gives `#` the type of `t` ([arcanist123/abaplint#149](https://github.com/arcanist123/abaplint/issues/149)).

The cells of `cond_switch.tsv` run on the generic path (`runtime/go/abap/cond_switch_test.go`): 145 are syntax errors, 591
pass, and 1 is not run, with `NEW` in it. End to end 545 run, all passing. Not
run besides the syntax errors and 1 with `NEW`: 16 with `THROW`, 27 that abaplint does not parse or types wrongly
([abaplint_roadmap.md](../abaplint_roadmap.md)), 2 that read `sy-datum` and 1 with a structured constant.

The cells of `for_reduce.tsv` run on the generic path (`runtime/go/abap/for_reduce_test.go`): 222 are syntax errors, 752
pass, and 2 are not run, with `NEW` in them. End to end 726 run, all passing. Not run besides the
syntax errors and 2 with `NEW`: 25 that abaplint does not parse or types wrongly ([abaplint_roadmap.md](../abaplint_roadmap.md)),
and 1 with the order `AS TEXT`, which is not compiled yet.

The cells of `filter.tsv` run on the generic path (`runtime/go/abap/filter.go`): 493 are syntax errors, and the other 1131
pass. End to end 1084 run, all passing. Not run besides the syntax errors: 39 that abaplint does not parse or types wrongly
([abaplint_roadmap.md](../abaplint_roadmap.md)), 5 with a structure as a component of a secondary key and 3 with `CONV` or `EXACT`
around the `FILTER`, which are not compiled yet.

The compiled form of `VALUE` is made of the statements the compiler has already: a value built in its target is a `CLEAR` or a
move of the start value and an assignment per component or an insertion per row; one built aside is the same on a
variable of its own, which is then moved. Only the rows of a table have an `INSERT` of their own that raises for a duplicate
(`runtime/go/abap/typed_construct.go`).

The compiled form of `COND` and `SWITCH` is an `IF` or a `CASE` whose branches assign the result to the target, or `CLEAR` it
where there is none. As an operand they are a function of the procedure that fills a variable and returns it, or, where the
statement takes the operand once, a variable filled in front of it. A helper field is a variable of the procedure, one for each name. The
operand of `SWITCH` is taken into a variable first if it is computed, as that of `CASE`. A method call inside
a `COND` that is an operand of a calculation, a condition or a function is refused.

The compiled form of `FOR` is a loop around the insertions of the rows, nested for several: over a table that of `LOOP AT`
without the system fields, over groups that of `LOOP AT … GROUP BY`, with a condition a plain loop. `FROM`, `TO`, `STEP` and the
operands of `WHERE` are evaluated once in front of it. `REDUCE` assigns the start values, runs the loops with the assignments
behind `NEXT` in them, and moves the first variable to the target. The variables of `FOR` and `INIT` are variables of the
procedure, one for each name, as those of `LET`. A method call inside is refused where one inside `COND` is.

The compiled form of `FILTER` searches by the key (`runtime/go/abap/typed_filter.go`): the operands of the condition are assigned to the
components of a key row; a sorted key is searched by its components compared with `=` and one behind them with an order, in two
binary searches, and the other comparisons are made for the rows between; a hashed key is looked up once. With `IN` the table whose
key is used is searched for each row of the other one. The rows found are copied once, as a block, into the target, or through a
table aside where they are converted or the target has secondary keys.

## The type

`VALUE type( … )` has the type named, `VALUE #( … )` the one its operand position asks for:

| Position | `#` stands for |
|---|---|
| the right side of `=`, a component or an outer assignment in another `VALUE` | the type of the target |
| `( … )` as a row in a `VALUE` | the row type |
| `BASE` and `LINES OF` in a `VALUE` | the type of the table or structure built |
| the work area of `APPEND`, `INSERT`, `MODIFY`, `DELETE TABLE … FROM` and `READ TABLE … FROM` | the row type of the table |
| a component behind `WITH KEY` or in a table expression | the type of the component |
| `DATA(u) = VALUE #( BASE b … )` | the type of `b` |

Where the position has no type, `#` is a syntax error: `DATA(u) = VALUE #( … )` without `BASE`, an operand of a calculation
or of a comparison (`IF t = VALUE #( )`), the argument of `strlen( )` or `lines( )`, `APPEND LINES OF VALUE #( … )`,
`LOOP AT VALUE #( … )` and `COLLECT VALUE #( … )`; a named type is taken there. Named generic types (`VALUE c( )`,
`VALUE p( )`) are a syntax error.

`VALUE type( )` is the initial value of any other type, elementary and reference types included. An elementary type takes
nothing in the parentheses but a table expression: `VALUE i( 5 )` is a syntax error.

A `VALUE` is an operand of a general expression position, but not behind the keyword `MOVE`, and nothing follows its
parenthesis: `VALUE r( … )-n` and `VALUE t0( … )[ 1 ]` are syntax errors.

## Structures

`VALUE type( [BASE dobj] c1 = v1 c2 = v2 … )`:

- The components are assigned **in the order they are written**, each as by `=` with the component on the left: a
  calculation has the component as its result field, texts are cut or padded, and the exceptions of the conversion can
  be caught.
- A component that is not named is initial, or has the value of the start value behind `BASE`.
- `s-a = v` reaches into a nested structure. `s = VALUE #( … )` starts from an initial `s`, also behind `BASE`; with `s = VALUE
  #( BASE t-s … )` it keeps the others.
- The components of an included structure with a name (`INCLUDE TYPE … AS g`) are named directly, with the group (`g-c`), or as
  a whole (`g = VALUE #( … )`). These may name the same component; the last assignment counts.
- **Syntax errors**: a component twice, or with a structure that contains it; a name that is no component; a subfield
  (`a+1(1)`); `table_line`; a value without a component; `BASE` without a component behind it, twice, or not in front.

## Where the value is built

The right side may read the target, and an exception may end the expression in the middle. What happens then depends on where
the value is built:

- **In the target**: the target is cleared first, or given the start value of `BASE`, and then written step by step. The
  right side reads what the target holds by then, and after an exception the target keeps what was written so far.
  With `t` holding `a = 'ab'`, `b = 'cd'`:

  ```abap
  t = VALUE #( a = t-b b = t-a ).          " both initial
  t = VALUE #( a = 'x' b = t-a ).          " b is x too
  t = VALUE #( BASE t a = t-b b = t-a ).   " both cd
  ```

- **Aside**: the value is complete before the target is touched. The right side reads the old values, and after an exception
  the target is unchanged.

| Expression | Target | Built |
|---|---|---|
| `VALUE #( … )` | a variable, component, row, field symbol or dereference; a component named in another `VALUE` | in the target |
| `VALUE type( … )`, the target's own type | a whole data object: a variable, `<f>`, `d->*`, a row `t[ … ]` | in the target |
| `VALUE type( … )`, the target's own type | a component (`t-s = …`, `t[ 1 ]-l = …`, `s = …` in another `VALUE`) | aside |
| `VALUE type( … )`, any other type | any | aside |

Any other type is every type with another name, also one with the same components or the same row type and key. A value
built aside is then moved into the target, with the conversion the two types need.

- A row in a `VALUE` of a table is always built aside and then inserted. So is the operand of any statement but an
  assignment.
- `t = u = VALUE …` assigns `u`, then `t = u`.
- A target `t[ … ]` whose row does not exist raises `CX_SY_ITAB_LINE_NOT_FOUND` before anything is evaluated.

## BASE

- The start value is a data object, a literal, a number, a table expression or another `VALUE`; `&&` and a string function are syntax
  errors. It is assigned to the new value as by `=`, so it only has to be convertible, and the
  exceptions and syntax errors are those of that move.
- It is evaluated **before the target changes**: after `t = VALUE #( BASE w[ 9 ] … )` without a row 9, `t` is as it was.
- `BASE VALUE #( … )`, and `BASE VALUE type( … )` with the type of the new value, are built where the new value is. For
  a value built in the target that is the cleared target: `t = VALUE #( BASE VALUE #( a = t-b ) … )` reads an initial `t-b`.
- **The target itself** as the start value (`t = VALUE #( BASE t … )`) is not assigned: the target keeps its value, its rows
  stay the same rows, and field symbols and references into it stay as they are.
- A table of another type is converted row by row. A row that does not convert raises the exception of the conversion,
  and a target the value is built in keeps the rows in front of it. Rows that give a unique key a duplicate end the
  program with `ITAB_DUPLICATE_KEY`.

## Tables

`VALUE type( [BASE itab] ( row ) ( row ) … )` puts in the rows one by one, in the order written:

- Behind `BASE` there is at least one row.
- Each row goes in **as by `INSERT … INTO TABLE`** ([table_statements.md](table_statements.md), "INSERT"): behind the last row
  of a standard table, where its key belongs in a sorted table and there in front of the rows of an equal key, at the end
  of the order of a hashed table. The secondary keys are kept in step.
- **A duplicate of a unique key**, the primary or a secondary one, raises `CX_SY_ITAB_DUPLICATE_KEY`, where `INSERT` would set
  `sy-subrc` to 4. The table holds the rows in front of it.
- A row is evaluated as a whole before it is inserted. One that raises an exception is not in the table, the rows in
  front of it are.

A row is one of:

| Row | Value |
|---|---|
| `( )` | an initial row |
| `( c1 = v1 c2 = v2 … )` | a structure, by the rules of "Structures", without `BASE` |
| `( dobj )` | a data object, compatible with the row type |
| `( 'text' )`, `( 5 )` | a literal of the row type; a shorter text literal only in a standard table |
| `( expression )` | a calculation with the row type as its result field, a text expression, a function, a constructor or table expression, converted to the row type |
| `( LINES OF itab … )` | the rows of a table, see below |

`( ( … ) )` is a syntax error, for a table of tables too: its rows are `( VALUE #( … ) )`.

**The short form.** An assignment `c = v` outside the parentheses gives its value to the rows behind it, until another one
for the same component:

```abap
t = VALUE #( a = 'x' ( n = 1 ) ( n = 2 ) a = 'y' ( n = 3 ) ).   " x 1, x 2, y 3
```

- The value is evaluated once, where the assignment is written, not for each row.
- A row that names the component again is a syntax error, as is a row that is a whole value (`( w )`), a component assigned
  twice with no row between, and an assignment with no row behind it.
- `( LINES OF … )` is not changed by these values. It may follow an assignment only where a row given by components follows
  too.

**LINES OF**: `( LINES OF itab [FROM n1] [TO n2] [STEP n] [USING KEY key] )` inserts the rows as a block, as
`INSERT LINES OF … INTO TABLE` does. Its row type must be compatible; another one is a syntax error.

- The additions come in any order. `FROM` and `TO` are line numbers in the order of the key; beyond the last row there is
  nothing to insert.
- `FROM` or `TO` of 0 or less ends the program with `TABLE_INVALID_INDEX`, a `STEP` of 0 or less with
  `ITAB_ILLEGAL_STEP_SIZE`; the literals `STEP 0` and `STEP -1` are syntax errors. `FROM` or `TO` by a hashed key ends
  the program with `ITAB_ILLEGAL_INDEX_OP`; `STEP` is possible.
- **A duplicate of a unique key ends the program** with `ITAB_DUPLICATE_KEY`, unlike one of a single row.
- The table is read when its turn comes: `t = VALUE #( ( LINES OF t ) )` leaves `t` empty, as `t` was cleared before, and `t
  = VALUE #( BASE t ( LINES OF t ) )` doubles its rows.

## System fields and the surroundings

- `VALUE` leaves `sy-subrc` and `sy-tabix` as they are; a statement with a `VALUE` operand sets them as always.
- **Rows with a protected key**: a write of a whole row of a sorted or hashed table, through a field symbol, a reference
  or `t[ … ]`, ends the program with `MOVE_TO_LIT_NOTALLOWED_NODATA` before anything is evaluated, also where the key
  would stay the same. Only the target itself behind `BASE` writes no whole row: `<f> = VALUE #( BASE <f> n = 9 )` and
  `d->* = VALUE #( BASE d->* n = 9 )` change `n`. The same row under another name does not count as the target, nor does
  `t[ 2 ] = VALUE #( BASE t[ 2 ] … )`; and a component of the key behind it ends the program too.
- **Field symbols and references into the target** lose their row when the table is cleared. A `( <f> )` with such a `<f>`
  ends the program with `GETWA_NOT_ASSIGNED`.
- **In a `LOOP` over the target** the rules are those of replacing the table as a whole
  ([table_statements.md](table_statements.md), "LOOP AT"): with `ASSIGNING` or `REFERENCE INTO` the program ends with
  `TABLE_FREE_IN_LOOP`, and a `LOOP … INTO` goes on from its position in the new rows. With `BASE` and the target itself the
  rows are inserted into the table the loop runs over, and both kinds of loop go on.
- A table given by `VALUE` as the operand of a statement exists only for that statement. Behind `LOOP AT VALUE t0( … )
  ASSIGNING <f>`, `<f>` is unassigned.

## COND and SWITCH

```abap
COND  type( [LET … IN] WHEN log_exp THEN [LET … IN] result [WHEN …] [ELSE [LET … IN] result] )
SWITCH type( [LET … IN] operand WHEN const [OR const …] THEN [LET … IN] result [WHEN …] [ELSE [LET … IN] result] )
```

- The conditions are evaluated **in the order written, up to the first that is true**. Only the result behind it is
  evaluated. If none is true, the result is the one behind `ELSE`, and without `ELSE` the initial value of the type.
- At least one `WHEN`, and one `ELSE` at most, as the last. `SWITCH` has no `WHEN OTHERS`.
- A condition is any logical expression. It leaves `sy-subrc` and `sy-tabix` as they are; a string operator such as `CS` sets
  `sy-fdpos`, which the result may read.
- The result is an operand of a general expression position: a data object, a literal, a calculation, a text
  expression, a function, a constructor expression, another `COND`.
- Nothing follows the parenthesis (`COND r( … )-n` is a syntax error). `COND` is no operand of `MOVE … TO` and
  `CONCATENATE`.

**SWITCH** treats its operand as `CASE` does: it is evaluated once and compared with one constant after the other, by the rules of
[comparison.md](comparison.md). A calculation is calculated with the type of its own operands: `SWITCH #( 7 / 2 WHEN 4 … )`
takes this `WHEN`. The constants are literals, `-1`, constants and their components. A variable, a field declared with
`FINAL`, a system field, a helper field, a subfield or an expression is a syntax error. The same constant may occur
twice; the first one counts.

An operand that is compared with a number and holds none ends the program with `CONVT_NO_NUMBER`, as in `IF` and
`CASE`, but only if the comparison is reached.

### The type

`COND type( … )` has the type named; a generic one (`c`, `p`, `n`, `x`, `any`) is a syntax error. `#` stands for:

| Position | Type |
|---|---|
| the right side of `=`, a component or a row in a `VALUE`, a result of another `COND #( … )` | the type of the target |
| behind `x /=` | the type of the target |
| a component behind `WITH KEY`, in `WHERE` and in a table expression | the type of the component |
| a line number (`INDEX`, `t[ … ]`), the value of `WIDTH`, a function argument of a fixed type | the type of the position |
| the work area of `APPEND`, `INSERT`, `MODIFY` | the row type |
| any other: `DATA(u)`, an operand of a calculation, of `&&`, of a comparison, of `SWITCH` and `CASE`, of a string template, `strlen( )`, `lines( )`, `LOOP AT`, `APPEND LINES OF` | the type of the **first** result |

- With the type of the first result, every other result is converted to it, and is cut if it is longer: `DATA(u) = COND #( WHEN a THEN
  'ab' ELSE 'cdefg' )` gives `cd`. In a comparison the other operand does not matter: `IF 'ab' = COND #( WHEN a THEN 'a' ELSE 'ab' )`
  compares `'ab'` with `'a'`.
- A first result without a type of its own is a syntax error there: a calculation, `strlen( )`, `VALUE #( … )`,
  `COND #( … )`, `REF #( … )`, `THROW`. Text expressions, string functions, bit expressions and constructor expressions with a named type have one.
- A calculation has the type of the `COND` as its result field: `COND i( WHEN a THEN 7 / 2 ) * 2` is 8, with
  `decfloat34` it is 7.

### Where the result goes

`target = COND #( … )` **is the assignment of the result chosen**: the conditions are evaluated, and then the program does what
`target = result` does. Without a result it does `CLEAR target`. `COND type( … )` with the target's own type is the same where
the target is a whole data object, as for `VALUE` ("Where the value is built"). So:

- A `VALUE #( … )` as the result is built in the target: `t = COND #( WHEN a THEN VALUE #( a = t-b b = t-a ) )` reads initial
  components, and after an exception in it the target keeps what was written.
- The target itself as the result changes nothing. Its rows stay the same rows, and field symbols and loops stay on
  them. `VALUE #( BASE t … )` keeps the rows too.
- A result that does not convert leaves in the target what the move leaves: `x = COND #( WHEN a THEN 'abc' )` raises
  `CX_SY_CONVERSION_NO_NUMBER` with 0 in `x`.
- An exception in a condition, in `LET` or in the calculation of the result leaves the target as it was.
- **A row of a sorted or hashed table**: the conditions are evaluated first; then a write of the whole row or of a key
  component ends the program with `MOVE_TO_LIT_NOTALLOWED_NODATA`, also one that only clears it. `<f> = COND #( WHEN a THEN <f> )` writes nothing.
- A target `t[ … ]` whose row does not exist raises `CX_SY_ITAB_LINE_NOT_FOUND` before anything is evaluated.

With any other type, and with a named type on a component (`t-n = COND i( … )`), the result is converted to the type of the
`COND` first and then moved. After an exception the target is as it was: `t-n = COND i( WHEN a THEN 'abc' )` keeps `t-n`. The
value takes both conversions, so a `p` with two decimals gets 2.00 from `COND i( WHEN a THEN '2.345' )`.

The same holds for a component in a `VALUE`, for a `COND` behind `BASE` and for a `COND` as the result of another.

As the operand of any other statement the result is a value of its own: `LOOP AT COND #( WHEN a THEN t )` runs over a copy
of `t`, and behind the loop its field symbol still points at the last row of the copy. An operand of `WHERE` is evaluated once, before the
first row; one in the condition of `WHILE` for every pass.

### THROW

`THROW cx( … )` in the place of a result raises the exception and leaves the target as it was; `THROW RESUMABLE cx( … )` does the same
where nothing resumes it. `THROW SHORTDUMP cx( … )` ends the program with `RAISE_SHORTDUMP`. The parentheses are needed, and
`THROW` is always the whole result. It is not part of the milestone: the compiler refuses it.

## LET

`LET h1 = v1 h2 = v2 … IN` declares helper fields for the rest of the expression:

- **Positions**: in front of the first `WHEN` of `COND` and of the operand of `SWITCH`, behind `THEN` and `ELSE`, and as the first
  thing in the parentheses of `VALUE` (in front of `BASE`), `CONV`, `EXACT` and `NEW`. Something must follow it, and there is only one in each
  position. `VALUE` takes it for structures and tables only. Not in `REF`, not in a row of a `VALUE` (`( LET … )`), not in
  a condition or a function.
- **Type and value** are those of `DATA(h) = v`: `LET h = 7 / 2` is the `i` 4, `LET h = 'abc'` a `c` of length 3. A value
  without a type of its own (`VALUE #( )`) is a syntax error.
- **When**: in the order written, before the conditions and **before the target changes**. So helper fields hold old values
  that the expression would lose, and an exception in them leaves the target as it was:

  ```abap
  t = VALUE #( LET h = t IN a = h-b b = h-a ).   " swaps a and b
  ```

  Those behind `THEN` and `ELSE` are evaluated only with their result.
- **Scope**: the rest of the expression or of the result, the inner expressions included. A name that is already declared, in the
  procedure or in an outer `LET`, is a syntax error, as is a declaration of it further down. Components may have the same name.
- **One field for each name**: expressions that follow may use a helper's name again, with the same type. It is the same field
  then. A text literal of another length and a structured
  type with the same components count as the same type, and **the length of the first declaration stays**: behind
  `LET h = 'ab'`, a `LET h = 'wxyz'` gives `wx`. A reference to it (`REF #( h )`) stays valid behind the expression and sees
  the next value.
- **Field symbols**: `LET <h> = t[ … ]` points at the row or component of a table expression; any other right side is a
  syntax error. A row that does not exist raises `CX_SY_ITAB_LINE_NOT_FOUND`. If the target is the table of the row, `t =
  VALUE #( LET <h> = t[ 2 ] IN ( <h> ) )`, the row is gone when it is read, and the program ends with
  `GETWA_NOT_ASSIGNED`; with `BASE t` it is still there.

## FOR

`FOR` stands in a `VALUE` of a table and in `REDUCE`, and repeats what is behind it:

```abap
VALUE type( [LET … IN] [BASE itab] FOR … [FOR …] rows )

FOR wa|<fs> IN itab [INDEX INTO i] [USING KEY key] [FROM n1] [TO n2] [STEP n] [WHERE ( log_exp )] [LET … IN]
FOR wa|<fs> IN GROUP g [INDEX INTO i] [WHERE ( log_exp )] [LET … IN]
FOR GROUPS [g] OF wa|<fs> IN itab|GROUP g0 [INDEX INTO i] [additions as above]
    GROUP BY key [ASCENDING|DESCENDING [AS TEXT]] [WITHOUT MEMBERS] [LET … IN]
FOR i = start [THEN expr] UNTIL|WHILE log_exp [LET … IN]
```

- All `FOR`s stand together, behind `BASE` and in front of the rows. **Several nest**, the last one is the innermost. A row or an
  assignment `c = v` in front of a `FOR`, a `FOR` behind the rows or inside one, and a `FOR` without rows are syntax errors, as
  is `FOR` in a `VALUE` of a structure.
- Each pass inserts **all the rows behind the `FOR`s**, by the rules of "Tables": several rows, `LINES OF` and the short form are
  possible, and their operands are evaluated for each pass.
- `LET` behind a `FOR` is evaluated for each pass of it and is visible in everything behind it. The helper fields are not visible
  in `THEN` and in the condition of their own `FOR`.
- `#` needs a type from its position as any `VALUE` does: `DATA(u) = VALUE #( FOR … )`, `lines( VALUE #( FOR … ) )` and `FOR l IN
  VALUE #( … )` are syntax errors.

### Over a table

The passes are those of `LOOP AT itab` with the same additions ([table_statements.md](table_statements.md), "LOOP AT";
[secondary_keys.md](secondary_keys.md)):

- The operand behind `IN` is a table, a component, a table expression, a constructor expression with a named type or a
  functional method call. It is evaluated once, as are `FROM`, `TO`, `STEP` and the operands in `WHERE`: when the `FOR` starts, so an inner `FOR`
  evaluates them again for each pass of the outer one. A row that does not exist raises `CX_SY_ITAB_LINE_NOT_FOUND`.
- `FROM` of 0 or less starts at the first row, `TO` of 0 or less gives no pass. A negative `STEP` goes backwards. `STEP` of 0 ends
  the program with `ITAB_ILLEGAL_STEP_SIZE`; the literal 0 is a syntax error, and so is `WHERE` with a `STEP` other than 1 and
  -1. `FROM` and `TO` by a hashed key are syntax errors.
- `WHERE` is the last addition, once, in parentheses. On the left of each comparison stands a component of the row or
  `table_line`. The loop's own variable is not allowed in it, that of an outer `FOR` is. A name on the left is the component, the same name on the
  right the variable.
- `INDEX INTO i` gives the line number of the row in the order of the key, 0 for a hashed key.
- A work area is a copy of the row. A field symbol points at the row, also behind the expression if it is passed on as a
  reference (`REF #( <l>-n )`).

### With a condition

- `i` has the type and the value of `DATA(i) = start`: `FOR i = 7 / 2` starts with the `i` 4.
- **`UNTIL`** is checked **behind** each pass, with the next value: there is always a first pass. `FOR i = 1 UNTIL i = 3` runs for 1 and 2,
  `FOR i = 5 UNTIL i > 3` for 5, and `FOR i = 1 UNTIL i = 1` never ends. **`WHILE`** is checked in front of each pass, the first one included.
- **`THEN expr`** is the assignment `i = expr` between the passes, by the rules of "Where the value is built": for a structure `i`,
  `THEN VALUE #( n = i-n + 1 )` is built in `i` and reads the component after it was cleared. `VALUE #( BASE i n = i-n + 1 )` counts.
- **Without `THEN`**, 1 is added. This is possible for `i`, `b`, `s`, `p`, `n`, `d`, `t`, `f`, `decfloat16` and `decfloat34`, and a
  syntax error for `int8`, text, byte and structured types. A value too large raises the exception of the assignment:
  `CX_SY_ARITHMETIC_OVERFLOW` for `i`, `CX_SY_CONVERSION_OVERFLOW` for `b`.
- There is one variable, no field symbol, and `THEN` stands in front of `UNTIL` or `WHILE`.

### Groups

`FOR GROUPS` forms the groups of `LOOP AT … GROUP BY` ([grouping.md](grouping.md)), with the same keys, `GROUP SIZE` and
`GROUP INDEX`, and the same order of groups and members. All rows are read and their keys evaluated before the first pass.

- **With a name `g`**, `g` holds the key and `i` counts the groups from 1. The variable behind `OF` is initial then, a
  field symbol unassigned.
- **Without one**, the variable behind `OF` is the representative, the first row of the group, and stands for the group. `i` is the line
  number of this row.
- `FOR m IN GROUP g` runs over the members, in a further `FOR`, in a `VALUE` or `REDUCE` inside a row, and for a group
  of a `LOOP … GROUP BY` around the statement. `i` is the line number in the table, not in the group. `FOR GROUPS … IN GROUP g` forms groups
  of the members. Neither takes `USING KEY`, `FROM`, `TO` or `STEP`.
- In a `VALUE`, the `FOR` directly behind a `FOR GROUPS` is one over a group (`IN GROUP`) or another `FOR GROUPS`; one over a table may
  only come behind that, and one with a condition nowhere behind a `FOR GROUPS`. Anything else is a syntax error. `REDUCE` takes a
  `FOR` with a condition there too. In front of `FOR GROUPS` any `FOR` may stand.
- `WITHOUT MEMBERS` stands behind the order and needs a name `g`; its groups have no `IN GROUP`. Members of the groups of an
  expression (`IN VALUE t0( … )`) are a syntax error too, the groups are not. `i` is not allowed in the key.
- The groups of the target, with members, cannot be formed while rows go into it: `t = VALUE #( BASE t FOR GROUPS g OF l IN t
  GROUP BY l-a ( a = g ) )` ends the program with `TABLE_ILLEGAL_STATEMENT`. `WITHOUT MEMBERS` or a value built aside is fine.

### The target in a FOR

"Where the value is built" holds for `VALUE` with `FOR` unchanged, and it matters more here, because the table read is so often the target:

```abap
t = VALUE #( FOR l IN t WHERE ( n > 1 ) ( l ) ).              " empty: t was cleared first
t = VALUE #( LET h = t IN FOR l IN h WHERE ( n > 1 ) ( l ) ). " the rows with n > 1
```

- `FROM`, `TO`, `WHERE` and a function such as `lines( t )` read the cleared target as well. After an exception the target keeps the
  rows of the passes so far.
- **`BASE t FOR l IN t`** runs over the table it inserts into: the loop reaches the rows appended, and without a bound it never
  ends. `TO lines( t )` gives one, as it is evaluated once. In a sorted table a row inserted in front of the current one moves the loop's
  position, as in `LOOP AT`.
- A value built aside reads the old rows, and an exception leaves the target as it was.
- `LET <h> = t[ 1 ]` and field symbols into the target lose their row as described under "LET" and "System fields and the
  surroundings", and so does the `LOOP AT t ASSIGNING` around it (`TABLE_FREE_IN_LOOP`).

### Variables and system fields

- **Scope**: the variables of a `FOR` are visible in everything behind it, up to the end of the expression. Their names follow the
  rules of the helper fields of `LET`: one variable for each name in the procedure, which later expressions may use again with the same type; a
  name that is declared otherwise is a syntax error, as is the use behind the expression.
- **References**: `REF #( i )` in each row points at the same variable, which holds its last value behind the expression: for `FOR i = 1
  UNTIL i > 3` the 4 that ended it. A reference to a work area sees the last row. The variable of `INDEX INTO` then holds the position at
  which the loop ended, past the last row: 4 for a table of three rows, 3 with `TO 2`, 0 with `STEP -1`.
- `sy-tabix`, `sy-index` and `sy-subrc` stay as they are, with one exception: **behind** the passes of a `FOR GROUPS` that kept
  members of at least one group, `sy-subrc` is 0. `WITHOUT MEMBERS` and an empty table leave it alone.

## REDUCE

```abap
REDUCE type( [LET … IN]
             INIT x1 = v1|x1 TYPE t1|<x1> = t[ … ]|<x1> TYPE t1  x2 …
             FOR … [FOR …]
             NEXT x1 = expr  x2 += expr … )
```

- `INIT` gives the variables their start values, the `FOR`s run by the rules above, and each pass does the assignments behind
  `NEXT`. The result is the **first variable** behind `INIT`, converted to the type. Without a pass it is its start value.
- At least one variable, one `FOR` and one assignment. Nothing follows the parenthesis (`REDUCE r( … )-n` is a syntax error), and
  `REDUCE` is no operand of `MOVE … TO`.

### INIT

- `x = v` has the type and value of `DATA(x) = v`. So `INIT s = 0` sums as an `i`, and `INIT s = ''` is a `c` of length 1 that cuts
  every text to it; ``INIT s = `` `` is a string. `x TYPE t` is initial, with `c` of length 1; `LENGTH`, `TYPE REF TO`, `LIKE` and `VALUE` are syntax
  errors.
- `<x> = t[ … ]` points at the row or component of a table expression, as in `LET`; `<x> TYPE t` is unassigned.
- **The variables are visible behind `NEXT` only**: not in another start value, not in an operand or condition of a `FOR`, and not in a `LET`
  there.

### NEXT

- The assignments are done **in the order written** and see the ones before them.
- Every variable of `INIT` is assigned, the whole of it or a component, and no target twice; a component beside its structure counts as twice.
  Other variables cannot be assigned.
- The target is a variable, a component or a subfield; the operators are `=`, `+=`, `-=`, `*=`, `/=` and `&&=`.
- `s = VALUE #( … )` is built in `s`: `s = VALUE #( ( l ) )` keeps only the last row, `s = VALUE #( BASE s ( l ) )` collects them all.
- `<x> = t[ … ]` points the field symbol at another row, it does not write the row; `<x>-n = …` writes it. If the result is a field symbol
  that is not assigned, the program ends with `GETWA_NOT_ASSIGNED`.

### The type

`REDUCE type( … )` has the type named, which is not generic. `#` stands for:

| Position | Type |
|---|---|
| the right side of `=`, a component or a row in a `VALUE`, `BASE` and `LINES OF`, the work area of `APPEND`, `INSERT` and `MODIFY`, a component behind `WITH KEY` | the type of the position |
| `DATA(u)`, an operand of a calculation, of `&&` and of a string template, a result of a `COND` with a type, `strlen( )`, `lines( )` | the type of the first variable |
| an operand of a comparison, of `BETWEEN` and `IS INITIAL`, of `WHERE`, of `CASE` and `SWITCH`, `LOOP AT`, `APPEND LINES OF`, behind `IN` of a `FOR` | a syntax error |

Where the position has a type, the first variable may start with `#` of it: `t = REDUCE #( INIT s = VALUE #( ) … )`. Where it has none,
a calculation as the first start value is a syntax error, as is `TYPE c`: `DATA(u) = REDUCE #( INIT s = 7 / 2 … )`.

### The result

The target is written **once, at the end**. The whole expression reads its old value, and an exception before the end leaves it as it
was, for `#` too. This is the difference to `VALUE`:

```abap
t = REDUCE #( INIT s = VALUE #( ) FOR l IN t WHERE ( n > 1 ) NEXT s = VALUE #( BASE s ( l ) ) ).   " the rows with n > 1
```

- The end is the move of the first variable to the target. With `#`, or the target's own type on a whole data object, it leaves in
  the target what that move leaves: `x = REDUCE #( … )` raises `CX_SY_CONVERSION_NO_NUMBER` with 0 in `x` if the variable holds
  `abc`. With any other type, and with a named type on a component, the variable is converted to the type first: that exception leaves the
  target as it was, and a value takes both conversions.
- A move of rows that give a unique key a duplicate ends the program with `ITAB_DUPLICATE_KEY`.
- A table target gets new rows: field symbols into it are unassigned, and a `LOOP AT t ASSIGNING` around it ends the program with
  `TABLE_FREE_IN_LOOP`. A write of a whole row or of a key component of a sorted or hashed table ends it with
  `MOVE_TO_LIT_NOTALLOWED_NODATA`, behind the passes.
- As a component of a `VALUE` built in the target, `REDUCE` reads what that target holds by then: `t = VALUE #( ( n = REDUCE #( INIT s = 0
  FOR l IN t NEXT s = s + 1 ) ) )` counts the rows of the cleared `t`.
- A table given by `REDUCE` as the operand of a statement exists only for that statement, as with `VALUE`.

## FILTER

```abap
FILTER type( itab [USING KEY k] [EXCEPT] WHERE c1 op f1 [AND c2 op f2 …] )
FILTER type( itab [USING KEY k] [EXCEPT] IN ftab [USING KEY kf] WHERE c1 op g1 [AND c2 op g2 …] )
```

The result is a new table with rows of `itab`: those that meet the condition, or with `EXCEPT` those that do not. Every component of
`itab` in the condition is called `c` here, and `table_line` is one too.

### The key and the condition

- The basic form needs a sorted or a hashed key of `itab`: its primary key, or the one behind `USING KEY`. The form with `IN` needs
  one of `itab` (behind `USING KEY` in front of `IN`) or of `ftab` (its primary key, or the one behind `USING KEY` behind it).
- **Only components of that key are compared**, each once, in any order, joined by `AND`; a `LET` is not possible. With a hashed key all of them are, with `=`
  only; with a sorted key an initial part of them, with `=`, `<>`, `<`, `<=`, `>`, `>=` or their names `EQ` to `GE`. The basic form also has
  `IS INITIAL`, and with a sorted key `IS NOT INITIAL`.
- There is no `OR`, `NOT`, `BETWEEN`, `IN`, `CP` or any other operator of texts, no parenthesis, and no dynamic condition. The component
  of a structure in the key is written `s-a`.
- A data object or a literal on the right has to be compatible with the component: the same type, length and decimals, so `'ab '` fits a
  `c` of length 3 and `'ab'` does not, and a number literal fits an `i`. A constructor expression or a calculation has no such limit.
  Its value is converted to the type of the component, and a calculation is done in that type: with `n` an `i`, `n = 7 / 3`
  compares with 2.
- With `IN` the right side is a component of `ftab`, or `table_line`. It is compatible with the component on the left.
- `USING KEY k` and `EXCEPT` behind `itab` can change places in the basic form; with `IN`, `USING KEY k` comes first.
- A **subfield** of a component on the left side, `c(1) = 'a'`, is refused, as is a condition of any other form than these.

### The result

- A row meets the condition of the basic form if **every** comparison holds. With `IN`, it does if **at least one row** of `ftab` meets
  every comparison with it, so a row is in the result once, however many rows of `ftab` fit. With an empty `ftab` the result is empty,
  and with `EXCEPT` it has every row.
- `EXCEPT` gives exactly the other rows, for every operator and every kind of key.
- The rows come **in the order of `LOOP AT itab`** with the key of `itab` that is used: the one behind `USING KEY`, otherwise the primary
  key. A key of `ftab` has no effect on the order.
- They are inserted into the result as by `INSERT LINES OF … INTO TABLE`, each converted to the row type of the result: a sorted result puts them in its
  order, with rows of an equal key in the order in which they came. A duplicate of a unique key, primary or secondary, ends
  the program with `ITAB_DUPLICATE_KEY`, and a component that cannot be converted ends it with the runtime error of that conversion,
  such as `CONVT_NO_NUMBER`.

### The type

`FILTER type( … )` has the type named, a table type that is not generic. `#` is the type of the position where that is a table type. Where the position
has none, as behind `DATA(u) =`, `LOOP AT`, `LINES OF` and `IN`, in `lines( )` and in a comparison, it is the type of `itab`, which is
then a data object and not a constructor expression with `#`. The row type of `itab` has to be convertible to that of the result.

`FILTER` stands where a table is read: on the right side of `=`, in a `VALUE`, behind `BASE`, `LOOP AT`, `LINES OF` and `IN`, as an argument. It is
no operand of `MOVE … TO`, and neither a component nor a row can be read behind the parenthesis (`FILTER t( … )[ 1 ]`).

### Evaluation and the target

- `itab` is evaluated first, then `ftab`, then the operands of the condition in the order written. **Every one is evaluated once**,
  also if `itab` is empty or an earlier comparison decides.
- The result is always **built aside** and then moved to the target, for `#` too. So `t = FILTER #( t WHERE … )` filters the old rows, and an
  exception leaves the target as it was. This is the difference to `VALUE` and `CORRESPONDING`.
- In a component or behind `LINES OF` in a `VALUE` built in the target, `FILTER` reads what that target holds by then: `t = VALUE #( ( LINES OF
  FILTER #( t WHERE … ) ) )` filters the cleared `t`. Behind `BASE` it reads the old rows, as `BASE` is evaluated before the target is cleared.
- A table target gets new rows: field symbols into it are unassigned, references to its rows are no longer bound, and a
  `LOOP AT t ASSIGNING` around it ends the program with `TABLE_FREE_IN_LOOP`.
- An `itab` or `ftab` given by a field symbol that is not assigned ends the program with `GETWA_NOT_ASSIGNED`, one given by an initial
  reference with `DATREF_NOT_ASSIGNED`.
- `sy-subrc` and `sy-tabix` keep their values.
