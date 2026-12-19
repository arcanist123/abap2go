# Conversion rules for elementary data objects and structures

The conversion table of the rule-table specification ([compiler_roadmap.md](../compiler_roadmap.md), critical path):
what `=`, `MOVE`, parameter passing and every other implicit conversion do between two elementary types, including the
exception raised. The structure follows the ABAP keyword documentation, *Conversion Rules for Elementary Data
Objects* (sections *Numeric Source Fields*, *Character-Like Source Fields*, *Byte-Like Source Fields*, *Date Fields
and Time Fields*, *Time Stamp Fields*); the details below go further than the documentation where it is silent
(sign placement, padding, which text counts as a number).

**Status (2026-11-24): all 16 × 16 cells are specified and implemented**, apart from two rules added later (see
*Known gaps*), in the Go runtime, [`runtime/go/abap/conv.go`](../../runtime/go/abap/conv.go), one Go function per
cell (`abap.Conv<source><target>`), which compiled code calls for a static move and `abap.Convert` dispatches to for
generic operands. The test cases are
[`testdata/conversion.tsv`](../../runtime/go/abap/testdata/conversion.tsv) (7,453 cells, chosen at the edges of
each rule), [`testdata/conversion_random.tsv`](../../runtime/go/abap/testdata/conversion_random.tsv) (4,275
cells from random values), [`testdata/conversion_edges.tsv`](../../runtime/go/abap/testdata/conversion_edges.tsv)
(2,102 cells at and beyond the ranges of the integer, p and n targets) and
[`testdata/conversion_target.tsv`](../../runtime/go/abap/testdata/conversion_target.tsv) (2,217 cells: what the
target holds after an exception, see the section of that name); `go test ./abap/` runs them all. A test case is a
snippet: the line

```
p8.2	[1.5]	c3	[*50]
```

stands for `DATA src TYPE p LENGTH 8 DECIMALS 2 VALUE '1.5'. DATA dst TYPE c LENGTH 3. dst = src.` with `*50` as
the expected content of `dst`. The header of `conversion.tsv` explains the format.

## The matrix

Rows are the source, columns the target. Each cell names the rule; the rules are defined per source below.
`d16`/`d34` are decfloat16 and decfloat34, `utcl` is utclong.

| from \ to | c | n | d | t | string | x | xstring | i, int8, b, s | p | f | d16, d34 | utcl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| **c** | copy | digits | copy | copy0 | trim | hex | hex | number | number | float | number+E | stamp |
| **string** | copy | digits | copy* | copy0 | = | hex | hex | number | number | float | number+E | stamp |
| **n** | copy | right | copy | copy0 | trim | via i | via i | number | number | float | number+E | NS |
| **d** | copy | copy0 | = | **RT** | trim | days | days | days | days | days | days | NS |
| **t** | copy | copy0 | **RT** | = | trim | secs | secs | secs | secs | secs | secs | NS |
| **x** | hexdig | via i | via i | via i | hexdig | bytes | = | int | via i | via i | via i | NS |
| **xstring** | hexdig | via i | via i | via i | hexdig | bytes | = | int | via i | via i | via i | NS |
| **i, b, s** | sign | abs | date | time | sign | two's | two's | range | round | exact | exact | NS |
| **int8** | sign | abs | date | time | sign | two's | two's | range | round | nearest | exact | NS |
| **p** | sign | abs | via i | via i | sign | via i | via i | round | round | nearest | exact | NS |
| **f** | sci | abs17 | via i | via i | sci17 | via i | via i | round17 | round17 | = | 17 / 16 | NS |
| **d16, d34** | fit | abs! | via i | via i | ieee | via i | via i | round | round | nearest | round | NS |
| **utcl** | stamp | NS | NS | NS | stamp | NS | NS | NS | NS | NS | NS | = |

**NS**: not supported, `CX_SY_CONVERSION_NOT_SUPPORTED` (a syntax error with static types, a catchable exception
with generic ones). **RT**: the runtime error `MOVE_NOT_SUPPORTED`, which cannot be caught.

