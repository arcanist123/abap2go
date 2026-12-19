# abap2go compiler roadmap

Issue numbers: `abaplint#` = abaplint/abaplint; a bare number belongs to abap2go.

This file is the source of the compiler's status: what it is to do next and what holds while it does. What is done
is in [compiler_history.md](compiler_history.md): the self-hosted compiler (reached 2026-12-06), milestone 1 with its
steps (reached 2026-12-08), the status of the compiler before them and the rule tables specified so far.

## Purpose

**The goal is an AOT compiler for ABAP:** ABAP compiled ahead of time into standalone executables that run at a
speed comparable to Go, with no ABAP application server and no JS runtime (a database, embedded or external, is
allowed), **compiled by a compiler written in ABAP** (2026-11-29), which compiles itself since 2026-12-06 and is
built from its seed ([bootstrap_subset.md](bootstrap_subset.md)). What lasts is the specification, the Go runtime,
the tests and the dump format ([dump_format.md](dump_format.md)). The source is assumed valid ABAP (see "Valid input
is assumed" in [aot_for_abap.md](aot_for_abap.md)). The design is [aot_for_abap.md](aot_for_abap.md). Work on
open-abap-core and work on abaplint are lines of work of their own, each with its rules, priorities and status:
[open-abap-roadmap.md](open-abap-roadmap.md) and [abaplint_roadmap.md](abaplint_roadmap.md).

Priority, when choosing what to pick up next (revised 2026-12-08):
1. **milestone 2** (below): structures, internal tables and every operation on them, the specification of its
   rules first, then the runtime, then the compiler
2. **open-abap-core**: its pure-ABAP classes (RTTI, XML, JSON, HTTP, conversions, ...) are compiled into AOT
   binaries as they are; its kernel and JS parts do not carry over

- ABAP behaviour is the reference. **Classic modern ABAP is the reference**: the current on-premise language with
  its modern syntax (7.40 and later), not ABAP Cloud
- the expected behaviour is worked out (keyword documentation) and written down as tests before it goes into code
  or a PR
- nothing that would stop ABAP from compiling ahead of time: nothing that needs a JS host or a compiler at run time
- every feature is compiled by the ABAP compiler only (`compiler/src`); the frontend (abaplint, the checks of
  `src/check/` and the dump writer) stays TypeScript ([aot_for_abap.md](aot_for_abap.md), "The frontend and the
  dump"). The scope pass is part of the ABAP compiler (2026-12-12); `src/scope/` runs in the frontend until it is
  ported. The compiler's own source may use a feature once the compiler compiles it, where that
  helps; a change of the compiler is followed by `npm run seed`
- out of scope: the transpiler's JS runtime. Its issues matter as cells of the specification (a snippet with
  ABAP's expected behaviour), not as JS fixes, which are tracked with the transpiler, not here
- of the list processor's statements only `WRITE` is in scope (2026-11-26): `ULINE`, `SKIP`, `NEW-LINE`,
  `NEW-PAGE`, `FORMAT`, `POSITION`, `BACK`, `RESERVE`, `TOP-OF-PAGE`, `END-OF-PAGE` and the interactive list events
  are not compiled, and their abaplint issues are not picked up
- **`WRITE` takes strings only (2026-11-27):** `WRITE [/] <operand>` with a text literal, a string template or a
  variable of the built-in type `string`; nothing else is compiled. abap2go's list is stdout, not a report on a
  screen, so the classic list formatting buys nothing. Out of scope: `WRITE` of any other type (numbers, `c`, `d`,
  dictionary types, structures), positions and lengths, `AT`, `NO-GAP`, justification, the formatting additions,
  `WRITE … TO` and `DESCRIBE … OUTPUT-LENGTH`. Formatting is written out in a string template
  (`WRITE |{ amount NUMBER = USER }|`, `|{ matnr ALPHA = OUT }|`), so no statement in scope calls a conversion
  exit implicitly (see [aot_for_abap.md](aot_for_abap.md), "Conversion exits: only explicit calls"). The list
  layout already ported stays: one blank between outputs, `/` starts a line, trailing blanks removed

## Where things stand (2026-12-08)

- **Milestone 1 is reached** (2026-12-08): every operation on elementary fields in a report's `START-OF-SELECTION`
  compiles, and every cell of its rule tables passes on the generic path and end to end as a compiled program.
  Definition, exit criteria and steps: [compiler_history.md](compiler_history.md), "Milestone 1".
- **The compiler is self-hosted** (2026-12-06): written in ABAP, built from its seed (`compiler/seed`), checked by
  compiling its own source into the seed (`test/self_hosting.test.ts`). The TypeScript compiler and the transpiler
  are gone.
- **Structures and tables so far** are those of the bootstrap subset ([bootstrap_subset.md](bootstrap_subset.md),
  [spec/tables.md](spec/tables.md)): structures of elementary and table components, standard tables with an empty key
  and sorted tables, `APPEND`, `INSERT … INTO TABLE`, `READ TABLE … INDEX | WITH TABLE KEY`, `MODIFY … INDEX`,
  `DELETE … INDEX`, `LOOP AT … INTO [FROM]`, `lines( )`, `SPLIT … INTO TABLE` and `concat_lines_of( )`, with 43 cells
  in `structure.tsv` and 413 in `itab.tsv`. Milestone 2 starts from there.
- **Tests**: every cell table runs in about 4 minutes; a change runs the tests of what it touches, its own
  `test/*.test.ts` and the cell tables of the statements it compiles (`CELLS_TABLES`), and CI runs all of them.

## Milestone 2: structures and internal tables

Defined 2026-12-08. **Every operation on structures and internal tables in a report's `START-OF-SELECTION`
compiles, together with the field symbols and data references that point at their rows and components and the
constructor expressions that build them; its results are those of the rule tables, and every cell of the tables is
run on the generic path and end to end as a compiled program.** The milestone is reached when every exit criterion
below holds. What does not affect the milestone is out of scope, abaplint work included, whether it is invalid code
that is accepted or valid code that is rejected; valid code of the milestone that abaplint rejects is an issue on the
fork and a PR upstream. Everything milestone 1 compiles keeps compiling, and the operations of milestone 1 take
components, rows and the new operands wherever ABAP takes an elementary data object.

**The root.** As in milestone 1: a report (`PROG`), and of it only `START-OF-SELECTION`: its blocks and the
statements before the first one. `FORM`, local classes, methods and function modules, and with them structures and
tables as parameters, are a later milestone; the class root (`if_oo_adt_classrun` with `out->write( )`) stays as it
is. Output is `WRITE` of strings and string templates (see "Purpose"). Field symbols and data references come in
with a complete type only, so every operand still has a static type.

**The data.**
- structured types: `TYPES` and `DATA BEGIN OF … END OF`, nested structures, `INCLUDE TYPE | STRUCTURE` with `AS
  name` and `RENAMING WITH SUFFIX`, components of every elementary kind, of a structured type and of a table type;
  `CONSTANTS BEGIN OF … END OF` with `VALUE` per component; `LIKE`, `LIKE LINE OF`, `TYPE LINE OF`; dictionary
  structures (`TABL` of kind structure) and table types (`TTYP`) of the package, as milestone 1 takes data elements
  and domains
- table types: `STANDARD`, `SORTED` and `HASHED TABLE OF` a row of any type of the above (elementary, structured,
  tables), with `DEFAULT KEY`, `EMPTY KEY`, `[UNIQUE | NON-UNIQUE] KEY` of components or `table_line`, secondary
  keys (`WITH [UNIQUE | NON-UNIQUE] SORTED | HASHED KEY name COMPONENTS …`) and `INITIAL SIZE`; ranges tables
  (`TYPE RANGE OF`)
- field symbols with a complete type: `FIELD-SYMBOLS <fs> TYPE | LIKE …` and `FIELD-SYMBOL( )`, `UNASSIGN`
- data references with a complete type: `TYPE REF TO` a type of the above, `DATA( )` from `REFERENCE INTO` and
  `REF #( )`, `CLEAR` of a reference
- inline declarations wherever a statement or expression below takes one (`INTO DATA( )`, `ASSIGNING
  FIELD-SYMBOL( )`, `REFERENCE INTO DATA( )`, `FINAL( )`, the declarations of `FOR` and `LET`)
- `sy-tabix`, `sy-subrc`, `sy-index`, `sy-fdpos`, `sy-tfill` and `sy-tleng` as far as the statements below set them

**The operations**, each with every cell of its rule table, the exceptions and the value a target is left with:
- structures: moves between compatible structures; moves between flat structures and between a flat structure and an
  elementary field by their fragment views, where the views match (mismatching views are build errors,
  [aot_for_abap.md](aot_for_abap.md), "Storage"); `MOVE-CORRESPONDING` with `EXPANDING NESTED TABLES` and `KEEPING
  TARGET LINES`; `CLEAR` and `FREE`; comparisons of structures and `IS INITIAL`; a flat character-like structure
  wherever ABAP takes a character-like operand
- tables as a whole: moves (also between table kinds and keys), `CLEAR`, `FREE`, comparisons of tables, `IS
  INITIAL`, `lines( )`, `DESCRIBE TABLE` with `LINES`, `KIND` and `OCCURS`
- the table statements with their additions and result forms (`INTO`, `ASSIGNING`, `REFERENCE INTO`, `TRANSPORTING
  NO FIELDS`, `CASTING` excepted), on every table kind, by the primary and by secondary keys (`USING KEY`):
  - `APPEND` (a row, `INITIAL LINE`, `LINES OF … [FROM] [TO]`, `SORTED BY`) and `INSERT` (`INTO TABLE`, `INDEX`,
    `INITIAL LINE`, `LINES OF`)
  - `COLLECT`
  - `READ TABLE` with `INDEX`, `FROM wa`, `WITH TABLE KEY`, `WITH KEY` (free key, `BINARY SEARCH`), `COMPARING`
    and `TRANSPORTING`
  - `MODIFY` (`INDEX`, `TABLE`, `TRANSPORTING … WHERE`) and `DELETE` (`INDEX`, `TABLE`, `WHERE`, `FROM … TO`,
    `ADJACENT DUPLICATES … COMPARING`)
  - `LOOP AT` with `FROM`, `TO`, `STEP`, `WHERE`, the control levels `AT FIRST`, `AT LAST`, `AT NEW`, `AT END OF`
    and `SUM`, and `LOOP AT … GROUP BY` with `LOOP AT GROUP`
  - `SORT` with `BY … ASCENDING | DESCENDING` and `STABLE`
- table expressions `itab[ … ]` with an index, a table key, a free key and `KEY name`, chained, as operands and as
  targets, with `CX_SY_ITAB_LINE_NOT_FOUND`, and in `VALUE #( … OPTIONAL | DEFAULT )` and `REF #( … )`; the table
  functions `line_exists( )` and `line_index( )`
- field symbols and references: `ASSIGN` of a variable, a component or a table expression, `->*` and `->comp`,
  `IS ASSIGNED`, `IS BOUND`, `IS NOT INITIAL` of a reference; what a field symbol or reference to a row points at
  after the row is moved, deleted or the table is cleared
- the constructor expressions: `VALUE` (structures and tables, `BASE`, `LINES OF`, nested), `CORRESPONDING`
  (`BASE`, `MAPPING`, `EXCEPT`, `DEEP`, `DISCARDING DUPLICATES`), `FOR` (`IN` with `WHERE`, `INDEX INTO`, `USING
  KEY`, `FOR … UNTIL | WHILE`, `FOR GROUPS`, `IN GROUP`), `REDUCE`, `FILTER` (`EXCEPT`, `IN`, `WHERE`, `USING KEY`),
  `LET`, `COND` and `SWITCH`, on structures, tables and elementary types
- `IN` with ranges tables, in conditions and in `WHERE` ([spec/comparison.md](spec/comparison.md), cells in
  `comparison_in.tsv` and `comparison_in_random.tsv`)
- the table forms of the string statements and functions, without `REGEX` or `PCRE`: `CONCATENATE LINES OF`,
  `SPLIT … INTO TABLE`, `FIND` and `REPLACE … IN TABLE` with `RESULTS`, `concat_lines_of( )`
- `DESCRIBE FIELD` of structures, tables and references, with `COMPONENTS`

Not part of the milestone: generic types (`any`, `data`, `ANY TABLE`, `INDEX TABLE`, `REF TO data`, generic field
symbols, also the cells of `calculation.tsv` and `special_calculation.tsv` with a generic field symbol), `CREATE
DATA` and `NEW`, `ASSIGN COMPONENT` and every dynamic form (`(name)` in `SORT`, `READ TABLE`, `WHERE`, `ASSIGN`,
`GROUP BY`), `CASTING` and every other operation that shows the bytes of a field, `SORT … AS TEXT`, regular
expressions, `THROW` in `COND` and `SWITCH`, boxed components, meshes, the obsolete forms (header lines, `OCCURS`,
`RANGES`, `REFRESH`, `SEARCH itab`, `READ TABLE … WITH KEY = value`, `LOOP AT … WHERE` with a dynamic condition,
`ON CHANGE OF`), `WRITE` of other than strings, `out->write( )` of structures and tables, Open SQL, objects other
than those milestone 1 compiles, RTTI and macros.

**The memory layout.** [spec/storage.md](spec/storage.md) is extended per kind as milestone 1 left it: nested and
deep structures, the three table kinds with their primary and secondary keys, field symbols and data references, each
with its Go representation, its initial value and the invariants every operation keeps (a sorted table in the order
of its key, a unique key without duplicates, every secondary index in step with its table, a reference to a deleted
row not followed). The tests check the invariants after every cell. The byte layout stays as decided
([aot_for_abap.md](aot_for_abap.md), "Storage").

**Data-dependent behaviour** settled before its statement is compiled (see "Data-dependent differences"): `READ
TABLE … BINARY SEARCH` on a table not sorted by the search key and the order of equal keys after `SORT` without
`STABLE` (settled 2026-12-12: stable, as with `STABLE`). The order of the rows of a hashed table is specified by the keyword documentation (insertion order, or that
of the last `SORT`), not data-dependent ([milestone2_plan.md](milestone2_plan.md), "What the runtime lacks").

Exit criteria:
- [ ] the rules of the milestone specified ([spec/tables.md](spec/tables.md), split by subject as it grows) with
  their cells: per statement form, table kind and key kind the result, `sy-subrc` and `sy-tabix`, the exceptions and
  the runtime errors, the value a target is left with, and the boundaries (an empty table, the first and the last
  row, indexes 0, negative and beyond the last row, duplicate keys, rows changed inside a loop); a statement and the
  expression that does the same give the same result where the keyword documentation says they do
- [ ] the structure rules of the conversion and comparison tables: compatibility, fragment views, deep structures,
  `MOVE-CORRESPONDING` and `CORRESPONDING`, comparisons of structures and tables ([spec/conversion.md](spec/conversion.md),
  [spec/comparison.md](spec/comparison.md))
- [ ] every cell of every rule table in `runtime/go/abap/testdata` runs on the generic path and end to end as a
  compiled program, the two agreeing, `IN` included; the cells milestone 1 left out stay out for the same reasons
- [ ] the memory layout of structures, tables, field symbols and references written down, its invariants checked by
  the tests
- [ ] the lowering reports every "not compiled yet" finding of a program, and none is left for an operation of the
  milestone
- [ ] the transpiler fixtures within the milestone run end to end (13 of 163 wait for structures, internal tables or
  field symbols; a fourteenth needs a generic field symbol), and the text key of an `n` component, the sixth literal
  move, as written
- [ ] the data-dependent items above are settled
- [ ] compiled code takes the static path: static operands call their cells directly, structures are typed Go
  structs; the measurement of [compiler_performance.md](compiler_performance.md) is recorded after each part
- [ ] the compiler is self-hosted with the new features: `test/self_hosting.test.ts` passes and the seed is current
- [ ] CI runs `npm test`

### Steps

In this order. Each step leaves `npm test` passing and records its status here. **Every rule of a step is specified,
with its cells, and run on the generic path before the compiler is widened**, as in milestone 1. Within a step the
subjects go one by one, each through the specification, the runtime, the dump where the lowering needs more of it,
and the ABAP compiler.

1. [x] **The inventory and the plan of the specification** (done 2026-12-09, [milestone2_plan.md](milestone2_plan.md)):
   the keyword documentation pages of every operation above, grouped by subject; the transpiler issues on structures
   and tables (structure moves among them) and the 14 fixtures that wait, as cells to write; the subjects of
   [spec/tables.md](spec/tables.md) and the files of their cells; what of the dump is missing (dictionary structures
   and table types, hashed tables, secondary keys, field symbols, references). Of the 14 fixtures 13 are in the
   milestone; the fourteenth uses a field symbol of type `any` and waits for generic types
2. [x] **The static path and the value model** (the static path taken up on 2026-12-09, [aot_for_abap.md](aot_for_abap.md),
   "Static operands" and "Typed structures in compiled code"), in this order, each part measured as in
   [compiler_performance.md](compiler_performance.md) before the next starts:
   1. [x] **elementary static operands**: each conversion cell a Go function of its own that `abap.Convert` dispatches
      to, the compiler calling it directly for a static move; the calculation and comparison types fixed at build
      time; `i`, `int8` and `f` arithmetic as native Go operations with their overflow checks, `p` and the decimal
      floating point types as direct calls of their arithmetic. Every cell of milestone 1 passes on both paths.
      Done (2026-12-09): the conversion cells as Go functions (`abap.Conv<source><target>`), called directly for a
      static move into a variable, `CONV` of a data object and the other conversions of a static operand; the
      arithmetic of the calculation types `i`, `int8` and `f` as Go functions on native values (`abap.AddI`,
      `abap.UnaryF`, ...), and of `p` and `decfloat34` as functions on exact decimals (`abap.PCalc`,
      `abap.AddDecfloat34`, ...), called directly where every operand has its type at build time, `round( )`,
      `rescale( )`, `nmax( )` and `nmin( )` included (2026-12-10); `p` on 128-bit interim results without allocation
      ([p_arithmetic.md](p_arithmetic.md)); comparisons of data objects and of arithmetic expressions in their
      comparison type fixed at build time, by Go's operators or a function per pair that `abap.Compare` shares
      (2026-12-10). Measured (2026-12-10, [compiler_performance.md](compiler_performance.md), "Measurement after
      step 2.1"): the ABAP compiler alone 4.8 s → 2.7 s on the largest report, 6.7 s → 5.2 s on average in the
      suite; the two tables 67–72 s → 62–63 s of wall clock
   2. [x] **typed structures**: a Go struct per structured type in compiled code, tables of Go rows, the structure
      operations of today emitted component by component; the generic path keeps `abap.Struct`.
      Done (2026-12-10): structured type n is the Go struct `sn` with a field per component, `initSn()` and
      `copySn()`; table type n is `abap.TableOf` of its Go row (`runtime/go/abap/typed.go`), whose methods are the
      table statements, and a sorted table has the order of its key, `keyTn`; components are moved and calculated
      into by the static path, as variables are; the cells hand their structures and tables to the generic path's
      check and notation through `abap.Generic`. Measured (2026-12-10, [compiler_performance.md](compiler_performance.md),
      "Measurement after step 2.2"): the ABAP compiler alone 3.6 s → 1.4 s on the largest report of the two
      tables, at a quarter of the CPU; in the suite it takes half the time it took
   3. [x] **the value model** on that basis: [spec/storage.md](spec/storage.md) for nested and deep structures, hashed
      tables, secondary keys, field symbols and references, the invariants in `abap.CheckValue`, and the dump carrying
      every type of the milestone. The storage specification is written for the generic path (2026-12-09); its
      compiled form follows part 2.
      Done (2026-12-10): on the generic path a table type has its kind, a primary key and up to 15 secondary keys of
      component paths (`table_line` the empty path, the default key worked out from the row), a table holds `Row`
      cells that stay where they are, a hash index for a hashed table, an index per secondary key (unique ones updated
      directly, non-unique ones marked stale) and its `LOOP`s; structures have groups, moves write into the target's
      storage, and `abap.DataRef` is the value of a reference and a field symbol. `abap.CheckValue` checks every
      invariant of the specification, `abap.CheckDisjoint` that no storage is shared. In compiled code moves and
      `CLEAR` of structures and tables keep the tables (`moveSn`, `clearSn`, `abap.MoveTableOf`), `abap.RefOf` is a
      reference, and the cells check the compiled values with `abap.CheckTyped`. Rows stay next to each other in a Go
      slice (revised 2026-12-11: rows next to each other or slots that never move, chosen per table type by whether
      a pointer into the rows may outlive a change of the table, [spec/storage.md](spec/storage.md), "The compiled
      form"); only the table types whose rows a field symbol or a reference points at were to get row cells, with
      step 5, as
      row cells for every table cost the compiler about 30% (decided 2026-12-10, [spec/storage.md](spec/storage.md),
      "The compiled form"); the compiled hashed and secondary indexes come with steps 4 and 7. The dump
      carries every table type (hashed, the default key resolved, keys of standard tables, `table_line`, nested
      components, secondary keys in `secondary_keys.tsv`), data references (`dref`), groups and dictionary structures
      and table types; the lowering refuses what of them it does not compile yet. Not carried, as abaplint does not
      report them: the alias of the primary key and `INITIAL SIZE`. Measured: see
      [compiler_performance.md](compiler_performance.md), "Measurement after step 2.3"
3. [x] **Structures** (done 2026-12-11; what of it needs tables, references or the table forms is listed with steps
   4, 5 and 10): moves, fragment views, `MOVE-CORRESPONDING`, comparisons, `CLEAR`, `FREE`, `IS INITIAL`, flat
   character-like structures as operands, dictionary structures. Every move that is valid ABAP is compiled from the
   two types, by the fragment views, without a layout ([aot_for_abap.md](aot_for_abap.md), "Fragment views without a
   layout", 2026-12-10).
   In progress (2026-12-10): the moves between flat structures of different types and between a flat structure and an
   elementary field specified ([spec/conversion.md](spec/conversion.md), "Structures"), with their cells in
   `structure_move.tsv`, which declares its types (`#type` lines, [milestone2_plan.md](milestone2_plan.md)), and run on
   the generic path (`runtime/go/abap/fragment.go`). The compiler compiles every valid one (2026-12-10): a move
   between flat structures of different types as a Go composite literal of the target's components, a fragment whose
   components line up component by component, any other one from the source's components joined and cut at the
   target's, a numeric component from the one at its place; a move between a flat structure and an elementary field
   through a `c` as long as the first fragment. A move the rules make a syntax error is not checked (valid input is
   assumed; arcanist123/abaplint#52 and #32). The source of a move between structures of different types is a variable
   or a component.
   Nested structures (2026-12-10): a structured component, at any depth, is a Go struct field of its own type, `a-s-k`
   a chain of fields; moves, `CLEAR` and the table statements take a nested structure and its components as they take
   a structure and its components, and the fragment views flatten it. `structure.tsv` has 20 cells of nested
   structures (63 in all), flat and with tables, and the 5 cells of `structure_move.tsv` with a nested structure run
   end to end (75 of its 77 valid moves).
   `MOVE-CORRESPONDING` (2026-12-11): specified with `EXPANDING NESTED TABLES` and `KEEPING TARGET LINES`
   ([spec/corresponding.md](spec/corresponding.md)), its 78 cells in `move_corresponding.tsv`, whose `#type` lines now
   declare tables too, run on the generic path (`runtime/go/abap/corresponding.go`); a table moved into one of another
   kind or key with a compatible row type comes with it. Compiled (2026-12-11): the structure form as the moves of the
   components of the same name, resolved from the two types at build time; the table form, and nested tables with
   `EXPANDING NESTED TABLES`, as `abap.CorrespondingRows`, whose rows take the components by moves compiled the same
   way; a nested table moved into one of another kind or key, or with `KEEPING TARGET LINES`, as `abap.MoveRows`, rows
   of the same type only. 58 of its 70 valid cells run end to end; the other 12 come with step 4.
   Comparisons (2026-12-11): specified ([spec/comparison.md](spec/comparison.md), "Structures"), with their cells in
   `structure_comparison.tsv`, run on the generic path (`runtime/go/abap/compare_struct.go`) and compiled: compatible
   structures by a Go function per pair of types that compares the components in order, flat structures of other types
   by that of the longer type with the shorter moved into it, a flat structure and an elementary field through a `c`;
   all 110 valid cells run end to end. Structures with table components come with the comparison of tables (step 4).
   `IS INITIAL` (2026-12-11): specified ([spec/comparison.md](spec/comparison.md), "Structures"), every component
   initial by the rules of its type, not by the bytes; its 52 cells in `structure_initial.tsv`, flat, nested and deep
   structures with table components, run on the generic path (`abap.IsInitial`) and compiled as a Go function per
   structured type (`initialSn`), all of them end to end.
   `FREE` (2026-12-11): specified as `CLEAR` on a structure and its components, tables included
   ([spec/tables.md](spec/tables.md), "Structures"), compiled as `CLEAR` is; its 9 cells in `structure.tsv` run end
   to end with the rest (72).
   Flat character-like structures as operands: a flat structure whose components are all `c`, `n`, `d` or `t`
   (at any depth) is taken as a field of type `c` of its length in almost every position that takes a character-like
   data object, and it is part of the generic type `clike` (keyword documentation, `abendata_objects_structure` and
   `abenoperand_type`). Not in string expressions (`&&`, string templates), not as a named argument of a string
   function (`find( val = … )`) nor as the argument of one with a single unnamed parameter (`to_upper( )`,
   `condense( )`), and not where `csequence` or a generic `c` is expected. The work, each part specified, with its
   cells (`structure_operand.tsv`), on the generic path and compiled:
   1. [x] the statements on character strings (2026-12-11): specified ([spec/functions.md](spec/functions.md),
      "Structures as character-like operands"), 56 cells in `structure_operand.tsv`, run on the generic path
      (`abap.CharStructText`, `abap.CharStructFrom`) and compiled, all end to end. `CONCATENATE` (`SEPARATED BY`,
      `RESPECTING BLANKS`), `SPLIT`, `CONDENSE`, `TRANSLATE`, `OVERLAY … ONLY`, `SHIFT`, `FIND`, `REPLACE` (also
      `SECTION`) and `CLEAR … WITH` take the structure as source, separator, pattern, mask or target: the lowering
      takes it as a whole there and, in character mode, as a source of kind `structure_text`, a `c` of its length,
      read as the components joined and written back cut at them. Not here, as the statements are not compiled at
      all yet: `SEARCH` and `FIND … REGEX` (out of the milestone), and the table forms (step 10)
   2. [x] the string comparison operators `CO`, `CN`, `CA`, `NA`, `CS`, `NS`, `CP`, `NP`, the structure on either side
      (2026-12-11): specified ([spec/functions.md](spec/functions.md), "Structures as character-like operands"), 22
      more cells in `structure_operand.tsv` (78), run on the generic path (`abap.Operate` on the structure as a `c`
      field) and compiled, all end to end: the lowering takes both operands as a whole and wraps a flat
      character-like structure as a source of kind `structure_text`, as in 1.
   3. [x] `strlen( )` and `numofchar( )` of the structure (2026-12-11): specified ([spec/functions.md](spec/functions.md),
      "Structures as character-like operands"), 15 more cells in `structure_operand.tsv` (93), run on the generic path
      and compiled, all end to end: the lowering takes the argument as a whole and wraps it as a source of kind
      `structure_text`, as in 1, in every position where the two functions are compiled.
   4. [x] `DESCRIBE FIELD … LENGTH … IN CHARACTER MODE` of the structure (2026-12-11): specified
      ([spec/describe.md](spec/describe.md), "Flat character-like structures"), 11 more cells in
      `structure_operand.tsv` (137), run on the generic path and compiled, all end to end: the lowering takes the data
      object as a whole and wraps it as a source of kind `structure_text`, as in 1, so the length is a constant of the
      build; the other forms of `DESCRIBE FIELD` of a structure come with step 10. `MESSAGE` with the
      structure as text is not part of this step (2026-12-11): the statement is not compiled at all, and what it does
      in a program that runs without a screen (message types, `sy-msg*`, message classes) is a scope of its own still
      to be decided; the structure as its text comes with it
   5. [x] substring access `p+off(len)` on a flat structure, as operand and as target (2026-12-11): specified
      ([spec/substring.md](spec/substring.md), "Structures"), also of a structure that is not character-like within
      its first fragment, 33 more cells in `structure_operand.tsv` (126), run on the generic path and compiled, all end
      to end: the lowering takes a structure with an offset or length as a whole and makes the subfield one of a
      source of kind `structure_text` over the first fragment; `p+0`, `p(*)` and `p+0(*)` are the structure itself,
      which the syntax check of abap2go now leaves to the rules of the position
   Not in this step (2026-12-11): a `clike` formal parameter with the structure as actual parameter, which comes with
   structures as parameters in a later milestone ("The root"), and `WRITE` and `WRITE … TO` of the structure, out of
   scope as `WRITE` takes strings only ("Purpose").
   abaplint accepts some code here that is not valid ABAP (`cs && cf`, `ASSIGN` of the structure to a field symbol of
   type `csequence` or `c`, `xstrlen( )` of it); as valid input is assumed, none of it blocks the work
   Groups (2026-12-11): `INCLUDE TYPE … AS name [RENAMING WITH SUFFIX]` specified ([spec/tables.md](spec/tables.md),
   "Structures"; [spec/storage.md](spec/storage.md), "Structures"), 14 more cells in `structure.tsv` (86) with a
   type `gs`, run on the generic path (the group as a view of the `Struct`, `abap.GroupType` without the suffix) and
   compiled, all end to end. A group has no Go field: `a-g-k` is the field it views, `a-g` read is a value of the
   included type built from the fields it spans, and a move into it, `CLEAR`, `FREE` and `MOVE-CORRESPONDING` write
   that value back field by field; `MOVE-CORRESPONDING` ignores the group's name. Other statements refuse a group as a
   target, and a subfield of a group, until they need it.
   Dictionary structures (2026-12-11): a `TABL` of kind structure of the package is typed by abaplint as its
   structure and dumped as one declared with `TYPES`, so it compiles wherever the same structure declared with `TYPES`
   does, with nothing of its own in the compiler. Components of data elements, of data elements with a domain and of
   built-in dictionary types, substructures, `.INCLUDE` with and without a suffix and with a group name, a string and a
   dictionary table type of the empty key; `test/ddic_structure.test.ts` runs each program with the dictionary
   structures and with the same structures declared with `TYPES`, and expects the same output. The dump writes the
   group of a dictionary include after the components it spans, as for `INCLUDE TYPE … AS` ([dump_format.md](dump_format.md)).
   A named include of an included dictionary structure stays a group (2026-12-11, abaplint 2.120.143,
   arcanist123/abaplint#118), as in `INCLUDE TYPE`; `test/ddic_structure.test.ts` has the case.
   Open in this step:
   - [x] a structured component or a group as the source of a move into an elementary field (`c = o-n`, `c = s-g`),
     as a structure variable (`c = s`) is: the characters of its first fragment. Done 2026-12-11, compiled through a
     nested structure too (`c = z-o-g`); `test/ddic_structure.test.ts` runs it with dictionary structures
4. [x] **Tables, the primary key** (done 2026-12-13): the three kinds with every key form, moves and comparisons of tables, and `APPEND`,
   `INSERT`, `COLLECT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP AT` (with `WHERE`, `FROM`, `TO`, `STEP`) and `SORT`
   with their additions, `sy-tabix`, `DESCRIBE TABLE`, `lines( )`, `line_exists( )`, `line_index( )`.
   The form of a compiled table is decided (2026-12-11, [spec/storage.md](spec/storage.md), "The compiled form";
   numbers in [compiler_performance.md](compiler_performance.md), "The forms of a compiled table"): rows next to each
   other (`abap.TableOf`), or slots that never move (`abap.SlotTableOf`) in the identity order, a paged order or, for a
   hashed table, the order of insertion with gaps. In this step: `abap.SlotTableOf` with its orders and the hashed
   primary key on slot numbers, before hashed tables are compiled; the rule that chooses the form, for hashed tables
   and rows deleted in a loop (the field symbols and references that need slots come with step 5); `SORT` by the keys
   copied out, in both forms.
   In progress (2026-12-11): `abap.SlotTableOf` built in the runtime (`runtime/go/abap/typed_slot.go`), with the
   methods of `abap.TableOf`: blocks of slots with a generation each, the identity order, the paged order and the
   hashed order of insertion with gaps; the hashed primary key on slot numbers (`abap.NewHashedOf`, a Go map from the
   key's Go value); `abap.Sort` of either form by the keys copied out; references into a row that follow it
   (`Ref`) and see it deleted. `abap.CheckTyped` checks its invariants. Its tests run it against `abap.TableOf` and a
   model of a hashed table. Not yet chosen by the compiler.
   The order of the rest, as for every step: the subjects one by one, each specified with its cells and run on the
   generic path, first kinds and primary keys (`itab_types.tsv`: kinds, keys, moves between kinds and keys,
   comparisons of tables, `DESCRIBE TABLE`), then `APPEND` and `INSERT`, `COLLECT`, `READ TABLE`, `MODIFY` and
   `DELETE`, `LOOP AT`, `SORT` and the table functions (the files of [milestone2_plan.md](milestone2_plan.md), "The
   cells, by file"); only then is the compiler widened: the form chosen per table type, hashed tables compiled on
   slots. A hashed key of type `f`, `decfloat16` or `decfloat34` stays refused by the lowering until the cells settle
   whether it compares by value or by representation ([spec/storage.md](spec/storage.md), "Open, settled by cells"):
   the Go value of `abap.NewHashedOf` decides it either way (a `float64` takes +0 and -0 as one key, a decfloat with
   its scale may take 1.0 and 1.00 as two).
   Kinds and primary keys (2026-12-11): specified ([spec/tables.md](spec/tables.md), "Table kinds and keys";
   [spec/conversion.md](spec/conversion.md) and [spec/comparison.md](spec/comparison.md), "Internal tables"), with
   their 87 cells in `itab_types.tsv`: moves between kinds and keys and of convertible rows, comparisons of tables,
   `IS INITIAL` and `DESCRIBE TABLE`, run on the generic path, every valid cell passing. A key of `decfloat16` or
   `decfloat34` compares by value (1.0 and 1.00 are one key, 0 and -0 too); one of `f` stays open. The type notation
   of the cells takes `INITIAL SIZE` (`size:n`). Not compiled yet: the end-to-end runner (`itabTypes` in
   `test/cells/tables.ts`) joins the tables run end to end when the compiler compiles these statements.
   `APPEND` and `INSERT` (2026-12-11): specified ([spec/table_statements.md](spec/table_statements.md)) with their
   132 cells in `itab_insert.tsv`: a work area, an expression, `INITIAL LINE` and `LINES OF` with `FROM`, `TO` and
   `STEP`, `APPEND … SORTED BY`, `INSERT` by the key into every kind and by the line number, the runtime errors of
   order, duplicates, indexes and conversions, `sy-subrc` and `sy-tabix`; run on the generic path
   (`runtime/go/abap/table_insert.go`), every valid cell but the five with an expression as the work area passing.
   Compiled 2026-12-12, see below.
   `COLLECT` (2026-12-11): specified ([spec/table_statements.md](spec/table_statements.md), "COLLECT") with its 85
   cells in `itab_collect.tsv`: every kind and key, the first row of a key, sums in every numeric type, the overflow
   and what the row holds after it, `sy-subrc` and `sy-tabix`; run on the generic path
   (`runtime/go/abap/table_collect.go`), every valid cell but the two with a constructor expression as the work area
   passing. Compiled 2026-12-12, see below.
   `READ TABLE` (2026-12-11): specified ([spec/table_statements.md](spec/table_statements.md), "READ TABLE") with its
   244 cells in `itab_read.tsv`: `INDEX`, `FROM wa`, `WITH TABLE KEY`, `WITH KEY` with and without `BINARY SEARCH` on
   every kind and key, operands converted to their components, the search of a sorted table by a part of its key and
   more, `BINARY SEARCH` on unsorted rows, `INTO` with conversions, `COMPARING`, `TRANSPORTING`, `TRANSPORTING NO
   FIELDS`, `sy-subrc` and `sy-tabix`, and the operands of an empty table, which are not converted (added
   2026-12-12); run on the generic path (`runtime/go/abap/table_read.go`), every valid cell passing but the three with
   an expression the generic-path test does not build. Compiled 2026-12-12, see below.
   `MODIFY` and `DELETE` (2026-12-11): specified ([spec/table_statements.md](spec/table_statements.md), "MODIFY",
   "DELETE" and "The WHERE condition") with their 256 cells in `itab_change.tsv`: `MODIFY` by `INDEX`, by the key and
   by `WHERE`, with and without `TRANSPORTING`, a change of a key component; `DELETE` by `INDEX`, by the key, of an
   interval with `FROM`, `TO` and `STEP`, by `WHERE` and `ADJACENT DUPLICATES`; conversions and their errors, also in an
   empty table (added 2026-12-12), `sy-subrc` and `sy-tabix`; run on the generic path (`runtime/go/abap/table_change.go`), every valid cell passing but the three
   with a constructor expression as the work area and the two short forms, which come with `LOOP AT`. Compiled
   2026-12-12, see below.
   `LOOP AT` (2026-12-12): specified ([spec/table_statements.md](spec/table_statements.md), "LOOP AT") with its 176
   cells in `itab_loop.tsv`: `INTO` and `TRANSPORTING NO FIELDS` on every kind, `FROM`, `TO` (evaluated before every
   pass), `STEP` forwards and backwards and `WHERE`, `sy-subrc` and `sy-tabix` behind `ENDLOOP`, rows inserted and
   deleted in the body in front of, at and behind the current row, the whole table replaced in the body, and the short
   forms `MODIFY itab FROM wa`, `DELETE itab` and `INSERT … INTO itab`; run on the generic path
   (`runtime/go/abap/table_loop.go`, `abap.TableLoop` and the position of the current row the table keeps), every
   valid cell passing. The two short forms of `itab_change.tsv` pass now.
   Compiled 2026-12-12, see below.
   `SORT` (2026-12-12): specified ([spec/table_statements.md](spec/table_statements.md), "SORT") with its 102 cells
   in `itab_sort.tsv`: without `BY` by every kind of primary key, with `BY` by components, nested components,
   `table_line`, subfields and table components, `ASCENDING` and `DESCENDING` behind the table and the components,
   the order of every elementary type, rows of an equal key, `sy-subrc` and `sy-tabix`; run on the generic path
   (`runtime/go/abap/table_sort.go`, `abap.TableSort`), every valid cell passing, and with it the four cells of
   `itab_loop.tsv` that sort in the body. `SORT` without `STABLE` keeps rows of an equal key in their order, as with
   `STABLE` ([aot_for_abap.md](aot_for_abap.md), "Unspecified but deterministic behaviour"). Compiled 2026-12-13, see
   below.
   The table functions (2026-12-12): specified ([spec/table_statements.md](spec/table_statements.md), "Table
   functions") with their 203 cells in `itab_functions.tsv`: `lines( )`, `line_exists( )` by a line number, a free key,
   `KEY primary_key` and `TABLE KEY primary_key` (both a free key that names the key inside these functions), and
   `line_index( )` by the same keys, -1 for a hashed table and 0 without a row; the operands converted only where the
   table has rows, as `READ TABLE` converts them, an arithmetic expression calculated before on an empty table too; run on the generic path
   (`runtime/go/abap/table_functions.go`), every valid cell passing but the three with a constructor expression the
   generic-path test does not build. Compiled 2026-12-13, see below. With them every
   subject of this step is specified. Next: the compiler widened, the form of a compiled table chosen per table type
   and hashed tables compiled on slots.
   The compiler widened, kinds and primary keys (2026-12-12): every table type of the step compiles, the three kinds
   with every key form (the empty key, the standard key resolved, keys of standard tables, `table_line`, key
   components of every elementary type, a hashed key of `f` aside), tables of tables and rows that hold tables, which
   the table copies as they come in ([spec/storage.md](spec/storage.md), "The compiled form"). A hashed table is
   `abap.SlotTableOf` with its key in a Go map (`hashTn`), every other table `abap.TableOf`; the rule's other cases for
   slots, rows deleted in a loop and field symbols, come with `LOOP AT` and step 5. Both forms share `abap.Tab`, on
   which the operations on whole tables are written once. Compiled: `INSERT … INTO TABLE` of every kind, moves
   between compatible tables, into another kind or key (`abap.MoveRows`) and with rows converted (`abap.ConvertRows`,
   the conversion of a row compiled as a move), comparisons of tables (`abap.CompareTables` with a comparator per pair
   of table types) and of structures with table components, also of the same shape with tables of other kinds,
   `IS INITIAL` of a table, `DESCRIBE TABLE` with its `INITIAL SIZE` read from the declaration, and `sy-tabix`,
   `sy-tfill` and `sy-tleng` as operands. All 83 valid cells of `itab_types.tsv` run end to end, and the 12 cells of
   `move_corresponding.tsv` that waited for these table types (70 of 70).
   `APPEND` and `INSERT` compiled (2026-12-12): every form of `itab_insert.tsv`, a work area, an expression,
   `INITIAL LINE` and `LINES OF` with `FROM`, `TO` and `STEP`, into standard, sorted and hashed tables, `APPEND …
   SORTED BY` with the `INITIAL SIZE` read from the declaration, and `INSERT` by the key and at a line number, the
   position checked before the rows are taken. A work area or an expression that is not a data object of the Go type of
   the row is moved into a new row first, the move of `move` and `calculate`; a conversion of a data object, also of
   the rows of `LINES OF`, ends the program where it raises an exception (`abap.StatementConvert`). The statements are
   the functions of `runtime/go/abap/typed_insert.go`, on both forms of a table (`abap.Tab`). `sy-subrc` and `sy-tabix`
   compile as targets. All 122 cells of `itab_insert.tsv` that are no syntax error run end to end and pass.
   `COLLECT` compiled (2026-12-12): `COLLECT wa INTO itab` into standard tables with an empty key, the default key
   and an explicit one, sorted and hashed tables, a work area of the row type or an expression moved into a new row
   first, as for `APPEND`. The row of the same key is found by the order of the primary key (`abap.CollectRow`, a
   standard table searched from its first row, a sorted one by a binary search) or by the hash of a hashed table
   (`abap.CollectHashed`); a function the compiler writes per statement adds the components outside the key one after
   the other, each by the function of its type (`abap.CollectI` to `abap.CollectDecfloat`,
   `runtime/go/abap/typed_collect.go`), whose sums and overflows the generic path shares. 77 cells of
   `itab_collect.tsv` run end to end, all passing; besides the seven syntax errors, the cell with `VALUE r( … )` as the
   work area is not run until the constructor expressions are compiled (step 9).
   `READ TABLE` compiled (2026-12-12): `INDEX`, `FROM wa`, `WITH TABLE KEY` and `WITH KEY` with and without `BINARY
   SEARCH` on every kind of table, `INTO wa` copied or converted, `COMPARING`, `TRANSPORTING` and `TRANSPORTING NO
   FIELDS`, `sy-subrc`, `sy-tabix`, `sy-tfill` and `sy-tleng`. The operands of a key are moved into a key row, a
   variable of the row type: an arithmetic expression before the statement, any other operand only where the table has
   rows, a conversion error ending the program; an index of another type than `i` likewise. The search is chosen at
   build time by the kind of table and key (`runtime/go/abap/typed_read.go`): row by row (`abap.ReadLinear`), a
   binary search of a sorted table by its key or an initial part of it (`abap.ReadSorted`), the hash of a hashed table
   where the key names all of its key (`abap.ReadHashed`), `BINARY SEARCH` on a standard table (`abap.ReadBinary`),
   each comparing a row with the key row by the comparisons of its components. A work area of another type takes the
   row by a move. 221 cells of `itab_read.tsv` run end to end, all passing; besides the 18 syntax errors, five valid
   cells are not run: three with `VALUE` (step 9) and two with a subfield after `COMPARING` or `TRANSPORTING`, which
   is not compiled yet.
   `MODIFY` and `DELETE` compiled (2026-12-12): `MODIFY … INDEX`, `MODIFY TABLE` and `MODIFY … TRANSPORTING … WHERE`,
   with `TRANSPORTING` of components, components of nested structures, subfields and `table_line`; `DELETE … INDEX`,
   `DELETE TABLE … FROM` and `WITH TABLE KEY`, `DELETE` of an interval with `FROM` and `TO` and by `WHERE`, and `DELETE
   ADJACENT DUPLICATES` with and without `COMPARING`, on every kind of table (`runtime/go/abap/typed_change.go`). A line
   number of another type than `i` and the operands of `WITH TABLE KEY` are converted first, also in an empty table, a
   conversion error ending the program; a work area of another type than the row is converted only where the row
   exists, an arithmetic expression calculated before. A row given by the key is searched as `READ TABLE … FROM wa`
   searches it. A whole row into a sorted table by its line number checks that the key stays
   (`ITAB_ACTIVE_KEY_VIOLATION`). The condition of `WHERE` is lowered as any logical expression, its components naming
   those of the row, and compiled as a Go function of a pointer to the row, an exception of it ending the program;
   `DELETE … WHERE` applies it to every row before any is deleted. 215 cells of `itab_change.tsv` run end to end, all
   passing, those with `STEP` in `DELETE` through
   [PR #5102](https://github.com/abaplint/abaplint/pull/5102), in 2.120.146
   ([arcanist123/abaplint#123](https://github.com/arcanist123/abaplint/issues/123)); besides the 27 syntax errors, 14
   valid cells are not run: eleven ambiguous statements, which abap2go refuses
   ([abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md)): `DELETE itab FROM idx`, the short forms `DELETE
   itab` and `MODIFY itab FROM wa`, and three with `VALUE` (step 9). abaplint reports `DELETE itab.` outside a `LOOP`
   as an error ([arcanist123/abaplint#124](https://github.com/arcanist123/abaplint/issues/124)).
   `LOOP AT` compiled (2026-12-12): `INTO wa`, copied or converted, and `TRANSPORTING NO FIELDS`, with `FROM`, `TO`,
   `STEP` and `WHERE` in any order, on every kind of table; `FROM`, `STEP` and the operands of the condition that are
   not the row's evaluated once as the loop starts, `TO` before every pass; `sy-tabix` in each pass, and behind the
   loop `sy-tabix` as before and `sy-subrc`. A loop is an `abap.TabLoop` that its table links and the session keeps
   (`runtime/go/abap/typed_loop.go`): every insert and delete of a row moves the position of the loops over the table,
   as on the generic path, a move into the table keeps it, and the short forms `INSERT … INTO itab` and `MODIFY itab
   FROM wa TRANSPORTING …` work on the current row of the innermost loop over the table. `ENDLOOP`, `EXIT` and a
   `RETURN` end the loop through its table, an exception caught outside it ends it in `TRY`. The loop operations are
   methods of the two forms, and a loop holds no pointer to its table, so a table that compiled code only loops over
   stays on the stack. 149 cells of `itab_loop.tsv` run end to end, all passing, the four that sort in the body since
   `SORT` is compiled; besides the ten syntax errors, 17 valid cells are not run: twelve with the short forms `DELETE
   itab` and `MODIFY itab FROM wa`, which abap2go refuses as ambiguous
   ([abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md)) and five with `VALUE` (step 9). Slots for rows
   deleted one by one in a loop came after `SORT` and the table functions, see below.
   `SORT` compiled (2026-12-13): without `BY` by the primary key, with `BY` by components, components of nested
   structures, `table_line` and subfields, `ASCENDING` and `DESCENDING` behind the table and behind each component,
   `STABLE`, on standard and hashed tables. As decided for the compiled form ([spec/storage.md](spec/storage.md), "The
   compiled form"), the statement is `abap.Sort`: the sort key of each row copied out into a Go struct the compiler
   writes per statement, a field per component (a subfield as its characters), and the order of two keys by the
   comparison of each field's type, the two swapped for a component sorted descending; a structure by its components,
   a table or a structure that holds tables by the comparator of its type. A table with an empty key stays as it is,
   and nothing is emitted for it. `AS TEXT` and the dynamic forms are refused. 92 cells of `itab_sort.tsv` run end to
   end, all passing; the other ten are syntax errors.
   The table functions compiled (2026-12-13): `line_exists( )` by a line number, also `KEY primary_key INDEX`, and
   `line_exists( )` and `line_index( )` by a free key, also after `KEY primary_key` and `TABLE KEY primary_key`, on
   every kind of table, in any position of a logical or an arithmetic expression; `lines( )` of a table variable or
   component was compiled before. Each call is a Go closure written where it stands, so that it runs each time the function is evaluated
   (in every pass of `WHILE`, not where `AND` or `OR` have decided already): the key row, declared once for the
   procedure so that a call allocates nothing, the arithmetic operands calculated first, also for an empty table, the others converted only where the table has rows, a
   conversion error ending the program, and the search of `READ TABLE … TRANSPORTING NO FIELDS` (`abap.ReadIndex`,
   `ReadLinear`, `ReadSorted`, `ReadHashed`), which returns the result instead of setting `sy-subrc` and `sy-tabix`:
   whether the row exists, or its line number, 0 for none and -1 for a row of a hashed table. A chain
   came with step 6. A component named dynamically, a secondary key and a table function in a condition of `WHERE`
   are refused. `TABLE KEY` in a table expression parses since
   [#5111](https://github.com/abaplint/abaplint/pull/5111), in 2.120.146. 178 cells of
   `itab_functions.tsv` run end to end, all passing; besides the 22 syntax errors, the three with `VALUE` are not run
   (step 9).
   Slots for rows deleted one by one in a loop (2026-12-13, the rule of [spec/storage.md](spec/storage.md), "The
   compiled form"): a table type gets `abap.SlotTableOf` where a `DELETE` of one row of it, `INDEX` or by the key,
   stands in the body of a `LOOP AT` over a table of a compatible type, at any depth of the procedure; `DELETE … WHERE`,
   of an interval and `ADJACENT DUPLICATES` remove their rows in one pass and do not count. Table types that moves and
   parameters connect are one type of the IR already, as the dump writes equal types once and moves between
   compatible types of two declarations are not compiled yet, so the mark gives them one form. The cells of
   `itab_loop.tsv` and `itab_change.tsv` that delete rows in a loop run on slots now, all passing.
   Left by step 3 for this step:
   - [x] the 12 cells of `move_corresponding.tsv` whose table types were not compiled (2026-12-12)
   - [x] comparisons of structures with table components, with the comparison of tables (2026-12-12, the cells of
     `itab_types.tsv`)
   - [x] `IS INITIAL` of an internal table (2026-12-12, the cells of `itab_types.tsv`)
   - [x] a dictionary table type with a key, with its equivalent in `TYPES` (2026-12-12, the standard key,
     `test/ddic_structure.test.ts`)
5. [x] **Field symbols and references** (done 2026-12-14): `ASSIGNING`, `REFERENCE INTO`, `ASSIGN`, `->*`, `IS
   ASSIGNED`, `IS BOUND`, what they point at after the table changes.
   Specified (2026-12-13, [spec/references.md](spec/references.md)): 193 cells in `reference.tsv` (`ASSIGN`,
   `ASSIGNING`, `REFERENCE INTO`, `GET REFERENCE`, `REF #( )`, `->*`, moves and comparisons of references, writes into
   keys, and what field symbols and references point at after every change of the table, inside a `LOOP` too), run on
   the generic path (`DataRef`): all 185 that are no syntax error pass. `ELSE UNASSIGN` behind `ASSIGNING` and
   `REFERENCE INTO` in `COLLECT` and `MODIFY` are taken from
   [abaplint/abaplint#5106](https://github.com/abaplint/abaplint/pull/5106), in 2.120.146. Compiling them comes next.
   Field symbols compiled (2026-12-13): `FIELD-SYMBOLS` and `FIELD-SYMBOL( )`, the static `ASSIGN` of a variable, a
   component, a structure, a table, a literal, a constant and a field symbol or a component of one, `UNASSIGN`, `IS
   [NOT] ASSIGNED`, and reads and writes through them, as `abap.RefOf` with a lock for literals and constants; then
   `LOOP AT … ASSIGNING` and `READ TABLE … ASSIGNING [ELSE UNASSIGN]`, the lock of the key of a sorted or hashed
   table, `TABLE_FREE_IN_LOOP`, and the slots of the table types field symbols point into (the rule as compiled in
   [spec/storage.md](spec/storage.md), "The compiled form"). Every cell of `reference.tsv` with field symbols and
   without data references passes end to end, 111 cells.
   Data references compiled (2026-12-13): `REF TO` a type of the program, as variables, components and rows,
   `GET REFERENCE`, `REF #( )`, moves of references, `CLEAR`, `dref->*` and `dref->comp` as operands and targets,
   `IS BOUND`, `IS INITIAL`, `=` and `<>` of references, `LOOP AT … REFERENCE INTO`, `READ TABLE … REFERENCE INTO`
   and `ASSIGN dref->* TO <fs> [ELSE UNASSIGN]`. Every cell of `reference.tsv` that is no syntax error passes end to
   end, 183 cells; the contrast without field symbols and references runs in `itab_loop.tsv` and the one after a
   catchable exception is left out. Generic references (`REF TO data`) and `NEW #( )` are not part of the milestone
   (2026-12-13, with the generic types, `CREATE DATA` and `NEW`, see above) and stay refused. The check of the rule of
   the slots (2026-12-14): in the cells a table of rows next to each other counts the changes that move its rows, and a
   field symbol or a reference into it checks the count wherever it is used, the report of the cell's data objects
   included, so that a table type wrongly left without slots fails a cell instead of reading a stale copy; every cell
   passes with it.
   References in structures and rows (2026-12-13): specified ([spec/references.md](spec/references.md), "References
   in structures and tables" and "No order of references") with the 55 cells of `reference_component.tsv`, run on the
   generic path and compiled, all 46 that are not refused passing end to end: a reference component at any depth and in
   a row, `->*` and `->comp` behind a component, a field symbol or another dereference (`s-d->*`, `<fs>-d->*`,
   `d->d->*`), `=` and `<>` of structures and tables that hold references (`abap.CompareRef`), `IS INITIAL`, `CLEAR`,
   `FREE`, `MOVE-CORRESPONDING`, free keys, `WHERE` and `DELETE ADJACENT DUPLICATES` by a reference component, and a
   hashed key on one, by the place it points at (`abap.RefKey`). References have no order: the scope pass refuses every
   operation that needs one (`src/scope/reference_order.ts`). A reference to a deleted row ends a comparison that
   reaches it, also where both operands hold it, and is not initial in `IS INITIAL` of a structure, as the keyword
   documentation has it.
   Left by step 3 for this step:
   - [x] reference components of structures, dictionary structures included, with their equivalents in `TYPES`
     (2026-12-13, `test/ddic_structure.test.ts`)
6. [x] **Table expressions** (done 2026-12-14): `itab[ … ]` as operand and target, chained, with `OPTIONAL` and `DEFAULT`.
   Specified (2026-12-14, [spec/table_expressions.md](spec/table_expressions.md)): 285 cells in `itab_expression.tsv`
   (the row by a line number, a free key, `KEY primary_key` and `TABLE KEY primary_key`, reads and writes of rows,
   components and subfields, chains, `ASSIGN`, `VALUE` and `REF` with `OPTIONAL` and `DEFAULT`), run on the generic
   path (`runtime/go/abap/table_expression.go`): all 251 that are no syntax error pass. `REF #( itab[ … ] DEFAULT dref )`
   parses with [#5119](https://github.com/abaplint/abaplint/pull/5119), in 2.120.146.
   Reads compiled (2026-12-14): the row by a line number, a free key, `KEY primary_key` and `TABLE KEY primary_key` of
   every kind of table, its components and subfields, chains through table components, tables of tables, field symbols
   and references, as operands of every statement and expression that takes a data object, whole rows and the table of
   `LOOP AT` and `READ TABLE` included. Each is a Go function declared once for the procedure, behind its variables,
   which searches as `READ TABLE` does and returns a pointer to the row or raises `CX_SY_ITAB_LINE_NOT_FOUND`; it is
   called where the operand is evaluated, so not where `AND` or `OR` have decided already
   ([spec/table_expressions.md](spec/table_expressions.md), "The compiled form").
   Targets compiled (2026-12-14): rows, components and subfields on the left of `=` and of the calculation assignments,
   in `CLEAR` and `SET BIT`, at the end of chains too. Each is a temporary field symbol that the statement points at the
   row first.
   `ASSIGN itab[ … ]`, also with `ELSE UNASSIGN`, and `REF #( itab[ … ] )` compiled (2026-12-14), of rows, components and
   chains. The functions that search the rows of `ASSIGN` set `sy-subrc` and `sy-tabix` and raise nothing. `GET REFERENCE
   OF` takes no table expression.
   `VALUE #( itab[ … ] )` compiled (2026-12-14), and `OPTIONAL` and `DEFAULT` in `VALUE` and `REF`: into a target of its
   type directly, in any other operand position, actual parameters and the table of `LOOP AT` included, as a Go function
   like that of a table expression. A method call behind `DEFAULT` is compiled only where `VALUE` is assigned to a target
   of its type.
   `line_exists( )` and `line_index( )` of a chain compiled (2026-12-14): the rows in front of the last one are searched by
   the functions of `OPTIONAL`, and one that is missing gives false or 0. A method call in the brackets of a chain is
   refused. All 251 cells that are no syntax error run end to end, all passing.
   Table expressions in the `WHERE` of `MODIFY` and `DELETE` compiled (2026-12-14): the operands that could change or raise
   an exception are taken into variables once before the first row, as `LOOP AT` takes them, so also in an empty table;
   before, a field symbol pointing into the table was read again for each row `MODIFY` had changed. `IS BOUND` in the
   `WHERE` of `LOOP AT` is compiled with it.
   Arithmetic expressions and subfields, of table expressions too, as operands of `WHERE` in `LOOP AT`, `MODIFY` and
   `DELETE` computed once before the first row (2026-12-14), so `WHERE n = 1 / 0` raises on an empty table too
   ([spec/table_statements.md](spec/table_statements.md), "The WHERE condition").
   `line_index( )`, of a chain or not, as an embedded expression of a string template and as the value of `WIDTH`,
   `DECIMALS` and `EXPONENT` (2026-12-14), calculated as the numeric functions are.
7. [x] **Secondary keys**: `USING KEY` in every statement and expression that takes it, the secondary indexes kept in
   step.
   Specified (2026-12-14, [spec/secondary_keys.md](spec/secondary_keys.md)): 516 cells in `secondary_key.tsv` (the order
   of the indexes after every change, `LOOP AT`, `READ TABLE`, `MODIFY`, `DELETE` and `LINES OF` with `USING KEY`,
   `loop_key`, table expressions and table functions by a key, unique keys and their duplicates, the delayed update,
   the key a `LOOP` locks), run on the generic path (`runtime/go/abap/table_secondary.go`): all 458 that are no syntax
   error pass.
   Compiled (2026-12-15, [spec/storage.md](spec/storage.md), "The compiled form"): tables with secondary keys of every
   kind, as variables, parameters, components and rows, with `USING KEY`, `loop_key` and key names in every statement
   and expression above. Such a table always has slots; each key is an index over their numbers, generated with its
   table type. All 457 cells that run are passing; besides the 58 syntax errors, the short form `DELETE itab` is not run,
   an ambiguous statement, which abap2go refuses ([abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md)).
   `USING KEY` with `FROM` and `TO` in `DELETE` and in front of `FROM` in `MODIFY`, and a sorted secondary key in `LOOP …
   WHERE` and by an index, parse and are checked since [#5132](https://github.com/abaplint/abaplint/pull/5132) and
   [#5133](https://github.com/abaplint/abaplint/pull/5133), in 2.120.147. Refused: a key named dynamically, and a hashed
   key with a component of type `f`, as for the primary key.
8. [x] **Control levels and groups**: `AT FIRST`, `AT LAST`, `AT NEW`, `AT END OF`, `SUM`, `LOOP AT … GROUP BY`,
   `LOOP AT GROUP`.
   Control levels specified (2026-12-15, [spec/grouping.md](spec/grouping.md)): 421 cells in `control_level.tsv` (when
   the block of each level runs, what the work area holds in it and behind it, `SUM` in every level and outside of them,
   nested blocks and loops, changes of the table in the loop), run on the generic path
   (`runtime/go/abap/table_level.go`): all 389 that are no syntax error pass.
   Control levels compiled (2026-12-16): the comparison of the key of a level, what its block does to the work area and
   the additions of `SUM` are generated per statement, the conditions and the rows of a level are in
   `runtime/go/abap/typed_level.go`, for every form of a table and by secondary keys. All 378 cells that run pass; 11
   wait for `VALUE` and `NEW` (step 9). Refused: `AT NEW (name)` and `AT NEW <fs>`, which are not part of the
   milestone. Also compiled now: `LOOP` and `READ TABLE … INTO` a work area of a compatible structured type with
   other component names.
   `GROUP BY` and `LOOP AT GROUP` specified (2026-12-16, [spec/grouping.md](spec/grouping.md), "LOOP AT … GROUP BY"): 532
   cells in `group_by.tsv` (group keys of every type, the order of groups and members, both bindings, `GROUP SIZE`,
   `GROUP INDEX`, `WITHOUT MEMBERS`, groups of groups, changes of the table in the loop), run on the generic path
   (`runtime/go/abap/table_group.go`): all 434 that run pass; 90 are syntax errors and 8 out of scope, an order `AS TEXT`
   or of references.
   `GROUP BY` and `LOOP AT GROUP` compiled (2026-12-16): the `LOOP` over the rows is compiled as any other, with the key
   evaluated in its body; the groups, their members and the lock of the table are in
   `runtime/go/abap/typed_group.go`, for every form of a table and by secondary keys. All 431 cells that run pass,
   those with a calculation with type `p` as the key of `DATA(k)` since
   [#5147](https://github.com/abaplint/abaplint/pull/5147), in 2.120.147; 3 wait for `VALUE` and `NEW` (step 9).
   Refused besides those: an order `AS TEXT` or of references, a function of a packed number or an object reference as
   a key, a subfield without a static length in a key, a field symbol or reference of another type than the key as its
   target, and a statement other than `ASSIGN`, `UNASSIGN`, `CLEAR`, `GET REFERENCE` and `=` that points such a target
   elsewhere in the loop. `FOR GROUPS` is part of step 9.
9. [x] **Constructor expressions**: `VALUE`, `CORRESPONDING`, `FOR`, `REDUCE`, `FILTER`, `LET`, `COND`, `SWITCH`
   `VALUE` specified (2026-12-17, [spec/constructors.md](spec/constructors.md)): 732 cells in `value_constructor.tsv`
   (structures, tables of every kind, `BASE`, the short form, `LINES OF`, where the value is built and what a target holds
   after an exception), run on the generic path (`runtime/go/abap/value_constructor.go`): all 599 that run pass; 133 are
   syntax errors. Without `LET` and `FOR`.
   `VALUE` compiled (2026-12-17): into statements on the target, or on a variable of its own where the value is built
   aside, so the type of every assignment, conversion and insertion in it is known at build time. 597 cells run, all
   passing; not run are an ambiguous statement and one that abaplint types wrongly
   ([arcanist123/abaplint#149](https://github.com/arcanist123/abaplint/issues/149)). The cells with `VALUE` left by
   steps 4 to 8 run too, all passing, but for one with `table_line = VALUE …` in `itab_functions.tsv`. Refused:
   a method call in a `VALUE` that is an operand of a condition or a function.
   `COND`, `SWITCH` and `LET` specified (2026-12-17, [spec/constructors.md](spec/constructors.md)): 737 cells in
   `cond_switch.tsv` (elementary types, structures, tables and references, the type of `#`, the order of evaluation, what a
   target holds afterwards, `LET` in `VALUE`, `CONV` and `EXACT` too), run on the generic path
   (`runtime/go/abap/cond_switch_test.go`): 589 pass, 145 are syntax errors, 3 wait for other constructor expressions.
   `COND`, `SWITCH` and `LET` compiled (2026-12-17): into `IF` and `CASE` whose branches assign the result to the target, so
   that only the result chosen is evaluated and nothing is built aside where the target takes it. 543 cells run, all
   passing; not run are `THROW` (16), which is refused, 27 that abaplint does not parse or types wrongly
   ([abaplint_roadmap.md](abaplint_roadmap.md)), and 6 that wait for something else. With it the operand of `CASE` is
   evaluated once: a method call there ran once for every `WHEN`.
   `FOR` and `REDUCE` specified (2026-12-17, [spec/constructors.md](spec/constructors.md)): 976 cells in `for_reduce.tsv`
   (`FOR` over tables, with `UNTIL` and `WHILE`, `FOR GROUPS` and `IN GROUP`, the target read in its own `FOR`, the type of
   `#`, what a target holds afterwards), run on the generic path (`runtime/go/abap/for_reduce_test.go`): 751 pass, 222 are
   syntax errors, 3 wait for other constructor expressions.
   `FOR` and `REDUCE` compiled (2026-12-17): into loops around the insertions of the rows, or around the assignments behind
   `NEXT`, which change no system field. 725 cells run, all passing, and one more of `cond_switch.tsv`; not run are 25
   that abaplint does not parse or types wrongly ([abaplint_roadmap.md](abaplint_roadmap.md)), 3 with `NEW` or `CORRESPONDING` and
   1 with the order `AS TEXT`, which is not compiled yet.
   `CORRESPONDING` specified (2026-12-17, [spec/corresponding.md](spec/corresponding.md)): 999 cells in `corresponding.tsv`
   (structures and tables of every kind, `BASE`, `DEEP`, `APPENDING`, `MAPPING` with `DEFAULT` and nested ones, `EXCEPT`,
   `DISCARDING DUPLICATES`, the target as its own operand, what a target holds after an exception), run on the generic path
   (`runtime/go/abap/corresponding_operator_test.go`): 889 pass, 110 are syntax errors. The cells of `cond_switch.tsv` and
   `for_reduce.tsv` with `CORRESPONDING` run there too. Without `EXACT` and the form with a lookup table.
   `CORRESPONDING` compiled (2026-12-17): the moves of its components, or a loop over the rows in the runtime, built in the target
   where `VALUE` is. 880 cells run, all passing, and one more each of `cond_switch.tsv` and `for_reduce.tsv`; not run are
   9 that abaplint does not parse ([abaplint_roadmap.md](abaplint_roadmap.md)). With it `MOVE-CORRESPONDING` moves nested tables
   of another row type without `EXPANDING NESTED TABLES` too, and searches a table expression once.
   `FILTER` specified (2026-12-17, [spec/constructors.md](spec/constructors.md), "FILTER"): 1624 cells in `filter.tsv` (both forms by
   each kind of key, every operator and elementary type, `EXCEPT`, results of other table types, the order of evaluation, the
   target as its own operand), run on the generic path (`runtime/go/abap/filter_test.go`): 1131 pass, 493 are syntax
   errors. A subfield of a component in the condition is refused.
   `FILTER` compiled (2026-12-17): a search by the key, whose rows go into the target as a block. 1084 cells run, all passing;
   not run are 39 that abaplint does not parse or types wrongly ([abaplint_roadmap.md](abaplint_roadmap.md)), 5 with a structure
   as a component of a secondary key and 3 with `CONV` or `EXACT` of a table of another kind, neither of which is compiled yet.
   With it every constructor expression of this step is compiled.
   Left by step 8 for this step:
   - [x] a bug of the compiler: an assignment to a variable named `move` or `compute` (`move = 1`, `move-kind = 1`) was
     refused as a form of `MOVE` or `COMPUTE` that is not compiled (2026-12-17, `test/move.test.ts`)
10. [x] **Ranges tables and `IN`**, then **the table forms of the string statements** and **`DESCRIBE FIELD`** of
    structures, tables and references.
    Ranges tables and `IN` specified (2026-12-18, [spec/comparison.md](spec/comparison.md), "IN"): `RANGE OF` and the key
    of a ranges table, tables of other kinds as ranges tables, structures and tables as low and high, and `IN` in `WHERE`,
    which reads the ranges table for each row; 194 cells in `ranges.tsv`, run on the generic path with the 1,534 cells of
    `comparison_in.tsv` and `comparison_in_random.tsv` and those of `comparison_predicate_expr.tsv` (`abap.In`,
    `runtime/go/abap/ranges.go`): all 183 that run pass, 11 are syntax errors.
    `IN` compiled (2026-12-18, [spec/comparison.md](spec/comparison.md), "The compiled form"): `abap.InTable` over the rows
    of the table, the comparisons of the operand with low and high compiled as those of two data objects of their static
    types, the operand computed once. 182 cells of `ranges.tsv` run end to end, all passing, with the 1,531 of
    `comparison_in.tsv` and `comparison_in_random.tsv` that are no syntax error and the 23 `IN` cells of
    `comparison_predicate_expr.tsv`.
    - [x] `table_line` of a structured row in `WHERE` (2026-12-18): the row the variable points at, which depends on
      the row as its components do; the last cell of `ranges.tsv` that is no syntax error runs, 183 of 194 pass end
      to end
    The table forms of the string statements specified (2026-12-18, [spec/functions.md](spec/functions.md), "The table
    forms"): `CONCATENATE LINES OF`, `SPLIT … INTO TABLE` and `concat_lines_of( )` with rows of every character-like kind,
    flat character-like structures and, in byte mode, `x` and `xstring`, the tables each takes, the order of the rows,
    the target among the operands and `SPLIT` inside a `LOOP` over its table; 359 cells in `string_table.tsv`, run on the
    generic path (`runtime/go/abap/string_table_test.go`): all 313 that run pass, 46 are syntax errors.
    The table forms of the string statements compiled (2026-12-18, [spec/functions.md](spec/functions.md), "Compiler
    status"): over a table of either form, with a function of the row type for the text of a row (`abap.RowTexts`,
    `abap.ConcatRows`) and for the row of a segment (`abap.SplitRows`); `concat_lines_of( )` as the source of a move into
    any target, `itab[]` as the table. 308 cells of `string_table.tsv` pass end to end; 5 wait for
    [arcanist123/abaplint#175](https://github.com/arcanist123/abaplint/issues/175), the inline table of `SPLIT … INTO
    TABLE`.
    `DESCRIBE FIELD` of structures, tables and data references specified (2026-12-18, [spec/describe.md](spec/describe.md),
    "Structures, tables and references"): `TYPE` (`u`, `v`, `h`, `l`), `COMPONENTS`, `LENGTH … IN BYTE MODE` from the
    alignment of each kind, nested structures and includes laid out as substructures, `DECIMALS`, components and
    subfields, `IN CHARACTER MODE` as a syntax error or a runtime error, and the order of the stores with `COMPONENTS`
    first; 127 cells in `describe_structure.tsv`, run on the generic path (`abap.StructLength`, `abap.FieldComponents`,
    includes in `abap.StructType`): all 118 that run pass, 9 are syntax errors. `{c3 x3}` is 10 bytes, as the documented
    alignment rules give, not the 9 of the documentation's example.
    `DESCRIBE FIELD` of structures, tables and data references compiled (2026-12-18, [spec/describe.md](spec/describe.md),
    "Compiler status"): each result a constant of the build, the length in bytes laid out by the compiler
    (`zabap2g_ir=>layout`); a plain include, which abaplint's type of a structure keeps no trace of, is read from the
    declaration or the dictionary structure into the dump as a row without a name ([dump_format.md](dump_format.md),
    "components.tsv") and laid out as a substructure, and the type values of the program carry the groups and includes
    for the generic path. The 118 cells of `describe_structure.tsv` that are no syntax error pass end to end. A generic
    field symbol or parameter, whose results are those of the generic path, waits for generic types, which are not part
    of the milestone.
    Left by step 3 for this step:
    - [x] `CONCATENATE LINES OF` and `SPLIT … INTO TABLE` of other than strings, a flat character-like structure
      among their operands included (2026-12-18)
    - [x] `DESCRIBE FIELD` of a structure with `TYPE`, `DECIMALS` and `LENGTH … IN BYTE MODE`, refused until then:
      specified (2026-12-18), compiled with `COMPONENTS` and the tables and references (2026-12-18); the dump finds a
      plain `INCLUDE TYPE` in the declaration, as abaplint's type of the structure keeps no trace of it
    - [x] `DATA BEGIN OF … END OF` compiled (2026-12-18), as `DATA name TYPE` its structured type: components, nested
      `DATA BEGIN OF` and `INCLUDE TYPE | STRUCTURE`; refused yet: start values of components other than `VALUE IS
      INITIAL`, other statements inside, `OCCURS` and `COMMON PART`
    - [x] `sy-tleng` of `DESCRIBE TABLE` and `READ TABLE` for a structured row type ([spec/tables.md](spec/tables.md),
      "Table kinds and keys"): the length of the row in bytes (2026-12-18), a constant of the build laid out as for
      `DESCRIBE FIELD` (`zabap2g_ir=>layout`), 8 for a row that is a table or a reference; `abap.TableRowLength` gives
      it for every row type on the generic path. The 100 cells of `itab_types.tsv`, 13 of them new, run end to end;
      the 96 that are no syntax error pass
    - [x] the fragment view of a structure with an include whose alignment leaves a gap that the components flattened
      would not ([spec/conversion.md](spec/conversion.md), "The fragment view"): checked against the layout
      (2026-12-18). A substructure or an include ends a fragment at its gaps; every move valid with the gaps gets its
      result from the components flattened, so the generic path and the compiled form stay as they are. 18 cells in
      `structure_move.tsv`, 10 of them syntax errors; 6 more pass end to end, 2 wait for
      [arcanist123/abaplint#176](https://github.com/arcanist123/abaplint/issues/176), which lays out a plain include
      as its components flattened
11. [x] **Sorted tables that grow out of order.** Independent of steps 9 and 10, so it can come before them. A sorted
    table without secondary keys that no field symbol or reference keeps in slots holds its rows next to each other
    (`abap.TableOf`), so an `INSERT … INTO TABLE` in the middle moves every row behind it, and filling a table in
    random order costs time quadratic in its rows, times their size. Measured 2026-12-17 (20,000 rows of `i`, `c(20)`,
    `string` and `p(10,2)` inserted out of order, then each read by its key; medians of 33 runs on Linux):

    | Form | Time |
    |---|---|
    | rows next to each other, as compiled today | 130 ms |
    | slots with the paged order (`abap.SlotTableOf`), the generated Go changed by hand | 18 ms |
    | Go written by hand, a sorted slice of pointers | 16 ms |

    Measured again 2026-12-18 ([compiler_performance.md](compiler_performance.md), "Sorted tables that grow out of
    order"): most of the 130 ms was a search by the key that copied every row it compared to the heap, and slots lost
    to rows next to each other everywhere but in filling out of order, by up to eight times in `LOOP AT`. So such a type
    gets a third form instead of slots: its rows next to each other in pages (`abap.PagedTableOf`), which fills 20,000
    rows out of order in 4.7 ms and reads within 5–30% of one slice.
    - [x] the rule of [spec/storage.md](spec/storage.md), "The compiled form", gets a case for it (2026-12-18, "Rows in
      pages"): a sorted table type without slots gets rows in pages where the root inserts single rows by the key into
      a table of a compatible type, by `INSERT … INTO TABLE`, a row of `VALUE` or `COLLECT`
    - [x] measured before it is taken over for every such type (2026-12-18): small tables, rows inserted in the order of
      the key, `LOOP AT` and `READ TABLE` by the key on a table filled out of order, at 100, 20,000 and 1,000,000 rows,
      pages ahead or within 30% everywhere; the compiler, 11 of whose table types get pages, as fast as before
    - [x] `INSERT LINES OF` into a sorted table, which inserts row by row too (`TableOf.insertBlock`): merged in one
      pass where the block holds more than 16 rows and no `LOOP` runs over the table, in one slice and in pages
    - [x] the cells of sorted tables pass on the form the rule gives them, and the seed is written again
12. [ ] **Field symbols into tables that change, by position.** A table type that a `LOOP AT … ASSIGNING` or
    `READ TABLE … ASSIGNING` points into gets slots wherever the root changes a table of a compatible type at all, or
    calls a method ([spec/storage.md](spec/storage.md), "The rule"): the analysis does not look at where the change
    stands relative to the field symbol. So a sorted table filled out of order and then looped over with `ASSIGNING`,
    the usual way, gets slots instead of rows in pages (step 11): filling about twice as slow, `LOOP AT` two to eight
    times ([compiler_performance.md](compiler_performance.md), "Sorted tables that grow out of order"), and a standard
    table filled by `APPEND` and looped over the same way loses rows next to each other.
    - [x] first the loop on its own: a field symbol of `LOOP AT … ASSIGNING` used only in the body of its loop, where the
      body changes no table of a compatible type and calls no method that may, needs no slots, wherever else the
      root changes such tables (2026-12-19, [spec/storage.md](spec/storage.md), "The rule"). Any method call in the
      loop counts, as elsewhere in the analysis; the compiler's own table types keep their forms
      (`test/abap_compiler.test.ts`, "field symbols of LOOP AT … ASSIGNING used only in their loop")
    - [x] then by position in the procedure: a field symbol or a reference of `READ TABLE … ASSIGNING`, `ASSIGN` or
      `REFERENCE INTO` not used after the next change of a table of a compatible type (2026-12-19,
      [spec/storage.md](spec/storage.md), "The rule"): the lowering records the units of the flow, one per statement,
      the loops and the uses of field symbols and data reference variables; a pointer of `READ TABLE … ASSIGNING |
      REFERENCE INTO` or `ASSIGN itab[ … ]` gets slots for its table type only where a change may follow it and a use
      may follow the change, a loop making each of its statements follow every other. `LOOP AT … REFERENCE INTO`, `REF
      #( itab[ … ] )` and the pointers of `FOR` keep the earlier rule. The field symbols of `LOOP AT … ASSIGNING` in
      methods, which the first part left out, are analysed too, and a write through a pointer that needs no slots is
      still checked against the keys (`test/abap_compiler.test.ts`, "pointers of READ TABLE and ASSIGN by position")
    - [ ] the cells of field symbols and references pass on the forms the analysis gives (a wrong proof fails a cell by
      the check of the pointers), the compiler and the benchmark of step 11 timed again, and the seed is written again
13. [ ] **Close**: an inventory of the refusals, as milestone 1 made one, every fixture within the milestone run, every
    exit criterion checked off

## Decisions that stay

- **The static path is in milestone 2** (out of scope from 2026-12-04, taken up again 2026-12-09 as step 2,
  [aot_for_abap.md](aot_for_abap.md), "Static operands"): the compiler written in ABAP no longer waits for it, and the
  build time of the rule tables needs it. Benchmarks against hand-written Go stay out of scope; the measure is the
  build time of [compiler_performance.md](compiler_performance.md).
- **p arithmetic optimisation** (proposed 2026-12-07, built 2026-12-09 with step 2.1, [p_arithmetic.md](p_arithmetic.md)):
  interim results of a `p` calculation as 128-bit decimals without allocation, the `big.Int` arithmetic kept for 63
  digits and for what does not fit, and, with the static path, no restart where the types prove that none can
  happen. Same results, every cell unchanged. Every real program depends on `p`, so its speed counts beyond the
  build time of the compiler.
- **Integer operands** (2026-12-10, [aot_for_abap.md](aot_for_abap.md), "Integer operands"): an operand of type `f`,
  `decfloat16` or `decfloat34` at build time where ABAP expects an integer is refused by the scope pass
  (`src/scope/float_integer_argument.ts`); the program writes `CONV i( … )`. The rule tables keep the cells of such
  operands for the generic path; end to end the 1,136 cells of 23 tables with a static floating point operand there are
  refused and not run.
- **Macros** wait: no milestone program has a `DEFINE` (2026-11-28). Mapping each expanded token back to its
  position, and refusing an object that defines the same macro twice, come with the milestone that takes them.

## Open, outside the milestones

- [ ] table expressions with methods, refused until the milestone that compiles methods (milestone 2, "The root"): one as
  an actual parameter that a method writes, and a method call inside the brackets
- [ ] `out->write( )` of structures and tables (open-steamgate's format: a structure as one
  `field: value, field: value` line, a table as a header row and tab-separated rows)
- [ ] the scope pass ([aot_for_abap.md](aot_for_abap.md), "Four kinds of refusal"): the restrictions of AOT
  compilation the lowering refuses today (code named dynamically, `CASTING`, ...), moved there as they come up; part
  of the ABAP compiler since 2026-12-12, so `src/scope/` is ported to it when its rules are next touched or as a step
  of its own
- [ ] **execution safety** ([aot_for_abap.md](aot_for_abap.md), "Execution safety by a smaller language"): the
  refusal of failures certain within a procedure and the folding of known values, by an analysis of the procedure's
  data flow. A milestone after the one that compiles procedures, or part of it, not milestone 2: its roots have no
  procedures, `RAISE EXCEPTION`, `RETURN` and calls come with procedures, the analysis must know every write
  (field symbols and references, step 5), and the run-time errors of the cells that raise are then tested through
  field symbols. Milestone 2 builds the static path without it and runs every cell end to end, those that raise
  included
- [ ] **parallel loops** ([aot_for_abap.md](aot_for_abap.md), "Parallel loops", proposed 2026-12-19): a `LOOP` whose
  rows are independent runs in chunks on several goroutines with exactly the sequential result, `APPEND`s joined in
  chunk order, `i`, `int8` and `p` totals summed per chunk, an exception rerun sequentially from its chunk. Needs the
  analysis of data flow of execution safety, so with or after it; and a runtime that is safe to read from several
  workers (stale secondary indexes rebuilt before the loop, every lazily built structure under the race detector)

## Critical path: the specification of ABAP's rule tables

[aot_for_abap.md](aot_for_abap.md) decided that the generic run-time rules must be **complete from the start**:
an operand of `TYPE any` can hold any DDIC type at run time (dynamic SQL, `CREATE DATA … TYPE (n)`), and a missing
rule cannot be refused at run time, so any gap is a wrong assignment. The generic path, and with it dynamic SQL and
RTTI, cannot ship before the rules are complete.

**What is on the critical path is the specification, not any implementation.** For every cell: the expected
behaviour (including the exception SAP raises), its source in the keyword documentation, and a test snippet. It is
runtime-neutral: an AOT runtime implements it once in its own code. Expected behaviour is worked out from the
keyword documentation and written down as test cases; SAP is the reference, no runtime is.

The tables, over the elementary kinds `c n d t x string xstring i int8 b s p f decfloat16 decfloat34 utclong`
(structures and tables follow component rules and fragment views):

| Table | Covers |
|---|---|
| conversion (about 16 × 16) | `=`, `MOVE`, parameter passing, `MOVE-CORRESPONDING`, table keys |
| comparison | `=`, `<`, `IS INITIAL`, `READ … WITH KEY`, `SORT` |
| calculation type | arithmetic, `COLLECT`, `DIV` / `MOD` / `**`, overflow classes |
| output formatting | string templates (`WRITE` takes strings only since 2026-11-27, see "Purpose") |

Specified so far: the conversion, calculation type and comparison tables over the elementary kinds, with their
special values, string templates, the built-in functions and the string and byte statements, subfields, `DESCRIBE
FIELD`, the dataset statements and the structures and tables of the bootstrap subset ([spec/](spec/); how each grew is
in [compiler_history.md](compiler_history.md)).

What the tables have to settle, by example: the issues raised in abaplint/transpiler from #2019 on are one-off
findings of exactly these rules. Of 73, 57 fall inside the four tables or the structure rules (conversion 17,
calculation type and precision 11, overflow and range 8, structure moves 7, comparison 6, output formatting 6,
precedence 2). The tables are to settle such cases systematically, as grids of cells (every operator, kind, boundary
value and context), not one issue at a time; the snippets of those issues and PRs are a source of cells, and a cell
whose expected behaviour contradicts a spec is reopened there.

Next, with milestone 2:
- [ ] the rest of the comparison table: `IS ASSIGNED`, `IS BOUND`, structures, internal tables and references, and the
  comparisons inside statements (`READ TABLE … WITH KEY`, table keys, `SORT`, `DELETE ADJACENT DUPLICATES`); `IS
  SUPPLIED`, `IS INSTANCE OF` and the predicate functions of other than tables come with procedures and objects.
  `SORT … AS TEXT` stays a build error until specified
- [ ] structure rules of the conversion table: `MOVE-CORRESPONDING`, `CORRESPONDING`; moves between flat structures
  by their fragment views are compiled for every valid move, from the types and without a layout (decision "Fragment
  views without a layout", 2026-12-10), while the operations that depend on ABAP's memory layout stay build errors
- [ ] the rest of the calculation type table: `COLLECT` and `SUM` are compiled; arithmetic expressions as actual
  parameters come with procedures
- [ ] `INSERT LINES OF` into a sorted table with a non-unique key, under the decision "Documentation enforced
  behaviour" (2026-11-30, [aot_for_abap.md](aot_for_abap.md))

## Data-dependent differences

Found in the review of 2026-11-25 ([aot_for_abap.md](aot_for_abap.md), "Data-dependent differences"): behaviour
that depends on data or the run-time environment, so the build cannot refuse it. Each is a bug under the guiding
principle until fixed, made a static input or listed as an exception. Text as UTF-16 ([compiler_history.md](compiler_history.md)) was the
first of this kind.

- [x] `**` on `f`: work out expected values over a sweep of inputs and compare `math.Pow`; on a difference,
  a correctly rounded `pow` or one that matches ABAP's. Done 2026-11-30: the GNU C library's `pow` without fused
  multiply-add, ported to Go (decision in [aot_for_abap.md](aot_for_abap.md), "Data-dependent differences"), 3,080
  cells in `calculation.tsv`
- [x] `exp` and `log` on `f`: the same, ported from the same library. Done 2026-11-30, 1,370 cells in
  `calculation.tsv`
- [x] `exp` and `log` in `decfloat34`: IBM's decNumber library, ported to Go. Done 2026-11-30, 2,638 cells in
  `calculation.tsv`
- [x] `log10`, the trigonometric and the hyperbolic functions on `f`: the same, with the numeric functions; `sqrt`
  is expected to be correctly rounded, as Go's `math.Sqrt` is. Done 2026-11-30: `log10`, `sinh`, `cosh` and `tanh`
  ported from the same library, `sin`, `cos`, `tan`, `asin`, `acos` and `atan` correctly rounded (ported from
  CORE-MATH), 6,690 cells in `calculation.tsv`; `log10` in `decfloat34` from decNumber, 1,325 cells
- [ ] list columns by display width: East Asian full-width characters take two columns in the list processor,
  with test cases
- [x] decide unspecified but deterministic behaviour (2026-11-25): case by case, the fastest implementation
  first, elementary types always exact. `SORT` without `STABLE` sorts stably, as `SORT … STABLE` does (revised
  2026-12-12: sorting the keys copied out with their positions makes the stable sort the fastest one), and
  `DELETE ADJACENT DUPLICATES` follows its order
- [x] `DO n TIMES` with a data object beyond the range of `i`: ABAP is expected to differ by type, a runtime error
  for `int8`, `p` and text, while an `f` or a decimal floating point number raises nothing and the passes do not
  follow from the value. Done 2026-12-04: made a runtime error for every type, as the places of `SHIFT`
  ([spec/special_values.md](spec/special_values.md), "Other statements"). Offsets and lengths of subfields are
  settled (2026-12-01, [spec/substring.md](spec/substring.md), "Offset and length operands")
- [x] `READ TABLE … BINARY SEARCH` on a table not sorted by the search key: decided by the same rule when it is
  compiled. With duplicates in a correctly sorted table the keyword documentation specifies the first hit (lowest
  line number), so that case is exact, not open. Done 2026-12-11: the binary search is specified step by step
  ([spec/table_statements.md](spec/table_statements.md), "READ TABLE"), so its result on unsorted rows follows from
  the rows alone, at the cost of any other binary search
- [x] the order of two references, which the keyword documentation leaves to the kernel: none (2026-12-13), every
  operation that needs one is refused at build time ([spec/references.md](spec/references.md), "No order of
  references"); equality is complete without it
- [ ] regular expressions: a pattern must be a literal or a finite set, checked at build time against what the
  engine supports; a computed pattern is a build error; the supported subset written down with test cases
- [ ] Open SQL semantics specified before the translation is ported: text order (binary order of code units),
  trailing blanks, null values against initial values, `LIKE`, types and rounding of SQL arithmetic and aggregates
- [ ] LUW semantics specified before the LUW code is ported: implicit database commits, `PERFORM ON COMMIT`, the
  update task, `ROLLBACK WORK`
- [ ] time zones from ABAP's own rules (the `TTZ*` tables, or the user setup without a database); Go's time zone
  database never used for ABAP time
- [ ] character properties: case mapping over every UTF-16 code unit against expected values (done 2026-12-01,
  [spec/functions.md](spec/functions.md), "Case mapping"); regular expression character classes remain. `AS TEXT`
  and `SET LOCALE` stay build errors until specified
- [ ] per-session state decided in code before the first service root: statics, class constructors,
  `LOAD-OF-PROGRAM`, ABAP and SAP memory, `sy` fields, `SET COUNTRY`; no Go globals for any of them

## Reuse from open-steamgate

Decided 2026-11-25 ([aot_for_abap.md](aot_for_abap.md), "Reuse open-steamgate as far as the guiding principle
allows"): before building a part, look at how open-steamgate does it and take what fits. This runs alongside the
critical path: the rule tables stay abap2go's own, and every part taken has to pass them. Snapshot: `main`
`918a099` (2026-11-25).

- [ ] inventory: list open-steamgate's parts in the groups of the decision (taken as it is, taken then specified,
  ported, kept as abap2go's own), with the source files, their size and what each depends on, so the order below is set from it
- [ ] the seam between compiled code and the environment (database, LUW, locks, jobs, HTTP), defined before the
  first environment part is taken (see the "A seam first" point of the decision)
- [ ] runtime pieces that do not depend on the value model, as the compiler needs them: compression and
  checksums as they are; regular expressions, code pages, JSON parsing and HTTP utilities with their rules
  written down and tested first (revised 2026-11-25)
- [ ] the lowering of statements, construct by construct as the compiler grows, each with its test classes from
  `tools/gogen/testdata*`; expected answers that contradict a rule-table cell reopen that cell
- [ ] `ANORMALIES.md`: each entry checked against the rule tables; an entry outside them becomes a cell or a work
  item. The 43 entries on elementary fields are checked (2026-11-28, [open-steamgate-notes.md](open-steamgate-notes.md),
  "`ANORMALIES.md` against the rule tables"): abaplint mistypes one, the rest agree or are cells of the template
  and function specifications. Left: the entries on tables, the database and the environment, as those parts come
- [ ] attribution kept current: `NOTICE` names every file taken or ported, with the pinned commit
