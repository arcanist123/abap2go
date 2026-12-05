import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { spawnSync } from "node:child_process";
import { compileWithAbap } from "../src/abap_compiler";
import { build, dump } from "../src/build";
import { Dump } from "../src/dump/model";
import { writeTable } from "../src/dump/tsv";
import { emitGo } from "../src/emit_go";
import { BuildError } from "../src/errors";
import { lowerRoot } from "../src/lower";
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

test("the ABAP compiler finds a class root and does not compile it yet", () => {
  assert.equal(refusal("abap", example("classrun"), "zcl_hello"),
    "root ZCL_HELLO: the ABAP compiler does not compile a class root yet");
});

// The roots the ABAP compiler compiles: it writes the same Go as the TypeScript compiler, or refuses with the same
// text. Only the Go source is compared, so no Go is built.

/** The Go source of a root, or its refusal, from each compiler. */
function both(input: string, root: string): { ts: string; abap: string } {
  const dir = out();
  dump([input], dir);
  const result = (compile: () => string) => {
    try {
      return compile();
    } catch (e) {
      if (e instanceof BuildError) {
        return `refused: ${e.message}`;
      }
      throw e;
    }
  };
  return {
    ts: result(() => emitGo(lowerRoot(Dump.read(dir), root))),
    abap: result(() => compileWithAbap(dir, root, false)),
  };
}

/** A package of the report ZPROBE with that source, laid out as the example hello. */
function report(source: string): string {
  const dir = out();
  const src = path.join(dir, "src");
  fs.cpSync(example("hello"), dir, { recursive: true });
  fs.rmSync(path.join(src, "zhello.prog.abap"));
  fs.rmSync(path.join(src, "zhello.prog.xml"));
  fs.writeFileSync(path.join(src, "zprobe.prog.abap"), source);
  fs.writeFileSync(path.join(src, "zprobe.prog.xml"),
    fs.readFileSync(path.join(example("hello"), "src", "zhello.prog.xml"), "utf-8").replace(/ZHELLO/g, "ZPROBE"));
  return dir;
}

test("both compilers write the same Go for the example hello", () => {
  const { ts, abap } = both(example("hello"), "zhello");
  assert.ok(!ts.startsWith("refused"), ts);
  assert.equal(abap, ts);
});

