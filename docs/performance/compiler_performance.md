# Compiler performance

Where the time of a build goes, timed with end-to-end runs of large sets of small test cases (the cells below), which are not part
of this repository.

## How the cells run end to end

A runner turns the cells, calculations, comparisons and the like, into reports of up to 2,000 cells each. Every report goes through the whole build
(`src/build.ts`), then runs:

1. **abaplint**: `loadPackages`, the parse, the syntax check of layer 1, the checks of layer 2 and the scope pass
2. **dump**: `writeDump`, the dump of the world the compiler reads (docs/dump_format.md)
3. **ABAP compiler**: the compiler written in ABAP, run as its seed executable, lowers the dump and writes `main.go`
4. **go build** of `main.go` against the runtime module
5. **run**: the executable runs every cell and writes its data objects

Cells whose expected outcome is a refusal at compile time (`SYNTAX`, `SCOPE`) are not run end to end, so every
report is built once; a refusal fails the table (since 2026-12-09, see below). The programs of all tables share a pool
of at most 8 workers, largest table first, so the wall clock of the
suite is roughly the summed work divided by the workers.

## Measurement (2026-12-08)

The calculations and the comparisons together (65,125 cells, 34 programs, 47 builds), with the phases timed in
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

A CPU profile (`runtime/pprof`) of the seed on the dump of the largest report of the calculations: 2,000 cells,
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
the calculations (19 MB of `nodes.tsv`, 6.7 s in a run of the table on 4 workers): 63 million objects, 2.95 GB in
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
seed for one run of the calculations and put back afterwards; then `go tool pprof -sample_index=
alloc_objects` (and `alloc_space`) with `-top` and `-peek` on the largest report's profile. The CPU profile above
was taken the same way with `pprof.StartCPUProfile`.

## What follows: the static path (2026-12-09)

