# Compiler performance

Where the time of a build goes, timed with the end-to-end runs of the rule tables, which dominate `npm test`.

## How a rule table runs end to end

`test/cells` turns the cells of a rule table (`runtime/go/abap/testdata/*.tsv`) into reports of up to 2,000 cells
each (`CELLS_PER_PROGRAM` in `test/cells/runner.ts`). Every report goes through the whole build
(`src/build.ts`), then runs:

1. **abaplint**: `loadPackages`, the parse, the syntax check of layer 1, the checks of layer 2 and the scope pass
2. **dump**: `writeDump`, the dump of the world the compiler reads (docs/dump_format.md)
3. **ABAP compiler**: the compiler written in ABAP, run as its seed executable, lowers the dump and writes `main.go`
4. **go build** of `main.go` against the runtime module
5. **run**: the executable runs every cell and writes its data objects

Cells whose expected outcome is a refusal at compile time (`SYNTAX`, `SCOPE`) are not run end to end, so every
report is built once; a refusal fails the table (since 2026-12-09, see below). The programs of all tables share a pool
of at most 8 workers (`test/cells/pool.ts`), largest table first, so the wall clock of the
suite is roughly the summed work divided by the workers.

## Measurement (2026-12-08)

`calculation.tsv` and `comparison.tsv` together (65,125 cells, 34 programs, 47 builds), with the phases timed in
`build()` and `runCells()`: 84 s of wall clock on 8 workers, 592 s of work summed over the workers.

| Phase | Total | Share | Per build or program |
|---|---|---|---|
| ABAP compiler | 269 s | 45% | 7.9 s on average, 12.0 s at most, for about 2.6 MB of Go (3.5 MB at most) |
| abaplint | 144 s | 24% | 3.1 s on average, 5.3 s at most; 47 builds for 34 programs |
| go build | 78 s | 13% | 2.3 s on average, 3.4 s at most |
| run | 60 s | 10% | 1.8 s on average, 8.9 s at most |
| dump | 41 s | 7% | 1.2 s on average, 2.1 s at most |

Running the native programs is a tenth of the work. Most of it is the build.

## Findings

- **The ABAP compiler is the largest cost.** About 8 s to lower a report of 2,000 cells and write its Go code
  is slow for native code. See the profile below.
- **Refused cells rebuilt the whole report.** The 13 extra builds repeated abaplint and the ABAP compiler for all
  cells of their report, not only for the ones refused. Since 2026-12-09 the cells that expect `SYNTAX` or `SCOPE`
  are not built, and a report is built once: 188 builds instead of 225 for all tables. The wall clock did not
  change measurably (385 s before, 417 s after, on 4 workers; runs of the same code vary by about 30 s). Most
  extra builds were refused by abaplint before the dump, about 3 s each, so they were cheap.
- **Every program pays fixed costs**: `go build` (2.3 s, the runtime package cached) and starting the executable.

## Profile of the ABAP compiler (2026-12-08)

A CPU profile (`runtime/pprof`) of the seed on the dump of the largest report of `calculation.tsv`: 2,000 cells,
166,000 tokens, 418,000 nodes (the built-in library is under 1% of them), 3.3 MB of Go written. It takes 5.5 s alone
on an idle machine, with 11 s of CPU: the collector runs beside it on other cores.

| Part | CPU | Share of the compiler's own 5.0 s |
|---|---|---|
| `zabap2g_dump=>read` | 2.0 s | 40%, of it `read_nodes` 1.5 s: splitting and checking 23 MB of TSV |
| `zabap2g_lower=>report` | 2.2 s | 44%, most of it `lower_move` / `lower_assign` (1.4 s) |
| `zabap2g_emit=>go` | 0.6 s | 11% |

No single method stands out. The time is spread over the runtime's generic operations, and behind most of them is
one cause: **the value model**. A structure is `abap.Struct`, a `[]any`, so every component of every row is boxed in an
interface, a separate allocation for the collector to scan.

- **The garbage collector is half of the CPU** (`gcBgMarkWorker` 4.2 s, `mallocgc` 1.5 s of 11 s). On an idle machine
  it runs on spare cores and costs little wall clock: `GOGC=400` gives 5.5 s → 4.9 s, `GOGC=off` is slower. With
  8 workers of the suite running at once there are no spare cores. The collector's work then counts in full, which
  likely explains most of the gap between 7.9 s in the suite (average) and 5.5 s alone.