Throughout, **rounding** is half away from zero (commercial rounding), **overflow** is `CX_SY_CONVERSION_OVERFLOW`,
and a text that is not a number is `CX_SY_CONVERSION_NO_NUMBER`. "Via i" means the source is first converted to an
`i` value (rounded; an overflow if it is out of the range of `i`, even where the target could hold it) and then
follows the rule of an `i` source.

## Character-like sources: c and string

A `c` source includes its trailing blanks where it is copied; a `string` has no length beyond its content.

| Target | Rule |
|---|---|
| c | **copy**: left-aligned, cut on the right or padded with blanks |
| n | **digits**: only the digits 0-9 are kept, right-aligned, zeros in front, cut on the left (`a1b2c3` → n4 `0123`, `12-` → `0012`) |
| d | **copy** as for c LENGTH 8, no check of the date. **copy\***: an empty string gives `00000000`, a string of blanks gives blanks |
| t | **copy0**: left-aligned, cut on the right, padded with **zeros** (`12 ` → `12 000`) |
| string | **trim**: a `c` loses its trailing blanks |
| x | **hex**: the leading hexadecimal digits, **upper case only** (0-9, A-F), up to the first other character (a blank included); an odd last digit is completed with 0; then left-aligned, padded with 00 bytes (`0A1g` → `0A10`, ` 12` → `00`) |
| xstring | **hex** as for x, as many bytes as the digits make (`1E2` → `1E20`) |
| i, int8, b, s, p | **number**, see below; rounded to the target's decimals, an overflow if it does not fit |
| decfloat16/34 | **number+E**: as *number*, or a number with an exponent; rounded to 16 or 34 digits, see decfloat targets |
| f | **float**, see below |
| utclong | **stamp**, see below |

**number** (targets i, int8, b, s, p, decfloat): blanks around the number are ignored; a blank text is 0. The
number is digits with at most one decimal point and at least one digit (`.5` and `5.` are numbers, `.` is not). A
sign stands either in front, optionally followed by blanks (`- 3` is -3), or at the end, optionally preceded by
blanks (`7 -` is -7), never both (`+-1`, `-1-` are not numbers). No exponent (`1E2` is not a number), no other
characters (`1,5`, `1 2`, `0x10` are not numbers).

**number+E** (decfloat targets) also accepts mantissa, `E` or `e`, an optional exponent sign and digits, as one
token: `-1.5E+2`, `1e2` are numbers, while `- 1E2` (blank after the sign), `1E2-` (sign at the end) and `1.5 E2` are
not.

**float** (target f) follows its own rules, those of C's `strtod` with a sign at the end:
- trailing blanks are ignored, a blank text is 0;
- a text that starts with a blank: the longest number after the blanks is taken, and what follows it must start
  with a blank; if there is no number at all, the value is 0 (` + 7` is 0, ` 7-` is not a number);
- otherwise the text must start with a number. It may be followed directly by a sign (`12-`, `1E-2-`; not when the
  number already has one: `-1-` is not a number), or by blanks, after which anything is ignored (`1 2` is 1, `7 -`
  is 7, `1.5 E2` is 1.5); anything else right after the number is an error (`1-2`, `1.5E2.5`, `1E 2`);
- a number is an optional sign, digits with an optional point, and an optional exponent `E`/`e` with digits
  (`1E` alone is not a number); `INF`, `INFINITY` and `NAN` in any case are read and are an overflow, as is a value
  beyond the range of f; a value below it becomes 0 with the sign of the number, a subnormal value is kept;
- the text `-0` gives +0, while `-0.0` and `-1E-400` give -0.

**stamp** (target utclong): `YYYY-MM-DD`, a blank or `T` (upper case), `hh:mm:ss`, optionally a point or comma and 0
to 7 digits of fraction, more only if the further digits are zeros (`.12345670`, `.1234567000`), then only blanks.
A blank text is the initial value. `24:00:00` is the next day; seconds 60 and minutes 60 are errors, as are leading
blanks, `Z`, an eighth digit of fraction that is not 0 and a five-digit year. The date
follows the calendar described under d below, except that the ten days 1582-10-05 to 1582-10-14 are refused. A
time within the last second of that calendar, `9999-12-31 23:59:59` with or without a fraction, is expected to give
the largest value, with the fraction `.9999999`. The exception is `CX_SY_CONVERSION_NO_DATE_TIME`.

