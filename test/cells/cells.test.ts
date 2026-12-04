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

describe("rule tables end to end", { concurrency: true }, () => {
  for (const { name, table } of tables) {
    runTable(name, table);
  }
});
