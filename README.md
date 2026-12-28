# abap2go

An ahead-of-time (AOT) compiler for ABAP, written in ABAP and emitting Go. It compiles ABAP from abapGit packages
into standalone native executables, with no ABAP application server and no JavaScript runtime. A database, embedded
or external, is allowed.

The compiler is self-hosted: it compiles its own source, and it is built from the Go source it writes for itself.
The ABAP is parsed and syntax-checked by [abaplint](https://github.com/abaplint/abaplint), in a TypeScript frontend
that writes the program as a dump of plain files ([docs/dump_format.md](docs/dump_format.md)); the compiler reads the
dump and writes Go. For hosting (list
processing, the console, the build layout, later the database, LUW and locks) the design follows
[open-steamgate](https://github.com/oisee/open-steamgate).

Status: early. Programs compile as a report or as an `if_oo_adt_classrun` console class, with subroutines, global and local classes with
static and instance methods and attributes, class and instance constructors, chained calls, objects and references to them, enumerated types, parameters of every kind, and class-based exceptions (`RAISE EXCEPTION`, `TRY`, `CATCH`). Compiled are: `DATA`, `CONSTANTS` and
`TYPES` of elementary types, structures and standard, sorted and hashed tables; moves, inline declarations `DATA( )`,
`CONV` and `EXACT`, arithmetic, offset/length access; `IF`, `CASE`, `DO`, `WHILE`, `ASSERT`; the table statements
`APPEND`, `INSERT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP` and `lines( )`; string templates with their format
options, `&&`, `SPLIT … INTO TABLE` and `concat_lines_of( )`; the built-in functions and the string and byte statements
of elementary fields, bit expressions and `DESCRIBE FIELD`; the dataset statements; `WRITE` of strings and
`out->write( )`. Every other construct is refused at build time. Milestones 1 and 2 are reached: in a report, every operation on
elementary fields, structures and internal tables compiles.

## Motivation

We want ABAP to run as a native program, without changing what it does:

- no ABAP application server and no JavaScript runtime: the result of a build is one executable;
- speed from execution, not from a changed language: only what the program can reach is compiled, into typed native
  code, and no language features, authorisation checks or security layers are added;
- safer and faster execution from a smaller language: abap2go refuses on purpose some valid ABAP, such as code it can
  tell at build time will end in a run-time error, so that what it accepts runs without guards for those cases;
- no new bugs from compiling ahead of time: for every program, the compiler either refuses at build time, naming what
  it cannot compile faithfully, or produces an executable that behaves exactly as SAP would run the program. The few
  exceptions are decided one by one and listed in [docs/aot_for_abap.md](docs/aot_for_abap.md).

The design follows from this:

- **Classic modern ABAP is the reference:** the current on-premise language, 7.40 and later. ABAP Cloud is not a
  target.
- **A closed world for code, an open world for data types.** Classes, function modules and programs are compiled only
  when the source names them statically. Dictionary types requested at run time are to be looked up and handled through
  RTTI, as on SAP.
- **One root per compilation.** An entry point (an HTTP handler, an RFC module, a report) and only what it reaches
  becomes one binary.

## What is in the repository

- `src/` - the frontend and the build driver, in TypeScript: loading the packages, abaplint's syntax check and the
  checks that go beyond it (`check/`, `scope/`), the dump writer (`dump/`), and the command line
- `compiler/` - the compiler, written in ABAP, from the dump to Go (`src/`), and its seed (`seed/`): the Go source it
  writes for itself, from which it is built (`npm run seed` writes it again after a change of `src/`)
- `runtime/go/` - the Go runtime of compiled programs: ABAP's types, conversion, calculation and comparison rules and
  output formatting
- `lib/` - the abapGit package that is part of every build: the interfaces a root implements and the exception classes
  the runtime raises
- `examples/` - a report and a console class
- `test/` - end-to-end tests that build and run small programs, taken from the tests of abaplint/transpiler and
  open-steamgate
- `scripts/` - among others, the scripts that build abaplint with the fixes that are not released yet
- `docs/` - design and status:
  - [aot_for_abap.md](docs/aot_for_abap.md): the design, its guiding principle and its decisions
  - [compiler_roadmap.md](docs/compiler_roadmap.md): the next milestone and the compiler's status
  - [bootstrap_subset.md](docs/bootstrap_subset.md): the subset of ABAP the compiler's own source is written in
  - [dump_format.md](docs/dump_format.md): the files between the frontend and the compiler
  - [user_setup.md](docs/user_setup.md): the file with the settings of the users of a compiled program
  - [abaplint_roadmap.md](docs/abaplint_roadmap.md): the work in abaplint, a line of its own
  - [open-abap-roadmap.md](docs/open-abap-roadmap.md): the work items in open-abap-core
  - [open-steamgate-notes.md](docs/open-steamgate-notes.md): measurements of open-steamgate's Go backend, the closest
    prior art

## Getting started

1. Install [Node.js](https://nodejs.org) and [Go](https://go.dev) 1.27 or later.
2. Run `npm install`.
3. Build and run the examples:

   ```sh
   npm run hello       # examples/hello: REPORT zhello. WRITE 'Hello, World!'.
   out/hello/zhello
   npm run classrun    # examples/classrun: ZCL_HELLO, out->write( ... )
   out/classrun/zcl_hello
   ```

4. Compile your own program, one root at a time:

   ```sh
   npm run build
   node build/src/cli.js --input <abapGit package> [--input ...] --root <program or class> --out <folder>
   ```

Output goes to stdout while the program runs: a list line as soon as it is finished, a console line at each
`out->write`. A compiled program runs with default user settings (decimal notation `1.234.567,89`, date format
`DD.MM.YYYY`), or as a user from a user setup file: `out/hello/zhello --user-setup users.json --user alice`. The file
format is in [docs/user_setup.md](docs/user_setup.md).

`npm test` runs the tests and checks the Go runtime with `go vet`. After a change of the compiler's source,
`npm run seed` writes the seed again; CI refuses a seed that does not match the source.

abap2go uses abaplint plus the fixes it needs that are not released yet. They are commits on the branch `abap2go` of the
[abaplint fork](https://github.com/arcanist123/abaplint/tree/abap2go), on their way to abaplint as PRs. `npm install` takes a
build of that branch from the fork's releases (`scripts/abaplint-package.sh` makes a new one). With a checkout of the branch in
`../abaplint-abap2go`, its packages installed, `npm test` compiles that first and tests with it; `ABAPLINT=pinned` keeps the
package. CI always tests with the package.

## License

abap2go is licensed under the [MIT License](LICENSE). It contains code ported or taken from open-abap-gui,
open-abap-core, abaplint/transpiler and open-steamgate, each under the MIT License; see [NOTICE](NOTICE) for what comes
from where and [LICENSES/](LICENSES/) for the license texts.

abap2go brings no SAP license. Make sure you have the right to compile the ABAP code you give it and to run it outside
an SAP system; check your SAP contract before relying on it.

SAP, ABAP and SAP NetWeaver are trademarks of SAP SE; Go is a trademark of Google LLC. abap2go is not affiliated with
or endorsed by either.
