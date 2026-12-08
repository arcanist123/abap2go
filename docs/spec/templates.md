# String templates

The string template part of the output formatting table of the rule-table specification
([compiler_history.md](../compiler_history.md), milestone 1, step 4): the text a string template `|…|` gives for
its literal parts and for an embedded expression `{ x }` of each elementary kind, with and without format options,
and the chaining operator `&&`. The structure follows the ABAP keyword documentation, *String Templates*, *Embedded
Expressions* and *Formatting Options*.

**Status (2026-11-29).** Specified, each with its cells:
- the literal parts, 112 cells ([`template_literals.tsv`](../../runtime/go/abap/testdata/template_literals.tsv))
- the text of an embedded expression without format options, 1,991 cells
  ([`template.tsv`](../../runtime/go/abap/testdata/template.tsv))
- the options `WIDTH`, `ALIGN`, `PAD`, `CASE`, `SIGN` and `ZERO`, 3,819 cells
  ([`template_options.tsv`](../../runtime/go/abap/testdata/template_options.tsv))
- `DECIMALS`, `STYLE` and `EXPONENT`, 20,648 cells
  ([`template_numbers.tsv`](../../runtime/go/abap/testdata/template_numbers.tsv))
- `XSD` and `ALPHA`, 5,979 cells
  ([`template_xsd_alpha.tsv`](../../runtime/go/abap/testdata/template_xsd_alpha.tsv))
- `ALPHA` assigned to a field of fixed length, 1,016 cells
  ([`template_alpha_target.tsv`](../../runtime/go/abap/testdata/template_alpha_target.tsv))
- the chaining operator `&&`, 545 cells
  ([`template_chain.tsv`](../../runtime/go/abap/testdata/template_chain.tsv))
- options on calculated expressions, 378 cells in
  [`calculation_contexts.tsv`](../../runtime/go/abap/testdata/calculation_contexts.tsv)
- `CURRENCY`, `NUMBER`, `DATE`, `TIME`, `TIMESTAMP` and `COUNTRY`, 14,998 cells
  ([`template_session.tsv`](../../runtime/go/abap/testdata/template_session.tsv))
- `TIMEZONE`, 7,171 cells ([`template_timezone.tsv`](../../runtime/go/abap/testdata/template_timezone.tsv))

The special values in templates are specified in
[special_values.md](special_values.md), "String templates", with 315 cells (`special_template.tsv`), and the embedded
arithmetic expressions in [calculation.md](calculation.md) (calculation type, 77 cells of
`calculation_contexts.tsv`). The runtime has what is specified here (`runtime/go/abap/template.go`,
`template_number.go`, `template_text.go`, `template_session.go`), and the compiler compiles string templates
([compiler_history.md](../compiler_history.md), milestone 1, step 7).

`WRITE` takes strings only ([compiler_roadmap.md](../compiler_roadmap.md), "Purpose"), so string templates are
where a program formats a value. The user settings that the options follow are given in
[user_setup.md](user_setup.md).

## Scope

- Embedded expressions whose result is elementary: data objects of the 16 kinds, arithmetic expressions, built-in
  functions of the milestone, `CONV` and `EXACT`. Not part of milestone 1: structures, internal tables, references,
  method calls (but for their order of evaluation, below) and the other constructor expressions.
- Every format option. The options that read customizing are specified in full (decided 2026-11-28): what they read
  (the decimals of a currency, the formats of a country, the rules of a time zone) is a static input of the session,
  taken from the user setup file as the user settings are. The cells name the setup they run with.
- Format options with a dynamic value, `ALIGN = (dobj)`, are part of the milestone: per the keyword documentation
  the option takes the value of the data object, and the constants of `CL_ABAP_FORMAT` only name the values
  (`A_LEFT` is the `i` value 1), so `ALIGN = (n)` with an `n TYPE i` needs no class. To be specified per option: the
  value of each format (the numbering differs between options: `D_ISO` is 2, `T_ISO` is 1), the type the data
  object is converted to (`i`, `OUTPUTSTYLE` for `STYLE`), and what a value that names no format does. That value is
  known only at run time, so it has cells of its own. The same holds for `escape( … format = … )`
  ([compiler_history.md](../compiler_history.md), `spec/functions.md`).

## Literal parts

Specified 2026-11-29. Every character between the delimiters `|` and an embedded expression stands for itself, quotes,
backquotes, `"` and leading and trailing blanks included, except for these:

| Written | Stands for |
|---|---|
| `\|`, `\{`, `\}`, `\\` | `|`, `{`, `}`, a backslash |
| `\n` | U+000A |
| `\r` | U+000D |
| `\t` | U+0009 |

Syntax errors: a backslash in front of any other character; a `|`, `{` or `}` without a backslash where it does not
delimit; a line break in a literal part; an embedded expression without a blank after `{` and before `}`, or an empty
one. A template is of type `string`; `||` is the empty string.

An embedded expression may run over several lines and hold comments, and it may hold a template of its own.

Literal parts are decoded when the program is built, so the runtime has nothing for them, and the cells of
[`template_literals.tsv`](../../runtime/go/abap/testdata/template_literals.tsv) run end to end only.

## Embedded expressions without format options

`|{ x }|` gives the value in a form of its own: no digit separators, no date or time separators, no conversion exit
of the data type (`ALPHA` is only applied on request), and nothing read from the user settings. The text is that of
the value, never padded to an output length, and it differs from the move of the value into a `string` where the
table says so.

| Kind | Text | Examples |
|---|---|---|
| `c` | the characters without trailing blanks (U+0020 only: a tab or U+3000 at the end stays) | `'ab '` is `ab`, an initial field is empty |
| `n`, `d`, `t` | the characters as they are, without separators, invalid content included, without trailing blanks, as for `c` | `20240229`, `00000000`, `123456` |
| `string` | the value as it is, trailing blanks kept | `` `a ` `` is `a ` |
| `x`, `xstring` | two upper case hexadecimal digits per byte, every byte of an `x` field | `0AFF00`, an empty `xstring` is empty |
| `i`, `int8`, `b`, `s` | the digits, a negative number with `-` in front, no place for a sign otherwise | `0`, `-1000` |
| `p` | all its decimals, at least one digit before the decimal point, `-` in front | `0.00`, `-0.50`, `7` |
| `f` | mathematical notation, never an exponent, see below | `0.10000000000000001`, `100000000000000000000` |
| `decfloat16`, `decfloat34` | mathematical notation, never an exponent, without trailing zeros of the decimals; zero is `0`, whatever its sign and exponent | `1.50` is `1.5`, `1.00` is `1`, `1.5E+3` is `1500`, `-0.00` is `0` |
| `utclong` | `YYYY-MM-DD hh:mm:ss.fffffff`, seven decimals, a blank between date and time; the initial value is 27 blanks | `2024-02-29 12:34:56.5000000` |

**`f`.** The exact binary value is rounded to 17 significant digits, a tie to the even digit (3.65085601806640625 is
`3.6508560180664062`). If that number has more than 325 decimal places, which only values below 10⁻³⁰⁹ can, it is
rounded again, to 325 places and half away from zero; the second rounding starts from the 17 digits, not from the
binary value. Trailing zeros of the decimals are dropped, and the places before the decimal point beyond the 17
digits are zeros (`1E23` is `99999999999999992000000`). The smallest value is `0.`, 323 zeros and `49`. Zero of
either sign is `0`.

