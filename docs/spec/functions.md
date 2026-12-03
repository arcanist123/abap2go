# Built-in functions and string statements

The text, byte, length, bit and `utclong` functions of milestone 1 and the string and byte processing statements, one
section per subject in the order of the [compiler roadmap](../compiler_roadmap.md): what a function or statement form
takes, the type and value of its result, its exceptions and what else it sets. The keyword documentation is the
source; where it leaves a case open, the expected behaviour is worked out from its rules for the neighbouring cases
and from experience, and decided as "Documentation enforced behaviour" in [aot_for_abap.md](../aot_for_abap.md) says.

Specified so far: [case mapping](#case-mapping), [lengths and character order](#lengths-and-character-order), [parts and rearrangements](#parts-and-rearrangements).

## Case mapping

`to_upper`, `to_lower`, `to_mixed`, `from_mixed` (`abencase_functions`) and `TRANSLATE … TO UPPER CASE` and `TO
LOWER CASE` (`abaptranslate`). The other form of `TRANSLATE`, `USING`, is specified with the characters moved and
exchanged.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`case_upper.tsv`](../../runtime/go/abap/testdata/case_upper.tsv) | 1,195 | the mapping to upper case, code unit by code unit |
| [`case_lower.tsv`](../../runtime/go/abap/testdata/case_lower.tsv) | 1,178 | the mapping to lower case |
| [`case_functions.tsv`](../../runtime/go/abap/testdata/case_functions.tsv) | 3,597 | the four functions: values of every character-like kind, `sep`, `case`, `min`, exceptions, order |
| [`case_translate.tsv`](../../runtime/go/abap/testdata/case_translate.tsv) | 45 | `TRANSLATE`, subfields as targets included |

All run on the generic path (`runtime/go/abap/case_test.go`) and end to end (`test/cells/`).

### The mapping

- One UTF-16 code unit is mapped to one, so a result is as long as its operand. The tables list every code unit of the
  Basic Multilingual Plane that is changed; every other one stays, the surrogates among them, so case does not change
  outside the Basic Multilingual Plane.
- The two tables are not the inverse of each other: `ǅ` is `Ǆ` in upper case and `ǆ` in lower case, `ς` and `σ` are
  both `Σ` in upper case, the dotless `ı` is `I` in upper case, `İ` is `i` in lower case. `ß` has no upper case, `ẞ`
  has the lower case `ß`.
- The mapping does not depend on the text environment language: it is the same for a Turkish or Lithuanian one.
- **An upper case letter** is a code unit that has a lower case, one that `case_lower.tsv` lists. This is what
  `from_mixed` inserts separators before and what the argument `case` asks about. `ǅ` is one.
- The case-insensitive operators `CS`, `NS`, `CP`, `NP` ([comparison.md](comparison.md)) and `CASE = UPPER` and `CASE
  = LOWER` of string templates ([templates.md](templates.md)) use the same mappings.

### Operands

| Argument | Valid | Taken as |
|---|---|---|
| `val` | `c`, `n`, `d`, `t`, `string`: data objects, literals, string expressions, templates, character-like functions | without trailing blanks for `c`, `n`, `d`, `t`; a `string` as it is |
| `sep` | the same | the same, all of it: `_.` is a separator of two characters |
| `case` | a data object or text field literal of `c`, `n`, `d` or `t` | its first character; a blank one counts as a lower case letter |
| `min` | a numeric expression position of type `i` | converted to `i` by the conversion table |

Anything else is a syntax error, numbers, byte-like data objects and calculations as `val` or `sep` among them. Every
function returns a `string`.

`sep` defaults to `_`, `min` to 1.

