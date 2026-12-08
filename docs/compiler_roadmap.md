# abap2go compiler roadmap

Issue numbers: `abaplint#` = abaplint/abaplint; a bare number belongs to abap2go.

## Purpose

**The goal is an AOT compiler for ABAP:** ABAP compiled ahead of time into standalone executables that run at a
speed comparable to Go, with no ABAP application server and no JS runtime (a database, embedded or external, is
allowed), **compiled by a compiler written in ABAP** (2026-11-29; since 2026-12-05 the only compiler from the dump to Go,
replacing the TypeScript one, which was the vehicle). What lasts is the specification, the Go runtime, the tests and the dump format
([dump_format.md](dump_format.md)). The source is assumed valid ABAP (see "Valid input is assumed" in
[aot_for_abap.md](aot_for_abap.md)). The design is [aot_for_abap.md](aot_for_abap.md). Work on open-abap-core and work on abaplint are lines of
work of their own, each with its rules, priorities and status: [open-abap-roadmap.md](open-abap-roadmap.md) and
[abaplint_roadmap.md](abaplint_roadmap.md).

Priority, when choosing what to pick up next (revised 2026-12-04):
1. **the self-hosted compiler** (below): the compiler written in ABAP, compiling itself
2. **the specification of ABAP's rule tables** (the critical path, below): runtime-neutral, SAP is the reference;
   until the compiler is self-hosted, only the cells of what its own source uses are new work
3. **open-abap-core**: its pure-ABAP classes (RTTI, XML, JSON, HTTP, conversions, ...) are compiled into AOT
   binaries as they are; its kernel and JS parts do not carry over

- ABAP behaviour is the reference. **Classic modern ABAP is the reference**: the current on-premise language with
  its modern syntax (7.40 and later), not ABAP Cloud
- the expected behaviour is worked out (keyword documentation) and written down as tests before it goes into code
  or a PR
- nothing that would stop ABAP from compiling ahead of time: nothing that needs a JS host or a compiler at run time
- out of scope: the transpiler's JS runtime. Its issues matter as cells of the specification (a snippet with
  ABAP's expected behaviour), not as JS fixes, which are tracked with the transpiler, not here
- of the list processor's statements only `WRITE` is in scope (2026-11-26): `ULINE`, `SKIP`, `NEW-LINE`,
  `NEW-PAGE`, `FORMAT`, `POSITION`, `BACK`, `RESERVE`, `TOP-OF-PAGE`, `END-OF-PAGE` and the interactive list events
  are not compiled, and their abaplint issues are not picked up
- **`WRITE` takes strings only (2026-11-27):** `WRITE [/] <operand>` with a text literal, a string template or a
  variable of the built-in type `string`; nothing else is compiled. abap2go's list is stdout, not a report on a
  screen, so the classic list formatting buys nothing. Out of scope: `WRITE` of any other type (numbers, `c`, `d`,
  dictionary types), positions and lengths, `AT`, `NO-GAP`, justification, the formatting additions, `WRITE … TO`
  and `DESCRIBE … OUTPUT-LENGTH`. Formatting is written out in a string template
  (`WRITE |{ amount NUMBER = USER }|`, `|{ matnr ALPHA = OUT }|`), so no statement in scope calls a conversion
  exit implicitly (see [aot_for_abap.md](aot_for_abap.md), "Conversion exits: only explicit calls"). The list
  layout already ported stays: one blank between outputs, `/` starts a line, trailing blanks removed

This file is the source of the compiler's status.

## The self-hosted compiler (set 2026-12-04)

**The compiler from the dump to Go is written in ABAP and compiles itself.** It comes before the rest of milestone 1
(below): each feature is written once, in ABAP, instead of in the TypeScript compiler first and again in ABAP. The
frontend (abaplint, the checks of `src/check/`, the scope pass and the dump writer) stays TypeScript, as decided
([aot_for_abap.md](aot_for_abap.md), "The frontend and the dump"). Until the compiler is self-hosted, what does not
bring it closer is out of scope, abaplint work included, other than fixes of valid code that its own source or the
tests of today need.

**The route.** The ABAP compiler first ran on the open-abap transpiler (`@abaplint/transpiler`, on Node) and is
built with abap2go since abap2go compiles its source. The transpiler was a bootstrap tool only: no compiled program
depended on it, and it went when the compiler was self-hosted (2026-12-06). The TypeScript compiler (`src/lower*.ts`, `src/ir.ts`,
`src/emit_go.ts`) was frozen from 2026-12-04 and deleted on 2026-12-05, once the ABAP compiler was level with it.

**The compiler's own source** is written in a small subset of ABAP, so that the runtime and the compiler need little
before it compiles itself: [bootstrap_subset.md](bootstrap_subset.md). In short: global classes with static methods
and one exception class, `string`, `i` and `abap_bool`, flat structures of them, standard and sorted tables with
`APPEND`, `INSERT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP` and `lines( )`, string templates and `&&`, a few string
functions, `SPLIT … INTO TABLE` and `concat_lines_of( )`, `IF`, `CASE`, `WHILE` and `DO`. Not in it: references,
field symbols, inheritance and instances other than those of the exception class, hashed tables, inline
declarations, `c` other than `abap_bool`. The subset grows only when the compiler's code needs a feature, never in
advance. The compiler is a function from the dump's files to the Go source: it reads and writes no file and keeps no
state. On the transpiler a Node script called it with the files; compiled, the report `ZABAP2G_MAIN` does, reading
the dump and writing the Go source with the dataset statements under fixed names, so that the compiled compiler is an
ordinary ABAP root ([bootstrap_subset.md](bootstrap_subset.md), "The entry point", decided 2026-12-05).

Steps, in this order; each leaves `npm test` passing:
1. [x] **The subset written down** ([bootstrap_subset.md](bootstrap_subset.md)): the types, statements and
   expressions the compiler's source may use, each with the rule tables or cells it needs. Structures and internal
   tables are not specified yet (under "Critical path", "Next"): only the cells of what the subset uses are written,
   the structure moves and the table operations with its kinds of key and table.
   - [x] the subset, with the cells each item needs (2026-12-04)
   - [x] Go text literals in UTF-8, converted once at start-up, in the TypeScript emitter, and the frontend refusing
     a text literal with U+0000 or U+FEFF, as the subset has no code units of characters
     ([bootstrap_subset.md](bootstrap_subset.md), "Text literals in the Go source"; 2026-12-04: `goText` in
     `src/emit_go.ts`, the scope rule `literal_text` in `src/scope/literal_text.ts`)
   - [x] the specification and the cells of structures and internal tables as far as the subset uses them, and of
     `SPLIT … INTO TABLE` and `concat_lines_of( )` (2026-12-04: [spec/tables.md](spec/tables.md), 428 cells in
     `structure.tsv` and `itab.tsv`, run from step 3 on)
   - [x] tables as components of a structure, so that one structure holds the tables of the dump (2026-12-05: the
     subset and [spec/tables.md](spec/tables.md), 28 more cells in `structure.tsv`)
2. [x] **The ABAP compiler on the transpiler, level with the TypeScript compiler**: the lowering and the emitter in
   ABAP, reading the dump and writing the same Go, behind `abap2go build` (an option or a setting chooses the
   compiler). Done when the example programs and the compiled-cell lists of `test/cells/` pass with it; then it is
   the compiler `npm test` runs, and the TypeScript lowering and emitter are deleted. CI runs the transpiler.
   - [x] the host (2026-12-05): `ZABAP2G_COMPILER=>COMPILE` and the exception class `ZABAP2G_CX_COMPILER` in
     `compiler/src`, transpiled by `npm run build` (`@abaplint/transpiler-cli`, pinned, with `lib/src` as the
     library instead of open-abap-core), called by `compiler/host.mjs` with the dump's files, and chosen with
     `--compiler abap` or `ABAP2GO_COMPILER=abap`. It reads `objects.tsv` and refuses a root of no object as the
     TypeScript compiler does, and every other root as not compiled yet (`test/abap_compiler.test.ts`)
   - [x] the reading of the dump (2026-12-05): `ZABAP2G_DUMP=>READ`, every file into a table of one structure, the
     values unescaped, the ids checked against the positions, the roots of the files and the index of the children
     of `nodes.tsv`, the references as a column of the tokens. Checked by writing the dump again
     (`ZABAP2G_DUMP=>WRITE`, `compiler/roundtrip.mjs`) and comparing it with the files of the frontend, for the
     example programs, the compiler's own source and a dump with every escape (`test/abap_compiler.test.ts`)
   - [ ] the lowering and the emitter, root kind by root kind, each checked by writing the same Go as the TypeScript
     compiler for the example programs and the tests of `test/`
     - [x] the frame of a report (2026-12-05): `ZABAP2G_LOWER=>REPORT` and `ZABAP2G_EMIT=>GO`, with the IR as
       flat tables (`ZABAP2G_IR`) and the walk of the syntax tree (`ZABAP2G_CST`). `REPORT` with `LINE-SIZE` and
       `NO STANDARD PAGE HEADING`, the `START-OF-SELECTION` blocks and `WRITE [/]` of a text literal, and the
       findings of what is not compiled, collected over all blocks as the TypeScript compiler does. Both compilers
       write the same Go, or refuse with the same text, for the example hello and the report cases of
       `test/abap_compiler.test.ts`. A class root and the cells are refused
     - [x] `DATA` and the variables (2026-12-05): `DATA` of the elementary types with `VALUE` of a literal or
       `VALUE IS INITIAL`, every variable declared ahead of the blocks with its start value, integer literals as `i`
       or, beyond its range, `p` (told apart as text), the variables of the root found through the references of
       the dump, constants, built-in data objects and other types refused, and `WRITE` of a variable declared with
       the built-in type `string`
     - [x] the statements of `src/lower_block.ts` (moves first), subfields, the conditions and the arithmetic, until
       every report test of `test/` compiles alike (2026-12-05: with `ABAP2GO_COMPILER=abap`, the tests of `test/`
       that fail are those of class roots only)
       - [x] the moves (2026-12-05): `target = source.` with a variable as target and a literal, a variable or
         `sy-index` as source, also in parentheses, as an assignment of Go when both have the same type and as
         `abap.Move` otherwise. Arithmetic, the assignment operators and subfields are refused as not compiled by the
         ABAP compiler yet
       - [x] subfields (2026-12-05): `base+off(len)` of a variable of type `c`, `n`, `d`, `t`, `x`, `string` or
         `xstring`, the offset and length an integer or a variable, as the source and as the target of a move and
         inside parentheses, the whole-field forms taken as the field. Each subfield is computed ahead of its
         statement (`abap.Substring`), a target overwritten in its base (`abap.MoveTo`, `abap.Overwrite`); the IR
         keeps it as a source of kind `substring`
       - [x] the conditions and the control flow (2026-12-05): `IF`, `CASE`, `DO [n TIMES]`, `WHILE`, `TRY` with
         `CATCH`, `CLEANUP` and `RETRY`, `CHECK`, `EXIT`, `CONTINUE`, `RETURN` and `ASSERT`, with conditions of data
         objects (= <> < > <= >= in every spelling, `[NOT] BETWEEN`, `NOT`, `AND`, `OR`, `EQUIV` and parentheses).
         The IR holds the branches and the conditions as tables of their own (`ZABAP2G_IR`); the emitter writes
         lines without indentation, as the TypeScript emitter does, with its loop labels and the jumps out of the
         blocks of a `TRY`. An arithmetic expression or a built-in function in a condition, as the operand of `CASE`
         or after `WHEN`, and as `n` of `DO n TIMES` is refused as not compiled by the ABAP compiler yet
       - [x] the arithmetic (2026-12-05): moves of an arithmetic expression, the assignment operators (`+= -= *=
         /=` as `target = target op ( source )`), and arithmetic expressions and `abs( )`, `sqrt( )`, `ipow( )` and
         `strlen( )` in conditions, in `BETWEEN`, as the operand of `CASE`, after `WHEN` and as `n` of `DO n TIMES`.
         The IR holds the expressions as a table of their own (`ZABAP2G_IR`), flattened from abaplint's
         right-recursive parse and grouped again by the priorities of the operators; a function of a data object in
         a comparison and an arithmetic operand of `CASE` are sources computed ahead of their use
         (`abap.MustValueOf`, `abap.MustCaseValue`), as in the TypeScript compiler
     - [x] the class root (`IF_OO_ADT_CLASSRUN`) and the cells (2026-12-05): `ZABAP2G_LOWER=>CLASSRUN` with the
       checks of the TypeScript compiler (the interface implemented by the class itself, no abstract class, the main
       source, `IF_OO_ADT_CLASSRUN~MAIN` found), `INHERITING FROM` and constructors refused as not compiled yet, the
       body of MAIN lowered as a block of a report, `out->write( )` with `data` and `name` as a statement of kind
       `console_write`, and a method that hides a built-in function refused. The emitter writes the console frame
       and, for the runner of the cells, one function per cell. With `ABAP2GO_COMPILER=abap`, every test of `test/`
       passes
     - [x] the ABAP compiler as the one `npm test` runs, CI running the transpiler, and the TypeScript lowering and
       emitter deleted (2026-12-05). `abap2go build` has no choice of compiler any more. What the ABAP compiler
       writes for the roots of `test/abap_compiler.test.ts`, the Go or the refusal, is kept in
       `test/abap_compiler/<case>.txt` as the TypeScript compiler wrote it (`UPDATE_GOLDEN=1` rewrites them). CI
       builds the transpiled compiler for the cells and spreads the rule tables over four runners (`CELLS_SHARD`).
       On the transpiler each ABAP field of the dump is an object of its own, so the heap grows with
       the lines of a program, not with its cells
       - [x] programs of cells short enough for the transpiler (2026-12-05): two cells of `describe_field.tsv` set an
         `n` of length 262143 one piece of eight characters at a time, 131,000 lines each, and their program needed
         more than Node's default heap. The runner writes a run of equal pieces in a `DO` loop
         (`test/cells/values.ts`), which brings that program from 277,000 lines to 13,700. Every table then passes
         with the ABAP compiler at 2,000 cells per program, the largest build at about 1.8 GB
3. [x] **The runtime and the dump for structures and tables**: the Go runtime holds structures and the internal
   tables of the subset; the dump carries what the lowering of these needs; the cells of step 1 pass on the generic
   path. The classes and the exception, planned here at first, are part of step 4.
   - [x] structures (2026-12-05): a structured type is an `abap.Type` of kind `KindStruct` with its components, a
     value an `abap.Struct`, one value per component, copied on every move (`runtime/go/abap/structure.go`,
     [spec/storage.md](spec/storage.md), "Structures"). The dump has the kind `structure` and `components.tsv`. The
     ABAP compiler compiles, ahead of step 4, `TYPES BEGIN OF … END OF` and `TYPES`, `DATA` of a structured type
     with elementary components, moves between structures of compatible types, components as sources and targets
     (also with subfields), and `CLEAR` of a variable or a component; structures as other operands, structures of
     structures and table components are refused as not compiled yet. Of the 43 cells of `structure.tsv`, the 15
     without tables pass on the generic path (`structure_test.go`) and 13 of them compiled end to end; the other two
     need `abap_false` and `&&`, which the ABAP compiler does not compile yet (step 4). The 28 with table components
     wait for internal tables
   - [x] internal tables: standard and sorted tables, the table components of structures and the rest of
     `structure.tsv`, and `itab.tsv` (the four cells that need `&&` and `abap_false` pass with step 4)
     - [x] the runtime (2026-12-05): a table type is an `abap.Type` of kind `KindTable` with its row type, kind and
       key, a value an `*abap.Table`, its rows in order, copied on every move and on every read and write of a row
       (`runtime/go/abap/table.go`, [spec/storage.md](spec/storage.md), "Internal tables"), with the statements and
       functions of the subset. All 43 cells of `structure.tsv` and all 413 of `itab.tsv` pass on the generic path
       (`structure_test.go`)
     - [x] the dump: table types and their keys (2026-12-05): the kind `table` in `types.tsv` with its row type,
       `standard` or `sorted` and whether the key is unique, and the components of the key in `keys.tsv`
       ([dump_format.md](dump_format.md)), for the two forms of the subset; other table types stay `other`. The
       ABAP compiler reads them and still refuses a table as not compiled yet
     - [x] the ABAP compiler: `TYPES … TABLE OF`, `DATA` of a table type, the table statements and functions, and
       the cells end to end
       - [x] table types, `DATA` of a table type, tables as components of structures, moves between compatible
         tables and `CLEAR` (2026-12-05): the IR holds the table types as rows of their own (`ZABAP2G_IR`), the
         emitter writes them as `abap.StandardTable` and `abap.SortedTable`; a table as another operand, a row type
         with table components and a key component of a type other than `i`, `string` or `c` are refused as not
         compiled yet
       - [x] `APPEND`, `INSERT … INTO TABLE` and `sy-subrc`, with the runner of `itab.tsv` end to end (2026-12-05):
         `APPEND row TO itab` of a standard table and `INSERT row INTO TABLE itab` of a sorted table, the row of the
         row type, `sy-subrc` as a source (`session.Sy.Subrc`, which `INSERT` sets). `test/cells/tables.ts` runs
         `structure.tsv` and `itab.tsv` with one runner, the tables filled as the generic path fills them: 113 of
         the 413 cells of `itab.tsv` and 30 of the 43 of `structure.tsv` pass end to end, none differs
       - [x] `READ TABLE`, `MODIFY`, `DELETE`, `LOOP AT` and `lines( )` (2026-12-05): `READ TABLE itab INTO wa` or
         `TRANSPORTING NO FIELDS` with `INDEX n` or `WITH TABLE KEY` and the full key of a sorted table, `MODIFY itab
         FROM wa INDEX n` of a standard table, `DELETE itab INDEX n`, `LOOP AT itab INTO wa [FROM n]` and `lines( )`
         in arithmetic expressions and conditions, each with `sy-subrc` as the generic path sets it. 366 of the 413
         cells of `itab.tsv` and 39 of the 43 of `structure.tsv` pass end to end, none differs
       - [x] `SPLIT … INTO TABLE` and `concat_lines_of( )` (2026-12-05): `SPLIT s AT sep INTO TABLE itab` and
         `target = concat_lines_of( table = itab sep = sep )`, with operands of type `string` and a standard table of
         `string`. 411 of the 413 cells of `itab.tsv` and 41 of the 43 of `structure.tsv` pass end to end, none
         differs; the four left need `&&` and `abap_false`, which come with step 4
