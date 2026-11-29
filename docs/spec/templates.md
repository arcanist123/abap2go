# String templates

The string template part of the output formatting table of the rule-table specification
([compiler_roadmap.md](../compiler_roadmap.md), milestone 1, step 4): the text a string template `|…|` gives for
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
- the chaining operator `&&`, 545 cells
  ([`template_chain.tsv`](../../runtime/go/abap/testdata/template_chain.tsv))
- options on calculated expressions, 378 cells in
  [`calculation_contexts.tsv`](../../runtime/go/abap/testdata/calculation_contexts.tsv)

The rest of the inventory below lists what is to be specified. The special values in templates are specified in
[special_values.md](special_values.md), "String templates", with 315 cells (`special_template.tsv`), and the embedded
arithmetic expressions in [calculation.md](calculation.md) (calculation type, 77 cells of
`calculation_contexts.tsv`). The runtime has what is specified here (`runtime/go/abap/template.go`,
`template_number.go`, `template_text.go`); the compiler does not compile string templates yet.

`WRITE` takes strings only ([compiler_roadmap.md](../compiler_roadmap.md), "Purpose"), so string templates are
where a program formats a value. [write.md](write.md) stays as the reference for the options that follow the user
settings, as far as the templates reuse its rules.

## Scope

- Embedded expressions whose result is elementary: data objects of the 16 kinds, arithmetic expressions, built-in
  functions of the milestone, `CONV` and `EXACT`. Not part of milestone 1: structures, internal tables, references,
  method calls and the other constructor expressions.
- Every format option. The options that read customizing are specified in full (decided 2026-11-28): what they read
  (the decimals of a currency, the formats of a country, the rules of a time zone) is a static input of the session,
  taken from the user setup file as the user settings are. The cells name the setup they run with.
- Format options with a dynamic value, `ALIGN = (dobj)`, are part of the milestone: per the keyword documentation
  the option takes the value of the data object, and the constants of `CL_ABAP_FORMAT` only name the values
  (`A_LEFT` is the `i` value 1), so `ALIGN = (n)` with an `n TYPE i` needs no class. To be specified per option: the
  value of each format (the numbering differs between options: `D_ISO` is 2, `T_ISO` is 1), the type the data
  object is converted to (`i`, `OUTPUTSTYLE` for `STYLE`), and what a value that names no format does. That value is
  known only at run time, so it has cells of its own. The same holds for `escape( … format = … )`
  ([compiler_roadmap.md](../compiler_roadmap.md), `spec/functions.md`).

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
   [`case_upper.tsv`](../../runtime/go/abap/testdata/case_upper.tsv) ([comparison.md](comparison.md)); the lower case
   comes with `spec/functions.md`. `ǅ` is `Ǆ` in upper case, `İ` is `i` in lower case, and `ß`, `ﬃ` and characters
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

A text longer than a string can hold raises `CX_SY_STRING_SIZE_TOO_LARGE` (`WIDTH = 2147483647`). Two widths are not
expected to give a result at all: as far as we know, the kernel ends the session or does not return, without a
runtime error a program could see, for a negative `WIDTH` together with `CENTER` (also through `ALIGN = (3)`), and for
a `WIDTH` more than 2³¹ below the length of the text (`-2147483647` with `ab`, while `-2147483646` has no effect).
An abap2go program ends then with the runtime error `RUNT_INTERNAL_ERROR` (decided 2026-11-28), as for `MOD` of two
decimal infinities ([special_values.md](special_values.md)): it cannot be caught, and no `CLEANUP` block runs. Their
cells expect `DUMP:RUNT_INTERNAL_ERROR`; this result is abap2go's, not ABAP's.

**Calculated expressions** give the text of their result as without format options, then the options apply:
`p * 1` with a `p` of -1.50 and `SIGN = RIGHT` is `1.500-`, `i * 0` with `ZERO = NO` is empty.

