# Assigning components by name

`MOVE-CORRESPONDING` on structures and internal tables, with `EXPANDING NESTED TABLES` and `KEEPING TARGET LINES`
(step 3 of milestone 2, 2026-12-11). The keyword documentation page is `abapmove-corresponding`; its executable
examples are `abenmove_corresponding_struc_abexa`, `abenmove_corresponding_abexa` and
`abencorresponding_variants_s_abexa`. The component operator `CORRESPONDING` (step 9) is in the
second part of this file. Not part of milestone 2: `EXACT`, generic
operands (field symbols of type `any`, formal parameters), `CASTING`, customizing includes and meshes. The name of a
group that `INCLUDE … AS name` defines is not a component here: the components it spans take part by their names with
the suffix, and the group as an operand is a structure of the included type with its names (2026-12-11, keyword
documentation, `abapinclude_type`; [tables.md](tables.md), "Structures"). The cells are in
`runtime/go/abap/testdata/move_corresponding.tsv`.

## The two forms

`MOVE-CORRESPONDING src TO dst` takes two structures or two internal tables. Any other pair is a syntax error, and so
is a pair of components of the same name that do not convert into each other (a table component and an elementary
one, two tables whose rows do not convert, a row that is no structure and a structured row that do not convert). As
ABAP code is assumed valid ([aot_for_abap.md](../aot_for_abap.md), "Valid input is assumed"), abap2go does not check
these.

## Structures

The components of `dst` are taken **in their order**; each that has a component of the same name in `src` takes it.
Components without a partner are left as they are, and a pair of structures without a common name changes nothing.
For a pair `comp`:
- **two structures** are resolved in turn by the same rule, down to the lowest common level: `src-s-b` goes to
  `dst-s-b`, whatever else `s` holds on either side;
- **a structure and an elementary component** are moved as a whole, `dst-comp = src-comp`, by the conversion rules
  of structures ([conversion.md](conversion.md), "Structures"): `s` of `c1 c2` holding `x` and `yz` gives `xyz` in a
  `c3` or a `string`, and a `c3` gives a structure of `c1 c2` its characters;
- **two tables** are moved as a whole, `dst-comp = src-comp`, by the conversion rules of tables: the rows of `src-comp`
  replace those of `dst-comp`, converted to its row type and put in by its key (a sorted table in the order of its
  key, rows of an equal key in their order);
  - with `KEEPING TARGET LINES` the rows of `src-comp` are added to those `dst-comp` holds, as a block: appended to a
    standard or a hashed table, in the order of the key of a sorted one, in front of the rows of an equal key it held;
  - with `EXPANDING NESTED TABLES` the two tables are moved by the table form below (with `EXPANDING`, and with
    `KEEPING TARGET LINES` where it is given), at every level. **An empty `src-comp` leaves `dst-comp` as it is**: its
    rows are kept, also without `KEEPING TARGET LINES`;
- **any other pair** is a move, `dst-comp = src-comp`, with its conversion and its exceptions.

**An exception** of a move ends the statement: the components before it in the order of `dst` keep what they were
given, the failing one what the move leaves in its target ([conversion.md](conversion.md), "The target after an
exception"), and the components behind it keep their values. `x`, `y`, `z` of `c3` holding `abc`, `5`, `7` into
`z`, `y`, `x` of `i` holding 1, 2, 3 raise `CX_SY_CONVERSION_NO_NUMBER` and leave 7, 5, 0.

`MOVE-CORRESPONDING s TO s` changes nothing. The operands may be components, `MOVE-CORRESPONDING a-s TO b-t`.

## Internal tables

`MOVE-CORRESPONDING itab1 TO itab2` assigns the rows of `itab1` to new rows of `itab2`. It changes nothing where the
row types have no component name in common: two structured rows without a common name, or a structured row and one
that is no structure. A row that is no structure counts as one component of a name all such rows share, so two
tables of non-structured rows have it in common. Otherwise:
1. `itab2` is cleared, unless `KEEPING TARGET LINES` is given; an empty `itab1` clears `itab2` too.
2. Every row of `itab1`, in the order of `itab1` (that of its key for a sorted table), gives `itab2` a row: an initial
   row of its row type that takes the source row's components by the rules of the structure form (the
   addition `EXPANDING NESTED TABLES` passed on, `KEEPING TARGET LINES` not: a nested table of the new row is always
   filled from scratch). A row that is no structure is moved, `row2 = row1`, or with `EXPANDING NESTED TABLES` a table
   row is moved by this form in turn.