## n

| Target | Rule |
|---|---|
| c, d | **copy** as for a c source |
| t | **copy0** |
| n | **right**: right-aligned, zeros in front, cut on the left, without checking the characters |
| string | **trim** |
| x, xstring | **via i**: read as a number (rules of c), then as an i source |
| numbers, f | read with the rules of a c source (an n field holding `12A4` is not a number) |

## d and t

| Target | Rule |
|---|---|
| c | **copy** |
| n | **copy0**: left-aligned, cut on the right, padded with zeros (d `20240229` → n10 `2024022900`) |
| string | **trim** |
| t (from d), d (from t) | **RT**: the runtime error `MOVE_NOT_SUPPORTED` |
| all numeric targets, x, xstring | **days** / **secs**: the day number or the number of seconds, then as an i source |

**Day number**: days since 0001-01-01 (day 0) on ABAP's calendar, which is Gregorian from 1582-10-15 and
Julian before it: the day number is the Julian Day Number minus 1721424. 1500-02-29 is valid (Julian leap year),
1700-02-29 is not; 1582-10-04 is day 577736 and 1582-10-15 day 577737; the ten skipped days 1582-10-05 to -14 are
read as Julian dates (1582-10-05 is also day 577737). A d value that is not a valid date (not eight digits,
month 13, year 0000, blanks) gives 0.

**Seconds**: hh·3600 + mm·60 + ss without range checks (`246060` gives 90060); a t value that is not six digits
gives 0.

## x and xstring

| Target | Rule |
|---|---|
| c, string | **hexdig**: two upper-case hexadecimal digits per byte; for c left-aligned, cut or padded with blanks |
| x | **bytes**: left-aligned, cut on the right, padded with 00 bytes |
| xstring | copied |
| int8 | **int**: the last 8 bytes (00 bytes added in front if shorter) as a signed integer (x4 `FFFFFFFF` → 4294967295) |
| all other targets | **via i**: the last 4 bytes (00 bytes in front if shorter) as a signed i (x2 `FFFF` → 65535, x4 `FFFFFFFF` → -1) |

## Integer sources: i, int8, b, s

| Target | Rule |
|---|---|
| c | **sign**: the digits followed by the sign character, `-` or a blank, right-aligned (`7` → c3 ` 7 `). A positive number drops its blank if that makes it fit (`255` → c3 `255`). If it does not fit, the first character is `*` and the rest is the end of the number (`32768` → c3 `*68`, `-129` → `*9-`) |
| string | **sign**: the digits and the sign character, so a positive number ends in a blank (`7 `, `7-`) |
| n | **abs**: the absolute value, right-aligned, zeros in front, cut on the left without an error |
| d | **date**: the date of that day number for 1 to 3652060 (9999-12-31), else `00000000`. An int8 counts with its lower four bytes as an i: 2^32 + 738000 is expected to give `20210728`, 2^63 - 1 (lower bytes -1) `00000000` |
| t | **time**: the time of day of that number of seconds, modulo 86400 (`-1` → `235959`); an int8 with its whole value (2^32 → `062816`) |
| x | **two's**: the two's complement, 4 bytes (int8: 8 bytes; b and s count as i), big-endian, right-aligned: cut on the left, or padded with **00** bytes in front without sign extension (i `-7` → x10 `000000000000FFFFFFF9`) |
| xstring | **two's**: 4 bytes (int8: 8) without leading 00 bytes, at least one byte (`255` → `FF`, `0` → `00`, `-7` → `FFFFFFF9`) |
| i, int8, b, s | **range**: an overflow outside the target's range (b: 0 to 255, s: -32768 to 32767) |
| p | **round**: an overflow if the digits do not fit |
| f | exact for i, b, s; **nearest** (round to nearest even) for int8 |
| decfloat | exact, exponent 0 (b `200` → `200`, i `100000` keeps its six digits) |

## p