4. [x] **The subset compiled**: the ABAP compiler compiles every feature of the subset, each with its cells end to
   end, until it compiles its own source. Each item goes through the runtime, the dump where the lowering needs more
   of it, and the ABAP compiler, as in step 3. In this order, the features most of the source uses first:
   - [x] the entry point written down (2026-12-05): the report `ZABAP2G_MAIN` instead of a static method called
     from outside, its files under fixed names, the four dataset statements with `WITH UNIX LINEFEED` so that nothing
     depends on the platform, and the one `TRY … CATCH … INTO` of the subset ([bootstrap_subset.md](bootstrap_subset.md),
     "The entry point")
   - [x] global classes with static methods (2026-12-05): a class pool as a unit of the program, `CLASS-METHODS`
     with `IMPORTING` and `CHANGING` by reference and `RETURNING VALUE( )`, calls `cls=>m( … )` and `m( … )` as a
     statement, as the source of `=` and in comparisons, recursion, and `TYPES` and `CONSTANTS` of a class used by
     others. Each method the root calls is a Go function taking its parameters as pointers
     ([bootstrap_subset.md](bootstrap_subset.md), "How a call runs"); `test/methods.test.ts` runs the calls end to
     end, with structures and tables as parameters, from a class root and from a report. The dump needed nothing new:
     the parameters are in `definitions.tsv` with their kind in `meta`, the signatures in the syntax tree. Methods
     without a static call stay refused: instance methods, `EXPORTING`, `OPTIONAL`, `DEFAULT`, `PREFERRED PARAMETER`,
     `VALUE( )` and `RAISING`, and calls in calculations, templates and actual parameters
   - [x] the exception class (2026-12-06): `RAISE EXCEPTION TYPE … [EXPORTING]` creates an instance of the class,
     runs its instance constructor with `me` and raises it; `super->constructor( )` is nothing while no superclass has
     an instance constructor, as `CX_ROOT` and `CX_NO_CHECK` of the built-in library have none. `CATCH … INTO` a
     reference to the class caught, and `ref->attr` and `me->attr` as sources and targets, an attribute read through
     the initial reference ending the program (`OBJECTS_OBJREF_NOT_ASSIGNED`). Each class is a Go struct of its
     instance attributes and those it inherits; the exception carries its object, and one the runtime raises gets a
     new instance when it is caught into a reference (`runtime/go/abap/object.go`). The dump writes `REF TO` a class
     as the kind `ref`, and `me` and `super` of each class as definitions of their own ([dump_format.md](dump_format.md)).
     `test/exceptions.test.ts` runs it end to end, from a class root and from a report. Refused for now: `CATCH …
     INTO` a reference to a class with subclasses, references as other operands or parameters, attributes of other
     than elementary types, `CLASS-DATA`, an instance constructor inherited from a superclass, and instance methods
     other than the constructor
   - [x] the rest of the elementary subset: `abap_bool` with `abap_true` and `abap_false`, `&&`, string templates,
     `to_upper( )`, `to_lower( )`, `find( )` and `replace( )`, each with its cells end to end, and the four cells of
     `structure.tsv` and `itab.tsv` that wait for `&&` and `abap_false` (they pass with `&&`)
     - [x] `abap_bool` (2026-12-06): every report and every class declares `abap_bool`, `abap_true` and
       `abap_false` itself, hiding those of the type pool ([bootstrap_subset.md](bootstrap_subset.md), "Types"); the
       compiler's classes and the cell programs do. A string literal that fits a `c` constant becomes a text field
       literal of the constant's length, filled up with blanks, and `VALUE name` and `VALUE class=>name` of a
       constant start a variable with its value (`test/abap_bool.test.ts`). 42 of the 43 cells of `structure.tsv`
       pass end to end; the one left and the two of `itab.tsv` wait for `&&`
     - [x] `&&` and string templates (2026-12-06): a template is a source of type string whose parts are joined at
       run time (`abap.MustJoin`), its literal parts decoded when the program is built, an embedded data object
       without format options and an operand of `&&` giving the text of `|{ x }|` (`abap.MustEmbed`). A template of
       literal parts only becomes a text literal, a template inside a template or a chain gives its parts in its
       place, and a c literal its text without trailing blanks. Templates and chains are sources wherever a data
       object is: moves, comparisons, `APPEND`, `out->write( )` and the operands of functions such as `strlen( )`.
       Every cell of `template.tsv`, `template_chain.tsv` and `template_literals.tsv` passes end to end
       (`test/templates.test.ts`), and with them the last cells of `structure.tsv` and `itab.tsv`: all 43 and all
       413 pass end to end. Refused for now: format options, calculations, subfields and calls in an
       embedded expression or as an operand of `&&`, and `&&=`
     - [x] `to_upper( )`, `to_lower( )`, `find( )` and `replace( )` (2026-12-06): `to_upper( val )`, `to_lower( val )`,
       `find( val sub [off] )` and `replace( val sub with [occ] )` of operands of type `string`, `off` and `occ` of
       type `i`, are sources of kind `string_function` wherever a data object is, written as one call of the runtime
       (`abap.ToUpper`, `abap.ToLower`, `abap.MustFind`, `abap.MustReplace`); subfields among their operands are
       computed ahead of the statement. `test/string_functions.test.ts` runs them end to end. 10 cells of
       `case_functions.tsv` pass end to end, and of the cells of `find_functions.tsv` and `replace_functions.tsv` with
       operands of type `string` and `i` only (`CELLS_MATCH`), 67 and 434, none differs. The lists of these two tables
       still record no passing cell and wait for a full run of each. Refused for now: other parameters (`case`, `occ`
       of `find( )`, `len`, `off` of `replace( )`, `regex`, `pcre`), operands of other types, and these functions in
       templates, arithmetic expressions and actual parameters
   - [x] the dataset statements (2026-12-06): [spec/datasets.md](spec/datasets.md) and its 59 cells in
     `datasets.tsv`, each with the files of the working directory before and after; the runtime keeps the open files
     of the session (`abap.OpenDataset`, `ReadDataset`, `TransferDataset`, `CloseDataset` in
     `runtime/go/abap/dataset.go`) and closes those left open when the program ends; the library has the exception
     classes of the file interface. The ABAP compiler compiles `OPEN DATASET … FOR INPUT` and `FOR OUTPUT IN TEXT MODE
     ENCODING UTF-8 WITH UNIX LINEFEED`, `READ DATASET … INTO` a string variable, `TRANSFER` of a string with and
     without `NO END OF LINE` and `CLOSE DATASET`, the name any operand of type string. Every cell passes on the
     generic path, and end to end all but the one that needs a literal holding U+FEFF; the cells run in a working
     folder of their own (`test/cells/`), and `test/datasets.test.ts` runs the statements as `ZABAP2G_MAIN` will.
     Refused for now: every other addition and form
   - [x] `ZABAP2G_MAIN` written and the compiler's own source compiled without a finding (2026-12-06): the report in
     `compiler/src` reads `compile.tsv` and the files of the dump line by line, joins the lines of a file once with
     `concat_lines_of( )` (joining them one at a time with `&&` copies the text again for each line, which took
     minutes for the compiler's own dump), and writes `main.go` or `refused.txt`. What the source still needed: `IS
     INITIAL` and `IS NOT INITIAL` of elementary data objects, a method's result included (`abap.IsInitial`; of a
     structure or a table refused), `READ TABLE … WITH TABLE KEY …` with the result after the key, and templates and
     chains of `&&` as `IMPORTING` actual parameters, passed as a copy as a literal is (the subset grew by these). The
     source was rewritten where it went beyond the subset: no `sy-tabix`, `LOOP … WHERE` or `DELETE … WHERE`, no
     component as a `CHANGING` actual parameter, no call as an actual parameter or in a template, no subfield in a
     template. `test/self_hosting.test.ts` runs the new features and the compiler compiled by itself
5. [x] **The fixed point** (done 2026-12-06): the compiler on the transpiler compiles its source to Go (stage 1),
   that binary compiles the source again (stage 2), and the binary of stage 2 compiles it a third time (stage 3);
   stages 2 and 3 write the same Go. CI checks it. From then on the compiler is built by itself, from its seed, and
   the transpiler is no longer used.
   - [x] stage 2 writes the same Go as stage 1 (2026-12-06), byte for byte, so stage 3 does too: the compiled
     compiler is level with the transpiled one on its own source. `test/self_hosting.test.ts` checks it (stage 1 on
     the transpiler, stage 2 on its binary, about 40 seconds); the binary compiles its own dump in about 9 seconds
   - [x] the compiler built by itself (2026-12-06): from its seed, the Go source it writes for itself, kept in
     `compiler/seed` and built by `npm run build` ([bootstrap_subset.md](bootstrap_subset.md), "The seed"), rather
     than a binary. `abap2go build` and the tests run the seed binary in the dump folder (`src/abap_compiler.ts`),
     `npm run seed` writes the seed again after a change of the compiler, and `test/self_hosting.test.ts` checks that
     the seed binary compiles the source into the seed. The transpiler, its host and `@abaplint/transpiler-cli` and
     `@abaplint/runtime` are removed; the test of the dump's reader runs the report `ZABAP2G_ROUNDTRIP`
     (`test/abap_roundtrip`), compiled by abap2go. The tests of the ABAP compiler and of the self-hosting take about
     30 seconds, those of the programs about 2.5 minutes

After the fixed point, milestone 1 goes on with step 6, in ABAP only.

**The run time of the tests waits for the fixed point too** (decided 2026-12-06). Since the exception class, the CI
jobs of the cells no longer end within their 30 minutes, and a full `npm test` takes about an hour. Until the compiler
is self-hosted, a change runs the tests of what it touches: its own `test/*.test.ts` and the cell tables that hold
statements it compiles (`CELLS_TABLES`). After the fixed point the compiler runs as a Go binary instead of on the
transpiler, and the run time of the tests is investigated then, starting from what the transpiled compiler costs per
program of cells.
- [x] investigated (2026-12-06): the compiled compiler took 100 to 275 seconds for a program of 2,000 cells, nearly
  all of it in `ZABAP2G_CST=>TOKEN_NODE`, which found the node of a token by a walk down from the root of its file
  through the children one by one, once for every variable a statement names: quadratic in the length of the program.
  The dump's reader now keeps the node of each token (`ZABAP2G_DUMP`, the column `node` of the tokens), and a program
  of cells takes about 5 seconds to compile; every cell table runs in about 4 minutes with six programs at a time,
  instead of about an hour. The ABAP compiler is still the largest part (about half of the time of the cells), then
  the frontend and `go build`

## Milestone 1: elementary fields, correct

Defined 2026-11-28, narrowed 2026-12-04 (the static path is out of scope, below). **Every operation on elementary
fields in a report's `START-OF-SELECTION` compiles, its results are those of the rule tables, and every cell of the
tables is run on the generic path and end to end as a compiled program.** The milestone is reached when every exit
criterion below holds. **Reached 2026-12-08**: every step is done and every exit criterion holds. Steps 6 to 11
waited for the self-hosted compiler (above) and are built in ABAP. What does not affect the milestone is out of scope, abaplint work included, whether it is invalid code that
is accepted or valid code that is rejected (2026-11-28). Valid code of the milestone that abaplint rejects is an issue
on the fork and a PR upstream (2026-12-08).

**The root.** A report (`PROG`), and of it only `START-OF-SELECTION`: its blocks and the statements before the
first one. Not part of the milestone: the other reporting events (`INITIALIZATION`, `END-OF-SELECTION`,
`LOAD-OF-PROGRAM`, …), selection screens, `FORM`, local classes, methods and function modules, and the class root
(`if_oo_adt_classrun` with `out->write( )`), which stays as it is. Output is `WRITE` of strings and string templates (see "Purpose").
With no parameters, field symbols or references, every operand has a static type.

**The data.** `DATA`, `CONSTANTS` and `TYPES` of the 16 elementary kinds (`c n d t x string xstring i int8 b s p f
decfloat16 decfloat34 utclong`), typed directly or through a data element or domain of the package, with `VALUE`;
inline declarations (`DATA(x) = …`); `sy-index`, `sy-fdpos` and `sy-subrc` as far as the statements below set them.

**The operations**, each with every cell of its rule table, the exceptions and the value a target is left with:
- moves: `=`, `MOVE`, `CLEAR`, `CONV`, `EXACT` (the conversion table, all 16 × 16 cells)
- arithmetic: expressions, `+= -= *= /=`, `ADD`/`SUBTRACT`/`MULTIPLY`/`DIVIDE`, the numeric built-in functions
  (`abs sign ceil floor trunc frac ipow sqrt exp log` and the others of the calculation type table), `b` and `s`
  with their ranges and overflow
- comparisons and predicates: `= <> < > <= >=`, `BETWEEN`, `IS INITIAL`, the string operators with `sy-fdpos`, the
  byte and bit operators, `boolc( )`, `xsdbool( )`, `abap_true` and `abap_false`, in `IF`, `CASE`, `WHILE`,
  `CHECK` and `ASSERT`
- subfields: offset and length on every type where they are valid, the whole-field forms (`u(*)`, `i+0`, `i(4)`)
  included
- string templates with their format options (the output formatting table) and `&&`
- built-in functions whose arguments and result are elementary, specified first as a table of their own (see the
  exit criteria): the text and byte functions (`substring` and its variants, `condense`, `to_upper`, `to_lower`,
  `to_mixed`, `from_mixed`, `translate`, `shift_left`, `shift_right`, `repeat`, `reverse`, `insert`, `segment`,
  `cmax`, `cmin`, `escape`, `distance`, and `find`, `count`, `contains` and its variants and `replace` without
  `regex` or `pcre`), the length functions (`strlen`, `xstrlen`, `numofchar`, `charlen`), the bit functions
  (`bit-set`, `boolx`) and the `utclong` functions (`utclong_add`, `utclong_diff`, `utclong_current`)
- the string and byte processing statements without `REGEX` or `PCRE`, in character and byte mode, with the
  `sy-subrc` and `sy-fdpos` they set: `CONCATENATE` (with `SEPARATED BY` and `RESPECTING BLANKS`), `SPLIT` into
  fields, `CONDENSE`, `TRANSLATE`, `SHIFT`, `OVERLAY`, `FIND` and `REPLACE` with a substring (`FIRST` and `ALL
  OCCURRENCES`, `SECTION`, `IGNORING CASE`, `MATCH COUNT`, `MATCH OFFSET`, `MATCH LENGTH`, `REPLACEMENT …`),
  `SET BIT` and `GET BIT`. They share the specification of the functions (see the exit criteria)
- `DESCRIBE FIELD` with `TYPE`, `LENGTH … IN CHARACTER MODE` or `IN BYTE MODE` and `DECIMALS`: with static types
  each result is a constant of the build
- special values ([spec/special_values.md](spec/special_values.md)): every cell

Not part of the milestone: `IN` (ranges tables are internal tables), regular expressions (the `regex` and `pcre`
forms of the functions, `matches( )`, `match( )`, `FIND` and `REPLACE` with `REGEX` or `PCRE`, `SUBMATCHES`), the
table forms of the string statements (`CONCATENATE LINES OF`, `SPLIT … INTO TABLE`, `FIND` and `REPLACE … IN
TABLE`, `RESULTS`), the obsolete forms (`SEARCH`, `REPLACE` without `OCCURRENCE`), functions of tables (`lines( )`,
`concat_lines_of( )`), `LET`, `COND`, `SWITCH` and `VALUE` (2026-12-08), `DESCRIBE FIELD` with `OUTPUT-LENGTH`, `EDIT MASK`, `HELP-ID` or `COMPONENTS`, RTTI,
structures, internal tables, field symbols, references and objects. Macros are not part of it either (2026-11-28): no
milestone program has a `DEFINE`, so the work on macros waits.

**The memory layout.** It is written down per kind: the Go representation, its size, the range of lengths and
values, the initial value, and the invariants every operation keeps (a `c` field always holds its full length, a
`p` value fits its digits and decimals, a `b` stays in 0 to 255, …). The tests check the invariants after every
cell. `DESCRIBE FIELD … LENGTH … IN BYTE MODE` is where a program sees the size of a field, so the layout per kind
has its test cases there. The byte layout stays as decided ([aot_for_abap.md](aot_for_abap.md), "Storage"): `CASTING` and every
other operation that shows bytes of a field are refused at build time, and lifting that refusal is not part of
the milestone.

**Out of scope since 2026-12-04: the static path** ([aot_for_abap.md](aot_for_abap.md), "Static operands"): the
conversion cells as Go functions called directly, the calculation and comparison types fixed at build time, native
`i`, `int8` and `f` arithmetic, and the benchmarks against hand-written Go. Compiled code calls the generic path
(`abap.Convert`, `abap.Calculate`, `abap.Compare`), so that the compiler written in ABAP is started as soon as
possible; the static path waits for it. The design stays as decided.

**p arithmetic optimisation** (proposed 2026-12-07, not scheduled, [p_arithmetic.md](p_arithmetic.md)): interim
results of a `p` calculation as 128-bit decimals without allocation, today's `big.Int` arithmetic kept for 63 digits,
and, with the static path, no rounding where the types prove a result exact. Same results, every cell unchanged.

Exit criteria:
- [x] every cell of every rule table in `runtime/go/abap/testdata` (other than `IN`) is run against
  the generic path, and end to end as a compiled program with static operands; the two agree, also in the exception
  and in the value the target is left with, except where the specifications say they differ by design: what is a
  syntax error with static types (a pair without a comparison type, `COMPARE_NOT_SUPPORTED` on the generic path; a
  conversion that is not supported; an operand type a string, byte or bit operator does not take) and an `f` NaN
  compared with an `f` ([spec/special_values.md](spec/special_values.md)). Those cells have their own expected result
  with static operands. Not run on either path (2026-12-08): cells no valid program can reach, an operand text
  with U+0000, U+FEFF or half a pair of surrogates (439 of `escape_functions.tsv`) and a `p` holding bytes that are
  no packed number or a negative zero (388 of `exact_extra.tsv` and `exact_target.tsv`). Not run end to end: syntax
  errors with static types, also those abaplint does not report (invalid ABAP is undefined); an operand text with
  U+0000, U+FEFF or half a pair of surrogates in the other tables (9 of `template_xsd_alpha.tsv` and `datasets.tsv`),
  and an operand that is a field symbol of a generic type (145 of `calculation.tsv`, 20 of
  `special_calculation.tsv`), outside milestone 1 (field symbols). Both pass on the generic path. Done 2026-12-08:
  every table passes end to end, no cell differs and none is refused as not compiled
- [x] the memory layout written down per kind, its invariants checked by the tests (2026-11-28,
  [spec/storage.md](spec/storage.md), `runtime/go/abap/invariants.go`, see "The compiler")
- [x] the built-in functions and the string and byte processing statements of the milestone specified as a rule
  table (`spec/functions.md` and its test cases): per function or statement form and operand kind the result type
  and value, the exceptions, `sy-subrc` and `sy-fdpos`, the trailing blanks of `c` operands, a target too short for
  the result, and the boundaries (offsets and lengths at and beyond the end, empty operands, characters outside the
  Basic Multilingual Plane); a statement and the function that does the same give the same result where the keyword
  documentation says they do; each cell run on both paths as above (specified in step 4, compiled in step 9, every
  cell end to end since 2026-12-08)
- [x] `DESCRIBE FIELD` specified per kind (`spec/describe.md` and its test cases): the type code, the length in
  both modes and the decimals, for every kind and length, also for fields typed through a data element
  (2026-12-03: specified and run on the generic path for every kind and length; 2026-12-07: compiled, every dictionary
  type through a data element in `test/ddic.test.ts`)
- [x] the checks of layer 2 that exist keep passing (no new ones since 2026-11-29: invalid code is undefined); the
  scope pass refuses a program without the Unicode
  flag or without fixed-point arithmetic; `COMPUTE` is typed by abaplint (PR abaplint#4844, in 2.120.125)
  (2026-12-08: `npm run test:check`, 536 tests)
- [x] the lowering and the emitter read only the dump ([dump_format.md](dump_format.md)), never abaplint's objects
  (2026-11-29)
- [x] the lowering reports every "not compiled yet" finding of a program, and none is left for an operation of the
  milestone (inventory of what is left under step 11, 2026-12-08; every item of it done the same day)
- [x] the transpiler fixtures within the milestone run end to end, the five literal moves into elementary fields as
  written (they do since 2026-12-06; the sixth, a text key of an `n` component, needs internal tables and is
  outside the milestone since 2026-12-06). Done 2026-12-08: 149 of 163, the other 14 need structures, internal
  tables or field symbols
- [x] the data-dependent items on elementary fields are settled (see "Data-dependent differences"): `**`, `exp`,
  `log` on `f`, case mapping, `DO n TIMES` and subfield bounds beyond the range of `i` (2026-12-04)
- [x] CI runs `npm test`

### Steps

In this order. Each step leaves `npm test` passing and records its status under "The compiler". **Every rule of
the milestone is specified, with its cells, and run on the generic path before the compiler is widened** (revised
2026-11-28). Since 2026-12-04 the compiler emits calls of the generic path only; the static path is out of scope
(above). Steps 6 to 11 wait for the self-hosted compiler and are built in ABAP only; the TypeScript compiler is
gone.

**First (set 2026-11-29), before step 4 goes on: the frontend dump** ([dump_format.md](dump_format.md),
[aot_for_abap.md](aot_for_abap.md), "The frontend and the dump"). `src/dump/write.ts` writes the dump after the frontend
(`src/load.ts`), `src/dump/model.ts` reads it, and the lowering and the emitter move from abaplint's objects to the
dump, so that only the frontend and the writer import `@abaplint/core`;
`abap2go build` writes the dump into its output folder and compiles from the files, so every test goes through
the format. Done when `npm test` passes that way. It comes first because every line of lowering written against
abaplint's objects would be rewritten twice. **Done 2026-11-29**: `npm test` passes with every build going
through the dump, and the lowering imports nothing from abaplint.

1. [x] **Layer 2 and the scope pass** (priority set 2026-11-27; details under "Next"): the `VALUE` literal
   that does not convert (arcanist123/abaplint#60, done 2026-11-28), the Unicode flag and fixed-point arithmetic in the
   scope pass (done 2026-11-28), the non-Unicode-only forms (those of the statements done 2026-11-28; those of the
   operators and functions come with steps 8 and 9), and the ports of the PRs that only add checks, of those the
   milestone needs only: for the statements compiled today abaplint#4739, #4741, #4761 and fork #1 to #3 (the fork's
   #4 to #6 are not ported since 2026-11-29, abaplint#4635 waits for classes and is closed since 2026-11-29). Done 2026-11-28: the pin is on
   2.120.125, which has #4739 and the `COMPUTE` fix (PR abaplint#4844), and #4741, #4761 and fork #1 to #3 are ported
   (`src/check/comparison.ts`,
   `src/check/case.ts`) and out of the patch (`patches/abaplint-skipped.txt`, which keeps the fork's #4 to #6 out
   as well). Since 2026-11-29 the pin is on 2.120.126, which has #4741, so the comparison types and the calculations
   against non-numeric operands are abaplint's findings again and their layer 2 check is gone. `COMPUTE` can be compiled now. Done 2026-11-28: the lowering collects every "not compiled yet" finding
   instead of stopping at the first, so what a program still lacks shows in one run. Done 2026-11-28: CI runs `npm test`
2. [x] **The value model and the test harness** (done 2026-11-28)
   - `spec/storage.md`: the layout per kind (Go representation, size, ranges of lengths and values, initial value,
     invariants), the special values included (a decfloat that holds infinities and NaN, the sign of a NaN), and a
     check of the invariants in the runtime that every test runner calls after each cell. Done 2026-11-28:
     [spec/storage.md](spec/storage.md) and `abap.CheckValue`, called by the Go runners and by the programs of the
     end-to-end runner
   - every rule table run against the generic path. Runners are added for the tables no test reads yet
     (`calculation_contexts`, `comparison_expr`, `comparison_predicate*`, `case_upper`, `special_*`); cells of
     operations the runtime lacks run as todos, as the transpiler fixtures do, so progress shows. Done 2026-11-28
     (`runtime/go/abap/table_test.go`, under "The compiler")
   - an end-to-end runner that turns the cells of a table into compiled programs, many cells per program to keep
     builds short, as `test/result_field.test.ts` does for the result fields; the same todo rule. Done 2026-11-28
     (`test/cells/`, under "The compiler")
3. [x] **Special values on the generic path** (done 2026-11-28): decided first how an executable ends where
   ABAP is expected to raise an internal runtime error (`MOD` of two decimal infinities) or not to finish (`ipow( )`
   with base 1 and an infinite `f` exponent); then the runtime holds them as `spec/storage.md` says, every cell of
   `special_conversion.tsv`, `special_calculation.tsv`, `special_comparison.tsv` and
   `special_comparison_expr.tsv` of an operation that exists passes, on the generic path those the runtime has, end
   to end those the compiler compiles, and `SPECIAL_VALUE_NOT_SUPPORTED` goes. The other cells pass on the
   generic path in step 4, and end to end with the step that compiles their operation: `CONV` and `EXACT` in step 6,
   the cells of `special_template.tsv` with string templates in step 7, the other numeric functions and `IS INITIAL`
   in step 8. Done 2026-11-28 (under "The compiler")
4. [x] **Every rule of the milestone specified and run on the generic path** (decided 2026-11-28; done 2026-12-04). Each item is a
   specification with its cells first, then the runtime, until its cells pass on the generic path. The step is done
   when no cell of `runtime/go/abap/testdata` is pending or unsupported on the generic path; the cells that say
   nothing about it (`IN`, a syntax error with static types, a static `f` pair with a NaN) stay as they are.
   **Done 2026-12-04**: no cell is pending or unsupported on the generic path. The last 388 unsupported cells, a `p`
   holding bytes that are no packed number or a negative zero, are out of scope: only casting or overlaying bytes
   writes such a `p`, and that is outside the milestone ([spec/storage.md](spec/storage.md), "p"); they are not run
   - string templates and their format options: `spec/templates.md`, the template rules per kind and every format
     option, with cells; then the cells of `special_template.tsv` and the template cells of
     `calculation_contexts.tsv` pass. The options that read customizing (`CURRENCY`, `COUNTRY`, `ENVIRONMENT`,
     `TIMEZONE`) are specified in full, and what they read is a static input of the session, taken from the user
     setup file as the user settings are (decided 2026-11-28). Specified so far (2026-11-28): the text of an embedded
     expression without format options, 1,991 cells (`template.tsv`), and `WIDTH`, `ALIGN`, `PAD`, `CASE`, `SIGN`
     and `ZERO`, 3,819 cells (`template_options.tsv`); a `WIDTH` that gives no result in ABAP ends the program with
     `RUNT_INTERNAL_ERROR` (decided 2026-11-28). Done 2026-11-29: `DECIMALS`, `STYLE` and `EXPONENT`, 20,648 cells
     (`template_numbers.tsv`) and 368 on calculated expressions in `calculation_contexts.tsv`; `XSD` and `ALPHA`,
     5,979 cells (`template_xsd_alpha.tsv`) and 10 in `calculation_contexts.tsv`, `&&`, 545 cells
     (`template_chain.tsv`), the literal parts, 112 cells (`template_literals.tsv`), and the runtime for everything
     specified so far (under "The compiler"). Done 2026-11-29: the options that read the session `CURRENCY`, `NUMBER`,
     `DATE`, `TIME`, `TIMESTAMP` and `COUNTRY`, 14,998 cells (`template_session.tsv`), with the 12-hour time formats and
     the runtime. Done 2026-11-30: the length of an `ALPHA`
     result assigned to a field of fixed length, 782 cells (`template_alpha_target.tsv`), and `TIMEZONE` with the shape
     of a time zone entry of the user setup file, 7,171 cells (`template_timezone.tsv`). With these, string templates
     are specified and run on the generic path.
     Valid code with `EXPONENT` that abaplint rejected (arcanist123/abaplint#43) is fixed by PR abaplint#4857 (merged
     2026-11-29), in the patch since 2026-11-29.
     **Priority (set 2026-11-28): abaplint's handling of the format options**, before the next round is specified. The
     options that did not parse (arcanist123/abaplint#37, 797 cells) are valid code: fixed in abaplint, PR
     abaplint#4853 (merged 2026-11-29), in the patch since 2026-11-29 ([abaplint_roadmap.md](abaplint_roadmap.md), "Now").
     Invalid code that abaplint accepts (arcanist123/abaplint#38 to arcanist123/abaplint#42) is neither fixed there nor
     checked in layer 2 (2026-11-29, "Valid input is assumed" in [aot_for_abap.md](aot_for_abap.md)): its result is
     undefined
   - the numeric built-in functions: the rest of the calculation type table (`sign ceil floor trunc frac exp log
     log10 nmax nmin round rescale` and the trigonometric and hyperbolic functions), with `**`, `exp` and `log` on
     `f` settled first (see "Data-dependent differences"; done 2026-11-30, with `exp( )` and `log( )` in `f` in the
     runtime, in `decfloat34` too, not compiled yet); then their cells of `special_calculation.tsv` pass. Done
     2026-11-30: `sign`, `ceil`, `floor`, `trunc` and `frac`
     ([spec/calculation.md](spec/calculation.md), "Functions"), as operands of expressions and of comparisons, with
     the rule that rounds a text operand of a `p` calculation to 31 digits; 4,581 cells in `calculation.tsv`,
     `calculation_contexts.tsv` and `comparison_expr.tsv`. Done 2026-11-30: `nmax`, `nmin`, `round` and `rescale`
     ([spec/calculation.md](spec/calculation.md), "Functions"), 17,849 cells in `calculation.tsv`,
     `calculation_contexts.tsv`, `comparison_expr.tsv`, `special_calculation.tsv` and `special_comparison_expr.tsv`;
     the 44 with an `f` set from the text `-0.0` pass since 2026-12-03. Not compiled yet; end to end,
     the cells with a `dec`, `prec` or `mode` of another type than `i` are pending, as abaplint rejects them
     (arcanist123/abaplint#88). Done 2026-11-30: `log10` in `f` and `decfloat34`, and the trigonometric and
     hyperbolic functions in `f` ([spec/calculation.md](spec/calculation.md), "Calculation type f" and "Functions"),
     the trigonometric ones correctly rounded (decision in [aot_for_abap.md](aot_for_abap.md), "Data-dependent
     differences"), `CX_SY_UNSUPPORTED_FUNCTION` for those without `decfloat34` in a calculation that a generic
     operand makes `decfloat34`; 8,151 cells in `calculation.tsv` and 96 in `special_calculation.tsv`, 6 of them with
     an `f` set from the text `-0.0` pending on that conversion. Not compiled yet. With these, the numeric functions
     of the milestone are specified and run on the generic path
   - subfields: `spec/substring.md` with a table of cells, offset and length on every kind, the whole-field forms
     (`u(*)`, `i+0`, `i(4)`), static and variable bounds, and bounds beyond the range of `i`. Done 2026-12-01:
     [spec/substring.md](spec/substring.md), 1,525 cells (`substring.tsv`, `substring_target.tsv`), every one passing
     on the generic path; end to end 1,503 pass, 18 inline declarations are not compiled yet and 4 whole-field forms of
     a `utclong` were refused by abaplint until 2.120.128 (arcanist123/abaplint#93). The whole-field forms with literals are compiled as
     the field, and `*` as a length; before, `d+0`, `d(8)` and `t+0(6)` compiled to a subfield of type `n`
   - the text, byte, length, bit and `utclong` functions and the string and byte processing statements:
     `spec/functions.md` and its cells. Split by subject (2026-12-01), so that a statement is specified together with
     the function that does the same; the statements in character and byte mode, with the `sy-subrc` and `sy-fdpos`
     they set. In this order, the case mapping first:
     - case mapping over the non-ASCII characters: `to_upper`, `to_lower`, `to_mixed`, `from_mixed` and `TRANSLATE …
       TO UPPER CASE` and `TO LOWER CASE`. Done 2026-12-01: [spec/functions.md](spec/functions.md), "Case mapping",
       4,820 cells (`case_lower.tsv`, `case_functions.tsv`, `case_translate.tsv`) besides the 1,195 of `case_upper.tsv`,
       every one passing on the generic path. Not compiled yet; end to end 808 of them were pending on a `case` that
       abaplint refused until 2.120.137 (arcanist123/abaplint#95)
     - lengths and character order: `strlen`, `xstrlen`, `numofchar`, `charlen`, `cmax`, `cmin`, `distance`. Done
       2026-12-01: [spec/functions.md](spec/functions.md), "Lengths and character order", 3,092 cells
       (`length_functions.tsv`, `extremum_functions.tsv`, `distance.tsv`), every one passing on the generic path. Of
       these functions only `strlen` is compiled; end to end the cells abaplint refused until 2.120.128 were pending
       (arcanist123/abaplint#96)
     - parts and rearrangements: `substring` and its variants, `repeat`, `reverse`, `insert`. Done 2026-12-03:
       [spec/functions.md](spec/functions.md), "Parts and rearrangements", 7,427 cells (`parts_functions.tsv`,
       `substring_search.tsv`), every one passing on the generic path. Not compiled yet; end to end every cell is
       unsupported. The `pcre` and `regex` forms stay out of the milestone
     - moving and exchanging characters: `condense`, `shift_left`, `shift_right`, `translate` and the statements
       `CONDENSE`, `SHIFT`, `TRANSLATE … USING` and `OVERLAY`. Done 2026-12-03: [spec/functions.md](spec/functions.md),
       "Moving and exchanging characters", 6,166 cells (`condense_functions.tsv`, `shift_functions.tsv`,
       `translate_functions.tsv`, `condense_statement.tsv`, `shift_statement.tsv`, `translate_statement.tsv`,
       `overlay_statement.tsv`), every one passing on the generic path. Not compiled yet; end to end every cell is
       unsupported. `places`, `circular` and the `num` of `SHIFT` follow the conversion table for `f` and decimal
       floating point values (decision in [aot_for_abap.md](aot_for_abap.md), "Documentation enforced behaviour")
     - joining and splitting: `CONCATENATE` (with `SEPARATED BY` and `RESPECTING BLANKS`), `SPLIT` into fields and
       `segment`. Done 2026-12-03: [spec/functions.md](spec/functions.md), "Joining and splitting", 10,144 cells
       (`concatenate_statement.tsv`, `split_statement.tsv`, `segment_function.tsv`), every one passing on the generic path.
       Not compiled yet; end to end every cell is unsupported. The forms with an internal table (`LINES OF`, `INTO TABLE`,
       `concat_lines_of( )`) wait for the internal tables, `INTO DATA(r)` for the declarations of step 6
     - search and replace without `regex` or `pcre`: `find`, `count`, `contains` and its variants, `replace` and the
       statements `FIND` and `REPLACE`. Done 2026-12-03: [spec/functions.md](spec/functions.md), "Search and replace",
       29,032 cells (`find_functions.tsv`, `count_functions.tsv`, `contains_functions.tsv`, `replace_functions.tsv`,
       `find_statement.tsv`, `replace_statement.tsv`), every one passing on the generic path. Not compiled yet; end to end
       every cell is unsupported. `off`, `len`, `occ` and the `SECTION` of the statements follow the conversion table for
       `f` and decimal floating point values (decision in [aot_for_abap.md](aot_for_abap.md), "Documentation enforced
       behaviour")
     - `escape`. Done 2026-12-03: [spec/functions.md](spec/functions.md), "Escaping", the 38 formats (the constants of
       `CL_ABAP_FORMAT` and four more values), 65,436 cells (`escape_units.tsv`, `escape_functions.tsv`), every one
       passing on the generic path.
       Not compiled yet; end to end every cell of `escape_functions.tsv` is unsupported. `CX_SY_CONVERSION_CODEPAGE_EX`
       joins the built-in library
     - bits: `bit-set`, `boolx`, `SET BIT`, `GET BIT`. Done 2026-12-03: [spec/functions.md](spec/functions.md), "Bits", 898
       cells (`bit_functions.tsv`, `bit_statement.tsv`), every one passing on the generic path. Not compiled yet; end to end
       every cell is unsupported. The position and value follow the conversion table for `f` and decimal floating point
       values (decision in [aot_for_abap.md](aot_for_abap.md), "Documentation enforced behaviour")
     - time stamps: `utclong_add`, `utclong_diff`, `utclong_current`. Done 2026-12-03: [spec/functions.md](spec/functions.md),
       "Time stamps", 1,823 cells (`utclong_add_functions.tsv`, `utclong_diff_functions.tsv`, `utclong_diff_targets.tsv`),
       every one passing on the generic path; `utclong_current( )` has no cells, its test is in the runtime. Not compiled
       yet; end to end every cell is unsupported (until 2.120.137 abaplint refused five with a `minutes` that is
       not an `int8`, arcanist123/abaplint#97). `days`, `hours`, `minutes` and `seconds` follow the conversion table for
       `f` and decimal floating point values (decision in [aot_for_abap.md](aot_for_abap.md), "Documentation enforced
       behaviour")
   - `DESCRIBE FIELD`: `spec/describe.md` and its cells. Done 2026-12-03: [spec/describe.md](spec/describe.md), `TYPE`, `LENGTH … IN
     BYTE MODE` and `IN CHARACTER MODE` and `DECIMALS` of every kind and length, subfields, literals and the targets, 1,325 cells
     (`describe_field.tsv`, `describe_targets.tsv`), every one passing on the generic path. Not compiled yet; end to end 110
     cells pass, all of them syntax errors, and every other cell is unsupported (until 2.120.128 abaplint refused two
     with the whole field of a `utclong`, arcanist123/abaplint#93). The cells of fields typed through a data element come
     with the statement (step 10)
   - what was specified and not run yet: `boolc( )`, `xsdbool( )`, `utclong_current( )`, `EXACT` of a data object,
     and the 72 pending cells (7 conversions, 65 `VALUE` start values). Done 2026-12-03: all of them run on the
     generic path and in the end-to-end runner of `value_literal.tsv`, and no cell of `testdata/pending/` is left.
     `EXACT` of a data object is `abap.ConvertExact` (`exact.go`): the special values of the cells of
     `special_calculation.tsv` (252 cells) and a numeric value that the move rounds, `CX_SY_CONVERSION_ROUNDING`;
     the other checks of the lossless assignment are the next item. `boolc( )`, `xsdbool( )` and `utclong_current( )` are operands of the generic path's test runner only,
     they are not compiled yet. The start values of `VALUE` are `abap.MustStart` (`start.go`). The last second of
     9999-12-31 is the largest time stamp, a text `-0.0` and `-1E-400` give the negative zero in `f`, and an `f`
     operand keeps the sign of a zero when a calculation in `decfloat34` takes it over (`nmax( )`, `nmin( )`).
     `IS INITIAL` and the string, byte and bit operators with `sy-fdpos` run on the generic path since 2026-11-29
   - the lossless assignment, `EXACT` of a data object: `spec/exact.md` and its cells. Done 2026-12-03:
     [spec/exact.md](spec/exact.md), the refused pairs (kinds and lengths), the valid values of each source kind, the
     suitable values of each target kind and the order of the checks, 22,770 cells (`exact_conversion.tsv`, the cells
     of `conversion.tsv` under `EXACT`; `exact_extra.tsv`, `exact_target.tsv`, `exact_syntax.tsv`), every one passing
     on the generic path but the 388 of a `p` holding bytes that are no packed number or a negative zero, out of scope
     since 2026-12-04 (below), and the 756 of `exact_syntax.tsv`, which are static only. Not compiled yet; end to end
     every cell is unsupported. Minutes and seconds of `t` are valid from 00, and a `p` into `int8` is not checked for
     rounding. A time stamp text may have more than seven digits of fraction when the further ones are zeros, in the
     move too (4 new cells of `conversion.tsv`)
   - the open points of the specifications: `ipow( )` with a special exponent for the other bases; and, written down
     as a refusal at build time with its cells, a numeric function as the right operand of a string, byte or bit
     operator. Done 2026-12-04: `ipow( )` with a special exponent for the bases 2, -2, 0, 1 and -1 of every numeric
     kind ([spec/special_values.md](spec/special_values.md), "A special exponent of `ipow( )`"): the exponent is
     converted to `i` before the base is looked at, so every base raises the exception of that conversion and keeps
     the result field; 237 new cells of `special_calculation.tsv`, every one passing on the generic path. Done
     2026-12-04: `DO n TIMES` with a data object of every kind, special values and values beyond the
     range of `i` included ([spec/special_values.md](spec/special_values.md), "Other statements"): a value that does
     not convert to `i` ends the program with the runtime error of the conversion, as the places of `SHIFT` do, and
     an `n` of 2147483647 makes 2147483647 passes; 76 new cells of `comparison_expr.tsv`, every one passing on the
     generic path and end to end, and the 9 `DO` cells of `special_comparison_expr.tsv` end the program instead of
     raising an exception. An arithmetic expression of a special value as `n` has 20 new cells there, every one
     passing on the generic path; end to end the 4 with `trunc( )` wait for it to be compiled. Done 2026-12-04: a
     numeric built-in function as the right operand of a string, byte or bit operator, `c CS strlen( s )`, is refused
     at build time as out of scope ([spec/comparison.md](spec/comparison.md), "A numeric function as the right
     operand"; the scope pass, `src/scope/numeric_operand.ts`), and the forms that are syntax errors are written down
     beside it; 40 new cells of `comparison_predicate_expr.tsv` with the new expected result `SCOPE` or `SYNTAX`,
     static only. End to end 38 pass; the 2 in parentheses wait for abaplint, which rejects them
     (arcanist123/abaplint#82). A `CP` pattern
     ending in a `#` that escapes nothing matches nothing since 2026-11-29 ([spec/comparison.md](spec/comparison.md),
     "Patterns"). A sum with an inexact interim result into a `string` is specified since 2026-12-03
     ([spec/calculation.md](spec/calculation.md), "The scale of an interim result"; 23 new cells of
     `calculation.tsv`)
5. ~~**The static path for what compiles today**~~: out of scope since 2026-12-04 (see "The static path" above)

Built in ABAP, after the fixed point of the self-hosted compiler:

6. [x] **Declarations and moves** (done 2026-12-06): `CONSTANTS`, `TYPES`, every data element and domain of the
   package, inline declarations, `MOVE`, `CLEAR`, `CONV`, `EXACT`, `abap_true` and `abap_false`, `sy-subrc`; the five
   transpiler fixtures that move a literal into an elementary field, run as written (the sixth moves a text key into
   an `n` component of an internal table, outside the milestone since 2026-12-06). Before them, in abaplint, the types the compiler would take over wrongly: an operand after a
   constructor expression (`CONV i( 1 ) + p` typed `i`, arcanist123/abaplint#17), a constant as offset or length
   (arcanist123/abaplint#18) and an inline declaration from a calculation with a text operand (`DATA(x) = i * '2'.`
   typed `i`, arcanist123/abaplint#22). #18 (PR abaplint#4850; the rest is arcanist123/abaplint#24 to #27) and #22
   (PR abaplint#4851) are fixed and in the patch (2026-11-28), and so is #17 except after `EXACT` (PR abaplint#4854,
   2026-11-29). Since 2026-11-29 the rest is fixed too: an inline declaration from a signed or parenthesised
   calculation (arcanist123/abaplint#36, PR abaplint#4863, in 2.120.126) and the operand after `EXACT` (PR
   abaplint#4896, in the patch)
   - [x] `CONV` and `EXACT` (2026-12-06): `CONV type( x )` and `EXACT type( x )` of an elementary type, `#` included,
     wherever a data object or an operand of an arithmetic expression stands: a source of kind `conversion`, computed
     ahead of its statement into a Go variable of its type, by `abap.MustConvert` and `abap.MustConvertExact` for a
     data object `x` and by `abap.MustCalculate` and `abap.MustCalculateExact` for an arithmetic expression, with the
     type as its result. The dump gives the type at the token of the type ([dump_format.md](dump_format.md)).
     `CONV f( )` is a statically typed `f` for the order of a NaN. `test/constructors.test.ts` runs them in each
     position. End to end, 5,866 cells of `exact_conversion.tsv`, 3,154 of `exact_extra.tsv`, 6,686 of
     `exact_target.tsv` and 539 of `exact_syntax.tsv` pass, and none differs; the cells of a pair that `EXACT` refuses
     with static types are invalid ABAP and not run ([spec/exact.md](spec/exact.md)). Since 2026-12-08 a `p` source
     given as bytes with the sign C or D is declared with its value: `exact_extra.tsv` passes 3,244 and
     `exact_target.tsv` 6,726, and neither has an unsupported cell; the 28 with another sign code hold the value of
     a cell with C and are not run end to end. `special_calculation.tsv` went
     from 2,814 to 3,084 passing cells, `calculation_contexts.tsv` from 449 to 524 and `comparison_expr.tsv` from 417
     to 472. Refused for now: a structured or table type, `LET`, and `CONV` and `EXACT` in templates and as actual
     parameters
   - [x] inline declarations (2026-12-06): `DATA(x) = source.` declares `x` for the whole procedure, as `DATA` does,
     with the type the dump gives its definition, and moves the source into it; whatever a move compiles as its source
     compiles here too. `test/inline.test.ts` runs each kind of source. `calculation.tsv` went from 6,834 to 6,902
     passing cells, `calculation_contexts.tsv` from 524 to 589, `special_calculation.tsv` from 3,084 to 3,129 and
     `substring.tsv` from 922 to 942; most of the other `DATA` cells of `calculation.tsv` have a numeric function as
     their source (step 8). 10 cells differed by the type abaplint gave the declaration: a calculation with `b`, `s`,
     `x` or `xstring` operands was typed with the operand's type instead of `i`, `decfloat16 ** i` was typed `f`
     instead of `decfloat16` (arcanist123/abaplint#99, PR abaplint#4967), and `d+0(8)` and `t+0(6)` were typed `n`
     instead of `d` and `t` (arcanist123/abaplint#100, PR abaplint#4968); with both PRs in the patch every one passes,
     `calculation.tsv` with 6,910. The patch now carries PR abaplint#4903 too, so the 4 whole-field forms of a
     `utclong` in `substring.tsv` and 2 in `substring_target.tsv` pass (arcanist123/abaplint#93). Refused for now: `FINAL( )`, a declaration in any other statement
     than a move (`INTO DATA( )`, `CATCH … INTO DATA( )`, …), and `WRITE` of an inline variable, which may have the
     type of a data element
   - [x] `MOVE` (2026-12-06): per the keyword documentation `MOVE source TO target` works as `target = source` and
     `MOVE EXACT source TO target` as `target = EXACT #( source )`, so the first is lowered as that move and the
     second as a source of kind `conversion` with the type of the target, the target left as it was when `EXACT`
     raises. `test/move.test.ts` runs both forms. No cell table holds `MOVE`. Refused for now: `?TO`, `PERCENTAGE`,
     and `MOVE EXACT` into a structure or a table or of a function or a method call
   - [x] `CONSTANTS` and `TYPES` of the elementary types (2026-12-06): a constant whose literal has its own type and
     length (or a string literal that fits a `c` constant) is that literal where it is used, as before; any other
     constant, of every elementary kind, with `VALUE` of a literal, of another constant or `IS INITIAL`, typed
     directly, through `TYPES` or with `LIKE`, is a variable of its procedure that starts with its value, as `DATA`
     with `VALUE` does, and is never written to. Per the keyword documentation of `DATA`, a constant after `VALUE`
     works as the literal after `VALUE` of its own declaration, not as its value. The built-in constants `space`,
     `abap_true`, `abap_false`, `abap_undefined`, `abap_on` and `abap_off` are text field literals of length 1.
     `WRITE` takes a variable declared with a `TYPES` type of the program that is `string`, as it takes one declared
     `TYPE string`. `TYPES` of the elementary types needed nothing more: the dump gives each data object its type.
     `test/constants.test.ts` runs them; 24 waiting transpiler fixtures run end to end now, five of them literal moves
     as written. Refused for now: `CONSTANTS BEGIN OF`, as `DATA BEGIN OF` is, and an attribute constant of a class
     that is not a literal of its own type (it needs a variable of the package)
   - [x] data elements and domains of the package (2026-12-06): per the keyword documentation a data object typed
     through a data element has the built-in ABAP type its dictionary type is mapped to, whether the data element
     names the dictionary type or a domain does, so the dump gives it that type and nothing more is compiled for it.
     With PR abaplint#4970 and PR abaplint#4978 in the patch, every dictionary type of the documentation's table maps
     to its ABAP type (before them `FLTP`, the decimal floating point types and `ACCP` did not, see
     arcanist123/abaplint#101). `test/ddic.test.ts` runs `TYPES`, `CONSTANTS` and `DATA` with `VALUE`, `LIKE`,
     `CONV`, `EXACT`, `MOVE`, an inline declaration and `CLEAR` with a data element of each of the 33 types, through
     its domain and with the ABAP type spelled out, and the three give the same text. Refused: the obsolete
     `DF16_SCL`, `DF34_SCL`, `PREC` and `VARC`. A conversion exit of a domain is never called implicitly
     ([aot_for_abap.md](aot_for_abap.md), "Conversion exits"); `XSD` on the domains with a form of their own is
     refused as out of scope since step 7
7. [x] **String templates, then `WRITE` of strings only**: templates and `&&` compiled, then
   `WRITE` of other operands refused and its tests rewritten to `WRITE |{ x }|` (details under "Next")
   - [x] the format options of an embedded data object (2026-12-06): every option, `WIDTH`, `ALIGN`, `PAD`, `CASE`,
     `SIGN`, `ZERO`, `DECIMALS`, `STYLE`, `EXPONENT`, `XSD`, `ALPHA`, `CURRENCY`, `NUMBER`, `DATE`, `TIME`,
     `TIMESTAMP`, `COUNTRY` and `TIMEZONE`, the ones that replace the `WRITE` formats among them, as one source of kind
     `embedded` (`ZABAP2G_IR`) written as `abap.MustEmbedWith`: a keyword as the number it stands for, a value a
     literal, a constant, a variable or a component, a dynamic value a data object or a negative integer in
     parentheses, in the order in which they are written. A template of one data object assigned to a `c`, `n`, `d` or
     `t` field passes the field's length for `ALPHA` (`abap.OptionTargetLength`). `XSD` on a data element of a domain
     with an XML form of its own is out of scope (`xsd_domain`, [spec/templates.md](spec/templates.md), "Dictionary
     types"). The end-to-end runner starts a program as a user of `template_setup.json`, so `template_session.tsv` and
     `template_timezone.tsv` run end to end too. A cell that is a syntax error with the static type is not run there
     (invalid ABAP, undefined). End to end, none differs: `template_options.tsv` 3,533 of 3,819 cells pass,
     `template_numbers.tsv` 19,716 of 20,648, `template_xsd_alpha.tsv` 4,908 of 5,979, `template_alpha_target.tsv`
     686 of 782, `template_session.tsv` 9,932 of 14,998, `template_timezone.tsv` 7,142 of 7,171 and every cell of
     `special_template.tsv`; `calculation_contexts.tsv` went from 589 to 626. `test/templates.test.ts` runs the
     options in each position. Refused for now: calculations, calls and subfields in an embedded expression or as the
     value of an option (the next item), `ALPHA` assigned to a subfield or passed as an actual parameter, and
     `SET COUNTRY` (4,514 cells of `template_session.tsv`)
   - [x] calculations, subfields and calls in an embedded expression, as the value of an option and as an operand of
     `&&`, and `&&=`
     - [x] calculations (2026-12-06): an arithmetic expression or a numeric function the compiler compiles elsewhere
       (`abs( )`, `sqrt( )`, `ipow( )`, `strlen( )`, `lines( )`) as an embedded expression, with and without format
       options, as a source of kind `embedded` with its expression instead of a base (`ZABAP2G_IR`), written as
       `abap.MustEmbedCalculated`: calculated in the calculation type of its operands, a `p` with the decimals it has
       in a string ([spec/templates.md](spec/templates.md), "Calculated expressions"). An arithmetic expression as the
       value of `WIDTH`, `DECIMALS` and `EXPONENT`, the numeric expression positions among the options, is calculated
       with the `i` it is converted to. Subfields and functions of data objects in these expressions are computed in
       a closure ahead of the call, so that the parts of a template keep their order. A template inside a template
       gives the text of its calculation to the options of the outer one. End to end, none differs:
       `calculation_contexts.tsv` went from 626 to 1,044 cells, `template_options.tsv` from 3,533 to 3,711,
       `template_session.tsv` from 14,428 to 14,594, `template_numbers.tsv` from 19,716 to 19,730 and
       `special_calculation.tsv` from 3,129 to 3,138. The template cells still refused are those of the numeric
       functions not compiled anywhere yet (`sign( )`, `ceil( )`, `floor( )`, `trunc( )`, `frac( )`, `round( )`,
       `rescale( )`, `nmin( )`, `nmax( )`, step 8)
     - [x] subfields, string functions and method calls as embedded expressions and operands of `&&`, and `&&=`
       (2026-12-06): a subfield, a string function the compiler compiles elsewhere (`to_upper( )`, `to_lower( )`,
       `find( )`, `replace( )`) and the call of a static method with an elementary `RETURNING` value are parts of a
       template and operands of `&&`; a subfield and a call are also values of an option. `a &&= b` is the template
       `a && b` moved into `a`. The parts are evaluated in turn, from left to right, so that a call changes only the
       parts after it, and the values of an option after its operand ([spec/templates.md](spec/templates.md), "Order
       of evaluation"): a template with such a part is a closure that computes the text of each part in turn
       (`ZABAP2G_EMIT`). `test/templates.test.ts` runs them. End to end, none differs: `template_alpha_target.tsv`
       passes all of its 782 cells (686 before); no other table changed
   - [x] `ALPHA` assigned to a subfield or passed as an actual parameter, with the length of the target (2026-12-07):
     a template of one data object assigned to a subfield of a `c`, `d` or `t` field takes the length of the
     subfield where it is a `c` or the whole `d` or `t`, as the runtime gives it, so a variable offset or length
     counts too: the embedded expression names the subfield (`target`, `ZABAP2G_IR`) and passes its type
     (`abap.AlphaTargetLength`). An `n` target, a subfield of an `n`, `d` or `t` field included, takes the length of
     the operand and its move keeps the last digits (revised the same day, [spec/templates.md](spec/templates.md),
     "An `n` target"; 26 cells changed). A template is passed to a parameter of type `string` only, which takes the
     length of the operand. 234 new cells of subfield targets in `template_alpha_target.tsv`, which passes all of its
     1,016 cells end to end; `test/templates.test.ts` runs a variable offset and length and a parameter
   - [x] `SET COUNTRY` (2026-12-06): the statement as `abap.SetCountry`, with `sy-subrc`; the key is the first three
     characters, a blank first character sets back the user's formats, a key that is not in the setup fixed formats
     with `sy-subrc` 4 ([spec/templates.md](spec/templates.md), "SET COUNTRY"). The cell runner puts the statement
     ahead of the cells of a country, one program per session; `template_session.tsv` passes 14,428 of 15,046 cells
     end to end (48 new cells of a key not in the setup), the rest calculations in an embedded expression and syntax
     errors. abaplint had no syntax handler for the statement, so a variable as its operand had no reference in the
     dump; the patch carries the handler (abaplint#4984)
   - [x] `WRITE` of a template, and the tests that `WRITE` other types rewritten to `WRITE |{ x }|` (2026-12-07):
     `WRITE [/]` takes a template, `&&`, a string function and the call of a method returning a `string`, besides a
     text literal and a variable of the built-in type `string`; other data objects, subfields and components
     included, are still refused. The tests that moved a string into a variable only to write it write the string
     itself; those that write the result of a move to `string` keep the move, as it is what they check (a template
     formats a number otherwise, `-42` instead of `42-`)
8. [x] **Arithmetic and predicates** (done 2026-12-07)
   - [x] `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE` and the rest of `calculation_contexts.tsv` (2026-12-07): `ADD a TO r`,
     `SUBTRACT a FROM r`, `MULTIPLY r BY a` and `DIVIDE r BY a` as `r += a`, `-=`, `*=` and `/=` (the obsolete forms of
     `ADD` with `THEN … UNTIL` refused), and `sign( )`, `ceil( )`, `floor( )`, `trunc( )`, `frac( )`, `round( )`,
     `rescale( )`, `nmax( )` and `nmin( )` wherever `abs( )` is compiled: in arithmetic expressions, as functions of a
     data object in comparisons, in templates and in `CONV` and `EXACT`. `round( )` and `rescale( )` take `dec` or
     `prec` and `mode`; `nmax( )` and `nmin( )` their arguments in the order in which they are written
     ([spec/calculation.md](spec/calculation.md), "Functions"). The IR chains the arguments as expressions of kind
     `argument` (`ZABAP2G_IR`). End to end, none differs: `calculation_contexts.tsv` passes all of its 2,080 cells
     (1,044 before), `calculation.tsv` 26,664 (6,910), `comparison_expr.tsv` 1,348 (472), `special_calculation.tsv`
     3,734 (3,138) and `special_comparison_expr.tsv` 4,015 (3,915)
   - [x] the numeric built-in functions (2026-12-07): the floating point functions `exp( )`, `log( )`, `log10( )`,
     `sin( )`, `cos( )`, `tan( )`, `asin( )`, `acos( )`, `atan( )`, `sinh( )`, `cosh( )` and `tanh( )` wherever
     `sqrt( )` is compiled, as unary expressions of the IR. As a function of a data object in a comparison, `exp( )`,
     `log( )` and `log10( )` are a `decfloat34` for a decimal floating point argument and an `f` otherwise, the
     trigonometric and hyperbolic functions always an `f`. A trigonometric or hyperbolic function in a calculation
     of type `decfloat34` by the static types is invalid ABAP and not run (27 cells of `calculation.tsv`). End to end,
     none differs: `calculation.tsv` passes 38,687 of its cells (26,664 before), `special_calculation.tsv` 3,849
     (3,734)
   - [x] `b` and `s` with their ranges and overflow (2026-12-07): nothing was left to compile. They are declared
     through the data elements of `INT1` and `INT2` (step 6), calculate in `i`, and the moves and calculations above
     raise `CX_SY_CONVERSION_OVERFLOW` when a result leaves their range. End to end, every cell with a `b` or `s`
     operand or target passes in the tables of which the compiler compiles any cell (among them 516 of
     `calculation.tsv`, 26 of `calculation_contexts.tsv` with `+=`, `ADD` and the overflow, 725 of `conversion.tsv`
     and 2,219 of `comparison.tsv`), but for those of `comparison_predicate.tsv` that wait for the string and byte
     operators (below); the cells of `describe_targets.tsv` and `utclong_diff_targets.tsv` with them come with steps
     9 and 10
   - [x] `IS INITIAL`, the string operators with `sy-fdpos`, the byte and bit operators, `boolc( )` and `xsdbool( )`:
     all of `comparison_expr.tsv` and `comparison_predicate*.tsv` except `IN` (the checks of fork #4 to #6 are not
     ported to layer 2: invalid code is undefined since 2026-11-29); done 2026-12-07, the cells left need functions
     of step 9
     - [x] the string, byte and bit operators and `sy-fdpos` (2026-12-07): `CO`, `CN`, `CA`, `NA`, `CS`, `NS`, `CP`,
       `NP`, `BYTE-CO` … `BYTE-NS`, `O`, `Z` and `M` between two operands of a comparison, as conditions of kind
       `operate` (`abap.MustOperate`, which sets `sy-fdpos` for the string and byte operators), and `sy-fdpos` as a
       source wherever `sy-subrc` is one. A cell with an operand of a type its operator does not work on is a syntax
       error with static types, which abaplint reports for `CS` and `NS` only: invalid ABAP, not run. End to end, none
       differs: `comparison_predicate.tsv` passes 437 of its cells (85 before) and 1,266 are not run,
       `comparison_predicate_random.tsv` all 3,841 (0), `comparison_predicate_expr.tsv` 54 and 98 not run, 27 of
       them `IN` (`test/operators.test.ts`). Refused for now: `numofchar( )`, `charlen( )` and `xstrlen( )` as
       operands (step 9)
     - [x] `boolc( )` and `xsdbool( )` (2026-12-07): a source of kind `truth` holding its condition, wherever a data
       object is a source (moves, inline declarations, comparisons, templates), of type `string` and `c` of length 1,
       written as `abap.Truth` of the condition, `X` or a blank. End to end, none differs: `comparison_expr.tsv`
       passes 1,353 of its cells (1,348 before); the three left need `utclong_current( )` (step 9)
9. [x] **Built-in functions and string statements** (done 2026-12-07): every function and statement of
   [spec/functions.md](spec/functions.md) compiled, its 30 tables end to end. Inventory (2026-12-07): the
   specification and the cells exist and pass on the generic path (step 4); end to end 618 of their 65,866 cells pass.
   Compiled so far: `strlen( )` of a data object, `to_upper( )` and `to_lower( )` of a `string`, `find( val sub
   [off] )`, `replace( val sub with [occ] )` and `SPLIT s AT sep INTO TABLE itab`, all with operands of type
   `string` only. abaplint refuses none of their cells since 2.120.137 (fork #95 and #97, #96 since 2.120.128):
   `case_functions.tsv` 808 and `utclong_add_functions.tsv` 5 are no longer pending but unsupported. Each item
   below brings its tables end to end, as in step 8. Done: every cell of the tables passes end to end but the 439 of
   `escape_functions.tsv` with a character no text of a program holds, which are not run on either path since
   2026-12-08 (`escape_units.tsv` gives those characters on the generic path)
   - [x] the call of a built-in function in general (2026-12-07): [spec/functions.md](spec/functions.md), "Calling a
     built-in function": named arguments in any order and a single unnamed one as `val`, text arguments of `c`, `n`,
     `d`, `t` and `string` (a flat one without its trailing blanks), numeric arguments of every elementary type and
     arithmetic expressions calculated with an `i` result, and one order of evaluation for every function: calls,
     functions, templates and chains in the order written, also inside a calculation; then the data objects and
     subfields; then the calculations; then the function converts and checks. The lowering keeps the arguments of a
     source of kind `string_function` in the order written, each with its parameter; the emitter evaluates them in a
     function literal in that order, and `abap.MustFindIn`, `abap.MustReplaceSub` and `abap.MustReplaceAt` replace
     `abap.MustFind` and `abap.MustReplace`. `to_upper( )`, `to_lower( )`, `find( )` and `replace( )` take every
     parameter but regular expressions: `replace_functions.tsv` passes 5,533 of 5,533 (434 before),
     `find_functions.tsv` 2,063 of 6,510 (67; the rest is `find_end( )` and the `_any_` variants),
     `case_functions.tsv` 24 of 3,597 (10) and `case_lower.tsv` 1,178 of 1,178 (0; its runner compared the bracketed
     value). The order is tested end to end in `test/string_functions.test.ts`; a method call inside an arithmetic
     expression is not compiled yet, as anywhere else in arithmetic
   - [x] case mapping (2026-12-07): `to_mixed( )` and `from_mixed( )` with `val`, `sep`, `case` and `min`, in every
     position of a string function, as `abap.MustToMixed` and `abap.MustFromMixed` (the default `sep` `abap.MixedSep`,
     `case` given by `abap.CaseArgument`), and `TRANSLATE … TO UPPER CASE` and `TO LOWER CASE` of a variable, a
     component or a subfield of type `c`, `n`, `d`, `t` or `string`, as statements of kind `upper_case` and
     `lower_case` (`ZABAP2G_IR`): the subfield is checked first, then mapped and written back (`abap.UpperCase`,
     `abap.LowerCase`). End to end, none differs: `case_functions.tsv` passes all of its 3,597 cells (24 before),
     `case_translate.tsv` all 45 (0); `test/string_functions.test.ts` runs both. `TRANSLATE … USING` is refused, as
     before
   - [x] lengths and character order (2026-12-07): `numofchar( )`, `charlen( )` and `xstrlen( )` join `strlen( )` as
     functions of arithmetic expressions (expressions of their own kind, `ZABAP2G_IR`), of every kind of operand,
     character-like or for `xstrlen( )` byte-like; as functions of a data object they are operands of comparisons,
     `IS INITIAL` and `CASE` of type `i`. As the right operand of a string, byte or bit operator they stay refused by
     the scope pass (docs/spec/comparison.md, "A numeric function as the right operand"). `cmax( )`, `cmin( )` and
     `distance( )` are string functions with `val1` to `val9` and `max`, a constructor expression of another type in
     `cmax( )` and `cmin( )` taken as `|{ x }|` (`abap.CMax`, `abap.CMin`, `abap.MustDistance`). End to end, none
     differs: `length_functions.tsv` passes all of its 347 cells (107 before), `extremum_functions.tsv` all 829 (0),
     `distance.tsv` all 1,916 (0); `test/string_functions.test.ts` runs the other kinds of operand and the order of
     evaluation. The tests that took `numofchar( )` as a function not compiled take `dbmaxlen( )`, outside the
     milestone
   - [x] parts and rearrangements (2026-12-07): `substring( )`, `substring_from( )`, `substring_after( )`,
     `substring_before( )`, `substring_to( )`, `repeat( )`, `reverse( )` and `insert( )` with every parameter but
     `regex` and `pcre`, as string functions in every position of one (`abap.MustSubstring`,
     `abap.MustSubstringSearch`, `abap.MustRepeat`, `abap.Reverse`, `abap.MustInsert`). End to end, none differs:
     `parts_functions.tsv` passes all of its 1,336 cells (0 before), `substring_search.tsv` all 6,091 (0);
     `test/string_functions.test.ts` runs the other kinds of argument, the order of evaluation and the exceptions
   - [x] moving and exchanging characters (2026-12-07): `condense( )`, `shift_left( )`, `shift_right( )` and
     `translate( )` with every parameter, as string functions in every position of one (`abap.Condense`,
     `abap.TranslateFunction`, `abap.ShiftSub`, `abap.MustShiftPlaces`, `abap.MustShiftCircular`), and `CONDENSE`,
     `SHIFT` in character and byte mode, `TRANSLATE … USING` and `OVERLAY` of a variable, a component or a subfield,
     as statements of kind `condense`, `shift`, `translate_using` and `overlay` (`ZABAP2G_IR`), the subfields checked
     in the order written before anything changes, `SHIFT` and `OVERLAY` setting `sy-subrc` (`abap.ShiftBy`,
     `abap.ShiftUpTo`, `abap.ShiftDeleting`, `abap.Overlay`). abaplint had no syntax handler for `OVERLAY`, so its
     operands had no references: abaplint#4996, carried in the patch. End to end, none differs: every cell passes of
     `condense_functions.tsv` (1,460), `condense_statement.tsv` (56), `shift_functions.tsv` (1,094),
     `shift_statement.tsv` (2,152), `translate_functions.tsv` (321), `translate_statement.tsv` (293) and
     `overlay_statement.tsv` (790), 0 of each before; `test/string_functions.test.ts` runs the other kinds of
     argument, the order of evaluation and the exceptions. The test that took `condense( )` as a function not compiled
     takes `dbmaxlen( )`
   - [x] joining and splitting (2026-12-07): `segment( )` with `val`, `index`, `sep` and `space`, as a string function
     in every position of one (`abap.MustSegment`), and `CONCATENATE` and `SPLIT` into fields in character and byte
     mode, as statements of kind `concatenate` and `split` (`ZABAP2G_IR`): the results variables, components or
     subfields, the subfields checked in the order written before anything changes, the operands read one by one, the
     results assigned in the order written (`abap.ConcatenateInto`, `abap.SplitInto`, which set `sy-subrc`).
     `SPLIT ... INTO TABLE` keeps its form for tables of `string`; `CONCATENATE LINES OF` and inline declarations of
     the results are refused. End to end, none differs: every cell passes of `concatenate_statement.tsv` (3,126),
     `split_statement.tsv` (2,066) and `segment_function.tsv` (4,952), 0 of each before;
     `test/string_functions.test.ts` runs the other kinds of operand, the order of evaluation and the exceptions.
     `SPLIT` takes its text and its separator in the order of `FIND` and `REPLACE`, the results that are subfields
     bound after every call; `CONCATENATE` checks its subfields target first, then the separator, then the operands.
     `CX_SY_RANGE_OUT_OF_BOUNDS` carries `OFFSET`, `LENGTH` and `SIZE` (docs/spec/substring.md, "Bounds";
     docs/spec/functions.md, "The attributes of `CX_SY_RANGE_OUT_OF_BOUNDS`"), which `CATCH ... INTO` hands to the
     instance it creates, so the order of two subfields beyond their fields shows in a test
   - [x] search and replace (2026-12-07): `find_end( )`, `find_any_of( )`, `find_any_not_of( )`, `count( )`,
     `count_any_of( )` and `count_any_not_of( )` with every parameter but `regex` and `pcre`, as string functions in
     every position of one (`abap.MustFindOf`, which `find( )` takes too, and `abap.MustCountOf`); `contains( )`,
     `contains_any_of( )` and `contains_any_not_of( )` as the predicate of a condition, a condition of kind
     `predicate` (`abap.MustContains`); `FIND` and `REPLACE` with a substring and `REPLACE SECTION`, with `FIRST` and
     `ALL OCCURRENCES`, `SECTION`, `IGNORING CASE`, the `MATCH` and `REPLACEMENT` additions, in character and byte
     mode, as statements of kind `find`, `replace` and `replace_section` (`ZABAP2G_IR`; `abap.FindInto`,
     `abap.ReplaceInto`, `abap.ReplaceSectionInto`, which set `sy-subrc`). abaplint resolved only the first expression
     after a `LENGTH` of `FIND`, so after `SECTION LENGTH` the target of `MATCH LENGTH` had no reference: abaplint#5002,
     carried in the patch. End to end, none differs: every cell passes of `find_functions.tsv` (6,510; 2,063 before),
     `count_functions.tsv` (1,452; 0), `contains_functions.tsv` (9,019; 0), `find_statement.tsv` (1,749; 0) and
     `replace_statement.tsv` (4,769; 0); `test/string_functions.test.ts` runs the other kinds of argument and the
     exceptions. The operands of `FIND` and `REPLACE` in their own order (docs/spec/functions.md, "The order of the
     operands of `FIND` and `REPLACE`"): calls and subfields where they stand, expressions waiting until the next call,
     the data objects read last, the results in a fixed order; `OFFSET` and `LENGTH` also take a calculation
   - [x] escaping (2026-12-07): `escape( )` in every format, as a string function in every position of one
     (`abap.MustEscape`), `format` of type `i`, also a constant of `CL_ABAP_FORMAT`, which the built-in library has
     now with its constants `E_*`. End to end, none differs: `escape_functions.tsv` passes 2,025 of its 2,464 cells
     (0 before); the other 439 hold U+0000, U+FEFF or half a pair of surrogates in an operand, which no text of a
     program holds, and are not run on either path since 2026-12-08. The runner of the table writes such
     operands with a string template and the results in the notation of the table. `test/string_functions.test.ts`
     runs the other kinds of argument and the exceptions
   - [x] bits (2026-12-07): `bit-set( )` and `boolx( )` as string functions of type `xstring` in every position of one
     (`abap.MustBitSet`, `abap.MustBoolx`; the condition of `boolx( )` before `bit`), and `SET BIT` and `GET BIT` of a
     variable, a component or a subfield of type `x` or `xstring`, as statements of kind `set_bit` and `get_bit`
     (`ZABAP2G_IR`; `abap.MustSetBit`, `abap.MustGetBit`, which set `sy-subrc`). Their operands are data objects,
     literals, constants or subfields; a call or a calculation as an operand is refused. The subfields are checked
     before anything is converted, the sources in the order written, then the target (docs/spec/functions.md, "The
     order of the operands of `SET BIT` and `GET BIT`"). End to end, none differs: `bit_functions.tsv` passes all of
     its 155 cells, `bit_statement.tsv` all 743 (0 of each before); `test/string_functions.test.ts` runs the other
     kinds of operand, the order of the subfields and the runtime errors
   - [x] time stamps (2026-12-07): `utclong_add( )`, `utclong_diff( )` and `utclong_current( )` as string functions
     of type `utclong` and `decfloat34` in every position of one (`abap.MustUtclongAdd`, `abap.UtclongDiff`,
     `abap.UtclongCurrent`). `val`, `high` and `low` take a data object, a function or a call of type `utclong`; `days`
     and `hours` an elementary data object, a subfield or a calculation of type `i`, `minutes` and `seconds` an
     elementary data object or a subfield, converted and added in the order `days`, `hours`, `minutes`, `seconds` by
     the runtime. Refused for now: a calculation as `minutes` or `seconds` (a numeric expression position of type
     `int8` or `decfloat34`) and `utclong_diff( )` inside a calculation, as every function call there but the numeric
     functions. End to end, none differs: `utclong_add_functions.tsv` passes all of its 1,537 cells,
     `utclong_diff_functions.tsv` all 202 and `utclong_diff_targets.tsv` all 84 (0 of each before), `comparison_expr.tsv`
     all 1,356 (1,353); `test/string_functions.test.ts` runs the other kinds of argument, nesting, the order of the
     steps and the exceptions
10. [x] **Subfields and `DESCRIBE FIELD`** (done 2026-12-08): constants as offset or length, the bounds beyond the range of `i`,
    `DESCRIBE FIELD`
    - [x] constants as offset or length (2026-12-07): a constant known when the program is built (its `VALUE` a
      number literal or a text literal of digits only, `IS INITIAL` or another such constant, docs/spec/substring.md,
      "Compiler status") gives the whole field, also of a numeric field or a `utclong` (`i+zero`, `p(eight)`), and
      the length of a subfield and of an inline declaration from it; any other constant is read when the statement
      runs, as a variable. Before, constants worked as variables only, so the whole-field forms of numeric fields
      with constants were refused. `test/substring.test.ts` runs them
    - [x] the bounds beyond the range of `i` (2026-12-07): nothing left to compile. A variable or a constant beyond
      it raises `CX_SY_CONVERSION_OVERFLOW` when the statement runs, every such cell of `substring.tsv` and
      `substring_target.tsv` passing end to end, and a static bound beyond a flat field is a syntax error
    - [x] `DESCRIBE FIELD` with `TYPE`, `LENGTH … IN CHARACTER MODE` or `IN BYTE MODE` and `DECIMALS` (2026-12-07): a
      statement of kind `describe` (`ZABAP2G_IR`), the data object a literal, a constant, a variable, a component, a
      system field or a subfield, the targets variables, components, subfields or inline declarations, chained as
      arguments with the addition as their kind. Each result is that of the type of the data object, fixed when the
      program is built for a static type, as it turns out for a subfield with a variable offset or length
      (`abap.TypeID`, `abap.MustFieldLength`, `abap.FieldDecimals`), stored as a statement stores it
      (`abap.DescribeMove`, `abap.DescribeMoveTo`) in the order `LENGTH`, `TYPE`, `DECIMALS` whatever the order
      written (docs/spec/describe.md, "Order"). End to end, none differs: `describe_field.tsv` passes 761 of its 778
      cells (110 before), `describe_targets.tsv` 534 of 547 (0); the others are 25 syntax errors abaplint does not
      report yet (arcanist123/abaplint#106) and the 5 cells of the system fields `sy-tabix`, `sy-datum`, `sy-uzeit`,
      `sy-langu` and `sy-mandt`, which are not compiled as operands. `test/describe.test.ts` runs the order, inline
      declarations and the bounds of subfields, `test/ddic.test.ts` a data object of every dictionary type through a
      data element and a domain
    - [x] the 5 cells of `DESCRIBE FIELD` of `sy-tabix`, `sy-datum`, `sy-uzeit`, `sy-langu` and `sy-mandt` (decided
      and done 2026-12-08): `DESCRIBE FIELD` takes these system fields by their type only, a source of kind
      `system_field` with the type of docs/spec/describe.md whose value is never read; as other operands they stay
      refused, as the milestone names only `sy-index`, `sy-fdpos` and `sy-subrc`. `describe_field.tsv` passes 766 of
      its 778 cells end to end. The 25 cells left of both tables, syntax errors abaplint does not report
      (arcanist123/abaplint#106), are not run end to end since 2026-12-08: invalid ABAP is undefined, so they are no
      defect of the compiler. `test/describe.test.ts` runs the system fields in character mode and with inline
      declarations
11. [x] **Close** (done 2026-12-08): every transpiler fixture within the milestone runs and every exit criterion is
    checked off
    - inventory of the refusals (2026-12-08): reports of the milestone's operations in each position (a statement,
      an operand of a calculation, a comparison, a template, an argument of a function, an operand of a string
      statement) built one by one; what the lowering still refuses, or compiles wrongly:
      - [x] **a defect**: `boolc( )` and `xsdbool( )` as the argument of a string function (`to_upper( boolc( … ) )`,
        `condense( xsdbool( … ) )`) emitted Go that did not build, a `bool` where the function takes a text; as an
        operand of `&&` other than the last they were refused (2026-12-08: their text is passed, and the chain is
        found also where abaplint puts the condition and `&&` in one Source; `test/operators.test.ts`)
      - [x] `COMPUTE` and `COMPUTE EXACT` (2026-12-08: `COMPUTE` as the assignment `=`; `COMPUTE EXACT` as the lossless
        calculation `EXACT #( + source )`, also of a single operand, which is calculated (IR conversion
        `EXACT_CALCULATION`); `test/move.test.ts`. Layer 2 checks the simplified expression
        of every lossless calculation and `COMPUTE` with an inline declaration, `src/check/exact.ts`. `COMPUTE` with a
        multiple assignment waits for abaplint, which does not parse it, docs/abaplint_roadmap.md, "Now")
      - [x] **a defect**: the lossless calculation is expected to calculate in `decfloat34` whatever its operands are
        (keyword documentation, "arith_exp - Lossless Calculations"), while docs/spec/calculation.md, "EXACT", and
        `abap.MustCalculateExact` used the calculation type of the operands and the target, so that into a text target
        `c3 = EXACT #( 7 + 0 )` gave ` 7 ` instead of `  7` (2026-12-08: the spec rewritten, "EXACT", with 1,485 cells in
        `calculation_exact.tsv`, every kind of target from operands of every kind; `abap.CalculateExact` calculates in
        `decfloat34` and moves the result as `EXACT` of a `decfloat34` data object, a rounding raised after every other
        exception; `COMPUTE EXACT` takes every elementary target, `test/move.test.ts`)
      - [x] the chained assignment `a = b = c.` (2026-12-08: the source assigned to the last target, then each target
        the target after it, from right to left, converted at each step as the keyword documentation describes;
        elementary fields only, an inline declaration refused; `test/move.test.ts`)
      - [x] `CLEAR` of a subfield (`CLEAR c+1(2).`) and `CLEAR … WITH val` (2026-12-08: a subfield, also of `FREE`, gets
        the initial value of its type, `WITH` fills the field or the subfield with one character or, `IN BYTE MODE`, one
        byte, a value of another length ending the program; docs/spec/functions.md, "CLEAR … WITH val". All 417 cells
        of `clear_statement.tsv` pass end to end; `test/clear.test.ts`)
      - [x] inline declarations as results of the string statements: `FIND … MATCH COUNT|OFFSET|LENGTH DATA( )`,
        `SPLIT … INTO DATA( ) …`, `CONCATENATE … INTO DATA( )`, `GET BIT … INTO DATA( )` and the other results that
        take a declaration (2026-12-08: also `REPLACE … REPLACEMENT COUNT|OFFSET|LENGTH DATA( )`; an `i`, a `string` or,
        in byte mode, an `xstring`, as the keyword documentation gives them, declared for the whole procedure, so a
        result the statement leaves unchanged keeps its value; `test/string_functions.test.ts`. `RESULTS`,
        `SUBMATCHES` and `INTO TABLE` wait for tables, `FINAL( )` is the item below)
      - [x] `CONV` and `EXACT` as an embedded expression of a template (`|{ CONV i( p ) }|`) and as the value of a
        format option (`DECIMALS = CONV i( f )`) (2026-12-08: computed ahead of the template as other conversions are,
        then formatted as a data object of their type, with or without options; `test/templates.test.ts`. `CONV #( )`
        in a template has no type to derive and is a syntax error)
      - [x] the built-in functions that are not numeric functions inside a calculation: `find( )`, `find_end( )`,
        `find_any_of( )`, `count( )`, `distance( )`, `utclong_diff( )`, … as an operand of `+`, `*`, … (`i = find( val
        = s sub = 'b' ) + 1.`); alone as a source, in a comparison, in a template and as an argument they compile
        (2026-12-08: a call of a function the string functions compile is an operand of a calculation, computed ahead
        as a source and calculated as a data object of the type of its result, also inside numeric functions, in
        conditions, `DO n TIMES`, templates and numeric arguments; `test/string_functions.test.ts`. As far as we know,
        only the functions of a numeric result are operands of a calculation in ABAP; those of a character-like
        result and `boolc( )` and `xsdbool( )` are not, which abaplint does not report, arcanist123/abaplint#109;
        invalid code, so not checked here)
      - [x] a calculation as `minutes` or `seconds` of `utclong_add( )` (2026-12-08: numeric expression positions of
        type `int8` and `decfloat34` per the keyword documentation, so the calculation is calculated in that type, as
        `days` and `hours` are in `i`: `minutes = k * 50000000` beyond the range of `i` and `seconds = k / 3` with its
        fraction; `test/string_functions.test.ts`)
      - [x] a calculation or a function in the numeric expression positions of `SHIFT … BY num PLACES` and of
        `SET BIT` and `GET BIT` (`bitpos`, `val`), which the keyword documentation makes numeric expression positions
        of type `i` (2026-12-08: calculated with the `i` the value is converted to, as the numbers of `FIND` and the
        functions are, after the subfields of the statement, so a subfield out of range comes before an overflow;
        `strlen( )` and the other numeric functions as calculations, `find( )` and the other functions of a numeric
        result also alone in `SET BIT` and `GET BIT`; `test/string_functions.test.ts`)
      - [x] a template as an operand of a calculation or of a numeric function (`|12| + 1`, `abs( |12| )`)
        (2026-12-08: invalid code, nothing to compile. Per the ABAP keyword documentation a string expression is an
        operand of an arithmetic expression only as the argument of a description function, so `|12| + 1`,
        `abs( |12| )`, `- |12|`, a template as an argument of `ipow( )`, `nmax( )` or `round( )` and `DO |3| TIMES`
        are expected to be syntax errors, which abaplint does not report; invalid code, so not checked here. The
        valid form, `strlen( |abc| ) + 1`, compiled already; `test/string_functions.test.ts`)
      - [x] `WRITE` of a `string` declared inline (``DATA(v) = `abc`. WRITE v.``) (2026-12-08: `DATA(v) = source`
        declares `v` with the type of its source, so `v` is a variable of the built-in type `string` where the source
        is a string literal, a template, a chain of `&&`, a string function, `boolc( )`, a variable of the built-in
        type `string` or a subfield of one; `SPLIT` and `CONCATENATE … INTO DATA( )` declare a `string`. A call, a
        conversion or a component may carry a type of the dictionary or of the program and stays refused;
        `test/inline.test.ts`)
      - forms the definition above did not name, part of the milestone since 2026-12-08:
        - [x] `FINAL( )`, the inline declaration of an immutable variable, wherever `DATA( )` is compiled (2026-12-08:
          per the keyword documentation `FINAL(x)` works as `DATA(x)` except that `x` is written only where it is
          declared, which valid code keeps to, so it is compiled as `DATA(x)`: as the target of `=` and as a result of
          `FIND`, `REPLACE`, `SPLIT`, `CONCATENATE` and `GET BIT`; `test/inline.test.ts`)
        - [x] the bit expressions `BIT-AND`, `BIT-OR`, `BIT-XOR` and `BIT-NOT` of `x` and `xstring` operands
          (2026-12-08: as the source of `=`, `COMPUTE` and a chained assignment, into `x`, `xstring`, `c`, `string`,
          a subfield, `DATA( )` and `FINAL( )`; the operands padded to the longest, the operators by their priorities;
          docs/spec/functions.md, "Bit expressions", 946 of the 960 cells of `bit_expression.tsv` pass end to end, the
          others wait for abaplint, which does not parse `BIT-NOT` written twice in a row, arcanist123/abaplint#111;
          `test/bit_expressions.test.ts`. In a comparison, a template, `CASE` and `CONV` they stay refused: a
          comparison takes the length of all its operands, docs/spec/functions.md, "Bit expressions")
        - [x] the literal operator `&` (`'abc' & 'def'`) (2026-12-08: per the keyword documentation, "Literal Operator",
          the parts form one literal of their kind when the program is compiled, so the compiler joins them into one
          literal: each part keeps its trailing blanks and a doubled quote is one quote. As far as we know the empty
          literal `''` adds nothing, and parts that join to nothing are the literal `''`, one blank. Between string
          templates `&` concatenates as `&&` does. A text symbol as a part stays refused; `test/literal_operator.test.ts`.
          abaplint typed `DATA( )` of joined text field literals, and of a literal with a doubled quote, by the first
          token only, arcanist123/abaplint#113, fixed by abaplint#5019, carried in the abaplint patch)
        - [x] `FREE` of an elementary field, compiled as `CLEAR` (2026-12-08; `test/move.test.ts`)
      - [x] abaplint (valid code it rejects is fixed upstream, and the milestone waits for the fix): `REPLACE` did not
        declare the variables of `REPLACEMENT COUNT`, `OFFSET` and `LENGTH DATA( )`, so their first use was not found
        (arcanist123/abaplint#107; 2026-12-08: fixed by abaplint#5005, released in 2.120.138)
    - not part of the milestone (decided 2026-12-08): `LET` in `CONV` and `EXACT`; `COND`, `SWITCH` and `VALUE #( )`,
      also of elementary types
    - refused and outside the milestone by its definition: `IN`, `WRITE` of other than strings, the system fields
      other than `sy-index`, `sy-fdpos` and `sy-subrc` as operands, `CATCH … INTO` a variable declared inline or of
      a class with subclasses (references), method calls, `CLEAR … WITH NULL` and the other obsolete forms,
      structures and tables

## The compiler (status 2026-11-28)

TypeScript on `@abaplint/core`, emitting Go (`src/`, runtime in `runtime/go`); `npm test` builds and runs small
programs end to end, the cells of the rule tables among them, and runs the Go runtime's tests. CI runs its suites
(`npm run test:check`, `test:programs`, `test:cells` in two halves, `test:go`) as parallel jobs on Linux for every
pull request and every push to `main` (`.github/workflows/test.yml`), with Node 22 and the Go version of
`runtime/go/go.mod`; the job `test` gives one result for all of them.

Done:
- hello world, PR #1 (`a6f3f83`): an abapGit package is syntax-checked as v758, one root is lowered to a
  plain-data IR and built into one native executable; anything else is refused at build time
  - roots: a report (`WRITE [/] '<literal>'`, `START-OF-SELECTION` only) or a class implementing
    `if_oo_adt_classrun` (`out->write( )` of literals)
  - hosting follows open-steamgate (see the decision in [aot_for_abap.md](aot_for_abap.md)): open-abap-gui's
    list layout (`ZCL_GG_HOST_LIST`, ported from the MIT upstream open-abap/open-abap-gui; the oisee fork's LICENSE
    only says "todo"), the console as open-steamgate's `ZCL_OSD_CLASSRUN_OUT`, the build layout of osabap
  - output streams: a list line goes to stdout as soon as it is finished, a console write at once
- the conversion table (2026-11-24): the value model for all 16 elementary kinds (native values: `int32`, `int64`,
  strings, `float64`, a 128-bit unscaled integer for `p`, a decimal coefficient and exponent for decfloat) and
  every cell of the conversion matrix in the runtime (`abap.Convert`), specified in
  [spec/conversion.md](spec/conversion.md) with 11,716 test cases
  - compiled: `DATA x TYPE <elementary> [VALUE literal]`, `x = literal | variable`, `out->write( variable )`; an
    uncaught exception ends the program with a runtime error on stderr and exit code 1
- user settings and `WRITE` (2026-11-24)
  - user settings per session: the default settings, or a user from the user setup file (`--user-setup <file>
    [--user <name>]`, JSON, the codes of the user master record); the database override comes with the database
    port
  - `WRITE` of a text literal ending in blanks and `WRITE ''` compile: a literal has its full length
  - `WRITE` of other kinds, formatted by the user settings, was compiled until 2026-11-29 (see "`WRITE` takes strings
    only" under "Purpose")
- the compiler runs on an abaplint release plus a patch (2026-11-26, before that a vendored fork build since
  2026-11-24): `@abaplint/core` is pinned to an upstream release, and `patch-package` applies
  `patches/@abaplint+core+<version>.patch` on `npm install`. The patch holds the abap2go PRs to abaplint that the
  release does not contain yet, open or merged but unreleased (listed in `patches/abaplint-prs.txt`);
  `scripts/abaplint-patch.sh` regenerates it, and each PR drops out once a release has it; a PR listed in
  `patches/abaplint-skipped.txt` is left out. Pinned to 2.120.138 since 2026-12-08, with a patch of the open PRs
  (listed in [abaplint_roadmap.md](abaplint_roadmap.md), "In the patch"; #4633 and #4635 left the patch when they were
  closed on 2026-11-29). The PRs that only add
  checks leave the patch as layer 2 takes them over, and #4684 (EXEC SQL and AMDP, which the compiler does not
  compile) is dropped. The fixes the compiler's
  features rest on (all work in abaplint: [abaplint_roadmap.md](abaplint_roadmap.md)):
  - `WRITE` of a utclong (abaplint#4700, PR abaplint#4701), which now compiles; released in 2.120.119, so no
    longer in the patch
  - INT1 and INT2 keep their size (abaplint#4630, PR abaplint#4631): `b` and `s` are declared through data
    elements, and moves, `WRITE` and `out->write( )` follow their rules
- arithmetic (2026-11-24): the calculation type table in the runtime (`abap.Calculate`, `calc.go`): the calculation
  type from the operands and the result field (generic operands with their run-time type), `+ - * / DIV MOD **`,
  the sign, `abs`, `sqrt` and `ipow` in `i`, `int8`, `p` (31 significant digits, the whole expression again with
  63), `f` and `decfloat34` (with its scale), the overflow, division and domain exceptions, the result moved into
  its field (c and string targets of `p` with their own text rules), inline declarations and `EXACT`; every cell of
  `calculation.tsv` passes
  - compiled: `result = expression.` and `+= -= *= /=` with variables, literals (a number beyond `i` is a `p`),
    parentheses and the three functions, as an `abap.Expr` tree
  - signs and priorities (2026-11-25): `**`, then the sign (`-`, `+`, repeated), then `* / DIV MOD`, then `+ -`;
    `- 7` is a sign, `-7` one operand; a lone `+ a` is an arithmetic expression. The cells of
    `calculation_contexts.tsv` the compiler supports run end to end (`test/cells/`)
- text as UTF-16 (2026-11-25, decision "Storage" in [aot_for_abap.md](aot_for_abap.md)): `c`, `n`, `d`, `t` and
  `string` hold UTF-16 code units, big-endian, in a Go `string` (`runtime/go/abap/text.go`); moves between text
  kinds, text comparisons and the list work on code units, the rules for numbers, dates and times read and write
  UTF-8 at the entry points (with an ASCII fast path), and UTF-8 is used where text leaves the program (console,
  list). Literals are emitted in UTF-8 and converted once at start-up (since 2026-12-04,
  [bootstrap_subset.md](bootstrap_subset.md), "Text literals in the Go source"); test cases outside the Basic Multilingual Plane: lengths, a `c` field
  cut between the two code units of a character, order against U+E000 and U+FFFD, list columns
- `int8` beyond the range of `i` into `d` and `t` (2026-11-25, reopened cell settled): `d` takes the lower four
  bytes as an `i`, `t` the whole value modulo 86400; 14 more cells in `conversion.tsv`
- `strlen( )` and offset/length access (2026-11-25, `runtime/go/abap/substring.go`, `test/substring.test.ts`):
  both count UTF-16 code units (bytes for x and xstring), so a character outside the Basic Multilingual Plane
  counts two and a subfield can cut between its two code units
  - `strlen( )` of c, n, d and t without trailing blanks, of string with them, as an operand of an arithmetic
    expression; any other argument type is a syntax error
  - `dobj+off(len)`, `dobj+off`, `dobj(len)` with integers or variables, on c, n, d, t, string, x and xstring, as a
    source (moves, arithmetic, `WRITE`, `out->write( )`) and on the flat types as a target (moves, calculations,
    `+= …`). The subfield of c is a c, of n, d and t an n, of x an x, of string and xstring the same type; its
    type is given at run time (`abap.Substring`), since a variable offset or length decides its length
  - a subfield of a flat field lies within it and is at least one character long, a subfield of a string or
    xstring lies within its current length and may be empty; otherwise `CX_SY_RANGE_OUT_OF_BOUNDS`. Static bounds
    outside a flat field, subfields of other types and subfields of strings as targets are syntax errors and are
    refused at build time
  - with a variable length, a static offset at or beyond the end of a flat field (`c+5(len)` of a c of length 5) is
    expected to be valid code, so it compiles and raises when it runs (2026-11-26, before it was refused; abaplint
    accepts it since 2.120.121, abaplint#4742)
- the input is checked with abaplint's rules that stand in for ABAP syntax errors (`src/validation.ts`,
  `errorNamespace: "."`): an unknown type is an error (`unknown_types`), not a void type, and so are a method not
  implemented, mismatched END OF names and the other rules that stand in for ABAP syntax errors
- `ASSERT` (2026-11-25, `src/lower_cond.ts`): a condition as for `IF` (below); when it does not hold, the program
  ends with the runtime error `ASSERTION_FAILED`. A number literal beyond the range of `i` is a `p` everywhere now,
  also in moves and `VALUE`
- control flow (2026-11-25, `src/lower_block.ts`, `test/control_flow.test.ts`): `IF`/`ELSEIF`/`ELSE`, `CASE`/`WHEN
  … OR …`/`WHEN OTHERS` (each `WHEN` the comparison `operand = value`), `DO`, `DO n TIMES` (n converted to `i` once,
  before the first pass), `WHILE`, and in loops `EXIT`, `CONTINUE` and `CHECK`; `sy-index` as an operand
  (`session.Sy.Index`): the number of the pass, set before a `WHILE` condition is evaluated, and set back to its
  value before the loop when the loop ends
  - conditions: comparisons with `= <> < > <= >=` (all forms) of literals, variables, subfields and `sy-index` on
    `abap.Compare`; arithmetic expressions as operands, with one calculation type for all operands of the comparison
    (`abap.CompareCalculated`); `[NOT] BETWEEN`; `NOT`, `AND`, `OR`, `EQUIV` and parentheses with their priorities
    and short-circuit evaluation (a subfield is computed only when its comparison is evaluated). 340 of the 404 cells
    of `comparison_expr.tsv` run end to end (`test/cells/`, with one more cell since 2026-11-28); the others wait for
    `IS INITIAL`,
    `CONV`, `boolc( )`, `xsdbool( )`, `utclong_current( )` and `abap_true`
  - `NOT` repeated any number of times (2026-11-25, abaplint #4714, PR abaplint#4716, in 2.120.121): an even number cancels out
  - `DATA` is not executable: every variable of a processing block exists from its start with its start value, also
    one declared in a loop or a branch
  - refused: `DO … VARYING`, `WHILE … VARY`, in classes `CASE` without `WHEN` and statements between `CASE` and the
    first `WHEN` (syntax errors there), comparisons of kinds without a comparison type (`d` with `t`, `utclong` with
    anything but `c`, `string` and `utclong`), a non-numeric single operand against an arithmetic expression, the other
    predicates (`IS`, `IN`, `CO`, …)
- the memory layout (2026-11-28, [spec/storage.md](spec/storage.md), `runtime/go/abap/invariants.go`): per kind the
  Go representation, its size, the lengths and values, the initial value and the invariants, with the representation of
  the decimal floating point special values (done in step 3). `abap.CheckType` and `abap.CheckValue` check them, and
  the Go test runners call the check after each cell; every cell they run holds. Found on the way and fixed: a `d`
  started as blanks instead of `00000000`
- every rule table on the generic path (2026-11-28, `runtime/go/abap/table_test.go`), `comparison_in*.tsv` apart
  (`IN`), and `value_literal.tsv`, which has its own runner. A cell passes, is pending (it runs and
  differs; listed line for line in `runtime/go/abap/testdata/pending/`), is unsupported (the runtime lacks the
  operation or cannot hold the value; counted by reason) or says nothing about the generic path (a syntax error with
  static types, `IN`, the order of a static `f` pair with a NaN). A Go test has no todo state, so the list stands in
  for it: the test fails when an unlisted cell differs, when a listed one passes and when a listed line is no pending
  cell any more; `go test ./abap -update-pending` rewrites the lists, and `go test ./abap -run Table -v` shows the
  counts. `go test ./abap` shows none of them otherwise
  - pending: none since 2026-12-03 (7 cells of `conversion.tsv` and 56 with an `f` of `-0.0` before)
  - unsupported (2026-11-28): 11,315 cells, those of the predicates and string, byte and bit operators, the case
    mapping, string templates, the numeric functions the runtime lacks, `EXACT` of a data object, `boolc( )`,
    `xsdbool( )` and `utclong_current( )`; none of these is unsupported on the generic path any more
  - found on the way and fixed: a `d` compared with a `string` kept the trailing blanks, so the `d` of 2024-02-29
    did not equal `` `20240229 ` ``, against the cell of `comparison_expr.tsv`. Both operands are expected to lose
    their trailing blanks ([spec/comparison.md](spec/comparison.md))
- every rule table end to end (2026-11-28, `test/cells/`), `comparison_in*.tsv` apart: the cells of a
  table become the `START-OF-SELECTION` blocks of reports, 2,000 to a report, with statically typed operands. They are
  built as cells (`BuildOptions.cells`): each block runs on its own, however it ends, runtime errors included, then
  `abap.CheckValue` checks its data objects and they are written in the notation of the tables (`abap.RunCell`,
  `abap.ReportCell`). A cell passes, is pending (it runs, or is a syntax error, and differs; listed line for line in
  `runtime/go/abap/testdata/compiled/`), is unsupported (the compiler refuses it as not compiled yet) or is not run (`IN`, a static `f` pair with a NaN). The lists also
  record how many cells pass, so that a compiled cell that becomes refused fails the test. `UPDATE_CELLS=1 npm test`
  rewrites the lists; `CELLS_REPORT=1` shows the differences and the reasons. Since 2026-12-04 the reports of all
  tables are built and run at once by a pool of worker threads, `CELLS_JOBS` of them (8 by default), the largest
  tables first, and against the runtime module where it is instead of a copy (`BuildOptions.linkRuntime`); every build
  folder is removed after its run. Since 2026-12-05 a table of which no cell is compiled (its list records no passing and no
  pending cell) runs only with `CELLS_ALL=1`, which CI sets: locally it would only check that its cells are refused,
  at the highest cost. When the compiler starts compiling one of its statements, `CELLS_ALL=1 UPDATE_CELLS=1 npm test`
  records its passing cells, and it runs by default from then on
  - where the specifications make a cell a syntax error with static types, the refusal is its expected result. The
    comparisons evaluate three of the six operators per cell, every other cell the other three
  - 60,883 of 72,809 cells pass and 72 are pending (below). Unsupported: the
    predicates and string, byte and bit operators, the case mapping, string templates, `CONV`, `EXACT`, the numeric
    functions the compiler lacks, `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE`, inline declarations and field symbols
  - `value_literal.tsv` says what each valid declaration starts with (2026-11-28), and `conversion.tsv` has cells for
    two rules the runtime lacked. Done 2026-12-03: 65 `VALUE`
    start values that differ from a move of the literal (a number literal for `xstring`, 41 cells, twelve of which
    raised `CX_SY_CONVERSION_OVERFLOW`; zero in a decimal floating point type and in `f`; an empty literal for `d` and
    `t`; one time stamp), and 7 conversions (the last second of 9999-12-31 into `utclong`, `-0.0` and `-1E-400` into
    `f`) ([spec/conversion.md](spec/conversion.md), "The literal of VALUE"). The 797 cells of
    `template_options.tsv` whose options did not parse are unsupported like the other template cells since
    2026-11-29 (PR abaplint#4853, see step 4)
  - `test/contexts.test.ts` and `test/comparison_expr.test.ts` are gone: the runner runs every cell they ran
- predicates on the generic path (2026-11-29, [spec/comparison.md](spec/comparison.md), `runtime/go/abap/predicate.go`):
  `abap.IsInitial`, and `abap.Operate` for `CO`, `CN`, `CA`, `NA`, `CS`, `NS`, `CP`, `NP`, their `BYTE-` forms and
  `O`, `Z`, `M`, which sets `sy-fdpos` (`session.Sy.Fdpos`). Every cell of `comparison_predicate.tsv` and
  `comparison_predicate_random.tsv` passes, and those of `comparison_predicate_expr.tsv` and
  `special_comparison_expr.tsv` that say something about the generic path. A `CP` pattern ending in a `#` that
  escapes nothing matches nothing, as specified since 2026-11-29. `IN` is not implemented. The generic path now
  has 390 unsupported cells and 7 pending ones. End to end they wait for step 8
- string templates on the generic path (2026-11-29, [spec/templates.md](spec/templates.md),
  `runtime/go/abap/template.go` and `template_number.go`): `abap.Embed` and `abap.EmbedCalculated` give the text of an
  embedded expression without format options and with `WIDTH`, `ALIGN`, `PAD`, `CASE`, `SIGN`, `ZERO`, `DECIMALS`,
  `STYLE` and `EXPONENT`. Every cell of `template.tsv`, `template_options.tsv`, `template_numbers.tsv`,
  `calculation_contexts.tsv` and `case_upper.tsv` that says something about the generic path passes. So do those of
  `XSD` and `ALPHA` (`abap/template_text.go`) and of `&&` (`abap.Chain`), every cell of `special_template.tsv`, and
  those of `CURRENCY`, `NUMBER`, `DATE`, `TIME`, `TIMESTAMP` and `COUNTRY` (`template_session.tsv`,
  `abap/template_session.go`), which take the user settings, the customizing and the country of `SET COUNTRY` from the
  session. The generic path now has 5,982 unsupported cells and 7 pending ones. End to end the template cells wait for
  step 7, those with `EXPONENT` too since PR abaplint#4857 (arcanist123/abaplint#43); `template_session.tsv` also needs
  the end-to-end runner to start a program with a user setup (it does since 2026-12-06)
- special values (2026-11-28, [spec/special_values.md](spec/special_values.md), `runtime/go/abap/special.go`): a
  decimal floating point value holds the infinities and NaN (`form`), the runtime sets the sign of an `f` NaN, and
  conversions, arithmetic, comparisons, `DO` and subfields follow the specification; the compiler compares two
  statically typed `f` with `abap.CompareFloat`. The value an exception leaves is stored and the program goes on, so
  `SPECIAL_VALUE_NOT_SUPPORTED` and its exception to the guiding principle are gone. `WRITE` and `out->write( )` of
  `f` and decimal floating point numbers are refused instead, ahead of step 7. Since 2026-11-30 `MOD` of two decimal
  infinities raises `CX_SY_ARITHMETIC_OVERFLOW` and a special exponent of `ipow( )` is converted to `i` first
  (decision "Documentation enforced behaviour"), so every operation finishes
  - every cell of the four tables that the runtime runs passes on the generic path, and every one the compiler
    compiles passes end to end (2,577 of `special_calculation.tsv`, 817 of `special_comparison.tsv`, 3,877 of
    `special_comparison_expr.tsv`, 312 of `special_conversion.tsv`); the rest need the numeric functions, `CONV`,
    `EXACT`, string templates or `IS INITIAL`
- the arithmetic tests of abaplint/transpiler as end-to-end fixtures (2026-11-25, `test/transpiler/*.txt`, run by
  `test/transpiler.test.ts`, MIT, see `NOTICE`): the 157 ABAP snippets of `test/operators/arithmetics*.ts`,
  `mod.ts`, `test/types/*_operations.ts`, `integer8_calculation_type.ts` and `conversion_no_number.ts`, one
  fixture file per source file, each snippet under the name of its source test
  - rewritten to `ASSERT` form: what a snippet wrote is asserted instead, with the expected value worked out again
    for ABAP. Some differ from the source tests: `int8 / int8` into `f` and into `p LENGTH 8 DECIMALS 1` is 3.5,
    not 3, since the calculation type is that of the result field
  - six snippets move a literal that does not fit the type: `-1` into `x LENGTH 1`, `'abc'`, `'1E3'` and `'2.5'`
    into `i`, `int8` and `f`, `'x10'` as a key of an `n` component. Their fixtures move the literal through a text
    variable, so the conversion at run time is tested. ABAP is expected to give only a warning for the snippets as
    written (revised 2026-11-26; first taken for syntax errors), so they are valid code and are to run as written,
    with the same result as through the variable. Since 2026-12-06 five of them run as written; the key of the `n`
    component waits for internal tables, outside milestone 1, and none has the status "syntax error" any more
  - a snippet runs to its end (every `ASSERT` holds), or ends with the runtime error or exception its status line
    names (`int` overflow, `100 MOD 0`). 149 of 163 cases run end to end (2026-12-08; 79 before control flow, 93
    before `TRY`, 94 before the ABAP compiler, 118 on 2026-12-06); the other 14 wait for structures and internal
    tables (12) and field symbols (2), outside milestone 1. A waiting case runs as a todo, so it shows once it passes
  - three snippets expected other values than the specifications give, and their expected values are those of the
    specifications now (2026-12-08): `log( 0 )` raises `CX_SY_ARG_OUT_OF_DOMAIN`, as for every argument outside the
    definition range ([spec/calculation.md](spec/calculation.md)), and `DECIMALS` on an `f` takes at most 16 decimal
    places and appends zeros after the 17 digits of the `f` (`1E16` with `DECIMALS = 2` is `10000000000000000.00`,
    [spec/templates.md](spec/templates.md)). No other compiled snippet gave a value other than the expected one
- leaving the processing block (2026-11-26, `src/lower_block.ts`, `test/control_flow.test.ts`): `RETURN` anywhere,
  and outside a loop `EXIT` and `CHECK <condition>`. In a method the method ends; in a report the list is still
  written
  - a report can have several `START-OF-SELECTION` blocks, the statements before the first one being a block of
    their own. They run in order and each starts a new line of the list (before, they ran as one block, without that
    line break). A `CHECK` outside a loop whose condition is false leaves its block only, so the next one runs;
    `RETURN` and `EXIT` skip the blocks still to run. The same difference is expected to matter for
    `END-OF-SELECTION` once it is compiled: per the keyword documentation, no further reporting event is raised
    after `RETURN` or `EXIT`, while `CHECK` ends the block in the regular way
  - refused: `CONTINUE` outside a loop (a syntax error), `RETURN` with an operand (functional methods are not
    compiled), `EXIT` with an addition, `CHECK` without a condition
- `TRY … CATCH … CLEANUP … ENDTRY` and `RETRY` (2026-11-26, `abap.Session.Try` in `runtime/go/abap/try.go`,
  `test/try.test.ts`): a `CATCH` clause catches the classes it names and their subclasses, the first matching clause
  wins. As ABAP decides it where the exception is raised, an exception no `TRY` catches ends the program without
  running any `CLEANUP` block; one caught further out runs the `CLEANUP` blocks of the `TRY`s it leaves, innermost
  first, before the `CATCH` block. An exception raised in a `CATCH` block goes to the `TRY`s further out (its own
  `CLEANUP` does not run), and one that leaves a `CLEANUP` block ends the program. `sy-index` is set back when an
  exception or `RETRY` leaves a loop. `EXIT`, `CONTINUE` and `CHECK` leave a `TRY` for a loop around it, and
  `RETURN`, `EXIT` and `CHECK` outside a loop for the end of the processing block, without running a `CLEANUP` block
  - the target after an exception: `=` and `result = expression` store the value the exception leaves (see "The
    target after an exception" in [spec/conversion.md](spec/conversion.md)) before raising it; 171 cells of results
    of every calculation type that do not fit integer, `p`, `n`, `c`, `f` and `decfloat16` result fields run end
    to end (`test/result_field.test.ts`). An `int8` result keeps an `i` result field, unlike the conversion of an
    `int8` data object
  - the exception classes the runtime raises are global classes of the built-in library (`lib/`), with their
    superclasses up to `CX_ROOT`; a `CATCH` of another class is refused as unknown
  - refused: `CATCH … INTO` and `CLEANUP INTO` (object references are not compiled), `CATCH BEFORE UNWIND`, and,
    as ABAP syntax errors reported by abaplint, `RETURN`, `EXIT`, `CONTINUE` and `CHECK` leaving a `CLEANUP` block,
    `RETRY` outside a `CATCH` block and a `CATCH` of a class not derived from `CX_ROOT`; constants and built-in data
    objects (`abap_true`) as operands
  - a `TRY` without `CATCH` or `CLEANUP` is expected to give only a warning, so it compiles (2026-11-26, before it
    was refused)
- built-in functions as comparison operands (2026-11-26, `src/lower_cond.ts`, `runtime/go/abap/function.go`,
  `test/function_operand.test.ts`): `abs( )`, `sqrt( )` and `strlen( )` of a single data object are values with the
  type of their result, compared as data objects are
  ([spec/comparison.md](spec/comparison.md), "Built-in functions as operands"), and evaluated only when their
  comparison is (`abap.ValueOf`). `ipow( )`, a function of an expression and a function with an arithmetic expression
  on the other side are calculated with the comparison
  - abaplint 2.120.120 rejected a `d` compared by `=` or `<>` with `abs( )` or `strlen( )` (`abs( d ) = d`), which
    ABAP is expected to accept; fixed in 2.120.121 (abaplint#4726, [abaplint_roadmap.md](abaplint_roadmap.md))
- `CASE` and `DO … TIMES` with expressions and built-in functions (2026-11-26, `src/lower_cond.ts`,
  `src/lower_block.ts`, `test/case_do.test.ts`)
  - `DO n TIMES` calculates an arithmetic expression or a built-in function once, as for an `i` result field, with the
    exceptions of that assignment
  - the operand of `CASE` is evaluated first, also when only `WHEN OTHERS` follows (before, a subfield was not
    checked then). An arithmetic expression is calculated in the calculation type of its own operands
    (`abap.CaseValue`) and compared as a data object ([spec/comparison.md](spec/comparison.md), "CASE")
  - a `WHEN` value is a data object or `abs( )`, `sqrt( )` or `strlen( )` of one, evaluated only when it is compared
  - a `p` result in a `string` whose rounding carries into one more digit now keeps 31 digits
  - refused: a `utclong` value against the number an expression gives. Syntax errors in these statements are left to
    abaplint ([abaplint_roadmap.md](abaplint_roadmap.md))
- syntax checks removed from the compiler (2026-11-26 and 2026-11-27) where abaplint reports the case; the others
  move to layer 2 (see "Next"), and are listed in [abaplint_roadmap.md](abaplint_roadmap.md), "Syntax checks to move
  out of the compiler"
- parentheses around a single data object (2026-11-26): `( c )` is the data object `c`, not an arithmetic
  expression, in moves and comparisons. Before, it was calculated, so `n = ( c )` and `( c ) = i` could give another
  result, and `( c ) = c2` was refused
- number literals beyond `i` (2026-11-26, `src/lower_common.ts`, `test/build.test.ts`): a `p` of length 8 for up to
  15 digits, leading zeros not counted, and of length 16 above (abaplint#4736). Before, every one had length 16, so
  `WRITE` of such a literal of up to 15 digits took 32 characters instead of 16

- `CASE` in a program outside classes without any `WHEN`, or with statements before the first one (2026-11-27,
  `src/lower_block.ts`, `test/control_flow.test.ts`; before it was refused): ABAP is expected to give only a warning
  there. The statements run after the operand is evaluated and before it is compared; what they can change in it is in
  [spec/comparison.md](spec/comparison.md), "CASE". In classes both are syntax errors, which abaplint reports
  (abaplint#4744, PR abaplint#4784, in 2.120.123)

Next (the order is that of the milestone's steps above; this list keeps the details of each item):
- [x] **layer 2 of the syntax check, `src/check/`** (priority set 2026-11-27, done in step 1; no new checks since
  2026-11-29, "Valid input is assumed" in [aot_for_abap.md](aot_for_abap.md)). The design is
  [aot_for_abap.md](aot_for_abap.md), "The syntax check in two layers", the rules are
  [abaplint_roadmap.md](abaplint_roadmap.md), "Two layers"
  - [x] the pass (2026-11-28): `check(registry, layer1): Issue[]` in `src/check/index.ts`, called in `src/load.ts`
    right after `validate()`, so every finding of both layers is reported before any lowering. It takes the scopes
    from the same syntax run as `src/validation.ts` and `src/lower_common.ts` (abaplint caches it on the object),
    uses only abaplint's public API, and reports in abaplint's `Issue` format, with a key per check. An object with
    a finding of layer 1 is left out, as abaplint stops typing it at its first error. One file per group of checks,
    one test file per check file in `test/check/`, run without Go (`syntaxCheck` in `test/harness.ts`)
  - [x] the lowering's six syntax checks (2026-11-28). Three moved: `CONTINUE` outside a loop
    (since 2.120.127 abaplint's finding), static bounds outside an `n`, `d` or `t` field, constants and components of structures
    included (`src/check/substring.ts`), and a number literal of more than 31 digits, where leading zeros now count
    as they are expected to (`src/check/literals.ts`). Three went, as 2.120.123 reports every form the lowering
    checked (abaplint#4828, #4829): a `utclong` in a calculation, a subfield of a `utclong` and a static length of
    0; their tests expect abaplint's finding. The lowering refused the valid `u(*)` as a syntax error; it now
    refuses it as not compiled yet. The lowering has no syntax check left
  - [x] first, in abaplint: the syntax check skipped `COMPUTE` (no handler), so valid code in it was not typed.
    Fixed upstream by PR abaplint#4844, in 2.120.125, the pin since 2026-11-28; the compiler still refuses
    `COMPUTE` until it compiles it
  - then, what the compiler needs of layer 2 today, in this order:
    - [x] a subfield of a numeric type (2026-11-28, `src/lower_common.ts`, `test/substring.test.ts`): `i+0`, `i(4)`,
      `p(5)` and the like are valid ABAP (abaplint#4830, in 2.120.123) and gave Go that does not build. The lowering
      now refuses them as not compiled yet, as it does `u(*)`
    - [x] a `VALUE` literal that does not convert to its field's type (2026-11-28, `src/check/value.ts` and
      `convertible.ts`, `test/check/value.test.ts`; arcanist123/abaplint#60, open): `DATA x TYPE i VALUE 3000000000.` or
      a `b` of `VALUE 300` was built and failed at run time. The rule and its types, which also cover the ranges of `b`
      and `s`, are in [spec/conversion.md](spec/conversion.md), "The literal of VALUE", with 3,637 cells
      (`value_literal.tsv`). A move of such a literal (`b = 300.`) stays valid and a run-time error. The cells found
      that the runtime did not finish a conversion of a text with an exponent far beyond a decimal floating point number
      (`'1E99999999999'`): fixed. Left: a constant named after `VALUE`, with `CONSTANTS` in step 6
    - [x] the Unicode flag (2026-11-28): the compiler did not read `UCCHECK`, so a program without it was compiled as
      Unicode. The scope pass refuses it now (below)
  - [x] the ports of the waiting PRs on the abaplint fork and of the abaplint PRs that only add checks (listed in
    [abaplint_roadmap.md](abaplint_roadmap.md), "Invalid syntax to fix, without a check in the compiler"), those
    milestone 1 needed (decided 2026-11-28, done in step 1), each leaving the abaplint patch as its port landed:
    abaplint#4739 (`RETRY`), #4741 (comparison types) and #4761, and fork #1 to #3 (`CASE`, `WHEN` and parentheses
    in comparisons). Fork #4 to #6 (string and byte operators) are not ported since 2026-11-29. abaplint#4635 (a
    `READ-ONLY` attribute written from outside its class) waits until classes are compiled; it was closed upstream
    on 2026-11-29 for the open pull request limit, and is out of the patch. #4761 is closed too; #4741 is merged and in
    2.120.126, so its port is gone (2026-11-29). #4895, in the patch, reports an arithmetic expression after `WHEN`,
    so that part of the port of #4761 is gone too (2026-11-30)
  - [x] the non-Unicode-only forms in a Unicode program (2026-11-28, `src/check/additions.ts`,
    `string_operands.ts`, `structure_offset.ts`): missing additions of `OPEN DATASET` and `DESCRIBE`, operands of
    string and byte statements that are not character-like or byte-like, offsets and lengths on structures. What is
    left, and where it belongs, is in [abaplint_roadmap.md](abaplint_roadmap.md), "Non-Unicode-only syntax";
    refusing a program without the flag is the scope pass, below
  - `b` and `s`: the size, value range and overflow of `INT1` and `INT2`, once abaplint gives the size on the type
    (abaplint#4631, in the patch); the overflow at run time belongs to the lowering, the static range checks here (of
    `VALUE`, done)
  - macros (not part of milestone 1, 2026-11-28): map each expanded token back to its absolute position, in the
    `DEFINE` body or in an argument at the call, by rebuilding the text abaplint lexes for the expansion; a test fails
    if abaplint changes how it expands
  - a layer 2 check goes once an abaplint release reports its case in every form; its tests then expect abaplint's
    finding
  - not syntax checks: the scope pass (next item), and in the lowering the refusals of valid code not compiled yet, a `utclong` after
    `WHEN` against a calculated `CASE` operand (`caseValue` in `src/lower_cond.ts`). A subfield of a numeric type is
    compiled as the field since 2026-12-01 where it is the whole field, see step 4
- [ ] **the scope pass, `src/scope/`**: valid ABAP that abap2go does not compile by design, reported before the
  lowering under its own heading (decided 2026-11-28, [aot_for_abap.md](aot_for_abap.md), "Four kinds of refusal")
  - [x] the pass (2026-11-28): `scope()` in `src/scope/index.ts`, called in `src/load.ts` after layer 2. The
    findings of the abaplint rules in `SCOPE_RULES` move there from layer 1, so they no longer keep layer 2 from
    checking the object. The test harness `syntaxCheck` returns the findings of both headings
  - [x] statements with more than one meaning (2026-11-28, [abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md),
    "Rule for now"): every `ambiguous_statement` finding, also where the name would decide (`test/scope/ambiguous.test.ts`)
  - [x] the Unicode flag and fixed-point arithmetic (2026-11-28, `src/scope/attributes.ts`,
    `test/scope/attributes.test.ts`): read from the XML of each program, function group, class and interface; an object
    whose XML lacks the flag (`unicode_flag`) or `FIXPT` (`fixed_point_arithmetic`) is refused, one without an XML file
    is taken to have both ([abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md), "Program attributes"). The
    exception classes of `lib/` had no `FIXPT` and have it now
  - an object that defines the same macro name more than once (not part of milestone 1, 2026-11-28; until then every
    call expands the first definition, as abaplint does)
  - the restrictions of AOT compilation the lowering refuses today (code named dynamically, `CASTING`, ...), as they
    come up
- [x] the lowering's refusals (2026-11-28, `src/errors.ts`, `test/not_compiled.test.ts`): every "not compiled yet"
  finding is collected and reported at once (`NotCompiled`), and internal errors (a case the checks rule out, such as
  "malformed arithmetic expression") have their own error class, `InternalError`, which ends the build at once
  ([aot_for_abap.md](aot_for_abap.md), "Four kinds of refusal")
  - looked at after a finding: the other statements and blocks, the parts of a control structure, the operands of a
    logical expression, a comparison, a move and an arithmetic expression, function arguments, subfield bounds, and
    the blocks inside a structure that is not compiled (`LOOP`, `FORM`, the methods of a local class)
  - not looked at: the rest of a statement that is not compiled, and what follows an operator that is not compiled.
    A variable of a type that is not compiled is reported at every use. A root that cannot be one (not an executable
    program, a class without `IF_OO_ADT_CLASSRUN`) is reported alone
- [ ] control flow, the rest: `IS INITIAL`, `IN` and the string, byte and bit operators with `sy-fdpos`
  ([spec/comparison.md](spec/comparison.md), "Predicate expressions and comparison operators"; `IN` once ranges
  tables are compiled), their cells run by the tests; the other predicates once the comparison table has them;
  `CONV`, `boolc( )`, `xsdbool( )`, `utclong_current( )` and `abap_true` as operands of comparisons and `CASE`
- [ ] static operands resolved at build time (decided 2026-11-25, [aot_for_abap.md](aot_for_abap.md), "Static
  operands: the cell is chosen at build time, after control flow is compiled"), **after `ASSERT` and control flow
  above**: each conversion cell a Go function that `abap.Convert` dispatches to and the compiler calls directly; the
  calculation type fixed at build time, `i`, `int8` and `f` as native Go operations with overflow checks, `p` and
  `decfloat34` as direct calls; comparison types chosen at build time; every TSV cell run on both paths
  - a literal that does not convert to its static target, moved by `=` (`i = 'abc'.`), is expected to give only a
    warning: valid code, whose conversion fails at run time as for a variable. Such a move already compiles and
    raises when it runs, and stays so when its cell is chosen at build time; the "as written" transpiler fixtures
    are its test cases. Only the literal of a `VALUE` addition that would raise is a syntax error, reported by
    layer 2 (see the first item)
  - their status lines say "syntax error" no more (2026-12-06): five run as written, the sixth waits for internal
    tables, outside milestone 1
- [ ] the rest of `calculation_contexts.tsv` as its statements are compiled: inline declarations, templates, `CONV`,
  `EXACT`, `ADD` and the others, the result field after an exception (with `TRY`). The expression parser of
  `calculation_test.go` still attaches a leading `-` to its operand; fix it if it is to run these cells too
- [ ] arithmetic beyond `result = expression`: inline declarations (`DATA(r) = …`, the declared type of
  [spec/calculation.md](spec/calculation.md)), `EXACT` and `CONV`, expressions as operands of `out->write( )` and
  embedded in string templates
- [x] string templates (`|…{ x }…|`) as a source of moves, `WRITE` and `out->write( )`, with the rules of the
  output formatting table (under "Critical path"): the format options first that replace the `WRITE` formats
  (`NUMBER`, `DATE`, `TIME` with `USER` and `ENVIRONMENT`, `ALPHA`, `DECIMALS`, `CURRENCY`, `WIDTH`, `ALIGN`). The
  format options of embedded data objects are compiled since 2026-12-06, all of them, and `WRITE` of a template
  since 2026-12-07 (step 7)
- [x] `WRITE` of strings only (decided 2026-11-27, see "Purpose"). Done 2026-11-29, ahead of string templates:
  `WRITE` of anything but a text literal or a variable of type `string` is refused at build time
  (`src/lower_report.ts`), and `abap.Format`, its rule table and its specification are gone. Until templates are
  compiled, a program writes other values after moving them into a `string`; since 2026-12-07 it writes
  `|{ x }|`
- [x] the customizing sections of the user setup file (decided 2026-11-29, [spec/user_setup.md](spec/user_setup.md)),
  before the step 4 round of the options that read the session (`CURRENCY`, `NUMBER`, `DATE`, `TIME`, `TIMESTAMP`,
  `TIMEZONE`, `COUNTRY`): the runtime reads `currencies` and `countries` (`runtime/go/abap/settings.go`), validates
  them and rejects an unknown field, holds them in the session and passes them to the template code as a parameter,
  never as a global; a currency that is not in the file has two decimals; the runtime ships no tables of its own.
  `timeZones` followed with `TIMEZONE` (2026-11-30). Go tests of the parsing and of the errors (exit
  code 2); the cells of the round run with setups of invented keys. Done 2026-11-29: `abap.Embed` and
  `abap.EmbedCalculated` take the session
- [ ] `out->write( )` of structures and tables (open-steamgate's format: a structure as one
  `field: value, field: value` line, a table as a header row and tab-separated rows)
- [ ] the cells of `conversion_target.tsv` and `conversion_edges.tsv` end to end through `TRY … CATCH`, as the
  result-field grid of `test/result_field.test.ts` runs; `CATCH … INTO` once object references are compiled
- [x] CI (2026-11-28): Node and Go, `npm test`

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

Done:
- the conversion table, [spec/conversion.md](spec/conversion.md): the 16 × 16 matrix, a rule per cell with its
  exceptions and its keyword documentation section, all kinds including c, string, x, xstring, d, t and utclong,
  and 11,716 test cases (`runtime/go/abap/testdata/conversion*.tsv`), each one a snippet
- the calculation type table, [spec/calculation.md](spec/calculation.md) (2026-11-24): which type an arithmetic
  expression calculates in (operands and result field, `**`, functions, generic operands, inline declarations),
  the rules of `+ - * / DIV MOD **` and `ipow( )` in `i`, `int8`, `p` (31, then 63 significant digits), `f` and
  `decfloat34` (scale, signed zeros), division by zero, the overflow classes, the result moved into its target
  (a `p` result into `c` and `string`, with the scale of an exact `p` product and of `ipow( )`), assignment
  operators and `EXACT`; 3,648 test cases (`runtime/go/abap/testdata/calculation.tsv`). Open: `COLLECT`, method and
  function module parameters
- the comparison table, [spec/comparison.md](spec/comparison.md) (2026-11-24): the comparison type of every pair of
  elementary kinds, the rules per comparison type (text rounded to an integer and compared without a range, text in
  `p` rounded to its decimals, `f` through its 17-digit form against `decfloat34`, padding and prefixes, the length
  rules of `d` and `t` against text), the conversion errors that end the program (`CONVT_NO_NUMBER`,
  `CONVT_OVERFLOW`, `CONVT_NO_DATETIME`, `COMPARE_NOT_SUPPORTED`), arithmetic expressions as operands (one calculation
  type for both sides, also the comparison type), `NOT`/`AND`/`OR`/`EQUIV` with left-to-right short-circuit
  evaluation, literals and the syntax errors; 26,256 cells (`comparison.tsv`, the grid and cells on `d` and `t`
  against `string`), 3,000 held-out random cells (`comparison_random.tsv`) and 404 logical-expression cells
  (`comparison_expr.tsv`). Implemented in the runtime as `abap.Compare` (`compare.go`), which passes the grid and the
  held-out cells
- precedence and overflow in the calculation type table (2026-11-24): `**` binds before the sign, the sign before
  `* / DIV MOD`, a negative literal is one operand; overflow raises the same exception in assignments, assignment
  operators, `ADD`/`SUBTRACT`/`MULTIPLY`/`DIVIDE`, `CONV`/`EXACT` (whose type takes part in the calculation type),
  embedded expressions of string templates (operands only) and comparisons, and an arithmetic exception leaves the
  result field unchanged; 699 cells (`calculation_contexts.tsv`), 380 of them checked against a precedence model
- the target after an exception (2026-11-25), [spec/conversion.md](spec/conversion.md), "The target after an
  exception": `CX_SY_CONVERSION_OVERFLOW` and `CX_SY_CONVERSION_NO_NUMBER` leave a value in some targets (the lower
  bytes of an integer in b, s and, from int8, i; the sign or 0 from text; the number prefix, `±Inf` or NaN in f;
  the fitted text of a decfloat in n), every other cell keeps its target. 2,217 cells over all sources and targets
  (`conversion_target.tsv`) and 2,102 more cells at the edges of the integer, p and n targets
  (`conversion_edges.tsv`); `abap.Convert` and `abap.Calculate` return the value with the exception
- special values, [spec/special_values.md](spec/special_values.md) (2026-11-27): what the conversions, arithmetic,
  functions, comparisons, string templates, `CASE`, `DO` and subfields do with an `f` holding `+Inf`, `-Inf` or NaN
  and a decimal floating point number holding an infinity or a NaN; 8,407 cells (`special_*.tsv`, specified, not
  implemented; run by the Go tests as far as the runtime can). Open: `SORT` and table statements, parameters, Open
  SQL, `out->write( )`, the other built-in functions. The implementation is under "The compiler", "Next"

What the tables have to settle, by example: the issues raised in abaplint/transpiler from #2019 on are one-off
findings of exactly these rules. Of 73, 57 fall inside the four tables or the structure rules (conversion 17,
calculation type and precision 11, overflow and range 8, structure moves 7, comparison 6, output formatting 6,
precedence 2). The tables are to settle such cases systematically, as grids of cells (every operator, kind, boundary
value and context), not one issue at a time; the snippets of those issues and PRs are a source of cells, and a cell
whose expected behaviour contradicts a spec is reopened there.

- predicates and operators of the comparison table (2026-11-27), [spec/comparison.md](spec/comparison.md),
  "Predicate expressions and comparison operators": `IS INITIAL`, the string operators with their `CP` patterns,
  case mapping and `sy-fdpos`, the byte and bit operators, and `IN` with the order in which the rows of a ranges
  table are evaluated; 1,703 cells (`comparison_predicate.tsv`), 596 of `IN` (`comparison_in.tsv`), 4,779 held-out
  random cells, 114 logical expressions with static types and the case mapping (`case_upper.tsv`). Specified, not
  implemented; the Go tests read them as unsupported, those of `IN` apart. A numeric built-in function as the right
  operand of an operator is refused at build time as out of scope since 2026-12-04

Next:
- [ ] the rest of the comparison table: `IS ASSIGNED`, `IS BOUND`, `IS SUPPLIED`, `IS INSTANCE OF` and the predicate
  functions, structures, internal tables and references, and the comparisons inside statements
  (`READ TABLE … WITH KEY`, table keys, `SORT … AS TEXT`, `DELETE ADJACENT DUPLICATES`)
- [ ] structure rules of the conversion table: `MOVE-CORRESPONDING`, `CORRESPONDING`; flat structures with
  non-matching fragment views are refused at build time for now (decision "Storage", 2026-11-25), like every
  operation that depends on ABAP's memory layout
- [ ] the rest of the output formatting table: string templates (`|{ x }|`, with their own rules, including the
  styles for decfloat), with their format options. The `WRITE` additions (`DECIMALS`, `NO-GROUPING`, date masks,
  `CURRENCY`, …), `WRITE … TO` and `DESCRIBE … OUTPUT-LENGTH` are out of scope (2026-11-27, see "Purpose")
- [ ] the rest of the calculation type table: `COLLECT`, arithmetic expressions as actual parameters, the other
  built-in numeric functions
- [x] apply the decision "Documentation enforced behaviour" (2026-11-30, [aot_for_abap.md](aot_for_abap.md)) to
  the specs, their cells and the runtime: `ALPHA` with a value that names no format, `WIDTH` below the minimum
  length, `DECIMALS` below 0 and above 14, the text of a `p` with `DECIMALS` and the thousands separators of a `p`,
  `EXPONENT` out of range and on an `f`, `MOD` with infinite operands and the exponent of `ipow( )`. Done
  2026-11-30; `noEnd` is gone, as every operation finishes. `INSERT LINES OF` into a sorted table with a non-unique
  key waits for internal tables
- [x] the three cases added to the decision on 2026-11-30: `DECIMALS` below 0 and above 6144 on an `f` and a decimal
  floating point number, `DECIMALS` on an `f` with at most 16 decimal places (in every notation, `CURRENCY` on an `f`
  too), and an `f` NaN converted to an integer type. Done 2026-11-30, with the cells of `template_numbers.tsv`,
  `template_session.tsv`, `calculation_contexts.tsv` and `special_*.tsv`
- [x] the length of an `ALPHA` result assigned to a fixed-length target (2026-11-30,
  [spec/templates.md](spec/templates.md), "`ALPHA`"): 782 cells (`template_alpha_target.tsv`), and the runtime takes
  the length from the compiler (`abap.OptionTargetLength`). The compiler passes it since step 7, to a subfield too
  (2026-12-07)


## Data-dependent differences

Found in the review of 2026-11-25 ([aot_for_abap.md](aot_for_abap.md), "Data-dependent differences"): behaviour
that depends on data or the run-time environment, so the build cannot refuse it. Each is a bug under the guiding
principle until fixed, made a static input or listed as an exception. Text as UTF-16 (under "Next" above) was the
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
  first, elementary types always exact. `SORT` without `STABLE` uses the fastest sort, and `DELETE ADJACENT
  DUPLICATES` follows its order
- [ ] after the MVP: a test-build flag that shuffles the order of equal keys after `SORT` without `STABLE`, so
  programs that depend on it fail their tests
- [ ] after the MVP: a build warning for `SORT … BY a` followed by `DELETE ADJACENT DUPLICATES … COMPARING a` when
  fields other than `a` are read afterwards
- [x] `DO n TIMES` with a data object beyond the range of `i`: ABAP is expected to differ by type, a runtime error
  for `int8`, `p` and text, while an `f` or a decimal floating point number raises nothing and the passes do not
  follow from the value. Done 2026-12-04: made a runtime error for every type, as the places of `SHIFT`
  ([spec/special_values.md](spec/special_values.md), "Other statements"). Offsets and lengths of subfields are
  settled (2026-12-01, [spec/substring.md](spec/substring.md), "Offset and length operands")
- [ ] `READ TABLE … BINARY SEARCH` on a table not sorted by the search key: decided by the same rule when it is
  compiled. With duplicates in a correctly sorted table the keyword documentation specifies the first hit (lowest
  line number), so that case is exact, not open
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
