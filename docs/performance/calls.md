# The cost of a call

Measured 2026-12-30 for milestone 3, on an AMD Ryzen 7 7735HS with Go 1.27.2. A generated report has a subroutine for each case, which
repeats its call 1,000 times. The times are for one call, without the loop, medians of five runs or more. No method is inlined, unless a
row says so.

## Elementary parameters

| Call | Time |
|---|---|
| `i` by reference, by value, `EXPORTING`, `CHANGING` | 1–3 ns; about 0–2 ns where Go inlines the method |
| four parameters of type `i`, added up with overflow checks | 3–4 ns |
| `string` in and out | 1–2 ns |
| an instance method; a method through an interface with two classes | 2–4 ns |
| `PERFORM` with two parameters | 2–3 ns |
| a result or a local variable of type `c`, `n`, `d` or `t` | 3–4 ns |
| the same of type `x` | 2 ns; less than 1 ns where Go inlines the method |

## Structures

The wide structure has 500 fields, as wide database tables have (mostly `c`, some `n`, `d`, `p` and `i`), 7,992 bytes in Go. The narrow one
is its first 10 fields. Where a method has the structure for itself, it passes it on to another method, so that Go cannot leave
the copy out.

| Case | 10 fields | 500 fields |
|---|---|---|
| passed by reference | 1–2 ns | 2 ns |
| passed by value, only read | 2 ns | 2 ns: no copy is made |
| passed by value and changed | 6 ns | 130–180 ns |
| returned | 13 ns | 350–460 ns |
| `EXPORTING`, cleared and filled | 10 ns | 220–300 ns |
| a local work area | 11 ns | 300–400 ns |
| a component of a static attribute | 2–3 ns | 2–4 ns |
| a local copy of a static attribute | 6–8 ns | 120–150 ns |
| a data reference to a local work area returned | 110 ns, 2 allocations | 3 µs, 2 allocations, 8 KB |
| for comparison: one assignment of the structure | 10 ns | 115–140 ns |

## Findings

- **By reference costs the same at any width**, and so does by value where the procedure only reads the parameter.
- **Initial values of flat text were the most expensive part of a call.** The runtime built that of a `c`, `n`, `d` or `t` anew each time, 80–110 ns
  and 3 allocations for a result or a local variable, about 50 ns for an `x`. Since 2026-12-30 they are parts of one shared text.
- **A structure that is overwritten at once gets no initial value first** (2026-12-30): a parameter passed by value and changed, `DATA w
  TYPE t. w = …` and a `RETURNING` parameter assigned in the first statement. With 500 fields that was 440 ns instead of 130–180 ns.
- **Static attributes stay behind one pointer per class.** The alternative, embedding them in the session, was written by hand and takes the
  same time (2–3 ns, for an `i` and for the wide structure).
- **The checks of 2026-12-30 cost ordinary calls nothing measurable**: the locks of read-only data objects and the end of references to
  local data. A procedure that such a reference can leave has one allocation more, about 30 ns.

## Build time

The compiler from the start of the milestone (2026-12-23) and the one of 2026-12-30 with the changes above, both on the source of the
compiler as it was at the start, with the same abaplint, in turns, medians:

| Phase | Start | Now | |
|---|---|---|---|
| abaplint and the dump | 10.3 s | 9.8 s | −5% |
| the ABAP compiler | 3.50 s | 3.56 s | +2% |
| `go build` | 8.8 s | 9.2 s | +4% |
| together | 22.6 s | 22.6 s | |

Runs of the same version vary by 5 to 10%, so the differences are at the limit of what can be told apart. The Go written for the same source is as large
as before (2.0 MB).
