# Calculation types and calculation rules of arithmetic expressions

The calculation type table of the rule-table specification ([compiler_roadmap.md](../compiler_roadmap.md), critical
path): which type an arithmetic expression is calculated in, how each operator calculates in that type, which exception
it raises, and what happens to the result. The structure follows the ABAP keyword documentation, *arith_exp -
Calculation Type and Calculation Rules* and *arith_exp - Arithmetic Operators*; the details below go further than
the documentation where it is silent (interim precision of `p`, `DIV` and `MOD` outside integers, signed zeros,
which exception a result that does not fit raises, the result handed to a text field).

**Status (2026-11-24): specified and implemented in the runtime** (`abap.Calculate`, `runtime/go/abap/calc.go`),
which passes every cell of the table; the compiler builds `result = expression.` and the assignment operators on
it. The operations of `i`, `int8` and `f` are Go functions on native values, those of `p` and `decfloat34` on exact
decimals ([`runtime/go/abap/arith.go`](../../runtime/go/abap/arith.go), the interim results of `p` in 128 bits in
[`pinterim.go`](../../runtime/go/abap/pinterim.go)), which `abap.Calculate` calls and compiled code calls directly
where the calculation type is known at build time. The test cases are
[`testdata/calculation.tsv`](../../runtime/go/abap/testdata/calculation.tsv) (2,269 cells). Each is a snippet: the
line

```
i	a / b * b	p8.2[1]	i[3]	-	1
```

stands for `DATA a TYPE p LENGTH 8 DECIMALS 2 VALUE '1'. DATA b TYPE i VALUE 3. DATA result TYPE i.
result = a / b * b.` with `1` as the expected content of `result`. The header of `calculation.tsv` explains the
format, which reads values as [`conversion.tsv`](../../runtime/go/abap/testdata/conversion.tsv) does.
Priority and the sign, and overflow in every place an expression is calculated (assignment operators, `ADD` and
its siblings, string templates, `CONV`, `EXACT`, inline declarations, the result field after an exception), are in
[`testdata/calculation_contexts.tsv`](../../runtime/go/abap/testdata/calculation_contexts.tsv) (699 cells; the Go
tests run them on the generic path, those with string templates waiting for the templates). `EXACT` of an arithmetic
expression into every kind of target is in
[`testdata/calculation_exact.tsv`](../../runtime/go/abap/testdata/calculation_exact.tsv) (1,485 cells, see "EXACT").

Throughout, **rounding** is half away from zero (commercial rounding), as in [conversion.md](conversion.md). The
rules below are for finite operands; what the operators do with an infinity or a NaN is in
[special_values.md](special_values.md).

## 1. The calculation type

The calculation type is one of `i`, `int8`, `p`, `f` and `decfloat34`. Every data type involved has a rank; the
highest rank is the calculation type:

| Rank | Calculation type | Data types involved |
|---|---|---|
| 5 | `decfloat34` | `decfloat16`, `decfloat34`; a rounding function (`round`, `rescale`) |
| 4 | `f` | `f`; the operator `**` (unless rank 5 is involved); a floating point function such as `sqrt` |
| 3 | `p` | `p` (any length and decimals), and the text types `c`, `n`, `string` |
| 2 | `int8` | `int8` |
| 1 | `i` | `i`, `b`, `s`, and `d`, `t`, `x`, `xstring` |

`utclong` cannot be an operand: `a + 1` with `a TYPE utclong` is a syntax error.

**Which data types are involved.** In `result = expression.` the operands of the whole expression *and the result
field*: `result TYPE p LENGTH 8 DECIMALS 2` makes `i_7 / i_2` a `p` calculation, so the result is `3.50`, while
the same expression into an `i` gives `4`. A `c`, `n` or `string` result field counts as `p`, a `d`, `t`, `x` or
`xstring` result field as `i`. Literals count with their type: a number literal is `i`, or `p` if it is beyond
the range of `i` (`3000000000`); a text literal `'2'` is `c` and a string literal `` `2` `` is `string`, so both
make the expression `p`. Parentheses, operators other than `**` and the order of the operands make no difference.

**Functions.** The operand of `abs( )` and the other overloaded numeric functions, and the base of `ipow( )`,
count as operands, as do all arguments of `nmax( )` and `nmin( )` and the `val` of `round( )` and `rescale( )`; the
exponent of `ipow( )` does not (`ipow( base = i exp = p )` is calculated in `i`), nor do `dec`, `prec` and `mode`. A
rounding function makes the calculation type `decfloat34`, also with no decimal floating point operand: `i_7 / i_2`
in `round( val = i_7 / i_2 dec = 1 )` is 3.5, and so is the same quotient elsewhere in that expression.
`DATA(r) = round( val = d16 dec = 1 ).` declares a `decfloat34`.

**Generic operands.** A field symbol or parameter typed `any` (or another generic type) counts with the type of
the data object it points to at run time: `<a> / 2 * 2` into an `i` is `8` for an `i`, `int8`, `x`, `d` or `t`
behind `<a>`, and `7` for a `p`, `c`, `n`, `string`, `f` or `decfloat34`.

**Inline declarations.** `DATA(result) = expression.` declares `result` with the type of the operands' calculation
type, the result field taking no part:

| Calculation type of the operands | Declared type |
|---|---|
| `i`, `int8`, `f` | the same |
| `p` | `p LENGTH 8 DECIMALS 0`, whatever the operands' decimals (`p8.2_1 / 3` gives `0`) |
| `decfloat34`, with only `decfloat16` among the decimal floating point operands | `decfloat16` |
| `decfloat34`, with a `decfloat34` operand | `decfloat34` |
| any operand of a generic type | `decfloat34` |

The calculation itself is still `decfloat34` when `decfloat16` is declared: `DATA(r) = d16_1 / i_3 * i_3.` gives
`1.000000000000000` (the 34-digit `0.99…9` rounded to 16 digits), and `d16 * 10` beyond the range of `decfloat16`
raises `CX_SY_CONVERSION_OVERFLOW`, the exception of the conversion into the declared type.

## 2. Operands

Before the calculation every operand is converted to the calculation type with the rules of
[conversion.md](conversion.md), and raises their exceptions:

