# Assigning components by name

`MOVE-CORRESPONDING` on structures and internal tables, with `EXPANDING NESTED TABLES` and `KEEPING TARGET LINES`
(step 3 of milestone 2, 2026-12-11). The keyword documentation page is `abapmove-corresponding`; its executable
examples are `abenmove_corresponding_struc_abexa`, `abenmove_corresponding_abexa` and
`abencorresponding_variants_s_abexa`. The component operator `CORRESPONDING` comes with the constructor expressions
(step 9) and follows these rules where the documentation says it does. Not part of milestone 2: `EXACT`, generic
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
moved as a whole; into one of another kind or key, or with `KEEPING TARGET LINES`, by `abap.MoveRows`, which the
compiler takes for rows of the same type only.
