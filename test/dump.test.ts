import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { dump } from "../src/build";
import { readTable, writeTable } from "../src/dump/tsv";
import { tmp, writePackage } from "./harness";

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

// Table types (docs/dump_format.md, "types.tsv" and "keys.tsv"): standard tables with the empty key and sorted tables
// with a key of components are written as table, every other table type as other.
test("the dump writes the table types of the subset with their keys, other table types as other", () => {
  const { dir: input } = writePackage("prog", `REPORT zprobe.
TYPES BEGIN OF ty_row.
  TYPES name TYPE string.
  TYPES n TYPE i.
TYPES END OF ty_row.
DATA standard TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA sorted TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY n name.
DATA nonunique TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY n.
DATA again TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY n name.
DATA nokey TYPE TABLE OF ty_row.
DATA default TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.
DATA userkey TYPE STANDARD TABLE OF ty_row WITH KEY name.
DATA line TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
DATA hashed TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY name.
DATA secondary TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY name WITH NON-UNIQUE SORTED KEY by_n COMPONENTS n.
`, {});
  const dir = path.join(tmp, "dump-tables");
  dump([input], dir);
  const types = readTable(dir, "types");
  const keys = readTable(dir, "keys");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  const describe = (name: string) => {
    const type = typeOf(name);
    if (type.kind !== "table") {
      return type.kind;
    }
    const row = types[Number(type.row) - 1];
    const key = keys.filter(k => k.table === type.id).map(k => k.component).join(" ");
    return `${type.access} ${type.unique === "X" ? "unique" : "non-unique"} [${key}] of ${row.kind}`;
  };
  assert.equal(describe("standard"), "standard non-unique [] of structure");
  assert.equal(describe("strings"), "standard non-unique [] of string");
  assert.equal(describe("sorted"), "sorted unique [n name] of structure");
  assert.equal(describe("nonunique"), "sorted non-unique [n] of structure");
  assert.equal(typeOf("again").id, typeOf("sorted").id);
  for (const name of ["nokey", "default", "userkey", "line", "hashed", "secondary"]) {
    assert.equal(describe(name), "other", name);
  }
  assert.ok(Number(typeOf("standard").row) < Number(typeOf("standard").id), "the row type comes first");
  assert.match(typeOf("sorted").text, /./);
});