for (const [name, source, refused] of [
  ["one WRITE", "REPORT zprobe.\nWRITE 'Hello, World!'.", false],
  ["no standard page heading", "REPORT zprobe NO STANDARD PAGE HEADING.\nWRITE 'a'.", false],
  ["LINE-SIZE", "REPORT zprobe LINE-SIZE 10.\nWRITE 'Hello'. WRITE 'World'.", false],
  ["LINE-SIZE and no standard page heading", "REPORT zprobe LINE-SIZE 80 NO STANDARD PAGE HEADING.\nWRITE 'a'.", false],
  ["text field and string literals, WRITE /", "REPORT zprobe.\nWRITE 'it''s'. WRITE `str`. WRITE / 'x'. WRITE 'y'.", false],
  ["the same literal twice", "REPORT zprobe.\nWRITE 'a'. WRITE / `b`. WRITE 'a'. WRITE `a`.", false],
  ["a back quote in a string literal", "REPORT zprobe.\nWRITE `a``b`.", false],
  ["escapes in the Go literal", "REPORT zprobe.\nWRITE 'a\"b\\c\td'.", false],
  ["characters outside ASCII", "REPORT zprobe.\nWRITE 'Grüße'. WRITE `\u{1F600}`.", false],
  ["'' and ``", "REPORT zprobe.\nWRITE ''. WRITE ``. WRITE / ''.", false],
  ["an empty program", "REPORT zprobe.", false],
  ["comments and empty statements", "REPORT zprobe.\n* a comment\nWRITE 'a'. \" another\n.", false],
  ["explicit START-OF-SELECTION", "REPORT zprobe.\nSTART-OF-SELECTION.\n  WRITE 'a'.", false],
  ["several START-OF-SELECTION blocks",
    "REPORT zprobe.\nWRITE 'a'.\nSTART-OF-SELECTION.\nWRITE 'b'.\nSTART-OF-SELECTION.\nSTART-OF-SELECTION.\nWRITE / 'c'.", false],
  ["a string variable", "REPORT zprobe.\nDATA s TYPE string VALUE `abc`.\nWRITE s. WRITE / s.", false],
  ["an initial string", "REPORT zprobe.\nDATA s TYPE string.\nWRITE s. WRITE 'b'.", false],
  ["a literal as VALUE and in WRITE", "REPORT zprobe.\nDATA s TYPE string VALUE `é`.\nWRITE s. WRITE 'é'. WRITE `é`.", false],
  ["the variables of every block first", "REPORT zprobe.\nWRITE 'a'.\nSTART-OF-SELECTION.\nDATA t TYPE string VALUE `t`.\nWRITE t.", false],
  ["VALUE IS INITIAL", "REPORT zprobe.\nDATA s TYPE string VALUE IS INITIAL.\nDATA i TYPE i VALUE IS INITIAL.", false],
  ["a name with a namespace-like character", "REPORT zprobe.\nDATA s_1 TYPE string.\nWRITE s_1.", false],
  ["elementary types with their initial values", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 3.", "DATA c1 TYPE c.", "DATA n TYPE n LENGTH 4.", "DATA x TYPE x LENGTH 2.",
    "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA d TYPE d.", "DATA t TYPE t.", "DATA i TYPE i.", "DATA i8 TYPE int8.",
    "DATA f TYPE f.", "DATA df16 TYPE decfloat16.", "DATA df34 TYPE decfloat34.", "DATA xs TYPE xstring.",
    "DATA u TYPE utclong.", "DATA s TYPE string.",
  ].join("\n"), false],
  ["start values of every kind of literal", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 3 VALUE 'ab'.", "DATA c2 TYPE c LENGTH 2 VALUE 'ab'.", "DATA n TYPE n LENGTH 4 VALUE '12'.",
    "DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.5'.", "DATA d TYPE d VALUE '20240101'.", "DATA t TYPE t VALUE ''.",
    "DATA t2 TYPE t VALUE ' '.", "DATA i TYPE i VALUE 5.", "DATA i2 TYPE i VALUE -7.", "DATA i3 TYPE i VALUE '42'.",
    "DATA i8 TYPE int8 VALUE 3.", "DATA f TYPE f VALUE '1.5'.", "DATA s TYPE string VALUE 'a '.",
    "DATA s2 TYPE string VALUE `x`.", "DATA x TYPE x LENGTH 2 VALUE 'FF01'.",
  ].join("\n"), false],
  ["integer literals at the limits of i and beyond", [
    "REPORT zprobe.",
    "DATA a TYPE int8 VALUE 2147483647.", "DATA b TYPE int8 VALUE 2147483648.", "DATA c TYPE int8 VALUE -2147483648.",
    "DATA d TYPE int8 VALUE -2147483649.", "DATA e TYPE p LENGTH 16 VALUE 1234567890123456.",
    "DATA f TYPE p LENGTH 16 VALUE 123456789012345.", "DATA g TYPE i VALUE 007.", "DATA h TYPE i VALUE -0.",
    "DATA k TYPE p LENGTH 8 VALUE 0002147483648.",
  ].join("\n"), false],
  ["moves of the same type", [
    "REPORT zprobe.",
    "DATA a TYPE string.", "DATA b TYPE string VALUE `b`.", "DATA i TYPE i.", "DATA j TYPE i VALUE 3.",
    "DATA c TYPE c LENGTH 2.", "DATA p TYPE p LENGTH 8.",
    "a = b.", "a = `x`.", "i = j.", "i = 5.", "i = -5.", "i = sy-index.", "c = 'ab'.", "p = 2147483648.",
    "WRITE a.",
  ].join("\n"), false],
  ["moves that convert", [
    "REPORT zprobe.",
    "DATA s TYPE string.", "DATA i TYPE i.", "DATA c TYPE c LENGTH 3.", "DATA n TYPE n LENGTH 4.", "DATA d TYPE d.",
    "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA f TYPE f.", "DATA x TYPE xstring.", "DATA i8 TYPE int8.",
    "s = 'ab'.", "s = i.", "i = s.", "i = '12'.", "c = 'abcd'.", "c = ''.", "n = i.", "d = s.", "p = i.", "f = p.",
    "x = 'FF'.", "i8 = 2147483648.", "i8 = i.", "s = sy-index.", "c = `x`.",
  ].join("\n"), false],
  ["moves of a parenthesized data object", "REPORT zprobe.\nDATA a TYPE string.\nDATA b TYPE i.\na = ( b ).\nb = ( ( 7 ) ).", false],
  ["moves in several blocks", "REPORT zprobe.\nDATA a TYPE string.\na = 'x'.\nSTART-OF-SELECTION.\nDATA b TYPE string.\nb = a.\nWRITE b.", false],
  ["subfields as source", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 6 VALUE 'abcdef'.", "DATA s TYPE string VALUE `abcdef`.", "DATA n TYPE n LENGTH 4.",
    "DATA d TYPE d.", "DATA t TYPE t.", "DATA x TYPE x LENGTH 4.", "DATA xs TYPE xstring.", "DATA i TYPE i VALUE 1.",
    "DATA r TYPE string.", "DATA rc TYPE c LENGTH 2.",
    "r = c+1(2).", "r = c+2.", "r = c(3).", "rc = c+1(2).", "rc = c+4.", "r = s+1(2).", "r = s+i.", "r = s(i).",
    "r = c+i(2).", "r = c+1(i).", "r = n+1(2).", "r = d+4(2).", "r = t(2).", "r = x+1(2).", "r = xs+1.",
    "r = c+1(*).", "r = s+01(02).", "r = ( c+1(2) ).", "WRITE r.",
  ].join("\n"), false],
  ["subfields as target", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 6.", "DATA s TYPE string.", "DATA n TYPE n LENGTH 4.", "DATA x TYPE x LENGTH 4.",
    "DATA i TYPE i VALUE 2.", "DATA j TYPE i.",
    "c+1(2) = 'ab'.", "c+2 = `xy`.", "c(3) = i.", "c+i(2) = 'ab'.", "c+1(i) = 'ab'.", "n+1(2) = i.",
    "x+1(2) = 'FF'.", "c+1(2) = c+3(2).", "j = c+1(1).",
  ].join("\n"), false],
  ["subfields that are the whole field", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 4.", "DATA s TYPE string.", "DATA d TYPE d.", "DATA i TYPE i.",
    "c = c+0.", "c = c(4).", "c = c+0(4).", "c = c+00(*).", "s = s+0.", "s = s(*).", "s = d(8).", "c+0(4) = s.",
    "i = i+0.", "i = i(4).",
  ].join("\n"), false],
  ["the temporaries of subfields in several blocks",
    "REPORT zprobe.\nDATA c TYPE c LENGTH 4.\nc = c+1(2).\nSTART-OF-SELECTION.\nc+1(1) = c+2(1).", false],
  ["a constant as offset", "REPORT zprobe.\nCONSTANTS o TYPE i VALUE 1.\nDATA s TYPE string.\ns = s+o(1).", true],
  ["a constant as offset and length", "REPORT zprobe.\nCONSTANTS o TYPE i VALUE 1.\nDATA s TYPE string.\ns = s+o(o).", true],
  ["a component as offset", "REPORT zprobe.\nDATA: BEGIN OF b, o TYPE i, END OF b.\nDATA s TYPE string.\ns = s+b-o(1).", true],
  ["a subfield of a constant", "REPORT zprobe.\nCONSTANTS k TYPE c LENGTH 4 VALUE 'abcd'.\nDATA s TYPE string.\ns = k+1(2).", true],
  ["WRITE of a subfield", "REPORT zprobe.\nDATA s TYPE string.\nWRITE s+1(2).", true],
  ["a subfield of a component", "REPORT zprobe.\nDATA: BEGIN OF b, c TYPE c LENGTH 4, END OF b.\nb-c+1(2) = 'ab'.", true],
  ["a move from a constant", "REPORT zprobe.\nCONSTANTS c TYPE i VALUE 1.\nDATA i TYPE i.\ni = c.", true],
  ["a move from a built-in data object", "REPORT zprobe.\nDATA s TYPE c LENGTH 1.\ns = space.", true],
  ["a move with findings at the target and the source",
    "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE c LENGTH 1, END OF s.\ns-a = space.", true],
  ["a move from another system field", "REPORT zprobe.\nDATA i TYPE i.\ni = sy-tabix.", true],
  ["a move of a structure", "REPORT zprobe.\nTYPES: BEGIN OF ty, a TYPE i, END OF ty.\nDATA x TYPE ty.\nDATA y TYPE ty.\nx = y.", true],
  ["a move to a component", "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE i, END OF s.\ns-a = 1.", true],
  ["MOVE TO", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\nMOVE a TO b.", true],
  ["a casting move", "REPORT zprobe.\nDATA a TYPE REF TO object.\nDATA b TYPE REF TO object.\na ?= b.", true],
  ["a move to an inline declaration", "REPORT zprobe.\nDATA(a) = 1.", true],
  ["a chain of moves", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\na = b = 1.", true],
  ["a move of a method call", "REPORT zprobe.\nDATA s TYPE string.\ns = to_upper( s ).", true],
  ["WRITE of an i", "REPORT zprobe.\nDATA x TYPE i.\nWRITE x.", true],
  ["WRITE of a c", "REPORT zprobe.\nDATA x TYPE c LENGTH 3.\nWRITE x.", true],
  ["WRITE of a d", "REPORT zprobe.\nDATA x TYPE d.\nWRITE x.", true],
  ["WRITE of an xstring", "REPORT zprobe.\nDATA x TYPE xstring.\nWRITE x.", true],
  ["WRITE of sy-index", "REPORT zprobe.\nWRITE sy-index.", true],
  ["WRITE of a variable declared with LIKE", "REPORT zprobe.\nDATA a TYPE string.\nDATA b LIKE a.\nWRITE b.", true],
  ["WRITE of a constant", "REPORT zprobe.\nCONSTANTS c TYPE string VALUE `a`.\nWRITE c.", true],
  ["WRITE of a built-in data object", "REPORT zprobe.\nWRITE space.", true],
  ["WRITE of an expression", "REPORT zprobe.\nDATA x TYPE i.\nWRITE x + 1.", true],
  ["DATA of a reference", "REPORT zprobe.\nDATA x TYPE REF TO object.", true],
  ["DATA of a structure type", "REPORT zprobe.\nTYPES: BEGIN OF ty, a TYPE i, END OF ty.\nDATA x TYPE ty.", true],
  ["DATA with a constant as VALUE", "REPORT zprobe.\nCONSTANTS c TYPE i VALUE 1.\nDATA x TYPE i VALUE c.", true],
  ["DATA BEGIN OF", "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE i, END OF s.", true],
  ["WRITE addition", "REPORT zprobe.\nWRITE 'a' COLOR 1.", true],
  ["WRITE position", "REPORT zprobe.\nWRITE 10 'a'.", true],
  ["WRITE of a parenthesized literal", "REPORT zprobe.\nWRITE ('a').", true],
  ["WRITE of a number literal", "REPORT zprobe.\nWRITE 1000.", true],
  ["WRITE of a negative number literal", "REPORT zprobe.\nWRITE -1.", true],
  ["REPORT addition", "REPORT zprobe MESSAGE-ID zz.\nWRITE 'a'.", true],
  ["other events", "REPORT zprobe.\nINITIALIZATION.\nSTART-OF-SELECTION.\nWRITE 'a'.", true],
  ["TOP-OF-PAGE", "REPORT zprobe.\nTOP-OF-PAGE.\nWRITE 'h'.\nSTART-OF-SELECTION.\nWRITE 'a'.", true],
  ["findings of several blocks, each once",
    "REPORT zprobe.\nWRITE 'a' COLOR 1.\nSTART-OF-SELECTION.\nWRITE 1.\nWRITE 'b' COLOR 2.\nINITIALIZATION.", true],
  ["a structure not compiled and the blocks inside it", "REPORT zprobe.\nLOOP AT SCREEN.\n  WRITE 'a' COLOR 1.\nENDLOOP.", true],
] as const) {
  test(`both compilers ${refused ? "refuse" : "compile"} the report alike: ${name}`, () => {
    const { ts, abap } = both(report(source), "zprobe");
    assert.equal(ts.startsWith("refused: "), refused, ts);
    assert.equal(abap, ts);
  });
}

