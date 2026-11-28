import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { GROUPS, NOT_RUN } from "./tables";

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");

test("every rule table runs end to end or is named as one that does not", () => {
  const tables = fs.readdirSync(TESTDATA).filter(f => f.endsWith(".tsv")).sort();
  assert.deepEqual([...Object.values(GROUPS).flatMap(Object.keys), ...NOT_RUN].sort(), tables);
});
