# Constructor expressions

`VALUE` for structures and internal tables, and the initial value of any type. Specified with step 9 of milestone 2
([compiler_roadmap.md](../compiler_roadmap.md), [milestone2_plan.md](../milestone2_plan.md)), from the keyword
documentation (`abenconstructor_expression_value`, `abenvalue_constructor_params_init`,
`abenvalue_constructor_params_struc`, `abenvalue_constructor_params_itab`, `abenvalue_constructor_params_lspc`).
`VALUE` with one table expression in the parentheses, also with `OPTIONAL` or `DEFAULT`, is in
[table_expressions.md](table_expressions.md).

Not here yet, parts of step 9 of their own: `LET`, `FOR`, `REDUCE`, `FILTER`, `COND` and `SWITCH` with structures and
tables, and `CORRESPONDING`.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`value_constructor.tsv`](../../runtime/go/abap/testdata/value_constructor.tsv) | 732 | initial values of every kind of type; structures with components of every elementary type, nested ones, tables and references; `BASE` with structures, texts, numbers, table expressions and tables of other types; rows of standard, sorted and hashed tables and of tables with secondary keys, given by components, as data objects and as expressions; the short form; `LINES OF` with `FROM`, `TO`, `STEP` and `USING KEY`; duplicates of unique keys; a right side that reads the target; exceptions in the middle; targets that are variables, components, rows, field symbols and dereferences, also in a loop over the table; `VALUE` as an operand of the statements on tables, of comparisons and of functions; the syntax errors |

The cells run on the generic path (`runtime/go/abap/value_constructor.go`): 133 are syntax errors, and the other 599 pass.
End to end 597 run, all passing. Not run besides the syntax errors: an ambiguous statement, which abap2go refuses
([abaplint_ambiguous_parsing.md](../abaplint_ambiguous_parsing.md)), and `t = w = VALUE #( x = … )`, where abaplint
gives `#` the type of `t` ([arcanist123/abaplint#149](https://github.com/arcanist123/abaplint/issues/149)).

The compiled form is made of the statements the compiler has already: a value built in its target is a `CLEAR` or a
move of the start value and an assignment per component or an insertion per row; one built aside is the same on a
variable of its own, which is then moved. Only the rows of a table have an `INSERT` of their own that raises for a duplicate
(`runtime/go/abap/typed_construct.go`).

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