- text (`c`, `n`, `string`) in a `p` calculation is read as a *number*: `'1.5'` is 1.5, `' 7 '` is 7, `'7-'` is -7,
  a blank text is 0, `'1E2'` and `'1,5'` raise `CX_SY_CONVERSION_NO_NUMBER`. The number keeps 31 digits, those before
  the point counting as at least one (leading zeros do not count): further decimals are rounded off (`1.` followed by
  40 nines is 2 with 30 decimals, a 1 in the 41st decimal place is 0 with 30), and more than 31 digits before the
  point, also after that rounding, raise `CX_SY_CONVERSION_OVERFLOW`. In an `f` calculation the same text is
  read by the *float* rules (`'1E2'` is 100, `'1 2'` is 1, `'- 3'` is not a number), in a `decfloat34` calculation
  by the *number+E* rules (`'1E2'` is `1.00E+2`, `'1 2'` is not a number);
- `d` is its day number and `t` its number of seconds: `d '20240229' - d '20240101'` is 59, and the result moved to
  a `d` or `t` goes back by the same rules (`d '20240229' + 1` into a `d` is `20240301`, `t '235959' + 1` into a
  `t` is `000000`);
- `x` and `xstring` are read as an `i` (the last four bytes, signed): `x '0000000A'` is 10, `x 'FFFFFFFF'` is -1;
  in an `int8` calculation as an `int8` (the last eight bytes: `xstring 'FFFFFFFFFF'` is 1099511627775);
- `f` in a `p` or `decfloat34` calculation goes through its 17-digit decimal form (`f 0.1 + decfloat34 1` is
  `1.10000000000000001`), `int8` in an `f` calculation is rounded to the nearest `f`
  (`9007199254740993` becomes `9007199254740992`).

## 3. Calculation rules

### Operators

| Operator | Priority | Result |
|---|---|---|
| `+`, `-` | 1 | sum, difference |
| `*` | 2 | product |
| `/` | 2 | quotient; in `i` and `int8` rounded to an integer, half away from zero (`7 / 2` is 4, `-7 / 2` is -4, `5 / 2` is 3) |
| `DIV` | 2 | the integer *q* of the Euclidean division: `a = q * b + r` with `0 <= r < abs( b )` |
| `MOD` | 2 | the remainder *r* of the Euclidean division, never negative |
| `**` | 3, right to left | power (`2 ** 3 ** 2` is 512); makes the calculation type `f` or `decfloat34` |
| `-` (sign) | | the negative; `- a` |

**Priority and the sign.** From the strongest binding to the weakest:

1. `**`, from right to left;
2. the sign `-` (and `+`, which changes nothing) before an operand, also right after another operator
   (`a * - b`, `- - a`);
3. `*`, `/`, `DIV`, `MOD`, from left to right;
4. `+`, `-`, from left to right.

So a sign applies to the power, not to its base, also on the right of `**`: `- a ** b` is `-( a ** b )` (`- 7 ** 2`
is -49) and `b ** - c ** b` is `b ** -( c ** b )`. It binds more strongly than the multiplicative operators:
`- a MOD b` is `( - a ) MOD b` (`- 7 MOD 2` is 1, `- 7 DIV 2` is -4), `- a / b * c` is `( ( - a ) / b ) * c`. A
negative number literal is a single operand, not a sign: `-7 ** 2` is 49, `-2 ** 2 ** 3` is 256 and `- 2 ** 2 ** 3`
is -256. Left to right means `7 - 2 - 3` is 2, `7 / 2 * 3` is 10.5 in `p` and 12 in `i` (each division rounded),
`7 DIV 2 * 3` is 9, `7 MOD 2 * 3` is 3 and `7 * 2 DIV 3` is 4. The function operands (`abs( - a ) ** b`) and
parentheses (`( - a ) ** b`) bind as usual.

A sign makes the source an arithmetic expression, also a lone `+`, so the calculation type applies where a move
would convert: with `t` a text field holding `1.25`, `n = t` gives `0125` in an `n LENGTH 4` but `n = + t` calculates in
`p` and is expected to give `0001`. ABAP is expected to refuse `+a` written without a blank as a syntax error.

`DIV` and `MOD` for the four sign combinations: `7 DIV 3` is 2 and `7 MOD 3` is 1; `-7 DIV 3` is -3, `-7 MOD 3` is
2; `7 DIV -3` is -2, `7 MOD -3` is 1; `-7 DIV -3` is 3, `-7 MOD -3` is 2. The same holds with decimals:
`5.2 DIV 1.1` is 4 and `5.2 MOD 1.1` is 0.8, `-5.2 DIV 1.1` is -5 and `-5.2 MOD 1.1` is 0.3.

**Division by zero.** `/`, `DIV` and `MOD` by zero raise `CX_SY_ZERODIVIDE`, except when the dividend is zero too:
then the result is 0 (`0 / 0`, `0 DIV 0` and `0 MOD 0` are 0) in every calculation type. More generally a zero
dividend gives the plain zero of the calculation type without calculating (see `f` and `decfloat34` below).

**Overflow.** Every interim result is checked: an interim result beyond the range of the calculation type raises
`CX_SY_ARITHMETIC_OVERFLOW`, even when the final result would fit (`i 2147483647 + 1 - 1` into an `i` overflows, the
same into an `int8` gives 2147483647 because the `int8` target makes it an `int8` calculation).

### Calculation type i and int8

Integer arithmetic in 32 or 64 bits. Every interim result must be in the range of `i` (-2147483648 to 2147483647)
or `int8`, else `CX_SY_ARITHMETIC_OVERFLOW`; this includes `- a` and `abs( a )` of the smallest value and
`-2147483648 / -1`. A division rounds its quotient to an integer, half away from zero, at each step:
`1 / 3 * 3` is 0. `b` and `s` operands and targets calculate in `i`: `b 200 + b 100 - b 100` into a `b` is 200,
`b 200 + b 100` into a `b` raises `CX_SY_CONVERSION_OVERFLOW` when the result is moved.

### Calculation type p

Decimal arithmetic in which the decimal point of the operands is not fixed: every interim result is a decimal
floating point number with **31 significant digits**, rounded half away from zero at the 31st digit after each
operation. So `1 / 3` is `0.3333333333333333333333333333333` and `1 / 3 * 3 - 1` is `-1E-31`; `1E-10 / 3` keeps 31
significant digits, not 31 decimals (`( 1E-10 / 3 * 3 - 1E-10 ) * 1E40` is `-0.1`); `2 / 3` rounds up to
`0.666…667` and `2 / 3 * 3` rounds back to exactly 2.

