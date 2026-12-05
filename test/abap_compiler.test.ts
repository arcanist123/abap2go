import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { build, dump } from "../src/build";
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
