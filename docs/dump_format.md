# The frontend dump

**Decided 2026-11-29.** The compiler does not call abaplint. A frontend runs abaplint and the checks before the
lowering, and writes what the compiler needs as a few TSV files: the concrete syntax tree, the names it resolves and
their types, and the attributes of the objects. The compiler reads only these files. The compiler written in ABAP
reads them (the TypeScript compiler did, until 2026-12-05), so the format is the interface between the two parts and
is kept stable.

The frontend is everything that comes before the lowering in [aot_for_abap.md](aot_for_abap.md): abaplint with the
rules of `src/validation.ts`, the checks of `src/check/` that exist, and the scope pass. A world with a finding is
refused there, with every finding, and no dump is written. A dump therefore describes a world that passed the
frontend. The compiler assumes it is valid ABAP (see "Valid input is assumed" in [aot_for_abap.md](aot_for_abap.md)).

The format grows with the compiler: a table or a column is added when the lowering needs it, never in advance.
What is below is what milestone 1 needs.

## Files

A dump is a folder with the files below. Each file starts with one header line that names the columns, then one row
per line. Columns are separated by a tab. Within a value, `\` is written `\\`, a tab `\t`, a line feed `\n` and a
carriage return `\r`; nothing else is escaped. An empty value means "none". The ids of a file are 1, 2, 3, … in the order of
its rows, so the row of an id is found by its position. A column that refers to another file holds that file's id.

The rows are flat on purpose: each file reads into an internal table with one line type, the links between them are
ids, and nothing needs a recursive parser.

### `objects.tsv`

| Column | Value |
|---|---|
| `id` | |
| `type` | the object type of abapGit: `PROG`, `CLAS`, `INTF`, `DTEL`, `DOMA`, ... |
| `name` | upper case |

Every object of the world is listed, the built-in library included.

### `attributes.tsv`

| Column | Value |
|---|---|
| `object` | an object id |
| `key` | below |
| `value` | |

A key that can occur more than once (`INTERFACE`, `METHOD`) has one row per value, in the order of the source.

| Object type | Key | Value |
|---|---|---|
| `PROG` | `SUBC` | the program type of the abapGit XML (`1` executable, ...) |
| `CLAS` | `SUPER` | the superclass, upper case |
| `CLAS` | `ABSTRACT` | `X` for an abstract class |
| `CLAS` | `INTERFACE` | an interface the class implements itself, upper case |
| `CLAS` | `METHOD` | a method the class defines, upper case |
| `DTEL` | `DOMNAME`, `OUTPUTLEN`, `CONVEXIT` | the fields of the abapGit XML of the same names |
| `DOMA` | `OUTPUTLEN`, `CONVEXIT` | the fields of the abapGit XML of the same names |

A key with an empty value has no row.

### `files.tsv`

| Column | Value |
|---|---|
| `id` | |
| `object` | an object id |
| `name` | the file name, as the build reports it in a finding |
| `main` | `X` for the main source of the object |

Only the ABAP source files are listed.

### `tokens.tsv`

| Column | Value |
|---|---|
| `id` | |
| `file` | a file id |
| `row` | from 1 |
| `col` | from 1 |
| `text` | the token as written |

The tokens of a file are listed in the order of the source, and ids grow in that order. A token ends on its row at
`col` plus the length of `text`. Two tokens are written next to each other when the second starts where the first
ends, otherwise with one blank between them: that is how the compiler joins tokens into text, as abaplint's
`concatTokens` does.

### `nodes.tsv`

| Column | Value |
|---|---|
| `id` | |
| `parent` | a node id, empty for the root of a file |
| `level` | `structure`, `statement`, `expression` or `token` |
| `kind` | the name of abaplint's class for the node: `If`, `Move`, `Source`, ...; for a token node the class of the token: `Identifier`, `Punctuation`, ... |
| `first` | the first token, a token id |
| `last` | the last token, a token id |

Each file with source has one root, the structure of the file. The nodes are listed depth first, a parent before
its children, and the children of a node in the order of the source, so ids grow in that order. `kind` is only
unique together with `level` (a `Data` statement and a `Data` structure are not the same node). The kinds are
abaplint's, so they can change with an abaplint release, and the compiler is checked against the release that
`package.json` pins.

### `definitions.tsv`

| Column | Value |
|---|---|
| `id` | |
| `name` | as declared, lower case |
| `token` | the token that declares it, empty for a built-in data object (`sy`, `space`, `abap_true`, ...) |
| `meta` | abaplint's identifier meta, comma separated: `read_only`, `built-in`, `static`, ... |
| `type` | a type id |

Every data object the world declares is listed, constants and parameters included, and every built-in data object
that a reference names. The built-in `me` and `super` of each class are definitions of their own, of a reference to
that class and to its superclass.

The type of each constructor expression `CONV` and `EXACT` is a definition too (added 2026-12-06, for the lowering of
`CONV` and `EXACT`): its token is the token of the type, `#` or the type's name, its name that token, its meta
`type` and its type the one abaplint gives the expression, the type of the target for `#`.