If an interim result needs more than 31 digits before the decimal point (`9999999999999999999999999999999 + 1`), the
**whole expression is calculated again with 63 significant digits**; that precision then also applies to the other
interim results (`( 1 / 3 * 3 - 1 ) * 1E40 + b * 10 - b * 10` with a 31-digit `b` is 0, not `-1E9`). An interim result
needing more than 63 digits before the decimal point raises `CX_SY_ARITHMETIC_OVERFLOW`. Digits after the decimal
point are rounded off and never raise an exception.

`DIV` and `MOD` work on the exact values (`9999999999999999999999999999999 MOD 0.07` is 0.04). An `int8` and a `p`
in one expression calculate in `p`: `int8 9223372036854775807 + p 0.5` into a `p LENGTH 16 DECIMALS 2` is
`9223372036854775807.50`; into an `int8` it raises `CX_SY_ARITHMETIC_OVERFLOW`, the rounded result being out of range.

**The scale of an interim result.** `- a` of a zero keeps its decimals (`- p` of `0.00` is `0.00 ` in a `string`).
Besides its value, an interim result has a number of decimals, which shows
only when a result goes into a `string` (section 4); a `c` target drops trailing zeros, and the other targets have
decimals of their own. An operand has the decimals of its type (a `p`) or of its text (`'0.5'` has one), an integer
none. A sum or difference has the larger number of decimals of its two operands. An exact quotient or remainder
has no trailing zeros after the decimal point but keeps the zeros before it (`600 / 6` is `100`, `5.20 / 2.00` is
`2.6`), `DIV` gives an integer, a zero has no decimals, and an inexact result has all the decimals that fit.
An inexact operand counts with those decimals in a further sum (`1 / 3 + 1` is `1.33333333333333 ` in a `string`,
`2 / 3 * 3 + 1` is `3.00000000000000 `, the product having rounded back to exactly 2 with 30 decimals).

One zero keeps decimals: a sum or difference that is zero, of operands with different numbers of decimals, more
than 14 for one of them, has the larger number, and so goes into a `string` as `0.00000000000000 ` (`2 / 3 * 3 - 2`,
`2 / 3 + 1 / 3 - 1`). Operands with the same number of decimals give a zero without (`1 / 3 - 1 / 3`,
`2 / 3 * 3 - 2 / 3 * 3`), and so does a zero of at most 14 decimals (`1.00 - 1` is `0 `). As an operand of a
further operation such a zero has no decimals: `( 2 / 3 * 3 - 2 ) + 1.00` is `1.00 `, `( 2 / 3 * 3 - 2 ) * 1` is
`0 `. A zero of operands with different numbers of decimals both above 14 is expected to keep the larger as well.

The scale of a product follows the bytes of a packed number, as far as we know: digits count in pairs. Let `d` be
the number of decimals of the two factors together, and let each factor whose digits end in `t` zeros (counted on
all its digits at its scale: `2.00` is 200, two zeros; `20.00` is 2000, three) have `ceil( t / 2 )` pairs of zeros.
The product then has `d + 1` decimals, less two for every such pair of both factors but one, and no fewer than zero:

| Product | `d + 1` | Pairs | Result |
|---|---|---|---|
| `2.5 * 2.5`, `7 * 3`, `0.7 * 0.03` | 3, 1, 4 | 0 + 0 | `6.250`, `21.0`, `0.0210` |
| `2.00 * 1`, `1.10 * 1` | 3 | 1 + 0 | `2.000`, `1.100` (one pair, so none taken off) |
| `2.00 * 2.00`, `1.10 * 1.10` | 5 | 1 + 1 | `4.000`, `1.210` |
| `2.0 * 2.0` | 3 | 1 + 1 | `4.0` |
| `2.000 * 2.000`, `1.50 * 2.000` | 7, 6 | 2 + 2, 1 + 2 | `4.0`, `3.00` |
| `20.00 * 1`, `20.0 * 10` | 3, 2 | 2 + 0, 1 + 1 | `20.0`, `200` (not below zero decimals) |

The length of the factors makes no difference, nor does their type (an `i`, `int8`, text or a literal counts with
its value and its decimals: `2.00 * '0.5'` is `1.0000`). The product is an interim result with that scale for
the next operation: `2.00 * 2.00 * 2.00` is `4.000 * 2.00` = `8.00`, `( 2.00 * 2.00 ) * ( 2.00 * 2.00 )` is
`4.000 * 4.000` = `16.0`, and `5.00 * 1.0 + 2.000` is `5.00 + 2.000` = `7.000`.

### Calculation type f

Binary floating point arithmetic (IEEE 754 double precision, rounding to nearest even). An interim result beyond
the range of `f` raises `CX_SY_ARITHMETIC_OVERFLOW` (`1E300 * 1E300 / 1E300`); one below it becomes a subnormal number
or 0 without an exception (`1E-308 * 1E-10` is subnormal, `1E-308 * 1E-20` is 0).

- A zero dividend gives +0, whatever the sign of the divisor (`0 / -2` is +0); `- a` is `0 - a`, so `- 0` is +0;
  otherwise signed zeros follow IEEE 754 (`0 * -2` is -0). Note that an `f` set from the text `-0` is +0.
- `DIV` is the Euclidean quotient as an `f` integer value (`7.5 DIV 2` is 3, `-7.5 DIV 2` is -4, `1 DIV -2` is -0);
  a quotient beyond the range of `f` raises `CX_SY_ARITHMETIC_OVERFLOW` (`1E308 DIV 0.1`).
- `MOD` is `a - b * q` calculated in `f` with that quotient: `7.5 MOD 0.1` is 0 and `1 MOD 1E-308` is
  `1.1102230246251565E-16`, the rounding of the binary values showing. When the quotient is beyond the range of `f`
  and positive, `MOD` is 0 (`7.5 MOD 1E-308`, `1E308 MOD 0.1`); when it is negative, `MOD` raises
  `CX_SY_ARITHMETIC_OVERFLOW` (`-7.5 MOD 1E-308`).
