# abaplint as abap2go's frontend: an assessment

How `@abaplint/core` behaves as the parsing and checking frontend of an ahead-of-time compiler, and what that means
for the boundary between abaplint and abap2go. Read from the abaplint source at `33fbeb404`, 2026-11-27; the sections
"What the tree leaves to its reader" and "What abap2go has to do better" are from 2.120.156, 2026-12-30. Related:
[aot_for_abap.md](aot_for_abap.md), [abaplint_roadmap.md](abaplint_roadmap.md).

## What abaplint produces

abaplint's parser output is a concrete syntax tree: `StatementNode`, `ExpressionNode` and `TokenNode`, with the
original tokens kept. It is built for linting, quick fixes and downporting, so it does not produce a canonical,
desugared AST. Some normalisation does happen before abap2go sees the tree:

- **Chained statements** are split into separate statements (`StatementParser.process`); the colon is kept only as
  a back-reference on each `StatementNode`.
- **Macros** are expanded before statements are matched (`expand_macros.ts`).
- **`MOVE … TO …` and `=`** are both the `Move` statement and differ only in their child tokens.

Other variants stay distinct, for example `READ TABLE` and the table expression `itab[ … ]`.

## Ambiguity

Parsing is deterministic, and where more than one parse is possible the order of the alternatives decides, not
symbol information. The result is a well-formed tree, so nothing downstream can tell that it is the wrong one. How
this works, the known cases (internal or database table, macro redefinition, program attributes) and what abap2go
does with each are in [abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md).

## What the tree leaves to its reader

The tree says which statement or expression the code is, but often not what it means. None of this is an error in
abaplint, and except for `DELETE` (the rule `ambiguous_statement`) none of it is reported. Who reads the tree literally
builds a wrong program without a finding.

| What | In the tree | In abap2go |
|---|---|---|
| Priority of operators | A calculation nests to the right in the order it is written: `10 - a - b` is `10 - (a - b)`, `a * 2 + b` is `a * (2 + b)` | done: `flatten` in the lowering makes a list of it and groups it again |
| Priority of `AND` and `OR` | `Cond` is a flat list, and so is `SQLCond` | done for `Cond`; open for `SQLCond` |
| Additions | Loose words among the children, no node: `IN BYTE MODE`, `LIKE LINE OF`, `FOR INPUT` | `shape` for some statements, others still by hand |
| Words of several tokens | `+=` is `+` and `=`, but `&&=` and `?=` are one token; `UTF-8` is three | done where the statement is compiled |
| `NOT` | A word in front of the operand (`NOT a IS INITIAL`), behind it (`a IS NOT INITIAL`), or both | done |
| Constructor expressions | `CONV i( b ) / 2` is one `Source` with the keyword, the type, the parentheses, the body, `/` and `2` side by side | done |
| Comparisons in SQL | `=` has a `SQLCompareOperator`; `LIKE`, `NOT LIKE` and `BETWEEN` are loose words | open |
| `DELETE name FROM …` | Always the statement for internal tables | refused, see [abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md) |

Two more cases in SQL are gaps in abaplint, not a matter of reading, and are raised on the fork:

