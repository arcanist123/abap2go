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

The format grows with the compiler: a table or a column is added when the lowering needs it, never in advance. One
exception: the dump carries every type of milestone 2 (structures, tables and references, decided with its step 2.3
on 2026-12-10), so that the value model is settled before the statements on them are compiled; the lowering refuses
what of them it does not compile yet.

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
| `text` | the token as written, but a name without the escape character `!` in front; `col` is where the name itself starts |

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
| `meta` | abaplint's identifier meta, comma separated: `read_only`, `built-in`, `static`, ... The parameters of an event have `importing,read_only` (since 2026-12-28), as its handlers take them |
| `type` | a type id |

Every data object the world declares is listed, constants and parameters included, also those of a method without an implementation, and every built-in data object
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
the definition of that type (`definitions.tsv`). The words in front of the colon of a chain (`APPEND w TO: t, u.`) are
tokens of each of its statements, at the same row and column, and each of these tokens has its row.
The keyword of `RETURN expr` refers to the `RETURNING` parameter, which it writes (since 2026-12-30).

### `types.tsv`

| Column | Value |
|---|---|
| `id` | |
| `kind` | `c`, `n`, `x`, `p`, `d`, `t`, `i`, `int8`, `b`, `s`, `f`, `decfloat16`, `decfloat34`, `string`, `xstring`, `utclong`, `structure`, `table`, `ref`, `dref`, `enum`, or `other` |
| `length` | `c` and `n` in characters, `x` and `p` in bytes, `enum` as its base type; empty otherwise |
| `decimals` | `p`, and `enum` as its base type |
| `text` | `table` and `other`: abaplint's description of the type, for the message that refuses it; `ref`: the class or interface, upper case, `OBJECT` for `REF TO object` (since 2026-12-28), a local one as `<object>=<name>` with the id of the object that defines it (since 2026-12-23); `string`: the conversion exit of its domain, upper case (added 2026-12-22), which `same` leaves out; empty otherwise |
| `row` | `table`: the type id of the row type; `dref`: the type id of the type referenced; `enum`: the type id of the base type |
| `access` | `table` only: `standard`, `sorted` or `hashed` |
| `unique` | `table` only: `X` for a unique primary key, empty otherwise |
| `same` | the id of the first type that differs from this one only in its name, or in the names of the types it is built from; its own id if there is none |

`b` and `s` are the internal types of `INT1` and `INT2`. A structured type is `structure`, its components are in
`components.tsv`. A table type is `table` (every form since 2026-12-10, milestone 2 step 2.3): standard, sorted and
hashed tables of any row type, with their primary key in `keys.tsv` and their secondary keys in `secondary_keys.tsv`.
The default key is resolved to its components, by the rule of the keyword documentation (`abenitab_standard_key`); so is a standard table without a key addition, which abaplint
reads as a key of no components but which, as the type of a data object, has the standard key. Two table types whose
keys have the same components are the same: no mark says that a key was the default key. A table with a header line,
and a generic table type (`INDEX TABLE`, `ANY TABLE`, a sorted or hashed table without a key), are `other`.
Not carried, as abaplint does not report them: the alias of the primary key (`primary_key ALIAS name`) and `INITIAL
SIZE`, neither of which changes the storage; `DESCRIBE TABLE … OCCURS` reads its value from the declaration.
A data reference, `REF TO` a complete type, is `dref` (added 2026-12-10), with the type it references in `row`;
`REF TO data` and the other generic types are `other`. A field symbol has no type of its own: `definitions.tsv` gives
it the type of its declaration.
An enumerated type is `enum` (added 2026-12-23), with its base type in `row`, `i` where the declaration has none, and
its constants in `enum_constants.tsv`. Two declarations are two types, also where their constants are the same. In the
standard key of a table a component of an enumerated type counts as one of its base type.
A type that is none of the kinds above is `other`, and the compiler refuses what uses it as not compiled yet. The row
type of a table, the type of a data reference and the base type of an enumerated type come before it in `types.tsv`.
Structures and table types declared with different names have a row each (since 2026-12-17), also where everything else
is equal: `VALUE type( … )` is built in its target only if `type` is the target's own type. Equal types of one name share a row. Two
types are the same but for their names if their `same` is equal.
An object reference, `REF TO` a class or an interface, is `ref` (added 2026-12-06, for `CATCH … INTO` and `me`). Local
classes of one name in two objects are two types.

