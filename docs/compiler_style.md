# How the compiler's source is written

**Set 2026-12-30.** The ABAP in `compiler/src` is written as [abap_style.md](abap_style.md) says. This document has what holds for the compiler
in addition. Together they replace the language rules of the bootstrap subset ([bootstrap_subset.md](bootstrap_subset.md)), which kept the source
small enough to compile itself for the first time. That is done, and the source is now written for its readers.

The code from before does not follow the guide yet. New code does, and old code is moved one statement of ABAP at a time (see
[Moving the old code](#moving-the-old-code)).

## Language and classes

- The source uses **what the seed compiles**. A feature the seed refuses goes into the compiler first, with a new seed, and into its source afterwards.
- The prefix is `zabap2g_`, and the error class `zabap2g_error`.
- The subjects of the classes are things like the tree of the dump, the Go being written, or `READ TABLE`.
- **The dump, the intermediate representation and the context are structures**, each with a class that has the methods for it. The dump is only
  read after its preparation, so it is passed as `i_dump`. The other two are passed as `c_ir` and `c_context` where a method changes them.
- **The Go being written is an object**, as many methods add lines to it. A class that writes Go gets it in its constructor.
- **One class for each family of statements**, with static methods for the lowering. A new statement is a new class and
  one line where statements are told apart.
- A method that lowers a statement reads its parts, checks them and builds the result by calling three others.
- What one compilation knows is in variables and objects made for it, not in static attributes.
- Names are ABAP's for what is read, and Go's for what is written.
- Strings stay where the dump has them, for the kinds of its nodes and types. Other closed sets are classes
  ([abap_style.md](abap_style.md), "Data").

## Writing Go

- Go is written through one object that knows about lines and indentation. No tabs and no `APPEND` to a table of lines anywhere else.
- **The Go can be recognized in the ABAP**: whole lines in string templates, in the order of the result.

```abap
me->code->open( |if { l_table }.Lines() > 0| ).
me->code->add( |{ l_row } = *{ l_found }| ).
me->code->close( ).
```

## What is not compiled

- **A form the compiler does not compile is a result, not an exception.** Whoever notices it adds a finding with the reason to the context
  and returns an operand of the kind `invalid`. A statement that cannot be built is left out.
- The callers go on as with any other operand, without a check after each call. A check that meets an invalid operand adds no finding, so
  that one form gives one finding, and a statement with two such forms gives both.
- After the lowering, the findings decide: if there are any, they are the result, and no Go is written. The code that writes Go
  never sees an invalid operand.
- What the compiler does not expect, such as a broken dump or a kind no branch knows, is an error of the compiler itself and ends it
  with `ASSERT` ([abap_style.md](abap_style.md), "Errors").

## Lint

`npm run lint` checks the source against the guide, as far as abaplint has rules for it. They are configured in `abaplint.jsonc`, by the sections
of the guide, with the reason for each rule that is off on purpose.

- **The linter is not the abaplint that parses.** abap2go parses with the latest release. The linter is the branch `abap2go-lint` of our fork,
  the state of abaplint with our rules that are not merged yet. `scripts/lint.mjs` names the commit and builds it in `external/`, which takes about a
  minute the first time.
- The old code has tens of thousands of findings. New code has none: `npm run lint` lists no line of its class. The option `--file` is no help
  there, as the linter then reads only those files and knows no type of the others.
- **No `--fix` for all rules on the old code.** It would change tens of thousands of places at once, which nobody can review.
  `--fix-rules block_indentation` only changes the layout. For one class:
  `npm run lint -- --fix --fix-rules block_indentation --file "/compiler/src/<name>.clas.abap"`.

## Speed

Readable code comes first, and abap2go has to make it fast: **what is slow in this source is slow in every program we compile.** If a rule of
the guide costs time, the reason is found before the code is changed. If the reason is the compiler or the runtime, it is improved there. The
source is made less readable only if that is impossible and the time shows in a whole compilation.

What objects cost was measured before the guide was set (2026-12-30, AMD Ryzen 7 7735HS, Go 1.27.2, medians). The first table finds the third
child of a node of the tree, four reads by index:

| Way | Time |
|---|---|
| **static method, the tree passed as a structure** | **33 ns** |
| method of an object that holds the tree | 34 ns |
| the same with table expressions, `nodes[ id ]-kind` | 38 ns |
| the same with `READ TABLE … REFERENCE INTO` | 47 ns |
| a new object for each node, which calls the object of the tree | 56 ns |

The second table has the medians of an earlier run, which was slower throughout, so its rows compare only with each other:

| Way | Time |
|---|---|
| append a line: in place; through `CHANGING`; through an object; through chained calls | 31; 32; 31; 35 ns |
| tell two kinds apart: `CASE` on a string; interface with two classes | 8; 4 ns |
| return the four children as a table | 291 ns |

- **A structure passed on and an object that holds it cost the same.** So speed does not decide between them, the guide does.
- Creating an object costs about 20 ns. One for each statement is nothing; one for each access to a node adds up.
- **A reference to a row is slower than a copy of a narrow row.** It carries the row it lies in and what must not be written, and both are set and
  checked in every pass. With a plain Go pointer in their place the same method takes 28 ns. The compiler could use one where the
  reference stays in its method and is only read. Until then the simplest form is right here, too.
- **A table expression is not passed on directly**, `f( lines[ 1 ] )`: the row goes into a variable first. The parameter points into the row, so
  all tables of this type in the program get rows that never move, each allocated on its own. One such call for a table of strings made the
  whole compiler a third slower. This rule ends when the compiler no longer needs it ([roadmap](compiler_roadmap.md)).
- **Returning a table costs the table**, not the call. A search that needs one child asks for it.

A change to the source is measured with a whole compilation: the ABAP compiler alone, without abaplint and `go build`, on the same source each time,
the old and the new compiler in turns, medians (as in [calls.md](performance/calls.md), "Build time"). `npm run seed` is no measure: it builds
the compiler too, and the number of its rounds varies.

## Moving the old code

- In small steps, each a pull request: one statement, or one class it needs.
- **The Go written for every other program stays the same, byte for byte.** The seed changes, as it is written from the source. A change of the Go is a
  commit of its own.
- **No finding of a refused program is lost or worded differently.** New code may add findings, where the old code stopped at the first one.
- Old and new code work side by side in between. A step removes the old code it replaces.
- **A helper that is replaced does not stay as a method that calls the new one.** Its callers are changed to the new one in the same step. One that returned a
  table built it twice, and a whole compilation took 4% longer.
- **Both work on the same data, never on copies.** The dump, the intermediate representation and the context are structures in the old code, too,
  and its methods pass them on by reference. New code gets the same variables and passes them back to old methods the same way:
  `CHANGING ir = c_ir`.
  - The types stay where they are while old code uses them: `zabap2g_dump=>ty_dump`, `zabap2g_ir=>ty_ir` and `zabap2g_lower=>ty_context`. The
    last step makes each of them the `t_self` of its class.
  - New code changes the intermediate representation and the context only with methods of their classes. The old code still writes the
    components itself.
- The old code that writes Go passes on a table of lines. Where it calls new code, it creates the object for the Go, and appends the lines of
  the object to its table after the call. Its `state` is a structure, and shared like the others.
- Old methods still return 0 or false with a finding. New code turns that into an invalid operand where it calls them. `compile` raises
  `zabap2g_cx_compiler` for a refused program and the report catches it, until the findings are
  a result of `compile`.
- `READ TABLE` is first, from the tree to the Go. It shows whether the guide holds and what the classes around it look like, and its compile
  time is compared with that of the old code. The guide is corrected by what it shows.