// What the TypeScript compiler compiles and the ABAP compiler does not yet: arithmetic, an item of step 2 after the
// moves.
for (const [name, source, finding] of [
  ["arithmetic", "DATA i TYPE i.\ni = i + 1.", "zprobe.prog.abap:3:1: i = i + 1.: arithmetic is not compiled by the ABAP compiler yet"],
  ["a sign", "DATA i TYPE i.\ni = - i.", "zprobe.prog.abap:3:1: i = - i.: arithmetic is not compiled by the ABAP compiler yet"],
  ["a built-in function", "DATA i TYPE i.\ni = abs( i ).", "zprobe.prog.abap:3:1: i = abs( i ).: arithmetic is not compiled by the ABAP compiler yet"],
  ["an assignment operator", "DATA i TYPE i.\ni += 1.", "zprobe.prog.abap:3:1: i += 1.: arithmetic is not compiled by the ABAP compiler yet"],
] as const) {
  test(`the ABAP compiler does not compile ${name} in a move yet`, () => {
    const { ts, abap } = both(report(`REPORT zprobe.\n${source}`), "zprobe");
    assert.ok(!ts.startsWith("refused"), ts);
    assert.ok(abap.startsWith("refused: the root uses ABAP that abap2go does not compile yet:\n"), abap);
    assert.ok(abap.endsWith(`${path.sep}${finding}`), abap);
    assert.equal(abap.split("\n").length, 2, abap);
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