**Decimal floating point** numbers keep every digit, whatever the exponent: `1E+6144` is a `1` and 6,144 zeros.

**Calculated expressions** give the text of their result by the same rules, with one addition for `p`: the result is
formatted as for a `string` target ([calculation.md](calculation.md), "calculation type p, text target"), so its
decimals follow the operation (`p * 1` with a `p` of 7.00 is `7.000`, `p / 1` is `7`, `p - p` is `0`), and the sign
stands in front. A decimal floating point result loses its trailing zeros as a data object does (`d * 1` with `d` 1.50
is `1.5`), while `CONV string( d )` is the move and keeps them (`1.50`). A literal is a data object of its type:
`|{ 'ab ' }|` is `ab`, `` |{ `a ` }| `` keeps its blank.

## Format options

Each option: the kinds it applies to (a syntax error for the others, or ignored), its values, its default, and how
it combines with the others. Cells over every kind it applies to and the boundaries of its value.

### Layout, case and sign: `WIDTH`, `ALIGN`, `PAD`, `CASE`, `SIGN`, `ZERO`

Specified 2026-11-28, with 3,819 cells
([`template_options.tsv`](../../runtime/go/abap/testdata/template_options.tsv)). A statically typed operand and a
generic one give the same text.

**The kinds.** `WIDTH`, `ALIGN`, `PAD` and `CASE` take every kind. `SIGN` and `ZERO` take the numeric kinds only (`i`,
`int8`, `b`, `s`, `p`, `f`, `decfloat16`, `decfloat34`, an arithmetic expression, a numeric function, a number
literal); with any other kind they are a syntax error, also with a text literal such as `'5'` and with a generic
operand that is not numeric (`TYPE data`, `simple`, `any`, `clike`), while `numeric`, `p` and `decfloat` take them. An
option given twice and a keyword that does not exist (`ALIGN = MIDDLE`, `SIGN = PLUS`, `ZERO = X`) are syntax errors.
Among the six options any combination is valid, in any order. How they combine with the other options is part of
those options' rows below.

**The values.**
- `WIDTH = len`: a numeric operand, a data object of any kind but `utclong` (a syntax error), a literal or an
  expression; `WIDTH = (dobj)` is a syntax error. The value is converted to `i` as a move is: text may have blanks
  around it and a trailing sign, an empty text is 0, a fraction is rounded half away from zero (`'5.5'` is 6, `7 / 2`
  is 4 in the calculation type `i`). Text that is no number raises `CX_SY_CONVERSION_NO_NUMBER`, a value beyond `i`
  `CX_SY_CONVERSION_OVERFLOW`.
- `ALIGN`, `CASE`, `SIGN`, `ZERO`: the keyword, or a dynamic value: a data object in parentheses, of any kind but
  `utclong`, a literal in parentheses (`ALIGN = (2)`, `('2')`), or a functional method or constructor expression
  (`CONV i( 2 )`; a `CONV string( … )` or `CONV d( … )` is a syntax error, a built-in function too). A data object
  without parentheses is taken for a keyword and is a syntax error. The value is converted to `i` as `WIDTH` is
  (`CONV f( '2.5' )` is 3) and names the format by the numbers of the constants of `CL_ABAP_FORMAT`:

  | Option | Numbers |
  |---|---|
  | `ALIGN` | 1 `LEFT`, 2 `RIGHT`, 3 `CENTER` |
  | `CASE` | 0 `RAW`, 1 `UPPER`, 2 `LOWER` |
  | `SIGN` | 0 and 1 `LEFT`, 2 `LEFTPLUS`, 3 `LEFTSPACE`, 4 `RIGHT`, 5 `RIGHTPLUS`, 6 `RIGHTSPACE` |
  | `ZERO` | 0 `YES`, 1 `NO` |

  Any other number raises `CX_SY_STRG_FORMAT`, where the order below has the value checked.
- `PAD = c`: a data object of type `c` or `string` (a literal, a constant, a field, a field symbol of a generic
  character type, `simple` or `data`). Other kinds (`n`, `d` and `t` included), parentheses and expressions (`|a|`,
  `c && c`, `to_upper( c )`) are syntax errors. Its first UTF-16 code unit pads, a blank if it is empty (`''`,
  ` `` `), also when that unit is one half of a character outside the Basic Multilingual Plane.

**The order at run time.**
1. `WIDTH` and every dynamic value are converted to `i`, as are `DECIMALS` and `EXPONENT`, in the order in which
   the options are written. The first conversion that fails raises its exception, before any value is checked.
2. The value of `ZERO` is checked.
3. A numeric value that is zero, of either sign (`-0`, `0.00`, `0E+10`), with `ZERO = NO` gives an empty text; the
   values of `ALIGN`, `SIGN` and `CASE` are not checked then, nor those of `DECIMALS`, `STYLE` and `EXPONENT`.
   Step 6 still applies.