3. The new rows go into `itab2` as a block: appended to a standard or a hashed table in their order, into a sorted
   table each at the place of its key, the new rows of an equal key in their order and in front of the rows of that
   key `itab2` held. A unique key that would hold a duplicate, among the new rows or with a row `itab2` held, ends
   the program with the runtime error `ITAB_DUPLICATE_KEY`, and `itab2` is not changed by the block.

**An exception** of a move in step 2 stops the assignment: the row it is raised in keeps what it was given up to
there, as in the structure form, and the rows behind it stay initial. Steps 1 and 3 still happen, so `itab2` gets a
row for every row of `itab1` and keeps the order of its key, and then the exception is raised; it can be caught with
and without `KEEPING TARGET LINES`. `<[1] [abc] [3]>` of `c3` into a table of `i` holding 9 raises
`CX_SY_CONVERSION_NO_NUMBER` and leaves `<1 0 0>`, with `KEEPING TARGET LINES` `<9 1 0 0>`; into a sorted table of `i`
with a non-unique key, `<[3] [abc]>` and `KEEPING TARGET LINES` leave `<0 3 5>` where it held 5. A duplicate under a
unique key in step 3 ends the program first.

`MOVE-CORRESPONDING itab TO itab` changes nothing, with or without `KEEPING TARGET LINES`.

## The compiled form

Both operands' types are known at build time, so the compiler resolves the names then. The structure form is the
moves of the pairs of components, in the order of `dst`, each compiled as a move between them. Two tables, of the
table form or nested with `EXPANDING NESTED TABLES`, become `abap.CorrespondingRows`: a function literal assigns a
source row to a new row by the same rules, and the runtime clears the target, collects the block, puts it in by the
key of the target and raises the exception of a row afterwards. A nested table without `EXPANDING NESTED TABLES` is
moved as a whole; into one of another kind or key, or with `KEEPING TARGET LINES`, by `abap.MoveRows` for rows of the same
type, and for others by the conversion of the rows. A table expression as an operand is searched once, in front of the moves.

# The component operator CORRESPONDING

`CORRESPONDING type( … )` and `CORRESPONDING #( … )` build a structure or an internal table from the components of another
(step 9 of milestone 2, 2026-12-17). The keyword documentation pages are `abenconstructor_expr_corresponding`,
`abencorresponding_constr_arg_type`, `abencorresponding_constr_mapping` and `abencorresponding_constr_dupl`. The components
are assigned by the rules of `MOVE-CORRESPONDING` above; this part says what the operator adds. Not part of milestone
2: `EXACT`, the form with a lookup table (`FROM … USING`), the RAP forms and `CL_ABAP_CORRESPONDING`.

