# p arithmetic optimisation

A proposal (2026-12-07), built on 2026-12-09 with the static path (step 2.1 of milestone 2): how calculations of type
`p` become an order of magnitude faster without changing a single result. Every real program depends on `p`, so its
speed counts beyond the build time of the compiler. What was built, and where it differs from the proposal, is in
"As built" at the end. The rules stay those of [spec/calculation.md](spec/calculation.md), "Calculation
type p"; every cell of the rule tables keeps its expected value.

## What `p` needs

- **The stored value:** at most 31 digits with a fixed number of decimals (0 to 14). No byte layout is visible:
  `CASTING` and every other operation that shows the bytes of a field are refused at build time
  ([aot_for_abap.md](aot_for_abap.md), "Storage"), so packed BCD buys nothing.
- **An interim result:** a decimal floating point number of 31 significant digits, rounded half away from zero after
  every operation. Besides its value it has a number of decimals (`2.00 * '0.5'` is `1.0000` in a `string`), and a zero
  with more than 14 decimals counts as one without decimals in a further operation.
- **Escalation:** an interim result that needs more than 31 digits before the decimal point makes the whole
  expression calculate again with 63 significant digits; beyond 63 it raises `CX_SY_ARITHMETIC_OVERFLOW`.
- **`DIV` and `MOD`** work on the exact values; `EXACT` raises `CX_SY_CONVERSION_ROUNDING` on any rounding.

## Where the time goes now

The stored value is already compact: `Packed` (`runtime/go/abap/values.go`) is a sign and a 128-bit unsigned
integer. The cost is in the calculation. Each operation turns its operands into `decimal`
(`runtime/go/abap/decimal.go`), whose coefficient is a `*big.Int`, calculates on the heap and turns the result back.

Go microbenchmarks of the runtime (`BenchmarkPMultiply`, `BenchmarkPCalculate` in
`runtime/go/abap/decarith_bench_test.go`), for orientation:

| Operation | Time | Allocations |
|---|---:|---:|
| one multiplication, `2.00 * 2.00` | 318 ns | 4 |
| one multiplication, 31 digits | 1,213 ns | 17 |
| the statement `r = a * b` into `p LENGTH 16 DECIMALS 2` | 960–1,070 ns | 21–24 |
| the statement `r = a`, no operation | 519 ns | 14 |

For comparison, in a microbenchmark of the same kind, `i = i + 1` takes about 600 ns on the generic path today
(`abap.Compute` of an expression tree) and 2.5 ns as native Go with its overflow check, the code the static path
([compiler_roadmap.md](compiler_roadmap.md), "Decisions that stay") would write.

## The proposal

1. **An interim result as a value type, without allocation:** `{neg bool; exp int16; coef uint128}`. A coefficient
   of 31 digits fits 128 bits (10³¹ < 2¹⁰⁴).
   - Addition and subtraction align the exponents in 128 or 256 bits. Where the exponents differ by more than about
     40 digits, the smaller operand only decides the rounding (a sticky flag), and `EXACT`.
   - Multiplication: the product of two 31-digit coefficients has at most 62 digits and fits 256 bits
     (`math/bits.Mul64`); then rounded to 31 significant digits.
   - Division: the dividend scaled up to 62 digits, then a 256-by-128-bit division; the remainder decides the
     rounding and `EXACT`.
   - `DIV` and `MOD`: exact, in 256 bits.
   - The number of decimals of an interim result is `exp`, so the scale rules above (`1.0000`, the zeros with more
     than 14 decimals) carry over unchanged.
2. **The `big.Int` implementation stays, for 63 digits.** Escalation only happens when an interim result has more
   than 31 digits before the decimal point, which business code practically never does. Today's implementation
   already follows the specification and remains the reference.
3. **Exactness proved at build time**, with the static path. The compiler knows the digits and decimals of every
   operand: `p(8,2) + p(8,2)`, or an amount of 13 digits times a quantity of 3, can never reach 31 significant digits.
   Such a statement needs no rounding of interim results: a 128-bit addition or multiplication, the overflow check
   against the digits of the target and one rounding to its decimals. Typical currency code rounds only where it
   divides.

## What it might gain

Estimates, not measurements:

| Case | Expected time | Against about 1 µs today |
|---|---:|---:|
| exact by the types (3): addition, multiplication | a few ns | 100× and more |
| fast path (1): addition, multiplication | 20–50 ns | 20–50× |
| fast path (1): division | 50–100 ns | 10–20× |

The conversion into the result field comes on top of each.

## Correctness

The cells of `p` exist: `calculation.tsv`, `special_calculation.tsv` and the `p` cells of the conversion and
template tables. Each runs on the fast and on the slow implementation, and a random comparison of the two covers the
rounding edges: the 31st and 32nd digit, ties, exponents far apart, the switch to 63 digits, `EXACT`.