4. Otherwise the text is made, with the checks of `DECIMALS`, `STYLE` and `EXPONENT`
   ([below](#numbers-decimals-style-exponent)). Then the values of `ALIGN` and `SIGN` are checked, and that of
   `CASE` for a kind that is not numeric and whose text is not empty (the 27 blanks of an initial `utclong` are a
   text). For the numeric kinds the value of
   `CASE` is not checked.
5. The text of a number gets its sign: a text without a `-` counts as positive, so a zero is positive.

   | `SIGN` | negative | positive or zero |
   |---|---|---|
   | `LEFT` (the default) | `-7` | `7` |
   | `LEFTPLUS` | `-7` | `+7` |
   | `LEFTSPACE` | `-7` | ` 7` |
   | `RIGHT` | `7-` | `7` |
   | `RIGHTPLUS` | `7-` | `7+` |
   | `RIGHTSPACE` | `7-` | `7 ` |

   `CASE = UPPER` and `CASE = LOWER` map every UTF-16 code unit of the text as `to_upper( )` and `to_lower( )` do,
   for every code unit of the Basic Multilingual Plane. The upper case is that of
   [`case_upper.tsv`](../../runtime/go/abap/testdata/case_upper.tsv), the lower case that of
   [`case_lower.tsv`](../../runtime/go/abap/testdata/case_lower.tsv) ([functions.md](functions.md), "Case mapping"). `ǅ` is `Ǆ` in upper case, `İ` is `i` in lower case, and `ß`, `ﬃ` and characters
   outside the Basic Multilingual Plane stay as they are. The hexadecimal digits of `x` and `xstring` are affected
   (`0aff`). In the text of a number the only letters are those of an exponent, which the options of
   [the next section](#numbers-decimals-style-exponent) add: `CASE = LOWER` gives `1.5e+03`, and a value that
   names no case has no effect there.
6. If `WIDTH` is greater than the length of the text, counted in UTF-16 code units (a character outside the Basic
   Multilingual Plane counts two), the text is padded to that length: `LEFT` pads on the right, `RIGHT` on the left,
   `CENTER` puts half of the padding, rounded down, on the left and the rest on the right (`ab` in 7 is `  ab   `).
   `CASE` does not affect the padding. A `WIDTH` that is not greater, 0 or negative has no effect, and so have
   `ALIGN` and `PAD` without it. The text is the one without format options (above): the blanks of a `string` and
   the leading blanks of a `c` count, the trailing blanks of a `c` are gone before.

A text longer than a string can hold raises `CX_SY_STRING_SIZE_TOO_LARGE` (`WIDTH = 2147483647`). Per the keyword
documentation a `WIDTH` less than the minimum required length is ignored, and so it is for every value and every
alignment: a negative `WIDTH` with `CENTER` (also through `ALIGN = (3)`) and one of `-2147483648` have no effect
either (decision "Documentation enforced behaviour" in [aot_for_abap.md](../aot_for_abap.md)).

**Calculated expressions** give the text of their result as without format options, then the options apply:
`p * 1` with a `p` of -1.50 and `SIGN = RIGHT` is `1.500-`, `i * 0` with `ZERO = NO` is empty.

**With the other options** (those of the session are given [below](#the-options-that-read-the-session)): `SIGN` cannot
be combined with `STYLE`, `XSD` and `DATE`, `ZERO` not with `TIMESTAMP`, `TIMEZONE` and `DATE` (syntax errors); `SIGN`
and `ZERO` with `CURRENCY`, `NUMBER` and `DECIMALS`, and `ZERO` with `XSD`, are valid. [`ALPHA`](#alpha) takes `WIDTH` and `CASE`
only.

### Numbers: `DECIMALS`, `STYLE`, `EXPONENT`

Specified 2026-11-29. A statically typed operand and a generic one give the same text. The cells are those of
[`template_numbers.tsv`](../../runtime/go/abap/testdata/template_numbers.tsv).

**The kinds** (anything else is a syntax error):

| Option | Takes |
|---|---|
| `DECIMALS` | the numeric kinds, `utclong`, a number literal, an arithmetic expression, a numeric function; a generic operand of type `numeric`, `p` or `decfloat` |
| `STYLE` | as `DECIMALS`, without `utclong` |
| `EXPONENT` without `STYLE` | `f`, `decfloat16`, `decfloat34`, a generic `decfloat`, and an arithmetic expression or numeric function of any numeric type, where it has no effect on a result that is neither `f` nor decimal floating point |
| `EXPONENT` with `STYLE = SCIENTIFIC` | as `STYLE` |

An `n` is not a numeric kind: none of these options takes it, nor a substring of it or a field symbol typed `n`.

A **numeric function** is a built-in function with a numeric result, whatever its arguments are (character-like, date,
time, byte-like and generic ones included): also `strlen( )`, `lines( )` or `abs( n )`. `EXPONENT` without `STYLE`
takes effect exactly when the result at run time is `f` or decimal floating point: always for `round( )` and
`rescale( )`, and for `abs( )` of a generic argument as the type assigned decides. These calls are not cells yet.

**The values.**
- `DECIMALS = n` and `EXPONENT = e`: a value like that of `WIDTH` (a data object of any kind but `utclong`, a literal
  or an expression, not a data object in parentheses), converted to `i` as a move is.
  `cl_abap_format=>exp_preserve` is the `i` 2147483647.
- `STYLE`: a keyword, or a dynamic value as for `ALIGN`. The numbers are 0 `SIMPLE`, 1 `SIGN_AS_POSTFIX`,
  2 `SCALE_PRESERVING`, 3 `SCIENTIFIC`, 4 `SCIENTIFIC_WITH_LEADING_ZERO`, 5 `SCALE_PRESERVING_SCIENTIFIC` and
  6 `ENGINEERING`; -1 is as without the option.

**Combinations.** Syntax errors: `EXPONENT` with a `STYLE` keyword other than `SCIENTIFIC`; `DECIMALS` with
`STYLE = SCALE_PRESERVING` or `SCALE_PRESERVING_SCIENTIFIC`; `STYLE` with `SIGN`, `XSD`, `DATE`, `TIME`, `TIMESTAMP`
or `TIMEZONE`, and a `STYLE` keyword with `CURRENCY`; `EXPONENT` with `XSD`, `CURRENCY`, `DATE`, `TIME`, `TIMESTAMP`
or `TIMEZONE`; `DECIMALS` with `XSD`, `CURRENCY`, `DATE` and `TIME`. `STYLE`, `DECIMALS` and `EXPONENT` are valid with
`WIDTH`, `ALIGN`, `PAD`, `CASE`, `ZERO`, `NUMBER` and `COUNTRY`, and `DECIMALS` and `EXPONENT` with `SIGN`. With a
dynamic `STYLE` the run time decides: a number that names no style, `DECIMALS` of any value (-2147483648 included)
with 2 or 5, and `EXPONENT` with anything but -1 and 3 raise `CX_SY_STRG_FORMAT`.

**Signs.** The text of a number has `-` in front of a negative value, which `SIGN` then moves or replaces. A value
that a rounding or cutting turns into zero keeps its `-` (`-0.4` with `DECIMALS = 0` is `-0`), except for some `p`
values (below). A zero has no sign, except where a style keeps it.

#### Without `STYLE`: `i`, `int8`, `b`, `s`

`DECIMALS = n` with `n` from 0 to 14 appends a decimal point and `n` zeros. A negative `n` cuts off the last `-n`
digits without rounding (`12345` with -1 is `1234`, `-7` with -1 is `-0`), for every negative value: -2147483648 too
gives `0` or `-0`.

An `n` above 14 ends the program with the runtime error `RUNT_INTERNAL_ERROR`, for these kinds and for `p`, data
objects and calculated values alike: the keyword documentation calls it an uncatchable exception and names no runtime
error. It cannot be caught, and no `CLEANUP` block runs. A value that is zero with `ZERO = NO` is empty before.

#### Without `STYLE`: `p`

`DECIMALS = n` rounds half away from zero to `n` decimals, up to 14; above, see the integers. A negative `n` divides
the value by 10 to the power `-n` and rounds that to an integer (`12345.67` with -1 is `1235`), for every negative
value: from a large one on the result is `0`.

- A negative value that becomes zero keeps its `-` if at most half of the decimals of its type, rounded up, are cut
  off, or if the first digit cut off, or one before it, is not zero. With `DECIMALS = 0`, a `p` with 2 decimals gives
  `0` for `-0.01` and `-0` for `-0.25`.
- The text is complete, however many digits it has: it has the minimum length required to represent the entire
  result.

The decimals of a calculated `p` are those it has in a `string` (above, "Calculated expressions").

#### Without `STYLE`: `f`

`DECIMALS = n` rounds the 17 digits of the value half away from zero to `n` decimals, 16 at most: a negative `n` is 0
and one above 16 is 16, as the keyword documentation says. Where the 17 digits have fewer decimals, zeros are
appended: `1.005` with 20 is `1.0049999999999999`, `100` with 15 is `100.000000000000000`, `1E16` with 2 is
`10000000000000000.00`. The text without its `-` is at most 327 characters, the output length of an `f`: decimals
are rounded off to fit.

`EXPONENT = e` follows the rules of the keyword documentation:
- A positive `e` of more than three digits counts with its first three: 1234 is 123, 6111 is 611.
- The mantissa is the value divided by 10 to the power `e`, written as without `EXPONENT` (with `DECIMALS` as just
  described), followed by `E`, the sign and at least two digits of `e`; for `e` = 0 nothing follows. The text without
  its `-` is at most 327 characters, the output length of an `f`: decimals are rounded off to fit.
- An `e` greater than the exponent of the value plus 16 leaves only zeros in the mantissa: `0`, or with `DECIMALS` a
  zero with that many decimals, the sign of the value in front (`1.5` with 20 is `0E+20`, `-1.5` is `-0E+20`). The
  exponent of the value is that of its scientific notation, 0 for a zero.
- Where the digits before the decimal separator do not fit the 327 characters, the option is ignored: the text is
  that without `EXPONENT` (`1.5` with -400 is `1.5`).
- `exp_preserve`: scientific notation, one digit before the point, the further digits without trailing zeros or
  `DECIMALS` of them (0 to 16). A rounding that reaches 10 raises the exponent (`9.5` with `DECIMALS = 0` is
  `1E+01`).

#### Without `STYLE`: `decfloat16`, `decfloat34`

`DECIMALS = n`: a negative `n` counts as 0, -2147483648 too, and there is no upper limit: the value is rounded half
away from zero to `n` decimals, in mathematical notation, zeros appended as needed, within the limit of 8,200
characters below (2147483647 gives a text of 8,200 characters).

`EXPONENT = e`:
- `exp_preserve`: scientific notation of the value without the trailing zeros of its coefficient, except those its
  format needs to hold the exponent (the `decfloat34` `1E+6112` is `1.0E+6112`). With `DECIMALS = n` it has `n`
  digits after the point; a rounding that carries keeps the extra digit (`9.5` with 0 is `1.0E+01`);
- from -9999 to 9999: the value divided by 10 to the power `e` in mathematical notation, with `DECIMALS` or without
  trailing zeros, followed by the exponent, also for 0 (`E+00`);
- any other value raises `CX_SY_CONVERSION_OVERFLOW`, -2147483648 included.

A text with options is at most 8,200 characters: decimals are rounded off to fit, and where the rest does not fit,
`CX_SY_CONVERSION_OVERFLOW` is raised.

#### With `STYLE`

Every numeric kind is formatted as a decimal number: an `f` by its 17 digits without trailing zeros (`-0` keeps its
sign), a `p` and a decimal floating point number with its scale. `DECIMALS` follows the rule of decimal floating point
numbers for every kind (negative values, no upper limit, no limit of 14), and so does the limit of 8,200 characters,
in every style.

Except in the two scale preserving styles, trailing zeros are dropped first (kept only as far as an exponent above
6111 needs them) and a zero is `0` without sign.

| `STYLE` | Text | `-1234.50` (`p`) |
|---|---|---|
| `SIMPLE` | mathematical notation | `-1234.5` |
| `SIGN_AS_POSTFIX` | the same without sign, followed by `-` or a blank | `1234.5-` |
| `SCALE_PRESERVING` | the form of the move into a `string` ([conversion.md](conversion.md), **ieee**), the scale and the sign of a zero kept | `-1234.50` |
| `SCIENTIFIC` | one digit before the point, `E`, the sign and at least two digits of the exponent | `-1.2345E+03` |
| `SCIENTIFIC_WITH_LEADING_ZERO` | `0.` and the digits, the exponent one higher | `-0.12345E+04` |
| `SCALE_PRESERVING_SCIENTIFIC` | every digit of the coefficient, one before the point, at least four digits of the exponent, the sign of a zero kept | `-1.23450E+0003` |
| `ENGINEERING` | an exponent that is a multiple of 3, 1 to 3 digits before the point | `-1.2345E+03` |

A zero is `0E+00` in `SCIENTIFIC`, `SCIENTIFIC_WITH_LEADING_ZERO` and `ENGINEERING`, with `DECIMALS` zeros after a
point.

`DECIMALS = n` is the number of digits after the point, rounded half away from zero:
- `SCIENTIFIC` keeps the extra digit of a rounding that carries (`9.995` with 2 is `1.000E+01`);
- `SCIENTIFIC_WITH_LEADING_ZERO` has exactly `n` (`9.5` with 1 is `0.1E+02`). With `n` of 0 or less there is no text,
  and the result is 8,200 asterisks, for a zero too;
- `ENGINEERING` moves to the next multiple of 3 when the rounding reaches 1000 (`999.999` with 0 is `1E+03`).

`STYLE = SCIENTIFIC` with `EXPONENT = e` formats as a decimal floating point number with that `EXPONENT`, for every
numeric kind; `exp_preserve` is as without it.

#### `DECIMALS` on a `utclong`

`DECIMALS = n` from 0 to 7 gives `n` decimals of the second, the further ones cut off, without a point for 0. The
initial value is as many blanks. Any other `n` raises `CX_SY_CONVERSION_NO_DATE_TIME`, before the values of the other
options are checked; -2147483648 is as without the option.

### XML Schema form: `XSD`

Specified 2026-11-29. `XSD = YES` gives the value in the form of XML Schema; `XSD = NO`, the default, is as without
the option. A statically typed operand and a generic one give the same text.

**The kinds.** Every kind, an arithmetic expression, a function and a literal.

**The values.** The keyword, or a dynamic value as for `ALIGN`: 1 is `YES`, every other number is `NO`, without an
exception.

**Combinations.** `XSD` takes `WIDTH`, `ALIGN`, `PAD`, `CASE` and, for a numeric operand, `ZERO`. With `SIGN`,
`DECIMALS`, `STYLE`, `EXPONENT`, `CURRENCY`, `NUMBER`, `COUNTRY`, `ALPHA`, `DATE`, `TIME`, `TIMESTAMP` or `TIMEZONE`
it is a syntax error, whatever its value.

| Kind | Text with `XSD = YES` | Examples |
|---|---|---|
| `c`, `string` | as without options, the characters of XML not escaped | `<&>` is `<&>` |
| `n` | the characters of the field, which all have to be digits, else `CX_SY_CONVERSION_NO_NUMBER` | `00123` |
| `d` | the characters of the field with `-` after the fourth and the sixth, whatever they are | `2024-02-29`, `0000-00-00`, an `2024` and blanks is `2024-  -  ` |
| `t` | the characters with `:` after the second and the fourth | `12:34:56`, `24:00:00` |
| `x`, `xstring` | Base64; an `x` field without the zero bytes at its end | `0AFF` is `Cv8=`, the `x` `0100` is `AQ==`, the `xstring` `0000` is `AAA=` |
| `i`, `int8`, `b`, `s` | as without options | `-7` |
| `p` | without the trailing zeros of its decimals, one decimal staying | `1.50` is `1.5`, `0.00` is `0.0`, a `p` without decimals `100` |
| `f` | scientific notation: the 17 digits without trailing zeros, one decimal staying, and the exponent as short as it is; zero of either sign is `0` | `1.5E0`, `1.0E23`, `9.9999999999999995E-8`; `INF`, `-INF`, `NaN` |
| `decfloat16`, `decfloat34` | the form of the move into a `string` ([conversion.md](conversion.md), **ieee**), scale and sign of a zero kept | `1.50`, `-0`, `1E+2`; `Infinity`, `-Infinity`, `NaN`, `-NaN` |
| `utclong` | `YYYY-MM-DDThh:mm:ss` with the decimals of the second without trailing zeros, then `Z`; the initial value is empty | `2024-02-29T12:34:56.5Z` |

A calculated `p` takes the text it has without options and then loses the zeros as above (`p * 1` with a `p` of 7.00
is `7.0`, `p / 1` is `7`).

**The order at run time** differs from that [above](#layout-case-and-sign-width-align-pad-case-sign-zero) with
`XSD = YES`:
- the value of `ZERO` is not checked. `ZERO = NO` empties a zero as without `XSD`;
- the value of `CASE` is checked for every text that is not empty, that of a number too, and the case of its letters
  changes (`1.5e30`, `2024-02-29t12:34:56z`);
- the Base64 text of `x` and `xstring` keeps its case, and the value of `CASE` is not checked for them.

**Dictionary types.** Some data elements of the dictionary have a form of their own, given by their domain (a date
type for XML whose initial value is empty, a truth value written `true` or `false`, a time stamp in `p` written as a
date and time). They are not specified: no package type of milestone 1 has such a domain, and a build refuses `XSD`
on one as out of scope (`xsd_domain`, `src/scope/xsd_domain.ts`): an operand typed with a data element whose domain is
one of those of the keyword documentation's mapping of further XML schema data types, `XSDQNAME` excepted, which
`XSD = YES` writes as any other data object.

### `ALPHA`

Specified 2026-11-29. `ALPHA = IN` fills a number given as text with leading zeros, `ALPHA = OUT` removes them;
`ALPHA = RAW`, the default, is as without the option. A statically typed operand and a generic one give the same text.

**The kinds.** `c`, `n`, `string`, a text literal, and a generic operand that can be one of these (`clike`,
`csequence`, `data`, `simple`, `any`). Every other kind is a syntax error, `d` and `t` included.

**The values.** The keyword, or a dynamic value as for `ALIGN`: 0 is `RAW`, 1 `OUT`, 2 `IN`.

**Combinations.** `ALPHA` takes `WIDTH` and `CASE`; every other option is a syntax error.

**The length of the target.** Specified 2026-11-30, with 1,016 cells (subfield targets added 2026-12-07)
([`template_alpha_target.tsv`](../../runtime/go/abap/testdata/template_alpha_target.tsv)). Without `WIDTH`, or with 0,
the result takes the length of the target field where all of this holds, and else the length of the operand:
- the template is one embedded expression and nothing else: no literal part, no second expression, not an operand of
  `&&` or `&&=`, not a template inside another one;
- the expression is a data object, not an expression or a function: a field, a literal, a constant, a system field, a
  structure component, a field symbol, or a substring of one of these, of a `string` too, which is handled like a data
  object of its own length;
- the template is assigned to a field of type `c`, `d` or `t`: by `=`, to a substring (its length is that of the
  substring), a structure component, a field symbol or a dereferenced reference, as the value of `CONV` or of a
  component of `VALUE`, or to a parameter of such a type.

**An `n` target** (revised 2026-12-07) takes the length of the operand, as does a substring of an `n`, `d` or `t`
field, which is an `n` field unless it is the whole `d` or `t`. The move into the field then keeps the last digits:
`1234567` with `IN` is `34567` in an `n` field of length 5, and `1a2b3c4d5e` is `12345` there. Filling to the length of
the target would change nothing in an `n` field, which takes the digits aligned on the right; only the cut would.

Where the type of the target is known at run time only (a field symbol, a reference or a parameter of a generic type),
the type it has then decides. A `string` target and an inline declaration take the length of the operand. In a chain of
assignments `a = b = |…|` the template is assigned to `b`.

**`IN` and `OUT`** work on the characters of the whole field, the trailing blanks of a `c` included. *Blanks* are here
the white space characters of Unicode (U+0009 to U+000D, U+0020, U+0085, U+00A0, U+1680, U+2000 to U+200A, U+2028,
U+2029, U+202F, U+205F, U+3000) and U+001C to U+001F.

- A text that consists of the digits `0` to `9` once the blanks at both ends are gone loses its leading zeros, one
  digit staying. It is filled to the length of the result with zeros on the left (`IN`) or blanks on the right
  (`OUT`): ` 12 ` in a `c` of length 5 is `00012` and `12   `.
- Any other text, an empty or blank one included, is the same for both: it loses the blanks at its end only and is
  filled with blanks on the right to the length of the result.
- The length of the result is `WIDTH`; without it, or with 0, it is that of the target field (above), and else that of
  the operand, for a `string` its current length.
- With the length of the target field, a result that is longer is cut on the right, before it is assigned: `1234567`
  with `IN` is `12345` in a `c` field of length 5 (an `n` field takes the length of the operand, above).
- Otherwise the result is never less than the characters that remain, so a negative `WIDTH` or a small one cuts
  nothing (`00123` with `IN` and `WIDTH = 1` is `123`). The assignment to a field then follows the conversion rules,
  so that an `n` field takes the last digits.
- `ALPHA = RAW` and a value that names no format do not read the length of the target.
- A result longer than a string can hold raises `CX_SY_STRING_SIZE_TOO_LARGE`.
- `CASE` applies to the result; a value that names no case changes nothing and raises nothing.

**A number that names no format** is as `RAW`, for every operand, without an exception: the keyword documentation
lists `IN`, `OUT` and `RAW` as the fixed values.

### The options that read the session

Specified 2026-11-29, with the cells of
[`template_session.tsv`](../../runtime/go/abap/testdata/template_session.tsv): `CURRENCY`, `NUMBER`, `DATE`, `TIME`,
`TIMESTAMP` and `COUNTRY`. A statically typed operand and a generic one give the same text.

**The formats.** Three sources give a decimal notation, a date format and a time format, with the codes of the user
setup file ([user_setup.md](user_setup.md)):
- *user*: those of the session's user;
- *environment*: those of the country `SET COUNTRY` chose for the session, and without one those of the user;
- *a country*: those of its entry in the setup (`COUNTRY`).

**`SET COUNTRY`.** `SET COUNTRY cntry` sets the formats of the environment for the rest of the session; `cntry` is a
character-like data object (`c`, `n`, `d`, `t` or `string`), not an expression. Per the keyword documentation and as
far as we know:
- the key is the first three characters without trailing blanks, compared as written (`'US X'` names `US`, `'us'` and
  `'USXY'` name no country); an entry of the setup gives its formats, with `sy-subrc` 0;
- an empty value or one whose first character is a blank sets back the formats of the user, with `sy-subrc` 0;
- a key that is not in the setup gives fixed formats, with `sy-subrc` 4: a decimal point with a comma between the
  thousands (`X`), mm/dd/yyyy (`2`) and the 24-hour format (`0`).

`USER` and `COUNTRY` are not changed by it. The cells of `ENVIRONMENT` in
[`template_session.tsv`](../../runtime/go/abap/testdata/template_session.tsv) name the country of the session (`ZZ9`
is not in the setup); `TestSetCountry` in `runtime/go/abap/template_test.go` holds the cases of the key.

The Japanese, Islamic and Iranian date formats (`7` to `9`, `A` to `C`) are not supported yet.

**The time formats.** `0` is the 24-hour format. In a 12-hour format a time is followed by a blank and a suffix:

| Format | Hours | Suffix | `00:30:00` | `13:00:00` |
|---|---|---|---|---|
| `1` | 12, then 1 to 11 | `AM`, `PM` | `12:30:00 AM` | `01:00:00 PM` |
| `2` | as `1` | `am`, `pm` | `12:30:00 am` | `01:00:00 pm` |
| `3` | 0 to 11 | `AM`, `PM` | `00:30:00 AM` | `01:00:00 PM` |
| `4` | as `3` | `am`, `pm` | `00:30:00 am` | `01:00:00 pm` |

An hour of two digits up to 23 is turned into the 12-hour form, from 12 on with the suffix after noon. The hour
`24` stays and is after noon. Every other hour (`25` to `99`, or characters that are not two digits) stays and is
before noon.

**The kinds** (anything else is a syntax error):

| Option | Takes |
|---|---|
| `CURRENCY`, `NUMBER` | the numeric kinds, a number literal, an arithmetic expression, a numeric function; a generic operand of type `numeric`, `p` or `decfloat` |
| `DATE` | `d` |
| `TIME` | `t` |
| `TIMESTAMP` | `utclong`, and a `p` of the types of the time stamps: length 8 without decimals (`TIMESTAMP`) and length 11 with 7 decimals (`TIMESTAMPL`); a generic operand of type `numeric` or `p` |
| `COUNTRY` | the numeric kinds, `d`, `t` and `utclong` |

**The values.**
- `CURRENCY = cur`: a data object of type `c` or `string`, a literal of these, or a generic character-like operand;
  other kinds (`n`, `d` and `t` included), parentheses and expressions are syntax errors. The key is the first five
  UTF-16 code units of the value without trailing blanks, compared as written (`'jpy'` and `' JPY'` are not `JPY`).
- `COUNTRY = cty`: a data object of type `c` with three characters (a literal such as `'US '`) or a generic operand
  that can be one; the key is the value without trailing blanks. An initial value stands for the user's formats. A key
  that is not in the setup raises `CX_SY_STRG_FORMAT`.
- `NUMBER`, `DATE`, `TIME`, `TIMESTAMP`: a keyword, or a dynamic value as for `ALIGN`:

  | Option | Numbers |
  |---|---|
  | `NUMBER` | 0 `RAW` (-1 too), 1 `USER`, 2 `ENVIRONMENT` |
  | `DATE` | 0 `RAW`, 1 `USER`, 2 `ISO`, 3 `ENVIRONMENT` |
  | `TIME` | 0 `RAW`, 1 `ISO`, 2 `USER`, 3 `ENVIRONMENT` |
  | `TIMESTAMP` | -1 as without the option, 0 raw (no keyword), 1 `SPACE`, 2 `USER`, 3 `ISO`, 4 `ENVIRONMENT` |

  Any other number raises `CX_SY_STRG_FORMAT`.

**Combinations** (syntax errors otherwise):
- `NUMBER`, `DATE`, `TIME`, `TIMESTAMP` and `COUNTRY` exclude each other. None of the options takes `XSD` or `ALPHA`.
- All take `WIDTH`, `ALIGN`, `PAD` and `CASE`.
- `CURRENCY` takes `SIGN`, `ZERO`, `NUMBER`, `COUNTRY` and a dynamic `STYLE`; not a `STYLE` keyword, `DECIMALS`,
  `EXPONENT`, `DATE`, `TIME`, `TIMESTAMP` or `TIMEZONE`.
- `NUMBER` and `COUNTRY` on a number take `SIGN`, `ZERO`, `DECIMALS`, `STYLE`, `CURRENCY` and, where the kind takes it,
  `EXPONENT`.
- `TIMESTAMP` takes `DECIMALS` and `TIMEZONE`.
- `COUNTRY` on a `utclong` takes `DECIMALS` and `TIMEZONE`; on a time stamp in a `p` it takes the options of a number
  too.

**The order at run time**, within [that above](#layout-case-and-sign-width-align-pad-case-sign-zero): the values are
converted first. Then a `COUNTRY` that is not in the setup raises, before any other value is checked and also for a
zero with `ZERO = NO`. The values of `NUMBER`, `DATE`, `TIME` and `TIMESTAMP` are checked when the text is made, so
not for a number that is zero with `ZERO = NO`; that of `TIMESTAMP` before `DECIMALS` on a `utclong`.

#### `NUMBER`, and `COUNTRY` on a number

`RAW`, the default, is the text without the option. With `USER`, `ENVIRONMENT` or a country the decimal point becomes
the decimal separator of the formats, and thousands separators go between groups of three integer digits in
mathematical notation:
- `i`, `int8`, `b`, `s`, `p` and decimal floating point numbers, with `DECIMALS` and the styles `SIMPLE`,
  `SIGN_AS_POSTFIX` and `SCALE_PRESERVING` too;
- an `f` with one of these styles only: without `STYLE` it takes the decimal separator but no thousands separators;
- no text with an exponent (`EXPONENT`, the scientific styles).

The separators fill the longest text, 8,200 characters with the sign, from the right, and where they do not all fit,
those at the left are left out. A `p` or whole number always takes all of them (a `p` of 31 digits with
`DECIMALS = 8` is `1.234.567.890.123.456.789.012.345.678.901,00000000`).

A calculated expression and a numeric function follow the kind of their result.

#### `CURRENCY`

The currency gives a number of decimals `n`: that of its entry in the setup, 2 without one. Per the kind:

| Operand | Text | `-1234567` with `n` = 3 |
|---|---|---|
| `i`, `int8`, `b`, `s`, calculated or not; a `p` data object or literal | the digits with a decimal point in front of the last `n`, at least one digit before it; a `p` loses its own decimals, nothing is rounded (`-1.50` with 2 decimals of its type is `-0.150`) | `-1234.567` |
| a calculated `p` | as `DECIMALS = n` | `-1234567.000` |
| `f` | as `DECIMALS = n`: rounded to `n` decimals, 16 at most (`0.5` with 17 is `0.5000000000000000`) | `-1234567.000` |
| `decfloat16`, `decfloat34` | as `STYLE = SIGN_AS_POSTFIX` with `DECIMALS = n`; a `SIGN` other than 0 replaces the postfix by its own form | `1234567.000-` |

- The text of a `p` is complete, however many digits it has, as with [`DECIMALS`](#without-style-p).
- A calculated `p` with `n` above 14 ends the program with `RUNT_INTERNAL_ERROR`, as `DECIMALS` above 14 does: per
  the keyword documentation `CURRENCY` works as `DECIMALS` there.
- `NUMBER` and `COUNTRY` add their separators to this text.
- With `STYLE`, `-1` is as without it, and `7`, a number without a keyword that is valid with `CURRENCY` only, writes
  the number itself (the point not moved) with the sign as postfix, filled with zeros to `n` decimals and never
  rounded:
  `1234567.000-`. Any other value raises `CX_SY_STRG_FORMAT`.

#### `DATE`

The characters of the field are placed as they are, valid date or not: `y` the first four, `m` the next two, `d` the
last two. `RAW`, the default, is the text without the option.

| Format | Text | blank field |
|---|---|---|
| `ISO` | `yyyy-mm-dd`, trailing blanks kept | `    -  -  ` |
| date format `1` | `dd.mm.yyyy` | `  .  .` |
| `2` | `mm/dd/yyyy` | `  /  /` |
| `3` | `mm-dd-yyyy` | `  -  -` |
| `4` | `yyyy.mm.dd` | `    .  .` |
| `5` | `yyyy/mm/dd` | `    /  /` |
| `6` | `yyyy-mm-dd` | `    -  -` |

`USER`, `ENVIRONMENT` and `COUNTRY` use the date format of the formats, and lose trailing blanks.

#### `TIME`

`RAW`, the default, is the text without the option. `ISO` is `hh:mm:ss` from the characters of the field as they are
(`12    ` is `12:  :  `), whatever the time format. `USER`, `ENVIRONMENT` and `COUNTRY` use the time format of the
formats: in the 24-hour format the same without trailing blanks (`12:  :`), in a 12-hour format with the hour and the
suffix of [the time formats](#the-options-that-read-the-session), the blanks staying (`12:  :   PM`).

#### `TIMESTAMP`, and `COUNTRY` on a time stamp

`COUNTRY` formats as `TIMESTAMP = ENVIRONMENT` does, with the formats of the country, a `utclong` and a `p` of one of
the two time stamp types, also a literal of such a type. A calculated expression is a number.

The 14 digits `yyyymmddhhmmss` and the decimals of the second are those of the `utclong` (7 decimals), or of the
absolute value of the `p`, further digits in front dropped (none or 7 decimals).

| Value | Form | `p` `20240229123456` with date format `2` |
|---|---|---|
| `SPACE` | `yyyy-mm-dd hh:mm:ss` and `.` with the decimals | `2024-02-29 12:34:56` |
| `ISO` | the same with `T` and `,` | `2024-02-29T12:34:56` |
| `USER`, `ENVIRONMENT` | the date in the date format, a blank, `hh:mm:ss`, the decimal separator and the decimals; in a 12-hour format the hour in its form and the suffix after the decimals | `02/29/2024 12:34:56` |
| 0 | the digits, `.` and the decimals | `20240229123456` |

- `DECIMALS` from 0 to 7 gives that many decimals, cut off or filled with zeros, without a point for 0; -2147483648 is
  as without the option. For a `utclong` any other value raises `CX_SY_CONVERSION_NO_DATE_TIME`.
- The initial `utclong` is as many blanks as the text would have.
- A time stamp in a `p` is **marked** with a `*` in front and its last character cut off, once, in two cases: any
  `DECIMALS` outside 0 to 7 (the decimals are those of the type then), and, with `USER`, `ENVIRONMENT` or `COUNTRY`
  only, digits that are no date of ABAP's calendar (Julian up to 1582-10-04, the ten days of the reform valid) with a
  time from `00:00:00` to `23:59:59` (`*00.00.0000 00:00:0` for 0).
- With `COUNTRY` on a time stamp in a `p`, a zero with `ZERO = NO` is empty; the values of `ZERO`, `SIGN` and `STYLE`
  are not checked and have no effect. `CURRENCY` with it ends the program with the runtime error
  `RUNT_ILLEGAL_SWITCH`, which cannot be caught.

`TIMESTAMP` on a generic operand that is no time stamp is not specified.

### `TIMEZONE`

Specified 2026-11-30, with the cells of
[`template_timezone.tsv`](../../runtime/go/abap/testdata/template_timezone.tsv). `TIMEZONE = tz` takes the value as a
UTC time stamp, converts it into the local date and time of the zone `tz` and formats that as a time stamp. A
statically typed operand and a generic one give the same text.

**The kinds.** `utclong`, and a `p` of the two time stamp types ([above](#the-options-that-read-the-session)); a
generic operand of type `numeric` or `p`. Anything else is a syntax error.

**The values.** `tz` is a data object of type `c`, `n`, `d`, `t` or `string`, a literal of these, or a substring;
numbers, parentheses, expressions and functions are syntax errors.

**The key.** A `c`, `n`, `d` or `t` loses its trailing blanks, a `string` is taken as it is. An initial value (blanks
in a fixed-length field, an empty string) shifts nothing and reads no rules. A value longer than six UTF-16 code
units, the trailing blanks of a `string` included, names no zone. Otherwise the key is the value without trailing
blanks, compared as written, in `timeZones` of the setup ([user_setup.md](user_setup.md)). A `string` of blanks is not
initial and names no zone.

**Combinations.** `TIMEZONE` takes `TIMESTAMP`, `COUNTRY`, `DECIMALS`, `WIDTH`, `ALIGN`, `PAD` and `CASE`; every
other option is a syntax error. Without `TIMESTAMP` and `COUNTRY` a `utclong` has its form without options and a time
stamp in a `p` the form of `TIMESTAMP = SPACE`, also with `TIMESTAMP = (-1)`.

**The offset.** The rules are those of the keyword documentation. Daylight saving time is a period that belongs to the
year in which it starts:
- the period of a year is the fixed one of that year, and without one that of the variable rule with the greatest
  `yearFrom` up to that year; a year before the first rule has none;
- a variable rule gives the start and the end in the year by the day and time of `from` and `to`. Where the end lies
  before the start, it is that of the following year, by the same rule; where both are the same, the period is empty;
- `from` is a local standard time and `to` a local daylight saving time: with the offset `o` and the difference `d`,
  daylight saving time holds from the UTC time `from - o` up to, and without, `to - o - d`.

The local time is UTC plus `utcOffset`, plus `difference` during any such period. Dates and weekdays are those of
ABAP's calendar (Julian before 1582-10-15).

**A `utclong`.**
- The initial value stays initial; its blanks have the length of the form.
- The minimum value `0001-01-01T00:00:00.0000000` is not shifted.
- A value from `9999-12-31T23:59:59` on is not shifted and formats as `9999-12-31T23:59:59.9999999`.
- A zone that is not in the setup, the initial value and these two ranges included, and a local time before the year 1
  or after 9999 raise `CX_SY_CONVERSION_NO_DATE_TIME`.

**A time stamp in a `p`.**
- Digits that are no time stamp (a negative number, a date that is not one of ABAP's calendar, an hour above 23, a
  minute or second above 59) are formatted as without `TIMEZONE`, and no rules are read. The ten days the reform
  skipped are valid dates and are shifted as the days they fall on.
- `00010101000000` is not shifted.
- With a zone that is not in the setup, and where the local time is outside the calendar, UTC is used: the text is
  that of the unshifted value, with every form.
- The decimals of the second are not changed.

**An incomplete rule set** (a difference other than 0 without any rule) ends the program with the runtime error
`CONVERT_TSTMP_INCONSISTENT_TAB`, which cannot be caught.

**The order at run time**, within [that above](#the-options-that-read-the-session): the values are converted, the
country and the value of `TIMESTAMP` are checked, then `DECIMALS` of a `utclong`, then the zone is read. `ALIGN` and
`CASE` are checked afterwards.

## Chaining with `&&`

Specified 2026-11-29. `a && b` joins two operands into a text of type `string`, whatever their types; an inline
declaration from it is a `string`. Each operand gives the text that `|{ x }|` gives
([above](#embedded-expressions-without-format-options)): a `c`, `n`, `d` or `t` loses its trailing blanks, a `string`
keeps them, `x` gives hexadecimal digits, and a number is formatted (`-7`, a `p` of 1.5 with two decimals `1.50`),
which differs from the move of a number into a `string`. So `'a ' && ' ' && 'c'` is `ac`. A longer chain is the join
of all its operands.

**Operands.** A data object of any elementary kind, a literal, a template, a built-in function with a character-like
result, `CONV` to a type that is not generic, a system field and a constant. Syntax errors: an arithmetic expression,
a numeric function (`strlen( )`, `abs( )`), a chain or a data object in parentheses, `CONV c( )`, and `&&` without a
blank on either side. A chain is an operand of a comparison, the operand of `CASE`, an argument of a function and an
embedded expression, but not an operand after `WHEN`, and it takes no part in an arithmetic calculation.

`a &&= b` is `a = a && b`: the string is moved into `a`, of whatever type (an `i` of -7 followed by `` `1` `` becomes
-71). `b` is an operand as above, or a chain.

A result longer than a string can hold raises `CX_SY_STRING_SIZE_TOO_LARGE`.

## Order of evaluation

Specified 2026-12-06. The parts of a template and the operands of a chain are evaluated one after the other, from left
to right, each when its turn comes. Per the keyword documentation, embedded functional methods are not executed before
the whole expression is evaluated, so a method that changes a data object changes the text of the parts after it only.
A subfield is taken, and its bounds are checked, when its part is evaluated. The value of a format option is read after
the embedded expression it formats, and the values one after the other, as they are written.

With `m( CHANGING c )`, which sets `c` to `` `new` `` and returns `` `M` ``, and `n( CHANGING c )`, which sets `c` to 9
and returns 5, and `s` `` `old` `` and `k` 1 before each line:

| Expression | Text |
|---|---|
| `\|{ s }{ m( CHANGING c = s ) }{ s }\|` | `oldMnew` |
| `s && m( CHANGING c = s ) && s` | `oldMnew` |
| `\|{ k }{ n( CHANGING c = k ) }{ k }\|` | `159` |
| `\|{ k WIDTH = 3 }{ n( CHANGING c = k ) WIDTH = k }{ k }\|` | `1  5        9` |
| `\|{ s+1(2) }{ m( CHANGING c = s ) }{ s+1(2) }\|`, `s` `` `abcdef` `` | `bcMew` |

`a &&= b` is `a = a && b` here as well: `a` is read before `b` is evaluated, so `s &&= m( CHANGING c = s )` makes `s`
`` `oldM` ``.

## The static input

The entries of the user setup file for the decimals of a currency, the formats of a country and the rules of a time
zone are given in [user_setup.md](user_setup.md) (2026-11-29, time zones 2026-11-30). A currency that is not in the
setup has two decimals, a country that is not in it raises `CX_SY_STRG_FORMAT`, and a time zone that is not in it is
treated as under [`TIMEZONE`](#timezone). The cells run with
[`template_setup.json`](../../runtime/go/abap/testdata/template_setup.json), whose keys are invented, `UTC` apart.

## Test cases

[`runtime/go/abap/testdata/template.tsv`](../../runtime/go/abap/testdata/template.tsv) holds the cells without
format options, in the notation of `special_template.tsv`: kind, value, format options (`-`), expected text. They
cover every kind with its boundaries, and for `f` and decimal floating point numbers powers of ten, exact ties,
subnormal values and random values. Characters the table has no notation for (tab, line feed) have no cells.

[`runtime/go/abap/testdata/template_options.tsv`](../../runtime/go/abap/testdata/template_options.tsv) holds the
cells of the options, in the same notation, with `EXC:<class>` for an exception, `SYNTAX` for a syntax error with
the static type and `DUMP:<runtime error>`: 3,554 texts, 183 exceptions and 82 syntax errors. They cover `WIDTH` from -1 to 40 on every kind,
`ALIGN` with widths around the length of the text, `PAD` with empty, blank and longer texts, `CASE` on every kind and
on letters beyond ASCII, `SIGN` and `ZERO` on every numeric kind with zeros of both signs and with the layout options,
the dynamic values from -1 to 7 and 99, values of other types, the order of the checks, and 685 random combinations
of the six options. Without cells: a `PAD` whose first code unit is one half of a character outside the Basic
Multilingual Plane (the table has no notation for a lone surrogate), and results of 100,000 characters and more.

[`runtime/go/abap/testdata/template_numbers.tsv`](../../runtime/go/abap/testdata/template_numbers.tsv) holds the cells
of `DECIMALS`, `STYLE` and `EXPONENT`: 18,680 texts, 854 exceptions, 827 syntax errors and 287 runtime errors. In an
expected text, `*{n}` and `0{n}` stand for `n` asterisks and zeros. They cover every numeric kind with its boundaries
in every style, `DECIMALS` and `EXPONENT` from the smallest to the largest values of `i`, the rounding of `p` and `f`
(random values among them), long results, dynamic values, the order of the checks, the combinations with the six
options above, and the syntax errors. The cells of calculated expressions, functions and literals stand at the end of
`calculation_contexts.tsv`. Without cells: results longer than 7,000 characters whose point is more than 80
characters from both ends.

[`runtime/go/abap/testdata/template_xsd_alpha.tsv`](../../runtime/go/abap/testdata/template_xsd_alpha.tsv) holds the
cells of `XSD` and `ALPHA`: 4,559 texts, 357 exceptions and 1,063 syntax errors. They cover every
kind with `XSD`, its boundaries and invalid contents, `ALPHA` with texts of digits, other texts and blank characters,
every `WIDTH` around the length of the text, negative and huge ones, the dynamic values, the combinations with the
options above and the order of the checks. The cells of calculated expressions, functions and literals stand at the
end of `calculation_contexts.tsv`. Without cells: operands with control characters or line separators, which the
notation does not hold, and results longer than 300 characters.

[`runtime/go/abap/testdata/template_alpha_target.tsv`](../../runtime/go/abap/testdata/template_alpha_target.tsv) holds
the cells of `ALPHA` assigned to a field: operand type and value, target type, the template over the operand `a` and the
content of the target. They cover targets of every fixed kind and `string`, shorter and longer than the digits, `WIDTH`,
`CASE` and dynamic values, templates with literal parts and two expressions, and substrings. A subfield as the target
is written as in ABAP after the type of its field (`c10+2(5)`, `n10+7`, `d+4(4)`): the field starts initial and the
content is that of the whole field. The runtime takes the length from the compiler (`OptionTargetLength`), so the Go
tests run the cells of a template of one data object `a`, and the others run end to end only. Without cells: targets
other than a variable of a built-in type or a subfield of one, among them parameters, which `test/templates.test.ts`
covers for a parameter of type `string`, and subfields with a variable offset or length, covered there too.

[`runtime/go/abap/testdata/template_chain.tsv`](../../runtime/go/abap/testdata/template_chain.tsv) holds the cells of
`&&`: type and value of two operands, and the text. They cover every kind on both sides.

[`runtime/go/abap/testdata/template_literals.tsv`](../../runtime/go/abap/testdata/template_literals.tsv) holds the
cells of the literal parts: every printable ASCII character after a backslash, the unescaped delimiters and templates
without data objects. Without cells: templates over several lines.

[`runtime/go/abap/testdata/template_session.tsv`](../../runtime/go/abap/testdata/template_session.tsv) holds the
cells of the options that read the session: 12,686 texts, 1,819 exceptions, 452 syntax errors and 41 runtime errors.
Each names its session, a user of `template_setup.json` and, for `ENVIRONMENT`, the country of `SET COUNTRY`. They cover
every kind the options take, currencies with 0 to 255 decimals and keys that do not match, every format of the setup,
invalid dates, times and time stamps, dynamic values, the combinations with the options above, the order of the checks
and calculated expressions. Numbers of more than 300 characters have no cells; the Go tests of the runtime hold
some.

[`runtime/go/abap/testdata/template_timezone.tsv`](../../runtime/go/abap/testdata/template_timezone.tsv) holds the
cells of `TIMEZONE`, in the same notation. They cover the instants around the changes of offset of rules of every kind
(fixed and variable periods, periods over the turn of a year, successive rules, differences of half an hour to twelve
hours, offsets up to a day), random time stamps of every zone, both ends of the calendar and the reform gap, time
stamps that are none, the forms of the key, the combinations and the order of the checks, incomplete rule sets and the
syntax errors. Without cells: a zone without an offset rule or a daylight saving rule at all, which the setup cannot
express.
