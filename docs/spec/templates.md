# String templates

The string template part of the output formatting table of the rule-table specification
([compiler_roadmap.md](../compiler_roadmap.md), milestone 1, step 4): the text a string template `|…|` gives for
its literal parts and for an embedded expression `{ x }` of each elementary kind, with and without format options,
and the chaining operator `&&`. The structure follows the ABAP keyword documentation, *String Templates*, *Embedded
Expressions* and *Formatting Options*.

**Status (2026-11-28): skeleton.** The inventory below lists what is to be specified; no rule and no cell is written
down yet. The special values in templates are already specified, in [special_values.md](special_values.md), "String
templates", with 315 cells (`special_template.tsv`), and the embedded arithmetic expressions in
[calculation.md](calculation.md) (calculation type, 77 cells of `calculation_contexts.tsv`).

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

The text per kind, to be specified with cells for each:

| Kind | To settle |
|---|---|
| `c` | trailing blanks; an initial field |
| `n`, `d`, `t` | the characters as they are (no separators) |
| `string` | the value as it is, trailing blanks kept |
| `x`, `xstring` | the hexadecimal digits |
| `i`, `int8`, `b`, `s` | the sign, its position, no separators |
| `p` | the decimals, the sign, a `p` without decimals |
| `f` | the notation (mathematical or scientific), the number of digits, rounding |
| `decfloat16`, `decfloat34` | the notation, the scale, trailing zeros |
| `utclong` | the form of the time stamp, the initial value |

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

To come in `runtime/go/abap/testdata/template*.tsv`, in the notation of `special_template.tsv`: kind, value, format
options, expected text or exception, and the setup for the options that read one.