The cells are in `runtime/go/abap/testdata/corresponding.tsv`, 999 of them, and run on the generic path
(`runtime/go/abap/corresponding.go`, `corresponding_operator_test.go`): 110 are syntax errors, the other 889 pass. End to end
880 run, all passing. Not run besides the syntax errors: 9 with `DISCARDING DUPLICATES` in a mapping, which abaplint does not
parse ([arcanist123/abaplint#169](https://github.com/arcanist123/abaplint/issues/169)).

## The form

```
CORRESPONDING type|#( [DEEP] [[APPENDING] [BASE] ( base )] operand [DISCARDING DUPLICATES]
                      [MAPPING …] [EXCEPT …] )
```

- The type is a structure or a table type, and the operand is of the same kind: a structure gives a structure, a table a table.
  `#` is the type the operand position asks for, as for `VALUE` ([constructors.md](constructors.md), "The type"). Where there
  is none, it is a syntax error; the type of `base` does not count as one.
- The operand is a general expression: a data object, a table expression, another constructor expression or a method call.
  A `#` inside it that has no type of its own is a syntax error.
- The additions stand in this order. `DEEP` together with `MAPPING` or `EXCEPT` is a syntax error, and so are `BASE` and `APPENDING`
  without parentheses, `LET`, and anything behind the closing parenthesis.
- The operator is an operand of every general expression position, with the exceptions `VALUE` has.

## The value

1. The operands behind `DEFAULT` are evaluated, in the order they are written.
2. The new value is initial, or is assigned the value of `base`, as by `=`.
3. The operand is evaluated. Without `BASE` this is done before the target is cleared.
4. A structure takes the components of the operand by name, in the order of its own components. A component without a partner
   stays initial, or keeps its value from `base`. A table gets a row for each row of the operand, behind the rows
   of `base`, put in as a block by its key as with `KEEPING TARGET LINES`.

So `t = CORRESPONDING #( BASE ( t ) s )` is `MOVE-CORRESPONDING s TO t`, and for tables that with `KEEPING TARGET LINES`.

**No component in common**: a structure stays initial or as `base` gave it. A table gets no row: it is empty, or holds the
rows of `base`. `MOVE-CORRESPONDING` changes nothing there, the operator gives a new value. With `MAPPING` or
`EXCEPT` every row of the operand gives a row, also where none of its components is assigned: `EXCEPT *` gives initial rows.

**Nested tables**, components of the same name that are both tables:

| Addition | The nested table of a structure |
|---|---|
| none | moved as a whole, `dst-comp = src-comp` |
| `DEEP`, `MAPPING` or `EXCEPT` | assigned row by row by name, as with `EXPANDING NESTED TABLES`; an empty source table leaves the rows `base` gave |
| `APPENDING ( base )` | keeps the rows `base` gave and gets those of the source table behind them, converted as a whole, also where the row types have no name in common |
| `DEEP APPENDING ( base )`, or `APPENDING` with `MAPPING` or `EXCEPT` | keeps the rows `base` gave and gets those of the source table by name |

`APPENDING ( base )` and `APPENDING BASE ( base )` are the same. It reaches the nested tables of a target structure. A new row of
a target table starts with empty ones, so there `APPENDING` does what `BASE` does.

## MAPPING and EXCEPT

`MAPPING t1 = s1 t2 = s2 …` assigns component `s1` of the operand to component `t1` of the result. All other components are
assigned by name. Both additions set `DEEP` implicitly.

- The components are still assigned in the order of the result, not in the order written.
- `s1` is assigned by its own name too, where the result has such a component that is not itself on the left side of the mapping or behind
  `EXCEPT`: with `a = b`, both `a` and `b` take `b`.
- `t1 = DEFAULT expr` assigns `expr`. `t1 = s1 DEFAULT expr` assigns `expr` where `s1` is initial. `expr` is evaluated once, before
  anything else, whether or not it is needed and also if the operand has no row: `t = CORRESPONDING #( s MAPPING a =
  DEFAULT t-b b = DEFAULT t-a )` swaps `a` and `b`. Its type has to be compatible with that of `t1`.
- `( t1 = s1 MAPPING … EXCEPT … )` gives a nested structure, or the rows of a nested table, a mapping of their own.
  Without one, what is below is assigned by name. A nested mapping needs the parentheses, and the parentheses need a nested mapping.
- `EXCEPT t1 t2 …` leaves these components of the result unassigned, `EXCEPT *` all that are not on the left side of the
  mapping. An `EXCEPT` behind a nested mapping belongs to the outer level, whatever the nested mapping holds.
- For an operand whose rows are no structures, `table_line` is the row: `MAPPING n = table_line`.
- **Syntax errors**: a component twice on the left side or behind `EXCEPT`, or on both; a name that is no component; a component of
  a component (`s-a`); an empty list; `EXCEPT` in front of `MAPPING`.

## DISCARDING DUPLICATES

Without the addition, rows that give a unique primary or secondary key a duplicate, among themselves or with the rows of `base`,
end the program with `ITAB_DUPLICATE_KEY`, which cannot be caught.

With it the rows are inserted one by one, as by `INSERT … INTO TABLE`, and a row that would be a duplicate is left out, so the
rows of `base` and the first of the new rows stay. In a sorted table with a non-unique key each row goes in front of the rows of an
equal key, where the block without the addition keeps its order. The rows of `base` itself are assigned in front of it: a
duplicate among them ends the program.

| Written | Holds for |
|---|---|
| `itab DISCARDING DUPLICATES` | the new table |
| `DEEP itab DISCARDING DUPLICATES` | the new table and the nested tables of its rows |
| `t1 = s1 DISCARDING DUPLICATES` in a mapping, also in parentheses | the nested table `t1`, of a structure or of the rows |
| `DEEP struct DISCARDING DUPLICATES` | nothing |

With a mapping the addition behind the operand holds for the new table only, not for the nested ones.

## Exceptions

A component that does not convert raises the exception of its move, which can be caught. What a target the value is built in holds
then is as for `MOVE-CORRESPONDING`: in a structure the components in front of the failing one are assigned, the others
initial or as `base` gave them; a table has a row for every row of the operand, those behind the failing one initial, in the order of its
key. A duplicate that such rows give a unique key ends the program first. With `DISCARDING DUPLICATES` the failing row is the last
one inserted.

## Where the value is built

In the target or aside, by the rules for `VALUE` ([constructors.md](constructors.md), "Where the value is built"): `#`, and for a
whole data object its own type, is built in the target, any other type aside. What differs:

- **The operand is an expression**: it is evaluated before the target is cleared, so it reads the old values, and an exception
  in it leaves the target unchanged. With `BASE` the target holds the start value by then.
- **The operand is the target**, by the same name (`t = CORRESPONDING #( t … )`, also `<f>`, `d->*`, `t-s` and `t[ 2 ]`):
  - without a mapping nothing is assigned, and with `BASE ( w )` the target takes the value of `w` and nothing else;
  - with one the operand is a copy taken after `BASE` was assigned, so components can be swapped: `t = CORRESPONDING
    #( t MAPPING a = b b = a )`.
- **The operand is the target under another name**, a field symbol or a dereference that points at it:
  - with a mapping the program ends with `CORRESPONDING_SELF`;
  - without one, a structure is cleared before it is read, so that it ends initial, or as `BASE` gave it; a table keeps its rows.
- **In a `LOOP` over the target table** a value built in the target without `BASE` ends the program with `TABLE_FREE_IN_LOOP`, also
  in `LOOP … INTO`. `BASE ( t )` with the target itself keeps its rows, and the loop goes on. Any other `BASE`, and the target as its own
  operand with a mapping, replace the rows as a move does ([table_statements.md](table_statements.md), "LOOP AT").
- **A row with a protected key** (a row of a sorted or hashed table behind `<f>` or `d->*`) can be written only with itself behind `BASE` and
  without assigning a key component, `<f> = CORRESPONDING #( BASE ( <f> ) w EXCEPT a )`. Anything else ends the program with
  `MOVE_TO_LIT_NOTALLOWED_NODATA`.

`sy-subrc` and `sy-tabix` are not changed.

## The compiled form

The compiler resolves names, `MAPPING` and `EXCEPT` at build time; nothing of them is left in the program. The operands behind
`DEFAULT` are assigned to variables in front of the rest. A structure is a `CLEAR` or a move of the value behind `BASE`, and
the moves of the pairs of components; a `DEFAULT` behind a component is a condition around its move. A table becomes `abap.BuildCorresponding`
(`runtime/go/abap/typed_corresponding.go`): a function literal assigns a source row to a new row, as for
`MOVE-CORRESPONDING`, and the runtime puts the rows in as a block, or one by one with `DISCARDING DUPLICATES`.

- The target as its own operand is recognized by its name. With a mapping the operand is copied to a variable first.
- The target under another name is possible only behind a field symbol, a reference or a row. There `abap.CorrespondingSelf` compares
  the places at run time, for structures of compatible types only, and `abap.BuildCorresponding` does so for tables.
- A method call as the operand is taken into a variable. Inside an operand of a calculation, a condition, a function or a method call it
  is refused, as for `VALUE`.
- `EXACT` is refused.
