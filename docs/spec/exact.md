# EXACT of a data object

The lossless assignment `EXACT type( dobj )` of an elementary data object (`abapmove_exact`, "Checking Elementary Data
Objects", "Valid Values for Lossless Assignments", "Suitable Values for Lossless Assignments"): which pairs of types it
refuses, which values it checks and which exception each check raises. `EXACT` of an arithmetic expression is a lossless
calculation, in [calculation.md](calculation.md), "EXACT"; the special values of `f` and `decfloat` are in
[special_values.md](special_values.md). Structures, internal tables and enumerated types are not part of milestone 1.

`EXACT` takes the value the move of the conversion table ([conversion.md](conversion.md)) gives, after checking that
nothing is lost. The checks come first: **an exception leaves the target as it was**, whatever the move would have left
there.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`exact_conversion.tsv`](../../runtime/go/abap/testdata/exact_conversion.tsv) | 7,453 | the cells of `conversion.tsv` under `EXACT`, line for line |
| [`exact_extra.tsv`](../../runtime/go/abap/testdata/exact_extra.tsv) | 4,646 | invalid `d`, `t` and `n` contents, `p` fields holding given bytes, `f` values with more than 15 digits or with decimals, text with blanks, hex text of every length, empty and blank text |
| [`exact_target.tsv`](../../runtime/go/abap/testdata/exact_target.tsv) | 9,915 | every cell that raises, with the target's value before and after |
| [`exact_syntax.tsv`](../../runtime/go/abap/testdata/exact_syntax.tsv) | 756 | every pair of 27 source and 28 target types with static types: accepted, refused, or a warning |

The first three run on the generic path (`runtime/go/abap/exact_test.go`, `abap.ConvertExact`) and end to end
(`test/cells/`); `exact_syntax.tsv` runs end to end. End to end the operands have static types, so a cell of a pair
that `EXACT` refuses (below) is a syntax error: invalid ABAP, which abap2go does not check and whose result is
undefined ([aot_for_abap.md](../aot_for_abap.md), "Valid input is assumed"), and it is not run. A `p` field holding bytes that are no packed number (`@x1A2B3C`),
or a negative zero, can only be written into a `p` by casting or overlaying bytes, which is outside the milestone
([storage.md](storage.md)): those 388 cells are not run, and an `EXACT` of a `p` in abap2go never meets an invalid
value. End to end a valid `p` given as bytes is declared with its value; a declaration writes the sign C or D, so the
28 cells of a zero with the sign F, which hold the value of the cells with C, are not run end to end.

## Pairs EXACT refuses

With static types a refused pair is a syntax error; with a generic operand it raises
`CX_SY_CONVERSION_EXACT_NOT_SUP` when the statement runs. Refused are the kinds whose values are always lost:

- `x` and `xstring` with `n`, `d`, `t`, `utclong` and every numeric type, in both directions;
- `d` and `t` into `b` and `s`; `d` into `t` and `t` into `d` (which a move does not allow either);
- `utclong` with any type but `c` and `string`;

and the lengths too short for every value of the source:

| Source | Target | Refused when |
|---|---|---|
| `c` | `d`, `t` | the source is shorter than 8, 6 characters |
| `c` | `x` | the source has fewer than two characters per byte of the target |
| `x` | `x` | the lengths differ |
| `x` | `c` | the target has fewer than two characters per byte of the source |
| `n` | `c` | the source is longer |
| `n` | `d`, `t` | the source is not exactly 8, 6 digits long |
| `d`, `t` | `c` | the target is shorter than 8, 6 characters |
| `d`, `t` | `n` | the target is not exactly 8, 6 digits long |
| `d`, `t` | `p` | the target has fewer than 7, 5 places before the decimal point (3652060 days, 86399 seconds) |
| `utclong` | `c` | the target is shorter than 27 characters: a syntax error with static types, `CX_SY_CONVERSION_DATA_LOSS` with a generic operand |

**Same type.** Between operands of the same type (kind, length and decimals) `EXACT` checks nothing; the syntax check
warns that the conversion is redundant. Two `c` of different lengths are not the same type and are checked.

## Valid values of the source

| Source | Valid | Otherwise |
|---|---|---|
| `c`, `string`, `x`, `xstring`, `i`, `int8`, `b`, `s`, `p` | every value | |
| `n` | digits only; a blank is not one | `CX_SY_CONVERSION_NO_NUMBER` |
| `d` | `00000000`, or a date from 0001-01-02 to 9999-12-31 outside 1582-10-05 to 1582-10-14 | `CX_SY_CONVERSION_NO_DATE` |
| `t` | hours 00 to 23, minutes and seconds 00 to 59 | `CX_SY_CONVERSION_NO_TIME` |
| `f` | an integer of at most 15 digits | `CX_SY_CONVERSION_INEXACT_FLTP`, after the checks of the target's range |
| `decfloat16`, `decfloat34` | every finite value | `CX_SY_CONVERSION_NO_NUMBER` ([special_values.md](special_values.md)) |
| `utclong` | every value | |

`00010101` holds day 0 and is not valid, though the initial value `00000000` is. The keyword documentation lists
minutes and seconds from 01; 00 is valid as well, so that `120000` and `000000` are times.