`val` of the four functions is expected to take a constructor expression whose result is not character-like too, converted
to `string` as the string template gives it, as for `cmax` and `cmin` ([below](#operands-and-results), where the
cells are).

### Checks

1. The arguments are evaluated; a subfield outside its field raises `CX_SY_RANGE_OUT_OF_BOUNDS`.
2. An empty `sep`, among them a flat one that holds blanks only: `CX_SY_STRG_PAR_VAL`.
3. `min` is converted to `i`: `CX_SY_CONVERSION_OVERFLOW` beyond its range and for an `f` special value,
   `CX_SY_CONVERSION_NO_NUMBER` for text that is no number and for a decimal floating point special value.
4. A negative `min`: `CX_SY_STRG_PAR_VAL`.

Checks 2 to 4 are made for an empty `val` too.

### `to_upper` and `to_lower`

Every code unit of `val` is mapped.

### `to_mixed`

1. An empty `val` gives an empty string.
2. The first character is kept as it is. With `case`, it is mapped to upper case if `case` starts with an upper case
   letter, to lower case otherwise.
3. The other characters are taken from left to right. `sep` is looked for in `val` as a whole and as it is, case
   included. It is removed where
   - at least `min` characters follow the start of the string, or the last separator removed, and
   - a character follows it.

   The character behind a removed separator, after all of it, is mapped to upper case, whatever it is: `a_1b` gives
   `a1b`, `ab_.cd` with `sep = '_.'` gives `abCd`. With `min` 0, a separator that directly follows a removed one is removed as well (`a__b` gives `aB`); otherwise it is that
   character and stays (`a__b` gives `a_b`).
4. Every other character is mapped to lower case.

So `ab_` stays `ab_`, `_ab` stays `_ab`, `abcAd` with `sep = 'A'` gives `abcD`.

### `from_mixed`

1. The characters of `val` are taken from left to right. Before an upper case letter other than the first character,
   `sep` is inserted where at least `min` characters follow the start of the string, or the last separator inserted.
2. The characters of `val` are mapped to upper case without `case` or if `case` starts with an upper case letter, to
   lower case otherwise. The inserted separator is all of `sep` as it is: `abCd` with `sep = 'x'` gives `ABxCD`, `aB` with
   `sep = '_.'` gives `A_.B`.

With `min` 0, every upper case letter from the second character on takes a separator.

### `TRANSLATE … TO UPPER CASE` and `TO LOWER CASE`

- The target is a changeable data object of type `c`, `n`, `d`, `t` or `string`, or a subfield of a flat one
  ([substring.md](substring.md)). Anything else is a syntax error.
- Every code unit of the target is mapped in place; its length and its trailing blanks stay. The digits of `n`, `d`
  and `t` have no case.
- `sy-subrc` and `sy-fdpos` are not set. A subfield outside its field raises `CX_SY_RANGE_OUT_OF_BOUNDS`, and the
  field is left unchanged.

### Compiler status

Not compiled yet (step 9 of the milestone). abaplint refuses a `case` that is not a `c` of length 1
(arcanist123/abaplint#95); those cells are listed as pending end to end.

## Lengths and character order

`strlen`, `numofchar`, `charlen` (`abenlength_functions`), `xstrlen` (`abendescriptive_functions_binary`), `cmax`,
`cmin` (`abencmax_cmin_functions`) and `distance` (`abendistance_functions`). `dbmaxlen` is not part of milestone 1.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`length_functions.tsv`](../../runtime/go/abap/testdata/length_functions.tsv) | 347 | the four length functions: every kind of operand, blanks, surrogates |
| [`extremum_functions.tsv`](../../runtime/go/abap/testdata/extremum_functions.tsv) | 829 | `cmax` and `cmin`: two to nine arguments, blanks, order, constructor expressions |
| [`distance.tsv`](../../runtime/go/abap/testdata/distance.tsv) | 1,916 | `distance`: values, `max` of every kind, exceptions, order |

All run on the generic path (`runtime/go/abap/length_test.go`, which also has the cases with halves of a surrogate pair
that a text file cannot hold) and end to end (`test/cells/`).

### Operands and results

| Function | Argument | Valid | Taken as | Result |
|---|---|---|---|---|
| `strlen` | unnamed | character-like | without trailing blanks for `c`, `n`, `d`, `t`; a `string` as it is | `i` |
| `numofchar` | unnamed | character-like | without trailing blanks, a `string` too | `i` |
| `charlen` | unnamed | character-like | as a whole, trailing blanks included | `i` |
| `xstrlen` | unnamed | byte-like: `x` and `xstring` data objects, subfields, `&&` of them, constructor expressions | as a whole | `i` |
| `cmax`, `cmin` | `val1`, `val2`, up to `val9` without a gap | character-like | as `val` of `to_upper` | `string` |
| `distance` | `val1`, `val2` | character-like | the same | `i` |
| `distance` | `max`, optional | a numeric expression position of type `i` | converted to `i` by the conversion table | |

- *Character-like* is a data object, literal, subfield or string expression of `c`, `n`, `d`, `t` or `string`, or a
  character-like function. A number, a calculation or a numeric function there is a syntax error, as is anything
  byte-like.
- For `val1` to `val9` of `cmax` and `cmin`, also a constructor expression whose result is not character-like: it is
  converted to `string` as the string template gives it (`|{ x }|`, [templates.md](templates.md)), so `-12` for an
  `i`, not the `12-` of a move. The length functions and `distance` take none (a syntax error).
- The arguments of the length functions are unnamed: `strlen( val = c )` is a syntax error. Those of the others are
  named, in any order.
- No function here sets `sy-subrc` or `sy-fdpos`. A subfield outside its field raises `CX_SY_RANGE_OUT_OF_BOUNDS`.

Every character and length is counted in UTF-16 code units: a character outside the Basic Multilingual Plane counts
two. Only U+0020 is a blank; U+00A0, U+3000, tabs and line feeds stay.

### `strlen`, `numofchar`, `xstrlen`

The number of characters of the operand as it is taken, or of bytes: an `x` field has its full length. `strlen` and
`numofchar` differ only for a `string` ending in blanks.

### `charlen`

The number of code units of the first character: 2 where the operand starts with a high surrogate followed by a low
one, 1 for any other first character, half a pair among them, and 0 for an empty `string`. A blank flat field starts
with a blank and gives 1.

### `cmax`, `cmin`

The greatest or smallest argument. Texts are compared code unit by code unit from the left, and the first difference
decides; a text that is the start of a longer one is the smaller. Nothing is padded, so the `string` `a ` is greater
than `a`. The order is that of the code units, not of the code points: a surrogate pair is smaller than U+E000. The
locale plays no part.

### `distance`

1. The arguments are evaluated.
2. With `max`, it is converted to `i`: `CX_SY_CONVERSION_OVERFLOW` beyond its range and for an `f` special value,
   `CX_SY_CONVERSION_NO_NUMBER` for text that is no number and for a decimal floating point special value.
3. A `max` of 0 or less: `CX_SY_STRG_PAR_VAL`.
4. The result is the Levenshtein distance of the two texts in code units (so the distance of a character outside the
   Basic Multilingual Plane from `a` is 2), or `max` where the distance is greater.

With `max`, the runtime computes only the part of the table that can stay below it, so the time is at most the shorter
length times twice `max`, plus the length of the longer text.

### Compiler status

`strlen` is compiled as an operand of arithmetic expressions and comparisons and as the source of a move; the others
wait for step 9 of the milestone. That step also settles the order of exceptions where arguments are expressions: in
`cmax` and `cmin`, a subfield outside its field is expected to raise before an expression argument written ahead of
it does, while `distance` evaluates its arguments from `val1` on. abaplint refuses `val8`, `val9`, `max` and the
constructor expressions above (arcanist123/abaplint#96); their cells are listed as pending end to end.

## Parts and rearrangements

`substring`, `substring_from`, `substring_after`, `substring_before`, `substring_to` (`abensubstring_functions`), `repeat`,
`reverse` and `insert` (`abenrepeat_functions`, `abenreverse_functions`, `abeninsert_functions`). The `pcre` and
`regex` forms of the search variants are not part of milestone 1.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`parts_functions.tsv`](../../runtime/go/abap/testdata/parts_functions.tsv) | 1,336 | `substring`, `repeat`, `reverse`, `insert`: every kind of `val`, `off`, `len` and `occ` at and beyond the boundaries, numeric arguments of other kinds, the order of the checks |
| [`substring_search.tsv`](../../runtime/go/abap/testdata/substring_search.tsv) | 6,091 | the four search variants: `sub`, `occ`, `len`, `case`, blanks, empty operands, characters outside the Basic Multilingual Plane, the order of the checks |

All run on the generic path (`runtime/go/abap/strparts_test.go`) and end to end (`test/cells/`).

### Operands and results

| Argument | Valid | Taken as |
|---|---|---|
| `val`, `sub` | character-like: data objects, literals, subfields, string expressions, templates, character-like functions | without trailing blanks for `c`, `n`, `d`, `t`; a `string` as it is. So a blank flat `sub` is empty |
| `off`, `len`, `occ` | a numeric expression position of type `i` | converted to `i` by the conversion table |
| `case` | `abap_true` or `abap_false` | `abap_false` ignores case |

Every function returns a `string`. The arguments are named, in any order, but for the unnamed `val` of `reverse`. No
function sets `sy-subrc` or `sy-fdpos`. Characters, offsets and lengths are UTF-16 code units: a character outside the
Basic Multilingual Plane counts two, and a result can end between its two halves.

The numeric arguments are converted from the left, `off` or `occ` before `len`, and the first conversion that fails
raises its exception (`CX_SY_CONVERSION_OVERFLOW`, `CX_SY_CONVERSION_NO_NUMBER`), for an `f` special value and a
decimal floating point special value too ([special_values.md](special_values.md)). An empty text is 0.

### `substring`

The part of `val` that starts at `off` (default 0) and is `len` characters long (default: up to the end). `off` or
`len` must be given. `off` and `len` are checked after both are converted: a negative `off` or `len`, an `off` beyond
the end and a part that does not lie within `val` raise `CX_SY_RANGE_OUT_OF_BOUNDS`. An `off` at the end gives an empty
string, as does a `len` of 0. A subfield of an argument outside its field raises `CX_SY_RANGE_OUT_OF_BOUNDS` before
anything else.

### `substring_from`, `substring_after`, `substring_before`, `substring_to`

1. An empty `sub`: `CX_SY_STRG_PAR_VAL`.
2. `occ` (default 1) is converted; 0 raises `CX_SY_STRG_PAR_VAL`.
3. `len` is converted; a negative `len` raises `CX_SY_RANGE_OUT_OF_BOUNDS`, whether or not `sub` is found.
4. The `occ`-th occurrence of `sub` in `val` is looked for from the left, from the right for a negative `occ`
   (`-1` is the last one). The occurrences do not overlap, each direction starting at its own end: in `aaaa` the
   occurrences of `aa` are at 0 and 2 from the left and at 2 and 0 from the right. The comparison is by code unit,
   with the case mapping of [case mapping](#case-mapping) for `case = abap_false`. Where there is none, the result is
   an empty string, `len` or not.
5. With `p` the start of the occurrence and `e` its end (`p` plus the length of `sub`):

   | Function | Without `len` | With `len` |
   |---|---|---|
   | `substring_from` | `p` to the end | `len` characters from `p` |
   | `substring_after` | `e` to the end | `len` characters from `e` |
   | `substring_before` | the start up to `p` | the `len` characters before `p` |
   | `substring_to` | the start up to `e` | the `len` characters before `e` |

   A `len` that reaches beyond the end (from, after) or the start (before, to) of `val` raises
   `CX_SY_RANGE_OUT_OF_BOUNDS`.

### `repeat`

`val` `occ` times. A negative `occ` raises `CX_SY_STRG_PAR_VAL`; an empty `val` or an `occ` of 0 gives an empty string.
A result beyond the longest string is `CX_SY_STRING_SIZE_TOO_LARGE`.

### `reverse`

The code units of `val` in the opposite order, so the two halves of a character outside the Basic Multilingual Plane
change places.

### `insert`

`sub` put into `val` before the character at `off` (default 0), at the end for an `off` equal to the length. The
`off` is checked also where `sub` is empty: negative or beyond the end, `CX_SY_RANGE_OUT_OF_BOUNDS`. A `sub` without
characters leaves `val` as it is.

### Compiler status

Not compiled yet (step 9 of the milestone). The cells are run on the generic path.