- `**` in `f` is not correctly rounded in every case. The keyword documentation calculates `f` "using the binary
  floating point arithmetic of the current platform", so ABAP is expected to give other last bits on other
  processors, library versions and operating systems. abap2go fixes one platform: the `pow` of the GNU C library
  (since version 2.28, the algorithm of Arm's optimized-routines) in its form without fused multiply-add, ported to
  Go (`runtime/go/abap/fpow.go`), so that a result is the same on every machine. Its error is at most about 0.54
  units in the last place (0.5 for correct rounding), so a result is rarely one unit in the last place away from the
  correctly rounded one: `10 ** 23` is `1.0000000000000001E+23`, the exact value lying halfway between two `f`
  values. The 3,080 cells of `a ** b` on two `f` operands in `calculation.tsv` cover integer,
  short decimal and random bases and exponents, rates over many periods, negative bases and results near overflow and
  underflow.
- `exp` and `log` in `f` are fixed the same way: the `exp` and `log` of the same library and version, in the form
  without fused multiply-add, ported to Go (`runtime/go/abap/fexplog.go`). Their error is at most about 0.52 units
  in the last place. `exp` raises `CX_SY_ARITHMETIC_OVERFLOW` where the result is beyond the range of `f` (from just
  above 709.78); below the normal range it gives a subnormal number or 0 without an exception (`exp( -745 )` is the
  smallest subnormal number, `exp( -746 )` is 0). The definition range of the keyword documentation, -709 to 709,
  does not make an argument outside it an error. `log` of an argument that is not above 0, a zero included, raises
  `CX_SY_ARG_OUT_OF_DOMAIN`. The 1,370 cells of `exp( a )` and `log( a )` on an `f` operand in `calculation.tsv`
  cover integer, short decimal and random arguments over several magnitudes, around 1 and at the limits of overflow
  and underflow.
- `log10`, `sinh`, `cosh` and `tanh` in `f` are fixed the same way: the functions of the same library and version,
  ported to Go (`runtime/go/abap/fhyper.go`), which build on its `exp`, `log` and `expm1`. `log10` raises
  `CX_SY_ARG_OUT_OF_DOMAIN` for an argument that is not above 0, as `log` does; `sinh` and `cosh` raise
  `CX_SY_ARITHMETIC_OVERFLOW` where the result is beyond the range of `f` (from just above 710.47).
- `sin`, `cos`, `tan`, `asin`, `acos` and `atan` in `f` are **correctly rounded**: the result is the `f` nearest to
  the exact value, ported to Go from the CORE-MATH project (`runtime/go/abap/fcoremath.go`, `fsincos.go` and
  `ftan.go`). The results of a C library differ between its versions and, for `sin` and `cos`, between the forms it
  takes on processors with and without fused multiply-add, in rare cases by one unit in the last place; the correctly
  rounded result is the one that does not depend on either. Over four million random arguments of `sin` and `cos`,
  about one result in 900 of such a library is not correctly rounded, and none of those differs once moved into a
  `p` result field with 12 decimals or fewer. `sin`, `cos` and `tan` take any finite argument, also beyond 10^8, where the keyword
  documentation calls the results imprecise: the result is that of the argument as it is. `asin` and `acos` raise
  `CX_SY_ARG_OUT_OF_DOMAIN` for an argument outside -1 to 1.
- The 6,690 cells of these ten functions on an `f` operand in `calculation.tsv` cover integer, short decimal and
  random arguments over several magnitudes, arguments beyond 2^1023 for `sin`, `cos` and `tan`, close to 1 and -1 for
  `asin` and `acos`, at the limits of overflow for `sinh` and `cosh`, and 400 arguments of `sin` and `cos` whose
  exact result lies very close to the middle between two `f`.

### Calculation type decfloat34

Decimal floating point arithmetic as IEEE 754-2008 decimal128 (34 significant digits, exponents -6176 to 6111 of
the last digit), with rounding half away from zero. Interim results keep a scale (an exponent):

- an exact result of `+` and `-` has the smaller exponent of the two operands (`5.2 + 1.00` is `6.20`, `1.00 - 1.00`
  is `0.00`); `*` adds the exponents (`5.2 * 1.00` is `5.200`, `5.2 * 0` is `0.0`); `/` takes the exponent of the
  dividend minus that of the divisor when the quotient is exact with it (`6 / 2` is `3`, `1.00 / 1.0` is `1.0`,
  `100 / 1E2` is `1.00`) and otherwise the exponent closest to it that makes the quotient exact (`1 / 4` is `0.25`,
  `1E2 / 4` is `25`, `5.2 / 1.00` is `5.2`); `sqrt` takes half the exponent of its operand, rounded down
  (`sqrt( 4.00 )` is `2.0`); an inexact result has 34 digits (`2 / 3` is `0.6666666666666666666666666666666667`);
- an exponent beyond 6111 is folded into the coefficient where it has room (`5.2 / 1E-6143` is `5.2E+6143` with 33
  digits); a result too large for that raises `CX_SY_ARITHMETIC_OVERFLOW` (`9.99…9E6144 * 10`, `1E6144 / 1E-6143`);
  a result too small becomes zero with the smallest exponent without an exception (`1E-6176 / 10` is `0E-6176`);
- a zero dividend gives `0` with exponent 0 (`0 / 1.1` and `0 / 1E-6143` are `0`); otherwise signed zeros follow IEEE
  754: `-0 + 0` is 0, `-0 + -0` is -0, `0 * -1` is -0, and `- 0` is -0 (unlike `f`);
- `DIV` is the quotient `a / b` (34 digits, as for `/`) rounded to an integer in the direction of the Euclidean
  division, with exponent 0 unless the quotient already has a larger one: `5.2 DIV 1.1` is `4`, `1.00 DIV -1.1` is
  `-0`, `1E6144 DIV 3` is `3.333333333333333333333333333333333E+6143`;
- `MOD` is `a - b * q` calculated in `decfloat34` with that quotient, so it has the scale those operations give:
  `5.2 MOD 1.1` is `0.8`, `5.2 MOD 1.00` is `0.20`, `1.00 MOD 1.1` is `1.00`, `1E6144 MOD 3` is `1E+6110`,
  `5.2 MOD 1E-6143` is `0E-32`.

`exp` and `log` in `decfloat34` give 34 digits; `exp( 0 )` is `1` and `log( 1 )` is `0`, whatever the scale of the
argument. They are expected to be those of IBM's decNumber library in the settings of decimal128, ported to Go
(`runtime/go/abap/decnumber.go`): almost always the correctly rounded value, but where the exact value lies very close
to the middle between two numbers of 34 digits, the last digit can be one off. `exp` raises
`CX_SY_ARITHMETIC_OVERFLOW` exactly where the result is beyond the range
(`exp( '14149.38539644841072829055748903541' )` has a result, an argument one unit higher in the last place has none).
Below the normal range it gives a subnormal number, rounded half even, and below that zero with the lowest exponent
(`0E-6176`); for an argument of -100,000,000 or below, the zero is `0E-6153`. `log` of an argument that is not above
0 raises `CX_SY_ARG_OUT_OF_DOMAIN`. `EXACT` of either function is a syntax error. The cells of `calculation.tsv` cover
arguments over the whole range, around 1, at the limits and close to such a middle.

`log10` in `decfloat34` is that of the same library: an exact power of ten gives its exponent as an integer
(`log10( 1.000E+5 )` is `5`, `log10( 1 )` is `0`), any other argument the natural logarithm divided by that of 10,
each in a working precision of a few more digits, the quotient with 34 digits. An argument that is not above 0 raises
`CX_SY_ARG_OUT_OF_DOMAIN`. The other floating point functions have no `decfloat34` form (see *Functions*). The 1,325
cells of `log10( a )` in `decfloat34` in `calculation.tsv` cover exact powers of ten with several scales, integers,
short and 34-digit arguments over the whole range and arguments around 1.

### ** and ipow( )

`a ** b` calculates in `f` (or `decfloat34` if a decimal floating point number is involved), so `2 ** 31` into an
`i` raises `CX_SY_CONVERSION_OVERFLOW` when the `f` result is moved, and `int8 3 ** 39` into an `int8` gives
`4052555153018976256`, the nearest `f`.

| Case | `f` | `decfloat34` |
|---|---|---|
| `0 ** 0` | 1 | `1` |
| `0 ** b`, b > 0 | 0 | `0` |
| `0 ** b`, b < 0 | `CX_SY_ARITHMETIC_OVERFLOW` | `CX_SY_ARG_OUT_OF_DOMAIN` |
| negative `a`, `b` not an integer | `CX_SY_ARG_OUT_OF_DOMAIN` | `CX_SY_ARG_OUT_OF_DOMAIN` |
| negative `a`, `b` an integer | the signed power (`-8 ** 3` is -512) | the same (`-512`) |
| result beyond the range | `CX_SY_ARITHMETIC_OVERFLOW` (`2 ** 1024`) | `CX_SY_ARITHMETIC_OVERFLOW` (`1E3000 ** 3`) |
| result below the range | 0 (`10 ** -400`) | the exact value if it has room (`1E-400`) |

In `decfloat34`, an integer exponent multiplies exactly with the scale rules of `*` (`1.10 ** 3` is `1.331000`,
`1.0 ** 2` is `1.00`, `2 ** 1024` is 2^1024 rounded to 34 digits); a negative integer exponent is `1 / a ** abs( b )`
(`1.10 ** -1` is `0.9090909090909090909090909090909091`); any other exponent gives 34 digits (`4 ** 0.5` is
`2.000000000000000000000000000000000`).

`ipow( base = a exp = n )` calculates in the calculation type of the expression it stands in (the base counts, the
exponent does not). The exponent is converted to an `i` first, rounded (`2.5` becomes 3, `'3.5'` becomes 4). The
power is the product of `abs( n )` factors `a`, each an interim result checked for overflow (`ipow( 2, 31 )` into an
`i` raises `CX_SY_ARITHMETIC_OVERFLOW`, into an `int8` it is 2147483648); `n = 0` gives 1 (also for `a = 0`); a
negative `n` gives `1 / ipow( a, abs( n ) )`, so in `i` `ipow( 2, -1 )` is 1 (0.5 rounded), `ipow( -2, -1 )` is -1,
`ipow( 2, -2 )` is 0, a zero base raises `CX_SY_ARITHMETIC_OVERFLOW` (in every calculation type) and so does a
denominator out of range (`ipow( 10, -400 )` in `p`, `ipow( f 2, -1074 )` in `f`). In `p` the factors are expected
to be taken by squaring, which decides the scale of the power (see *Calculation type p*): starting
from a 1 without decimals, the result is multiplied by `a`, `a * a`, `( a * a ) * ( a * a )`, … for each bit of
`abs( n )` that is set, from the lowest. So `ipow( 2.00, 1 )` is `1 * 2.00` = `2.000` and `ipow( 2.00, 3 )` is
`2.000 * 4.000` = `8.0`. A zero base with `n > 0` gives the base itself, with its decimals (`ipow( 0.00, 2 )` is
`0.00`).

### Functions

The numeric functions calculate in the calculation type: `abs( i -2147483648 )` raises
`CX_SY_ARITHMETIC_OVERFLOW`. The result field takes part as in any expression, so `floor( i_7 / i_2 )` is 4 into an
`i` (the quotient is rounded first) and 3.00 into a `p`.

**`sign`, `ceil`, `floor`, `trunc`, `frac`.** None raises an exception of its own, and all are allowed in `EXACT`.

| Function | Result | `i`, `int8` | `p` | `f` | `decfloat34` |
|---|---|---|---|---|---|
| `sign( a )` | -1, 0 or 1 | | no decimals | a zero of either sign gives +0 | exponent 0, a zero of either sign gives `0` |
| `ceil( a )` | the smallest integer not below `a` | `a` | no decimals, a zero is positive | a zero has the sign of `a` (`ceil( -0.5 )` is -0) | see below |
| `floor( a )` | the largest integer not above `a` | `a` | as `ceil` | as `ceil` | as `ceil` |
| `trunc( a )` | the integer part of `a` | `a` | as `ceil` | as `ceil` | see below |
| `frac( a )` | `a - trunc( a )` | 0 | the decimals of `a`, also for a zero (`frac( 2.00 )` is `0.00`) | the sign of `a`, also on a zero (`frac( -2 )` is -0, and so is `frac( i_-3 )` into an `f`) | the exponent of `a`, a zero is positive |

In `decfloat34` (also for a `decfloat16` operand):

- `ceil` and `floor` give an integer with exponent 0, the sign of `a` kept on a zero (`ceil( -0.5 )` is `-0`). A number
  with a positive exponent is written out to exponent 0 (`ceil( 1E+3 )` is `1000`, `floor( 0E+5 )` is `0`) unless its
  integer needs more than 34 digits: then it stays as it is (`ceil( 1E+34 )` is `1E+34`);
- `trunc` leaves a number whose exponent is 0 or more as it is (`trunc( 1E+3 )` is `1E+3`); otherwise it gives the
  integer part with exponent 0, the sign kept on a zero;
- `frac` keeps the exponent (`frac( 1.50 )` is `0.50`, `frac( 1.5E+3 )` is `0E+2`, `frac( -0 )` is `0`).

In `p` the results of `ceil`, `floor` and `trunc` have no decimals and that of `frac` those of its argument, which
counts for the scale of a product (`ceil( 2.50 ) * 2.00` is `6.000 `, `frac( 2.50 ) * 7` is `3.500 `) and for a
`string` target (`frac( c '-1.25' )` is `0.25-`). A `ceil` or `floor` that does not fit the result field raises as any
`p` result (`CX_SY_ARITHMETIC_OVERFLOW`).

A floating point function (`sqrt`, …) makes the calculation type `f` unless a decimal
floating point number is involved (`DATA(r) = sqrt( i )` is an `f`; with a `decfloat16` operand a `decfloat16`).
Only `sqrt`, `exp`, `log` and `log10` have a `decfloat34` form. The trigonometric and hyperbolic functions (`sin`,
`cos`, `tan`, `asin`, `acos`, `atan`, `sinh`, `cosh`, `tanh`) in an expression whose calculation type is `decfloat34`
are a syntax error where the static types decide it (a decimal floating point operand or result field); where a
generic operand or result field holding a decimal floating point number decides it at run time, they raise
`CX_SY_UNSUPPORTED_FUNCTION` and the result field keeps its value. A generic operand of another type gives the `f`
result (`sin( <a> )` with an `i` 1 behind `<a>` is the sine of 1).

**`nmax`, `nmin`.** Two to nine arguments, `val1` to `val9` without gaps, which may be written in any order. All
are calculated, in the order they are written in, in the calculation type of the expression, and the result is the
largest (smallest) of them as it is: in `p` with its decimals (`nmax( val1 = p_1.0 val2 = p_1.00 )` into a `string`
shows the decimals of the one taken, which also count for the scale of a product), in `decfloat34` with its exponent,
in `f` with the sign of a zero. Neither raises an exception of its own. As a comparison operand they are arithmetic
expressions, also with single data objects as arguments.

Of equal values, **the one written first** is taken if it is among them, and otherwise the one written last: the
first argument is held, and the others are compared with the one held from the last to the second
(`nmax( val1 = 0 val2 = p_2.0 val3 = p_2.00 )` is `2.00`, `nmax( val2 = a val1 = b )` with equal values is `a`). The
same order decides which value a NaN leaves ([special_values.md](special_values.md)).

**`round`, `rescale`.** `round( val = x dec = n mode = m )` and `round( val = x prec = n mode = m )`, `rescale` the
same; one of `dec` and `prec` is given, `mode` is optional, and the order is that. `val` is a numeric expression
calculated in `decfloat34`; `dec`, `prec` and `mode` expect an `i`: a data object of another type is converted by
[conversion.md](conversion.md) with the exceptions of the conversion, an expression after `dec` or `prec` is
calculated as for an `i` result field. A `dec`, `prec` or `mode` of type `f`, `decfloat16` or `decfloat34` at build
time is refused as out of scope ([aot_for_abap.md](../aot_for_abap.md), "Integer operands"); what is said here of
such an operand holds for one of a generic type. `val` is calculated first, then `mode` is converted and checked, then `dec` or
`prec`. `mode` is one of the `ROUND_` constants of `CL_ABAP_MATH`, and commercial rounding without it:

| `mode` | Constant | The value is rounded |
|---|---|---|
| 0 | `ROUND_CEILING` | towards positive infinity |
| 1 | `ROUND_UP` | away from zero |
| 2 | `ROUND_HALF_UP` | to the nearer value, a half away from zero |
| 3 | `ROUND_HALF_EVEN` | to the nearer value, a half to the even digit |
| 4 | `ROUND_HALF_DOWN` | to the nearer value, a half towards zero |
| 5 | `ROUND_DOWN` | towards zero |
| 6 | `ROUND_FLOOR` | towards negative infinity |

`CX_SY_OPERATION_FAILURE` is raised for any other `mode`, a `dec` below -6144, a `prec` of 0 or less, a `prec` of
`rescale` above 34 and a rescaled value that needs more than 34 digits. A result that rounding takes beyond the range
raises `CX_SY_ARITHMETIC_OVERFLOW`. `EXACT` does not object to the rounding the functions are
called for: `EXACT decfloat34( round( ... ) )` raises only for an inexact calculation of `val`. The sign stays, also on a zero (`round( val = -9.99 dec = -2 )` is
`-0E+2`).

- `round` with `dec` rounds to a multiple of 10 to the power of `-dec` where the exponent of `val` is below `-dec`, and
  otherwise gives `val` as it is; the exponent of the result is `-dec`, with no further zeros (`1.500` with `dec = 1`
  is `1.5`, with 5 `1.500`; `100` with -2 is `1E+2`).
- `round` with `prec` rounds off the digits beyond `n` and otherwise gives `val` as it is. A carry is not taken out
  of the coefficient: `99.995` with `prec = 1` is `1.0E+2`.
- `rescale` with `dec` gives the exponent `-dec`, rounding or appending zeros (`100` with `dec = 2` is `100.00`). With
  `prec` the exponent is the one that gives `val` `n` digits, a zero counting as one digit (`0E+5` with `prec = 5` is
  `0E+1`), and a carry again stays in the coefficient.
- `rescale` counts the places of the mantissa against the exponent asked for, also where `decfloat34` has no such
  exponent, and more than 34 raise `CX_SY_OPERATION_FAILURE` (`rescale( val = 1.5 dec = 33 )`, and
  `rescale( val = 1E-6176 dec = 6210 )`, which needs 35). A zero has one place. Within 34 places an exponent below -6176
  is -6176 (`rescale( val = 1E-6176 dec = 6209 )` is `1E-6176`, `rescale( val = 0 dec = 100000 )` is `0E-6176`).
- An exponent above 6111 is written out to 6111, zeros appended to the coefficient. The value is first rounded at the
  position asked for, also beyond 6111: `round( val = 1.25 dec = -6112 mode = 1 )` is `1.0E+6112`.

## 4. The result

**Into an existing data object.** The result of the calculation type is moved to the result field by the rules of
[conversion.md](conversion.md), with their exceptions (`f 1E10` into an `i`: `CX_SY_CONVERSION_OVERFLOW`; `i 1000`
into an `n LENGTH 3`: `000`; `f 1000` into a `c LENGTH 3`: `***`; `decfloat34 1000` into an `n LENGTH 3`:
`CX_SY_CONVERSION_OVERFLOW`). Three cases differ:

- **calculation type f, int8 target**: the `f` result goes into the `int8` with its exact binary value, rounded half
  away from zero (`int8 3 ** 39` gives `4052555153018976256`, `int8 9007199254740993 + f 0` gives
  `9007199254740992`), not through the 17-digit decimal form the conversion of an `f` data object uses
  (which would give `4052555153018976300`).

- **calculation type p, result out of range**: where the conversion would raise `CX_SY_CONVERSION_OVERFLOW` (an `i`,
  `int8`, `b`, `s` or `p` target, or a `d`, `t`, `x`, `xstring` target through `i`), a `p` calculation raises
  `CX_SY_ARITHMETIC_OVERFLOW` (`p 3000000000 + 0` into an `i`, `p 300 + 0` into a `b`, `int8 max + p 0.5` into an
  `int8`). The other calculation types raise `CX_SY_CONVERSION_OVERFLOW` (`int8 3000000000 + 0` into an `i`,
  `b 200 + b 100` into a `b`). Rounding to the target's decimals is half away from zero (`2 / 3` into a
  `p LENGTH 8 DECIMALS 2` is 0.67, `p -2.5 + 0` into an `i` is -3).
