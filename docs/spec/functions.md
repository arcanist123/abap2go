# Built-in functions and string statements

The text, byte, length, bit and `utclong` functions of milestone 1 and the string and byte processing statements, one
section per subject in the order of the [compiler roadmap](../compiler_roadmap.md): what a function or statement form
takes, the type and value of its result, its exceptions and what else it sets. The keyword documentation is the
source; where it leaves a case open, the expected behaviour is worked out from its rules for the neighbouring cases
and from experience, and decided as "Documentation enforced behaviour" in [aot_for_abap.md](../aot_for_abap.md) says.

Specified so far: [case mapping](#case-mapping).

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
