import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { readTable, writeTable } from "../src/dump/tsv";

test("dump files keep backslashes, tabs, line feeds, carriage returns and empty values", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "abap2go-dump-"));
  const rows = [
    { id: "1", text: "`a\\tb`" },
    { id: "2", text: "x\ty\nz\r\\" },
    { id: "3", text: "" },
  ];
  writeTable(dir, "t", ["id", "text"], rows);
  assert.equal(fs.readFileSync(path.join(dir, "t.tsv"), "utf-8").split("\n").length, 5);
  assert.deepEqual(readTable(dir, "t"), rows);
});