- **calculation type p, text target** (`c` and `string`). The result is first a decimal number with at most 31
  digits and at most 14 decimals: the exact result if it fits, else rounded half away from zero to as many decimals
  as fit (14, fewer beyond 17 integer digits: `1E27 / 3` is `333333333333333333333333333.3333`). More than 31 integer
  digits raise `CX_SY_ARITHMETIC_OVERFLOW` (`9999999999999999999999999999999 + 1` into a `string`, although it fits a
  63-digit interim result). A value that becomes 0 by this rounding loses its sign (`-1E-17` gives zero, without `-`).
  A rounding that carries into one more digit costs a decimal (`p 99999999999999999 + c '0.999999999999999'` into a
  `string` is `100000000000000000.0000000000000 `, with 13).
  - into a **c** field of length *L*: a result with more decimals than the 14 (or fewer) above is rounded only to
    the decimals the field can show at all, *L* - 2 if that is fewer, and loses its sign if that gives zero
    (`-1 / 3` in a `c LENGTH 2` is `0 ` and in a `c LENGTH 1` is `0`, while `-1 / 8`, exact, gives `0-` and `-`).
    Then trailing zeros of the decimals are dropped (`1.10 + 1.00` gives `2.1`,
    `2.00 * 2.00` gives `4`, `1 / 3 * 3` gives `1`); if the number does not fit, its decimals are rounded off one by
    one, again dropping trailing zeros, until it fits (`1 / 3` in a `c LENGTH 3` is `0.3`, `1 / 1000` in a
    `c LENGTH 4` is `0`, `9999 / 10` in a `c LENGTH 4` is `1000`); a negative value rounded to 0 keeps its sign
    (`-1 / 1000` in a `c LENGTH 2` is `0-`). The text is then placed as the conversion of a `p` does: right-aligned
    with the sign character (`-` or a blank) at the end, a positive number dropping its blank if that makes it fit;
    a number that still does not fit with no decimals gets the `*` of that conversion (`123456` in a `c LENGTH 4`
    is `*456`, `-1 / 8` in a `c LENGTH 1` is `-` with the leading 0 dropped);
  - into a **string**: an inexact result has all its decimals (`1 / 3` is `0.33333333333333 `, `1 / 3 * 3` is
    `1.00000000000000 `); an exact sum or difference of two operands has the larger number of decimals of the two
    (`1.10 + 1.00` is `2.10 `, `1.50 - 2.000` is `0.500-`), an exact quotient, `DIV` or `MOD` no trailing zeros
    (`5.20 / 2.00` is `2.6 `, `7.10 MOD 3.00` is `1.1 `), a zero result no decimals (`1.00 - 1.00` is `0 `) but
    for the zero sum of *Calculation type p* that keeps them (`2 / 3 * 3 - 2` is `0.00000000000000 `), an
    exact product the scale of *Calculation type p* (`2.00 * 2.00` is `4.000 `, `2.0 * 2.0` is `4.0 `). As for any
    `p` moved into a `string`, the sign character follows the number;
  - an `n` target takes the rounded integer as the conversion of a `p` does (`2 / 3` into an `n LENGTH 3` is
    `001`).

