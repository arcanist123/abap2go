import { describe, test } from "node:test";
import * as fs from "node:fs";
import * as path from "node:path";
import { GROUPS } from "./tables";
import { compilesNone, runTable } from "./runner";

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");

/**
 * CELLS_ALL=1 runs every table, also those of which the compiler compiles no cell yet.
 * A table of which no cell is compiled (runner.ts, compilesNone) costs the most time: every program of it is refused and
 * built again without the refused cells. So it runs with CELLS_ALL=1 only, which takes the refused cells as not run.
 * When the compiler starts compiling a statement of such a table, run CELLS_ALL=1 UPDATE_CELLS=1 npm test once: the
 * list then records the cells that pass, and the table runs by default from then on.
 */
const ALL = process.env.CELLS_ALL === "1";

// The tables end to end, all at once: their programs share the workers of test/cells/pool.ts. The largest tables come
// first, so that their programs are not the last ones left.
const tables = Object.values(GROUPS).flatMap(group => Object.entries(group))
  .map(([name, table]) => ({ name, table, size: fs.statSync(path.join(TESTDATA, name)).size }))
  .sort((a, b) => b.size - a.size);

// CELLS_SHARD=k/n runs every n-th table from the k-th on, so that CI spreads them over n runners about evenly.
const shard = /^(\d+)\/(\d+)$/.exec(process.env.CELLS_SHARD ?? "1/1");
if (shard === null || Number(shard[1]) < 1 || Number(shard[1]) > Number(shard[2])) {
  throw new Error(`CELLS_SHARD: expected k/n with 1 <= k <= n, found ${process.env.CELLS_SHARD}`);
}
const [k, n] = [Number(shard[1]), Number(shard[2])];

// CELLS_TABLES=structure.tsv,itab.tsv runs only these tables, to check a change of what they cover
const only = process.env.CELLS_TABLES?.split(",").map(t => t.trim()).filter(t => t !== "");
if (only !== undefined) {
  const unknown = only.filter(t => !tables.some(table => table.name === t));
  if (unknown.length > 0) {
    throw new Error(`CELLS_TABLES: no such table: ${unknown.join(", ")}`);
  }
}

describe("rule tables end to end", { concurrency: true }, () => {
  for (const { name, table } of tables.filter((t, i) => i % n === k - 1 && (only === undefined || only.includes(t.name)))) {
    if (ALL || !compilesNone(name)) {
      runTable(name, table);
    } else {
      test(`compiled cells: ${name}`, { skip: "no cell of it is compiled yet; CELLS_ALL=1 runs it" }, () => {});
    }
  }
});