- a number in the `SELECT` list is a `SQLFieldName`, as a column is
  ([arcanist123/abaplint#727](https://github.com/arcanist123/abaplint/issues/727))
- an SQL expression as a column makes the whole inline table of `INTO TABLE @DATA( )` void, or for some functions the
  component ([arcanist123/abaplint#724](https://github.com/arcanist123/abaplint/issues/724))

## Types and unresolved names

The syntax pass (`5_syntax`) builds a `SpaghettiScope` with identifiers and references (`_reference.ts`).
`Source.runSyntax` computes a type for each source expression, but the type is not stored on the node. Only
references and inferred types are kept. Names that cannot be resolved become `VoidType` or `UnknownType`, and
there are about 550 uses of these in `5_syntax`. This fits abaplint's main users, linting in CI and the transpiler's
JavaScript runtime, where values are boxed and operations are resolved at run time.

## Consequences for abap2go

**Boundary.** abaplint is the stage-0 frontend. Its output is lowered into abap2go's own typed IR, where syntactic
variants collapse into uniform nodes and every expression carries a resolved static type. CST nodes and
`SpaghettiScope` do not reach code generation. Lowering refuses the build on any `Unknown` statement, `VoidType`,
`UnknownType` or unresolved reference.

For the known ambiguous cases, see [abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md).

**Gaps in abaplint.** The refusal at the boundary only catches what abaplint marks as unresolved. It cannot catch
a program that abaplint wrongly accepts, or a tree that is well-formed but means something else. Two kinds of
gaps in abaplint therefore matter directly for abap2go. They are raised as issues on the fork and not fixed from here
([abaplint_roadmap.md](abaplint_roadmap.md), "Rules"):

1. **Parse classification**: a wrong statement or expression chosen by branch order, or a wrong precedence or
   association. Nothing downstream detects these.
2. **check_syntax gaps**: invalid ABAP that abaplint accepts. abap2go adds no check of its own for it: valid input
   is assumed, and each fix in abaplint strengthens that assumption.

Keeping the type computed by `Source.runSyntax` on each node would save abap2go from deriving types again. Whether
this fits upstream is open and would be raised as an abaplint issue first.

Gaps that concern only formatting, quick fixes or downporting have little value for abap2go.

## What abap2go has to do better

open-steamgate builds its Go compiler on the same tree. Its source was read on 2026-12-30 (`2a9d1eb`) for the places
that work around abaplint. Its frontend calls regular expressions in some 200 places, many of them on the text of a
statement, and rewrites the source of `boolx( )` before parsing. Most of the workarounds for real gaps are no
longer needed: it pins 2.120.121, and 2.120.156 has the fixes (`boolx( )` with a logical expression, the value of a
constant that names another constant, the length of literals joined by `&`, the type of `frac( )`, `@ls-comp` in SQL).
Three gaps were left and are raised: [#722](https://github.com/arcanist123/abaplint/issues/722),
[#723](https://github.com/arcanist123/abaplint/issues/723) and
[#724](https://github.com/arcanist123/abaplint/issues/724) on the fork.

What follows from it, the most important first:

1. **SQL gets a typed tree of its own before anything else reads it.** The translation to real SQL is ported from
   open-steamgate (see [aot_for_abap.md](aot_for_abap.md)), but its step from abaplint's tree to its IR tells the forms of
   `SELECT` apart by text, so that step is written anew: `AND` and `OR` by priority, `LIKE`, `BETWEEN` and `IN`
   as operators, numbers told from columns, every column with a type. Until #724 and #727 are released, a
   `SELECT` that needs them is refused; the lowering does not guess the type or the column.
2. **No decision on the text of a statement.** A literal or a name can hold the words of an addition. `shape` compares
   the words with every operand replaced by `_`, so it cannot be misled. New statements use it. The text searches
   left in the lowering (`ASSIGN … ELSE UNASSIGN` is one) move to it when the statement is touched next.
3. **An unknown form is refused, never ignored.** Each statement has to list the shapes it compiles. An addition
   that is not in the list, or that a new abaplint starts to parse, then gives "not supported yet" and not a program
   without the addition.
4. **The quirks stay in one place.** Joining tokens, finding the end of a constructor expression and grouping operators
   are done once, in the first step of the lowering. No later step and no part of the emitter reads abaplint's
   nodes.
5. **Tests that fail when the tree is read literally.** For every row of the table above one test whose result differs:
   `10 - a - b`, `a * 2 + b`, `a OR b AND c` in `IF` and in `WHERE`, `NOT a IS NOT INITIAL`, a literal that
   holds the words of an addition.
6. **No workaround outlives its gap.** A test or a statement that waits for abaplint names the issue, and each new release
   is run against all of them. Most of the ones found in open-steamgate name no issue, so
   nothing shows when they can go.

**Replacing abaplint.** Keeping the typed IR and the lowering rules independent of abaplint's node classes leaves
room to replace the frontend later, for example with a symbol-aware parser. This is not planned work.
