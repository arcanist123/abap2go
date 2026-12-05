import { describe } from "node:test";
import * as fs from "node:fs";
import * as path from "node:path";
import { GROUPS } from "./tables";
import { runTable } from "./runner";

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");

// Every table end to end, all at once: their programs share the workers of test/cells/pool.ts. The largest tables come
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

describe("rule tables end to end", { concurrency: true }, () => {
  for (const { name, table } of tables.filter((_, i) => i % n === k - 1)) {
    runTable(name, table);
  }
});
