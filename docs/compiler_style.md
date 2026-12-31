# How the compiler's source is written

**Set 2026-12-30.** The ABAP in `compiler/src` is written as [abap_style.md](abap_style.md) says. This document has what holds for the compiler
in addition. Together they replace the language rules of the bootstrap subset ([bootstrap_subset.md](bootstrap_subset.md)), which kept the source
small enough to compile itself for the first time. That is done, and the source is now written for its readers.

The code from before does not follow the guide yet. New code does, and old code is moved one statement of ABAP at a time (see
[Moving the old code](#moving-the-old-code)).

## Language and classes

- The source uses **what the seed compiles**. A feature the seed refuses goes into the compiler first, with a new seed, and into its source afterwards.
- The prefix is `zabap2g_`, and the error class `zabap2g_error`.
- The subjects of the classes are things like the tree of the dump, the Go being written, or `READ TABLE`. The tree, the intermediate
  representation and the Go being written are objects that a class gets in its constructor.
- **One class for each family of statements.** A new statement is a new class and one line where statements are told apart.
- A method that lowers a statement reads its parts, checks them and builds the result by calling three others.
- What one compilation knows is in objects made for it, not in static attributes.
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
- The old code has tens of thousands of findings. New code has none: `npm run lint -- --file "/compiler/src/<name>*.*"`.
- **No `--fix` for all rules on the old code.** The one of `changing_with_reference` would copy the dump and the intermediate representation in
  every call. `--fix-rules block_indentation` only changes the layout.

## Speed

Readable code comes first, and abap2go has to make it fast: **what is slow in this source is slow in every program we compile.** If a rule of
the guide costs time, the reason is found before the code is changed. If the reason is the compiler or the runtime, it is improved there. The
source is made less readable only if that is impossible and the time shows in a whole compilation.

What objects cost was measured before the guide was set (2026-12-30, AMD Ryzen 7 7735HS, Go 1.27.2, medians). The first table finds the third
child of a node of the tree, four reads by index:

| Way | Time |
|---|---|
| static method, the tree passed as a structure (as in the old code) | 33 ns |
| **method of an object that holds the tree** | **34 ns** |
| the same with table expressions, `nodes[ id ]-kind` | 38 ns |
| the same with `READ TABLE … REFERENCE INTO` | 47 ns |
| a new object for each node, which calls the object of the tree | 56 ns |

The second table has the medians of an earlier run, which was slower throughout, so its rows compare only with each other:

| Way | Time |
|---|---|
| append a line: in place; through `CHANGING`; through an object; through chained calls | 31; 32; 31; 35 ns |
| tell two kinds apart: `CASE` on a string; interface with two classes | 8; 4 ns |
| return the four children as a table | 291 ns |

- **Objects are free where they replace parameters**: a method call is direct, and an attribute is read through one pointer.
- Creating an object costs about 20 ns. One for each statement is nothing; one for each access to a node adds up.
- **A reference to a row is slower than a copy of a narrow row.** It carries the row it lies in and what must not be written, and both are set and
  checked in every pass. With a plain Go pointer in their place the same method takes 28 ns. The compiler could use one where the
  reference stays in its method and is only read. Until then the simplest form is right here, too.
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
- **Both work on the same data, never on copies.** There is one intermediate representation for each compilation, an object of
  `zabap2g_ir`, created before the lowering starts. While old code is left, its tables are in a public attribute `data`:
  - The old methods keep their signatures and get it by reference: `CHANGING ir = me->ir->data`. They keep no copy of it across a call of
    new code.
  - The old code reaches the new classes through a reference to the object in its context (`ty_context`), which it passes on already.
  - New code uses `data` only to call old code, and otherwise the methods of the object. The last step makes `data` private.
- Old methods still return 0 or false with a finding. New code turns that into an invalid operand where it calls them. `compile` raises
  `zabap2g_cx_compiler` for a refused program and the report catches it, until the findings are
  a result of `compile`.
- The context, which holds the findings, is shared in the same way, and so is what the old emitter passes on, once a step reaches the Go. The
  dump is only read after its preparation, so a `READ-ONLY` attribute is enough for it.
- `READ TABLE` is first, from the tree to the Go. It shows whether the guide holds and what the classes around it look like, and its compile
  time is compared with that of the old code. The guide is corrected by what it shows.
