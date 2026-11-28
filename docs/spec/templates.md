# String templates

The string template part of the output formatting table of the rule-table specification
([compiler_roadmap.md](../compiler_roadmap.md), milestone 1, step 4): the text a string template `|…|` gives for
its literal parts and for an embedded expression `{ x }` of each elementary kind, with and without format options,
and the chaining operator `&&`. The structure follows the ABAP keyword documentation, *String Templates*, *Embedded
Expressions* and *Formatting Options*.

**Status (2026-11-28).** Specified: the text of an embedded expression without format options, with 1,991 cells
([`template.tsv`](../../runtime/go/abap/testdata/template.tsv)). The rest of the inventory below lists what is to be
specified. The special values in templates are specified in [special_values.md](special_values.md), "String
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

| Option | Values | To settle |
|---|---|---|
| `WIDTH` | a length | shorter than the result; with `ALIGN` and `PAD` |
| `ALIGN` | `LEFT`, `RIGHT`, `CENTER` | an odd remainder with `CENTER` |
| `PAD` | a character | a blank, a string longer than one character |
| `CASE` | `RAW`, `UPPER`, `LOWER` | the case mapping beyond ASCII (with `spec/functions.md`) |
| `SIGN` | `LEFT`, `LEFTPLUS`, `LEFTSPACE`, `RIGHT`, `RIGHTPLUS`, `RIGHTSPACE` | zero, with `STYLE` and `CURRENCY` |
| `EXPONENT` | a number | the kinds it applies to; with `STYLE` |
| `DECIMALS` | a number | rounding; negative values; with `f` and decfloat |
| `ZERO` | `YES`, `NO` | which kinds |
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

To come: the cells of the format options, with the expected text or exception, and the setup for the options that
read one.
