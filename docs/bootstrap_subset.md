# The bootstrap subset

**Set 2026-12-04**, step 1 of "The self-hosted compiler" in [compiler_roadmap.md](compiler_roadmap.md). This is the
ABAP that the source of the compiler written in ABAP may use. The compiler is written in this subset, ran on the
open-abap transpiler until abap2go compiled it, and compiles itself since 2026-12-06 (below, "The seed"). abap2go has to compile the subset and
nothing more before the fixed point, so every item below costs work in the runtime, the dump and the compiler, and
the list is kept as short as the compiler's code allows.

Rules:
- The compiler's source uses nothing that is not listed here. Code that would need more is written with what is
  listed, unless that costs clearly more than the feature; then the feature is added here first, with its cells,
  and only then used.
- Each item names the cells it needs: rows of the tables in `runtime/go/abap/testdata` that exist, or the cells
  written for it. Only those cells were new work before the fixed point (priority 2 of the roadmap).
- The subset is valid ABAP: the source passes abaplint (the frontend). The seed compiles nothing beyond the subset,
  so a feature is added here, and to the compiler, before the source uses it (below, "The seed").
- Nothing here changes milestone 1: the subset is compiled on the generic path, as everything is since 2026-12-04.

## The shape of the compiler

**A function of the dump.** The compiler takes the dump's files as text and returns the Go source as text. It reads
and writes no file, takes no time or date, and keeps no state between calls. Text crosses the boundary as ABAP
`string`. Who reads the files and calls it:
- The report `ZABAP2G_MAIN` (below, "The entry point"): an ordinary ABAP root, compiled like any other, so abap2go
  needs no kind of root that ABAP does not have.
- Until 2026-12-06, on the transpiler, a Node script that called `ZABAP2G_COMPILER=>COMPILE` directly.

**Global classes with static methods.** The source is a few global classes (`CLAS`) with `CLASS-METHODS` only, in a
`PUBLIC SECTION` and a `PRIVATE SECTION`, one exception class and the report `ZABAP2G_MAIN`. The compiler is one
public static method:

```abap
CLASS-METHODS compile
  IMPORTING files       TYPE ty_files      " the dump: name and text of each .tsv file
            root        TYPE string        " the root to compile, upper case
            cells       TYPE abap_bool     " the runner of the rule table cells (EmitOptions.cells today)
  RETURNING VALUE(go)   TYPE string.       " cmd/<root>/main.go
```

Global classes rather than a report with local classes (the "likely start" of the roadmap): the transpiler's host
called a static method of a global class directly, and the report stays a few lines around that call.

**The entry point (decided 2026-12-05).** A static method cannot be called from outside an ABAP system, so the
compiled compiler is not a static method a host calls but the report `ZABAP2G_MAIN`, which reads its input and
writes its output as files with the dataset statements (below, "Statements"). In its working directory it:
1. reads `compile.tsv`, in the form of a dump file with the columns `root` and `cells` and one row: the root to
   compile, upper case, and `X` or nothing for the runner of the cells;
2. reads each file of the dump ([dump_format.md](dump_format.md)) under its fixed name, `objects.tsv`,
   `tokens.tsv` and so on, line by line, and joins the lines with `|\n|` into the text `COMPILE` takes (the reading
   of the dump gives the same tables with or without a line feed at the end of a file);
3. calls `ZABAP2G_COMPILER=>COMPILE` and writes the Go source to `main.go`, or, when the compiler refuses the root,
   the text of the exception to `refused.txt`.

