# Built-in functions and string statements

The text, byte, length, bit and `utclong` functions of milestone 1 and the string and byte processing statements, one
section per subject in the order of milestone 1 ([compiler_history.md](../compiler_history.md)): what a function or statement form
takes, the type and value of its result, its exceptions and what else it sets. The keyword documentation is the
source; where it leaves a case open, the expected behaviour is worked out from its rules for the neighbouring cases
and from experience, and decided as "Documentation enforced behaviour" in [aot_for_abap.md](../aot_for_abap.md) says.

Specified so far: [the call of a built-in function](#calling-a-built-in-function), [case mapping](#case-mapping), [lengths and character order](#lengths-and-character-order), [parts and rearrangements](#parts-and-rearrangements), [moving and exchanging characters](#moving-and-exchanging-characters), [joining and splitting](#joining-and-splitting), [search and replace](#search-and-replace), [escaping](#escaping), [bits](#bits), [bit expressions](#bit-expressions), [time stamps](#time-stamps), [`CLEAR … WITH val`](#clear--with-val), [structures as character-like operands](#structures-as-character-like-operands).

## Calling a built-in function

What every function of this document has in common: how it is called, what its arguments take and in which order
they are evaluated and checked (`abenbuilt_in_functions_syntax`, `abapcompute_arith`).

### Syntax

- A function with one unnamed parameter takes one argument: `strlen( c )`.
- A function with named parameters takes them in any order, `find( sub = s val = c )`, and a single argument without a
  name is its main parameter `val`: `to_upper( c )` is `to_upper( val = c )`. That form is allowed only where no other
  argument is given. Which parameters a function has, which of them are required and which combinations are allowed
  is said in its section; anything else is a syntax error.
- A method of a class with the name of a built-in function hides the function inside the class
  (`abenbuilt_in_functions_hiding`).

### Arguments

- **A text argument** (`val`, `sub`, `with`, `sep`, ...) is a character-like expression position: a data object of
  type `c`, `n`, `d`, `t` or `string`, a literal, a subfield, a template, a string expression (`&&`), a functional
  method call or a built-in function with a character-like result. A flat argument is taken without its trailing
  blanks, a `string` as it is, unless the section of the function says otherwise.
- **A numeric argument** (`off`, `len`, `occ`, `min`, `max`, ...) is a numeric expression position of type `i`: a data
  object of any elementary type, a functional method call, a built-in function with a numeric result or an
  arithmetic expression. A data object or the result of a call is converted to `i` by the conversion table
  ([conversion.md](conversion.md)); an arithmetic expression is calculated with `i` as its result field
  ([calculation.md](calculation.md)), so a result beyond `i` raises `CX_SY_ARITHMETIC_OVERFLOW` there. An operand
  whose type is `f`, `decfloat16` or `decfloat34` at build time, a calculation of that calculation type included, is
  refused as out of scope: abap2go wants `CONV i( … )` written ([aot_for_abap.md](../aot_for_abap.md), "Integer
  operands"). What this file says of such operands, and the cells of them, hold for an operand of a generic type,
  and for the numeric arguments of the statements (`SHIFT`, `SECTION`, `SET BIT`, `GET BIT`) the same way.
- **`case`** of the search functions and of `replace` is the constant `abap_true` or `abap_false`
  (`abenstring_functions_case`); `abap_false` ignores case.
- Each function gives the type of its result in its section; a call is an operand of that type wherever it is used.

### The order of evaluation

1. The functional method calls, the built-in functions, the templates and the string expressions among the
   arguments, also those inside an arithmetic expression of an argument, are evaluated from left to right, as they are
   written, and from inside to outside. Their results are kept; a subfield inside one of them is checked when it is
   evaluated.
2. Then the data objects among the arguments are read, so they have the values that the calls of step 1 left, and
   the subfields among them are checked: an offset or a length outside the field raises `CX_SY_RANGE_OUT_OF_BOUNDS`,
   with the values of their offsets and lengths at that time.
3. Then the arithmetic expressions of the numeric arguments are calculated, from left to right, with their own
   exceptions (`CX_SY_ZERODIVIDE`, `CX_SY_CONVERSION_NO_NUMBER` for a text operand that is no number,
   `CX_SY_ARITHMETIC_OVERFLOW`).
4. Then the function converts its numeric arguments to `i` in the order its section gives (`off`, `len`, `occ` for the
   search functions), the first conversion that fails raising its exception.
5. Then it checks the values, as its section says.

So where two arguments would raise, the one of the earlier step wins, and in a step the one written first, but for
the conversions of step 4, which follow the parameters. `find( val = |{ 1 / z }| sub = c+o )` with `z` 0 and `o`
beyond the field raises `CX_SY_ZERODIVIDE`, `find( sub = c+o off = 1 / z ... )` `CX_SY_RANGE_OUT_OF_BOUNDS`.

### The attributes of `CX_SY_RANGE_OUT_OF_BOUNDS`

Where a function or a statement of this document raises `CX_SY_RANGE_OUT_OF_BOUNDS` for its numbers, `SIZE` is the
length of the text it works on (in bytes in byte mode), and `OFFSET` and `LENGTH` are the part it was asked for: the
numbers as converted, 0 where not given, with these exceptions.

- `shift_left( )` and `shift_right( )`: `OFFSET` 0, `LENGTH` the number of places.
- The search functions searching from the right (a negative `occ`): where the area would start before the text,
  `OFFSET` is that start, `off` minus `len`, with `off` the length of the text where not given
  (`find( val = s sub = x occ = -1 len = 9 )` of a text of 6 characters: -3).
- `substring_from( )` and `substring_after( )`: `OFFSET` the start of the part, at or behind the occurrence;
  `substring_before( )` and `substring_to( )`: the end of the part minus `len`, so -7 for a `len` of 9 that ends at 2.
  A negative `len` gives `OFFSET` 0.
- `FIND` and `REPLACE` with `SECTION`: `LENGTH` -1 where not given.

A subfield among the arguments gives the attributes of [the subfield](substring.md#bounds).

### Test cases

The order of evaluation is not part of the cells: an argument that changes another one needs a method call. The
tests of `test/string_functions.test.ts` run it end to end, the exception of each step against the others.

### Compiler status

Compiled for `to_upper`, `to_lower`, `to_mixed`, `from_mixed`, `find`, `replace`, `cmax`, `cmin`, `distance`,
`substring`, `substring_from`, `substring_after`, `substring_before`, `substring_to`, `repeat`, `reverse`, `insert`,
`condense`, `shift_left`, `shift_right`, `translate`, `segment`, `find_end`, `find_any_of`, `find_any_not_of`,
`count`, `count_any_of`, `count_any_not_of`, and as the predicate of a condition `contains`, `contains_any_of` and
`contains_any_not_of` (step 9 of the milestone): every parameter and every kind of argument named above, but regular expressions. A call is
a function literal where an argument is more than a literal or a data object, which evaluates the steps 1 to 3 in
turn; the runtime converts and checks (`abap.MustToMixed`, `abap.MustFromMixed`, `abap.MustFindOf`, `abap.MustCountOf`, `abap.MustContains`,
`abap.MustReplaceSub`, `abap.MustReplaceAt`, `abap.MustDistance`, `abap.MustSubstring`, `abap.MustSubstringSearch`,
`abap.MustRepeat`, `abap.MustInsert`, `abap.MustShiftPlaces`, `abap.MustShiftCircular`, `abap.MustSegment`). A method call inside an arithmetic expression is
not compiled yet, as anywhere else in arithmetic, and neither are the functions of this list; the numeric and the
length functions there are.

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

Compiled (step 9 of the milestone): the four functions with every parameter and every kind of argument
([above](#calling-a-built-in-function)), and `TRANSLATE … TO UPPER CASE` and `TO LOWER CASE` of a variable, a
component or a subfield, the subfield checked before anything changes. Every cell of the four tables passes end to
end.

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
  character-like function. For `strlen` and `numofchar` also a flat character-like structure, taken as a `c` field of
  its length ([Structures as character-like operands](#structures-as-character-like-operands)). A number, a calculation or a numeric function there is a syntax error, as is anything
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

Compiled (step 9 of the milestone). `strlen`, `numofchar`, `charlen` and `xstrlen` are functions of arithmetic
expressions, as `abs` is: in moves, calculations, comparisons, `CASE`, `DO … TIMES` and wherever else an arithmetic
expression is compiled, of every kind of operand ([above](#calling-a-built-in-function)), byte-like ones for `xstrlen`
but `&&`. As the right operand of a string, byte or bit operator they stay refused
([comparison.md](comparison.md#a-numeric-function-as-the-right-operand)). `cmax`, `cmin` and `distance` take every
kind of argument as the other string functions do, a constructor expression of another type among those of `cmax` and
`cmin` as its template gives it (`abap.MustEmbed`). Their arguments are evaluated as [the call of a built-in
function](#the-order-of-evaluation) says: a template or a call among the arguments raises before a subfield outside its
field, wherever the two are written, and `max` of `distance` is calculated after the texts. Every cell of the three
tables passes end to end.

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

Compiled (step 9 of the milestone): every function with every parameter but `regex` and `pcre`, and every kind of
argument, as the other string functions are ([above](#calling-a-built-in-function)), in every position of a string
function. `reverse` is `abap.Reverse` of its text; the others are `abap.MustSubstring`, `abap.MustSubstringSearch`,
`abap.MustRepeat` and `abap.MustInsert`, which convert and check their numbers in the order above. Every cell of the
two tables passes end to end; `test/string_functions.test.ts` runs the other kinds of argument and the order of
evaluation.

## Moving and exchanging characters

The functions `condense`, `shift_left`, `shift_right` and `translate` (`abencondense_functions`, `abenshift_functions`,
`abentranslate_functions`) and the statements `CONDENSE`, `SHIFT`, `TRANSLATE ... USING` and `OVERLAY` (`abapcondense`,
`abapshift`, `abaptranslate`, `abapoverlay`), in character mode and, for `SHIFT`, in byte mode. `TRANSLATE ... TO UPPER
CASE` and `TO LOWER CASE` are in [case mapping](#case-mapping).

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`condense_functions.tsv`](../../runtime/go/abap/testdata/condense_functions.tsv) | 1,460 | `condense`: every kind of `val`, `del`, `from` and `to` in the forms that differ (empty, one blank, a fixed field with trailing blanks, one and several characters, a character outside the Basic Multilingual Plane), the literal forms |
| [`shift_functions.tsv`](../../runtime/go/abap/testdata/shift_functions.tsv) | 1,094 | `shift_left`, `shift_right`: `places` and `circular` at and beyond the boundaries and of every kind that converts, `sub`, the default |
| [`translate_functions.tsv`](../../runtime/go/abap/testdata/translate_functions.tsv) | 321 | `translate`: `from` and `to` of different lengths, empty, with blanks, with repeated characters |
| [`condense_statement.tsv`](../../runtime/go/abap/testdata/condense_statement.tsv) | 56 | `CONDENSE` with and without `NO-GAPS`, on every kind of data object and on subfields |
| [`shift_statement.tsv`](../../runtime/go/abap/testdata/shift_statement.tsv) | 2,152 | `SHIFT` in character and byte mode: `BY num PLACES`, `UP TO`, `DELETING`, both directions, `CIRCULAR`, on fixed fields, strings and subfields |
| [`translate_statement.tsv`](../../runtime/go/abap/testdata/translate_statement.tsv) | 293 | `TRANSLATE ... USING` with masks of odd and even length, with blanks, with repeated characters |
| [`overlay_statement.tsv`](../../runtime/go/abap/testdata/overlay_statement.tsv) | 790 | `OVERLAY` with and without `ONLY`, with operands of different lengths |

All run on the generic path (`runtime/go/abap/strchars_test.go`) and end to end (`test/cells/`). The cells of the functions
are in the form of the other function tables. The expected column of a statement is the data object `a` after it (a
subfield `a+o(l)`, `a+o` or `a(l)` as target changes the data object it is part of), `EXC:<class>,<a>` after an exception,
` sy-subrc=<n>` behind it where the statement sets `sy-subrc`, and `DUMP:<name>` where the statement ends the program.

### Operands

| Operand | Valid | Taken as |
|---|---|---|
| `val`, `del`, `from`, `to`, `sub` of a function | character-like: data objects, literals, subfields, string expressions, templates | without trailing blanks for `c`, `n`, `d`, `t`; a `string` as it is. So `' '` is empty and `` ` ` `` is one blank |
| `places`, `circular` | a numeric expression position of type `i` | converted to `i` by the conversion table |
| the data object of a statement | character-like and changeable; for `SHIFT ... IN BYTE MODE` byte-like | as it is: a fixed field with its trailing blanks |
| `mask`, `substring`, `text2` of a statement | character-like, for `SHIFT ... IN BYTE MODE` byte-like | as they are: a fixed field with its trailing blanks, so `c3` `'b '` is `b` and two blanks |
| `num` of `SHIFT` | a numeric expression position of type `i` | converted to `i` by the conversion table |

The functions return a `string` and set neither `sy-subrc` nor `sy-fdpos`. Characters are UTF-16 code units: a
character outside the Basic Multilingual Plane counts two, and a function that takes "the first character" of a
text takes its first code unit. Only the blank (U+0020) is a blank: a tab, a no-break space and an ideographic space are
characters like any other.

### `condense`

1. The characters of `del` are removed from the start and the end of `val` for as long as there is one. An empty `del`
   removes none.
2. Each run of characters of `from` in the rest is replaced by the first character of `to`, by nothing where `to` is
   empty. An empty `from` replaces none.

The default of each of the three is one blank, so `condense( val )` removes the blanks around `val` and makes each run of
blanks inside it one blank. With `to = ''` it is `CONDENSE ... NO-GAPS`. The arguments are character sets, not
substrings.

### `shift_left`, `shift_right`

- With `places`, `places` characters are removed at the start (`shift_left`) or the end (`shift_right`). A negative
  `places` or one beyond the length of `val` raises `CX_SY_RANGE_OUT_OF_BOUNDS`.
- With `circular`, the same, and the characters removed are put at the other end. The same range.
- With `sub`, the copies of `sub` at the start or the end are removed for as long as there is one; nothing for an empty
  `sub`.
- With none of the three, `sub` is one blank.
- `places` and `circular` are converted to `i` by the conversion table, as `off`, `len` and `occ` are
  ([aot_for_abap.md](../aot_for_abap.md), "Documentation enforced behaviour"): an `f` infinity, NaN or value beyond `i`
  and a decimal floating point value beyond `i` raise `CX_SY_CONVERSION_OVERFLOW`, a decimal floating point infinity or
  NaN `CX_SY_CONVERSION_NO_NUMBER`.
- Two of the three at once are a syntax error.

### `translate`

Each character of `val` that occurs in `from` is replaced by the character at the same place in `to`; one at a place
that `to` does not have is removed. A character that occurs in `from` more than once is taken at its first place. Each
character of `val` is looked at once: the result of a replacement is not replaced again. An empty `from` changes
nothing.

### `CONDENSE`

The blanks at the start and the end of the data object are removed and each run of blanks inside it becomes one blank,
or none with `NO-GAPS`. A fixed field is padded with blanks to its length, a `string` takes the length of the result.
The statement does not set `sy-subrc`. For `c` it gives what `condense( )` with the default arguments gives.

### `SHIFT`

Without `places`, `UP TO` and `DELETING`, `SHIFT` is `SHIFT ... BY 1 PLACES LEFT`. `sy-subrc` is 0 after every form but
`UP TO`, which sets 4 where it does not find `substring`; the data object is then unchanged.

| Form | Shifts by | Notes |
|---|---|---|
| `BY num PLACES` | `num` places, to the left unless `RIGHT` is given | a `num` of 0 or less changes nothing |
| `UP TO substring` | to the left: as many places as `substring` starts at; to the right: as many as lie behind its end | the first occurrence counts, upper and lower case differ; an empty `substring` is found in front of the first character: no shift to the left, the length of the data object to the right |
| `LEFT DELETING LEADING mask` | one place to the left for as long as the first character is in `mask` | an empty `mask` changes nothing |
| `RIGHT DELETING TRAILING mask` | one place to the right for as long as the last character is in `mask` | the length stays, also for a `string` |

The places freed are filled with blanks, with the byte 0 in byte mode. A fixed field keeps its length, so what is shifted
out is lost. A `string` is shortened by a shift to the left and lengthened by a shift to the right by the places shifted,
`BY` and `UP TO` alike; with `DELETING` it keeps its length. With `CIRCULAR` the characters shifted out come in at the
other end and a `string` is handled like a field of fixed length; the places are taken modulo the length, and an empty
data object stays as it is.

A `num` that does not convert ends the program with a runtime error, not with an exception: `CONVT_OVERFLOW` where it is beyond `i`, `BCD_OVERFLOW` for a packed number,
`CONVT_NO_NUMBER` for a text that is no number. An `f` or decimal floating point `num` is converted by the conversion
table too: an infinity, a NaN or a value beyond `i` ends the program with `CONVT_OVERFLOW`, a decimal floating point
infinity or NaN with `CONVT_NO_NUMBER`.

### `TRANSLATE ... USING`

`mask` is read as pairs of characters; the last character of a mask of odd length is ignored. Each character of the data
object that is the first of a pair is replaced by the second; the first pair counts where a character is the first of
several. Each character is looked at once: after `abbc` an `a` becomes `b` and a `b` becomes `c`, so `ab` becomes `bc`.
The trailing blanks of a fixed field and of the mask count. An empty `mask` changes nothing. The statement does not set
`sy-subrc`. The length does not change.

### `OVERLAY`

Over the length of the shorter of `text1` and `text2`, each blank of `text1` (with `ONLY`, each character that occurs in
`mask`) is replaced by the character of `text2` at its place. `sy-subrc` is 0 where one was replaced, 4 where none was; an
empty `mask` replaces none. The length of `text1` does not change.

### Open points

- Cells with a tab in an operand are not listed: the format has no notation for it.
- Not listed: `n`, `d` and `t` fields holding blanks, which only `CASTING` produces.
- An argument that is an expression (`1 / z`, a template, a nested function) is not part of the cells; the order in
  which arguments are evaluated and checked is settled with step 9 of the milestone, with the other functions.

### Compiler status

Compiled (step 9 of the milestone). The functions take every parameter and every kind of argument, as the other string
functions do ([above](#calling-a-built-in-function)), in every position of one: `abap.Condense`,
`abap.TranslateFunction`, `abap.ShiftSub`, and `abap.MustShiftPlaces` and `abap.MustShiftCircular`, which convert and
check their number; a text argument left out is `abap.Blank`. The statements take a variable, a component or a subfield
as their data object, of type `c`, `n`, `d`, `t` or `string`, and for `SHIFT ... IN BYTE MODE` of type `x` or
`xstring`; their other operands are data objects, literals and subfields of the same kinds, the number of places of
`SHIFT ... BY` of any elementary type. A subfield is checked before anything changes, in the order written, and the
number of places is converted after the subfields (`abap.MustStatementInteger`). The statements are
`abap.CondenseStatement`, `abap.TranslateStatement`, `abap.Overlay`, `abap.ShiftBy`, `abap.ShiftUpTo` and
`abap.ShiftDeleting`, the last four setting `sy-subrc`. Every cell of the seven tables passes end to end;
`test/string_functions.test.ts` runs the other kinds of argument, the order of evaluation and the exceptions.

## Joining and splitting

The statements `CONCATENATE` and `SPLIT` and the function `segment` (`abapconcatenate`, `abapsplit`,
`abensegment_functions`), in character mode and, for the statements, in byte mode. The forms with an internal table,
`CONCATENATE LINES OF`, `SPLIT ... INTO TABLE` and `concat_lines_of( )` (`abenconcatenation_functions`), are specified
with step 10 of milestone 2, [below](#the-table-forms). An inline declaration of a result (`INTO DATA(r)`) declares a
`string`, in byte mode an `xstring`.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`concatenate_statement.tsv`](../../runtime/go/abap/testdata/concatenate_statement.tsv) | 3,126 | `CONCATENATE` of two and three operands of every character kind and in byte mode, with and without `SEPARATED BY` and `RESPECTING BLANKS`, into targets of every kind and length, with the target among the operands |
| [`split_statement.tsv`](../../runtime/go/abap/testdata/split_statement.tsv) | 2,066 | `SPLIT` of every character kind and in byte mode at separators of one and more characters, with the separator absent, empty, at the start and the end, in two to four targets of every kind and length, with a target among the operands |
| [`segment_function.tsv`](../../runtime/go/abap/testdata/segment_function.tsv) | 4,952 | `segment` with `sep`, with `space` and with neither, `index` from -6 to 6 and of every kind that converts |
| [`string_table.tsv`](../../runtime/go/abap/testdata/string_table.tsv) | 359 | `CONCATENATE LINES OF`, `SPLIT ... INTO TABLE` and `concat_lines_of( )` with rows of `c`, `n`, `d`, `t`, `string`, flat character-like structures (nested ones included) and, in byte mode, `x` and `xstring`; standard, sorted and hashed tables, with and without secondary keys; every addition, separators of every kind, an empty table and empty rows, targets of every kind and length, inline declarations, the table, a row or the target among the operands, and the statements inside a `LOOP` over the table; 46 are syntax errors |

The first three run on the generic path (`runtime/go/abap/strjoin_test.go`) and end to end (`test/cells/`); the cells of
`string_table.tsv` are in the notation of `value_constructor.tsv` and run on the generic path
(`runtime/go/abap/string_table_test.go`) and end to end. The expected column of
`CONCATENATE` is the data object `a` (a byte string without brackets, as in the other statement tables) and ` sy-subrc=<n>`;
that of `SPLIT` the fields `t1`, `t2`, ... in this order, each in `[]`, and ` sy-subrc=<n>`. A field of kind `n`, `d` or
`t` takes the characters of a segment as they are, as the documentation says: the cells list what it then holds. A cell
whose result holds half a surrogate pair is not listed: the format has no notation for it.

### `CONCATENATE`

`CONCATENATE dobj1 dobj2 ... INTO result [IN {CHARACTER|BYTE} MODE] [SEPARATED BY sep] [RESPECTING BLANKS]`

- At least two operands; one is a syntax error. In character mode they are character-like, in byte mode byte-like, the
  separator of the same mode. `RESPECTING BLANKS` is not allowed in byte mode.
- The result is the operands one behind the other, `sep` between two of them; an empty `sep` is none.
- In character mode an operand of fixed length (`c`, `n`, `d`, `t`) is taken without its trailing blanks, a `string` as it
  is; with `RESPECTING BLANKS` an operand of fixed length is taken as it is, so an empty `c5` gives five blanks. A separator is
  always taken as it is: a `c1` with a blank is one blank, a `c3` with `x` is `x` and two blanks. In byte mode every operand and
  the separator are taken as they are.
- A target of fixed length takes the result padded on the right with blanks (with the byte 0 in byte mode); a result that is
  longer is truncated on the right, counted in code units, and `sy-subrc` is 4. A `string` and an `xstring` take the
  result as it is. `sy-subrc` is 0 where the whole result was passed.
- A target of kind `n`, `d` or `t` takes the characters of the result as they are, without a conversion.
- The operands and the separator are read before the target is assigned: the target may be among them.
- The operands, the separator and the target are data objects: a method call, a template, a string expression or a
  built-in function is a syntax error in any of these positions. Where more than one subfield lies beyond its field, the
  target is checked first, then the separator, then the operands in the order written; each raises
  `CX_SY_RANGE_OUT_OF_BOUNDS`, so the order shows in the attributes of the exception.
- The addition `IN CHARACTER MODE` changes nothing.

### `SPLIT`

`SPLIT dobj AT sep INTO result1 result2 [...] [IN {CHARACTER|BYTE} MODE]`

- At least two targets. `dobj`, `sep` and the targets are character-like, in byte mode byte-like.
- `dobj` is searched from the left for the copies of `sep`, none overlapping the one before; upper and lower case differ.
  A separator is taken as it is, a blank at the end of a `c` included. An `sep` that is empty or not found leaves `dobj`
  whole as the first segment.
- The segments before the first copy, between the copies and behind the last one go to the targets one by one. A separator
  in direct succession, or at the start, gives an empty segment; one at the end gives none to the right of it. With fewer
  targets than segments the last target takes the rest of `dobj`, with its separators, uncut.
- A `dobj` of fixed length is taken without its trailing blanks, and so is each segment of it; a `string` and its segments
  keep theirs. In byte mode nothing is cut.
- A target of fixed length takes its segment padded on the right with blanks (with the byte 0 in byte mode), or truncated on
  the right where it is longer, and `sy-subrc` is 4. A `string` and an `xstring` take the segment as it is.
- A target without a segment, because `dobj` has fewer, is cleared: blanks for `c`, `n`, `d` and `t`, the byte 0 for `x`,
  empty for `string` and `xstring`. Every target is assigned, also where `dobj` is empty.
- A target of kind `n`, `d` or `t` takes its segment as it is, without a conversion.
- `dobj` and `sep` are read before a target is assigned. A target that is named twice keeps the segment of its last place.
- `dobj` and `sep` are character-like expression positions, taken in the order of [the operands of `FIND` and
  `REPLACE`](#the-order-of-the-operands-of-find-and-replace), the targets in the place of the data object of `REPLACE`:
  the targets that are subfields are checked in the order written after every call, before the expressions still
  waiting. So `SPLIT s AT m( ) INTO c+o(1) b` calls `m( )` before it checks `c+o(1)`, and `SPLIT |{ 1 / z }| AT s INTO
  c+o(1) b` raises `CX_SY_RANGE_OUT_OF_BOUNDS`.
- `sy-subrc` is 4 where a segment was truncated in any target, otherwise 0.

### `segment`

`segment( val = text index = idx [sep = delim | space = delim] )`

- `val`, `sep` and `space` are character-like; a flat field is taken without its trailing blanks, a `string` as it is. `index`
  is a numeric expression position of type `i`, converted to `i` by the conversion table, as `off`, `len` and `occ` are
  ([aot_for_abap.md](../aot_for_abap.md), "Documentation enforced behaviour"): an `f` infinity, NaN or value beyond `i` and a
  decimal floating point value beyond `i` raise `CX_SY_CONVERSION_OVERFLOW`, a decimal floating point infinity or NaN
  `CX_SY_CONVERSION_NO_NUMBER`. The result is a `string`; the function sets neither `sy-subrc` nor `sy-fdpos`.
- With `sep`, the segments are the stretches between the copies of `delim`, which are searched from the left and do not
  overlap. Copies in direct succession enclose an empty segment, a copy at the start gives an empty first segment and one at
  the end an empty last segment (unlike `SPLIT`). A text without a copy is one segment. An empty text has no segment.
- With `space`, each character of `delim` is a limit and a run of limits encloses no segment: no empty segment arises, at
  the start and the end either. A text without a limit is one segment, a text of limits only has none.
- With neither, `sep` is a string of one blank. A flat field with only blanks as `delim` is empty and raises.
- A positive `index` counts the segments from the left, a negative one from the right, so -1 is the last. An `index` of 0, one
  beyond the number of segments and an empty `delim` raise `CX_SY_STRG_PAR_VAL`. The conversion of `index` comes first.
- Two of the arguments `sep` and `space` at once are a syntax error.

### The table forms

`CONCATENATE LINES OF itab INTO result [IN {CHARACTER|BYTE} MODE] [SEPARATED BY sep] [RESPECTING BLANKS]`,
`SPLIT dobj AT sep INTO TABLE result_tab [IN {CHARACTER|BYTE} MODE]` and `concat_lines_of( [table =] itab [sep = sep] )`.

The rows:
- In character mode a row is of type `c`, `n`, `d`, `t` or `string`, or a flat character-like structure, nested ones
  included, which is taken as the field of type `c` of its length ([Structures as character-like
  operands](#structures-as-character-like-operands)); in byte mode of type `x` or `xstring`. Any other row is a syntax
  error: `i`, a structure with a `string` or a numeric component, a table, a byte-like row in character mode, and a
  character-like row or a structure in byte mode. So is `RESPECTING BLANKS` in byte mode.
- `CONCATENATE LINES OF` and `concat_lines_of( )` take an index table, standard or sorted, with or without secondary
  keys; a hashed table is a syntax error. They take the rows in the order of the primary index, so a sorted table in the
  order of its key. `itab` is a functional operand position: a variable, a field symbol, a dereference, `itab[]` or a
  constructor expression with a type (`VALUE #( … )` there is a syntax error, as it has none).
- `SPLIT ... INTO TABLE` takes a standard table without secondary keys, of any primary key; a sorted or hashed table, one
  with a secondary key, and a data object that is not a table are syntax errors.

`CONCATENATE LINES OF` is `CONCATENATE` with the rows as its operands, in the order of the table:
- In character mode a row of fixed length, and a structure, is taken without its trailing blanks, a `string` as it is; so
  an empty `c` row contributes nothing but the separators around it (`ab`, ` `, ` c d` of `c5` give `ab c d`, `SEPARATED
  BY ','` gives `ab,, c d`). With `RESPECTING BLANKS` and in byte mode every row is taken as it is, the byte 0 and blanks
  included.
- The separator is taken as it is, as with `CONCATENATE`: a `c3` holding `x` is `x` and two blanks, `space` one blank, a
  structure its `c` field with its blanks. It is a data object: an expression (`w && w`, a template) is a syntax error,
  and so are operands beside `LINES OF`.
- An empty table gives an empty result. The result goes into `result` as with `CONCATENATE`: a target of fixed length
  padded with blanks (the byte 0 in byte mode) or truncated with `sy-subrc` 4, so an empty table clears it; `n`, `d` and
  `t` take the characters as they are; a flat character-like structure takes them as its `c` field; a `string` and an
  `xstring` take the result as it is. `sy-subrc` is 0 where the whole result was passed.
- The table and the separator are read before `result` is assigned, so `result` may be the separator. A subfield of `result` is checked before anything changes: one beyond its field raises
  `CX_SY_RANGE_OUT_OF_BOUNDS`.
- An inline declaration declares a `string`, in byte mode an `xstring`. `IN CHARACTER MODE` changes nothing.

`concat_lines_of( )` returns a `string`: the rows as `CONCATENATE LINES OF` takes them without `RESPECTING BLANKS`, `sep`
between two of them. Unlike the separator of the statement, `sep` is a character-like expression position whose trailing
blanks are ignored where it has a fixed length: a `c3` holding `x` is `x`, a `c1` holding a blank is no separator at all. A
`string` `sep` keeps its blanks. The function leaves `sy-subrc` as it is. The table and `sep` are read before the result is
assigned, so the target may be `sep`.

`SPLIT ... INTO TABLE` is `SPLIT` with as many targets as there are segments, each a new row:
- The rows the table held are deleted; then each segment is appended as a row, in the order of the segments. The segments
  are those of `SPLIT` into fields: before the first copy of `sep`, between the copies and behind the last one; a copy at the
  start or two in direct succession give an empty segment, a copy at the end none behind it (`a,b,` gives two rows). A
  `sep` that is empty or not found gives `dobj` as the one row.
- A `dobj` of fixed length is taken without its trailing blanks, and so is each of its segments; a `string` and its
  segments keep theirs. So an empty `dobj`, and one of fixed length that holds only blanks, give no row, while the
  `string` of three blanks gives one row of three blanks. In byte mode nothing is cut.
- Each row takes its segment as a target of `SPLIT` does: a row of fixed length padded with blanks (the byte 0 in byte
  mode) or truncated, `n`, `d` and `t` without a conversion (`2345` in an `n3` row is `234`, `x` is `x` and two blanks), a
  flat character-like structure as its `c` field. `sy-subrc` is 4 where a segment was truncated, also one of blanks only,
  otherwise 0, also where no row arises.
- `dobj` and `sep` are character-like expression positions (byte-like in byte mode): a literal, a data object, a
  subfield, a table expression, a template, a call, a concatenation with `&&`; a flat character-like structure is its
  `c` field. They are read before the table changes, so either may be a row of the table itself.
- An inline declaration (`INTO TABLE DATA(d)`, `FINAL(d)`) declares a standard table of `string`, in byte mode of
  `xstring`, with the table line as its non-unique primary key and without secondary keys.
- Inside a `LOOP` over the table that holds its current row (`ASSIGNING`, `REFERENCE INTO`) the statement ends the
  program with `TABLE_FREE_IN_LOOP`, as a move of the whole table does ([table_statements.md](table_statements.md)); a
  `LOOP … INTO` goes on from the position of its current row in the new rows.

### Open points

- Truncation that cuts a surrogate pair is not listed (see above).
- An argument that is an expression (`1 / z`, a template, a nested function) is not part of the cells; the order in which
  arguments are evaluated and checked is settled with step 9 of the milestone, with the other functions.

### Compiler status

Compiled (step 9 of the milestone). `segment( )` takes every parameter and every kind of argument, as the other string
functions do ([above](#calling-a-built-in-function)), in every position of one (`abap.MustSegment`, which converts and
checks `index`; without `sep` and `space` the limit is `abap.Blank`). `CONCATENATE` and `SPLIT` into fields take
variables, components and subfields as their results, and data objects, literals, subfields and expressions as their
operands, in character and in byte mode. `CONCATENATE` checks its subfields before anything changes, the target first,
then the separator, then the operands in the order written; `SPLIT` takes its text and its separator in the order of
[`FIND` and `REPLACE`](#the-order-of-the-operands-of-find-and-replace), its results that are subfields bound after every
call. The operands are then read one by one and the results assigned in the order written, so that a result named twice
keeps its last segment (`abap.ConcatenateInto`, `abap.SplitInto`, which set `sy-subrc`). A result can be declared
inline, with `DATA( )`, as a `string` or, in byte mode, an `xstring`. Every cell of the three tables passes end to end;
`test/string_functions.test.ts` runs the other kinds of operand, the order of evaluation and the exceptions.

The table forms are compiled with step 10 of the milestone, over a table of either form, by a function of the row type
that the compiler writes for the statement: the row is a variable of its own, which a flat character-like structure
views as its `c` field, so that a row is read and written as an operand and a result of the statements on fields are.
- `CONCATENATE LINES OF` is `CONCATENATE` with the texts of the rows as its operands (`abap.RowTexts`, each row in the
  form the mode asks for), its target and its separator as with `CONCATENATE` (`abap.ConcatenateInto`).
- `SPLIT ... INTO TABLE` reads its text and its separator as `SPLIT` into fields does, then replaces the rows of the
  table (`abap.SplitRows`): the segments are turned into rows first, each as a result of `SPLIT` takes its segment
  (`abap.StoreText`, a structure cut at its components), and the table then takes them as a block, a `LOOP` over it held
  at its position. The table is a variable, a component, a field symbol, a dereference or `itab[]`.
- `concat_lines_of( )` joins the rows (`abap.ConcatRows`), `sep` without its trailing blanks where it has a fixed length,
  into its target where that is a variable of type `string`, otherwise into a `string` of its own, which is then moved
  into the target as any `string` is. The table and `sep` are read before the target changes either way. The function
  is compiled as the source of a move.

Of the 313 cells of `string_table.tsv` that are no syntax error, 308 pass end to end. The other five declare the table of
`SPLIT ... INTO TABLE` inline, which abaplint types without a table kind and a primary key
([arcanist123/abaplint#175](https://github.com/arcanist123/abaplint/issues/175)); they are not run.

## Search and replace

The functions `find`, `find_end`, `find_any_of`, `find_any_not_of` (`abensearch_functions`), `count`, `count_any_of`,
`count_any_not_of` (`abencount_functions`), `contains`, `contains_any_of`, `contains_any_not_of`
(`abencontains_functions`) and `replace` (`abenreplace_functions`), and the statements `FIND` and `REPLACE` with a
substring (`abapfind`, `abapreplace`), in character and, for the statements, byte mode. The `pcre`, `regex` and `xpath`
forms, `FIND` and `REPLACE` with `PCRE` or `REGEX`, `SUBMATCHES`, `RESULTS` and the forms `IN TABLE` are not part of
milestone 1.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`find_functions.tsv`](../../runtime/go/abap/testdata/find_functions.tsv) | 6,510 | `find`, `find_end`, `find_any_of`, `find_any_not_of`: every character kind of `val` and `sub`, blanks, empty operands, characters outside the Basic Multilingual Plane, `case`, `occ` from -4 to 2, `off` and `len` at and beyond the boundaries, numeric arguments of other kinds, the order of the checks |
| [`count_functions.tsv`](../../runtime/go/abap/testdata/count_functions.tsv) | 1,452 | `count`, `count_any_of`, `count_any_not_of`, the same operands with `off` and `len` |
| [`contains_functions.tsv`](../../runtime/go/abap/testdata/contains_functions.tsv) | 9,019 | `contains` with `sub`, `start` and `end`, `contains_any_of` and `contains_any_not_of`, with `case`, `occ`, `off` and `len` |
| [`replace_functions.tsv`](../../runtime/go/abap/testdata/replace_functions.tsv) | 5,533 | `replace` with `sub`, `with`, `case` and `occ`, and with `off`, `len` and `with` |
| [`find_statement.tsv`](../../runtime/go/abap/testdata/find_statement.tsv) | 1,749 | `FIND` with `FIRST OCCURRENCE`, `ALL OCCURRENCES`, `SECTION`, `IGNORING CASE`, `MATCH COUNT`, `MATCH OFFSET` and `MATCH LENGTH`, in character and byte mode, targets of other kinds, numeric operands of every kind |
| [`replace_statement.tsv`](../../runtime/go/abap/testdata/replace_statement.tsv) | 4,769 | `REPLACE` with a substring and `REPLACE SECTION`, in character and byte mode, into fields of every kind and length, with the `REPLACEMENT` additions |

All run on the generic path (`runtime/go/abap/strsearch_test.go`) and end to end (`test/cells/`). The expected column
of a function is the `i` or the string it gives, of a predicate function `true` or `false`. That of a statement lists
the data objects of the cell after it as `name=value`, text and byte strings in `[]`, then ` sy-subrc=<n>`; after an
exception `EXC:<class>` and the data objects, and `DUMP:<name>` where the program ends with a runtime error.

### Operands

- `val`, `sub`, `with` and the substring and replacement of the statements are character-like (byte-like in byte mode).
  A flat argument of a function is taken without its trailing blanks, a `string` as it is; so is the substring and the
  replacement text of a statement in character mode. In byte mode every operand is taken as it is.
- The data object `dobj` of `FIND` and `REPLACE` is taken as it is: a flat field with its trailing blanks.
- `off`, `len` and `occ` are numeric expression positions of type `i`, converted by the conversion table: an `f`
  infinity, NaN or value beyond `i` and any other value beyond `i` raise `CX_SY_CONVERSION_OVERFLOW`, a decimal floating
  point infinity or NaN and a text that is no number `CX_SY_CONVERSION_NO_NUMBER`. The `OFFSET` and `LENGTH` of `SECTION`
  are converted the same way, and a value that does not convert ends the program with the runtime error of the
  conversion (`CONVT_OVERFLOW`, `CONVT_NO_NUMBER`, `BCD_OVERFLOW`), as the places of `SHIFT` do.
- Characters, offsets and lengths are UTF-16 code units, bytes in byte mode. The comparison is by code unit; `case =
  abap_false` and `IGNORING CASE` map both texts to upper case first ([case mapping](#case-mapping)).
- The functions set neither `sy-subrc` nor `sy-fdpos`; `FIND` and `REPLACE` set `sy-subrc` and leave `sy-fdpos` alone.

### The search range of the functions

`off` and `len` name the range searched: by default from 0 to the end. Where `occ` is negative, the range is read from
its end: `off` is where it ends (by default the end of the text) and `len` how far it reaches back (by default to the
start). An `off` or `len` below 0, an `off` beyond the end and a range not within the text raise
`CX_SY_RANGE_OUT_OF_BOUNDS`.

The trailing blanks of a flat `val` are cut off as long as no `off` above 0 is given and `occ` is not negative. With an
`off` above 0 or a negative `occ`, `find`, `find_end`, `find_any_of`, `find_any_not_of` and the `count` functions take
the field as it is, its trailing blanks included: `find( val = c8 sub = ` ` occ = -1 )` with `c8` holding `abcabc` is 7,
and `off = 5 len = 3` is a range within it.

The arguments are converted first, `off`, `len`, `occ` in this order; then an empty `sub` (where it is not allowed) and
an `occ` of 0 raise `CX_SY_STRG_PAR_VAL`; then the range is checked.

### `find`, `find_end`, `find_any_of`, `find_any_not_of`

- `find` is the offset, in the whole text, of the `occ`-th occurrence of `sub` in the range, from the left, from the
  right for a negative `occ`; occurrences do not overlap, each direction starting at its own end. `find_end` is the
  offset behind it. An empty `sub` raises `CX_SY_STRG_PAR_VAL`; no occurrence gives -1.
- `find_any_of` is the offset of the `occ`-th character in the range that is one of `sub`, `find_any_not_of` of the one
  that is not; -1 where there is none. An empty `sub` holds no character: `find_any_of` gives -1, and for
  `find_any_not_of` every character counts, its result then being the offset counted from the start of the range
  (`find_any_not_of( val = 'abcabcabc' sub = '' off = 5 )` is 0).

### `count`, `count_any_of`, `count_any_not_of`

The number of occurrences of `sub` in the range (`count`, not overlapping; an empty `sub` raises `CX_SY_STRG_PAR_VAL`),
or of the characters that are (`count_any_of`) or are not (`count_any_not_of`) in `sub`. With an empty `sub` both set
functions give 0.

### `contains`, `contains_any_of`, `contains_any_not_of`

- True where the range holds at least `occ` (default 1) matches. `occ` of 0 or below raises `CX_SY_STRG_PAR_VAL`, so
  does an empty `sub`, `start` or `end` of `contains`.
- With `sub` the matches can be anywhere; with `start` they follow one another from the start of the range, with `end`
  they end it, one before the other.
- With `end` the range is read from its end, as for a negative `occ` above: `off` is where it ends (by default the end of
  the text) and `len` how far it reaches back. `contains( val = 'abcabcabc' end = 'bc' off = 0 )` is false, `off = 0 len = 1`
  raises `CX_SY_RANGE_OUT_OF_BOUNDS`.
- A match of `contains_any_of` is one character of `sub`, of `contains_any_not_of` one that is not. An empty `sub` holds
  no character: `contains_any_of` is false, `contains_any_not_of` true wherever the range has enough characters.
- The trailing blanks of a flat `val` are always cut off.

### `replace`

- With `sub`: the `occ`-th occurrence (default 1; from the right for a negative `occ`) replaced by `with`, all of them,
  not overlapping, for an `occ` of 0. No occurrence leaves `val`. An empty `sub` raises `CX_SY_STRG_PAR_VAL`, after `occ`
  is converted. The `off`/`len` range does not apply.
- With `off` and `len`: the `len` characters from `off` replaced; `off` alone inserts `with` there, `len` alone replaces
  the first `len` characters. A range not within `val` raises `CX_SY_RANGE_OUT_OF_BOUNDS`.
- The result is a `string`.

### `FIND`

`FIND [{FIRST OCCURRENCE}|{ALL OCCURRENCES} OF] [SUBSTRING] sub IN [SECTION [OFFSET off] [LENGTH len] OF] dobj
[IN {CHARACTER|BYTE} MODE] [{RESPECTING|IGNORING} CASE] [MATCH COUNT mcnt] [MATCH OFFSET moff] [MATCH LENGTH mlen]`

- The section is `dobj` from `off` (default 0) for `len` units (default, and for a `len` of -1, up to the end). A
  negative `off`, an `off` beyond the end, a `len` below -1 and a section not within `dobj` raise
  `CX_SY_RANGE_OUT_OF_BOUNDS`.
- The first occurrence, or all of them from the left without overlapping, is looked for. An empty substring (also a
  flat one of blanks) is found before the first unit of the section, with `ALL OCCURRENCES` it raises
  `CX_SY_FIND_INFINITE_LOOP`.
- `sy-subrc` is 0 where an occurrence is found, 4 otherwise. `mcnt` takes the number of occurrences (1 without `ALL
  OCCURRENCES`), 0 where there is none; `moff` and `mlen` the offset and length of the last one, and keep their value
  where there is none. A target of another type than `i` takes the number by the conversion table.

### `REPLACE`

`REPLACE [{FIRST OCCURRENCE}|{ALL OCCURRENCES} OF] [SUBSTRING] sub IN [SECTION ... OF] dobj WITH new [IN {CHARACTER|BYTE}
MODE] [{RESPECTING|IGNORING} CASE] [REPLACEMENT COUNT rcnt] [REPLACEMENT OFFSET roff] [REPLACEMENT LENGTH rlen]` and
`REPLACE SECTION [OFFSET off] [LENGTH len] OF dobj WITH new [IN {CHARACTER|BYTE} MODE]`

- The occurrences are found as by `FIND` (`CX_SY_REPLACE_INFINITE_LOOP` for an empty substring with `ALL OCCURRENCES`)
  and replaced by `new` in an interim result without a length limit. `REPLACE SECTION` replaces the section.
- A `string` or `xstring` takes the interim result. A flat field takes it padded with blanks (the byte 0 in byte mode)
  or truncated on the right; `sy-subrc` is 2 where the part cut off holds a character other than a blank (in byte mode:
  any byte), else 0. Without an occurrence `dobj` is unchanged and `sy-subrc` is 4.
- `rcnt`, `roff` and `rlen` describe the replacements that begin within the value stored: their number, and the offset
  and length of the last one, the length cut where the field ends. `roff` and `rlen` keep their value without a
  replacement; `rcnt` is then 0.
- A field of kind `n`, `d` or `t` takes the characters as they are.

### The order of the operands of `FIND` and `REPLACE`

The arguments of the functions are evaluated as [the call of a built-in function](#the-order-of-evaluation) says. The
statements follow a rule of their own. An operand is one of these:

- a functional method call, the whole operand being the call;
- a subfield, `c+o(l)`;
- an expression: a template, a string expression, a built-in function or a calculation, with every call, function and
  subfield inside it;
- any other data object.

The operands are gone through in the order written:

1. A method call is made where it stands, and a subfield is checked and read where it stands. A call written before a
   subfield thus changes the offset the subfield is checked with, and one written after it changes nothing.
2. An expression waits until just before the next method call, or until the end. When the waiting expressions are
   computed, first the subfields that are operands of their calculations are checked (not those inside a function of
   a calculation, such as `strlen( c+o(1) )`), then each expression is computed in turn, as a whole, in the order
   written: a call or a subfield inside a template, a function or a calculation comes with it.
3. The data object of `REPLACE` and the results of `MATCH` and `REPLACEMENT` that are subfields are checked at the end,
   after every call, but before the expressions still waiting there.
4. The other data objects are read last, after every call: a call that changes one written before it changes the value
   the statement takes.
5. Then `OFFSET` and then `LENGTH` are converted; one that does not convert ends the program, after any exception of
   the steps before. A calculation is converted to `i` as it is computed: a value beyond `i` raises
   `CX_SY_ARITHMETIC_OVERFLOW`.
6. After the search the results are assigned in this order, whatever the order written: the count, then the offset,
   then the length. `FIND ... MATCH OFFSET r MATCH COUNT r` leaves the offset in `r`.

So, with `z` 0 and `o` beyond `c`: `FIND c+o(1) IN m( )` raises `CX_SY_RANGE_OUT_OF_BOUNDS` before `m( )` is called,
`FIND m( ) IN c+o(1)` calls `m( )` first; `FIND |{ 1 / z }| IN c+o(1)` raises `CX_SY_RANGE_OUT_OF_BOUNDS` and `FIND |{ 1 /
z }| IN m( )` `CX_SY_ZERODIVIDE` before `m( )` is called; `FIND b IN SECTION OFFSET 1 / z LENGTH n+o(1) OF s` raises
`CX_SY_RANGE_OUT_OF_BOUNDS`; `REPLACE SECTION OFFSET 1 / z OF c+o(1) WITH m( )` `CX_SY_ZERODIVIDE`.

### Open points

- An argument that is an expression (a template, a calculation, a nested function) is not part of the cells;
  `test/string_functions.test.ts` runs the order of evaluation of the functions and of the statements.

### Compiler status

Compiled (step 9 of the milestone). The functions take every parameter but regular expressions, and every kind of
argument, as the other string functions do ([above](#calling-a-built-in-function)): `find`, `find_end`, `find_any_of`,
`find_any_not_of` and the `count` functions in every position of a string function (`abap.MustFindOf`,
`abap.MustCountOf`), the `contains` functions as the predicate of a condition, also under `NOT` and in `xsdbool( )`
and `boolc( )` (`abap.MustContains`). `FIND` with a substring, `REPLACE` with a substring and `REPLACE SECTION` take
every addition above in character and in byte mode; the data object of `REPLACE` is a variable, a component or a
subfield, the results of `MATCH` and `REPLACEMENT` are elementary and take the number by the conversion table
(`abap.FindInto`, `abap.ReplaceInto`, `abap.ReplaceSectionInto`, which set `sy-subrc`), or are declared inline with
`DATA( )` as an `i`, which keeps its value where the statement leaves the result unchanged. `OFFSET` and `LENGTH` also
take a calculation, of type `i`. The operands are evaluated in [their order](#the-order-of-the-operands-of-find-and-replace),
a template of one part included (which elsewhere is compiled as that part). `REGEX`, `PCRE`, `IN TABLE`, `RESULTS`,
`SUBMATCHES` and the obsolete forms are not compiled. Every cell of the six tables passes end to end;
`test/string_functions.test.ts` runs the other kinds of operand, the order of the operands and the exceptions.

## Escaping

The function `escape( val = … format = … )` (`abenescape_functions`): `val` with the special characters of a markup
language, a URL or URI, JSON, a regular expression, a string template or a script replaced by escape sequences, by
the rule the format names. The formats are the constants `E_*` of `CL_ABAP_FORMAT` and four more values (17, 34, 37 and 38).

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`escape_units.tsv`](../../runtime/go/abap/testdata/escape_units.tsv) | 62,972 | one code unit of the Basic Multilingual Plane through each of the 38 formats: every code unit for the formats that change few of them, a sample (the units below 0x300, every 61st and those around the borders of the ranges) for the others |
| [`escape_functions.tsv`](../../runtime/go/abap/testdata/escape_functions.tsv) | 2,464 | whole texts through every format: blanks and empty texts, every character-like kind of `val`, control characters, a NUL character, characters outside the Basic Multilingual Plane and halves of a pair, the blank after an escape in the CSS formats, the examples of the keyword documentation, values that are no format, the order of the checks, expressions as `val` |

Both run on the generic path (`runtime/go/abap/escape_test.go`); the second also end to end (`test/cells/`). A code
unit that is not printable is written `\u{hhhh}` in a cell, and so is half a pair of surrogates; every other
character stands for itself. In `escape_units.tsv` a code unit that no row lists is returned as it is, for the
formats of the line `# full:`; for the others only the sampled units are specified.

### Operands and result

| Argument | Valid | Taken as |
|---|---|---|
| `val` | character-like: data objects, literals, subfields, string expressions, templates, character-like functions | without trailing blanks for `c`, `n`, `d`, `t`; a `string` as it is |
| `format` | a data object of type `i`: a literal, a constant or a variable; no expression and no other type | the value of a constant `E_*` of `CL_ABAP_FORMAT`, or 17, 34, 37, 38 |

The result is a `string`. Both arguments are required; `escape` sets neither `sy-subrc` nor `sy-fdpos`. A `val` that
is not character-like, a `format` of another type than `i` and an expression as `format` are syntax errors. `val` is
evaluated first (a subfield outside its field raises `CX_SY_RANGE_OUT_OF_BOUNDS` before the format is looked at), then
`format` is checked: a value that is no format of the table below raises `CX_SY_STRG_PAR_VAL`, also for an empty
`val`.

### The formats

A text is handled code unit by code unit, in UTF-16; a unit that a rule does not list stays. Hex digits are written
as the table says: *HH* upper case, *hh* lower case.

| Value | Constant | Rule |
|---|---|---|
| 0 | `E_XML_TEXT` | `&` to `&amp;`, `<` to `&lt;` |
| 1 | `E_XML_ATTR` | as 0, and `"` to `&quot;`, `'` to `&apos;`, TAB to `&#9;`, LF to `&#xA;`, CR to `&#xD;` |
| 2, 3 | `E_XML_ATTR_DQ`, `E_XML_ATTR_SQ` | as 1 without the apostrophe (2) or without the quotation mark (3) |
| 4 | `E_HTML_TEXT` | `&`, `<` and `>` (`&gt;`) |
| 5 | `E_HTML_ATTR` | as 4, and `"` to `&quot;`, `'` to `&#39;` |
| 6, 7 | `E_HTML_ATTR_DQ`, `E_HTML_ATTR_SQ` | as 5 without the apostrophe (6) or without the quotation mark (7) |
| 8 | `E_HTML_JS` | `"` and `'` and `\` prefixed with `\`; TAB, LF, CR, BS, FF as `\t \n \r \b \f`; every other unit below 0x20 as `\xHH` |
| 10 | `E_HTML_JS_HTML` | `& < > " '` as 5, the rest as 8 |
| 12 | `E_URL` | every unit but `0-9 a-z A-Z` and ``! $ ' ( ) * + , - . _ & / : ; = ? @`` as `%HH`; from 0x80 on the bytes of its UTF-8 form, each as `%HH` |
| 14 | `E_URL_FULL` | as 12, keeping only ``! $ ' ( ) * + , - . _`` |
| 16 | `E_URI` | as 12, keeping the characters of 12 and `~ # [ ]` |
| 18 | `E_URI_FULL` | as 12, keeping only `- . _ ~` |
| 33 | `E_URI_1` | as 12, keeping ``! $ ( ) * + , - . _ ; = @ ~ [ ]``, and the apostrophe doubled (`''`) |
| 34 | | as 18, with the apostrophe doubled (`''`) |
| 37, 38 | | as 33 and 34 with *hh* lower case |
| 35, 36 | `E_URI_LC`, `E_URI_FULL_LC` | as 16 and 18 with *hh* lower case |
| 17 | | as 32, but a unit from 0x80 to 0xFF as the one byte `%hh` |
| 20, 40 | `E_REGEX`, `E_PCRE` | `\b \t \n \v \f \r` for the units 8 to 13; `$ ( ) * + . ? [ \ ] ^ { | }` prefixed with `\` |
| 41 | `E_PCRE_EXTENDED` | as 40, and a blank, `#`, U+0085, U+200E, U+200F, U+2028 and U+2029 prefixed with `\` |
| 22 | `E_STRING_TPL` | `\ { | }` prefixed with `\`; TAB, LF, CR as `\t \n \r` |
| 24 | `E_JSON_STRING` | `"` and `\` prefixed with `\`; the units 8, 9, 10, 12, 13 as `\b \t \n \f \r`; every other unit below 0x20 as `\uHHHH` |
| 39 | `E_JSON_STRING_NU` | as 24, and every unit from 0x80 on as `\uHHHH` |
| 26 | `E_XSS_ML` | `&` to `&amp;`, `<` to `&lt;`, `>` to `&gt;`; `0-9 a-z A-Z , - . _` stay; the control characters (below 0x20 but TAB, LF and CR, and 0x7F to 0x9F) become `&#xfffd;`; every other unit below 0x100 `&#xhh;` (one digit below 0x10); the units from 0x100 stay, but U+2028 and U+2029 become `&#x2028;` and `&#x2029;` |
| 27, 25 | `E_XSS_ML_NU`, `E_XSS_ML_7B` | as 26, but with `&#xhhhh;` for every unit from 0x100 (27), or leaving every unit from 0x80 on (25) |
| 28 | `E_XSS_JS` | `0-9 a-z A-Z , . _` stay; every other unit below 0x100 as `\xhh`; the units from 0x100 stay, but U+2028 and U+2029 become `\u2028` and `\u2029` |
| 29, 23 | `E_XSS_JS_NU`, `E_XSS_JS_7B` | as 28, but with `\uhhhh` for every unit from 0x100 (29), or leaving every unit from 0x80 on (23) |
| 30 | `E_XSS_CSS` | `0-9 a-z A-Z` stay; every other unit below 0x100 as `\hh`; the units from 0x100 stay, but U+2028 and U+2029 become `\2028` and `\2029`. A blank follows an escape when the next character of `val` is a hex digit (`0-9 a-f A-F`) |
| 31, 21 | `E_XSS_CSS_NU`, `E_XSS_CSS_7B` | as 30, but with `\hhhh` for every unit from 0x100 (31), or leaving every unit from 0x80 on (21) |
| 32 | `E_XSS_URL` | `0-9 a-z A-Z * - . _` stay; every other unit as `%hh`, from 0x80 on the bytes of its UTF-8 form |
| 19 | `E_XSS_URL_7B` | as 32, but leaving every unit from 0x80 on |

- **NUL.** The formats 0 to 7 drop a NUL character; every other format keeps it as its rule says (`%00`, `\x00`,
  `\u0000`, `&#xfffd;`).
- **Surrogates.** The URL and URI formats (12, 14, 16, 17, 18, 32, 33, 34, 35, 36, 37 and 38) convert a pair of surrogates to one
  character and write its four UTF-8 bytes (U+1F600 is `%F0%9F%98%80`); a half of a pair on its own raises
  `CX_SY_CONVERSION_CODEPAGE_EX`. Every other format treats the code units one by one: the pair stays whole where a
  rule leaves units from 0x100 on, and the `_NU` formats write both halves (`&#xd83d;&#xde00;` for 27, `\ud83d\ude00` for 29,
  `\d83d\de00` for 31, `\uD83D\uDE00` for 39).
- **Other values.** Any other value of `format` raises `CX_SY_STRG_PAR_VAL`.

### Compiler status

Compiled (step 9 of the milestone). `escape( )` is a string function in every position of one, its `val` of every
kind of argument the other string functions take ([above](#calling-a-built-in-function)), `format` a data object of
type `i`, also a constant such as `cl_abap_format=>e_url` (`abap.MustEscape`). The built-in library has the class
`CL_ABAP_FORMAT` with its constants `E_*`. abaplint accepts an expression and an operand of another type as `format`
(arcanist123/abaplint#105); the compiler takes these as it takes `off` of `substring( )`, converted to `i`. Every cell
of `escape_functions.tsv` passes end to end and on the generic path but those whose operand holds U+0000, U+FEFF or
half a pair of surrogates (439 of 2,464): no text of a program holds them, so they are not run on either path.
`escape_units.tsv` gives the result for each code unit, those included, on the generic path.
`test/string_functions.test.ts` runs the other kinds of argument and the exceptions.

## Bits

The functions `bit-set( n )` (`abenbit_functions`) and `boolx( bool = … bit = … )` (`abenboole_functions`), and the
statements `SET BIT` (`abapset_bit`) and `GET BIT` (`abapget_bit`). A byte string is counted in bits from left to right,
from the most significant bit of its first byte.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`bit_functions.tsv`](../../runtime/go/abap/testdata/bit_functions.tsv) | 155 | `bit-set( )` for the positions -300 to 300 around every byte border and for larger ones, and for every kind of numeric argument; `boolx( )` with a true and with a false condition, the conditions of the keyword documentation, and the same kinds |
| [`bit_statement.tsv`](../../runtime/go/abap/testdata/bit_statement.tsv) | 743 | `SET BIT` with and without `TO`, `GET BIT`, on `x` of several lengths, on `xstring` and on its subfields, with positions and values around the borders, every kind of numeric position and value, targets of `GET BIT` of several types, and the order of the checks |

Both run on the generic path (`runtime/go/abap/bit_test.go`) and end to end (`test/cells/`).

### Operands

| Argument | Valid | Taken as |
|---|---|---|
| `n` of `bit-set`, `bit` of `boolx` | a numeric expression position of type `i`: any numeric operand, converted to `i` | the conversion table of `i` |
| `bitpos`, `val` | the same | the same |
| `byte_string` | a data object of type `x` or `xstring`, or a subfield of one | its bytes |
| `val` of `GET BIT` | a variable the conversion table fills from an `i` (the keyword documentation names `i`) | the bit, converted from `i` |

A data object that is not byte-like, `bit-set( )` as the operand of `xstrlen( )`, of `IS INITIAL` or in a string
template, and a calculation as `bit` of `boolx( )` are syntax errors. The conversion into `i` raises
`CX_SY_CONVERSION_OVERFLOW` for an `f` special value or any `f`, `decfloat` or `int8` value beyond `i` and
`CX_SY_CONVERSION_NO_NUMBER` for a `decfloat` special value and a text that is no number; in the statements these end
the program with the runtime errors `CONVT_OVERFLOW` and `CONVT_NO_NUMBER`.

### `bit-set`

- A positive `n` gives the bytes up to the one that holds bit `n`: that bit is 1, every other bit is 0. `n` = 0 gives the
  empty byte string. A negative `n` sets the bits 1 to -`n`; the last byte is padded with 0 bits.
- The result is an `xstring`; its length is the number of bytes needed for the bits set. There is no limit but
  memory: `bit-set( 2147483647 )` is 256 MB. Assigned to a field of type `x` it is cut or padded with zero bytes on the
  right.

### `boolx`

`boolx( bool = log_exp bit = n )` is `bit-set( n )` for a true condition and `bit-set( 0 )`, the empty `xstring`,
for a false one; `bit` is not converted then, so an `n` that cannot be converted raises nothing. The arguments may be
written in either order.

### `SET BIT`

`SET BIT pos OF byte_string [TO val]`:

1. `pos`, then `val` (1 by default) are converted to `i`.
2. A `pos` of 0 or less ends the program with `BIT_OFFSET_NOT_POSITIVE`.
3. A `pos` beyond the last bit sets `sy-subrc` to 4 and changes nothing; `val` is not looked at.
4. A `val` that is not 0 or 1 ends the program with `BIT_NO_ZERO_OR_ONE`.
5. Otherwise the bit is set to `val` and `sy-subrc` is 0.

An empty `xstring` has no bit, so every positive `pos` gives 4. The subfield `a+o(l)` counts its bits from its own
first byte, and `a+o` up to the end of `a`.

### `GET BIT`

`GET BIT pos OF byte_string INTO val`: `pos` is converted to `i`; a `pos` of 0 or less ends the program with
`BIT_OFFSET_NOT_POSITIVE`; a `pos` beyond the last bit gives `sy-subrc` 4 and sets `val` to 0; otherwise `val` is the
bit and `sy-subrc` is 0. `val` is converted from `i` by the conversion table, `c5` takes `   1 `.

### The order of the operands of `SET BIT` and `GET BIT`

Every subfield of the statement is checked before anything is converted or checked: a subfield beyond its field raises
`CX_SY_RANGE_OUT_OF_BOUNDS` even where `pos` is not a number, is 0 or is beyond the bits. Of two subfields beyond their
fields, the one checked first is that of the sources, in the order written, then that of the target: for `SET BIT`
`pos`, then `val`, then `byte_string` (the target, although it is written before `val`); for `GET BIT` `pos`, then
`byte_string`, then `val`. A calculation as `pos` or `val` (a numeric expression position of type `i`) is calculated
after every subfield, its own operands included, so a subfield beyond its field comes before an overflow of the
calculation. Then `pos` and `val` are converted and checked as above.

### Open points

- An argument that is an expression (a calculation, a nested function) and the inline declaration of `GET BIT` are not
  part of the cells; the declaration (an `i`) is run by `test/string_functions.test.ts`. The arguments of `bit-set`
  and `boolx` are evaluated as [the call of a built-in function](#the-order-of-evaluation) says: the condition of `boolx` before `bit`. The order of the operands of
  `SET BIT` and `GET BIT` is [above](#the-order-of-the-operands-of-set-bit-and-get-bit); an operand of theirs that is
  a method call is not compiled yet.
- `bit-set( )` and `boolx( )` as operands of the bit operators `BIT-AND`, `BIT-OR`, `BIT-XOR` and `BIT-NOT` are
  specified with those operators ([bit expressions](#bit-expressions)).

### Compiler status

Compiled (step 9 of the milestone). `bit-set( )` and `boolx( )` are string functions of type `xstring` in every
position of one, `bit` a literal, a constant, a data object or a subfield of an elementary type, `bool` any condition,
evaluated before `bit` is read (`abap.MustBitSet`, `abap.MustBoolx`). `SET BIT` and `GET BIT` take a variable, a
component or a subfield of type `x` or `xstring` as `byte_string`, `pos` and the `val` of `SET BIT` a data object or a
subfield of an elementary type, and as the `val` of `GET BIT` a variable, a component or a subfield of an elementary
type or `DATA( )`, which declares an `i`, as statements of kind `set_bit` and `get_bit` (`ZABAP2G_IR`; `abap.MustSetBit`, `abap.MustGetBit`, which set
`sy-subrc`). Every cell of `bit_functions.tsv` (155) and `bit_statement.tsv` (743) passes end to end;
`test/string_functions.test.ts` runs the other kinds of operand, the order of the subfields and the runtime errors.

## Bit expressions

The bit operators `BIT-AND`, `BIT-OR`, `BIT-XOR` and `BIT-NOT` (`abapcompute_bit`, `abenbit_operators`,
`abenbit_brackets`, `abenbitexp_length`) on the right of `=` (`abenequals_bit_expr`). A bit expression in a comparison
(`abenlogexp_rules_expr_bit`), in a template and as the argument of a constructor expression follows other rules for
its length and is specified with those positions.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`bit_expression.tsv`](../../runtime/go/abap/testdata/bit_expression.tsv) | 960 | `BIT-NOT` once to three times and each binary operator with and without `BIT-NOT` on either side, for every pair of `x` and `xstring` operands of several lengths, the empty `xstring` among them; the 9 pairs of binary operators with and without parentheses and `BIT-NOT`, and longer chains; every kind of target, `x` and `c` of several lengths, `xstring` and `string`; subfields of `x` and `xstring` operands within and beyond their fields |

They run on the generic path (`runtime/go/abap/bitexp_test.go`) and end to end (`test/cells/`).

### Operands and targets

| | Valid | Taken as |
|---|---|---|
| an operand | a data object of type `x` or `xstring`, a subfield of one, a constant, `bit-set( )`, `boolx( )`, a functional method with a byte-like result, a bit expression in parentheses | its bytes |
| the target | a variable of type `x`, `xstring`, `c` or `string`, a subfield of one, `DATA( )` or `FINAL( )`, which declare an `xstring` | the result, moved as an `xstring` |

An operand of another type, a text literal (`'0F'`), a number, an arithmetic operator next to a bit operator (`a BIT-AND
b + 1`), a target of another type, an assignment operator (`s += a BIT-AND b`), `COMPUTE EXACT` and a bit expression
as the operand of a numeric function (`xstrlen( a BIT-AND b )`), of `IS INITIAL`, of a string function, of `&&`, as
`n` of `DO n TIMES`, after `WHEN`, in `WRITE` and in `SET BIT` are syntax errors.

### The value

1. Every subfield of the expression is checked, in the order written, before any operand is read: one beyond its field
   raises `CX_SY_RANGE_OUT_OF_BOUNDS` even where `bit-set( )` would raise a conversion error. A subfield of an `x`
   field of length 0 or ending at the end of the field without a length is beyond it; one of an `xstring` is not.
2. The calculation length is the length of the longest operand of the whole expression, in parentheses or not. Every
   operand is padded with zero bytes on the right to that length before any operator is applied: `BIT-NOT b` of a
   one-byte `3C` next to a two-byte operand is `C3FF`.
3. The operators apply by their priority, `BIT-NOT` first, then `BIT-AND`, `BIT-XOR` and `BIT-OR`, binary operators of
   the same priority from left to right; `BIT-NOT` written several times applies to what stands to its right, so an
   even number leaves the operand unchanged. Parentheses group as usual.
4. The result is a byte string of the calculation length, empty when every operand is empty, and is moved to the
   target as an `xstring` by the conversion table ([conversion.md](conversion.md)): cut or padded with zero bytes on
   the right into an `x`, two hex digits per byte into a `c`, left-justified and cut or padded with blanks, or a
   `string`. A subfield target takes it in its own length. `DATA(r)` and `FINAL(r)` declare an `xstring` of the
   calculation length.

There is no exception other than that of a subfield and those of `bit-set( )` and `boolx( )`.

### Compiler status

Compiled as the source of `=`, also of `COMPUTE` and of a chained assignment: a source of kind `bit_expression` and type
`xstring` (`ZABAP2G_IR`), computed ahead of the move: the subfields of its operands, then each operand once in the order
written, then the calculation length (`abap.BitLength`) and the operators on the operands padded to it
(`abap.BitPad`, `abap.BitNot`, `abap.BitAnd`, `abap.BitXor`, `abap.BitOr`). Operands are data objects, components,
constants and subfields of type `x` or `xstring`, `bit-set( )` and `boolx( )`; a functional method is not compiled
yet. A bit expression in a comparison, in a template, as the operand of `CASE` and in `CONV` or `EXACT` is refused as
not compiled yet. All 960 cells of `bit_expression.tsv` pass end to end. `test/bit_expressions.test.ts` runs the other kinds
of operand and target and the order of the checks.

## Time stamps

The functions `utclong_add( )` (`abenutclong_add`), `utclong_diff( )` (`abenutclong_diff`) and `utclong_current( )`
(`abenutclong_current`) of the time stamp type `utclong` ([storage.md](storage.md), "utclong"). A time stamp is a number
of ticks of 100 ns since 0001-01-01 00:00:00, up to 9999-12-31 23:59:59.9999999; the initial value is taken as the
smallest time stamp, 0001-01-01 00:00:00.0000000, by all three functions.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`utclong_add_functions.tsv`](../../runtime/go/abap/testdata/utclong_add_functions.tsv) | 1,537 | `utclong_add( )` with one parameter on 14 time stamps (the initial value, the first and last ticks, the reform of the calendar, 1500-02-29, the end of the calendar) and many values of days, hours, minutes and seconds around every border; every kind of numeric argument for each parameter; several parameters, the order of their steps and of their checks; the last second of the calendar |
| [`utclong_diff_functions.tsv`](../../runtime/go/abap/testdata/utclong_diff_functions.tsv) | 202 | `utclong_diff( )` on every pair of those 14 time stamps, and with `low` before `high` in the call |
| [`utclong_diff_targets.tsv`](../../runtime/go/abap/testdata/utclong_diff_targets.tsv) | 84 | the result of `utclong_diff( )` assigned to a data object of 14 other types |

All run on the generic path (`runtime/go/abap/timestamp_test.go`). `utclong_current( )` has no cells, its value being
the time of the run; the test of the runtime checks its range, its resolution and its order. The notation of the
decfloat34 results is that of the cells of [`conversion.tsv`](../../runtime/go/abap/testdata/conversion.tsv): one digit,
the other digits of the coefficient, and the exponent of the first digit, so `4.3200E+0004` is 43200 written as the
coefficient 43200 and the exponent 0.

### Operands

| Argument | Valid | Taken as |
|---|---|---|
| `val` of `utclong_add`, `high` and `low` of `utclong_diff` | a data object of the type `utclong`, or a function or a functional method call that gives one | the time stamp, the initial value as the smallest |
| `days`, `hours` | a numeric expression position of type `i`: any numeric operand, converted to `i` | the conversion table of `i` |
| `minutes` | the same, of type `int8` | the conversion table of `int8` |
| `seconds` | the same, of type `decfloat34` | the conversion table of `decfloat34`, then rounded, see below |

`val` is mandatory and at least one of the other parameters must be given, each at most once, in any order. A `val`,
`high` or `low` of the types `c`, `string`, `d`, `t`, `p`, `i` or of a time stamp in a `p` (`timestamp`,
`timestampl`), a `utclong` as one of the numeric parameters, `utclong_diff( )` with `IS INITIAL` and a call without
`val` or without any parameter are syntax errors.

### `utclong_add`

1. **Ticks.** The time stamp is added to as a number of ticks, a day being 864,000,000,000 of them, so the days that the
   change from the Julian to the Gregorian calendar left out are not seen: one day after `1582-10-04 12:00:00` is
   `1582-10-15 12:00:00`, 100 ns after `1582-10-04 23:59:59.9999999` is `1582-10-15 00:00:00.0000000`, and one day before
   `1582-10-15 12:00:00` is `1582-10-04 12:00:00`. The result is a `utclong`, never the initial value: the initial
   value with 0 days gives `0001-01-01 00:00:00.0000000`.
2. **The steps.** The given parameters are taken one at a time in the order `days`, `hours`, `minutes`, `seconds`,
   whatever the order in the call: the value is converted, added, and the sum checked, then the next. A sum before
   0001-01-01 00:00:00.0000000 or beyond 9999-12-31 23:59:59.9999999 raises `CX_SY_ARITHMETIC_OVERFLOW`, so it does
   where a later step would have brought the time stamp back: `days = 1 minutes = -1440` on the largest time stamp
   raises it, `days = -1 hours = 24` does not. A conversion that fails raises its exception (`CX_SY_CONVERSION_OVERFLOW`
   for a value beyond `i` or `int8` and for an `f` infinity or NaN, `CX_SY_CONVERSION_NO_NUMBER` for a decfloat infinity
   or NaN and a text that is no number, as in the conversion table), and what comes after the failing parameter, in
   this order, is not looked at.
3. **The seconds** are converted to `decfloat34` and rounded to seven decimals, half away from zero: `0.00000005` is
   one tick, `-0.00000005` minus one tick, `0.00000004` nothing, `0.00000015` two ticks. An infinity, a NaN and a number
   beyond every time stamp (more than 315,538,070,400 s) raise `CX_SY_ARITHMETIC_OVERFLOW`; an `f` or decfloat that
   is a number is converted as every other.
4. **The last second of the calendar** is the largest time stamp: a result from `9999-12-31 23:59:59.0000000` on is
   `9999-12-31 23:59:59.9999999` ([conversion.md](conversion.md), "utclong"). Only the result is changed, not the
   sum of a step before the last: `9999-12-30 23:59:59.5` with `days = 1 seconds = -1` is `9999-12-31 23:59:58.5000000`,
   with `seconds = -0.5` it is `9999-12-31 23:59:59.9999999`.

### `utclong_diff`

- The result is `high` minus `low` in seconds, exact, as `decfloat34`: positive if `high` is the later time stamp, 0 for
  equal ones, else negative. The largest, with the initial value as `low`, is 315,538,070,399.9999999 s. No
  exception arises for the valid time stamps that a program can hold.
- The scale of the result is the shortest one: the fraction has no trailing zeros and the exponent is not above 0.
  Ten seconds are 10 and not `1E+1`, 0.1 s is 0.1, one tick `1E-7`; the text of `STYLE = SCALE_PRESERVING` shows it,
  the plain text and the value of a comparison do not.
- As an operand of an arithmetic expression the function gives the calculation type `decfloat34`. Assigned or passed on,
  the result is converted by the conversion table from `decfloat34`, the decimals not cut off: `1.1` is 1 in an `i`
  and `1.1` in a `string`, `0.5` is 1 in an `i`, `-1.1` is `-1.10` in a `p` with two decimals and an overflow in a
  `b`. `trunc( )` cuts them.

### `utclong_current`

The result is the time stamp of the system time in UTC, a `utclong` that is never the initial value. The resolution is
that of the clock, as far as we know the usual one of a microsecond, so the seventh decimal is 0 (the keyword
documentation says it depends on the hardware). Two calls do not give a decreasing result as long as the clock is not
set back, and may give the same value.

### Open points

- An argument that is an expression (a calculation, a nested function, a text literal) is not part of the cells; the
  arguments are evaluated as [the call of a built-in function](#the-order-of-evaluation) says. `utclong_diff( )` as
  an operand of a calculation, of a comparison and of a template is specified by the rules of its type, `decfloat34`
  ([calculation.md](calculation.md), [comparison.md](comparison.md), [templates.md](templates.md)).
- A time stamp that is not valid (a `utclong` set from raw bytes) does not exist in abap2go; ABAP raises
  `CX_SY_CONVERSION_NO_DATE_TIME` for it.
- The time zone does not enter: `CONVERT UTCLONG` and the `TIMEZONE` option of templates shift a time stamp
  ([templates.md](templates.md)), these functions add and subtract only.
- A calculation as `minutes` or `seconds`, a numeric expression position of type `int8` or `decfloat34`, and
  `utclong_diff( )` as an operand of a calculation are not compiled yet.

### Compiler status

Compiled (step 9 of the milestone). `utclong_add( )` and `utclong_current( )` are string functions of type `utclong`,
`utclong_diff( )` one of type `decfloat34`, in every position of one but a calculation (`abap.MustUtclongAdd`,
`abap.UtclongDiff`, `abap.UtclongCurrent`). `val`, `high` and `low` take a data object, a function or a call of type
`utclong`; `days` and `hours` an elementary data object, a subfield or a calculation of type `i`; `minutes` and
`seconds` an elementary data object or a subfield. Every cell of `utclong_add_functions.tsv` (1,537),
`utclong_diff_functions.tsv` (202) and `utclong_diff_targets.tsv` (84) passes end to end;
`test/string_functions.test.ts` runs the other kinds of argument, nesting, the order of the steps and the exceptions.

## CLEAR … WITH val

The statement `CLEAR dobj WITH val [IN {CHARACTER|BYTE} MODE]` (`abapclear`), which fills a data object with one
character or one byte, and `CLEAR` and `FREE` of a subfield. `CLEAR` without the addition gives every other data object
its initial value ([storage.md](storage.md)); a subfield is specified in [substring.md](substring.md), "Targets".

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`clear_statement.tsv`](../../runtime/go/abap/testdata/clear_statement.tsv) | 417 | `CLEAR` and `FREE` of `c`, `n`, `d`, `t` and `x` fields and their subfields with every bound around the borders; `CLEAR … WITH` in both modes on every character-like and byte-like kind, with values of length 1, of other lengths and empty, a character outside the Basic Multilingual Plane, subfields as target and as value, and the order of the checks |

It runs on the generic path (`runtime/go/abap/clear_test.go`) and end to end (`test/cells/`).

### Operands

| Operand | Valid | Taken as |
|---|---|---|
| `dobj` | a variable, a component or a subfield of type `c`, `n`, `d`, `t` or `string`; in byte mode of type `x` or `xstring` | its characters or bytes, a `string` or `xstring` in its current length |
| `val` | a data object, a subfield or a functional method call of type `c`, `n`, `d`, `t` or `string`; in byte mode of type `x` or `xstring` | its first and only character or byte, trailing blanks included |

- Without `MODE`, `IN CHARACTER MODE` applies.
- A `dobj` or `val` of the other kind, a numeric one or a structure that is not flat and character-like, a `val` of a static length other than 1 (`'ab'`, a
  `c` of length 2, a `d`) and a built-in function as `val` (`to_upper( … )`) are expected to be syntax errors. A
  `string` or `xstring` has no static length, so a string literal such as `` `ab` `` is not.

### Filling

- Every character of `dobj`, or every byte in byte mode, is replaced by `val`; `dobj` keeps its length. A string is
  filled in its current length, trailing blanks included (`` `ab  ` `` with `'q'` gives `` `qqqq` ``), and an empty
  string stays empty.
- `val` is used as it is: a blank of a `c` fills with blanks, and `n`, `d` and `t` take any character (`CLEAR n WITH
  'a'` gives `aaaaa`), without a check of their contents.
- A `val` that is not exactly one character (one UTF-16 code unit) ends the program with `CLEAR_VALUE_WRONG_LENGTH`:
  a string of two characters, an empty one and a character outside the Basic Multilingual Plane, which is two code
  units. In byte mode a `val` that is not one byte ends it with `CLEAR_VALUE_BYTEMODE_WRONG_LEN`.
- `sy-subrc` is left as it is.

### Order

The subfield of `dobj` is checked first, then that of `val`, then the length of `val`: a subfield of `dobj` beyond the
field raises `CX_SY_RANGE_OUT_OF_BOUNDS` and leaves it unchanged, also where `val` has the wrong length.

### Compiler status

Compiled. `CLEAR` and `FREE` of a variable, a component or a subfield, and `CLEAR … WITH val` in both modes, are
statements of kind `clear` (`ZABAP2G_IR`); a subfield is cleared to the initial value of its type, a `d` or `t` that
turns out to be the whole field included, and `WITH` fills the field or the subfield (`abap.MustClearWith`). The
syntax errors above are reported by the syntax check (`src/check/string_operands.ts`). Every cell of
`clear_statement.tsv` (417) passes end to end; `test/clear.test.ts` runs the forms, literals and the runtime errors.
`CLEAR … WITH NULL` and the other obsolete forms are outside the milestone.

## Structures as character-like operands

A flat structure whose components are all of type `c`, `n`, `d` or `t`, at any depth, is a flat character-like structure
(`abendata_objects_structure`). Per the keyword documentation (`abenoperand_type`, `abenstring_processing_operands`) it
can stand in almost every operand position that takes a character-like data object, and is then taken as a field of
type `c` of its length. This section specifies that for the statements on character strings, for the string
comparison operators and for `strlen( )` and `numofchar( )`; substring access is specified in
[substring.md](substring.md), "Structures", and `DESCRIBE FIELD … LENGTH … IN CHARACTER MODE` in
[describe.md](describe.md), "Flat character-like structures", both with their cells in the same file. `MESSAGE` is not
compiled at all yet, and a structure as its text comes with the statement ([compiler_roadmap.md](../compiler_roadmap.md),
milestone 2, step 3). `clike` parameters come with parameters of structures in a later milestone, and `WRITE` of a
structure is out of scope.

### Test cases

| File | Cells | Covers |
|---|---|---|
| [`structure_operand.tsv`](../../runtime/go/abap/testdata/structure_operand.tsv) | 137 | `CONCATENATE`, `SPLIT`, `CONDENSE`, `TRANSLATE` (`TO UPPER CASE`, `TO LOWER CASE`, `USING`), `OVERLAY`, `SHIFT`, `FIND`, `REPLACE` (also `SECTION`) and `CLEAR … WITH`, with a structure as the data object, the source, the separator, the pattern, the mask, the replacement and the targets; structures with `n`, `d` and `t` components, a nested structure, a structured component of a structure that is not character-like itself, and the target among the operands; the comparison operators `CO`, `CN`, `CA`, `NA`, `CS`, `NS`, `CP`, `NP` with a structure on the left, on the right or on both sides, trailing blanks of the last components, and a pattern with `*` and `#`; `strlen( )` and `numofchar( )` of a structure and of a structured component, trailing blanks of the last components, inner blanks, an `n` component holding a blank, an initial `d` and `t`, and the functions in an arithmetic expression; subfields of flat structures, see [substring.md](substring.md), "Structures"; `DESCRIBE FIELD … LENGTH … IN CHARACTER MODE` of a structure, of a nested one and of structured components, into an `i`, an `n`, a `c` and a `string`, see [describe.md](describe.md), "Flat character-like structures" |

The cells declare their types with `#type` lines ([milestone2_plan.md](../milestone2_plan.md), "The cells, by file").
They run on the generic path (`runtime/go/abap/structure_operand_test.go`) and end to end (`test/cells/`). The
expected column lists the data objects it names, a structure as `{value ...}`, and `sy-subrc` where the statement
sets it; for a comparison, written without a period and evaluated as the condition of `IF`, it is `T` or `F` and
`sy-fdpos`.

### Operands

- In each of these statements, in character mode, a flat character-like structure is valid wherever a character-like
  data object is: as a source, a separator, a pattern, a mask or a replacement, and as a data object the statement
  changes or a target it writes. A structured component (`s-sub`) that is flat and character-like is taken the same
  way, also where the structure around it is not.
- The structure is a field of type `c` whose length is the sum of the lengths of its components (8 for a `d`, 6 for a
  `t`), holding their characters one after the other. Every rule of the statement for a `c` field holds for it: the
  trailing blanks of the last components are dropped where a `c` operand loses them (the operands of `CONCATENATE`
  without `RESPECTING BLANKS`, the text of `SPLIT`, the pattern and the replacement of `FIND` and `REPLACE`), and kept
  where a `c` keeps them (a separator, a mask, the data object of `FIND` and `REPLACE`).
- A result is written into the structure as into a `c` field of its length, padded or truncated by the rules of the
  statement, with the same `sy-subrc`. The characters are then cut at the lengths of the components, without a
  conversion: an `n`, `d` or `t` component takes letters and blanks as they are (`CONCATENATE 'k' 'm' INTO s` with `s`
  of `c2` and `n2` gives `km` and two blanks).
- `CLEAR s WITH val` fills every component with `val`; `val` may itself be such a structure of length 1.
- In byte mode a structure is not byte-like and is a syntax error, as is a structure with a component of another
  type (`i`, `p`, `x`, `string`, ...) in any of these positions.
- The comparison operators `CO`, `CN`, `CA`, `NA`, `CS`, `NS`, `CP` and `NP` take the structure on either side, or
  on both, as that `c` field, by the rules of [comparison.md](comparison.md), "The operators for character-like
  operands": `CO`, `CN`, `CA` and `NA` see all its characters, the trailing blanks of the last components included;
  as the right operand of `CS` and `NS` and as a pattern it loses its trailing blanks; on the left of `CP` blanks may
  remain behind what the pattern matched. `sy-fdpos` counts the characters of the field (`p NA 'x'` with `p` of a `d`
  and a `t` gives 14).
- `strlen( )` and `numofchar( )` take the structure as that `c` field, so both count its characters without the
  trailing blanks of the last components, blanks inside it included (`{[a  ] [b  ]}` of two `c3` gives 4), and both
  give the same result. An `n`, `d` or `t` component counts all its characters (an initial `d` and `t` give 14), a
  blank one at the end not. A structure with a component of another type is a syntax error here too.
- Not specified here: `SEARCH`, which is not compiled. A flat character-like structure as a row of `CONCATENATE LINES
  OF`, `SPLIT … INTO TABLE` and `concat_lines_of( )` is in [The table forms](#the-table-forms).

### Compiler status

Compiled (2026-12-11). The lowering takes a structure as a whole in the operand positions of these statements and, in
character mode, wraps a flat character-like one in a source of kind `structure_text`, of type `c` of its length
(`ZABAP2G_IR`). The emitter reads it as the components joined and writes a value back by cutting it at the
components, so the statements take it as any `c` field. The string comparison operators take both operands as a
whole and wrap them the same way (2026-12-11), as do `strlen( )` and `numofchar( )` their argument (2026-12-11), in
every position where they are compiled. Subfields and `DESCRIBE FIELD` are compiled as their sections say. All 137
cells pass end to end.
