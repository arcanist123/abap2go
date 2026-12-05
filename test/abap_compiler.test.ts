import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { spawnSync } from "node:child_process";
import { compileWithAbap } from "../src/abap_compiler";
import { build, dump } from "../src/build";
import { writeTable } from "../src/dump/tsv";
import { BuildError } from "../src/errors";
import { tmp } from "./harness";

// The compiler written in ABAP (compiler/), run on the transpiler through its host (compiler/host.mjs), step 2 of
// "The self-hosted compiler" in docs/compiler_roadmap.md. It is to refuse and compile exactly as the TypeScript
// compiler does, which it replaces.

const ROOT = path.join(__dirname, "..", "..");
const example = (name: string) => path.join(ROOT, "examples", name);

let counter = 0;
const out = () => path.join(tmp, `abap-compiler-${counter++}`);

/** The refusal of a build, or undefined when it builds. */
function refusal(compiler: "ts" | "abap", input: string, root: string): string | undefined {
  try {
    build({ inputs: [input], root, out: out(), linkRuntime: true, compiler });
    return undefined;
  } catch (e) {
    if (e instanceof BuildError) {
      return e.message;
    }
    throw e;
  }
}

test("the compiler's own source passes the frontend", () => {
  const dir = out();
  dump([path.join(ROOT, "compiler")], dir);
  assert.ok(fs.existsSync(path.join(dir, "objects.tsv")));
});

for (const [name, input, root] of [
  ["a root of no object", example("hello"), "zcl_missing"],
  ["a root of no object, named in upper case", example("hello"), "ZCL_MISSING"],
]) {
  test(`both compilers refuse ${name} alike`, () => {
    const ts = refusal("ts", input, root);
    assert.ok(ts !== undefined);
    assert.equal(refusal("abap", input, root), ts);
  });
}

for (const [input, root] of [[example("hello"), "ZHELLO"], [example("classrun"), "zcl_hello"]]) {
  test(`the ABAP compiler finds the root ${root} and does not compile it yet`, () => {
    assert.equal(refusal("abap", input, root),
      `root ${root.toUpperCase()}: the ABAP compiler does not compile a root yet`);
  });
}

// The reading of the dump (ZABAP2G_DUMP=>READ): what it read, written again by ZABAP2G_DUMP=>WRITE, is the dump as
// the frontend wrote it. The nodes are written by walking the index of the children from the roots of the files, so
// the index is checked too, and references.tsv from the definitions of the tokens, in their order.

/** Checks that the round trip of the dump in dir gives its files back. */
function assertRoundTrip(dir: string): void {
  const back = out();
  const result = spawnSync(process.execPath, [path.join(ROOT, "compiler", "roundtrip.mjs"), dir, back], { encoding: "utf-8" });
  assert.equal(result.status, 0, result.stderr);
  const names = fs.readdirSync(dir).filter(n => n.endsWith(".tsv")).sort();
  assert.deepEqual(fs.readdirSync(back).sort(), names);
  const sorted = (text: string) => {
    const [head, ...rows] = text.split("\n");
    return [head, ...rows.sort()].join("\n");
  };
  for (const name of names) {
    const expected = fs.readFileSync(path.join(dir, name), "utf-8");
    const actual = fs.readFileSync(path.join(back, name), "utf-8");
    if (name === "references.tsv") {
      assert.equal(sorted(actual), sorted(expected), name);
    } else {
      assert.equal(actual, expected, name);
    }
  }
}

for (const [name, input] of [
  ["hello", example("hello")],
  ["classrun", example("classrun")],
  ["the compiler's own source", path.join(ROOT, "compiler")],
]) {
  test(`the ABAP compiler reads the dump of ${name} as the frontend wrote it`, () => {
    const dir = out();
    dump([input], dir);
    assertRoundTrip(dir);
  });
}

type Tables = Record<string, [string[], Record<string, string>[]]>;

/** A small dump written by hand: one object, one file, two tokens below one structure, with escaped values. */
function handDump(change: (tables: Tables) => void = () => {}): string {
  const tables: Tables = {
    objects: [["id", "type", "name"], [{ id: "1", type: "PROG", name: "Z\A\tB" }]],
    attributes: [["object", "key", "value"], [{ object: "1", key: "SUBC", value: "1" }]],
    files: [["id", "object", "name", "main"], [{ id: "1", object: "1", name: "z\a\n.prog.abap", main: "X" }]],
    tokens: [["id", "file", "row", "col", "text"], [
      { id: "1", file: "1", row: "1", col: "1", text: "|a\tb\\n\|" },
      { id: "2", file: "1", row: "2", col: "3", text: "x\ty\nz\r\\" },
    ]],
    nodes: [["id", "parent", "level", "kind", "first", "last"], [
      { id: "1", parent: "", level: "structure", kind: "Any", first: "1", last: "2" },
      { id: "2", parent: "1", level: "token", kind: "StringTemplate", first: "1", last: "1" },
      { id: "3", parent: "1", level: "token", kind: "Identifier", first: "2", last: "2" },
    ]],
    definitions: [["id", "name", "token", "meta", "type"], [
      { id: "1", name: "x\ty", token: "2", meta: "read_only,static", type: "2" },
      { id: "2", name: "sy", token: "", meta: "built-in", type: "4" },
    ]],
    references: [["token", "definition"], [{ token: "2", definition: "1" }]],
    types: [["id", "kind", "length", "decimals", "text"], [
      { id: "1", kind: "c", length: "10", decimals: "", text: "" },
      { id: "2", kind: "p", length: "8", decimals: "0", text: "" },
      { id: "3", kind: "string", length: "", decimals: "", text: "" },
      { id: "4", kind: "other", length: "", decimals: "", text: "Structure:\n  a\tb \ \r" },
    ]],
  };
  change(tables);
  const dir = out();
  fs.mkdirSync(dir, { recursive: true });
  for (const [name, [columns, rows]] of Object.entries(tables)) {
    writeTable(dir, name, columns, rows);
  }
  return dir;
}

test("the ABAP compiler unescapes backslashes, tabs, line feeds and carriage returns in every file", () => {
  assertRoundTrip(handDump());
});

for (const [name, change, message] of [
  ["a missing file", (t: Tables) => { delete t.types; }, "the dump has no file types.tsv"],
  ["a missing column", (t: Tables) => { t.nodes[0] = ["id", "parent", "level", "first", "last"]; },
    "the dump's nodes.tsv has no column kind"],
  ["a row whose id is not its position", (t: Tables) => { t.tokens[1][1].id = "3"; },
    "the dump's tokens.tsv: row 2 has the id 3"],
] as const) {
  test(`the ABAP compiler refuses a dump with ${name}`, () => {
    assert.throws(() => compileWithAbap(handDump(change), "ZHELLO", false),
      (e: unknown) => e instanceof BuildError && e.message === message);
  });
}