The profiles answer what the build time is made of, and most of it is what the static path removes. It was out of
scope since 2026-12-04 only so that the compiler written in ABAP could start sooner; with the compiler self-hosted it
is taken up as step 2 of milestone 2 ([aot_for_abap.md](../aot_for_abap.md),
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

The ABAP compiler alone, on the dump of the largest report of the calculations (19 MB of `nodes.tsv`, the report of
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
`node_modules`, and the dump writer is the same in both commits. The compiler alone: both seeds run on copies of the same dump folder, five and three times in
turns.

## Measurement after step 2.2 (2026-12-10)

Typed structures: a Go struct per structured type and tables of Go rows in compiled code
([aot_for_abap.md](../aot_for_abap.md), "Typed structures in compiled code", as built). The baseline is 7141d13, step 2.1
with its measurement; step 2.2 is that commit with the change applied. Both were timed as after step
2.1: the same phase timers, the two trees run in turns,

The cells of these two tables have no structures or tables, so both compilers write the same Go for them (checked
byte by byte on the report below), and `go build` and the programs do the same work. What changes is the ABAP
compiler, which compiles itself: its own structures and tables, the IR and the dump among them, are now Go structs.

The ABAP compiler alone, on the dump of the largest report of the two tables (25 MB of `nodes.tsv`, 3.5 MB of Go
written), on an idle machine, three runs each in turns (five more runs without CPU times agree):

| | Before step 2.2 | After step 2.2 |
|---|---|---|
| wall clock | 3.6 s | 1.4 s (−61%) |
| CPU, the collector included | 5.8–6.6 s | 1.4–1.7 s (−75%) |
| peak working set | 590–710 MB | 300–350 MB |

The suite, three runs each in turns. The machine was busier than in the measurement after step 2.1 (abaplint took
7–8 s per build here against 3.4 s there), so only the comparison within this table holds, not the comparison with
the earlier one:

| Phase | Before step 2.2 | After step 2.2 | Per build or program, before → after |
|---|---|---|---|
| ABAP compiler | 325–379 s | 149–175 s | 9.8–11.5 s → 4.5–5.3 s on average, 13–17 s → 7.5–9 s at most |
| abaplint | 237–260 s | 232–275 s | unchanged |
| go build | 109–124 s | 112–126 s | unchanged |
| run | 93–115 s | 85–107 s | 2.8–3.5 s → 2.6–3.2 s on average, 13–15 s → 6.5–9 s at most |
| dump | 81–91 s | 80–99 s | unchanged |
| **work** | 846–968 s | 657–772 s | |
| **wall clock** | 113–131 s | 93–107 s | |

An earlier pair of runs, taken while the machine was quieter, agrees: the compiler 198 s before, 85–95 s after.

- **The compiler is again the phase that gains: it takes half the time in the suite and 40% alone.** The CPU it
  spends falls by three quarters. Most of what is left of the collector's work went with the boxed components and the
  copies of `[]any` structures, as the allocation profile of 2026-12-09 predicted.
- **The compiler is no longer the largest phase.** abaplint now takes more time in the suite than the compiler, and the
  dump and `go build` together about as much. Together with the dump reader inside the compiler, they are what is
  left.
- **The programs run the same code.** The slowest program in each run is faster, likely because fewer cores are busy
  with compilers at the same time. The sum over all programs moves less than runs of the same code vary.

**How it was taken.** As after step 2.1. The baseline ran in a worktree of its own sharing `node_modules`. Its first
run built the runtime package cold and is left out, and so is a pair of runs during which every phase of both trees
took about twice as long. The compiler alone: both seeds on copies of the same dump folder, in turns, the Go they wrote
compared.

## Measurement after step 2.3 (2026-12-10)

The value model. The baseline is 393e34b, step 2.2. Only the
ABAP compiler alone was timed: the cells of the calculation and comparison tables have no structures or tables, and
what step 2.3 changes in compiled code is how tables and structures are held, which the compiler's own source uses
throughout. Both seeds compiled the compiler's own source (12 MB of `nodes.tsv`, 0.8 MB of Go written) from copies of
the same dump, five runs each in turns; the Go they write differs only in the moves and `CLEAR` of structures and
tables.

Two forms of compiled tables were measured:

| | Before step 2.3 | Row cells for every table | Rows next to each other (as built) |
|---|---|---|---|
| wall clock | 1.06–1.22 s | 1.40–1.67 s (about +30%) | 1.12–1.34 s, median 1.14 s |
| CPU, the collector included | 1.17–1.32 s | 2.4 s before two fixes | 1.24–1.35 s |

- **Row cells for every table cost a third.** With each row an object of its own (`[]*RowOf[R]`, allocated in blocks
  of up to 64), the collector's scanning took a third of the CPU. Dropping the cell's pointer to its table and an
  intermediate slice in `SPLIT … INTO TABLE` brought it from about +60% to about +30%; what was left is the
  representation itself. The compiler has many small tables that live briefly, so it pays more than most programs
  would, but every program would pay.
- **So only the table types whose rows are pointed at get row cells** (decided 2026-12-10, withdrawn 2026-12-11:
  `LOOP AT … ASSIGNING` points at the rows of almost every table; see "The forms of a compiled table"). As built,
  step 2.3 keeps the rows of compiled tables next to each other and only writes moves and `CLEAR` into the existing
  storage: the compiler takes the time it took, within the variation of the runs.

**How it was taken.** As after step 2.2, the compiler alone: the baseline seed built in a worktree of 393e34b, the
new seed from this tree, each on its own copy of one dump of `compiler/`, in turns; the CPU from `pprof` profiles of
both, three each.

## The forms of a compiled table (2026-12-11)

The candidates, measured before step 4 builds the hashed
primary key on one of them. Each was built behind the methods of `abap.TableOf`, so the compiler and the Go it writes
stay the same: every variant compiles the compiler's own source into the seed, byte for byte, and passes the tests
of the runtime package.

**On the compiler** (its own source, 16 MB of dump; the compiler has many small tables, read by index, appended to,
moved and cleared, and no field symbols yet). Nine runs each, in turns:

| Form | Wall clock, median | CPU, median | Peak working set |
|---|---|---|---|
| rows next to each other (as built) | 1.79 s | 1.77 s | 165–195 MB |
| the same, rows numbered from the first handle on | 1.82 s (+2%) | 1.88 s | 160–194 MB |
| the same, every row numbered | 2.00 s (+12%) | 2.22 s | 160–192 MB |
| slots, blocks of 8, 16, 32, … | 2.10 s (+17%) | 2.33 s | 194–200 MB |

A second round, on a busier machine, gave the same order (+3%, +15%, +18%); slots in blocks of 8 and then 128 each,
cheaper to address, came out the same as the doubling blocks. The profile of slots puts the difference in the address
of a row, worked out on every access by index (6% of the CPU on its own), and in the collector's scanning of the
blocks.

**What the compiler does not do yet** (Go benchmarks of the forms alone, rows of 200 bytes, 10,000 rows):

| Operation | Rows next to each other | Handle | Slots |
|---|---|---|---|
| `LOOP AT … ASSIGNING`, two fields of each row written | 17 µs, a proven loop's plain pointer | 49 µs | 45–49 µs |
| `LOOP AT … INTO`, for comparison | 48 µs | | |
| `SORT`, 10,000 rows | 8.8 ms sorting the rows, 3.4–4.1 ms by a permutation | | 3.7–4.2 ms |
| `SORT`, 100,000 rows | 148 ms sorting the rows, 98–107 ms by a permutation | | 112–120 ms |
| `DELETE` of the current row on every other pass of a `LOOP` | 255–275 ms | | 1.3 ms |
| a reference kept while a row is inserted in front, then used | | 138 µs | 0.6 µs |
| hashed: `DELETE TABLE … WITH TABLE KEY` and the row inserted again | 297 µs, the map's positions moved up | | 0.83 µs |

- **On the compiler's own work, rows next to each other win**: numbered only once a handle points in, they cost what
  they cost today; slots cost about a sixth more.
- **A field symbol costs as much as a copy unless the loop is proven**: the handle and slots both take about what
  `INTO` takes for a row of 200 bytes, three times the plain pointer.
- **`SORT` by a permutation is as fast as slots**, and twice as fast as sorting wide rows themselves.
- **Where rows go and references are kept, slots win by two orders of magnitude**: a delete moves 4 bytes per row
  behind it instead of the row, a kept reference needs no lookup, and a hash index points at a slot that no delete
  moves. Rows next to each other would need their own answers there: tombstones for hashed tables and deletes in a
  loop, an index from numbers to positions for the handle.

**At a million rows** (the same row of 200 bytes, a string key among its fields; 1,000,000 rows; three counts each;
"cells" is one heap object per row, the form open-steamgate gives a table whose rows a field symbol points at):

| Operation | Rows next to each other | Slots, doubling blocks | Slots, blocks of 1024 | Cells |
|---|---|---|---|---|
| `APPEND` of all rows into an empty table | 190–230 ms, 1.15 GB allocated | 47–50 ms, 231 MB | 41–45 ms, 221 MB | 67–73 ms, 237 MB in 1,000,000 objects |
| a full collection with the table alive | 9.3–10.1 ms | 8.9–9.2 ms | 6.8–7.9 ms | 17.1–17.6 ms |
| `LOOP AT … ASSIGNING`, two fields written, proven loop | 9.2–9.5 ms | 11.8–11.9 ms | 13.7–14.1 ms | 8.4–8.5 ms |
| the same, not proven (handle; slot with generation) | 15.1–15.2 ms | 16.5–16.9 ms | 16.4–17.1 ms | |
| `LOOP AT … INTO`, for comparison | 10.4–10.7 ms | | | |
| `READ TABLE … INDEX`, 1,000,000 random indexes | 12.0–12.1 ms | 40–46 ms | 35–36 ms | 15.7–16.2 ms |
| `SORT` by the string key | 2.23–2.27 s sorting the rows, 1.42–1.46 s by a permutation | 1.55–1.56 s | 1.39–1.42 s | 1.26–1.28 s |
| `DELETE` of one row in the middle | 6.7 ms | 0.17–0.19 ms | | 0.34–0.37 ms |
| a reference kept while a row is inserted in front, then used | 0.31 ms (handle) | 1.4 ns | | |
| hashed: delete by key and insert again | 160–162 ms | 0.31–0.32 ms | | |

- **At this size the advantage of rows next to each other shrinks and its costs grow.** A proven loop is 20% faster
  than one over slots, but building the table is four times slower and allocates five times the memory, as every
  growth of the array copies all rows; a delete in the middle is 40 times slower, a hashed delete 500 times.
- **The weak point of slots is reading by index in random order**, three times the time of rows next to each other
  and twice that of cells, with fixed blocks as with doubling ones; the cause is not profiled yet. Binary search on a
  sorted key reads in that pattern too.
- **Cells do better at this size than on the compiler's small tables**, apart from the collector, which takes twice
  as long with the table alive.

**Slots in the identity order** (2026-12-11): while nothing has deleted, inserted in the middle or sorted, row i is
slot i and the table has no order slice; the first such change builds it. The rows lie in dense blocks of 8, 16, …
512 rows, then 1024 each, the generations of the slots in blocks of their own beside them.

| At a million rows | Rows next to each other | Slots, identity order |
|---|---|---|
| `APPEND` of all rows | 183–207 ms, 1.15 GB allocated | 40–41 ms, 196 MB |
| a full collection with the table alive | 7.6–8.2 ms | 8.7–9.9 ms |
| `READ TABLE … INDEX`, random | 12.2–12.4 ms | 18.1–19.1 ms |
| `LOOP AT … ASSIGNING`, proven loop | 9.2–9.5 ms | 8.4–8.7 ms |
| the same, not proven (generation checked) | 15.1–15.2 ms (handle) | 16.8–17.1 ms |

On the compiler, ten runs each in turns (medians): rows next to each other 1.81–1.83 s; numbered from the first
handle on 1.84–1.88 s; slots 2.11–2.14 s; slots in the identity order 2.09 s with rows and generations in one slot,
2.23 s with them in blocks of their own; the identity order takes the least memory (142–160 MB at the peak, against
164–204 MB). The profile puts the cost in the compiler's many small tables of `int32`, created, moved and dropped
all the time: each new block of slots is two allocations (rows and generations) where a slice is one, a move copies
block by block, and `ReadIndex` and `At` of a structured row are too large for Go to inline, which it does for the
slice.

- **The identity order closes the gap on large tables**: random reads 1.5 times those of rows next to each other
  instead of 3 to 4 times, a proven loop as fast, building five times faster with a sixth of the memory allocated.
- **On small tables that nothing points into, slots still cost 15–20%**, in allocations and calls rather than in
  reading rows.

**A paged order** (2026-12-11). With one flat slice as the order, a delete or an insert in the middle of a million
rows moves the slot numbers behind it, 0.2 ms each. A paged order keeps the slot numbers in pages of up to 2048 (a
full page splits into two of 1024, an empty one goes) with the first row index of each page beside them; a change
moves at most one page and then the starts of the pages behind it. A table stays in the identity order until its
first such change, which builds the pages. A hashed table needs no order by position, as nothing reads it by index:
its order is the slots in the order they came in, a delete leaves a gap that a `LOOP` skips, every slot knows its
place in the order, and the order is compacted once half of it is gaps.

| At a million rows | Slots, flat order | Slots, paged order |
|---|---|---|
| `DELETE` of one row in the middle | 0.17–0.19 ms | 0.75–0.79 µs |
| `INSERT` at index 1 | (a move of the whole order) | 0.97–1.01 µs |
| `DELETE` of every other row inside a `LOOP` (500,000 deletes) | quadratic | 180–186 ms |
| the first change of a table in the identity order (the pages built) | | 2.3–2.4 ms, once |
| `READ TABLE … INDEX`, random | 35–46 ms | 82–84 ms with a directory of the pages per 1024 rows (145 ms without) |
| `LOOP AT … ASSIGNING`, proven loop | 11.8–14.1 ms | 12.4–12.6 ms |
| `SORT` by the string key | 1.39–1.56 s | 1.45–1.48 s, the pages built again |
| hashed: read, delete and insert by key | 0.31 ms | 0.75–0.81 µs |

The identity order keeps its numbers for a table that nothing deletes from or inserts into in the middle: reading at
random 18 ms, building 40 ms.

**`SORT` by the keys copied out** (2026-12-11). Every `SORT` above compares rows where they lie, two random reads per
comparison, and `slices.SortStableFunc` makes n log² n comparisons. Copying the key of each row out with its position
and sorting those pairs with Go's unstable sort, the position breaking ties (so the result is stable), at a million
rows with a string key:

| Form | Comparing the rows | By the keys copied out |
|---|---|---|
| slots | 1.39–1.56 s stable, 0.94–1.02 s unstable | 0.35–0.40 s |
| rows next to each other | 2.23–2.27 s moving the rows, 1.42–1.46 s by a permutation | 0.42–0.51 s, each row moved once |

Most of the time went into reading rows at random, not into the number of comparisons: the unstable sort comparing
rows still takes a second.

**How it was taken.** The seed of a15dc8d, built against a copy of the runtime per form with only `TableOf` changed;
each on its own copy of one dump of `compiler/`, in turns, ten rounds with the first left out; the CPU and the
working set from the process, the profile from `pprof`, three runs each. The benchmarks: `go test -bench`, three
counts of 2 s each, the forms written out on their own with the operations as the runtime would do them.

## Sorted tables that grow out of order (2026-12-18)

Milestone 2, step 11. A sorted table of rows next to each other moves every row behind an `INSERT … INTO TABLE`, so
filling one in random order is quadratic. The step proposed slots for such types; measured first, slots lost
everywhere else, so a third form came instead: rows next to each other in pages (`abap.PagedTableOf`).

**A search that allocated.** `TableOf.lowerBound` handed `slices.BinarySearchFunc` a function that took each row by
value and passed its address on, so every comparison copied a row to the heap: reading 1,000,000 rows by the key
allocated 1.3 GB in 21 million objects. Comparing the rows where they lie, the same reads allocate nothing and take
0.41–0.57 s instead of 1.3 s; at 20,000 rows 2.3 ms instead of 18 ms. Every `READ TABLE … WITH TABLE KEY` and
`INSERT … INTO TABLE` of a sorted table gains from it. `insertBlock` sorted the block the same way, in both forms; it
sorts the positions of the rows now.

**The three forms** (Go benchmarks, `sorted_form_bench_test.go`; a sorted table with a unique key of `i`, rows of
`i`, `c(20)`, `string` and `p`, 64 bytes; filled by single inserts, then read in key order by `LOOP AT … INTO` and in
random order by `READ TABLE … WITH TABLE KEY`, the table filled out of order; medians of three counts):

| Rows | Operation | Rows next to each other | Slots | Rows in pages |
|---|---|---|---|---|
| 100 | filled in key order | 0.016 ms | 0.026 ms | 0.012 ms |
| 100 | filled in random order | 0.019 ms | 0.032 ms | 0.015 ms |
| 20,000 | filled in key order | 4.1 ms | 4.7 ms | 2.1 ms |
| 20,000 | filled in random order | 91 ms | 8.6 ms | 4.7 ms |
| 20,000 | `LOOP AT` | 0.21 ms | 0.52 ms | 0.22 ms |
| 20,000 | `READ TABLE` by the key, every row | 2.3 ms | 5.4 ms | 2.5 ms |
| 1,000,000 | filled in key order | 138 ms, 398 MB allocated | 198 ms, 260 MB | 77 ms, 139 MB |
| 1,000,000 | filled in random order | quadratic, minutes | 2.3 s | 0.77 s |
| 1,000,000 | `LOOP AT` | 10.7 ms | 84 ms | 14.1 ms |
| 1,000,000 | `READ TABLE` by the key, every row | 0.41 s | 1.12 s | 0.52 s |

A table of `string` keyed by the row gives the same order (filled in random order at 20,000 rows: 24 ms, 8.9 ms,
5.2 ms; `LOOP AT` at a million rows: 2.8 ms, 57 ms, 4.6 ms).

- **Slots lose everywhere but filling out of order**, and on small tables there too: a table of slots filled at random
  has its rows in the order they came, so reading in the order of the key jumps through memory (`LOOP AT` 8 times
  slower at a million rows).
- **Rows in pages win both fills**, also in key order, where no growing slice is copied again and again, and stay
  within 5–30% of one slice when reading. A loop reads on in the page of its last row without a search.
- **On the compiler**, whose own sorted tables take single inserts by the key (11 table types get pages): the seed
  built with pages compiles the compiler's source in 3.34 s, without them in 3.39 s (medians of 20 runs in turns, the
  same runtime otherwise). No difference beyond the noise.

## Pointers into tables by position (2026-12-19)

Milestone 2, step 12. Before it, a table type that a field symbol or a data reference points into got slots wherever
the root changed a table of a compatible type at all; now only where a change may follow the pointer and a use may
follow the change. The runtime is the same as in step 11, so the
three forms keep the numbers above; what changes is which form a program gets.

**The usual program** (a report, built by the compiler before step 12 and after it, the runs in turns, medians of 5):
a sorted table with a unique key of `i`, rows of `i`, `c(20)`, `string` and `p`, filled by a million single
`INSERT … INTO TABLE` in random order, then read by `LOOP AT … ASSIGNING` 20 times, the loop body changing no table.
Before, the type got slots; now it gets rows in pages.

| | Slots (before) | Rows in pages (now) |
|---|---|---|
| fill only | 4.55 s | 2.96 s |
| fill and 20 loops | 8.66 s | 3.30 s |
| 20 loops, the difference | about 4.1 s | about 0.3 s |

**The compiler's own table types** have no slots before and after (rows next to each other and in pages only), so
the seed's own code is unchanged by the step. **The build**: the seed compiles the compiler's source in 4.72 s instead
of 4.33 s (medians of 20 runs in turns, one dump of `compiler/`), 9% more. The profiles of the two seeds show it as
more work of the collector rather than one function of the analysis; the units and uses the lowering now records for
every statement are the likely cause, still to be confirmed.

**The cells.** The cells of one program share their table types, so a cell that keeps a pointer across a change gives
the type slots for every cell of the program, and the check of the pointers says little about the analysis.
Building every cell on its own gives it the forms the analysis gives a program of its own.
Run that way, the 18 tables with field symbols and references showed one gap: a data reference that the report
of the cell reads after a change of its table. The report is written by the compiler outside the cell's statements,
so the analysis did not see that read; the cells now end with `IF d IS INITIAL. ENDIF.` for each data object they
show, a use it sees, as the field symbols had already. With that, every cell of the 18 tables passes on its own and
in the programs of 2,000 cells.

## The implementations of the methods found once (2026-12-19)

Compiling the compiler had become slower with every step, faster than its source grew. From a15dc8d (2026-12-11) to
step 12 the source went from 20,000 to 35,600 lines and its dump from 13.5 to 24.9 MB, but the seed compiling its own
source went from 1.6 s to 4.6 s (0.115 s per MB of dump to 0.186 s); abaplint with the dump and `go build` of the seed
grew in proportion to the source and the Go written.

A CPU profile of the seed compiling the compiler put 35% of the CPU in `zabap2g_lower=>find_method`, called by
`method_bodies` for every method it lowers. Each call walked the whole tree of the class's source from its root,
building the list of children of every node on the way, so the cost was methods × nodes: every method added to the
compiler made every other one more expensive to find. `method_bodies` now walks each source once and keeps the
structure `Method` of every implementation by name (`add_method_nodes`).

| The seed compiling the compiler (one dump of `compiler/`, five runs each in turns) | Before | After |
|---|---|---|
| wall clock | 4.46–4.93 s | 2.78–2.96 s (−37%) |

Both seeds write the same Go, byte for byte.

## Next

- [x] a CPU profile of the seed (`pprof`) on the dump of one large report, to find what the ABAP compiler spends its
      time on
- [x] the static path for elementary operands (milestone 2, step 2.1), measured 2026-12-10 (see above)
- [x] typed structures in compiled code (milestone 2, step 2.2), measured 2026-12-10 (see above)
- [ ] no copy where a row is only read: `ASSIGNING` / `REFERENCE INTO` in the compiler's own ABAP where it reads the
      IR, once field symbols compile
- [ ] a faster dump reader, or a dump that is cheaper to read than TSV; with the compiler's own value model typed,
      reading the dump and abaplint are what is left of the build
- [x] fewer rebuilds: cells expected to be refused at compile time are not built, every report is built once
- [x] an allocation profile of the seed, to see what the collector's half of the CPU is made of
- [ ] `fromInteger` without a `big.Int` where the target does not need the decimal (15% of the objects)
- [ ] measure again after each change, with the same two tables
- [ ] the 9% of build time the flow analysis of step 12 costs: confirm where it goes (allocation profile) and cut it