**With the other options**, as far as written down yet (the rows below complete it): `SIGN` cannot be combined with
`STYLE`, `XSD` and `DATE`, `ZERO` not with `TIMESTAMP`, `TIMEZONE` and `DATE` (syntax errors); `SIGN` and `ZERO` with
`CURRENCY`, `NUMBER` and `DECIMALS`, and `ZERO` with `XSD`, are valid. [`ALPHA`](#alpha) takes `WIDTH` and `CASE`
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
dynamic `STYLE` the run time decides: a number that names no style, `DECIMALS` with 2 or 5, and `EXPONENT` with
anything but -1 and 3 raise `CX_SY_STRG_FORMAT`.

**Signs.** The text of a number has `-` in front of a negative value, which `SIGN` then moves or replaces. A value
that a rounding or cutting turns into zero keeps its `-` (`-0.4` with `DECIMALS = 0` is `-0`), except for some `p`
values (below). A zero has no sign, except where a style keeps it.

#### Without `STYLE`: `i`, `int8`, `b`, `s`

`DECIMALS = n` with `n` of 0 or more appends a decimal point and `n` zeros, 14 at most. A negative `n` cuts off the
last `-n` digits without rounding (`12345` with -1 is `1234`, `-7` with -1 is `-0`).

#### Without `STYLE`: `p`

`DECIMALS = n` rounds half away from zero to `n` decimals, 14 at most. A negative `n` divides the value by 10 to the
power `-n` and rounds that to an integer (`12345.67` with -1 is `1235`).

- A negative value that becomes zero keeps its `-` if at most half of the decimals of its type, rounded up, are cut
  off, or if the first digit cut off, or one before it, is not zero. With `DECIMALS = 0`, a `p` with 2 decimals gives
  `0` for `-0.01` and `-0` for `-0.25`.
- The text is made in a field of 45 characters, the last of which holds the sign of a positive number. A negative
  value whose digits and point are more than 44 characters is `*` and the last 43 of them. A positive value of 45
  characters loses its last one, and a longer one is `*` and the 43 characters before the last.
- If the decimals of the type minus `n` are more than 2147483647, ABAP is expected to end with the runtime error
  `CONVT_CALL_ERROR` (`-2147483646` with 2 decimals).

The decimals of a calculated `p` are those it has in a `string` (above, "Calculated expressions").

#### Without `STYLE`: `f`

`DECIMALS = n` rounds the 17 digits of the value half away from zero to `n` decimals; a negative `n` is 0. There are
never more decimals than leave 17 digits in all, a `0` before the point counted: `1.005` with 20 is
`1.0049999999999999`, `1E16` has none.

`EXPONENT = e`:
- from -307 to 308: the value divided by 10 to the power `e`, written as without `EXPONENT` (with `DECIMALS` as just
  described), followed by `E`, the sign and at least two digits of `e`; for `e` = 0 nothing follows. The text without
  its `-` is at most 327 characters: decimals are rounded off to fit, and where the digits before the point do not
  fit, the scientific notation is used;
- any other value, `exp_preserve` among them: scientific notation, one digit before the point, the further digits
  without trailing zeros or `DECIMALS` of them (0 to 16). A rounding that reaches 10 raises the exponent
  (`9.5` with `DECIMALS = 0` is `1E+01`).

#### Without `STYLE`: `decfloat16`, `decfloat34`

`DECIMALS = n`: 2147483647 is as without the option, as is -2147483648 (for every number, with and without
`STYLE`). Otherwise `n` from -6144 to 6144, a negative one counting as 0; anything else raises `CX_SY_STRG_FORMAT`.
The value is rounded half away from zero to `n` decimals, in mathematical notation.

`EXPONENT = e`:
- `exp_preserve`: scientific notation of the value without the trailing zeros of its coefficient, except those its
  format needs to hold the exponent (the `decfloat34` `1E+6112` is `1.0E+6112`). With `DECIMALS = n` it has `n`
  digits after the point; a rounding that carries keeps the extra digit (`9.5` with 0 is `1.0E+01`);
- from -9999 to 9999: the value divided by 10 to the power `e` in mathematical notation, with `DECIMALS` or without
  trailing zeros, followed by the exponent, also for 0 (`E+00`);
- -2147483648 gives no number: a value below 0.1 in magnitude other than zero raises `CX_SY_CONVERSION_OVERFLOW`, any
  other is `0`, its sign in front, followed by a point and `n` zeros (without `DECIMALS` as many zeros as fill 8,200
  characters, none for a zero) and `E-0.`;
- any other value raises `CX_SY_CONVERSION_OVERFLOW`.

A text with options is at most 8,200 characters: decimals are rounded off to fit, and where the rest does not fit,
`CX_SY_CONVERSION_OVERFLOW` is raised.

#### With `STYLE`

Every numeric kind is formatted as a decimal number: an `f` by its 17 digits without trailing zeros (`-0` keeps its
sign), a `p` and a decimal floating point number with its scale. `DECIMALS` follows the rule of decimal floating point
numbers for every kind (range, negative values, no limit of 14), and so does the limit of 8,200 characters.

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
date and time). They are not specified: no package type of milestone 1 has such a domain, and a build is to refuse
`XSD` on one.

