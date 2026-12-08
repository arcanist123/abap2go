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

When the compiler refuses cells (a syntax error, or ABAP not compiled yet), they are taken out and the report is
built again from step 1, up to 20 rounds. The programs of all tables share a pool of at most 8 workers
(`test/cells/pool.ts`), largest table first, so the wall clock of the suite is roughly the summed work divided by the
workers.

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
  is slow for native code. Not profiled yet. Places worth a look are copies of whole structures (`READ TABLE … INTO` of
  the IR's rows) and the Go text being built by repeated concatenation.
- **Refused cells rebuild the whole report.** The 13 extra builds repeat abaplint and the ABAP compiler for all
  cells of their report, not only for the ones refused.
- **Every program pays fixed costs**: `go build` (2.3 s, the runtime package cached) and starting the executable.

## Next

- [ ] a CPU profile of the seed (`pprof`) on the dump of one large report, to find what the ABAP compiler spends its
      time on
- [ ] fewer rebuilds: find the refused cells before the first build of a report, or build the refused ones apart
- [ ] measure again after each change, with the same two tables

To check a change quickly, `CELLS_TABLES=<table>,<table>` runs only the given tables and `CELLS_MATCH=<regex>` only
the matching lines of them.