### `references.tsv`

| Column | Value |
|---|---|
| `token` | a token id |
| `definition` | a definition id |

Every token that names a data object, read or written, has one row, the name in its own declaration included.
The definition is the one that is visible at that token. The token of the type of a constructor expression refers to
the definition of that type (`definitions.tsv`).

### `types.tsv`

| Column | Value |
|---|---|
| `id` | |
| `kind` | `c`, `n`, `x`, `p`, `d`, `t`, `i`, `int8`, `b`, `s`, `f`, `decfloat16`, `decfloat34`, `string`, `xstring`, `utclong`, `structure`, `table`, `ref`, or `other` |
| `length` | `c` and `n` in characters, `x` and `p` in bytes; empty otherwise |
| `decimals` | `p` only |
| `text` | `table` and `other` only: abaplint's description of the type, for the message that refuses it; `ref`: the class or interface, upper case |
| `row` | `table` only: the type id of the row type |
| `access` | `table` only: `standard` or `sorted` |
| `unique` | `table` only: `X` for a unique primary key, empty otherwise |

`b` and `s` are the internal types of `INT1` and `INT2`. A structured type is `structure`, its components are in
`components.tsv`. A table type is `table` in two forms only, those of the subset of the compiler's own source
([bootstrap_subset.md](bootstrap_subset.md)): `STANDARD TABLE OF … WITH EMPTY KEY`, and `SORTED TABLE OF … WITH
[NON-]UNIQUE KEY` with components of the row as the key (`table_line` excluded), each without secondary keys or a
header line. Its key is in `keys.tsv`, none for a standard table. Every other table type is `other`: hashed tables,
the default key (also a table type without a key addition), a key of its own on a standard table, `table_line` as the
key, secondary keys. A type that is none of the kinds above is `other`, and the compiler refuses what uses it as not
compiled yet. The row type of a table comes before the table in `types.tsv`. Equal types may share a row; nothing may
rely on that.
An object reference, `REF TO` a class or an interface, is `ref` (added 2026-12-06, for `CATCH … INTO` and `me`).

### `components.tsv`

| Column | Value |
|---|---|
| `structure` | a type id, of kind `structure` |
| `name` | the name of the component, lower case |
| `type` | a type id |

The components of a structured type are rows one after the other, in the order of the type. The type of a component
comes before the structure in `types.tsv`.

### `keys.tsv`

| Column | Value |
|---|---|
| `table` | a type id, of kind `table` |
| `component` | the name of a component of the row type, lower case |

The components of the primary key of a sorted table are rows one after the other, in the order of the key
definition. A standard table (with the empty key) has no rows.

## Writing and reading

`abap2go dump --input <package> [--input <package>]... --out <folder>` runs the frontend and writes the dump. A build
does the same into `dump/` in its output folder and then compiles from the files it wrote, so every test of the
compiler goes through the format.

The frontend is `src/load.ts` with `src/validation.ts`, `src/check/` and `src/scope/`; `src/dump/write.ts` writes
the dump and `src/dump/model.ts` reads it. These are the only parts that import `@abaplint/core`, the reader
excepted: the lowering and the emitter see the world only through `src/dump/model.ts`.
