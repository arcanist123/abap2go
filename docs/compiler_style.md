# How the compiler's source is written

**Set 2026-12-30.** This holds for the ABAP in `compiler/src`. It replaces the language rules of the bootstrap subset
([bootstrap_subset.md](bootstrap_subset.md)), which kept the source small enough to compile itself for the first time. That is done, and
the source is now written for its readers.

The test of every rule is the same: **someone who knows ABAP, but not this compiler, understands a method on first reading.**

What is not said here is as in [Clean ABAP](https://github.com/SAP/styleguides/blob/main/clean-abap/CleanABAP.md). The guide differs from it on
purpose in three points: variables, parameters and types have a prefix, attributes and methods of the same object are written with `me->`, and
static components and types of the same class with the name of the class, so that no name hides another ([Names](#names)).

The code from before does not follow the guide yet. New code does, and old code is moved one statement of ABAP at a time (see
[Moving the old code](#moving-the-old-code)).

## Language

- **Modern ABAP, as far as the seed compiles it**: inline declarations, constructor expressions, table expressions, `xsdbool`, method
  calls as conditions, enumerated types, objects and interfaces.
- A feature the seed refuses goes into the compiler first, with a new seed, and into its source afterwards.
- A variable is declared where it gets its value, with `DATA(l_row)` or `FINAL(l_row)`. There is no block of `DATA` at the top of a method.
- **No implicit conversions.** Where the types of source and target differ, the conversion is written: `EXACT` where a value could be lost,
  `CONV` where that is impossible or intended. This holds for assignments, components in `VALUE`, parameters, comparisons and calculations.
  Not written are a literal that fits its target, a value in a string template, and `abap_true` and `abap_false`.
- **No chained statements**: no colon, one statement for each declaration (`TYPES BEGIN OF t_node.`, `TYPES kind TYPE string.`).
- `abap_bool`, `abap_true` and `abap_false` are the built-in ones. A class does not declare its own.
- A flag is tested by itself where it can be: `IF me->tree->has_child( … ).`, not `= abap_true`.
- `nodes[ id ]` for a row that must exist. `READ TABLE` with `sy-subrc` for one that may be missing ([Errors](#errors)).

## Classes

- **A class has one subject**, which its name says: the tree of the dump, the Go being written, `READ TABLE`. A class of more than about
  1,000 lines has more than one.
- **What belongs together is an object, not a list of parameters.** The tree, the intermediate representation and the Go being written are
  objects that a class gets once, in its constructor. A method takes only what is special to the call.
- **One class for each family of statements.** A new statement is a new class and one line where statements are told apart, not a branch in a
  method that knows all of them.
- **No inheritance.** Every class is `FINAL` and has no superclass. Where callers treat several classes alike, these implement an interface, and what
  they share is an object they hold.
- **Static attributes are always written with their class**, also inside it: `zabap2g_tree=>count`, never `count` or `me->count`. What one
  compilation knows is in objects made for it. No `STATICS`.
- A static method is only for a function without state, whose result depends on its parameters alone. Everything else is a method of an object, but
  for a method `create` of a class whose objects cannot always be created ([Errors](#errors)).
- Attributes are private, or `READ-ONLY` where others read them.

## Methods

- **A method does one thing at one level.** A method that lowers a statement reads its parts, checks them and builds the result by
  calling three others.
- It fits on a screen: about 30 lines, and 60 only for a plain `CASE` over kinds. A comment that heads a part of a method is usually the name
  of a method still to be written.
- At most three levels of nesting. Leave early with `RETURN` or `CONTINUE` rather than nest.
- At most four parameters. More are a structure, or an object that is missing.
- `RETURNING` for the result of a method that cannot fail, `EXPORTING` for one that can ([Errors](#errors)). `CHANGING` is rare.

## Data

- **A field means one thing.** Where the meaning of a component depends on a kind, each kind has a type of its own.
- **A closed set of values is an enumerated type**, not a string: a misspelt name is then a syntax error. Strings stay where the dump
  has them, for the kinds of its nodes and types.
- **A property is a component**, not a word looked for in a string of options.
- No setting that changes how a later call works. It is a parameter of that call, or a method with a name of its own.

## Names

- Whole words in the language of the reader: ABAP's for what is read, Go's for what is written.
- A method is a verb with its object (`lower_key`), or a question if it returns a flag (`is_sorted`, `has_child`). A method that only
  returns something has the name of what it returns (`row_type`).
- **Nothing hides anything else**: every name says where it comes from.

| Name | Written |
|---|---|
| local variable, reference or constant | `l_row` |
| field symbol | `<l_row>` |
| parameter: `IMPORTING`, `EXPORTING`, `CHANGING`, `RETURNING` | `i_node`, `e_text`, `c_lines`, `r_result` |
| type of a class | `zabap2g_tree=>t_node`, always with the class, also inside it and in its definition. Only its own `TYPES` statement has `t_node` alone |
| type declared in a method | `t_node` |
| attribute of an object | `me->nodes`, always with `me->`, no prefix |
| static attribute, constant or enumerated constant of a class | `zabap2g_tree=>root`, always with the class, also inside it |
| method of the same object | `me->child( … )` |
| static method | `zabap2g_text=>quoted( … )`, always with the class, also inside it |

- **No attribute or constant of a class starts with one of these prefixes**, so that nothing local can hide it.
- A parameter is named like the attribute it fills, with its prefix: `me->tree = i_tree`.
- ABAP ignores case, so case carries no meaning: words are separated by underscores, and the source is in lower case except for keywords.
- **The namespace first, then what it is**: `zabap2g_tree`. Nothing says that a class is a class. Interfaces and classes share their names, so
  an interface has the general name (`zabap2g_statement`) and its classes the specific ones (`zabap2g_read_table`).
- A class is a noun, an interface what its classes have in common.

## Writing Go

- Go is written through one object that knows about lines and indentation. No tabs and no `APPEND` to a table of lines anywhere else.
- **The Go can be recognized in the ABAP**: whole lines in string templates, in the order of the result.

```abap
me->code->open( |if { l_table }.Lines() > 0| ).
me->code->add( |{ l_row } = *{ l_found }| ).
me->code->close( ).
```

## Errors

As in Go: **an error that can be expected is a value, and a bug ends the program.** We raise no exceptions.

**An error that can be expected** is returned in `e_error`, the last `EXPORTING` parameter, a reference to `zabap2g_error`. The caller takes it and
tests it in the next statement. A method that cannot fail has `RETURNING` instead, so the signature tells the two apart.

```abap
me->read( EXPORTING i_name  = l_name
          IMPORTING e_text  = DATA(l_text)
                    e_error = DATA(l_error) ).
IF l_error IS BOUND.
  e_error = l_error->wrap( |reading { l_name }| ).
  RETURN.
ENDIF.
```

**A bug** ends the program with `ASSERT`: with the condition that must hold, or with a message where no branch should lead, as a message is never
equal to the empty text.

```abap
ASSERT l_count = 1.
ASSERT |unknown kind { l_kind }| = ||.
```

**An exception of a library** is caught where the library is called, and returned as `e_error`.

```abap
TRY.
    e_bytes = cl_abap_conv_codepage=>create_out( )->convert( i_text ).
  CATCH cx_sy_conversion_codepage INTO DATA(l_exception).
    e_error = zabap2g_error=>from( l_exception ).
ENDTRY.
```

- `EXPORTING` parameters are cleared first, as they may still hold what the caller had in them.
- A constructor cannot return an error. A class whose objects cannot always be created has a static method `create` with `e_error`.
- A row that may be missing is read with `READ TABLE` and `sy-subrc`. `OPTIONAL` is only for a row whose initial value is the wanted default.

## What is not compiled

- **A form the compiler does not compile is a result, not an exception.** Whoever notices it adds a finding with the reason to the context
  and returns an operand of the kind `invalid`. A statement that cannot be built is left out.
- The callers go on as with any other operand, without a check after each call. A check that meets an invalid operand adds no finding, so
  that one form gives one finding, and a statement with two such forms gives both.
- After the lowering, the findings decide: if there are any, they are the result, and no Go is written. The code that writes Go
  never sees an invalid operand.
- What the compiler does not expect, such as a broken dump or a kind no branch knows, is an error of the compiler itself ([Errors](#errors)).

## Comments

- A comment says **why**: a rule of ABAP that surprises, a decision, a measurement. What the code does is said by its names.
- ABAP Doc for a class and its public methods: one or two sentences. A comment that has to explain a component for each kind shows
  that a type is missing.
- A comment names nothing that no longer exists, and has no history. That is what git is for.

## Speed

Readable code comes first, and abap2go has to make it fast: **what is slow in this source is slow in every program we compile.** If a rule of
this guide costs time, the reason is found before the code is changed. If the reason is the compiler or the runtime, it is improved there. The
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
