# abap2go compiler roadmap

Issue numbers: `abaplint#` = abaplint/abaplint; a bare number belongs to abap2go.

This file is the source of the compiler's status: what it is to do next and what holds while it does.

## Purpose

**The goal is an AOT compiler for ABAP:** ABAP compiled ahead of time into standalone executables that run at a
speed comparable to Go, with no ABAP application server and no JS runtime (a database, embedded or external, is
allowed), **compiled by a compiler written in ABAP** (2026-11-29), which compiles itself since 2026-12-06 and is
built from its seed ([bootstrap_subset.md](bootstrap_subset.md)). What lasts is the Go runtime, the tests
and the dump format ([dump_format.md](dump_format.md)). The source is assumed valid ABAP (see "Valid input
is assumed" in [aot_for_abap.md](aot_for_abap.md)). The design is [aot_for_abap.md](aot_for_abap.md). Work on
open-abap-core and work on abaplint are lines of work of their own, each with its rules, priorities and status:
[open-abap-roadmap.md](open-abap-roadmap.md) and [abaplint_roadmap.md](abaplint_roadmap.md).

Priority, when choosing what to pick up next (revised 2026-12-22):
1. **the next milestone**, to be defined: generic types, `CREATE DATA`, dynamic names, `CASTING` and RTTI are planned as milestone 4.
   As in the milestones before, the runtime first, then the compiler
2. **open-abap-core**: its pure-ABAP classes (RTTI, XML, JSON, HTTP, conversions, ...) are compiled into AOT
   binaries as they are; its kernel and JS parts do not carry over

- ABAP behaviour is the reference. **Classic modern ABAP is the reference**: the current on-premise language with
  its modern syntax (7.40 and later), not ABAP Cloud
- **the target release is abaplint's `v816`** (2026-12-22, `v758` before): the input is read as ABAP of that release, so
  a statement or an addition it brings is valid input, and one that only a later release has is not
- the expected behaviour is worked out from the keyword documentation before it goes into code or a PR
- nothing that would stop ABAP from compiling ahead of time: nothing that needs a JS host or a compiler at run time
- every feature is compiled by the ABAP compiler only (`compiler/src`); the frontend (abaplint, the checks of
  `src/check/` and the dump writer) stays TypeScript ([aot_for_abap.md](aot_for_abap.md), "The frontend and the
  dump"). The scope pass is part of the ABAP compiler (2026-12-12); `src/scope/` runs in the frontend until it is
  ported. The compiler's own source may use a feature once the compiler compiles it, where that
  helps; a change of the compiler is followed by `npm run seed`
- out of scope: the transpiler's JS runtime. Its tests matter as snippets with
  ABAP's expected behaviour; JS fixes are tracked with the transpiler, not here
- of the list processor's statements only `WRITE` is in scope (2026-11-26): `ULINE`, `SKIP`, `NEW-LINE`,
  `NEW-PAGE`, `FORMAT`, `POSITION`, `BACK`, `RESERVE`, `TOP-OF-PAGE`, `END-OF-PAGE` and the interactive list events
  are not compiled, and their abaplint issues are not picked up
- **`WRITE` takes strings only (2026-11-27):** `WRITE [/] <operand>` with a text literal, a string template or a
  variable of the built-in type `string`, and since 2026-12-22 any data object (a variable, a component, a field
  symbol, a dereferenced reference, a row, an attribute) that is a string without a conversion exit; nothing else is
  compiled. abap2go's list is stdout, not a report on a
  screen, so the classic list formatting buys nothing. Out of scope: `WRITE` of any other type (numbers, `c`, `d`,
  dictionary types, structures), positions and lengths, `AT`, `NO-GAP`, justification, the formatting additions,
  `WRITE … TO` and `DESCRIBE … OUTPUT-LENGTH`. Formatting is written out in a string template
  (`WRITE |{ amount NUMBER = USER }|`, `|{ matnr ALPHA = OUT }|`), so no statement in scope calls a conversion
  exit implicitly (see [aot_for_abap.md](aot_for_abap.md), "Conversion exits: only explicit calls"). The list
  layout already ported stays: one blank between outputs, `/` starts a line, trailing blanks removed

## Where things stand (2026-12-30)

- **Milestone 3 is reached** (2026-12-30): every procedure and class that a report's `START-OF-SELECTION` reaches compiles. Subroutines and static methods compile with every kind of completely typed parameter,
  `STATICS` and `WRITE` in procedures and `PERFORM` into other programs (step 2), static methods of local classes, static attributes, class constructors and enumerated types (step 3),
  objects with their attributes, methods and constructors, and chained calls (step 4), inheritance, interfaces, casts and type checks (step 5),
  exceptions (step 6) and events (step 7). A few forms wait for abaplint ("Open, outside the milestones").
- **Milestone 2 is reached** (2026-12-22): every operation on structures and internal tables in a report's
  `START-OF-SELECTION` compiles.
- **Milestone 1 is reached** (2026-12-08): every operation on elementary fields in a report's `START-OF-SELECTION`
  compiles.
- **The compiler is self-hosted** (2026-12-06): written in ABAP, built from its seed (`compiler/seed`). CI checks the
  fixed point: the seed compiles the compiler's source into the seed. The TypeScript compiler is gone.
- **Tests:** the tests of this repository are taken from the tests of abaplint/transpiler and open-steamgate, as far as
  they are within the scope above ([NOTICE](../NOTICE)).

## Milestone 3: procedures and objects

Defined 2026-12-23. **Every procedure and class that a report's `START-OF-SELECTION` reaches compiles, with completely
typed parameters and calls by static names.** Everything milestones 1 and 2 compile keeps compiling, and takes the new
operands (attributes, parameters, method calls) wherever ABAP does. What does not affect the milestone is out of scope.

In scope:
- **procedures**: `FORM` and `PERFORM`, within the program and into other programs named statically (added 2026-12-28), and methods, with every kind of parameter, passed by
  reference and by value, optional ones and defaults included; functional calls and chains of calls as operands
- **classes and interfaces**, local and global: instance and static components, constructors, visibility, friends,
  inheritance, abstract and final classes and methods, interfaces with aliases
- **object references**: creating objects, casts, type checks and comparisons
- **exceptions**: the hierarchy of exception classes, raising, handling, cleaning up, retrying and resuming; the
  classic exceptions of methods
- **events** of classes and interfaces with their handlers
- **enumerated types**, and `IS REQUESTED` as `IS SUPPLIED` (added 2026-12-23)
- **state**: static attributes, `STATICS` and class constructors belong to the session, never to a Go global
  ([aot_for_abap.md](aot_for_abap.md), "Data-dependent differences")

Out of scope: generic types, `CREATE DATA` and `NEW` of data objects, dynamic names and calls (also `PERFORM … IF FOUND` with a name that is not a literal), `CASTING`, RTTI, references to
reference variables (these are planned as milestone 4); function modules, `LOAD-OF-PROGRAM`, macros, regular expressions, Open SQL,
ABAP Unit, weak references, shared objects and execution safety.

Steps, each with the runtime before the compiler:
- [x] 1. the inventory and the plan (2026-12-23)
- [x] 2. `FORM` and parameter passing (2026-12-29)
  - [x] a. `FORM` without parameters, and the state of the session (the list, `STATICS`) (2026-12-23). Every generated
    procedure takes the program's own session type ([aot_for_abap.md](aot_for_abap.md),
    "Data-dependent differences", item 9), so that signatures change once. The statics of a procedure are behind one
    pointer, allocated on first access
  - [x] b. parameters of `FORM` and of static methods (2026-12-23), [aot_for_abap.md](aot_for_abap.md), "Parameters". A
    structure passed by value is copied only where the procedure could change it or see it change; one returned is copied
    once, into its target, as an exception must leave the target unchanged. Subfields after
    `CHANGING` compile with a constant offset and length
  - [x] c. `PERFORM … IN PROGRAM` with the program itself or another one (added 2026-12-28, done 2026-12-29). Subroutine and program are written
    directly or as text literals, nothing else, so the call is as static as one within the program. A program or subroutine that is not in
    the packages is a build error ([aot_for_abap.md](aot_for_abap.md), "The closed world"); with `IF FOUND`
    the statement is skipped instead, as the names are known at build time (2026-12-29).
    - the root reaches into other executable programs and subroutine pools; what no call reaches is not compiled.
      Function pools come with function modules, and called programs with includes are refused
    - the global data of each called program is in the session, like static attributes, and its local classes, types and
      subroutines are apart from those of the same name in another program
    - the syntax check knows nothing of the other program, so the compiler refuses an actual parameter that has not the type of
      the formal one, and a literal that is no value of it, where the call could only raise an exception
    - a called program with a `LOAD-OF-PROGRAM` block is refused, as a root with one is: the block would run at the first call,
      though no statement names it. Without the block, loading a program does nothing a program can see
- [x] 3. static components (2026-12-23)
  - [x] a. local classes, static methods, a method call in every operand position (2026-12-23),
    [aot_for_abap.md](aot_for_abap.md), "Calls as operands"
  - [x] b. static attributes (2026-12-23), behind one pointer per class, allocated on first access (aot_for_abap.md, the
    same item)
  - [x] c. class constructors (2026-12-23), which run where the keyword documentation puts them (aot_for_abap.md, the same
    item).
  - [x] d. enumerated types (2026-12-23), values of their base types at run time ([aot_for_abap.md](aot_for_abap.md),
    "Enumerated types")
- [x] 4. instances and object references (2026-12-28)
  - [x] a. creating objects, attributes, methods, references as operands (2026-12-23), of classes without a superclass and
    without an instance constructor. A reference is a pointer to a struct per class, chosen by measurement with inheritance and
    interfaces in mind ([aot_for_abap.md](aot_for_abap.md), "Objects")
  - [x] b. instance constructors with their parameters, for `NEW` and `CREATE OBJECT`, and chained calls (2026-12-28)
- [x] 5. inheritance and interfaces (2026-12-28)
  - [x] a. inheritance (2026-12-28): redefinitions, `super->m( )`, `super->constructor( )`, abstract and final classes and methods,
    references to a subclass as references to its superclass, class constructors along the superclasses. A call that can reach
    several redefinitions switches on the class number of the object, one that can reach only one is direct
    ([aot_for_abap.md](aot_for_abap.md), "Objects").
  - [x] b. interfaces and aliases (2026-12-28): local and global interfaces, component interfaces, their methods, attributes and
    constants through an interface reference, a class or an alias, `DATA VALUES`, `DEFAULT IGNORE` and `FAIL`, abstract and final interface
    methods, references to a class as references to its interfaces, also in whole tables. A class number in the object decides where a
    call or an attribute leads ([aot_for_abap.md](aot_for_abap.md), "Objects")
  - [x] c. casts and type checks (2026-12-28): `?=`, `CAST` as an operand, as a target and in front of a call, `IS INSTANCE OF`,
    `CASE TYPE OF` and `REF TO object`. A cast that the types already guarantee costs
    nothing, any other one is a switch on the class number ([aot_for_abap.md](aot_for_abap.md), "Objects"). `REF TO data`
    comes with milestone 4. Waiting for abaplint: `IS INSTANCE OF` in `WHERE`
    ([arcanist123/abaplint#497](https://github.com/arcanist123/abaplint/issues/497)), `MOVE … ?TO`
    ([#498](https://github.com/arcanist123/abaplint/issues/498)), `CAST type( dref )->comp`
    ([#499](https://github.com/arcanist123/abaplint/issues/499))
- [x] 6. exceptions ([aot_for_abap.md](aot_for_abap.md), "Exceptions: a panic for class-based ones")
  - [x] a. exception classes, raising, catching and propagation (2026-12-28). An exception class is compiled as every other
    class. `RAISE EXCEPTION TYPE` creates its object only where something takes it, and the classes a `TRY` catches are a list
    created once. `get_text( )` of the runtime's exceptions returns a sentence of abap2go; classes with messages or text ids are
    not supported yet ([lib/README.md](../lib/README.md)). Waiting for abaplint: `CLEANUP INTO`
    ([arcanist123/abaplint#513](https://github.com/arcanist123/abaplint/issues/513))
  - [x] b. `RESUME`, `THROW`, classic and undeclared exceptions (2026-12-28). A `CATCH BEFORE UNWIND` block runs on top of the
    stack of the raise, which `RESUME` returns to. A method with `EXCEPTIONS` takes a pointer to the number of its exception. A
    procedure that does not declare an exception passes it on as `CX_SY_NO_HANDLER`, which costs a call nothing. Not
    supported yet: `MESSAGE … RAISING`, `RAISE EXCEPTION … MESSAGE` and `THROW` with a message.
    Waiting for abaplint: data objects as actual parameters of `THROW`
    ([arcanist123/abaplint#544](https://github.com/arcanist123/abaplint/issues/544))
- [x] 7. events (2026-12-28): `EVENTS` and `CLASS-EVENTS` of classes and interfaces, `RAISE EVENT`, `SET HANDLER` with `FOR`,
  `FOR ALL INSTANCES` and `ACTIVATION`, `sender`, `DEFAULT` and `OPTIONAL` parameters. Each event is a Go function that walks the
  lists of its handlers and calls them directly ([aot_for_abap.md](aot_for_abap.md), "Events")
- [x] 8. close (2026-12-30)
  - [x] a. an inventory of the refusals (2026-12-28), from the compiler's messages, small programs for each feature and for
    features together, and the upstream tests that are not imported
  - [x] b. what the inventory found missing (2026-12-29):
    - [x] `PERFORM` with a literal or a constant for a parameter the subroutine only reads (2026-12-29): the compiler knows of
      each statement which operands it writes. Still refused where a field symbol or a reference points at the parameter, even if
      nothing is written through it
    - [x] `IS SUPPLIED` of a `RETURNING` parameter, true where the call uses the result, and of a table parameter written `t[]`
      (2026-12-29)
    - [x] a table written `t[]` as an actual parameter and at every other position of an operand (2026-12-29)
    - [x] `RETURN` with an expression (2026-12-29): the assignment to the `RETURNING` parameter, then `RETURN`
    - [x] `RAISE SHORTDUMP` (2026-12-29): a runtime error that nothing catches, and `THROW SHORTDUMP` in `COND` and `SWITCH`
    - [x] `CLASSNAME` and `METHODNAME` of the exceptions the runtime raises, as far as their classes have them (2026-12-29): of a
      method without an implementation, of an actual parameter that the method cannot write, and `CLASSNAME` of an exception that
      a procedure does not declare
    - [x] a component of a structured constant behind `VALUE` (2026-12-29), and `sy-uname`, `sy-langu`, `sy-abcde` and `sy-msg*`
      behind `DEFAULT` and as operands. They are read only, and `sy-msg*` stay initial, as no message is sent yet
    - [x] `!name` as an actual parameter and at every other position of an operand (2026-12-29)
    - [x] an attribute of a new object as a target, `NEW cls( )->attr = …`, and behind `ASSIGN`; an attribute behind a reference in a
      structured result, `m( )-oref->attr`, and `m( )-dref->*` (2026-12-29)
    - [x] a move between tables whose structured rows hold references to a superclass and to a subclass, and a row of the one as the
      work area of `MODIFY TABLE`, `DELETE TABLE` and `READ TABLE` of the other (2026-12-29)
    - [x] an attribute behind `COMPARING` of `DELETE ADJACENT DUPLICATES`, and a reference together with an attribute of its
      object in one key (2026-12-29). `COMPARING` of `READ TABLE` waits for abaplint
      ([arcanist123/abaplint#659](https://github.com/arcanist123/abaplint/issues/659)). Behind `TRANSPORTING` and `SORTED BY`
      the keyword documentation allows no attribute
  - [x] c. every criterion below checked (2026-12-30)
    - [x] a write to a read-only data object through a field symbol or a data reference ends the program (2026-12-30): of an
      `IMPORTING` parameter passed by reference
      ([keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapmethods_parameters.htm)), a variable
      of `FINAL`, a structured constant and a constant table, with their components and rows. `IMPORTING REFERENCE( )` compiles too,
      and so does an elementary constant named behind an object reference in `ASSIGN` and `REF`
    - [x] the same for `READ-ONLY` attributes outside of their class, its subclasses and
      [friends](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenfriends.htm), for `me` and for enumerated constants
      (2026-12-30); a [`FOR w IN itab`](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenfor_itab.htm) ends the program
      where its table is cleared, sorted or replaced meanwhile; `ASSIGN` and `REF` take every compiled system field
    - [x] a data reference to local data of a procedure that has ended is not bound any more (2026-12-30). Per the
      [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenheap_stack_reference.htm) it is no
      longer valid, so `IS BOUND` is expected to be false and a use to end the program. A procedure that such a
      reference can leave has a frame for each call ("References to local data" in
      [aot_for_abap.md](aot_for_abap.md)); this covers variables, parameters and rows of tables

Reached 2026-12-30:
- [x] every operation of the milestone compiles, with ABAP's results; no "not compiled yet" finding is left for one (2026-12-29). The
  forms that wait for abaplint do not hold up the milestone (decided 2026-12-30), see "Open, outside the milestones"
- [x] the upstream tests within the milestone are imported and run end to end (2026-12-29)
- [x] no state of a session is held in a Go global (2026-12-30)
- [x] the cost of a call is measured, with elementary parameters and with a structure of 500 fields, as wide database
  tables have: passed by reference, passed by value, returned, as a local work area and as a static attribute (2026-12-30,
  [calls.md](performance/calls.md))
- [x] the build time of the compiler has not become worse: the same on the same source (2026-12-30, [calls.md](performance/calls.md))
- [x] the compiler is self-hosted and its seed current (2026-12-30)
- [x] CI passes (2026-12-30)

## Decisions that stay

- **The static path** (out of scope from 2026-12-04, taken up again 2026-12-09 and built as step 2 of milestone 2,
  [aot_for_abap.md](aot_for_abap.md), "Static operands"): the compiler written in ABAP no longer waits for it, and the
  build time of large programs needs it. Benchmarks against hand-written Go stay out of scope; the measure is the
  build time of [compiler_performance.md](performance/compiler_performance.md).
- **p arithmetic optimisation** (proposed 2026-12-07, built 2026-12-09 with step 2.1, [p_arithmetic.md](performance/p_arithmetic.md)):
  interim results of a `p` calculation as 128-bit decimals without allocation, the `big.Int` arithmetic kept for 63
  digits and for what does not fit, and, with the static path, no restart where the types prove that none can
  happen. Same results. Every real program depends on `p`, so its speed counts beyond the
  build time of the compiler.
- **Integer operands** (2026-12-10, [aot_for_abap.md](aot_for_abap.md), "Integer operands"): an operand of type `f`,
  `decfloat16` or `decfloat34` at build time where ABAP expects an integer is refused by the scope pass
  (`src/scope/float_integer_argument.ts`); the program writes `CONV i( … )`.
- **Macros** wait: no milestone program has a `DEFINE` (2026-11-28). Mapping each expanded token back to its
  position, and refusing an object that defines the same macro twice, come with the milestone that takes them.

## Before milestone 4: a compiler that can be read

Decided 2026-12-30. The source is still written in the subset it was bootstrapped with. It is moved to
[abap_style.md](abap_style.md) and [compiler_style.md](compiler_style.md), without a change of the Go it writes.
- [x] the style guide, with the cost of objects measured (2026-12-30)
- [x] `ASSERT` with a comparison that does not hold shows the values of both operands in the text of the runtime error, for every program
  (2027-01-01): `ASSERT |unknown kind { kind }| = ||.` shows the message. A condition with `AND`, `OR` or `NOT`, a predicate and a comparison
  of structures, tables or references have no such values. It costs nothing where the condition holds
- [x] `READ TABLE` from the tree to the Go in the new style, its compile time compared with the old code (2027-01-01)
  - [x] the statement is taken apart (`zabap2g_read_table`), with the syntax tree in a class of its own (`zabap2g_tree`) (2027-01-01)
  - [x] the rest of the lowering (2027-01-01): the search for the row, which table expressions use too (`zabap2g_row_search`), and the findings
    (`zabap2g_context`)
  - [x] the Go (2027-01-01): the search for the row (`zabap2g_row_search_go`) and the statement (`zabap2g_read_table_go`), written through an
    object that holds the lines and their indentation (`zabap2g_code`)
- [ ] the other statements, one at a time
  - [x] `LOOP AT` (2027-01-01)
    - [x] the lowering of the loop (`zabap2g_loop_at`); the target of the rows is shared with `READ TABLE` (`zabap2g_row_target`) (2027-01-01)
    - [x] the lowering of `GROUP BY`, for `FOR GROUPS` too (`zabap2g_group_by`), with the key in a class of its own (`zabap2g_group_key`)
      (2027-01-01)
    - [x] the Go of the loops (2027-01-01): `LOOP AT` and `FOR` (`zabap2g_loop_at_go`), the members of a group (`zabap2g_members_go`) and the
      loop over groups (`zabap2g_group_loop_go`, its variables in `zabap2g_grouping_go`), with what they share in `zabap2g_rows_loop_go`
    - [x] `AT` and `SUM` (2027-01-01): the lowering (`zabap2g_control_level`) and the Go (`zabap2g_control_level_go`)
  - [ ] the statements that change the rows of a table
    - [x] the lowering of `DELETE` (`zabap2g_delete_rows`) (2027-01-02)
    - [x] the lowering of `MODIFY` (`zabap2g_modify_rows`) (2027-01-02)
    - [ ] the lowering of `INSERT`, `APPEND` and `COLLECT`
    - [ ] their Go
  - [ ] `SORT`
- [x] a row of a table expression passed to a parameter, `f( lines[ 1 ] )`, gives the tables of its type rows that never move only where the
  procedure, or one it calls, may change such a table or keeps a reference to the parameter (`zabap2g_passed_rows`) (2027-01-01)
- [ ] references to rows that stay in their method and are only read as plain Go pointers (compiler_style.md, "Speed")

## Open, outside the milestones

- [ ] **the key search of `WHERE` in the forms that lack it**: `FOR … WHERE` and `LOOP AT GROUP … WHERE` still check every
  row, where `READ TABLE`, `LOOP AT`, `MODIFY` and `DELETE` with `WHERE` search by the key (milestone 2, step 14). Only
  the speed is affected, not the result, so it did not hold up the milestone
- [ ] **forms of milestone 3 that wait for abaplint** (moved here 2026-12-30). They are validated when abap2go moves to a release that
  has them. Closed on the fork, not in 2.120.156: [#486](https://github.com/arcanist123/abaplint/issues/486),
  [#487](https://github.com/arcanist123/abaplint/issues/487), [#488](https://github.com/arcanist123/abaplint/issues/488),
  [#497](https://github.com/arcanist123/abaplint/issues/497), [#498](https://github.com/arcanist123/abaplint/issues/498),
  [#544](https://github.com/arcanist123/abaplint/issues/544). Open: [#471](https://github.com/arcanist123/abaplint/issues/471),
  [#499](https://github.com/arcanist123/abaplint/issues/499), [#513](https://github.com/arcanist123/abaplint/issues/513),
  [#630](https://github.com/arcanist123/abaplint/issues/630), [#631](https://github.com/arcanist123/abaplint/issues/631),
  [#636](https://github.com/arcanist123/abaplint/issues/636), [#659](https://github.com/arcanist123/abaplint/issues/659),
  [#667](https://github.com/arcanist123/abaplint/issues/667)
- [ ] two valid forms of the lookup form of `CORRESPONDING` wait for abaplint
  ([arcanist123/abaplint#256](https://github.com/arcanist123/abaplint/issues/256),
  [arcanist123/abaplint#257](https://github.com/arcanist123/abaplint/issues/257))
- [ ] `WRITE` of a template that is one string variable alone, `WRITE |{ s }|`, and of `CONV string( … )` is refused, though both
  are strings (found 2026-12-28)
- [ ] a bit expression with `CONV` as an operand ends in an internal error of the compiler (found 2026-12-28)
- [ ] a bit expression as the operand of `CASE`, in a string template and in `CONV` or `EXACT` is refused
- [ ] `out->write( )` of structures and tables (open-steamgate's format: a structure as one
  `field: value, field: value` line, a table as a header row and tab-separated rows)
- [ ] the scope pass ([aot_for_abap.md](aot_for_abap.md), "Four kinds of refusal"): the restrictions of AOT
  compilation the lowering refuses today (code named dynamically, `CASTING`, ...), moved there as they come up; part
  of the ABAP compiler since 2026-12-12, so `src/scope/` is ported to it when its rules are next touched or as a step
  of its own
- [ ] **execution safety** ([aot_for_abap.md](aot_for_abap.md), "Execution safety by a smaller language"): the
  refusal of failures certain within a procedure and the folding of known values, by an analysis of the procedure's
  data flow. After milestone 3, not part of it (2026-12-23); not milestone 2 either: its roots have no
  procedures, `RAISE EXCEPTION`, `RETURN` and calls come with procedures, the analysis must know every write
  (field symbols and references, step 5)
- [ ] **parallel loops** ([aot_for_abap.md](aot_for_abap.md), "Parallel loops", proposed 2026-12-19): a `LOOP` whose
  rows are independent runs in chunks on several goroutines with exactly the sequential result, `APPEND`s joined in
  chunk order, `i`, `int8` and `p` totals summed per chunk, an exception rerun sequentially from its chunk. Needs the
  analysis of data flow of execution safety, so with or after it; and a runtime that is safe to read from several
  workers (stale secondary indexes rebuilt before the loop, every lazily built structure under the race detector)
- [ ] **pointers into rows by data flow** ([loops_and_tables_optimisation.md](performance/loops_and_tables_optimisation.md),
  "Pointers into rows: a flow analysis", proposed 2026-12-19): the checks of milestone 2, step 12, replaced by an
  analysis of what each field symbol and data reference may hold, which follows `UNASSIGN`, `ELSE UNASSIGN`, `IS
  ASSIGNED` and a test of `sy-subrc` directly behind the `READ`, so that a `READ` guarded that way, or a field symbol
  unassigned at the end of each pass, keeps rows next to each other or in pages; with `LOOP AT … REFERENCE INTO` and
  `FOR`

## The generic run-time rules

[aot_for_abap.md](aot_for_abap.md) decided that the generic run-time rules must be **complete from the start**:
an operand of `TYPE any` can hold any DDIC type at run time (dynamic SQL, `CREATE DATA … TYPE (n)`), and a missing
rule cannot be refused at run time, so any gap is a wrong assignment. The generic path, and with it dynamic SQL and
RTTI, cannot ship before the rules are complete. They cover conversions, comparisons, calculations and string templates
over the elementary kinds, structures and internal tables, and are implemented once, in `runtime/go/abap`.

Left, with the milestones that need them: `IS SUPPLIED`, `IS INSTANCE OF` of a generic operand and arithmetic expressions as actual
parameters come with procedures and objects.

## Data-dependent differences

Found in the review of 2026-11-25 ([aot_for_abap.md](aot_for_abap.md), "Data-dependent differences"): behaviour
that depends on data or the run-time environment, so the build cannot refuse it. Each is a bug under the guiding
principle until fixed, made a static input or listed as an exception. Open:

- [ ] list columns by display width: East Asian full-width characters take two columns in the list processor,
  with test cases
- [ ] regular expressions: a pattern must be a literal or a finite set, checked at build time against what the
  engine supports; a computed pattern is a build error; the supported subset written down with test cases
- [ ] Open SQL semantics settled before the translation is ported: text order (binary order of code units),
  trailing blanks, null values against initial values, `LIKE`, types and rounding of SQL arithmetic and aggregates
- [ ] LUW semantics settled before the LUW code is ported: implicit database commits, `PERFORM ON COMMIT`, the
  update task, `ROLLBACK WORK`
- [ ] time zones from ABAP's own rules (the `TTZ*` tables, or the user setup without a database); Go's time zone
  database never used for ABAP time
- [ ] character properties: regular expression character classes, and `SET LOCALE`, a build error until then
- [ ] per-session state decided in code before the first service root: statics, class constructors,
  `LOAD-OF-PROGRAM`, ABAP and SAP memory, `sy` fields, `SET COUNTRY`; no Go globals for any of them

## Reuse from open-steamgate

Decided 2026-11-25 ([aot_for_abap.md](aot_for_abap.md), "Reuse open-steamgate as far as the guiding principle
allows"): before building a part, look at how open-steamgate does it and take what fits. The generic rules stay
abap2go's own, and every part taken has to agree with them. Snapshot: `main`
`918a099` (2026-11-25).

- [ ] inventory: list open-steamgate's parts in the groups of the decision (taken as it is, taken then specified,
  ported, kept as abap2go's own), with the source files, their size and what each depends on, so the order below is set from it
- [ ] the seam between compiled code and the environment (database, LUW, locks, jobs, HTTP), defined before the
  first environment part is taken (see the "A seam first" point of the decision)
- [ ] runtime pieces that do not depend on the value model, as the compiler needs them: compression and
  checksums as they are; regular expressions, code pages, JSON parsing and HTTP utilities with their rules
  written down and tested first (revised 2026-11-25)
- [ ] the lowering of statements, construct by construct as the compiler grows, each with its test classes from
  `tools/gogen/testdata*`
- [ ] `ANORMALIES.md`: each entry checked against abap2go. The 43 entries on elementary fields are checked (2026-11-28,
  [open-steamgate-notes.md](open-steamgate-notes.md)). Left: the entries on tables, the database and the environment,
  as those parts come
- [ ] attribution kept current: `NOTICE` names every file taken or ported, with the pinned commit
