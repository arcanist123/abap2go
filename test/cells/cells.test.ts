import { describe, test } from "node:test";
import * as fs from "node:fs";
import * as path from "node:path";
import { GROUPS } from "./tables";
import { runTable } from "./runner";

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");
const LISTS = path.join(TESTDATA, "compiled");

/** CELLS_ALL=1 runs every table, also those of which the compiler compiles no cell yet. */
const ALL = process.env.CELLS_ALL === "1";

/**
 * Whether the compiler compiles any cell of a table, by its list in testdata/compiled: a cell passes or is pending.
 * A table without a list is new and runs. A table of which no cell is compiled checks only that its cells are
 * refused, and that costs the most time (each refusal builds the program again), so it runs with CELLS_ALL=1 only.
 * When the compiler starts compiling a statement of such a table, run CELLS_ALL=1 UPDATE_CELLS=1 npm test once: the
 * list then records the cells that pass, and the table runs by default from then on.
 */
function compilesAny(name: string): boolean {
  const file = path.join(LISTS, name);
  if (!fs.existsSync(file)) {
    return true;
  }
  const content = fs.readFileSync(file, "utf-8").split(/\r?\n/).filter(l => l !== "" && !l.startsWith("#"));
  return content.some(l => l !== "passes\t0");
}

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
    if (ALL || compilesAny(name)) {
      runTable(name, table);
    } else {
      test(`compiled cells: ${name}`, { skip: "no cell of it is compiled yet; CELLS_ALL=1 runs it" }, () => {});
    }
  }
});