**Into an inline declaration**: the declared type of section 1, then moved by the conversion rules.

**Assignment operators.** `result += a.` (and `-=`, `*=`, `/=`) is `result = result + ( a ).`: the result field is an
operand and the target (`r TYPE p LENGTH 8 DECIMALS 2 VALUE '1.00'`, `r += 1 / 3` gives 1.33; `r TYPE i VALUE 1`,
`r += p 0.5` gives 2; `r /= 0` raises `CX_SY_ZERODIVIDE`, unless `r` is 0). The statements `ADD a TO r`,
`SUBTRACT a FROM r`, `MULTIPLY r BY a` and `DIVIDE r BY a` are the same as `r += a`, `r -= a`, `r *= a` and `r /= a`,
exceptions included.

**Other places an expression is calculated.** The rules hold wherever an arithmetic expression stands, with the
calculation type taken from the operands and from what the result goes into:

| Place | Data types involved besides the operands |
|---|---|
| `result = expression`, assignment operators, `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE` | the result field |
| `DATA(result) = expression` | none (section 1) |
| `CONV type( expression )` | `type` |
| `EXACT type( expression )` | none: always `decfloat34` (see "EXACT") |
| an embedded expression of a string template, `|{ expression }|` | none: `|{ i_7 / 2 }|` is `4`, `|{ c_7 / 2 }|` is `3.5` |
| an operand of a relational expression | the operands of the whole comparison, see [comparison.md](comparison.md) |
| the operand of `CASE` | none: the values after `WHEN` take no part, see [comparison.md](comparison.md), "CASE" |
| `DO expression TIMES` | `i`, as for a result field (`DO p_5 / p_2 TIMES` runs 3 passes, `DO i_7 / i_2 TIMES` 4) |