| Target | Rule |
|---|---|
| c | **sign**: as for integers, with the decimal point and all decimals (`1.50 `, `1.50-`). Before using `*`, a number below 1 drops its leading 0 (p8.2 `0` → c3 `.00`, `-0.5` → p3.1 in c3 `.5-`) |
| string | **sign**: `1.50 `, `1.50-` |
| n | **abs**: rounded to an integer, then as for integers (cut on the left, no error) |
| d, t, x, xstring | **via i** |
| i, int8, b, s, p | **round** to the target's decimals; an overflow if it does not fit |
| f | **nearest**: the binary floating-point number nearest to the exact value |
| decfloat | exact with its scale (p8.2 `1.5` → `1.50`, `0` → `0.00`), rounded to 16 or 34 digits if longer |

## f

f values become decimal numbers through their **17-significant-digit** decimal form, not their exact binary value:
2^63 rounds to `9223372036854775800`, `1.005` (binary 1.00499999999999989…) is `1.0049999999999999`.

| Target | Rule |
|---|---|
| c | **sci**: scientific notation, right-aligned, with a place for the sign (blank or `-`), the mantissa with as many decimals as fit (at most 16) and an exponent of at least two digits: c10 ` 1.000E+00`, `-1.000E+00`, ` 1.00E+300`. A positive number may use the sign's place for a mantissa without decimals (c5 `2E+00`); if even that does not fit, the field is filled with `*`. The mantissa is rounded from the exact value. Zero is `0.000E+00` without a sign |
| string | **sci17**: `1.0000000000000001E-01`, `-2.5000000000000000E+00`; zero without a sign |
| n | **abs17**: the 17-digit form rounded to an integer, absolute, cut on the left |
| d, t, x, xstring | **via i** |
| i, b, s, p | **round17**: the 17-digit form rounded to the target's decimals (p3.1: `0.15` → `0.1`, `0.25` → `0.3`) |
| int8 | **round17**, and an overflow if the exact value is out of range (2^63 is an overflow) |
| decfloat34 | **17**: the 17-digit form without trailing zeros (`0.1` → `0.10000000000000001`, `1.5` → `1.5`) |
| decfloat16 | **16**: the 16-digit form without trailing zeros (`0.1` → `0.1`) |

## decfloat16 and decfloat34

Values keep their scale (`1.0` and `1.00` differ) and a signed zero.

| Target | Rule |
|---|---|
| string | **ieee**: the IEEE 754 scientific string: plain notation when the exponent is at most 0 and the adjusted exponent at least -6, else `d.dddE+n` (`1.00`, `1E+3`, `1000`, `0.000001`, `1E-7`, `-0.0`, `1E+100`) |
| c | **fit**: the string form right-aligned if it fits. Otherwise the better of two: the plain notation rounded to fewer decimals (never rounding a value other than zero to zero) and the scientific notation with as many mantissa digits as fit (exponent without leading zeros: `1.2346E+15`); the one keeping more significant digits wins, the plain notation on a tie (`123.456` → c5 `123.5`, `-0.000001234` → c9 `-1.234E-6`, `1234567890` → c6 `1.2E+9`); an overflow if neither fits |
| n | **abs!**: rounded to an integer, absolute; an **overflow** if the digits do not fit (unlike every other source) |
| d, t, x, xstring | **via i** |
| i, int8, b, s, p | **round** to the target's decimals; an overflow if it does not fit |
| f | **nearest**; an overflow beyond the range of f, 0 below it; -0 stays -0 |
| decfloat | **round**, see below |

**Rounding to a decfloat target** (from text, p, int8, f, decfloat34): to 16 or 34 significant digits, half away
from zero. The exponent of the last digit is limited to -398..369 (decfloat16) or -6176..6111 (decfloat34): a value
needing a larger exponent gets its coefficient padded with zeros if it has room (`1E+6144` becomes 34 digits with
exponent 6111), else it is an overflow; a smaller exponent rounds the value to the smallest unit, possibly to 0
(`1E-400` → decfloat16 `0E-398`, `5E-399` → `1E-398`).

## utclong

