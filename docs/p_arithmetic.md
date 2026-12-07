# p arithmetic optimisation

A proposal (2026-12-07), not scheduled: how calculations of type `p` could become an order of magnitude faster
without changing a single result. The rules stay those of [spec/calculation.md](spec/calculation.md), "Calculation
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
([compiler_roadmap.md](compiler_roadmap.md), "Out of scope since 2026-12-04") would write.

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

## Place in the plan

Point 1 changes only the runtime, not the compiler, and does not compete with self-hosting; it waits for a decision
to take it up. Point 3 belongs to the static path and waits with it.