So an overflow raises the same exception in all of them: `|{ i_max + 1 }|` and `CONV i( i_max + 1 )` raise
`CX_SY_ARITHMETIC_OVERFLOW` as `r = i_max + 1` into an `i` does, and `ADD 1 TO r` with `r` at the largest `int8`
does too. A `p` result of an embedded expression is formatted as for a `string` target (`|{ p_7.00 / 3 }|` is
`2.33333333333333`); the other formatting of embedded expressions belongs to the string templates of the output
formatting table.

**The result field after an exception.** When the calculation raises an exception (`CX_SY_ARITHMETIC_OVERFLOW`,
`CX_SY_ZERODIVIDE`, `CX_SY_CONVERSION_NO_NUMBER`), the result field keeps its value: `r = i_max + 1` leaves `r` as it
was, and so do `r += 1`, `ADD 1 TO r` and `DIVIDE r BY 0`. When the result is calculated but does not fit the result
field (`CX_SY_CONVERSION_OVERFLOW`, and `CX_SY_ARITHMETIC_OVERFLOW` of a `p` calculation), an integer result field
can be left with a value: see [conversion.md](conversion.md), "The target after an exception". An `int8` result
keeps an `i` result field, unlike the conversion of an `int8` data object.

**EXACT.** `EXACT type( arithmetic expression )` is the lossless calculation (keyword documentation, *arith_exp -
Lossless Calculations*); `COMPUTE EXACT result = expression` is the same, also of a single operand, which is calculated
as `+ operand`. Only `+ - * /` and the functions `abs`, `sign`, `ceil`, `floor`, `trunc`, `frac`, `round`, `rescale`,
`nmax` and `nmin` are allowed, and an `f` anywhere in the expression or as the type is a syntax error.