| Target | Rule |
|---|---|
| c | **stamp**: `YYYY-MM-DD hh:mm:ss.fffffff`, left-aligned, cut or padded; blanks for the initial value |
| string | **stamp**, the empty string for the initial value |
| utclong | copied |
| all others | **NS** |

## The target after an exception

A conversion that raises `CX_SY_CONVERSION_OVERFLOW` or `CX_SY_CONVERSION_NO_NUMBER` does not always leave its
target as it was: ABAP is expected to write a value into some targets before the exception is raised, and a
`CATCH` (or a `CLEANUP`) sees that value. The keyword documentation does not say what the target holds; the rules
below are worked out cell by cell, for static and generic operands alike (the cells are in
[`testdata/conversion_target.tsv`](../../runtime/go/abap/testdata/conversion_target.tsv)). Every case not listed
keeps the target, as do the other exceptions (`CX_SY_CONVERSION_NOT_SUPPORTED`, `CX_SY_CONVERSION_NO_DATE_TIME`,
`CX_SY_CONVERSION_ROUNDING`).

| Source | Target | Left in the target |
|---|---|---|
| i, int8, b, s, d, t, x, xstring | b, s | the **lower byte** (b) or **lower two bytes** (s) of the integer, two's complement: i `300` → b `44`, i `-1` → b `255`, i `40000` → s `-25536`; d and t count with their day or second number, x and xstring with the i of their last four bytes |
| int8 | i | the **lower four bytes**: `3000000000` → `-1294967296`, `4294967297` → `1` |
| p, n | b, s | the value rounded to an i, then its lower bytes as above (p `300.5` → b `45`, n `0000040000` → s `-25536`); a value beyond i keeps the target |
| f | b, s | the 17-digit form rounded to an i, then its lower bytes; a value beyond i becomes -2^31, so the target is left with `0` (f `123456.789` → s `-7615`, `1E10` → b `0`) |
| c, string | i, int8, b, s | **not a number**: `0`. **Too large**: the sign of the number, `1` or `-1` (b: `255`): c `300` → b `1`, c `-40000` → s `-1` |
| c, string | p | `0`, whether not a number or too large |
| c, string, n | f | **not a number**: the longest number at the start of the text as the *float* rule reads it (after leading blanks, with its sign, `.5` and `5.` included, an exponent only if it has digits), `0` if there is none: `12abc34` → `12`, `1.5E2.5` → `150`, `1E+x` → `1`, `1,5` → `1`, `- 12x` → `0`; a number below the range of f gives `0`. **Overflow**: `+Inf` or `-Inf` (`1E400`, `-INF`, `Infinity`, and a number prefix out of range such as `1E999x`, which is an overflow rather than not a number), the quiet NaN `7FF8000000000000` for `NAN` |
| decfloat16, decfloat34 | f | `+Inf` or `-Inf` |
| decfloat16, decfloat34 | n | the **absolute value as a c field of the same length would show it** (the *fit* rule), if it fits: `12345.678` → n4 `1E+4`, `-1E100` → n10 `    1E+100`, `1234567890123456` → n10 `1.2346E+15`; otherwise the target is kept (`1E+100` in n4) |
| decfloat34 | decfloat16 | `+Infinity` or `-Infinity` ([special_values.md](special_values.md)) |

Kept, by contrast: p targets from every source but text; i and int8 targets from p, f, n and decfloat; b and s
targets from decfloat; d, t, x and xstring targets (the *via i* overflow); c targets of decfloat; decfloat targets
from text. An `n` source keeps an integer or p target when it is not a number, unlike c and string.

In arithmetic the same rules apply when the result is moved into the result field: `b += 300` from 5 leaves `49`,
a p calculation `b = i_300 + p_0` raises `CX_SY_ARITHMETIC_OVERFLOW` and leaves `44`, with one difference: an
`int8` result that does not fit an `i` result field keeps it (`i = int8_3000000000 + int8_0` leaves `i` as it was),
while b and s result fields are left with the lower bytes of an `int8` result as above. An exception in the
calculation itself, and every exception under `EXACT`, keeps the result field (see
[calculation.md](calculation.md)). The cells by calculation type and result field are in
`test/result_field.test.ts`.

