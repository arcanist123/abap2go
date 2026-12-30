# AOT for ABAP

Design notes for compiling ABAP ahead of time into a standalone native executable. Worked out in a discussion on
2026-11-24. Several points rest on measurements of open-steamgate's ABAP-to-Go backend (gogen), in
[open-steamgate-notes.md](open-steamgate-notes.md). The work items are in [compiler_roadmap.md](compiler_roadmap.md),
those in abaplint in [abaplint_roadmap.md](abaplint_roadmap.md), those in open-abap-core in
[open-abap-roadmap.md](open-abap-roadmap.md).
Decisions and the open points are at the end.

## Guiding principle

**AOT compilation may not add a single bug to a program.** For every valid program, the compiler does exactly one
of two things:

1. **It refuses at build time**, naming the construct it cannot compile faithfully; or
2. **it produces an executable that behaves exactly as SAP would run the program.**

There is no third outcome. In particular, an executable never meets something it cannot do at run time: no
"not compiled" stub, no gap in a conversion rule that shows up as a dump, no silently different result. Every
decision below is judged against this rule.

**Exceptions, each by decision.** Where a run-time error stands in for a build error, it is listed here. Each
one fails loudly, naming what is missing, and is never a silently different result:
1. *User settings the runtime does not support yet (2026-11-25):* a user whose date format is `7`–`C` ends the
   program before it runs (exit code 2).
   The settings are run-time data, so this cannot be a build error; it stays an exception until the formats are
   implemented.

**Assumption on resources.** Memory, the size of strings and tables, and the depth of calls are limited
differently in a native binary. A program that only works because ABAP fails at such a limit, or fails only
because of one, is outside the principle, as an inconsistent database is.

**Documentation enforced behaviour (2026-11-30).** "As SAP would run the program" means as the keyword
documentation describes it; a case it leaves open follows from its documented rules. See the decision of the same
name in Decisions.

**Unspecified behaviour is an optimisation point (2026-11-25).** Where the keyword documentation leaves a result
unspecified, any result it allows counts as behaving as SAP, and the default is the fastest implementation, even
where ABAP is deterministic and programs depend on its result by accident. This is decided case by case, and never
for elementary types: conversions, calculations, comparisons and output formatting of elementary values must match
ABAP exactly, including details the documentation does not spell out. See "Unspecified but deterministic behaviour"
in Decisions.

The rule has to be read together with the closed world: **the build input is the system, expressed as an abapGit
package or a set of abapGit packages.** A class or table that is not in those packages does not exist, exactly as it does not exist on an SAP system where it was never
imported. A dynamic name that resolves to nothing then fails at run time with the exception SAP raises for an
unknown name, and that is behaving as SAP would.

**The environment is assumed correct.** The compiler is given a correct definition of the system, and the
underlying database is consistent with it. A wrong definition or an inconsistent database is an environment
problem, outside what the principle covers.

**The source is assumed valid** (2026-11-29). The principle covers valid ABAP. For invalid ABAP the result is
undefined: the build may refuse it, the generated Go may not compile, or the executable may do something ABAP would
not. Checking the source is the user's part, with whatever tool they choose; see "Valid input is assumed".

What the rule demands:
- **Every refusal moves to build time.** A construct the compiler does not support stops the build; it never
  becomes a run-time stub.
- **The generic run-time rules must be complete.** A move, comparison or calculation on generic operands is decided
  at run time, where a refusal is no longer possible. So the conversion, comparison and calculation-type rules must
  cover every pair of type kinds the language allows, or every generic operation whose operand kinds the compiler
  cannot bound is a build error.