- **Copies and initial values**: `CopyStruct` / `copyValue` (1.2 s) for every `READ TABLE … INTO` of a row of the
  IR or the dump, `Initial` / `initialStruct` (0.7 s) for every declared structure, each allocating every component.
- **Dynamic operations**: `MustCompare`, `Compute`, `operand.eval` dispatch on the type at run time (about 1 s
  together), where the types are known statically.
- **The dump as text**: writing it (1.2 s in TypeScript) and reading it back (2.0 s) costs 3.2 s per build. That is
  as much as abaplint.

The program a report is built into uses the same value model, so whatever is fixed there makes the cells and
every compiled program faster, not only the compiler.

## Allocation profile of the ABAP compiler (2026-12-09)

The allocations (`pprof` `allocs`, sampled every 64 KB) of the seed on the dump of the largest report of
`calculation.tsv` (19 MB of `nodes.tsv`, 6.7 s in a run of the table on 4 workers): 63 million objects, 2.95 GB in
all. The collector's work follows the number of objects and the
bytes it has to scan, so these two columns say where the other half of the CPU comes from:

| Source | Objects | Bytes |
|---|---|---|
| copies of structures and tables (`copyValue`, `CopyStruct`, `CopyTable`) | 19% | 30% |
| of them `READ TABLE … INDEX … INTO` (`TableReadIndex`) | 12% | |
| initial values (`Initial`, `initialStruct`) | 12% | 17% |
| arithmetic (`Calculate`: the expression tree, its operands, the result) | 23% | 13% |
| of it a `big.Int` per integer result (`fromInteger` → `decimalFromInt64`) | 15% | 8% |
| `SPLIT … INTO TABLE` (a boxed `string` per row) | 11% | 9% |
| the rest: the dump reader's own work, text conversion, `Convert` | 34% | 32% |

- **Structures**: about a third of the objects and half of the bytes are copies and initial values of `[]any`
  structures. Most copies are rows read with `READ TABLE … INTO`, which `ASSIGNING` would not copy.
- **A `big.Int` for every integer result.** `fromInteger` builds the decimal of the value before it looks at the
  target type, also for an `i` result that goes into an `i`, which never uses it. That is 15% of all objects. It is a
  fix of the generic path and changes no value.
- **The expression trees** of `abap.Calculate` (`Operand`, `Binary`, `evaluate`), built and walked on every run of an
  arithmetic expression, are what is left of the arithmetic after that fix: about 8% of the objects.
- **`SPLIT … INTO TABLE`** boxes every row of a table of `string` in an interface, as every table row is an `any`
  today.

**How it was taken.** A copy of `compiler/seed` whose `main` sets `runtime.MemProfileRate`, copies the dump folder it
runs in, runs the compiler and writes the `allocs` profile, built into `build/seed/abap2go_seed.exe` in place of the
seed for one run of `CELLS_TABLES=calculation.tsv` and put back afterwards; then `go tool pprof -sample_index=
alloc_objects` (and `alloc_space`) with `-top` and `-peek` on the largest report's profile. The CPU profile above
was taken the same way with `pprof.StartCPUProfile`.

## What follows: the static path (2026-12-09)

The profiles answer what the build time is made of, and most of it is what the static path removes. It was out of
scope since 2026-12-04 only so that the compiler written in ABAP could start sooner; with the compiler self-hosted it
is taken up as step 2 of milestone 2 ([compiler_roadmap.md](compiler_roadmap.md), [aot_for_abap.md](aot_for_abap.md),
"Static operands" and "Typed structures in compiled code"). The compiler is compiled by itself, so every part makes
the ABAP compiler faster, the largest phase, and the programs of the cells with it.