## As built (2026-12-09)

- **`abap.PInterim`** ([`runtime/go/abap/pinterim.go`](../runtime/go/abap/pinterim.go)) is an interim result: a
  coefficient of 128 bits, an exponent and a sign, and a `big.Int` coefficient only where a result of the second run
  needs more than 128 bits. Sums, products, quotients, `DIV`, `MOD` and the numeric functions calculate in 256 bits on
  the stack, with a 64-bit lane first for coefficients below 2^64, which covers most amounts and quantities. The
  generic path (`abap.Calculate`) and compiled code use the same functions, the methods of `abap.PCalc`.
- **The `big.Int` arithmetic stays** for the second run with 63 digits and, in the first run, for what 256 bits do not
  hold: operands whose exponents are more than 45 apart and a divisor of more than 64 bits. Instead of the sticky flag
  of the proposal such an operation goes through `big.Int` as a whole; it is rare, and the result is the reference's
  by construction.
- **Exactness proved at build time**, narrower than proposed: the compiler bounds the digits before the point of
  every interim result from the types of the operands (`p` by its length and decimals, an integer by its range, text
  by the 31 digits it can give; one digit more for a carry wherever an operation rounds; a quotient as a divisor has
  no bound). Where no interim result can need more than 31 digits before the point, no restart with 63 digits can
  happen, and the compiler calls the methods of `abap.P31` directly instead of `abap.CalculateP`, which saves the
  function value and the guard of the restart. The rounding of each operation to 31 significant digits stays, as it
  costs a comparison where nothing is rounded.
- **Correctness:** besides the cells, `TestPInterimAgainstBig` (`pinterim_test.go`) runs 300,000 random operand pairs
  through every operation, the functions and the moves into `p`, `i` and `int8`, on both implementations, and compares
  value, scale, sign, exception and restart. The operands are weighted towards the edges named above. A wrong rounding
  digit or a wrong scale of a product, planted on purpose, fails it at once.

Measured with the Go benchmarks of the runtime (`BenchmarkPStatic` and `BenchmarkPCalculate` in
`runtime/go/abap/decarith_bench_test.go`), into `p LENGTH 16 DECIMALS 2`, operands `p LENGTH 8 DECIMALS 2`; "before"
is the same statement on the `big.Int` arithmetic, on the same machine:

| Statement | Before | `abap.CalculateP` | `abap.P31` (proved) |
|---|---:|---:|---:|
| `r = a + b` | 889 ns, 22 allocations | 77 ns | 58 ns |
| `r = a * b` | 934 ns, 21 allocations | 76 ns | 56 ns |
| `r = a / 3` (exact) | 3,146 ns, 82 allocations | 119 ns | 101 ns |
| `r = a / 7` | | 273 ns | 252 ns |
| `r = a * 119 / 100` | | 251 ns | 229 ns |
| `r = a`, no operation | | 28 ns | 9 ns |

None of them allocates. On the generic path, `abap.Calculate` of `2.00 * 2.00` went from 925 ns and 21 allocations to
338 ns and 6, which are those of the expression tree. Where the time still goes: an inexact quotient divides in
hardware several times (the quotient to 32 digits, then the rounding), and the move into the result field rounds to
its decimals once more. `i = i + 1` takes about 2 ns for comparison.

## Integer calculations (2026-12-12)

A text or `p` result field makes the calculation type `p` even where every operand is an integer: in
`c10 = sy-index MOD 1000` only the target asks for `p`. There the compiler calculates in `int64` instead
(`integer_calculation` in `zabap2g_emit.clas.abap`) and moves the result with `abap.ResultIntPC`, `ResultIntPN`,
`ResultIntPString` or `ResultIntPP`, which give what the `p` result cells give for that integer, and write `c`, `n` and
`string` directly where it fits. The conditions make the value the same as in `p`, and so the result:

- every operand an `i`, `b` or `s` (with its type at build time) or a length (`strlen( )`, `lines( )`, ...);
- only `+`, `-`, `*`, `DIV`, `MOD`, `- x`, `abs`, `sign`, `ceil`, `floor`, `trunc`, `frac`, `nmax` and `nmin`: no
  `/`, whose interim results keep decimals, and no `ipow( )`, whose negative exponents give them;
- the bounds of the exactness proof above give at most 18 digits and no decimals, so no interim result can leave
  `int64`;
- no `*` for a `string`: a product has a scale (`7 * 3` is `21.0`), which only a `string` shows.

`TestIntegerCalculationMatchesP` (`int_text_test.go`) compares both routes for every operation and result field type,
exceptions included. In the Go benchmarks, `c10 = i MOD 1000` takes 41 ns and one allocation instead of 607 ns and 14.
The conversion of an integer into `c`, `n` and `string` (`abap.ConvIntC` and the others) writes the digits the same way,
36 ns instead of 316 ns.
