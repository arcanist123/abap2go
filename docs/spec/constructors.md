# Constructor expressions

`VALUE` for structures and internal tables, and the initial value of any type; `COND` and `SWITCH`; `LET`. Specified with
step 9 of milestone 2 ([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)), from the keyword
documentation (`abenconstructor_expression_value`, `abenvalue_constructor_params_init`,
`abenvalue_constructor_params_struc`, `abenvalue_constructor_params_itab`, `abenvalue_constructor_params_lspc`,
`abenconditional_expression_cond`, `abenconditional_expression_switch`, `abenconditional_expression_result`,
`abaplet`).
`VALUE` with one table expression in the parentheses, also with `OPTIONAL` or `DEFAULT`, is in
[table_expressions.md](table_expressions.md).

Not here yet, parts of step 9 of their own: `FOR`, `REDUCE`, `FILTER` and `CORRESPONDING`.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`value_constructor.tsv`](../../runtime/go/abap/testdata/value_constructor.tsv) | 732 | initial values of every kind of type; structures with components of every elementary type, nested ones, tables and references; `BASE` with structures, texts, numbers, table expressions and tables of other types; rows of standard, sorted and hashed tables and of tables with secondary keys, given by components, as data objects and as expressions; the short form; `LINES OF` with `FROM`, `TO`, `STEP` and `USING KEY`; duplicates of unique keys; a right side that reads the target; exceptions in the middle; targets that are variables, components, rows, field symbols and dereferences, also in a loop over the table; `VALUE` as an operand of the statements on tables, of comparisons and of functions; the syntax errors |
| [`cond_switch.tsv`](../../runtime/go/abap/testdata/cond_switch.tsv) | 737 | `COND` and `SWITCH` with elementary types, structures, tables and references; the type of `#` in every operand position; the order of evaluation; which target is written and what it holds after an exception; constants of `SWITCH`; nested ones, and in and around `VALUE`; as operands of statements, conditions, functions and string templates; rows with protected keys, loops over the target; `LET` in `COND`, `SWITCH`, `VALUE`, `CONV` and `EXACT`, its types, scope and field symbols; `THROW`; the syntax errors |

The cells of `value_constructor.tsv` run on the generic path (`runtime/go/abap/value_constructor.go`): 133 are syntax errors, and the other 599 pass.
End to end 597 run, all passing. Not run besides the syntax errors: an ambiguous statement, which abap2go refuses
([abaplint_ambiguous_parsing.md](../abaplint_ambiguous_parsing.md)), and `t = w = VALUE #( x = … )`, where abaplint
gives `#` the type of `t` ([arcanist123/abaplint#149](https://github.com/arcanist123/abaplint/issues/149)).

The cells of `cond_switch.tsv` run on the generic path (`runtime/go/abap/cond_switch_test.go`): 145 are syntax errors, 589
pass, and 3 are not run, with `NEW`, `REDUCE` and `CORRESPONDING` in or around them. End to end 543 run, all passing. Not
run besides the syntax errors and those 3: 16 with `THROW`, 27 that abaplint does not parse or types wrongly
([abaplint_roadmap.md](../abaplint_roadmap.md)), 2 that read `sy-datum` and 1 with a structured constant.

The compiled form of `VALUE` is made of the statements the compiler has already: a value built in its target is a `CLEAR` or a
move of the start value and an assignment per component or an insertion per row; one built aside is the same on a
variable of its own, which is then moved. Only the rows of a table have an `INSERT` of their own that raises for a duplicate
(`runtime/go/abap/typed_construct.go`).

The compiled form of `COND` and `SWITCH` is an `IF` or a `CASE` whose branches assign the result to the target, or `CLEAR` it
where there is none. As an operand they are a function of the procedure that fills a variable and returns it, or, where the
statement takes the operand once, a variable filled in front of it. A helper field is a variable of the procedure, one for each name. The
operand of `SWITCH` is taken into a variable first if it is computed, as that of `CASE`. A method call inside
a `COND` that is an operand of a calculation, a condition or a function is refused.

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