An `f` that is not valid raises `CX_SY_CONVERSION_INEXACT_FLTP` into every target but one whose range it leaves:
`EXACT i( f 1E15 )`, `EXACT n4( f -2.5 )`, `EXACT d( f 1E22 )` and `EXACT c3( f 0.5 )` raise
`CX_SY_CONVERSION_OVERFLOW`. It raises into `string` and `decfloat34` too: `EXACT string( f 0.5 )` is not `5.0000000000000000E-01`.

## Suitable values for the target

**`i`, `int8`, `b`, `s`, `p`, `decfloat16`, `decfloat34`.** The value of the source must fit the range
(`CX_SY_CONVERSION_OVERFLOW`, as the move raises it) and come out unrounded (`CX_SY_CONVERSION_ROUNDING`). A text is
read as the move reads it, a blank text as 0; a `d` is its day number, a `t` its seconds. **A `p` into `int8` is not
checked for rounding**: `EXACT int8( p 1.50 )` is 2, as the move gives it, while `EXACT i( p 1.50 )` raises.

**`f`.** An integer of at most 15 digits: from an `int8`, `p`, `decfloat`, `n` or a text; every `i`, `b`, `s`, `d` and
`t` value fits. Otherwise `CX_SY_CONVERSION_INEXACT_FLTP`, after an overflow of the move (`EXACT f( '1E400' )` raises
`CX_SY_CONVERSION_OVERFLOW`). A text must be one number, in scientific notation or not, with no blank inside: `'- 3'`
and `'1 2'` raise `CX_SY_CONVERSION_NO_NUMBER`, `'-1.5E+2'` and `'12-'` are numbers.

**`c`.**

- From `c` and `string`: no longer than the target, the trailing blanks of a `c` not counted, those of a `string`
  counted. Otherwise `CX_SY_CONVERSION_DATA_LOSS`.
- From `xstring`: two characters per byte, no more than the target has, otherwise `CX_SY_CONVERSION_DATA_LOSS`.
- From a number: the text of the move, without `*` (`CX_SY_CONVERSION_OVERFLOW`) and with the value of the source
  (`CX_SY_CONVERSION_ROUNDING`); the blank of a positive sign need not fit. A `decfloat` the move writes with a
  positive exponent overflows when not even one digit with that exponent fits: `EXACT c3( decfloat 1E+2 )` raises
  `CX_SY_CONVERSION_OVERFLOW`, though the move writes `100`.
- From `d`, `t`, `n`: the lengths above decide; the value must be valid.

**`string`.** Every valid value.

**`n`.**

- From a number: not negative after rounding to an integer, and no more digits than the target, both
  `CX_SY_CONVERSION_OVERFLOW`; then an integer, `CX_SY_CONVERSION_ROUNDING`. So `EXACT n4( -0.49 )` raises
  `CX_SY_CONVERSION_ROUNDING` and `EXACT n4( -1.5 )` `CX_SY_CONVERSION_OVERFLOW`.
- From `c`, `string`, `n`: blanks around one run of digits, or blanks only, else `CX_SY_CONVERSION_NO_NUMBER`; no more
  digits after the leading zeros than the target has, else `CX_SY_CONVERSION_OVERFLOW`.

**`x`.**

- From `c`: the trailing blanks dropped, a character that is no hex digit (`0`–`9`, `A`–`F`) raises
  `CX_SY_CONVERSION_NO_RAW`; then more than two characters per byte of the target `CX_SY_CONVERSION_DATA_LOSS`, an odd
  number or fewer `CX_SY_CONVERSION_NO_RAW`.
- From `string`: an odd number of characters or one that is no hex digit, `CX_SY_CONVERSION_NO_RAW`; then fewer bytes
  than the target `CX_SY_CONVERSION_SRC_TOO_SHORT` (the empty string too), more `CX_SY_CONVERSION_DATA_LOSS`.
- From `xstring`: exactly the length of the target, `CX_SY_CONVERSION_SRC_TOO_SHORT` or `CX_SY_CONVERSION_DATA_LOSS`.

**`xstring`.** From `c` and `string`: an even number of hex digits, the trailing blanks of a `c` dropped, else
`CX_SY_CONVERSION_NO_RAW`.

**`d`, `t`.**

- From a number: 0 to 3652060 days, 0 to 86399 seconds, `CX_SY_CONVERSION_OVERFLOW` outside after rounding; then an
  integer, `CX_SY_CONVERSION_ROUNDING`.
- From `c` (its trailing blanks dropped), `string` and `n`: a valid date or time as above, nothing else, else
  `CX_SY_CONVERSION_NO_DATE`, `CX_SY_CONVERSION_NO_TIME`. A blank `c` is no date.

**`utclong`.** From `c` and `string` as the move: [conversion.md](conversion.md), "utclong".

## The order of the checks

1. A refused pair.
2. A special value of `f` or `decfloat` ([special_values.md](special_values.md)).
3. The valid values of `n`, `d` and `t`, and a text into `f` being a number.
4. The suitable values for `c`, `n`, `x`, `xstring`, `d` and `t` (for an `f` source that is not valid, a rounding
   here is `CX_SY_CONVERSION_INEXACT_FLTP`).
5. The exception of the move.
6. Rounding and the 15 digits of `f` against the target's value, then `CX_SY_CONVERSION_INEXACT_FLTP` for an `f` source
   that is not valid.