## The literal of VALUE

The literal of a `VALUE` addition is expected to be a **syntax error** when its conversion to the type of the data
object would raise an exception, or is not supported. The same literal in a move (`i = 'abc'.`, `b = 300.`) is valid
code, which raises when it runs. abap2go refuses such a move at build time, also inside `TRY … CATCH`
([aot_for_abap.md](../aot_for_abap.md), "Which failures are refused"); the refusal is not built yet.

| Data object | Syntax error |
|---|---|
| i, int8, b, s, p | a text that is not a number, and a number (also from text, after rounding) that does not fit: `'abc'`, `'1E3'`, `'255.5'` for b, `-1` for b |
| f, decfloat16, decfloat34 | a text that is not a number of that target, or beyond its range (`'INF'` included for f) |
| utclong | a text that is no time stamp, and every number literal |
| d, t, x | a number literal beyond the range of i |
| c, n, string, xstring | none |

A literal that converts without being represented exactly is valid (`DATA i TYPE i VALUE '2.5'.`), as is every
number literal for xstring.

**The start value.** The data object of a valid literal is expected to start with what a move of the literal into it
gives, with these exceptions:

| Data object | Literal | Starts with |
|---|---|---|
| xstring | a number literal | the digits of its value, without sign and leading zeros, read as hexadecimal digits, a 0 added behind an odd number of them: `255` gives `2550`, `-007` gives `70`. Nothing is raised beyond the range of i (a move goes via i) |
| f, decfloat16, decfloat34 | a text whose value is zero in that type | the initial value, without the sign and the exponent a move keeps: `'-0.0'`, `'0.00'`, `'0E+5'`, `'1E-400'` for decfloat16 |
| d | an empty string literal | blanks, not `00000000` |
| t | an empty text field literal `''` | `000000`, not a blank and five zeros |

The cells, one declaration each with its start value, are in
[`testdata/value_literal.tsv`](../../runtime/go/abap/testdata/value_literal.tsv). The layer 2 check
(`src/check/value.ts`) and, for the numeric types, d, t, x and utclong, the runtime's conversion are run over the
syntax errors; the end-to-end runner (`test/cells/`) compiles every cell and compares the start value.

A constant named after `VALUE` is expected to be checked the same way, with the constant's own literal in its place.
That is not checked yet.

## Structures

Moves between structures of different types, and between a flat structure and an elementary field (step 3 of
milestone 2, 2026-12-10). The keyword documentation pages are `abenconversion_struc`, `abenconversion_flat_flat`,
`abenconversion_flat_elementary` and `abenunicode_fragment_view`. Moves between compatible types copy
([tables.md](tables.md), [storage.md](storage.md)); a structure is *flat*, *deep* or *character-like flat* as
[storage.md](storage.md), "Structures", defines.

**Deep structures** of types that are not compatible are not moved into each other: a syntax error. The relaxed rules
for deep components (a table component needs only a compatible row type, a reference component an up cast) come with
the moves of tables and references (steps 4 and 5).

**The fragment view.** The elementary components of a flat structure, nested structures flattened, form fragments:
consecutive `c`, `n`, `d` and `t` components a character-like fragment, consecutive `x` components a byte-like one,
consecutive components of the same numeric kind (`b` and `s` together), or of `utclong`, one fragment, and every `p`
a fragment of its own, whose length counts and its decimals do not. An alignment gap is a fragment too, and it ends a
fragment: components are consecutive only where no gap lies between them. The gaps follow from the layout of
[describe.md](describe.md), "The length in bytes": a nested structure, and an `INCLUDE TYPE | STRUCTURE` as well, is
aligned as the strictest of its components, so it can leave a gap that the components flattened would not. `c1`
followed by a substructure or an include `{c1 i}` is `c1`, a gap, `c1`, a gap and `i`, while `c1 c1 i` is one
character-like fragment `c2` and `i`: a move between the two is a syntax error either way, and so is one between the
first and `c1 c1`, or a `c2` field; `i` followed by `{i int8}` and `i i int8` do not match either, nor `x1` with an
include `{c1 i}` and `x1` against `x1 c1 i x1`. A structure with a substructure and one with an include of the same type
match, and so do `c1` followed by `{c2 i}` and `c1` followed by `{c1 c1 i}`.