| Source in the profiles | What removes it |
|---|---|
| the expression trees of `abap.Calculate`, the dispatch of `Convert` and `Compare` (about 1 s of CPU, 8% of the objects after the `fromInteger` fix) | elementary static operands: cells called directly, calculation and comparison types fixed at build time, native `i`, `int8` and `f` arithmetic (step 2.1) |
| a `big.Int` per integer result (15% of the objects) | for compiled code, step 2.1; for the generic path, which the Go runners keep, the `fromInteger` fix |
| copies and initial values of `[]any` structures (31% of the objects, 47% of the bytes), every table row boxed | typed structures: a Go struct per structured type, tables of Go rows (step 2.2) |
| rows copied by `READ TABLE … INTO` (12% of the objects) | `ASSIGNING` in the compiler's own ABAP, once field symbols compile (step 5) |
| reading the dump (40% of the compiler's own CPU) | a faster reader; not part of the static path |

Each part is measured with the two tables of *Measurement* before the next starts.

## Measurement after step 2.1 (2026-12-10)

The two tables of *Measurement* (65,125 cells, 33 programs, each built once), on 8 workers. The baseline is the last
commit before step 2.1 (f67131c), and step 2.1 is measured at bf09c13 (46d32f4 plus a commit that only adds refusals). Both were timed on the same machine with the
same phase timers, three runs each and the two alternating, the Go build cache warm. The first run of the baseline
built its runtime package cold. It is left out.

| Phase | Before step 2.1 | After step 2.1 | Per build or program, before → after |
|---|---|---|---|
| ABAP compiler | 222 s | 171 s | 6.7 s → 5.2 s on average, 10 s → 8 s at most |
| abaplint | 100 s | 111 s | 3.0 s → 3.4 s |
| go build | 72 s | 74 s | 2.2 s → 2.2 s, for about 2.7 MB of Go in both |
| run | 64–84 s | 59–65 s | 1.9–2.5 s → 1.8–2.0 s on average, 10–11 s → 4–6 s at most |
| dump | 38 s | 39 s | 1.2 s → 1.2 s |
| **work** | 495–517 s | 453–461 s | |
| **wall clock** | 67–72 s | 62–63 s | |

The ABAP compiler alone, on the dump of the largest report of `calculation.tsv` (19 MB of `nodes.tsv`, the report of
the profiles above), on an idle machine:

| | Before step 2.1 | After step 2.1 |
|---|---|---|
| wall clock | 4.8 s | 2.7 s (−44%) |
| CPU, the collector included | 7.7 s | 4.9 s (−37%) |
| peak working set | about 510 MB | about 450 MB |

- **The compiler is the phase that gains.** It compiles itself, so its own arithmetic, conversions and comparisons
  take the static path too. Alone it is almost twice as fast. In the suite the gain is a quarter, because its
  8 workers share the cores with abaplint and `go build`, and these did not change.
- **The programs of the cells run faster at the top end.** The slowest program fell from about 10 s to about 5 s. The
  sum over all programs moved less than runs of the same code vary.
- **The rest is unchanged**, within the noise: abaplint, the dump and `go build`, whose Go is slightly larger
  (direct calls in place of expression trees). Wall clock and work are now dominated by what step 2.1 does not
  touch: abaplint and the dump are 30% of the work, `go build` 16%.
- What step 2.1 left in the compiler is the value model (step 2.2) and the dump reader. Reading the dump was 2.0 s
  of the 5.0 s profiled on 2026-12-08, so it is now likely the larger share of the 2.7 s.

**How it was taken.** Temporary timers around the phases of `build()` and the run in `runCells()`, appending a line
per phase to a log, applied to both commits and removed afterwards. The baseline ran in a worktree of its own sharing
`node_modules`, and the dump writer is the same in both commits. `CELLS_JOBS=8 CELLS_TABLES=calculation.tsv,
comparison.tsv`. The compiler alone: both seeds run on copies of the same dump folder, five and three times in
turns.

## Next

- [x] a CPU profile of the seed (`pprof`) on the dump of one large report, to find what the ABAP compiler spends its
      time on
- [x] the static path for elementary operands (milestone 2, step 2.1), measured 2026-12-10 (see above)
- [ ] typed structures in compiled code (milestone 2, step 2.2)
- [ ] no copy where a row is only read: `ASSIGNING` / `REFERENCE INTO` in the compiler's own ABAP where it reads the
      IR, once field symbols compile
- [ ] a faster dump reader, or a dump that is cheaper to read than TSV
- [x] fewer rebuilds: cells expected to be refused at compile time are not built, every report is built once
- [x] an allocation profile of the seed, to see what the collector's half of the CPU is made of
- [ ] `fromInteger` without a `big.Int` where the target does not need the decimal (15% of the objects)
- [ ] measure again after each change, with the same two tables

To check a change quickly, `CELLS_TABLES=<table>,<table>` runs only the given tables and `CELLS_MATCH=<regex>` only
the matching lines of them.