### `ALPHA`

Specified 2026-11-29. `ALPHA = IN` fills a number given as text with leading zeros, `ALPHA = OUT` removes them;
`ALPHA = RAW`, the default, is as without the option. A statically typed operand and a generic one give the same text.

**The kinds.** `c`, `n`, `string`, a text literal, and a generic operand that can be one of these (`clike`,
`csequence`, `data`, `simple`, `any`). Every other kind is a syntax error, `d` and `t` included.

**The values.** The keyword, or a dynamic value as for `ALIGN`: 0 is `RAW`, 1 `OUT`, 2 `IN`.

**Combinations.** `ALPHA` takes `WIDTH` and `CASE`; every other option is a syntax error.

**`IN` and `OUT`** work on the characters of the whole field, the trailing blanks of a `c` included. *Blanks* are here
the white space characters of Unicode (U+0009 to U+000D, U+0020, U+0085, U+00A0, U+1680, U+2000 to U+200A, U+2028,
U+2029, U+202F, U+205F, U+3000) and U+001C to U+001F.

- A text that consists of the digits `0` to `9` once the blanks at both ends are gone loses its leading zeros, one
  digit staying. It is filled to the length of the result with zeros on the left (`IN`) or blanks on the right
  (`OUT`): ` 12 ` in a `c` of length 5 is `00012` and `12   `.
- Any other text, an empty or blank one included, is the same for both: it loses the blanks at its end only and is
  filled with blanks on the right to the length of the result.
- The length of the result is `WIDTH`; without it, or with 0, it is the length of the operand, for a `string` its
  current length. It is never less than the characters that remain, so a negative `WIDTH` or a small one cuts
  nothing (`00123` with `IN` and `WIDTH = 1` is `123`).
- A result longer than a string can hold raises `CX_SY_STRING_SIZE_TOO_LARGE`. A `WIDTH` more than 2³¹ below the
  number of characters that remain ends the program with `RUNT_INTERNAL_ERROR`, as without `ALPHA`.
- `CASE` applies to the result; a value that names no case changes nothing and raises nothing.

**A number that names no format** is as `RAW`, without an exception, with one exception to that. For a `c` or `n`
without `WIDTH` (or with 0) whose text is shorter than the field, ABAP is expected to give a text of the length of
the field whose rest holds whatever the memory held. abap2go ends the program then with `RUNT_INTERNAL_ERROR`, which
is abap2go's result, not ABAP's.

### The other options

| Option | Values | To settle |
|---|---|---|
| `CURRENCY` | a currency key | the decimals it reads, a key that is not in the setup |
| `NUMBER` | `RAW`, `USER`, `ENVIRONMENT` | the separators of the user settings and of the country |
| `DATE` | `RAW`, `ISO`, `USER`, `ENVIRONMENT` | an invalid date; the date formats of the user settings |
| `TIME` | `RAW`, `ISO`, `USER`, `ENVIRONMENT` | an invalid time; the 12-hour formats |
| `TIMESTAMP` | `SPACE`, `ISO`, `USER`, `ENVIRONMENT` | `p` time stamps and `utclong` |
| `TIMEZONE` | a time zone | the rules it reads; a zone that is not in the setup |
| `COUNTRY` | a country key | the formats it reads; with `NUMBER`, `DATE`, `TIME` |