abap2go moves by the fragments of the components flattened, without the gaps (`runtime/go/abap/fragment.go`, and the
compiled form below), and gives every valid move its result: two structures whose views match with the gaps still
match without them, as dropping the gaps and joining what they separated makes the same of both sides, and the
characters, bytes and values go to the same components, as the cells with substructures and includes show. A move
valid only without the gaps is a syntax error; as ABAP code is assumed valid ([aot_for_abap.md](../aot_for_abap.md),
"Valid input is assumed"), it is not checked.

**Between flat structures.** Over the length of the shorter structure the fragment views must be the same, except
that the last fragment of the structure with fewer fragments may be the start of the other's at the same place: a
character-like or byte-like fragment at most as long as the other's, or numeric components of the same types as the
first ones of the other's. Any other move is a syntax error, an alignment gap included: `c3` into `c1 c1 i` (the `c3`
would reach over the `i`), `c3 i` and `c2 i` either way, `c1 i` and `c2` either way (the gap behind `c1` against
`c2`), `x1 i` into `x2 i`, `p LENGTH 8` into `p LENGTH 4`; while `i` and `i i`, `c2 i` and `c2 i i`, and `c1 i` and
`c1 i c2` are valid either way. Valid moves go fragment by fragment, as long as both structures have one:
- a character-like fragment takes the characters of the source fragment, its components joined, as they are,
  left-aligned, cut or padded with blanks; a byte-like fragment its bytes, padded with bytes 00. The components of
  the target fragment take their share of it wherever the components of the source end: `c3 c5` holding `abc` and
  `defgh` gives `abcde` and `fgh` in `c5 c3`, and a nested structure is flattened, `c5 c5` into `c1` followed by a
  nested `c2 n2` gives `a`, `bc` and `de`. They take it whatever their types: an `n` takes letters and blanks, a `d`
  any eight characters, as no conversion takes place
- a numeric fragment takes the values of its components, one by one, as far as both have one; a `p` takes the digits of the source, so its decimal point
  moves with the decimals of the target: 999 in a `p LENGTH 2 DECIMALS 0` gives 0.999 in a `p LENGTH 2 DECIMALS 3`,
  where a move of the component itself raises `CX_SY_CONVERSION_OVERFLOW`
- the components of the target behind the shared fragments are expected to hold blanks where they are character-like,
  `n`, `d` and `t` included (not their initial value), and their initial value otherwise.

Nothing is raised: a valid move always takes place.

**Between a flat structure and an elementary field.**
- A character-like flat structure is taken as a field of type `c` of its length in characters: an elementary field
  of any type is converted into that `c` field by the rules above, and the characters are cut at the lengths of the
  components, as they are; the other way round the components' characters, joined, are converted into the field.
  So `i` 123 into a structure of `c LENGTH 2` and `n LENGTH 3` gives `' 1'` and `'23 '`, and that structure holding
  `'ab'` and `'123'` raises `CX_SY_CONVERSION_NO_NUMBER` moved into an `i`.
- Any other flat structure takes or gives only a field of type `c`, at most as long as its first fragment, which must
  be character-like: the field is that fragment, as a `c` of the fragment's length. As a target, its other
  character-like components are expected to hold blanks and the others their initial value. Any other move is a
  syntax error: a `string`, a longer `c`, or a number into such a structure, and such a structure into anything but a
  short enough `c`.