The names are fixed in the report: no `PARAMETERS`, no selection screen, no folders in a name. Whoever runs the
compiled report (`abap2go build`, the checks of the fixed point) writes `compile.tsv` next to the dump, runs it in
that folder and takes `main.go` or `refused.txt` from there (`src/abap_compiler.ts`). `refused.txt` means that the
compiler raised its exception. Any other exception, and every runtime error, ends the program as a runtime error
does (the runtime's exit code 1).

Nothing here depends on the platform: every file is opened `IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED`, so the
end of a line is a line feed alone on Windows as on Unix (per the keyword documentation, only the default, without
`WITH … LINEFEED`, follows the operating system and a profile parameter), and a relative name without folders means
the same everywhere. The dump and Go source both use line feeds already.

The report is the only place that catches: `TRY. … CATCH zabap2g_cx_compiler INTO cx. … ENDTRY.` with
`DATA cx TYPE REF TO zabap2g_cx_compiler` and `cx->text` as a source. That one object reference, to the exception
class only, is the only reference of the subset.

**The seed (decided 2026-12-06).** The compiler is built from the Go source it writes for itself, kept in
`compiler/seed/main.go`: a module of its own (`compiler/seed/go.mod`) that uses the runtime in `runtime/go`. Building
the compiler takes the Go toolchain only: `npm run build:seed`, part of `npm run build`, builds the seed into
`build/seed`, and `abap2go build` runs that binary. No binary is kept, and the transpiler is gone. Generated Go
rather than a binary: it is the same on every platform, and a change of it is a diff that can be read.
- **The fixed point** is the check of `test/self_hosting.test.ts`: the seed binary compiles the compiler's source
  into the seed, byte for byte. The binary of that Go is then the seed binary itself, so every later stage writes the
  seed again.
- **A change of the compiler's source** comes with the seed it gives: `npm run seed` compiles the source with the
  seed binary, writes the seed, builds it again and repeats until the seed writes itself. A change of how the
  compiler writes Go takes two rounds, as the first still writes the Go of the old compiler.
- **A feature the source is to use** first goes into the compiler, written without it, with a new seed; only a
  later change of the source uses it, as the seed refuses what it does not compile yet.

**No state.** No `CLASS-DATA`, no instances other than the exception, no `STATICS`. What the TypeScript compiler
keeps in module variables (the counters of labels and temporaries, the targets of `EXIT`) is a structure passed
down as a `CHANGING` parameter. Why: per-session state is an open point of the roadmap ("Data-dependent
differences"), and a compiler without it is a function that the host can call any number of times.

**Trees as flat tables.** The CST of the dump and the compiler's IR are internal tables whose rows link by id, as
the dump does: no references, no tables in the rows of a table, no recursive types. The tree is walked by recursive
static methods. A structure holds the tables of one tree (the dump, the IR) as its components, so that one parameter
passes them all.

**Text literals in the Go source (decided 2026-12-04).** The runtime holds text as UTF-16 code units, big-endian,
in a Go `string` (`runtime/go/abap/text.go`). The TypeScript emitter wrote a text literal directly in that form,
byte by byte (`goText` in `src/emit_go.ts`, deleted on 2026-12-05), which needs the code unit of each character.
The subset has no way to get it: ABAP has no function for it, and the ways around (`cl_abap_conv_codepage` and an
`xstring`, or a lookup table) would bring far more into the subset than this one detail is worth. So the Go source
holds text literals in UTF-8, and the runtime converts them:
- Each distinct text literal of a program is a package-level variable, `var litN = abap.FromUTF8("…")`, converted
  once at start-up; an expression names the variable, so a literal in a loop is not converted on every pass.
- The literal is a Go string literal in UTF-8 with only `\` (first), `"`, line feed, carriage return and tab escaped,
  as `\\`, `\"`, `\n`, `\r` and `\t`: five `replace( … occ = 0 )` with the template escapes of the subset. The
  host writes the Go source as UTF-8, so characters outside the Basic Multilingual Plane come through whole.
- The length of a `c` literal stays its number of UTF-16 code units: `strlen( )` counts those on the transpiler and
  in the runtime, as `length` does in TypeScript.
- Go does not accept U+0000 and U+FEFF in a source file, and the compiler cannot find them without code units. The
  frontend refuses a text literal, or the literal text of a string template, that holds either: the scope rule
  `literal_text` (`src/scope/literal_text.ts`), which goes when the subset can name the code unit of a character.
- The TypeScript emitter writes the same form (since 2026-12-04), so both compilers write the same Go: the
  variables are `lit1`, `lit2`, ... in the order of first use, declared in one `var ( … )` block after the import.

## Types

| Type | Use | Not in the subset |
|---|---|---|
| `string` | all text | `c` of any other length, `n`, `x`, `xstring`, `d`, `t` |
| `i` | ids, counts, positions, offsets | `int8`, `b`, `s`, `p`, `f`, decfloat, `utclong` |
| `abap_bool` | flags, with `abap_true` and `abap_false`, declared by each object itself (below) | `c LENGTH 1` declared otherwise, `xsdbool( )`, `boolc( )`, those of the type pool `ABAP` |
| structure | `TYPES BEGIN OF … END OF`, components of the three types above, or of a table type below (added 2026-12-05) | nested structures, `INCLUDE TYPE` |
| standard table | `TYPE STANDARD TABLE OF … WITH EMPTY KEY`, line `string` or a structure without table components | `WITH DEFAULT KEY`, a key of its own |
| sorted table | `TYPE SORTED TABLE OF … WITH UNIQUE KEY …` or `WITH NON-UNIQUE KEY …`, line a structure without table components, key components of type `string` or `i` | hashed tables, secondary keys, `table_line` as key |

Every data object has one of these types, declared in the classes' own `TYPES`: no DDIC types (`string_table`
included) and no generic types (`any`, `data`, `clike`, `csequence`, `STANDARD TABLE`) in parameters. Not in the
subset: references other than `cx` of the report (above, "The entry point"), field symbols, data references, enumerations, `LIKE`, ranges tables.

**`abap_bool` is declared, not taken from the type pool (decided 2026-12-06).** Every report starts, right after
`REPORT`, and every class's `PUBLIC SECTION` starts with the same three declarations, which hide those of the type
pool `ABAP`:

```abap
TYPES abap_bool TYPE c LENGTH 1.
CONSTANTS abap_true TYPE abap_bool VALUE `X`.
CONSTANTS abap_false TYPE abap_bool VALUE ` `.
```

So the compiler needs nothing of its own for flags: the type is a `c LENGTH 1` of `TYPES`, the constants are
`CONSTANTS` with a string literal, which the compiler turns into a text field literal of the constant's length,
filled up with blanks as the conversion from `string` to `c` does, and `VALUE abap_true` starts a variable with
the constant's value. The flags of two objects are of two types of equal technical properties, so a flag is passed
to a parameter typed with the `abap_bool` of another class. The cell programs of the rule tables start with the
same lines. The compiler's own source does not use the built-in constants `abap_true` and `abap_false`; the
compiler compiles them for other programs since 2026-12-06.

A table component is an operand like any table: `APPEND w TO dump-nodes`, `READ TABLE dump-tokens INTO token INDEX n`,
`lines( dump-files )`. Cells: none of their own; the operations below name theirs, `structure.tsv` those with table
components. The declarations themselves are those of milestone 1
step 6 for `string`, `i` and `abap_bool`.

## Declarations

- `TYPES` as in the table above.
- No chained statements: no colon, one statement per declaration (`TYPES BEGIN OF x.`, `TYPES c TYPE string.`,
  `TYPES END OF x.`, one `DATA` per line). An ABAP Doc comment (`"!`) stands right before the statement it
  documents.
- `DATA name TYPE type` in methods, with `VALUE` of a literal for `string` and `i`, and `VALUE abap_true` or
  `abap_false` for `abap_bool`. No inline declarations (`DATA(x)`, `INTO DATA(x)`, `FIELD-SYMBOL(<f>)`).
- `CONSTANTS name TYPE string VALUE `…``, `CONSTANTS name TYPE i VALUE n`, in classes and methods. No constant
  structures.
- Literals: string literals in back quotes and integer literals within the range of `i`. **No text field literals**
  (`'…'`): every literal is a `string` or an `i`, so no `c` of any length meets a `string`.

## Methods

- `CLASS-METHODS` with `IMPORTING` (by reference), `CHANGING` (by reference) and at most one `RETURNING VALUE(r)`.
  No `EXPORTING`, `OPTIONAL`, `DEFAULT`, `PREFERRED PARAMETER` or `VALUE( )` on `IMPORTING`. No `RAISING`: the
  exception is a `CX_NO_CHECK`.
- Calls `cls=>m( … )` and, within the class, `m( … )`, with `p = a` for each parameter or one unnamed actual
  parameter; as a statement, as the source of `=` and as an operand of a comparison, `IS INITIAL` included.
  Recursion is allowed. Actual parameters are data objects or literals of exactly the formal parameter's type, so
  passing converts nothing, and, for an `IMPORTING` parameter of type `string`, string templates and chains of `&&`
  (added 2026-12-06, as the source raises with a template in many places). A method call is not an actual
  parameter, not an operand of a calculation and not in a template; a component is not a `CHANGING` actual
  parameter (below, "How a call runs").
- Not in the subset: instance methods (the exception class apart), interfaces, inheritance (the same), events,
  `CALL METHOD`, dynamic calls, functional calls as statements of other forms, `CALL FUNCTION`, `FORM`/`PERFORM`.

**How a call runs (compiled since 2026-12-05).** Each static method the root calls, directly or through other
methods, is one Go function, `m<n>_<class>_<method>`; a class pool is compiled as far as its methods are called. Per
the ABAP keyword documentation, and as `test/methods.test.ts` expects:
- An `IMPORTING` or `CHANGING` parameter passed by reference names the actual parameter: the Go function takes a
  pointer to the caller's variable. A method therefore sees, through an `IMPORTING` parameter, what it writes to the
  same actual parameter through a `CHANGING` one, and what it wrote through `CHANGING` stays when an exception leaves
  it.
- The `RETURNING` parameter is the function's result: initial at the start of every call, recursive ones included,
  and moved to its target only after the method has ended, so `x = m( x )` reads the old `x` throughout the call, and
  a target keeps its value when an exception leaves the method.
- A literal or a constant is passed as a pointer to a copy (`abap.Ref`): nothing can change it. A component of a
  structure is passed as a copy as well, which is the same as passing it by reference as long as nothing changes the
  structure during the call; the only way the subset has to do that is a `CHANGING` actual parameter of the same call
  naming the structure, so that call is refused. A component as a `CHANGING` actual parameter is refused too.
- A constant is compiled as its literal: `CONSTANTS name TYPE string VALUE `…`` and `TYPE i VALUE n`, of a class
  (`cls=>name`, or `name` within it) or of a method. `TYPES` of a class used by another need nothing: a data object
  carries its type in the dump.

**The exception class.** One global class, `INHERITING FROM cx_no_check`, with a `READ-ONLY` public attribute
`text TYPE string` and an instance constructor `IMPORTING text TYPE string` that calls `super->constructor( )` and
sets `me->text`. It is raised with `RAISE EXCEPTION TYPE … EXPORTING text = …` for an internal error and for a
root the compiler refuses (`BuildError` and `notCompiled` today); the host reads `text`. The classes catch nothing;
only the report does, once (above, "The entry point"). The runtime has to provide `CX_ROOT`, `CX_NO_CHECK` and the
instance of the class to that extent.

**How an exception runs (compiled since 2026-12-06).** Each exception class the root raises or catches into a
reference is a Go struct of its instance attributes, those of its superclasses first, with a function that creates an
instance with every attribute initial; a reference is a pointer to it, `nil` for the initial reference. Per the ABAP
keyword documentation, and as `test/exceptions.test.ts` expects:
- `RAISE EXCEPTION TYPE cx EXPORTING …` creates the instance, calls the instance constructor as a method with `me` as
  its first parameter and the actual parameters bound as those of a static method, and raises the instance. A class
  without an instance constructor is created and raised as it is. `super->constructor( )` does nothing, as the
  classes of the built-in library have no instance constructor; one inherited from a user class is refused.
- The exception carries its object through the TRY blocks it leaves, their CLEANUP blocks included. `CATCH … INTO
  ref` sets `ref` only when that clause catches; another clause leaves it as it was. The reference is of the class
  caught, which has no subclasses, so the object is always of the reference's class. An exception the runtime raises
  has no object until it is caught into a reference, which then gets a new instance, with the attributes the runtime
  gave the exception (`OFFSET`, `LENGTH` and `SIZE` of `CX_SY_RANGE_OUT_OF_BOUNDS`) and every other one initial.
- `ref->attr` is the attribute of the object; through the initial reference it ends the program with the
  uncatchable `OBJECTS_OBJREF_NOT_ASSIGNED`, which no `CATCH` handles. `me->attr` in the instance constructor is the
  attribute of the object being created. An attribute named without `me->` is refused.

## Statements

| Statement | Cells it needs |
|---|---|
| `a = b` with `a` and `b` of the same type: `string`, `i`, `abap_bool`, a structure, a table | elementary: the diagonal of `conversion.tsv` for `string` and `i`, and `c` to `c` of equal length; structures and tables: `structure.tsv` and the moves of `itab.tsv` ([spec/tables.md](spec/tables.md)) |
| `a = b` with a `string` source and an `i` target (the ids and numbers of the dump) | `conversion.tsv`, `conversion_edges.tsv` and `conversion_random.tsv`: source `string`, target `i` |
| `CLEAR a` for every type above | `structure.tsv` and `itab.tsv` for structures and tables; elementary: the initial values of `string`, `i` and `c` |
| `IF`/`ELSEIF`/`ELSE`, `CASE`/`WHEN … [OR …]`/`WHEN OTHERS` on `string` and `i`, `WHILE`, `DO` without `TIMES`, `EXIT` and `CONTINUE` in loops, `RETURN` | compiled today; `CASE` compares as `=` (below) |
| `APPEND wa TO itab` (standard table) | `itab.tsv`: `APPEND` |
| `INSERT wa INTO TABLE itab` (sorted table), with `sy-subrc` after it | `itab.tsv`: `INSERT`, unique key with and without a duplicate, non-unique key with duplicates (the row goes in front of them, [aot_for_abap.md](aot_for_abap.md), decision on unspecified behaviour) |
| `READ TABLE itab INTO wa INDEX n` and `READ TABLE itab INTO wa WITH TABLE KEY k = v …` (sorted table, full key), with `sy-subrc` after it; `TRANSPORTING NO FIELDS`; the result before or after the key | `itab.tsv`: `READ TABLE`, hit, miss, index 0, beyond the last row, the work area after a miss, the first of duplicates under a non-unique key |
| `MODIFY itab FROM wa INDEX n` (standard table) | `itab.tsv`: `MODIFY` |
| `DELETE itab INDEX n` | `itab.tsv`: `DELETE` |
| `LOOP AT itab INTO wa [FROM n]` … `ENDLOOP` | `itab.tsv`: `LOOP`, the order of a sorted table by `string` and `i` keys, `FROM` past the end, rows appended to a standard table during the loop |
| `SPLIT s AT sep INTO TABLE itab` (`string`, `string`, table of `string`) | `itab.tsv`: `SPLIT … INTO TABLE` |
| `RAISE EXCEPTION TYPE … EXPORTING text = …` | the exception reaches the host with its text |
| `TRY. … CATCH zabap2g_cx_compiler INTO cx. … ENDTRY.`, in the report only | the exception's object in `cx` and `cx->text` after the catch |
| `OPEN DATASET name FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED`, the same `FOR OUTPUT`, with `sy-subrc` after it; in the report only, as all four dataset statements | `datasets.tsv` ([spec/datasets.md](spec/datasets.md)): an existing and a missing file for input (`sy-subrc` 8), a new file and an existing one for output (emptied), a file opened twice |
| `READ DATASET name INTO s` (`string`), with `sy-subrc` after it | `datasets.tsv`: lines ended by a line feed, a last line without one, an empty file, empty lines, a carriage return before the line feed kept in the line, characters of one to four bytes in UTF-8, `sy-subrc` 4 and an empty target after the last line, a file not open |
| `TRANSFER s TO name [NO END OF LINE]` (`string`) | `datasets.tsv`: the line feed after the text and none with `NO END OF LINE`, trailing blanks kept, a line feed inside the text written as it is, a file not open or open for input |
| `CLOSE DATASET name` | `datasets.tsv`: the whole text in the file after it, a file not open left alone |

The name of a dataset is a `string` constant holding a relative name without folders. A file that is not valid UTF-8
is not specified: the frontend writes the dump and `compile.tsv` in UTF-8. No `MESSAGE`, `SKIPPING BYTE-ORDER MARK`,
`AT POSITION`, `MAXIMUM LENGTH`, `LENGTH`, `FOR APPENDING`, `FOR UPDATE`, `BINARY MODE`, `ENCODING DEFAULT`,
`LEGACY`, `CODE PAGE`, `TYPE`, `FILTER`, `DELETE DATASET`, `GET DATASET`, `SET DATASET` or `TRUNCATE DATASET`.

`sy-subrc` is read only right after `INSERT … INTO TABLE`, `READ TABLE`, `OPEN DATASET` and `READ DATASET`, in
`IF sy-subrc = 0` or `<> 0`. No other system field is read: no `sy-tabix`, `sy-index` or `sy-fdpos`.

Not in the subset: `MOVE`, `CONCATENATE`, `CONDENSE`, `REPLACE`, `FIND`, `SHIFT`, `TRANSLATE`, `SORT`, `COLLECT`,
`MODIFY` with `WHERE` or `TRANSPORTING`, `DELETE` with `WHERE`, `DELETE ADJACENT DUPLICATES`, `LOOP … WHERE`,
`LOOP … ASSIGNING`, `READ TABLE … WITH KEY` and `BINARY SEARCH`, `INSERT … INDEX`, `APPEND LINES OF`,
`INSERT LINES OF`, `AT` groups, `LOOP AT GROUP`, `CHECK`, `ASSERT`, `WRITE`, database statements, and file
statements other than the four above.

Sorted tables stand for the maps and sets of the TypeScript compiler; a sorted table with a unique key also gives
the sorted, duplicate-free lists it builds with `new Set(…)` and `.sort()`, so `SORT` is not needed.

## Expressions

| Expression | Cells it needs |
|---|---|
| comparisons `= <> < > <= >=` of `i` with `i`; `= <> < >` of `string` with `string`; `= <>` of `abap_bool` with `abap_bool` (and `abap_true`/`abap_false`) | `comparison.tsv` and `comparison_random.tsv`: `i` with `i`, `string` with `string`, `c` with `c` of equal length |
| `IS INITIAL`, `IS NOT INITIAL` of `string` and `i` | `comparison_predicate.tsv`: `IS INITIAL` of `string` and `i` |
| `AND`, `OR`, `NOT`, parentheses | `comparison_expr.tsv` (evaluation from the left, short-circuit) |
| `+` and `-` of `i` | `calculation.tsv` and `calculation_contexts.tsv`: operands and target `i`, `+` and `-` only, overflow included |
| `&&` of `string` | the chains of `template_chain.tsv` with `string` operands |
| string templates: literal parts with `\n`, `\r`, `\t`, `\\`, `\|`, `\{`, `\}`, and embedded `{ x }` with `x` a variable of type `string` or `i`, no format options | `template_literals.tsv`; `template.tsv`: type `string` and `i`, no options |
| subfields `s+off(len)`, `s+off`, `s(len)` of a `string` variable as a source, `off` and `len` literals or `i` variables | `substring.tsv`, `substring_target.tsv`: a `string` base, target `string` |
| `strlen( s )`, `lines( itab )` | `length_functions.tsv`: `strlen` of `string`; `lines( )`: `itab.tsv` |
| `to_upper( s )`, `to_lower( s )` | `case_functions.tsv`: `to_upper` and `to_lower` of `string` |
| `find( val = s sub = t [off = n] )` | `find_functions.tsv`: `val` and `sub` of type `string`, `off`, no `case`, `occ`, `len` or `regex` |
| `replace( val = s sub = t with = u [occ = n] )`: every occurrence replaced with `occ = 0`, the first without `occ` | `replace_functions.tsv`: `val`, `sub`, `with` of type `string`, `occ` of type `i` or none |
| `concat_lines_of( table = itab sep = s )` (table of `string`) | `itab.tsv`: `concat_lines_of( )` |

Not in the subset: `*`, `/`, `DIV`, `MOD`, `**` and every numeric function; `CONV`, `EXACT`, `VALUE`, `NEW`, `REF`,
`CORRESPONDING`, `COND`, `SWITCH`, `REDUCE`, `FILTER`, `FOR`; table expressions `itab[ … ]` and `line_exists( )`,
`line_index( )`; format options in templates and embedded expressions other than a variable; the string operators
(`CS`, `CP`, `CA`, …); regular expressions; every other built-in function (`condense( )`, `substring( )`,
`segment( )`, `match( )`, `xsdbool( )`, …).

Number literals of the source being compiled that do not fit in an `i` (`integerLiteral` today, which uses
`BigInt`) are told apart as text: without sign and leading zeros, by the number of digits and, at ten digits, by
comparing the digits with those of `2147483648` as strings.

## The dump

The dump, once read, is one structure of the class `ZABAP2G_DUMP`, with a standard table per file as its components.
The compiler indexes the rows of each dump file by id. [dump_format.md](dump_format.md) states that ids are 1, 2, 3,
… in the order of the rows, as the writer assigns them, so a row is read with `READ TABLE … INDEX id`. The children of
a node are found by an index the compiler builds while reading `nodes.tsv` (the first child and the next sibling of
each node, written with `MODIFY … INDEX`), not by searching.

A file's text is split into lines with `SPLIT … AT |\n| INTO TABLE`, a line into its values with
`SPLIT … AT |\t| INTO TABLE`, and a value is unescaped only when `find( )` finds a `\` in it.

## The cells of structures and internal tables

Written 2026-12-04 and 2026-12-05 ([spec/tables.md](spec/tables.md)): `structure.tsv` (43 cells) and `itab.tsv` (413 cells) cover
what the subset uses of structures and internal tables, and nothing else: structure moves and `CLEAR`, also of
structures with table components, and the table statements on such components; table moves and
`CLEAR` between tables of the same type, standard and sorted, the copy independent of its source; `APPEND`, `INSERT …
INTO TABLE`, `READ TABLE` (both forms), `MODIFY … INDEX`, `DELETE … INDEX`, `LOOP AT … [FROM]` and `lines( )`, with
`sy-subrc`; the order of sorted tables with `string` and `i` keys; `SPLIT … INTO TABLE` and `concat_lines_of( )` with
tables of `string`. They run once the runtime holds structures and tables (step 3).

The other subset items need only existing cells; those of them that fail on the generic path or compiled end to end
are the work of step 3.
