# String templates

The string template part of the output formatting table of the rule-table specification
([compiler_roadmap.md](../compiler_roadmap.md), milestone 1, step 4): the text a string template `|…|` gives for
its literal parts and for an embedded expression `{ x }` of each elementary kind, with and without format options,
and the chaining operator `&&`. The structure follows the ABAP keyword documentation, *String Templates*, *Embedded
Expressions* and *Formatting Options*.

**Status (2026-11-28).** Specified: the text of an embedded expression without format options, with 1,991 cells
([`template.tsv`](../../runtime/go/abap/testdata/template.tsv)), and the options `WIDTH`, `ALIGN`, `PAD`, `CASE`,
`SIGN` and `ZERO`, with 3,819 cells
([`template_options.tsv`](../../runtime/go/abap/testdata/template_options.tsv)). The rest of the inventory below
lists what is to be specified. The special values in templates are specified in [special_values.md](special_values.md), "String
templates", with 315 cells (`special_template.tsv`), and the embedded arithmetic expressions in
[calculation.md](calculation.md) (calculation type, 77 cells of `calculation_contexts.tsv`). No part is implemented
yet.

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

To be specified: the escape sequences `\|`, `\{`, `\}`, `\\`, `\n`, `\r`, `\t`, characters outside the Basic
Multilingual Plane in a literal part, a template spread over several lines, and the syntax errors of unescaped or
unknown sequences.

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
1. `WIDTH` and every dynamic value are converted to `i`. An exception of a conversion is raised first, whatever
   the order in which the options are written.
2. The value of `ZERO` is checked.
3. A numeric value that is zero, of either sign (`-0`, `0.00`, `0E+10`), with `ZERO = NO` gives an empty text; the
   values of `ALIGN`, `SIGN` and `CASE` are not checked then. Step 6 still applies.
4. Otherwise the values of `ALIGN` and `SIGN` are checked, and that of `CASE` for a kind that is not numeric and
   whose text is not empty (the 27 blanks of an initial `utclong` are a text). For the numeric kinds the value of
   `CASE` is not checked and has no effect.
5. The text of a number gets its sign: a zero is positive.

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
   (`0aff`); the text of the other kinds here has no letters.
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
`STYLE`, `XSD` and `DATE`, `ZERO` not with `TIMESTAMP`, `TIMEZONE` and `DATE` (syntax errors); `SIGN` and `ZERO` with `CURRENCY`, `NUMBER` and `DECIMALS`, and `ZERO` with `XSD`, are valid. `ALPHA`
excludes `ALIGN` and `PAD` and takes `WIDTH` and `CASE`.

### The other options

| Option | Values | To settle |
|---|---|---|
| `EXPONENT` | a number | the kinds it applies to; with `STYLE` |
| `DECIMALS` | a number | rounding; negative values; with `f` and decfloat |
| `XSD` | `YES`, `NO` | the XML Schema form of every kind; which options it excludes |
| `STYLE` | `SIMPLE`, `SIGN_AS_POSTFIX`, `SCALE_PRESERVING`, `SCIENTIFIC`, `SCIENTIFIC_WITH_LEADING_ZERO`, `SCALE_PRESERVING_SCIENTIFIC`, `ENGINEERING` | decfloat only or every numeric kind |
| `CURRENCY` | a currency key | the decimals it reads, a key that is not in the setup |
| `NUMBER` | `RAW`, `USER`, `ENVIRONMENT` | the separators of the user settings and of the country |
| `ALPHA` | `IN`, `OUT`, `RAW` | the kinds it applies to; with `WIDTH` |
| `DATE` | `RAW`, `ISO`, `USER`, `ENVIRONMENT` | an invalid date; the date formats of the user settings |
| `TIME` | `RAW`, `ISO`, `USER`, `ENVIRONMENT` | an invalid time; the 12-hour formats |
| `TIMESTAMP` | `SPACE`, `ISO`, `USER`, `ENVIRONMENT` | `p` time stamps and `utclong` |
| `TIMEZONE` | a time zone | the rules it reads; a zone that is not in the setup |
| `COUNTRY` | a country key | the formats it reads; with `NUMBER`, `DATE`, `TIME` |

Which options exclude each other (a syntax error) is part of each row, and so is the dynamic form of each option
that has one: its values and a value that names no format.

## Chaining with `&&`

To be specified: the operands it takes (character-like, and what an operand of another kind is converted with),
trailing blanks of `c` operands, and its priority against string templates.

## The static input

To be specified with the options that read it: the entries of the user setup file for the formats of a country, the
decimals of a currency and the rules of a time zone, the setup the cells run with, and what an option does when its
key is not in the setup.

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

To come: the cells of the other options, with the expected text or exception, and the setup for the options that
read one.