**What abap2go compiles** (decision "Storage", [aot_for_abap.md](../aot_for_abap.md)). Every valid move above, on
the generic path (`runtime/go/abap/fragment.go`) and in compiled code, which takes a structure as typed components
and emits the move from the two types. A character-like or byte-like fragment whose components line up on the two
sides (the ends of their components short of the end of the shorter fragment are the same) is moved component by
component, each cut or padded; any other such fragment takes the source's components joined, cut or padded to its
length and cut at its own components; a numeric component takes the value of the component at its place. A move
between a flat structure and an elementary field converts the field to a `c` as long as the first fragment and cuts
it at its components, or joins the characters of the first fragment into a `c` and converts that to the field. Valid
ABAP is assumed ([aot_for_abap.md](../aot_for_abap.md), "Valid input is assumed"): a move the rules make a syntax error
is not checked, and its result is undefined; abaplint does not report most of them yet (arcanist123/abaplint#52 and
#32). Nested structures are flattened in compiled code as on the generic path (2026-12-10).

The cells are in [`testdata/structure_move.tsv`](../../runtime/go/abap/testdata/structure_move.tsv) (111: 85 run, 26
syntax errors); it declares its types in `#type` lines, the notation of `runtime/go/abap/celltypes_test.go`. Four of
them are not run end to end, as abaplint reports a type error for them: an `x` and an `xstring` field moved into a
character-like structure, to be fixed upstream, and the moves between a structure with a substructure and one with an
include of the same type, as abaplint lays out a plain include as its components flattened
([arcanist123/abaplint#176](https://github.com/arcanist123/abaplint/issues/176)).

## Internal tables

Moves between internal tables (step 4 of milestone 2, 2026-12-11), after the keyword documentation page *Conversion
Rules for Internal Tables*. A table can be moved only into a table, and only where the row types are compatible or
convertible; the kinds and keys of the two tables do not count. Moving a table into an elementary field or a
structure, or the other way round, and moving between tables whose row types cannot be converted (a table of tables
into a table of `i`, a table of a structure with an `i` component into a table of `i`) are syntax errors.
- The target's rows are deleted first. Then each row of the source, in the source's order, becomes a row of the
  target: a copy where the row types are compatible, the row converted by the rules of its type where they are not
  (`c3` rows into `string` rows lose their trailing blanks, `i` rows into `c3` rows are right-aligned with the sign
  behind them, a flat structure into an elementary row by the rules of *Structures* above, a table row into a table
  row of another kind or key by these rules in turn).
- The rows go into the target as a block: a standard table takes them in the source's order, a hashed table too (its
  order of insertion), a sorted table puts each where its key belongs, rows of an equal key in the source's order
  ([tables.md](tables.md), "The order of the rows").
- A duplicate of a unique key of the target, among the rows or with one another, ends the program with
  `ITAB_DUPLICATE_KEY`, which cannot be caught. A key compares by value, as the comparison does: `decfloat34` rows
  1.0 and 1.00, or 0 and -0, are duplicates of a unique `table_line` key.
- A row whose conversion raises an exception (`CX_SY_CONVERSION_NO_NUMBER`, `CX_SY_CONVERSION_OVERFLOW`) stops the
  move: the target holds the rows converted before it, its old rows gone, and the exception can be caught.
- A table moved into itself is unchanged.

The cells are in [`testdata/itab_types.tsv`](../../runtime/go/abap/testdata/itab_types.tsv) and run on the generic
path (`abap.Convert`). The compiler compiles moves between tables of one type and, with `MOVE-CORRESPONDING`, of
another kind or key with rows of the same type (`abap.MoveRows`); the rest comes with step 4.

## Known gaps

- The rules specified on 2026-11-28 (the largest time stamp for a time within the last second of 9999-12-31, the
  negative zero of `-0.0` and `-1E-400` in f, and the start values of `VALUE` that differ from a move) are
  implemented since 2026-12-03.
- The compiler uses the cells for `=` between variables and literals, `VALUE` and `out->write( )`. Other places
  that convert (parameter passing, `MOVE-CORRESPONDING`, table keys, string templates) follow as those statements
  are compiled; they call the same `abap.Convert`.
- The value left in a target is stored for `=` and `result = expression` (`abap.Move` and `abap.Compute`). Other
  places that convert follow as those statements are compiled.
- Speed: the cell is chosen at run time, also for static operands, and every numeric cell goes through exact
  decimal arithmetic (`math/big`) for now. Static operands get their cell chosen at build time once `ASSERT` and
  control flow are compiled ([aot_for_abap.md](../aot_for_abap.md), "Static operands: the cell is chosen at build
  time, after control flow is compiled"); both paths must pass the same test cases.