Which options exclude each other (a syntax error) is part of each row, and so is the dynamic form of each option
that has one: its values and a value that names no format.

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

## The static input

The entries of the user setup file for the decimals of a currency, the formats of a country and the rules of a time
zone are given in [user_setup.md](user_setup.md) (2026-11-29). A currency that is not in the setup has two decimals.
To be specified with the options that read them: the shape of a time zone entry, the setup the cells run with, and
what `COUNTRY` and `TIMEZONE` do when their key is not in the setup.

## Test cases

[`runtime/go/abap/testdata/template.tsv`](../../runtime/go/abap/testdata/template.tsv) holds the cells without
format options, in the notation of `special_template.tsv`: kind, value, format options (`-`), expected text. They
cover every kind with its boundaries, and for `f` and decimal floating point numbers powers of ten, exact ties,
subnormal values and random values. Characters the table has no notation for (tab, line feed) have no cells.

[`runtime/go/abap/testdata/template_options.tsv`](../../runtime/go/abap/testdata/template_options.tsv) holds the
cells of the options, in the same notation, with `EXC:<class>` for an exception, `SYNTAX` for a syntax error with
the static type and `DUMP:<runtime error>`: 3,547 texts, 183 exceptions, 82 syntax errors, 7 runtime errors. They cover `WIDTH` from -1 to 40 on every kind,
`ALIGN` with widths around the length of the text, `PAD` with empty, blank and longer texts, `CASE` on every kind and
on letters beyond ASCII, `SIGN` and `ZERO` on every numeric kind with zeros of both signs and with the layout options,
the dynamic values from -1 to 7 and 99, values of other types, the order of the checks, and 685 random combinations
of the six options. Without cells: a `PAD` whose first code unit is one half of a character outside the Basic
Multilingual Plane (the table has no notation for a lone surrogate), and results of 100,000 characters and more.

[`runtime/go/abap/testdata/template_numbers.tsv`](../../runtime/go/abap/testdata/template_numbers.tsv) holds the cells
of `DECIMALS`, `STYLE` and `EXPONENT`: 18,738 texts, 1,080 exceptions, 827 syntax errors and 3 runtime errors. In an
expected text, `*{n}` and `0{n}` stand for `n` asterisks and zeros. They cover every numeric kind with its boundaries
in every style, `DECIMALS` and `EXPONENT` from the smallest to the largest values of `i`, the rounding of `p` and `f`
(random values among them), long results, dynamic values, the order of the checks, the combinations with the six
options above, and the syntax errors. The cells of calculated expressions, functions and literals stand at the end of
`calculation_contexts.tsv`. Without cells: results longer than 7,000 characters whose point is more than 80
characters from both ends.

[`runtime/go/abap/testdata/template_xsd_alpha.tsv`](../../runtime/go/abap/testdata/template_xsd_alpha.tsv) holds the
cells of `XSD` and `ALPHA`: 4,538 texts, 357 exceptions, 1,063 syntax errors and 21 runtime errors. They cover every
kind with `XSD`, its boundaries and invalid contents, `ALPHA` with texts of digits, other texts and blank characters,
every `WIDTH` around the length of the text, negative and huge ones, the dynamic values, the combinations with the
options above and the order of the checks. The cells of calculated expressions, functions and literals stand at the
end of `calculation_contexts.tsv`. Without cells: operands with control characters or line separators, which the
notation does not hold, and results longer than 300 characters.

[`runtime/go/abap/testdata/template_chain.tsv`](../../runtime/go/abap/testdata/template_chain.tsv) holds the cells of
`&&`: type and value of two operands, and the text. They cover every kind on both sides.

[`runtime/go/abap/testdata/template_literals.tsv`](../../runtime/go/abap/testdata/template_literals.tsv) holds the
cells of the literal parts: every printable ASCII character after a backslash, the unescaped delimiters and templates
without data objects. Without cells: templates over several lines.

To come: the cells of the other options, with the expected text or exception, and the setup for the options that
read one.