Dictionary structures (`TABL` of class `INTTAB`) and table types (`TTYP`) are typed as abaplint reads their XML, as
the types of the program are: a structure with an `.INCLUDE` with the included components in place, a table type with
the standard key (`KEYDEF` `D`) resolved, with key components (`K`) or with the row as the key (`T`, `table_line`),
and its secondary keys. abaplint reads the empty key (`KEYDEF` `E`) of a table type as a key not specified, so the
writer reads `KEYDEF` from the table type's XML and writes the empty key.

### `components.tsv`

| Column | Value |
|---|---|
| `structure` | a type id, of kind `structure` |
| `name` | the name of the component, lower case; empty for a plain include |
| `type` | a type id |
| `group` | for a group and a plain include, the number of components it spans; empty for a component |

The components of a structured type are rows one after the other, in the order of the type. The type of a component
comes before the structure in `types.tsv`. `INCLUDE TYPE | STRUCTURE` adds the included components as components of
their own, with their suffix; with `AS name` a row for the group `name` follows them (added 2026-12-10): it has the
included structure's type and spans the components right before it, as many as `group` says, the rows of other groups
not counted. A group has no storage: `s-name` is a view of the components it spans. A dictionary include with a group
name gives a group row too, also after the components (2026-12-11): abaplint lists that group in front of them, and
the writer moves it, the side it spans checked by the types of the components.
A plain include, `INCLUDE TYPE | STRUCTURE` without `AS name` or a dictionary `.INCLUDE` without a group name, gives a
row without a name after the components it spans (added 2026-12-18): its type is the included structure's and `group`
says how many components it spans. abaplint's type of the structure has the included components in place and keeps no
trace of the include, so the writer reads it from the declaration, `TYPES`, `DATA`, `CLASS-DATA` or `STATICS BEGIN OF` and the nested structures
in it, or from the fields of the dictionary structure; a type declared as a copy of another, `TYPES t TYPE s`, has the
includes of `s`. An include is laid out as a substructure, so its row tells a type from one of the same components without it.

### `keys.tsv`

| Column | Value |
|---|---|
| `table` | a type id, of kind `table` |
| `key` | the name of a secondary key, lower case; empty for the primary key |
| `component` | the name of a component of the row type, lower case; `a-b` for a component of a nested structure; `table_line` for the row |

The components of a key are rows one after the other, in the order of the key definition. A table with the empty
key has no rows of its primary key.

### `secondary_keys.tsv`

| Column | Value |
|---|---|
| `table` | a type id, of kind `table` |
| `name` | the name of the key, lower case |
| `access` | `sorted` or `hashed` |
| `unique` | `X` for a unique key, empty otherwise |

The secondary keys of a table type are rows one after the other, in the order of their declaration (added
2026-12-10). Their components are in `keys.tsv`.

### `enum_constants.tsv`

| Column | Value |
|---|---|
| `enum` | a type id, of kind `enum` |
| `name` | the name of the constant, lower case |
| `token` | the token of the name in the declaration |

The constants of an enumerated type are rows one after the other, in the order of their declaration (added 2026-12-23).
Their values are read from the declaration, the `VALUE` of the statement the token belongs to.

## Writing and reading

`abap2go dump --input <package> [--input <package>]... --out <folder>` runs the frontend and writes the dump. A build
does the same into `dump/` in its output folder and then compiles from the files it wrote, so every test of the
compiler goes through the format.

The frontend is `src/load.ts` with `src/validation.ts`, `src/check/` and `src/scope/`; `src/dump/write.ts` writes
the dump and `src/dump/model.ts` reads it. These are the only parts that import `@abaplint/core`, the reader
excepted: the lowering and the emitter see the world only through `src/dump/model.ts`.