- **The compiler's own type decisions must be exact.** A miscompilation such as two different structures merged
  into one type (a bug of this kind was found in gogen: [oisee/open-steamgate#1012](https://github.com/oisee/open-steamgate/issues/1012)) is exactly the kind of bug the rule forbids.
- **Optimisations must be invisible.** Trimming, specialisation and devirtualisation may not change what the
  program does, except where the documentation leaves the result unspecified (above).

## Valid input is assumed

**Decided 2026-11-29, replacing the guarantee of the two layers below.** abap2go no longer guarantees that it
rejects invalid ABAP. The compiler is to be written in ABAP (see "Goal and scope"), and a syntax check of its own
would be written twice, once in each language. So:
- invalid ABAP that abaplint accepts gets no new check in `src/check/` and no abaplint PR; its result is undefined
  (see "Guiding principle");
- the checks of `src/check/` that exist stay, as long as they cost nothing. One that breaks or stands in the way is
  deleted, not fixed, and the case it covered becomes undefined;
- valid ABAP that abaplint fails to parse, rejects, mistypes or leaves untyped is still fixed in abaplint, since the
  compiler needs its tree and its types (layer 1 below);
- the run-time errors stay in full: where an operation on generic operands is a syntax error with static types and a
  run-time error at run time, the runtime raises the error as ABAP does;
- the scope pass stays: it is about what abap2go compiles, not about whether the code is valid.

Where the text below says that a case is checked in layer 2, that holds for the checks that exist; it is no longer
a plan for new ones.

## The frontend and the dump

**Decided 2026-11-29.** The compiler reads abaplint's results from files, not from abaplint's objects: a frontend
runs abaplint, the checks of `src/check/` and the scope pass, and writes the syntax tree, the resolved names, their
types and the object attributes as TSV files ([dump_format.md](dump_format.md)). The lowering and the emitter read
only the dump, so the compiler written in ABAP can take over the same input without abaplint having to run in ABAP.
abaplint can be translated to ABAP later, when that is needed (next item).

**Later: abaplint compiled by abap2go (assessed 2026-12-30, not decided).** [abapiti](https://github.com/oisee/abapiti)
translates abaplint core from TypeScript to ABAP. abap2go could compile that ABAP together with the compiler into one
executable, so that a build needs no Node. abaplint stays the source, changed only upstream; the ABAP and the seed are
generated from it, so their size and style matter for build time, not for maintenance. Until then the frontend stays
TypeScript.

- **First, abap2go must be able to compile it.** The ABAP of abapiti v0.5.2 is 1.55 million lines (61 MB) in 2,335
  classes and interfaces that depend on each other, so there is no small part to start with. Mostly it is classes, casts
  and exceptions. Known to be missing: regular expressions with patterns computed at run time, which the roadmap makes a
  build error today; `CREATE OBJECT … TYPE (name)`, in one class; `cl_abap_conv_in_ce`, `cl_abap_conv_out_ce` and
  `cl_abap_message_digest`. Whether abaplint accepts all of the generated code is not known yet.
- **abapiti must follow abaplint's releases.** v0.5.2 translates 2.120.56 only and refuses any other source, while abap2go
  uses the latest release.
- **abap2go's own part of the frontend** must be ABAP too: `src/check/`, `src/scope/`, the dump writer and the build driver,
  about 3,000 lines.
- **The seed** would grow from 2.9 MB of Go to an estimated 80 MB, at today's ratio of Go to ABAP. How long `go build` takes
  for it decides whether this is practical.
- **Speed is the open question: is it faster than abaplint in Node?** abapiti publishes, for a check of abapGit, 14.0 s in
  Node, 14.3 to 17.2 s through ABAP on open-steamgate's Go runtime, and 7.9 s translated to Go without ABAP. These are of a
  build reduced to that check, and of one very large file, so they say little about abap2go's inputs. One process could
  also pass the tree in memory: writing and reading the dump took 3.2 s for the largest report measured, as much as abaplint
  ([compiler_performance.md](performance/compiler_performance.md)). Timing both with abap2go's own inputs, the same
  release and the same rules comes before a decision.

**The scope pass is part of the compiler written in ABAP (2026-12-12).** Code has to be valid before abap2go can
say anything about it, since abaplint must parse it first, so the frontend reports the syntax errors, and the
compiler then runs its own checks of the smaller language abap2go takes on the dump: the scope pass, and the
refusals of "Execution safety by a smaller language", which need the analysis of data flow and the runtime's cells.
The rules of `src/scope/` run in the frontend until they are ported.

## The syntax check in two layers

**Whether the input is valid ABAP is decided in two layers (2026-11-27, replacing "No syntax check of its own" of
2026-11-26; since 2026-11-29 limited by "Valid input is assumed").** **The compiler's code assumes that input which passes both is valid ABAP.** Valid does not mean
accepted: abap2go compiles only part of valid ABAP, and refuses the rest for its own reasons.

- **Layer 1, abaplint:** its parser, check_syntax, and the rules `src/validation.ts` turns on for syntax errors
  check_syntax does not report. It also gives the compiler its syntax tree and types. Where it fails to parse,
  rejects or mistypes valid ABAP, leaves it untyped, or builds a wrong syntax tree for valid or invalid code, the fix
  goes into abaplint, on the branch that abap2go's abaplint is built from, and is sent upstream as a PR.
- **Layer 2, abap2go's own checks** in `src/check/`, run after layer 1 on its tree and types: invalid ABAP that
  abaplint parses into the right tree but accepts, the non-Unicode-only forms, the internal types `b` and `s`, and
  the absolute positions of code expanded from macros.

Non-Unicode programs are out of scope. A layer 2 check goes once an abaplint release reports its case in every form, so the two do not
drift apart. Valid code that abaplint rejects cannot be worked around in layer 2, since check_syntax stops typing
at its first error; it is always fixed in layer 1. The rules are in [abaplint_roadmap.md](abaplint_roadmap.md),
"Two layers".

Not a syntax check, so part of abap2go:
- refusing valid ABAP outside abap2go's scope, in the scope pass, and valid ABAP not compiled yet, in the lowering
  (see "Four kinds of refusal");
- the run-time rules for generic operands, where a pair that is a syntax error with static types is a run-time error.

## Four kinds of refusal

**Decided 2026-11-28.** Every refusal of a build is of one of four kinds, and each kind has one place:

| Kind | What it means | Where |
|---|---|---|
| Syntax error | invalid ABAP, as far as layers 1 and 2 catch it (see "Valid input is assumed") | layers 1 and 2, above |
| Out of scope | valid ABAP that abap2go does not compile by design | the scope pass, in the compiler (`src/scope/` until ported) |
| Not compiled yet | valid ABAP in scope that the lowering cannot compile yet | the lowering |
| Internal error | a case the checks before the lowering rule out: a bug in abap2go, or invalid ABAP that they let through | the lowering |

`src/load.ts` runs layer 1 and layer 2 over the whole world and reports their findings under "do not pass the
syntax check" before anything else; the scope pass then reports its findings under "use ABAP that abap2go does not
support" (while its rules run in the frontend, `src/load.ts` reports them together). The user can tell code that is
wrong from code that abap2go does not take.

**The scope pass.** A rule is in scope when it has a reason that holds whatever the lowering learns: the
restrictions of AOT compilation (code named dynamically, `CASTING`, `GENERATE SUBROUTINE POOL`, ...), program
attributes abap2go does not support (a program without the Unicode flag `UCCHECK`, or without fixed-point arithmetic
`FIXPT`), code whose meaning abap2go cannot be sure of (a statement with more than one reading, a macro defined
twice in an object; see [abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md)), and code that the keyword
documentation rules out but that is expected to pass the syntax check, where abap2go follows the documentation (a
numeric built-in function as the right operand of a string, byte or bit operator), valid ABAP that abap2go wants written more explicitly (an operand of type
`f` or decimal floating point where an integer is expected, see "Integer operands" below), valid ABAP that is certain
to end in a run-time error where the compiler can know it (see "Execution safety by a smaller language" in "Goal and
scope"; its rules are open), and what the compiler, written in the bootstrap subset, cannot see (a text
literal holding U+0000 or U+FEFF, which the Go source cannot hold in UTF-8, see
[bootstrap_subset.md](bootstrap_subset.md)). A rule goes when its reason does. Its checks may look at the whole program, not one statement, so it is a pass over the whole world.
An abaplint rule that reports such cases, such as `ambiguous_statement`, is turned on in `src/validation.ts` and its
findings are moved from layer 1 to the scope pass (`SCOPE_RULES`), so that they do not keep layer 2 from checking the
object. The lowering assumes what the scope pass guarantees, as it does for the syntax check.

The Unicode flag is split: refusing a program without it is scope; the non-Unicode-only forms in a Unicode program
are syntax errors, in layer 2.

**The lowering** keeps only what it alone knows: whether it can compile a statement. A separate pass would repeat
that knowledge and drift from it with every statement the lowering learns. It refuses with a finding that says
"not compiled yet", and collects these and reports them all, as the checks before it do, rather than stop at the
first: each part that does not depend on another is lowered whether or not the one before it could be. One rule of scope is
here since 2026-12-29, as it needs the type of every operand: the keyword documentation leaves the order of two references to the
kernel, so what needs one (`<`, `SORT`, a sorted key, ...) is refused for references to data and to objects. An internal
error has its own error class, so that it reads as a bug in abap2go, not as a limit, and ends the build at once.

## Goal and scope

- **Goal:** ABAP runs as a standalone executable at a speed comparable to Go. No ABAP application server and no
  Node/JS runtime. Connecting to an external database (PostgreSQL, HANA, ...) is allowed, and so is an embedded one.
- **The compiler is written in ABAP** (2026-11-29), by hand. The TypeScript compiler of today is the vehicle that
  gets there, not a goal of its own: its logic will be rewritten in ABAP, so it is kept thin, and what is meant to
  last goes where both compilers use it: the specification, the Go runtime, the tests and the
  dump format ([dump_format.md](dump_format.md)). abaplint stays the frontend; its syntax tree reaches the compiler
  through the dump. **Bootstrap (2026-12-04):** the compiler written in ABAP ran on the open-abap transpiler until
  abap2go compiled its source, and compiles itself since 2026-12-06, built from its seed; the TypeScript compiler was frozen meanwhile, so that every
  feature is written once, in ABAP, and deleted once the ABAP compiler was level with it (2026-12-05).
- **Semantics:** classic modern ABAP is the reference: the current on-premise language with its modern syntax
  (7.40 and later). ABAP Cloud is not a reference, a model or a target.
- **What gets better is execution, not the language.** The gain comes from compiling less (only what can be
  reached) and from typed native code. No language improvements, and no authorisation checks, policies or security
  layers that classic ABAP does not have. Whatever classic ABAP does at run time, the executable does too.
- **Execution safety by a smaller language (2026-12-12).** An ahead-of-time compiler can refuse what an
  interpreting kernel has to run. abap2go compiles a deliberately reduced part of valid ABAP, and the reduction is
  chosen to serve two aims at once:
  - *Efficiency:* what is refused needs no run-time path. Code that is accepted needs no guard for a case the
    compiler has ruled out, and an operand known at build time is converted and calculated at build time.
  - *Predictable execution:* a program that is certain to end in a run-time error, where the compiler can know it,
    is refused at build time instead of being compiled into an executable that fails when it gets there.

  This does not change what an accepted program does: it still behaves exactly as SAP would run it (see "Guiding
  principle"). A refusal is never a different result, only valid ABAP that abap2go does not take, reported by the
  scope pass as "out of scope". Earlier refusals of this kind are "Integer operands" (in Decisions) and the
  comparisons the documentation rules out. The rules:
  - *What counts as known (2026-12-12):* whatever the compiler's analysis proves, data flow through variables
    included; for a refusal, within one procedure (see "Which failures are refused" below). What is refused may grow
    from one version of abap2go to the next as the analysis learns more, as Rust's constant propagation refuses more
    arithmetic overflows and panicking indexes over its releases.
    - *No warnings and no pinned level for now:* abap2go has no releases and nothing depends on it, so a case the
      analysis newly proves is refused at once. Once there are releases and users, the growth is to be managed as
      Rust manages it: a warning in the release that first finds a case and a refusal only later, and a level of the
      analysis pinned in the build manifest.
    - all packages are treated alike. Rust caps lints in dependencies because their code cannot be changed; ABAP has
      no dependencies, and the code a user cannot change, SAP's own, is never compiled: what a program uses of it is
      provided by abap2go (`lib/` and the runtime). So every package in a build is code its user or abap2go can
      change, an abapGit repository copied into the packages included, and a refusal in `lib/` is a bug of abap2go;
    - before the analysis refuses more, it is run over the compiler's own source and the test programs;
    - each step of the analysis is written down, so that every refusal can be traced to a rule.
  - *Refusal and optimisation share the analysis but differ in what they may get wrong:* a refusal that is too eager
    costs a build and is managed as above; a guard removed on a wrong proof is a different result, which the guiding
    principle forbids. Every fact the optimiser uses must be proven: field symbols, references, `CHANGING` parameters,
    attributes changed by a call and every other way a statement writes a variable count. Go's own compiler already
    folds what it sees after inlining (an `abap.AddI` of two constants), so abap2go's analysis starts where Go's stops,
    for example at a literal parsed by a conversion cell.
  - *Which failures are refused (2026-12-12), the rule of Rust and C#:* a failure of an operation of the language
    that is certain within one procedure is refused, whether or not a `TRY` catches it. Rust refuses
    `let x: u8 = 255 + 1;` and `1 / 0` inside `catch_unwind` too (`arithmetic_overflow`, `unconditional_panic`), and
    C# refuses `(byte)300` and `int.MaxValue + 1` inside `try … catch` (CS0221, CS0220); neither asks for a handler.
    - *Refused:* a move, a conversion, a calculation, a comparison, a subfield or any other operation of a statement
      that is certain to end in an exception or a run-time error, catchable or not, with the value traced through
      the procedure's own data flow: `i = 'abc'.`, `t = d.`, `i = 2147483647 + 1.`, and `x = 'abc'. i = x.` as well.
      The category of the exception (`CX_STATIC_CHECK`, `CX_DYNAMIC_CHECK`, `CX_NO_CHECK`) does not matter.
    - *Not refused:* an exception raised on purpose, by `RAISE EXCEPTION` or `THROW`, which is how a program raises
      one; and a failure that is certain only across a call. A method that is known to raise is like Rust's `Err`
      or C#'s `int.Parse("abc")`, never refused, so a unit test that calls `cut->parse( 'abc' )` stays valid.
      What the optimiser learns across calls is used only to compile the raise directly.
    - *Why the operation, not the handler:* in ABAP the same move is both the language's conversion and the usual
      way to parse input, so C#'s line between a cast and `int.Parse` cannot be drawn from what is written. It is
      drawn by what is known: input is never known, so `i = input.` is never refused, and a test of a conversion with
      a fixed value, `TRY. i = 'abc'. CATCH … ENDTRY.`, is refused and is written with `RAISE EXCEPTION`, or takes its
      value from where the compiler cannot see it.
    - *Tests:* end to end with static operands, a case that raises becomes a test of the refusal: the build must refuse
      it. The run-time errors are tested through generic field symbols, with values that the analysis does not trace.
    - *Unreachable code (2026-12-12):* a statement that is certain to fail is refused only where the analysis cannot
      prove that it never runs; where it can, the statement is accepted and not compiled, without a warning (abap2go
      has no warnings). A statement
      that never runs never ends in a run-time error, so the goal does not ask for its refusal. Reachability is the
      one abap2go already has: a method that is not reachable from the root is not compiled, and within a procedure
      the analysis that traces values finds what never runs (a branch on a constant condition, code after `RETURN`,
      `RAISE EXCEPTION` or `LEAVE PROGRAM`). So a dead branch is treated as a dead method is.
      - *Unlike Rust and C#:* they check each function before they know its callers and refuse in dead branches too
        (C# refuses `if (false) { int x = int.MaxValue + 1; }`). abap2go knows what the root reaches, so it can
        refuse only what can run.
      - *Growth is harmless here:* as the analysis proves more code unreachable, refusals go away, so no build
        breaks by it.
      - *A toggle behaves as the program does:* `IF c_new_format = abap_true.` with the constant off accepts a
        failure in its branch; the build that turns the constant on refuses it.
      - *What it costs:* reachability is per root, so the same code can build for one root and be refused for another.
    - *Where it is decided (2026-12-12):* the compiler written in ABAP links the Go runtime, so it finds whether a
      known value fails, and folds it where it does not, by running the same cell the executable runs. The rules stay
      written once, in the runtime.
    - *Certain means certain:* a failure that depends on a value not known is not refused. `j / 0` with `j` not known
      is accepted, since ABAP gives 0 for `0 / 0`; only the division by zero of a known `j` that is not 0 is refused.
    - *Where it stands (2026-12-12):* nothing is refused for a certain run-time error and nothing is folded yet:
      `i = 'abc'.`, `t = d.` (`MOVE_NOT_SUPPORTED`, which cannot be caught) and `i = 2147483647 + 1.` compile into
      calls that raise every time they run, and a literal is converted on every run.
- **Parallel loops (proposed 2026-12-19, open).** A `LOOP` whose rows are independent (apply rules to each row and
  change it, or write results into another table) runs in chunks on several cores, one goroutine per chunk, with
  exactly the result and the state of the sequential loop. The program is not changed; the compiler decides.
  - *Why in the compiler:* ABAP's own parallelism is aRFC (and `cl_abap_parallel` on top of it): every worker is a
    session of its own that loads the program again, gets its input and returns its results serialised, and has a
    database connection and LUW of its own, and the program has to be restructured around it. So it pays only for large
    batch packages. Goroutines share the loaded program and every table that is only read; nothing is loaded or
    serialised again. Parallelism pays from a few thousand rows of an ordinary loop, without a line of code changed.
  - *Not SIMD:* the rules branch, the values are `p`, `c` and `d` in rows stored one after another, and Go does not
    vectorise loops. Each worker runs the same scalar code as the sequential loop.
  - *What the body may do:* change the current row (`ASSIGNING`, `REFERENCE INTO`, `MODIFY` of the current line, no
    component of a sorted or hashed table's key); read tables and variables the loop does not write; write variables
    that each iteration writes before it reads them; read `sy-tabix`, known per row in advance; `APPEND` and `INSERT`
    into a standard table the loop does not read, each chunk into a buffer of its own, joined in chunk order, so the
    order of the lines is the sequential one; add into a total of type `i`, `int8` or `p`, by partial sums per chunk
    (exact: `p` addition does not round, integer addition only differs on overflow, which is handled as every
    exception is). Not `f` and the decimal floating point types, whose sums change with their order.
  - *What keeps a loop sequential:* calls of procedures whose effects are not known, database access, `MESSAGE`,
    `WRITE`, `EXIT`, `CHECK` outside an iteration's own condition, a change of the table that is looped over other than
    of the current row, a variable carried from one iteration to the next other than a total as above, a `WHERE` or a
    `GROUP BY`, until each is specified. Such a loop is compiled as today, without a finding.
  - *Exceptions and the state they leave:* chunks take effect in order. When chunk k raises, the chunks before it
    take effect, chunk k runs again sequentially from its first row, and the exception is raised at the same row
    and with the same state as in the sequential loop. A chunk's changes of rows are kept apart until it takes effect.
  - *Reading must not write:* the runtime has to be safe to read from several workers at once. A non-unique
    secondary key marked stale is rebuilt by the next read; the loop rebuilds
    every stale index its body reads before it starts, or the runtime locks the rebuild. Every structure the runtime
    builds lazily (indexes, caches, shared values) gets this rule in the specification and a test under the race
    detector.
  - *What it needs:* the analysis of data flow of "Execution safety by a smaller language", knowing every write,
    those through field symbols and references included, and calls whose effects are known. So it comes with or
    after that analysis, not in milestone 2.
  - *What it costs:* starting the workers and joining the results costs microseconds; the compiler (or the runtime,
    from the number of rows) keeps short loops sequential. It gains nothing where the time goes into the database.
- Writing the Open SQL translation to real SQL is out of scope: it is I/O-bound and existing shims can be ported.
  Its semantics are not: whatever ABAP gives for a statement (order of text, trailing blanks, initial values,
  aggregates), the ported translation must give too (see "Data-dependent differences" in Decisions).
- **Shared memory is out of scope for the compiler** (shared objects, `cl_shm_*`, anything shared in memory
  between sessions or roots). It is an environment problem: whatever a deployment needs there is provided by the
  environment, not by the compiler or its runtime.

## The kernel versus AOT

The SAP kernel is what this design deliberately does not rebuild:

- **The ABAP compiler is part of the kernel.** A program's load is generated on demand at run time, whenever it is
  missing or out of date. `GENERATE SUBROUTINE POOL` and `INSERT REPORT` call that compiler directly.
- **Every load carries a full symbol table.** That is why `ASSIGN ('(PROG)VAR')` can reach another program's
  global variable, and why any variable can be named at run time.
- **The dictionary is read from the database at run time** (the nametab), so `describe_by_name` and
  `CREATE DATA TYPE (name)` can name any type in the system.

The kernel is a VM with the compiler always present over an open world of names. AOT is the opposite: compiled once
and closed. The design question is what that costs in ABAP semantics, and the answer is "very little", as long as
the closed world is defined well.

## The closed world

1. **The world is the build input: an abapGit package or a set of abapGit packages**, in abapGit's serialized
   format. It is neither "what the source names" nor "everything in a system". Everything the program can know
   about its system comes from these packages: the source, the dictionary (TABL, VIEW, DTEL, DOMA, TTYP as XML),
   function groups with their remote-enabled flags, and configuration objects abapGit serializes, such as SICF
   nodes, which name their handler classes. Libraries the program depends on (open-abap-core's `CL_ABAP_*`, for
   instance) are packages of the set like any other.
2. **The compilation entry is one root** (see Decisions). A root is an entry point, and entry
   points are recognisable: the system calls only into classes that implement a known interface, even when the
   class name comes from configuration (SICF names the handler):

   | Entry kind | Marker |
   |---|---|
   | HTTP (ICF) | `if_http_extension` |
   | APC / WebSocket | `if_apc_wsp_extension` |
   | OData (SEGW) | the DPC's `/iwbep/` runtime interface |
   | BAdI implementation | the BAdI interface |
   | ABAP Unit | `FOR TESTING` |
   | Console class | `if_oo_adt_classrun` |
   | RFC function modules, reports, jobs | their own markers (remote-enabled flag, program type) |

   The marker says what can be a root; which root a binary is built for is chosen by naming it as the compilation
   entry.
3. **Reachability** runs from the root. An interface call is widened to all implementers in the world
   (class-hierarchy analysis).
4. *(Superseded for code names by the decision "Dynamic code names: only static names or a finite set". Kept for
   the reasoning, and because it still describes `CALL METHOD lo->(m)` and DDIC names.)*
   **A dynamic name bounded by a type pulls in the whole bounded set.** In `CREATE OBJECT lo TYPE (lv_name)` with
   `lo TYPE REF TO zif_x`, only implementers of `zif_x` can succeed, because anything else fails the fit check with
   `CX_SY_MOVE_CAST_ERROR`. The name may come from customizing or a BAdI table and the set is still known at build
   time:

   | Construct | Bounded set |
   |---|---|
   | `CREATE OBJECT … TYPE (n)` into `REF TO I` | implementers of `I`, their subclasses, and classes implementing an interface that includes `I` |
   | `CREATE OBJECT … TYPE (n)` into `REF TO` a class | subclasses of that class |
   | `GET BADI` | implementations of the BAdI interface |
   | `CALL METHOD lo->(m)` | methods of `lo`'s static type and its subtypes |
   | `CALL METHOD (c)=>(m)`, literal `m` | classes with a static method `m` |
   | `SELECT FROM (n)`, `CREATE DATA TYPE (n)` | dictionary objects of the world |

   Side benefits: the `EXPORTING` of a dynamic CREATE can be checked against each candidate's constructor, and a
   bounded set of one becomes a direct call.
5. **A name outside the world fails at run time**, exactly as an unknown name does on SAP
   (`CX_SY_CREATE_OBJECT_ERROR`, `CX_SY_DYN_CALL_ILLEGAL_CLASS`, ...). Nothing new is needed for this.

Where the bound breaks: a target of `REF TO object` (or a near-universal superclass such as `cx_root`) with the cast
to the interface happening later. The bound then exists only if the analysis follows the value to the cast. That is
data-flow tracking of type values, the hard part of this design.

## The dynamic features, sorted by cost

| Category | Examples | What it costs a compiled binary |
|---|---|---|
| Metadata only | `TYPE any`, `TYPE data`, field symbols, `REF TO data`, RTTI, RTTC, `CREATE DATA (name)`, dynamic calls, `ASSIGN COMPONENT`, `SORT BY (name)`, `READ … WITH KEY (name)` | Descriptors and signature tables, paid only where they are used. Compatible with Go speed. |
| Storage addressable by name | `ASSIGN (lv_name)`, `('(PROG)VAR')`, `('CLASS=>ATTR')` | A literal name is resolved by the compiler. A computed name needs a name-to-address table for that method or program. The compiler can see where such an ASSIGN exists, so only those methods and programs pay for it, and their variables cannot stay in registers. |
| Names arriving as data | class or table names from customizing, BAdIs, `SUBMIT (prog)` | Bounded by the type (above) or by the world. Outside the world: a run-time failure, as on SAP. |
| A small language at run time | dynamic `WHERE` in Open SQL or `LOOP AT … WHERE (cond)`, dynamic field lists and `ORDER BY` | Small interpreters over descriptors, not a compiler. |
| A full compiler at run time | `GENERATE SUBROUTINE POOL`, `INSERT REPORT` + `SUBMIT` | **Not supported.** This is what defines a kernel. |

## The runtime: metadata, not abaplint

No ABAP compiler is needed at run time for anything except the last row above. abaplint runs at build time and
exports what it knows as data:

- **Type descriptors.** A value of a generic type is a pointer plus a descriptor (in .NET terms a `TypedReference`).
- **Class and method signatures:** parameter names, kinds, types, optional/default, for dynamic calls and dynamic
  CREATE.
- **Dictionary metadata:** table → fields, kinds, lengths, key, client flag. It can live in the binary, or in the
  database as SAP's nametab does, loaded on first use.

**One descriptor builder, driven by metadata, serves three features:** RTTI (`describe_by_name`), RTTC
(`cl_abap_structdescr=>create`, `CREATE DATA … TYPE HANDLE`, `CREATE DATA … TYPE c LENGTH var`) and dynamic SQL
(a table no source references has no compiled struct). ABAP data types have no methods, so a type built at run time
is only a layout description and needs no code generation. This is where ABAP is easier than C#, whose `TypeBuilder`
needs Reflection.Emit.

**What the runtime does carry is ABAP's dynamic rules, as code:** the type-to-type conversion rules, comparison, the
calculation type of arithmetic on generic operands, and compatibility checks (dynamic call arguments, typed field
symbols on `ASSIGN (name)`, `CASTING`). Generic operations follow fixed rules over type kinds, with no overload
resolution, so this is a table and not a binder. C# `dynamic` needs part of the C# compiler at run time; ABAP does
not.

The compatibility rules then exist twice, statically in abaplint's check_syntax and dynamically in the runtime.
**Keep one shared set of test cases** (the same snippets checked by both) so the two cannot drift. The check_syntax
compatibility work in abaplint (abaplint#4689 functional results, arcanist123/abaplint#52 fragment views) and
transpiler#2249 (typed `ASSIGN (name)`) doubles as the specification for the dynamic runtime.

**CASTING is the one real limit.** If values are stored as native values, there is no byte layout to
reinterpret. CASTING is only the most visible place where ABAP shows its memory layout: offset/length on
structures, `cl_abap_container_utilities` and binary `TRANSFER` of structures show it too. Decided for now: native
values, and every operation that depends on the layout is a build error (see Decisions). Moves between flat
structures by their fragment views are not among them: the fragment view follows from the types, so they are
compiled from the two types without a layout (see Decisions).

## Dynamic SQL

Supported fully, with SAP parity: `SELECT FROM (name)` reads any dictionary table of the world, and Open SQL does no
authorization check (an application that wants one calls `AUTHORITY-CHECK`, as SE16 does). It costs:

- the dictionary metadata above;
- the descriptor builder above, for the row and for the target (`CREATE DATA … TYPE STANDARD TABLE OF (name)`);
- the generic row path, slower per row than typed code but dominated by the database round trip;
- small parsers for dynamic `WHERE`, field lists and `ORDER BY`.

It removes one thing: knowing statically which tables a binary reads. That only matters if the schema is generated
from the program.

## Speed comes from typed code; generic code is the slow path

- Typed code compiles to plain native values (`int32` for `i`, `float64` for `f`, structs, slices), with the
  calculation type of every expression fixed at compile time, including the target. Measured: integer and float
  kernels run within 1.2–6× of hand-written Go.
- Everything generic goes through descriptors and is slower. That is acceptable where it is rare. It is not
  acceptable in hot generic code such as a JSON serializer over `TYPE any`.
- **Specialising at build time** is the way to recover speed there: when the actual type behind a `TYPE any`
  parameter is known at the call site, compile a typed copy of the method. That is what .NET's source generators do
  for serializers.
- Value representation decides speed more than the backend does (measured on gogen, see [open-steamgate-notes.md](open-steamgate-notes.md)): `p` must be fixed-point
  integers and not decimal text, HASHED and SORTED tables need a real hash map and binary search, a method call must
  not cost a closure plus a defer, and APPEND must not use reflection.

## Precedent: .NET Native AOT

| ABAP | .NET Native AOT |
|---|---|
| Closed world from the build input and its roots | Whole-program reachability (trimming) |
| `TYPE any` = pointer + descriptor | `TypedReference` |
| RTTI | `System.Type` over the reflection metadata the build keeps |
| RTTC: a data layout, no code | `TypeBuilder`: unsupported, needs Reflection.Emit |
| Dynamic CREATE / CALL METHOD | `Activator.CreateInstance`, `MethodInfo.Invoke` with pre-generated stubs |
| Generic operations: fixed rule table | C# `dynamic`: unsupported, its binder is part of the compiler |
| `ASSIGN (name)` of a local variable | no equivalent, reflection cannot see local variables |
| Dynamic `WHERE`: small interpreter | `Expression.Compile()` falls back to an interpreter |
| `GENERATE SUBROUTINE POOL`: unsupported | `Reflection.Emit`, `Assembly.Load(bytes)`: unsupported |
| Entry points are interface implementations | ASP.NET MVC controllers found by reflection: unsupported; ASP.NET wrote a code generator to make discovery a build step |
| Specialise hot generic code at build time | source generators (System.Text.Json, Regex) |

- **ABAP is easier:** no parametric generics, so none of NativeAOT's hardest problem (discovering every generic
  instantiation over a value type). Types built at run time are data only. Generic semantics are a fixed table.
  Entry points carry their marker in the language.
- **ABAP is harder:** local variables by name; names read from customizing are ordinary SAP style; the dictionary
  is an open world; dynamic SQL is everywhere.
- **History:** .NET Native for UWP failed at run time (`MissingMetadataException`); NativeAOT moved those failures
  to build-time analysis. This design goes the same way and further: a code name that is not static or a finite
  set is a build error (see Decisions), so nothing unresolved is left for run time.

## What abaplint has to provide

- **Correct types for valid code.** The compiler's types come from abaplint, so a mistyped expression becomes wrong
  native code. Fixing "valid ABAP that abaplint mistypes or fails to parse" (abaplint#4633, #4689, #1809,
  arcanist123/abaplint#54, #55 and #57) helps AOT directly. "Invalid ABAP that abaplint accepts" barely affects AOT
  output, because the input is code that already activates, so in the general backlog it comes second.
- **Layer 1 of the syntax check.** Valid code parsed, accepted and typed; invalid code that abaplint accepts is
  undefined (see "Valid input is assumed").
- **Metadata export:** descriptors, signatures and dictionary information, in a form the runtime can load.
- **A reverse index over the world:** interface → implementers, class → subclasses. abaplint's registry holds the
  data; the index does not exist yet.
- **Data flow of names, later:** following a class or table name, or a type value, to the point where it is bounded
  (the `REF TO object` case).

## Decisions (2026-11-24)

**In one line: a closed world for code, an open world for data types.**
- *Closed for code:* classes, methods, function modules, programs and forms are compiled only when the source
  names them statically (a literal, a constant, or a finite set in the method). Anything else is a build error.
  Class RTTI and the `TYPES` declared in classes belong to code and are closed too.
- *Open for DDIC data types:* a dictionary name requested at run time is looked up in the database dictionary and
  takes the RTTI path; RTTC builds types at run time. "Open" means open relative to what the program names; it is
  still bounded by the system definition (the packages), as on SAP.
- *Why the split:* a data type needs no code, so being open costs only metadata; a class needs compiled code, so
  it has to be closed.
- *Where they touch:* code that data triggers (conversion exits). Data types are open, but no statement in scope
  runs code because of a type: exits run only when the source calls them (decision below).

- **Conversion exits: only explicit calls (revised 2026-11-27).** A conversion exit is code named by a domain.
  As far as we know, the statements in which the kernel calls one implicitly are `WRITE` of a field whose type has
  one and `WRITE … TO`; screens and ALV do too, and they are out of scope. Since `WRITE` takes strings only and
  `WRITE … TO` is out of scope ([compiler_roadmap.md](compiler_roadmap.md), "Purpose"), no statement in scope calls an
  exit implicitly. An exit runs where the source says so: a static call of `CONVERSION_EXIT_<x>_OUTPUT` or `_INPUT`,
  compiled with its closure like any other call, or the `ALPHA` option of a string template. A call by a name
  computed from the domain is dispatch by naming convention, refused as such ("Dynamic code").
  *Why:* abap2go's list is stdout, not a report on a screen; the classic list formatting buys nothing there, and
  formatting dynamically typed data with `WRITE` is report territory. Writing the format out in a string template
  makes it visible in the source and keeps every exit a binary can run a static call.
  *Superseded:* the decision of 2026-11-25 (revised that day): exits compiled for static operands and finite sets
  of DDIC names, a manifest per root listing more, and a run-time error for an exit on an unbounded operand that
  nobody listed. That run-time error was the one exception to the guiding principle in this area, and the manifest
  the only code a root named outside its source; both are gone. Before the manifest, an exit on an unbounded
  operand was a build error, which left a root that formats dynamically typed data uncompilable. Compiling every
  exit referenced by a domain in the packages was rejected then and stays rejected: it would put the conversion
  logic of a whole ERP into a small service.

- **Vehicle: an own project, a new compiler on abaplint, output in Go, the environment borrowed from
  open-steamgate.**
  - *Compiler:* written in TypeScript on `@abaplint/core`, **for now**. Node at build time is fine: "standalone"
    applies to the output, not to the compiler, and abaplint is where contributions already go. A hard
    decision, not an obvious one: Microsoft ported the TypeScript compiler itself from TypeScript to Go (2025,
    "Project Corsa"), and the reasons are weighed here.
    - *Why Microsoft moved, and what carries over:* interactive latency (`tsc` in editors on huge monorepos) does
      not apply, since builds happen on import, in batch. Parallelism (shared-memory threads; Node is effectively
      single-threaded) would help, but only matters if build cost does. Ownership points the other way: Microsoft
      ported its own compiler, while the frontend here is abaplint. Porting abaplint to Go would fork it for good,
      losing upstream fixes and cutting abaplint work off from the compiler that needs it. abaplint's
      parser and type checker are the most valuable part being reused.
    - *The real concern is scale:* a 20 GB ERP is far beyond what gogen measured (2,522 files: 190 s, about 10 GB
      heap in its frontend). The design compiles one root at a time and needs only its closure; abaplint's registry
      takes files incrementally, so the closure can grow in rounds. Parsing is fast (about 2,100 files, 207,000
      statements in about 11 s, measured 2026-11-24); the type check is slower and not measured at ERP scale.
    - *Safeguards that keep Go open:* the compiler's own parts (IR, lowering, emitter) are written to be portable,
      file by file, as Microsoft did: a plain-data IR, no JS-specific tricks, simple structure.
    - *Revisit trigger:* build one root's closure out of a large package set, type check included, and measure
      time and memory. If that is unacceptable, look at the closure strategy first; a port to Go is decided on that
      number, not before.
  - *Output:* Go. Borrowing open-steamgate's Go host as the environment settles it; Go also fits on its own
    (garbage collection, a goroutine per session) and gogen's measurements show its speed is right once the value
    model is.
  - *Environment, borrowed:* from open-steamgate's Go host (MIT, © 2026 Alice Vinogradova and contributors), as an
    attributed snapshot, owned from then on, not tracked upstream (109 commits a month to `tools/gogen`): the
    database connection, LUW and per-step connection (`abap/db.go`, `luw.go`, `stepconn.go`), Open SQL to real
    SQL including the dynamic WHERE parser (`irsql.go`, `osqlwhere.go`, `selectdyn.go`, `dbwrite.go`,
    `tables.go`), the lock server (`enq`, `enqnet`, `enqseam`), work processes and sessions (`workpool`,
    `session`, `instance`, `serving`), the HTTP host for `if_http_extension` roots (`abap/icf.go`, `osgw`,
    `cmd/osgo`), and the build-time Node tools (abapGit import, DDIC to schema, seed data). The JS host side
    (Express, the service-worker preview) is not needed.
  - *A seam first:* in gogen the database, LUW and ICF code share a Go package and types with the value model this
    design replaces (`p` as text, `Data{P, T}`). The interface between compiled code and environment (database, LUW,
    locks, jobs, HTTP) is defined first, then each piece is ported behind it, as a module separate from the
    compiler's own runtime (value model and generic rules).
  - *Its gaps become build errors:* Open SQL forms the borrowed lowering does not cover (`FOR ALL ENTRIES`, `JOIN`,
    `GROUP BY`, dynamic clauses, `IS NULL`, run-time `NotCompiled` stubs in gogen) are refused at build time under
    the guiding principle, so the environment's coverage decides which programs compile.
  - *Borrowed knowledge too:* open-steamgate's `ANORMALIES.md` (SAP-vs-open-abap differences) and the test
    classes in `tools/gogen/testdata*` (347 on 2026-11-28) with their expected answers are a source of tests. The compiler
    itself (frontend, IR, emitter, value model) is not taken over as a whole: this design changes its value model,
    its refusal model (build time instead of run time) and its closure model (one root). Its parts are ported one
    by one under the next decision.
  - *Why not a fork (2026-11-25, revised 2026-11-27):* building abap2go on gogen as a base was weighed again. The
    two projects aim at different things: open-steamgate at coverage, running as much existing ABAP as it can and
    refusing the rest at run time; abap2go at precision and speed. The parts where this design differs (the generic
    rules, build-time refusal, the value model, one root per compilation) are the core of gogen's frontend and
    runtime, not an option it could add. A base would therefore be a hard fork: one snapshot of a frontend of about
    46,000 lines, owned from then on and drifting from an upstream that changes daily. Every part taken over has to
    meet the guiding principle anyway, and porting part by part gets most of the same work without that.
    *Superseded:* the 2026-11-25 version also said there was no route to send changes upstream. Reports and
    fixes do reach open-steamgate now ([#1012](https://github.com/oisee/open-steamgate/issues/1012) was answered
    with a fix), so that reason is gone; the decision stands on the difference in aims.
  - *Upstream where the aims overlap (2026-11-27):* correctness bugs found while porting go to open-steamgate as
    issues with a minimal reproducer, and fixes that help its coverage or speed as they are (keyed tables, the cost
    of `p`, the environment pieces taken over) are offered as PRs. A strict mode inside open-steamgate is not
    proposed: it would be a second meaning of ABAP in a project whose aim is coverage, so precision stays
    abap2go's own and nothing here waits on an answer from upstream.

- **Reuse open-steamgate as far as the guiding principle allows (2026-11-25).** Before building something, look
  at how open-steamgate (MIT) does it, and take its code, its rules and its test cases where they fit. What is
  taken is an attributed snapshot pinned to a commit, owned from then on and not tracked upstream.
  - *Taken as it is:* the build-time tools (abapGit import, DDIC to schema, seed data) and runtime pieces with no
    ABAP-visible semantics of their own (compression, checksums, transport).
  - *Taken, then specified (revised 2026-11-25):* pieces whose results depend on the data they are given: the
    environment (database, LUW, Open SQL, locks, sessions, the HTTP host), regular expressions, code pages, JSON
    parsing and HTTP utilities. Each gets its rules written down and tested; where it cannot
    match ABAP for some input, that input must be static so the build can refuse it. Taking them "as they are"
    would have exempted exactly the code where data decides the behaviour (see "Data-dependent differences").
  - *Ported:* the lowering of statements and the rules behind it, re-expressed on abap2go's IR and value model,
    one construct or one file at a time. Its comments record the rule each case follows; they come along,
    reworded to this project's style.
  - *Kept as abap2go's own:* the generic rules and the runtime that implements them (conversion, comparison,
    calculation type, output formatting), the value model, build-time refusal and one root per compilation.
    Where open-steamgate differs from these, the code taken is changed, not the rule.
  - *Its test cases become abap2go's:* a ported construct brings its test classes along. Where an expected answer
    contradicts abap2go's, the case is reopened and settled, not adopted silently.
  - *Done means passing the tests:* a ported part is finished when it passes the tests of the rules it touches.
    That is also where its bugs are caught: two of the kind the guiding principle forbids were found in gogen
    ([oisee/open-steamgate#1012](https://github.com/oisee/open-steamgate/issues/1012), structures merged into one
    type, and [#989](https://github.com/oisee/open-steamgate/issues/989), a leading minus applied to the whole
    expression), both fixed on 2026-11-27.
  - *Attribution:* every port names its source file and the pinned commit in a header comment and in `NOTICE`.
- **Storage: native values, text as UTF-16, no layout (revised 2026-11-25).** Values are native types (`int32`,
  `int64`, `float64`, fixed-point integers for `p`) for the fastest typed code.
  - *Text is UTF-16:* `c`, `n`, `d`, `t` and `string` hold UTF-16 code units, big-endian, in a Go `string`. ABAP
    counts lengths and offsets in UTF-16 code units and orders text by them, so any other encoding gives
    different results for characters outside the Basic Multilingual Plane. That difference depends on the data
    and cannot be refused at build time, so under the guiding principle it is a bug, not a gap. Big-endian makes
    byte comparison equal ABAP's order and keeps the value usable as a Go map key. Text is converted to and from
    UTF-8 only where it enters or leaves the program (console, list, database, HTTP, files).
  - *Its cost, measured as a Go microbenchmark (2026-11-25) against UTF-8 strings:* length and offset access
    become O(1) (0.3–0.6 ns at any length, against 10–370 ns for rune counting over 15–224 characters), ordering
    in ABAP's order costs about the same as plain byte comparison (counting UTF-16 over UTF-8 instead costs 10–15×
    more), equality and hashed key lookup cost 1.1–1.3×, concatenation 1.2–1.7× (twice the bytes for ASCII). The
    conversion at the edges costs about 3 ns per character in a first version; a JSON writer can fold it into its
    escaping pass. As far as we know, the kernel keeps text in UTF-16 too: ABAP strings are slow because of
    interpretation, not because of the encoding, and compilation removes that under either representation.
  - *No layout-dependent operations, for now:* every `CASTING` (`ASSIGN`, `LOOP … ASSIGNING`, `READ TABLE`,
    `TYPE HANDLE`) and offset/length on structures are **build errors**, the character-like cases included. This
    narrows the earlier decision (CASTING between character-like or byte-like flat types) to reach an MVP sooner; gogen
    refuses every CASTING too. A refusal is never a different result, and lifting it later changes no program that
    compiles today.
  - *Fragment views without a layout (2026-12-10).* Moves between flat structures of different types, and between a
    flat structure and an elementary field, are compiled for every move that is valid ABAP;
     abap2go supports the fragment view or rejects it, and
    it supports it. The view follows from the types, so the compiler works it out at build time, and a structure
    stays a typed Go struct (decision "Typed structures in compiled code"): no buffer, no byte layout.
    - A character-like or byte-like fragment whose components line up on the two sides is moved component by
      component, each cut or padded; one whose components end at other places takes the source's components joined,
      cut or padded to its length and cut at its own components, the joined text living only in that move. Within a
      character-like fragment a `c`, an `n`, a `d` and a `t` take each other's characters as they are, without the
      conversion of a move.
    - Numeric, `utclong` and `p` components take the value of the component at their place; a `p` keeps its digits,
      so its decimal point moves with the decimals of the target.
    - A flat structure moved to or from an elementary field, where the conversion rules allow it (an IDoc segment from
      or into `sdata`, a `valuepart` of a BAPI extension, a record of a file), takes the field as a payload: the
      field converted to a `c` as long as the first fragment and cut at the components, or the characters of the
      first fragment joined and converted to the field, as `MarshalText` and `UnmarshalText` do in Go.
    - A move the rules make a syntax error is not checked: valid input is assumed (above), and the check belongs to
      abaplint (arcanist123/abaplint#52 and #32). A project that wants fewer of these moves than ABAP allows (a copy
      between two versions of a type by accident, a structure taken as text) forbids them with a linter, not with the
      compiler.
    - Nested structures are flattened into the fragment view (2026-12-10): the target is a Go composite literal with a
      composite literal of its own per nested structure.
    - Not yet: comparisons by fragment view (step 3 of milestone 2); they
      follow the same rules.
  - *Later:* when a real root needs layout, the candidate is ABAP's byte layout as the native layout of flat data
    (most native types already match it: `int32`, `int64`, `float64`, `x`, and text as UTF-16; `p` and decfloat
    would need their packed forms). Decided then on two measurements: ABAP's structure alignment rules, and the
    cost of packed `p` arithmetic against the fixed-point integers.
- **One root per compilation.** The compiler is invoked for one root (an entry point: an ICF handler, an RFC
  module, a report, …), not for a whole package set, and compiles what that root reaches: one binary per root.
  Everything a root needs follows from its source: with only static names and finite sets (decision below), and
  no conversion exit called implicitly (decision above), nothing is left that the root would have to list
  elsewhere.
  - *Why the costs do not matter:* builds happen on import, automated from the SAP system, so compiling shared code
    once per root is invisible. Disk space is no concern. Memory is not either: SAP also generates a load per
    program and keeps it in memory, and an optimised native binary is a better form of it than unoptimised
    bytecode.
  - *Services shared across roots are environment, as on SAP:* the database, the enqueue lock server, background
    job scheduling (`JOB_SUBMIT` starts another root), the update task, shared memory. No binary carries them.
  - Code a root reaches directly (a local `CALL FUNCTION`, `SUBMIT … AND RETURN` with a literal name) is ordinary
    reachable code and is compiled into that root's binary.
- **Dynamic code names: only static names or a finite set.** For every statement that names code at run time
  (`CREATE OBJECT … TYPE (n)`, `CALL METHOD (c)=>(m)`, `CALL METHOD lo->(m)`, `CALL FUNCTION f` with a variable,
  `SUBMIT (p)`, `PERFORM (f) IN PROGRAM (p)`, `CALL TRANSACTION (t)`), the name must be
  1. a literal or a constant, resolved at build time; or
  2. a finite set the compiler sees inside the method: the name variable is assigned only literals or constants
     (in `IF` / `CASE` branches, say).

  Anything else is a build error. This replaces the type-bound sets, the pragma and the global interface list that
  were discussed before: a compiled program reaches only statically known classes, function modules and programs.
  - `CALL METHOD lo->(m)`: the method name is a code name like any other and follows the same rule. The object
    behind `lo` was created by one of the program's statically known CREATEs, so with a literal `m` the call
    dispatches among the compiled classes that have a method `m`, even when `lo` is `TYPE REF TO object`. If the
    object at run time lacks the method, SAP's `CX_SY_DYN_CALL_ILLEGAL_METHOD` is raised, as on SAP; if no
    compiled class has a method `m` at all, the literal names nothing and the build fails. Measured: 343 of 345
    such calls in the scanned code bases already use a literal or constant; the two computed ones are a unit-test
    runner and a benchmark runner, which call test methods by name (see Open points).
  - A literal or constant naming a class, function module or program that is not in the packages is a **build
    error**. Code written to tolerate a missing class (abapGit's `CALL METHOD ('CL_…')=>…` inside a TRY, so one
    source runs on several releases) is not supported: an AOT build targets one system, so whether the class exists
    is a fixed fact, and such code is hard to maintain and does not need speed. Supporting it would trade the loud
    detection of an incomplete package set for a silent `CATCH` fallback. One exception (2026-12-29): `PERFORM … IF FOUND`
    with names known at build time says itself that the subroutine may be missing, so the statement is skipped then.
  - With one root per compilation, `sy-repid` and `sy-cprog` are constants of the root, so names built from them
    (`|\PROGRAM={ sy-repid }\CLASS=lcl|`, `SUBMIT (sy-cprog)`) count as rule 1.
  - *What it costs* is measured under "What the static-name rule costs" below.
- **DDIC: a static name is compiled, a dynamic name is looked up and takes the RTTI path.** The same rule for
  every dictionary object: tables, views, structures, data elements, domains, table types.
  - *Static:* a DDIC name the source states is compiled from the packages' DDIC XML at build time into typed code
    and descriptors. Nothing is looked up at run time.
  - *Dynamic:* a DDIC name requested at run time (`describe_by_name`, `CREATE DATA … TYPE (n)`,
    `SELECT FROM (n)`, `cl_abap_typedescr` lookups and the like) is looked up in the dictionary held in the
    database, as SAP reads its nametab. A descriptor is built from that metadata, and everything from then on goes
    through the generic RTTI path. The database holds the metadata of every dictionary object of the packages, so
    a dynamic name finds whatever SAP would find in that system.
  - Classes are not covered by this rule; their dynamic names follow the closed-world rules above.
  - *Assumption:* the compiler is given a correct definition of the system, and the database is consistent with
    it. Keeping the database's tables and metadata in step with the packages the binary was compiled from is the
    environment's job, not the compiler's or the runtime's, and an inconsistency there is not a bug AOT added.

- **Generic run-time rules: complete from the start, one implementation per cell.**
  - *Why complete is forced:* a `TYPE any` operand can hold a value whose type came through the open DDIC path at
    run time (`CREATE DATA … TYPE (n)`, `SELECT FROM (n)`), so the compiler cannot bound the operand kinds of a
    generic operation. Refusing unbounded generic operations would make the open world for data exist on paper
    only. And a missing rule cannot be refused at run time, so any gap would be an incorrect dynamic assignment,
    which the guiding principle forbids.
  - *Why it is finite:* the dictionary adds no new kinds. Every DDIC type reduces to one of ABAP's built-in kinds
    (`c n d t x string xstring i int8 b s p f decfloat16 decfloat34 utclong`) plus length and decimals; structures
    and tables follow component rules (fragment views for flat structures). "Complete" means three finite tables:
    conversion (about 16 × 16 cells: `=`, `MOVE`, parameter passing, `MOVE-CORRESPONDING`, table keys),
    comparison (`=`, `<`, `IS INITIAL`, generic `READ … WITH KEY (name)`, `SORT`) and calculation type
    (arithmetic, `COLLECT`, `DIV` / `MOD` / `**`), plus a smaller output-formatting table per kind (string
    templates; `WRITE` takes strings only). Every cell includes its exception (`CX_SY_CONVERSION_NO_NUMBER`,
    `…_OVERFLOW`, …), and
    pairs that are a syntax error with static types are a run-time error with generic ones, as on SAP.
  - *No staging:* the tables are complete before the generic path ships. Growing them kind by kind is not an
    option: dynamic SQL can bring any table's types into any root with a generic operation, and a large system
    uses every kind anyway.
  - *One implementation per cell, used twice:* static operands call the cell directly (typed, fast); generic
    operands look the cell up from the two actual kinds (one lookup per operation). Writing the rules twice would
    let the two drift, and that drift would be exactly a bug AOT added.
  - *Specification:* the keyword documentation's conversion tables give the structure; the abaplint/transpiler
    issues raised while checking it against ABAP are cells worked out one by one (int8 → d/t transpiler#2243,
    p → c #2174, p → n #2175, x → n #2204, decfloat → c #2179, f → p #2209, …), and their snippets become test cases run against the static and the
    generic path.

- **`ASSIGN` by name: member access supported, variable names static.** `ASSIGN` with a dynamic name is two
  features: looking up a member of a structure or object, and looking up a variable of the program.
  1. *Member access by name is supported:* `ASSIGN COMPONENT`, `struc-(comp)` through the descriptor (open data
     path); `ref->(attr)` through attribute tables generated only for the compiled classes that are targets of such
     access; `(c)=>(attr)` with `c` under the static-name rule. Failure behaves as on SAP (`sy-subrc = 4`, visibility
     checked from the calling context).
  2. *Variable names follow the code-name rule:* a literal or a finite set, resolved at build time like an ordinary
     variable reference (the name syntax `a-b`, `a->*`, `C=>attr` is parsed at build time, so the runtime needs no
     name parser). A computed name is a build error. Supporting it would need a per-statement name table over the
     symbols in scope and would keep those variables out of registers; it occurs zero times in the scanned code
     bases. If a real case hits it, the scope-bounded table is the known way to add it.
  3. *`'(PROG)VAR'`:* `PROG` is a code name: static, and in the packages, else a build error. That refuses the
     classic user-exit reach into SAP standard programs (`'(SAPMV45A)XVBAP[]'`), which only makes sense inside
     SAP's own transactions, not in an AOT root. If `PROG` is in the packages but not reachable from the root, it can
     never be loaded in the session, and the assign compiles to `sy-subrc = 4`, as SAP answers for an unloaded
     program. If it is reachable, the runtime checks whether it has been loaded in this session (state it keeps
     anyway for `LOAD-OF-PROGRAM` and class constructors).
  4. *A literal naming something not in the packages is a build error,* as for code (abapGit's
     `ASSIGN ('IF_…=>…')` dependency-avoiding style).

  Measured in the six code bases: 698 `ASSIGN COMPONENT`, 22 member accesses by name, 19 literal variable names,
  4 literal `'(PROG)VAR'` (all into SAP standard programs), 0 computed variable names.

- **Test runners are generated.** ABAP Unit calls test methods by name (`lo_obj->(ls_input-method_name)` in
  open-abap-core's runner), which the static-name rule refuses. For a test root the compiler generates the runner
  itself, with one literal call per `FOR TESTING` method (rule 2): it knows every test class and method anyway.

- **Specialising generic methods: deferred.** A method with a generic parameter (`TYPE any`, `data`, `simple`,
  `clike`, `numeric`, generic-length `c` / `p`, `ANY TABLE`, …) runs on the generic path; when a call site passes a
  statically typed actual, the compiler could emit a typed copy for that type.
  - *Correctness never depends on it.* The complete rule tables and the generic path come first and define the
    semantics.
  - *Safe by construction:* a specialised copy calls the same cells the generic path looks up (one implementation
    per cell), so it cannot behave differently. One trap: an operation invalid for a particular actual type fails at
    run time on SAP, and only when that path runs; the specialised copy must emit the same run-time error, never a
    build error.
  - *Two levels:* (1) type substitution, which makes moves, comparisons and arithmetic typed; mechanical, and it helps
    utility methods and `cl_abap_unit_assert=>assert_equals`. (2) Folding RTTI (`describe_by_data( param )` as a
    constant, loops over components unrolled), which helps serializers and mappers, but is partial evaluation, a
    project of its own.
  - *Risk:* code growth, since a copy per actual type cascades through the generic methods it calls; it needs a
    limit (N types per method, or small methods only). Go's own generics do not help: they instantiate per memory
    shape with a run-time dictionary.
  - *When:* level 1 once the generic path is measured as a bottleneck; level 2 when a real hot path needs it.
    Measure first what a generic operation costs against typed code.

- **Hosting follows open-steamgate; its AOT compiler is ported in parts, not taken as a whole.** Whatever
  open-steamgate provides as host (list processing, the console, the build layout, later the database, LUW, locks
  and HTTP) is reused; its compiler (frontend, IR, emitter, value model) is ported construct by construct under the
  reuse decision above. Decided 2026-11-24 with the first hello world:
  - *Reports* run their basic list through open-abap-gui's classic list processor (`ZCL_GG_HOST_LIST`, MIT),
    ported to the Go runtime, as far as `WRITE` of strings needs it (2026-11-27, see "Conversion exits: only
    explicit calls"): one blank between outputs, `WRITE /` starts a line, no wrap at the list width
    (default 132), lengths count characters, trailing blanks removed per line, the standard page header not
    written. *Reopened 2026-11-25:* as far as we know, list positions count display columns, in which East Asian
    full-width characters take two, so "lengths count characters" is a data-dependent difference (see
    "Data-dependent differences"). Only `START-OF-SELECTION` (explicit or implicit) is supported; every other event is a build error.
  - *Output streams.* Where open-steamgate hands the list over when the program ends, abap2go writes each list
    line to stdout as soon as it is finished: layout only looks at the current line, so a finished line never
    changes. Statements that read or change earlier lines (`READ LINE`, `MODIFY LINE`) are build errors for now.
  - *`if_oo_adt_classrun` is a root kind*, for console programs: an instance is created and `main` runs with
    the console as `out`. `out->write` writes one line at once, unbuffered, formatted as open-steamgate's
    `ZCL_OSD_CLASSRUN_OUT` does (a value converted to string, `name = value` with a name). The interfaces come
    from open-abap-core, in the built-in library package `lib/`.
  - *Build layout* as open-steamgate's osabap: the generated root is `package main` in `cmd/<root>` inside a copy
    of the runtime module, built with `-trimpath` and a stripped binary. No layered packages until build time
    matters.
  - *Release:* the input is checked as `v816`.

- **User settings come from a user config file; a database overrides it.** What ABAP takes from the user master
  record (user name, logon language, date format, decimal notation, time format, time zone) is per user, not per
  process: a service root serves many users at once. Decided 2026-11-24:
  - *Without a database* the settings come from a user config file, one record per user. A run as any user is
    reproduced by giving that user's record; tests run the same program under different records.
  - *With a database* the file is validated against the database and overwritten by it: where the two differ, the
    database's values are used.
  - *Per session, not per process:* the user is chosen when a session starts (a command-line run names it, an
    HTTP root takes it from the request), and `SET COUNTRY` / `SET LOCALE` change the settings for that session
    only. Runtime code that depends on them (`WRITE` formatting first) takes the session's settings as a
    parameter and never reads a global.
  - *Two files:* the user setup (the records above) and the database connection setup (one per deployment).
    Both start as simple as possible.
  - *The user setup holds the customizing too* (2026-11-29): the decimals of a currency, the formats of a country
    and the rules of a time zone, which the format options of string templates read, are sections of the same file
    next to the users, as they apply to every user. No database is needed for them. The runtime ships no tables of
    its own (no ISO 4217 decimals): the file stands for the system's tables, keeping it in step is the
    environment's job, and an empty section behaves as the empty table does. The format is
    [user_setup.md](user_setup.md).

- **Data-dependent differences (review 2026-11-25).** The decisions were reviewed for the kind of bug found in
  text storage: behaviour that depends on data or on the run-time environment, so it cannot be refused at build
  time and would be a silently different result. Each finding below is a bug under the guiding principle until it
  is fixed, refused through a static input, or listed as an exception. Work items are in
  [compiler_roadmap.md](compiler_roadmap.md).
  1. *`**` and floating point functions:* `f` results came from Go's `math.Pow` (`calc.go`), which is not
     correctly rounded, and neither is every C library, so the last bit can differ from ABAP's for some inputs.
     That shows in the text of an `f` and, rarely, in a result rounded into `p`. The same holds for `exp`, `log`
     and the trigonometric functions once added. Fix: an input sweep against expected values; if they differ, a
     correctly rounded implementation or one that matches ABAP's.
     *Decided (2026-11-30):* the keyword documentation calculates `f` in "the binary floating point arithmetic of
     the current platform", and the platform abap2go fixes is the GNU C library's mathematical functions in their
     form without fused multiply-add (or other variants chosen by processor features), ported to Go, so that a
     result does not depend on the machine. Calling the C library at run time is ruled out for the same reason:
     its last bit changes with its version and with the processor. `**`, `exp`, `log`, `log10`, `sinh`, `cosh` and
     `tanh` are ported.
     *Trigonometric functions (2026-11-30):* `sin`, `cos`, `tan`, `asin`, `acos` and `atan` are correctly rounded,
     ported from the CORE-MATH project (MIT licence). The library's own code for them is under the GNU Lesser General
     Public License, which a statically linked executable cannot carry without passing its users the means to relink
     it, and its `sin` and `cos` are not correctly rounded: about one result in 900 differs from the correctly rounded
     one by a unit in the last place, and differently in its forms with and without fused multiply-add and between
     its versions. So no choice of a C library fixes these two to one result, while correct rounding does, on every
     machine. For `tan`, `asin`, `acos` and `atan` the version whose other functions are ported is correctly rounded
     in every case tried, so both choices agree. A difference in the last place does not reach a `p` result field of 12 decimals or fewer in four
     million random arguments.
     *Reviewed (2026-12-01):* "the current platform" means that ABAP itself fixes no last bit for these functions.
     The C library's forms with and without fused multiply-add also differ for `**`, `exp` and `log` (in about one
     random argument in 1,300, 2,200 and 12,000), so one ABAP installation is expected to give other last bits on
     another processor, with another library version or on another operating system. No implementation can match
     "ABAP's" bits, and abap2go does not try to: what it fixes is a result that is the same on every target and less
     than one unit in the last place from the exact value, at little cost. The functions as decided do that. Go's
     `math` package does not reliably: the Go compiler may fuse a multiplication and an addition on arm64, ppc64le,
     s390x and amd64 with `GOAMD64=v3`, so its results can change with the target, and its `math.Pow` is far less
     accurate for large exponents (for bases between 0.5 and 2, up to 8 units in the last place from the ported `**`
     with exponents within 10, 73 within 100 and 524 within 700). It is not faster than the ports either: the ported
     `**` takes about a quarter of the time of `math.Pow`, `exp` half that of `math.Exp`, `log` about two thirds that
     of `math.Log`. Correct
     rounding of the trigonometric functions costs 3 to 5 ns per call over `math.Sin`, `math.Cos` and `math.Atan`,
     and `tan` about four times the time of `math.Tan` (about 40 ns against 11 ns), small next to the moves and
     conversions around a call. The choice is kept as decided; switching the ported functions to correct rounding
     would gain nothing a program can rely on.
     *Decimal floating point (2026-11-30):* `exp`, `log` and `log10` in `decfloat34` reproduce IBM's decNumber
     library, ported to Go, rather than being correctly rounded.
  2. *List columns:* list positions count display columns, not characters (reopened in the hosting decision).
     Fix: a display width per character, as `cl_abap_list_utilities` describes it.
  3. *Behaviour the documentation leaves unspecified:* the order of equal keys after `SORT` without `STABLE`,
     and so which entry `DELETE ADJACENT DUPLICATES` keeps after it; the row `READ TABLE … BINARY SEARCH` finds
     in a table that is not sorted by the search key. ABAP is expected to be deterministic there, and programs
     can depend on it by accident. Decided case by case, speed first (next decision).
  4. *Regular expressions:* gogen's engine is Go's `regexp` with a POSIX emulation; a lookahead fails at run time
     there, and back-references do not exist. A pattern is often run-time data. Fix for the MVP: a pattern
     follows the static-name rule (a literal or a finite set, checked at build time against what the engine
     supports); a computed pattern is a build error.
  5. *Open SQL semantics:* on PostgreSQL or SQLite, the order of text in `ORDER BY`, `<`, `MIN`/`MAX` and
     `GROUP BY` (ABAP expects binary order of code units; PostgreSQL defaults to a locale collation), trailing
     blanks in comparisons, null values against initial values, `LIKE`, and the types and rounding of SQL
     arithmetic and aggregates. Fix: the semantics of Open SQL worked out and tested before
     the translation is ported.
  6. *LUW semantics:* implicit database commits (end of a dialog step, a synchronous RFC, `WAIT`, the HTTP
     response), the order of `PERFORM ON COMMIT`, the update task (V1, V2), `ROLLBACK WORK`. Fix: specified and
     tested before the LUW code is ported.
  7. *Time zones:* ABAP's time zone rules are customizing in the dictionary (the `TTZ*` tables), and user
     settings name its zones (`CET`), not IANA ones. Go's time zone database would differ wherever the two sets of
     rules disagree. Fix: the rules are read from those tables (with a database) or from the user setup (without
     one); Go's time zone database is never used for ABAP time.
  8. *Character properties:* case mapping (`TRANSLATE … TO UPPER CASE`, `to_upper`, case-insensitive `FIND`),
     regex character classes and `SORT … AS TEXT` follow ABAP's Unicode tables and text environment; Go has its
     own Unicode version and no locale collation. Fix: an input sweep over non-ASCII characters; `AS TEXT` and
     `SET LOCALE` stay build errors until specified.
  9. *Per-session state in service roots:* static attributes, class constructors, `LOAD-OF-PROGRAM`, ABAP memory
     (`EXPORT … TO MEMORY`), SAP memory (`SET`/`GET PARAMETER`), `sy` fields and `SET COUNTRY` belong to the
     (internal) session. Every root today runs one session per process, so nothing is wrong yet; in a root that
     serves many sessions, any of them kept as a Go global would leak between users. Decided: all of it is
     session state, passed like the user settings, never a global, before the first service root.
     *Layout (2026-12-23):* the compiler
     generates the session type of each program, a Go struct that embeds `abap.Session` and holds one pointer per class with static attributes, one per
     procedure with `STATICS` and a flag per class constructor. Generated procedures take a pointer to it, runtime functions a
     pointer to the embedded `abap.Session`.
     - The list of a report is in `abap.Session`, so a `WRITE` in any procedure continues it. The global data that a
       compiled subroutine names is in the generated struct; all other data of a report stays local to `main`.
     - The global data of another program whose subroutines are called (`PERFORM … IN PROGRAM`, 2026-12-29) is held like the
       static attributes of a class: one pointer per program, allocated with the start values at the first access. Only the
       data its compiled procedures name is in it. Loading a program does nothing else that can be seen, as one with a
       `LOAD-OF-PROGRAM` block is refused. A call back into the root finds the root's own data.
     - A pointer is nil until the first access, which allocates the statics and sets their start
       values. So a class that a run does not use costs a session 8 bytes. This matters
       because a work area of a wide database table, with hundreds of fields, takes several kilobytes even when initial.
     - A class constructor runs immediately before a call of a static method and before an instance is created. For a
       static attribute it runs at the start of the processing block that names it
       ([keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenconstructor.htm)),
       assumed to hold also where the access itself is not reached. So a static method of such a class asks for
       the flag first and runs the constructor when it is not set, and a block that names static attributes does so for their
       classes at its start. A program without a class constructor has none of these checks.
     - The flag is set before the constructor and those of the superclasses run, as they can use the class themselves.
     - Actual parameters are evaluated before the class constructor of the called method, default values that are
       static attributes and copies for parameters passed by value after it.
     - An exception that leaves a class constructor ends the program: the keyword documentation allows none to be declared,
       as the user of a class does not know whether it is the first one. No `CATCH` around the use takes it.
     - The pointers are read once, at the start of the procedure: a pointer is not replaced while the session lives.
     - The storage is provisional until the calls of milestone 3 are measured, with a structure of 500 fields too: only
       speed and memory depend on it, never a result. Embedding small statics in the session struct, which saves the
       check and one read of memory, is one alternative.
     - Not taken from gogen: its slots, looked up by number and cast from `any` at each use. They are for packages
       compiled separately; abap2go compiles the whole program at once and knows every class.
     - Sessions never share or reuse statics, not even to save the allocation for a stateless request.

- **Exceptions: a panic for class-based ones, a return value for classic ones (2026-12-23, for milestone 3).** Measured
  on a generated Go program with checked calculations, on AMD Ryzen 7 7735HS with Go 1.27.2, medians of five runs:

  | | panic | returned error |
  |---|---|---|
  | 20 nested calls, nothing raised | 74 ns | 86 ns |
  | a structure of 500 fields returned by value | 226 ns | 410 ns |
  | the same written directly into the target | 96 ns | 98 ns |
  | a `TRY`, nothing raised | 26 ns | 3 ns |
  | raised and caught 1 call deep | 460 ns | 3 ns |
  | raised and caught 20 calls deep | 1,840 ns | 91 ns |

  Build time and program size were not measured.
  - *Class-based exceptions* panic, as they do since the bootstrap subset. Nearly every conversion and calculation can
    raise one, so returned errors would split each expression into checked steps, and a check the compiler forgot would
    let the program go on with a wrong result. The normal path is no slower with a panic; a raise costs 0.5 to 2 µs.
  - *Objects:* an exception class is a class as any other, so its object is the pointer of "Objects". Per the
    [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapraise_exception_class.htm), `RAISE EXCEPTION TYPE`
    creates the object only where it is needed. So the raise asks the session's handler stack first (`Session.Wanted`), and an
    exception caught without `INTO` costs no object. An exception the runtime raises gets its object where a reference takes it.
  - *`RAISE SHORTDUMP`* is a runtime error of the Go runtime, not an exception, so no `TRY` sees it. It always creates its object.
  - *What a `TRY` catches* is a package variable: the classes named with all their subclasses, known when the program is built.
  - *Classic exceptions of methods* go to the direct caller only and are often normal control flow. A method that declares
    `EXCEPTIONS` takes a pointer to a variable for the number of the exception as an additional last argument, from which the
    caller sets `sy-subrc` (2026-12-28; an additional result was planned, but then a functional call would no longer be an
    operand). It is `nil` from a caller without `EXCEPTIONS`, and `RAISE` then ends the program. Other methods keep their
    signature.
  - *`CATCH BEFORE UNWIND` and `RESUME`* need the handler to run while the raising procedure still exists, which a
    `recover` is too late for. So the raise looks for the handler on the session's handler stack and calls it before
    it panics, or goes on after `RESUME` without a panic. An exception of the runtime, which panics at once, reaches such a
    handler in the deferred function of the innermost `TRY`: Go runs that before it unwinds the stack.
  - *Exceptions a procedure does not declare* become `CX_SY_NO_HANDLER` at its border, per the
    [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapmethods_general.htm). What each procedure
    declares is a table of the generated code. The raise reads the procedures it leaves from the Go stack, so a call keeps no
    record and costs nothing; the names of the functions are kept by their addresses, as finding them is slow.
  - *Later, if measurements justify it:* a `RAISE EXCEPTION` caught in the same procedure becomes a jump.

- **Parameters: a pointer to the actual parameter, a copy only where it can be observed (2026-12-23).** Subroutines and
  static methods take every kind of completely typed parameter.
  - *By reference* the Go function takes a pointer to the caller's data object, so that both see each other's changes, as in
    ABAP. An elementary parameter that nothing can change during the call is passed as a value. A row given as a table expression
    is passed as the row itself.
  - *By value* the procedure copies the actual parameter when it starts. A structure is not copied when the procedure
    neither changes it, nor calls anything, nor writes a parameter that could be the same data object: then it reads the
    caller's structure in place. Values are passed back behind the last statement, never when an exception leaves the
    procedure.
  - *`RETURNING`* is the result of the Go function and is moved into its target after the call, one copy. Writing directly
    into the target would show a half-built value when an exception leaves the method.
  - *What the call converts or computes* is evaluated into variables of the caller before the call, in the order written.
    A condition `IS SUPPLIED` costs one additional `bool` argument, only for the parameters that are asked. For a `RETURNING`
    parameter it says whether the call uses the result.
  - *Refused:* parameters of generic types and without a type, `TABLES`, an actual parameter that could only end the program
    (a literal for a parameter that the subroutine changes), and, by reference, a subfield other than one with a constant
    offset and length of a local variable, as Go has no pointer to a part of a string.
  - *A row that goes during the call:* where a procedure can remove or write over rows, itself or through one it calls, a
    parameter that gets a row or a part of one through a field symbol, a data reference or a table expression is a reference
    that knows its row (`abap.RefOf`), and every access checks that the row is still there. The program ends instead of
    reading memory that is no longer a row. Every other parameter is a plain pointer without a check.
  - *Rows in rows:* a table whose rows hold tables tells them when a row goes (`Holding`), so that a pointer into such an
    inner table ends with the outer row, and a `LOOP` over it ends too. Only the table types where the program can have such
    a pointer or loop get the function.

- **Calls as operands: hoisted out of the Go expression, in ABAP's order (2026-12-23).** A method can change every data
  object the rest of the statement reads, and ABAP fixes what is read before the call and what after it. Go does not: it
  leaves open whether `g + m()` loads `g` before or after `m`. So a call is not written into the middle of a Go expression
  where that matters.
  - *In a calculation* the calls, and the other operands ABAP computes in advance (table expressions, constructor
    expressions, character-like functions), are assigned to Go variables from left to right; then the calculation reads the
    data objects. A calculation without a call is emitted as before and costs nothing.
  - *Once:* where the Go of a statement names an operand twice (the operand of `BETWEEN`, the position of `INSERT … INDEX`),
    the value is taken into a variable first. The calls in the brackets of table expressions are made before the rows are
    searched, as a search can run more often than it is written.
  - *Only where reached:* what stands behind `AND`, `OR` or `DEFAULT`, in a branch of `COND` or as the upper bound of `BETWEEN`
    is a function literal at its place, so its calls are not made if ABAP does not evaluate it.
  - *Local classes* are compiled as global ones: a static method is a Go function that takes the session, which also holds the data
    objects of the program that the method sees.
  - *Static attributes* are data objects like all others: the lowering turns `class=>attr` into one operand before it
    looks at the statements, so every rule above holds for them without a case of their own, also when a called method changes
    one. Each generated procedure that names attributes of a class reads the pointer of the class once, at its start.
- **Objects: a pointer to a struct per class (2026-12-23).** An object reference is one pointer of 8 bytes, and an object is a Go struct
  with the instance attributes of its class as fields. The representation was chosen for inheritance and interfaces too.
  Four were benchmarked with a generated Go program (AMD Ryzen Threadripper 3970X, Go 1.27.2), medians of
  five runs, most of which spread by 5 to 25 %:

  | | switch on a class number | table of functions | table, object points at itself | Go interface |
  |---|---|---|---|---|
  | virtual call, 1 class | 1.1 ns | 2.2 ns | 2.3 ns | 2.2 ns |
  | virtual call, 2 classes in turn | 2.3 ns | 9.6 ns | 8.1 ns | 7.5 ns |
  | virtual call, 8 classes in turn | 9.6 ns | 10.4 ns | 9.8 ns | 9.3 ns |
  | virtual call, 64 classes in turn | 9.7 ns | 11.6 ns | 10.3 ns | 9.5 ns |
  | interface call, 1 class | 1.3 ns | 5.6 ns | 5.0 ns | 3.0 ns |
  | interface call, 8 classes in turn | 10.5 ns | 13.4 ns | 10.3 ns | 10.3 ns |
  | reading an attribute | 0.7 to 0.8 ns | 0.7 to 1.0 ns | 0.7 to 0.9 ns | 2.2 to 9.5 ns |
  | creating an object | 54 ns, 16 bytes | 106 ns, 24 bytes | 101 ns, 32 bytes | 27 ns, 8 bytes |
  | size of a reference | 8 bytes | 8 bytes | 8 bytes | 16 bytes |

  - *Chosen: the switch.* The struct of a class begins with that of its superclass, so a reference to the superclass is the same pointer.
    A call that can reach several redefinitions goes through a generated function that switches on a number in the object, which is possible because
    abap2go compiles the whole program at once and knows every class. A call that can reach one method only is a direct call.
  - *Inheritance (2026-12-28).* All classes of an inheritance tree share one Go type for their references, a pointer to the struct
    of the root class. So a move from a subclass to its superclass, also of a whole table, converts nothing, and an attribute that a
    subclass declares is read through a pointer conversion without cost (`abap.ObjectAs`). The compiler looks only at classes that the
    program creates objects of: a redefinition in any other is neither a case of a switch nor compiled.
  - *While the constructor of a superclass runs*, the object counts as one of that superclass, per the
    [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapcall_method_meth_super.htm). A constructor
    therefore sets the number in the object and a deferred function sets it back, only in a tree with such switches.
  - Redefinitions share one Go signature, as a switch calls them alike: what one of them needs of a parameter (`IS SUPPLIED`, the row it
    lies in) all of them get.
  - *Interfaces (2026-12-28).* An interface reference is the same pointer of 8 bytes, to a struct that holds the class number only. All
    classes with an interface share it as the root of their Go type, so a move from a class to its interface, also of a whole table,
    converts nothing. A call through the interface switches on the class number among the classes that implement it, and is direct if there is one.
  - *An attribute of an interface* is a field in the struct of each class that implements it, at another place in each. Access through the class is
    direct. Access through the interface goes through a small generated function that returns the address of the field by the class number,
    or reads the field directly if the program creates objects of one such class only. A static attribute exists once for each class that
    implements the interface and is found in the same way.
  - *Names.* A pass in front of the lowering gives each component of an interface its full name, `intf~comp`, and resolves aliases, so
    that everything behind it knows one name for each component.
  - *Casts and type checks (2026-12-28).* `IS INSTANCE OF` is a generated function per class asked for, a switch on the class number
    over the classes that qualify, which the compiler lists as it knows the whole program. The initial reference is decided by its static type
    ([keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenlogexp_instance_of.htm)), so that answer is
    a constant of the call. `?=` and `CAST` use the same function and raise `CX_SY_MOVE_CAST_ERROR`; an assignment to a superclass or
    interface that the static type already has is a plain move. `CASE TYPE OF` is a chain of the same checks on an operand that is evaluated once.
  - *A `CAST` in an expression* finds its object where it stands and keeps the reference in a Go variable; the attribute behind it is
    then read as one behind any other reference. As a target or as the table of a statement it is found before the statement runs, and
    nothing is copied.
  - *`REF TO object`* takes objects of every class, so a program that uses it has one tree: all its classes get the root that classes with
    interfaces have, and with it the class number.
  - An object needs no number where no call and no cast has to switch: creating one of 8 bytes takes 30 ns.
    A struct without attributes gets one byte, as Go gives all empty structs the same address and `=` compares addresses.
  - *An instance method* is a Go function with the object as its last parameter, so that the reference is read and checked behind the
    actual parameters, in ABAP's order.
  - *An attribute* `ref->attr` is a component of the dereferenced object, so every statement takes it the way it takes `dref->comp`. An
    attribute accessed through the initial reference ends the program, a method called through it raises `CX_SY_REF_IS_INITIAL`
    ([keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenobject_component_selector.htm)). `me` is never initial and
    needs no check. A static attribute named through a reference is checked in the same way.
  - *The target of an assignment* is found when ABAP finds it: a source that is computed goes into a Go variable first, because Go would
    evaluate the pointer on the left before the calls on the right.
  - *An instance constructor* is a method that gets the new object. `NEW` gives a Go variable the object, calls the constructor and then hands the
    variable on. The [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapcreate_object.htm) has `CREATE OBJECT`
    assign the reference to its target and call the constructor afterwards, so the target is set in front of the call, and a deferred function
    makes it initial again where an exception leaves the constructor (`abap.DropObject`).
  - *A chained call* keeps the result of each call in a Go variable, which is the object of the next one. An attribute behind a call is
    copied when it is reached.
  - *`table_line->attr`* in `SORT`, `WHERE`, `COMPARING` and a free key reads the attribute in the comparison itself. A key that names the
    reference as well has a second key row, as the operand of the attribute needs an object of its own.
  - Go's garbage collector frees objects; the order in which ABAP would is not visible to a program without weak references.
- **References to local data (2026-12-30):** a Go variable lives as long as something points at it, but a reference to a data object of an
  ABAP procedure is [no longer valid](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenheap_stack_reference.htm) once the
  procedure has ended.
  - *A frame for each call* is an object that a deferred function marks as ended. A reference holds it in the place where it holds the
    row of a table that it points into, so the check for deleted rows is the check for ended procedures too, and costs nothing more.
  - *Only where it is needed.* The compiler follows the field symbols and reference variables of each procedure. A procedure has a frame
    only if a pointer at its data can leave it: by a parameter, an attribute, a component, a table or a global. What the compiler cannot
    follow counts as leaving.
  - *Parameters passed by reference* belong to a caller, which hands its frame on with them where a pointer at the parameter can leave.
- **Events (2026-12-28):** per the [keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abapraise_event.htm),
  `RAISE EVENT` calls the registered handlers one after the other, and the caller goes on behind the last one.
  - *One function per event.* The compiler knows every method declared `FOR EVENT`, so each event becomes a Go function with a loop over the
    registered handlers and a `switch` that calls each one directly, by its number. Nothing is looked up by name, and no parameter is boxed.
    An event without a handler method in the program only evaluates its actual parameters.
  - *Registrations.* The handlers `FOR` one object are a list in that object, so the garbage collector takes them away with it, and an
    object of a class whose events nobody handles has no field for them. Handlers `FOR ALL INSTANCES` and of static events are lists in
    the session. An entry is the number of the handler and its object, and `SET HANDLER` compares nothing else.
  - *Order.* Handlers `FOR` the sender run in front of those `FOR ALL INSTANCES`. ABAP leaves the order within them undefined; abap2go keeps
    a fixed one, mostly that of the registration. A program should not depend on it.
  - *Changes while an event runs.* A handler may register and deregister others, also for the event that is running. The loop finds its place
    by a number that only grows, so nothing is copied when an event is raised (`abap.EventCall`).
  - *Parameters.* The function of the event takes data objects by reference, and each handler gets its own copy, as they are passed by value.
    Calculated operands are evaluated once. A default value is read for each handler.
  - *Exceptions* that leave a handler end the event and reach the one who raised it, by the rules of every other call.
  - *An initial reference* as the handler or behind `FOR` ends the program with `SET_HANDLER_HOBJ_NULL` or `SET_HANDLER_FOR_NULL`.
- **Enumerated types: values of their base types (2026-12-23).** An enumerated type is stored as its base type, an `int32`
  without `BASE TYPE`, so moves, comparisons, keys and `SORT` cost the same as for the base type and need no code of their own.
  - The compiler keeps every enumerated type apart from its base type and from every other one, as only values of the same
    type can be moved or compared.
  - The names of the constants are needed only where a value becomes text, and the list of values only for `CONV` and `EXACT` into
    the type ([keyword documentation](https://help.sap.com/doc/abapdocu_758_index_htm/7.58/en-US/abenconv_constructor_enum.htm)). Both
    are in a descriptor of the runtime, one per enumerated type. Without `VALUE` the value is the position in that list, so
    neither needs a search.
  - The constants are variables of the package that are set before the program starts and never changed.
- **Unspecified but deterministic behaviour: case by case, speed first (2026-11-25).** Where the keyword
  documentation leaves a result unspecified, "behaves exactly as SAP" means any result the documentation allows,
  not what ABAP happens to produce. Unspecified behaviour is an optimisation point: the default is the fastest
  implementation, and each case is decided when its statement is compiled.
  - *Elementary types are not such a case.* Conversions, calculations, comparisons and output formatting of
    elementary values must match ABAP exactly, including what the documentation does not spell out (the value an
    integer target holds after an overflow, the decimals of a `p` result in a `string`). These stay
    exact.
  - *`SORT` without `STABLE`:* the keyword documentation says the sort is unstable by default and that the order
    "can be different depending on the platform or when sorted multiple times", so no order of equal keys is
    promised, not even the same order twice; `SORT … STABLE` is the way to state the order a program needs. abap2go
    sorts stably either way (revised 2026-12-12; first decided 2026-11-25 as the fastest, unstable sort): `SORT`
    copies the key of each row out with its position and sorts these pairs, the position breaking ties,
     which costs nothing next to an unstable sort of the
    rows themselves and is about three times as fast ([compiler_performance.md](performance/compiler_performance.md), "`SORT` by
    the keys copied out"). So a program that depends on the order of equal keys by accident, such as `SORT … BY a`
    followed by `DELETE ADJACENT DUPLICATES … COMPARING a` and then reading fields other than `a`, keeps the first
    row of each key in the order the rows had before the sort. Being stable is one of the orders ABAP allows; no
    option of the build chooses another one.
  - *Not such a case:* whatever the keyword documentation specifies, such as the row a binary search finds among
    several hits, the row `DELETE ADJACENT DUPLICATES` keeps, or the place of a row with a duplicate key in a sorted
    table. abap2go does what the documentation says.
  - *Other cases* (the row `READ TABLE … BINARY SEARCH` finds in a table not sorted by the search key, and any
    found later) are decided the same way when their statement is compiled: first, what the documentation
    specifies; then, the fastest implementation.
  - *Why:* reproducing ABAP's algorithms would cost speed, the goal of AOT, to keep results the language never
    promised. Elementary values are different: they are everywhere, a difference there is silent and spreads, and
    they are fixed already.

- **Documentation enforced behaviour (2026-11-30).** "Behaves exactly as SAP would run the program" means as the
  keyword documentation describes it. Where the documentation states a result, abap2go implements that result.
  Where it leaves a case of an elementary operation open, abap2go defines the result from the documented rules: the
  rule for the neighbouring values, for the other values of the same option or for the other types.
  - *Why:* the documentation is the contract of the language, and a program written against it is to get the
    documented result.
  - Each case is decided when its operation is compiled, first by what the documentation says, then by the rule for the
    neighbouring values.

- **Static operands: the cell is chosen at build time, after control flow is compiled (2026-11-25).** This makes
  "one implementation per cell, used twice" (decision *Generic run-time rules*) concrete.
  - *Where it stands:* the compiler resolves every rule at run time. A move between different types calls
    `abap.Convert` with both types as values, which picks the cell by source and target kind on every call and
    calculates most numeric cells in exact `math/big` arithmetic; an arithmetic expression becomes an `abap.Expr`
    tree that `abap.Calculate` scans for its calculation type, converts and evaluates each time it runs; a comparison
    goes through `abap.Compare` the same way. Only the values are native, and a move between equal types is a
    plain copy. That is the generic path, used for static operands too.
  - *The decision:* for static operands the compiler resolves the rule tables at build time, from the types
    abaplint gives:
    1. each cell of the conversion table is its own Go function on native values (`convIToB(int32) (uint8,
       error)`), and `abap.Convert` dispatches to the same functions, so the rules are written once;
    2. the compiler emits a direct call of the cell for a static move, and `abap.Convert` only for a generic operand;
    3. the calculation type of an expression is fixed at build time (operands and result field); `i`, `int8` and
       `f` compile to native Go operations with overflow checks, `p` and `decfloat34` to direct calls of their
       arithmetic, and the result goes into its field through the conversion cell;
    4. comparisons choose their comparison type at build time in the same way.
  - *The cells as built (2026-12-09):* a cell is `abap.Conv<source><target>(v, from, to) (T, error)`
    (`runtime/go/abap/conv.go`), on the Go value of the source and with both types, from which it reads only what
    the rule needs (the decimals of a `p`, the length of the target, `c` or `string`). The sources come in the
    families of the conversion table whose rules they share: `Text` (`c`, `string`), `N`, `D`, `T`, `Bytes` (`x`,
    `xstring`), `Int` (`i`, `int8`, `b`, `s` as an `int64`), `P`, `F`, `Decfloat`, `Utclong`; the targets are the 16
    elementary kinds. An exception that leaves a value in the target comes wrapped (`left`), so the target after an
    exception is part of the cell. A static move into a variable is `abap.To(&v).Set(abap.ConvIC(...))`; a
    conversion into a temporary (`CONV`, an operand converted to `i` or `string`, a `p` literal) is
    `abap.Must(abap.ConvIC(...))`. A component of a structure, a field of its Go struct since typed structures (next
    decision), is moved and calculated into as a variable is; a subfield, whose type is known at run time only, keeps
    `abap.Move`.
  - *The arithmetic as built (2026-12-09), for `i`, `int8` and `f`:* each operation is a Go function on the native
    value of its calculation type (`runtime/go/abap/arith.go`): `abap.AddI(a, b int32) int32` and the other binary
    operators for `i`, `int8` (`int64`) and `f` (`float64`), `abap.UnaryI(abap.FnAbs, x)` for `-` and the numeric and
    floating point functions, `abap.IpowI(base, n)`; an exception panics. `abap.Calculate` calls the same functions
    for these calculation types, so the rules are written once. The compiler finds the calculation type from the
    types of the operands and the result field; where it is `i`, `int8` or `f` and every operand has its type at
    build time, it emits the calls, each operand converted by its cell, and moves the result into the field by the
    cell of the calculation type (`abap.ResultInt8I` and `abap.ResultFInt8` for the two results that do not go
    through a cell). `x = x + 1` becomes `v_x = abap.AddI(v_x, int32(1))`. An operand that is a subfield, a function
    or a CASE result and a result field that is a component or a subfield keep `abap.Calculate` for now.
  - *round( ), rescale( ), nmax( ) and nmin( ) as built (2026-12-10):* `nmax( )` and `nmin( )` are a function per
    calculation type on the arguments calculated in the order written (`abap.NmaxI`, `abap.NminDecfloat34`, ...,
    and `Nmax` and `Nmin` of `abap.PCalc`), which pick the argument as `abap.Calculate` does; in a `p` calculation
    the bound of the result is the largest bound of the arguments. `round( )` and `rescale( )` make the calculation
    decfloat34 and are `abap.RoundDecfloat34(x, mode, precision, n)` and `abap.RescaleDecfloat34`, the arguments in
    the order the generic path takes them: `val`, then `mode` checked by `abap.RoundingMode` (`abap.RoundHalfUp`
    without one), then `dec` or `prec`. `mode`, `dec` and `prec` are converted by the cell into `i` when they are a
    data object and calculated for an `i` result field otherwise.
  - *Comparisons as built (2026-12-10):* for two data objects whose types are known at build time, the compiler
    takes the comparison type of the pair from the comparison table. Where it is the type of both operands and orders
    as their Go values do, the comparison is Go's operator on the values: two integers of the kinds `i`, `int8`, `b`
    and `s` (as `int64` when the kinds differ), two `string`, two `xstring`, an `x` with an `xstring`, two `d`, two
    `t`, two `utclong`, and two `c`, `n` or `x` of one length, since a field always holds exactly its length.
    `IF sy-subrc = 0` becomes `if (session.Sy.Subrc == int32(0))`. Some pairs call a function of the runtime that
    `abap.Compare` calls for them as well: `abap.CompareC`, `abap.CompareN` and `abap.CompareX` for two fields of
    different lengths, `abap.CompareCString` and `abap.CompareStringC` for a `c` with a `string`, `abap.CompareP` for a
    `p` with a `p` or an integer (exact, on the 128 bits of the values, an integer being `abap.PackedInt`),
    `abap.CompareDecfloat` for two decimal floating point numbers, and `abap.CompareDataFloat` for an `f` with an `f`
    other than the pair that `abap.CompareFloat` orders, or with an integer or a `p` converted by its cell. An
    arithmetic expression in a comparison (and `BETWEEN` with one) is calculated by the functions of its calculation
    type where every operand has its type at build time, and compared in it: `i` and `int8` by Go's operators, `f` by
    `abap.CompareDataFloat`, `decfloat34` by `abap.CompareCalculatedDecfloat34`, and `p` as a calculation of its own
    per operand (`abap.P31` or `abap.CalculateP`) made a comparand by `abap.ComparandP`; `BETWEEN` calculates the
    upper bound only when the operand is not below the lower one, as `abap.MustBetweenCalculated` does. The other
    pairs (text with a number, a date or a time, `d` or `t` with text, `utclong` with text, decimal floating point with
    another number) and operands whose type is known at run time only (a subfield, a function, a `CASE` result) keep
    `abap.MustCompare` and `abap.MustCompareCalculated`.
  - *The arithmetic as built (2026-12-09), for `p` and `decfloat34`:* `decfloat34` calculates on `abap.Decimal`, the
    exact decimal of the generic path, in `math/big`, with a function per operation (`abap.AddDecfloat34`,
    `abap.UnaryDecfloat34`, `abap.PowerDecfloat34`, `abap.IpowDecfloat34`); what goes is the expression tree, its scan
    and the dispatch on the operand types. `p` calculates on `abap.PInterim`, an interim result of at most 128 bits
    without allocation ([p_arithmetic.md](performance/p_arithmetic.md)). A `p` calculation restarts with 63 digits once an
    interim result needs more than 31 before the point, which is a property of the whole expression, so it is
    emitted as a function: `abap.CalculateP(func(pc abap.PCalc) abap.PInterim { return pc.Add(...) })` runs it with
    31 digits and, on that restart, again with 63; its operands are data objects and literals only, so reading them
    twice changes nothing. Where the types of the operands prove that no interim result can need more than 31 digits
    before the point, the compiler calls the methods of `abap.P31` directly instead, without the function and the
    restart. Each operand goes in through `abap.IntOperand`, `abap.PackedOperand` or `abap.TextOperand` (`p`),
    `abap.IntOperandDecfloat34`, `abap.DecfloatOperand` or `abap.FOperandDecfloat34` (`decfloat34`), after the cell
    into `i` or `decfloat34` where the generic path converts too, and the result into its field by a result cell
    (`abap.ResultP<target>`, `abap.ResultDecfloat34<target>`), which the generic path calls as well. `x = x / 3` into
    a `p LENGTH 8 DECIMALS 2` becomes `abap.To(&v_x).Set(abap.ResultPP(abap.P31.Divide(abap.PackedOperand(v_x, 2),
    abap.IntOperand(int64(int32(3)))), abap.TypeP(8, 2)))`.
  - *Same results on both paths:* every test case of the conversions, calculations and comparisons is run against `abap.Convert`,
    `abap.Calculate` and `abap.Compare`, and end to end against compiled code with static operands; the two must
    agree, including the exception and the value a target is left with after it. Since 2026-12-12 a cell that
    raises is a refusal end to end, and its exception is checked through field symbols once they are compiled (see
    "Which failures are refused" in "Goal and scope"); until the refusal is built, the end-to-end runner checks the
    exception as before.
  - *Order:* this comes after `ASSERT` and control flow (`IF`, `ELSEIF`, `ELSE`, `CASE`, `WHILE`, `DO`) are
    compiled. Those decide what programs can be written, and so what can be measured; specialising first would
    optimise a compiler that runs only straight-line code. Until then the run-time path is correct, only slower.
  - *Postponed 2026-12-04, taken up again 2026-12-09:* the static path waited so that the compiler written in ABAP
    could start as soon as possible. It is self-hosted since 2026-12-06, so that reason is gone, and the build time
    of the rule tables now needs it ([compiler_performance.md](performance/compiler_performance.md)): half of the ABAP compiler's
    CPU is the garbage collector, and its allocations come from the generic arithmetic and from structures boxed
    component by component. The static path is the first part of step 2 of milestone 2,
     together with typed structures (next decision).

- **Typed structures in compiled code (2026-12-09).** The static path applied to structured data. Compiled code holds
  a structure of a structured type as a Go struct generated for that type, one field per component in its native
  representation, and a table of a row type as a table of that Go type, so no component is boxed in an interface.
  - *The generic path keeps `abap.Struct`:* the runtime's generic operations and their tests
    build their types at run time, so they keep the `[]any` structure. What the compiled code does on a structure is
    emitted from the static types, component by component (moves, `MOVE-CORRESPONDING`, comparisons, table keys).
  - *One implementation per cell still holds:* the elementary cells stay one Go function each, called by both paths.
    What is emitted per structure is the sequence of those calls over its components. The end-to-end cells run the
    compiled form and the Go runners the generic one, so the two keep agreeing cell by cell.
  - *Field symbols and references* to a component or a row become typed Go pointers into this storage.
  - *Measure after each part:* the elementary static operands go first, then typed structures, each followed by the
    measurement of [compiler_performance.md](performance/compiler_performance.md).
  - *As built (2026-12-10):* structured type n of the IR is the Go struct `sn`, one exported field `F_name` per
    component in the order of the type (exported, so that `abap.Generic` can read it by reflection), with
    `initSn()`, its initial value (the elementary components from the package variable `zeroSn`, a new table per
    table component), and `copySn(v)`, a copy that copies its table components. Table type n is
    `type tn = abap.TableOf[row]`, the Go type of its row, held as `*tn`; a sorted table has `keyTn(a, b *row) int`,
    the order of its key component by component (`abap.Order` on an `i` or a text). The table statements are the
    methods of `abap.TableOf` (`Append`, `Insert`, `ReadIndex`, `ReadKey`, `Modify`, `Delete`, `Lines`) in
    `runtime/go/abap/typed.go`; the rows of a table are elementary or flat structures, so a row moves as a Go value.
    The cells of the end-to-end runner hand their structures and tables to `abap.ReportCell` as they are, which turns
    them into the `abap.Struct` and `*abap.Table` of the generic path (`abap.Generic`) before it checks and writes
    them.
  - *The value model (2026-12-10, step 2.3):* a move into a structure or a table and their `CLEAR` write into the
    existing storage (`moveSn`, `clearSn`, `abap.MoveTableOf`, `Clear`), so that a field symbol or a reference,
    `abap.RefOf[T]` (a typed pointer and the row cell it lies in), stays on what it points at. A row that a field
    symbol or a reference points at has to stay in place while the table changes; only the table types whose rows are
    pointed at somewhere in the program were to hold their rows as cells, as cells for every table made the compiler
    about 30% slower. Revised 2026-12-11: `LOOP AT … ASSIGNING` points at the rows of almost every table, so the
    question is whether a pointer into the rows may be used after the rows were inserted, deleted, sorted, cleared or
    moved into. A table type where it may, a hashed table, and one whose rows are deleted one by one in a loop hold
    their rows in slots that never move (`abap.SlotTableOf`); every other keeps them next to each other
    (`abap.TableOf`), with plain Go pointers into them. Both forms have the same methods, which compiled code calls.
    Compatible table types have one form, as a structure is taken as one of a compatible type in place, with its tables.

- **Integer operands: a floating point value is converted where it is written (2026-12-10).** Where ABAP expects an
  integer, an operand whose type is `f`, `decfloat16` or `decfloat34` at build time is out of scope: abap2go wants the
  conversion written, `CONV i( … )`. The positions are the `off`, `len` and `occ` of the string functions, `index` of
  `segment( )`, `places` and `circular` of `shift_left( )` and `shift_right( )`, `occ` of `repeat( )`, `off` of
  `insert( )`, `min` of `to_mixed( )` and `from_mixed( )`, `max` of `distance( )`, `add` and `off` of `char_off( )`, the
  argument of `bit-set( )` and `bit` of `boolx( )`, `days`, `hours` and `minutes` of `utclong_add( )`, `exp` of
  `ipow( )`, `dec`, `prec` and `mode` of `round( )` and `rescale( )`; in statements the places of `SHIFT`, `OFFSET` and
  `LENGTH` of `FIND` and `REPLACE`, the position and the value of `SET BIT`, the position of `GET BIT`, `n` of
  `DO n TIMES`, and the offset and length of a subfield.
  - *Why:* each of these positions converts its operand by the conversion table, so with a floating point operand
    each must say what an infinity, a NaN, a fraction and a value beyond the range of `i` give, and each needs its own
    cells for them. These are cases no business program relies on. Go and Rust do not convert a floating point value
    to an integer implicitly either: written as `CONV i( … )`, the one documented conversion decides, and a reader sees
    where a fraction is rounded.
  - *What it costs:* valid ABAP is refused. A floating point value as an offset, a count or a number of passes is rare
    in application code, and the change is local. A refusal is never a different result.
  - *What stays:* other types (`i`, `int8`, `p`, `n`, `c`, `string`, ...) keep their implicit conversion. An operand
    of a generic type such as `any`, `numeric` or `simple`, whose type is known at run time only, keeps the documented
    conversion: the generic path converts them, while end to end the cases with a static
    floating point operand are refused and not run. The options of string templates (`WIDTH`, `DECIMALS`, ...) are
    not among the positions.
  - *How the type is known:* a data object, field symbol or constant by its type, the generic `decfloat` counting as
    `decfloat34`; `CONV` and `EXACT` by the type named; a built-in function or a functional method call by its result;
    a calculation by its calculation type, `decfloat34` where an operand has a decimal floating point type, `f` where
    one has type `f` or the calculation has a `**`. So `off = f + 1` and `off = i ** 2` are refused, and
    `off = CONV #( f )` is not. The scope pass, `src/scope/float_integer_argument.ts`.

## What the static-name rule costs (measured 2026-11-24)

Every statement naming code dynamically, found with abaplint's parser (unit tests excluded) in six code bases:
abapGit, open-abap-core, ajson, open-abap-gui, open-abap-odata and open-steamgate's own `src/`. Together about 2,100
files and 207,000 statements.

| Code base | Literal / constant names | Computed names | `obj->(m)` (unaffected) |
|---|---:|---:|---:|
| abapGit (619 files) | 220 | 39 | 333 |
| open-abap-core (404) | 0 | 3 | 5 |
| ajson (17) | 2 | 2 | 5 |
| open-abap-gui (549) | 1 | 10 | 2 |
| open-abap-odata (89) | 0 | 3 | 0 |
| open-steamgate `src/` (415) | 0 | 28 | 0 |

The literal sites compile under rule 1. The 85 computed sites fall into patterns (classified by reading them; a
rough split, not an exact count):

- **A literal hidden in a variable (about a third, rule 2 compiles them):** `lv_class = 'CL_ABAP_CONV_IN_CE'.`
  then `CALL METHOD (lv_class)=>create` (abapGit and ajson do this to avoid a hard dependency), the RAP registry
  named once in a variable, class-level constants, the user exit as a literal or a local class of `sy-repid`.
- **Dispatch by naming convention (prefix + data):** abapGit finds the serializer of each object type as
  `ZCL_ABAPGIT_OBJECT_` plus the type; open-steamgate builds `ZCL_STG_TAB_<table>`. Refused.
- **Dispatch through a registry or configuration row:** the OData service registry creating MPC and DPC from the
  registration, ICF and ADT route tables, RAP entity sources and handlers, APACK manifest providers, background
  job classes, open-abap-gui's transaction registry. Refused.
- **Function modules by name:** abapGit's generic object handling, conversion exits (`CONVERSION_EXIT_<x>_INPUT`
  from the domain), an existence check, a dummy update module. Mostly refused.

**What is sacrificed:** few statements (85 in 207,000), but they sit at the core of frameworks. Application code
rarely computes a class name; frameworks always do. abapGit does not compile (its object serializers are found by
convention, and it tolerates missing classes on purpose), and neither do the OData gateway's service registry, the
route tables or the job framework as written today. **That is an acceptable loss:** code built on dynamic dispatch
is hard to maintain and is not where speed is needed. AOT is for the code that needs speed; supporting this style
would be a large trade-off for code that gains nothing from it.

**The way back within the rule:** generate the dispatch from the configuration objects in the packages, as a
class with one literal per entry (`CASE name. WHEN 'X'. CREATE OBJECT r TYPE zcl_x. …`). That is rule 2, and
open-steamgate already does it for its SEGW and search-help registries. Frameworks then must be generated rather
than configured at run time. Applications are unaffected.

## Open points

None at the moment.

Unspecified but deterministic behaviour was settled on 2026-11-25 (case by case, speed first, elementary types
exact).

Deferred items (computed variable names in `ASSIGN`, specialisation) are reopened only when a real case needs
them. Dynamic exits on unbounded types were settled on 2026-11-25 by a manifest of conversion exits, and on
2026-11-27 made moot: no statement in scope calls an exit implicitly.