- **The calculation type is `decfloat34`**, whatever the operands and `type` are: `EXACT int8( i_max + 1 )` is
  2147483648 and `EXACT i( i_max + 1 )` raises `CX_SY_CONVERSION_OVERFLOW`, not `CX_SY_ARITHMETIC_OVERFLOW`, as no
  `i` calculation takes place. Each operand is converted to `decfloat34` by the conversion rules, and each operation
  follows the rules of *Calculation type decfloat34*, scale included (`p8_2 2.50 * 1` is `2.50`, `1 / 4` is `0.25`).
- **The result goes into `type` as `EXACT type( d )` of a `decfloat34` data object `d`** holding it would put it
  ([exact.md](exact.md), "Suitable values for the target"). Into a text the number is right-aligned with its sign in
  front: `EXACT c3( 7 + 0 )` is `  7`, `EXACT c3( -7 + 0 )` ` -7`, `EXACT string( 1 / 4 )` `0.25`, `EXACT n4( 12 + 0 )`
  `0012`, while `EXACT c3( 1234 + 0 )` raises `CX_SY_CONVERSION_OVERFLOW` and `EXACT c3( 1 / 4 )`
  `CX_SY_CONVERSION_ROUNDING`, as the text would need `0.3`. Into `d` and `t` a number is a day or second count
  (`EXACT d( 7 + 0 )` is `00010108`).
- **A text operand that is no number** raises `CX_SY_CONVERSION_NO_NUMBER` when it is converted: `EXACT c3( + text )`
  with `abcdef` raises it, where the lossless assignment `EXACT c3( text )` raises `CX_SY_CONVERSION_DATA_LOSS`. A
  blank text is 0.
- **A rounding raises `CX_SY_CONVERSION_ROUNDING` last.** A rounding of an operand on its way into `decfloat34` (a text
  with 35 digits) or of an operation (an inexact quotient, a product of more than 34 digits) does not stop the
  calculation. Every other exception comes first: a later zero division (`1 / 3 / 0` raises `CX_SY_ZERODIVIDE`), an
  arithmetic overflow, or an overflow when the result goes into `type` (`EXACT i( 1 / 3 * decfloat34 1E40 )` raises
  `CX_SY_CONVERSION_OVERFLOW`, the same into `string` raises `CX_SY_CONVERSION_ROUNDING`). Only when nothing else is
  raised does the rounding raise, also when the result itself is exact (`0 / ( 1 / 3 )` and `1 / 3 * 3 * 0 + 1`
  raise it). The rounding of `round( )` and `rescale( )` is what they are called for and is not one.
- The result field keeps its value on every exception.

`EXACT p8_2( p 1 / 4 )` is 0.25, `EXACT p8_2( 1 / 8 )`, `EXACT i( 1 / 4 )` and `EXACT decfloat34( 1 / 3 )` raise
`CX_SY_CONVERSION_ROUNDING`, `EXACT i( 4 / 2 )` is 2. The cells are in `calculation_exact.tsv` (every kind of target
from operands of every kind, and which exception comes first) and in `calculation.tsv` and
`calculation_contexts.tsv` (the functions).

## Exceptions

| Exception | Raised by |
|---|---|
| `CX_SY_ARITHMETIC_OVERFLOW` | an interim result out of range in any calculation type; in `p`, also a result that does not fit its target; `0 ** negative` in `f`; `ipow` with a zero base and a negative exponent |
| `CX_SY_CONVERSION_OVERFLOW` | the move of an `i`, `int8`, `f` or `decfloat34` result into a target it does not fit |
| `CX_SY_ZERODIVIDE` | `/`, `DIV`, `MOD` and `/=` by zero with a dividend other than zero |
| `CX_SY_ARG_OUT_OF_DOMAIN` | `**` with a negative base and a non-integer exponent; `0 ** negative` in `decfloat34`; an argument of a floating point function outside its definition range (`sqrt`, `log`, `log10`, `asin`, `acos`) |
| `CX_SY_UNSUPPORTED_FUNCTION` | a trigonometric or hyperbolic function whose calculation type is `decfloat34` at run time |
| `CX_SY_CONVERSION_NO_NUMBER` | a text operand that is not a number by the rules of the calculation type |
| `CX_SY_CONVERSION_ROUNDING` | `EXACT` when a value would be rounded, after every other exception |
| `CX_SY_OPERATION_FAILURE` | an argument of `round( )` or `rescale( )` out of its range; a rescaled value of more than 34 digits |

## Open points

- Not covered yet: `COLLECT` (sums of numeric components), arithmetic expressions in relational expressions (their
  calculation type is also the comparison type and belongs with the comparison table), actual parameters of methods
  and function modules, and the numeric built-in functions `factorial` and `binomial`.
