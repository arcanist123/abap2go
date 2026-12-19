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

// The compiler written in ABAP (compiler/), built from its seed (compiler/seed), "The self-hosted compiler" in
// docs/compiler_history.md. What it writes for each root below, the Go source or the
// refusal, is kept in test/abap_compiler/<case>.txt, as the TypeScript compiler it replaced wrote it. After a change
// of the compiler, `UPDATE_GOLDEN=1 npm test` rewrites the files; read what it changed.

const ROOT = path.join(__dirname, "..", "..");
const example = (name: string) => path.join(ROOT, "examples", name);

let counter = 0;
const out = () => path.join(tmp, `abap-compiler-${counter++}`);

/** The refusal of a build, or undefined when it builds. */
function refusal(input: string, root: string): string | undefined {
  try {
    build({ inputs: [input], root, out: out(), linkRuntime: true });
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
  test(`the compiler refuses ${name}`, () => {
    assert.equal(refusal(input, root), `root ${root.toUpperCase()}: no program or class of that name in the packages`);
  });
}

// The roots the compiler compiles: the Go source it writes, or its refusal, is the one of the golden file. Only the
// Go source is compared, so no Go is built.

const GOLDEN = path.join(ROOT, "test", "abap_compiler");
const UPDATE = process.env.UPDATE_GOLDEN === "1";
const used = new Set<string>();

/**
 * Checks the Go source of a root, or its refusal, against the golden file of the case (rewritten with UPDATE_GOLDEN=1)
 * and whether it was refused; cells: built as the cells of a rule table. The folder of the input is <input> in a
 * refusal, as it changes from run to run, and the path in it has forward slashes.
 */
function assertGolden(name: string, input: string, root: string, refused: boolean, cells = false): void {
  const dir = out();
  dump([input], dir);
  let result: string;
  try {
    result = compileWithAbap(dir, root, cells);
  } catch (e) {
    if (!(e instanceof BuildError)) {
      throw e;
    }
    // the folder of the input and the path in it the same on every system
    const text = e.message.split(input).join("<input>").replace(/<input>[^:\n]*/g, file => file.replace(/\\/g, "/"));
    result = `refused: ${text}`;
  }
  assert.equal(result.startsWith("refused: "), refused, result);
  const file = path.join(GOLDEN, `${name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "")}.txt`);
  assert.ok(!used.has(file), `two cases have the golden file ${file}`);
  used.add(file);
  if (UPDATE) {
    fs.mkdirSync(GOLDEN, { recursive: true });
    fs.writeFileSync(file, result);
  }
  assert.ok(fs.existsSync(file), `no golden file ${file}: run UPDATE_GOLDEN=1 npm test`);
  assert.equal(result, fs.readFileSync(file, "utf-8"));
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

test("the compiler compiles the example hello", () => {
  assertGolden("example hello", example("hello"), "zhello", false);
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
  ["a constant as offset", "REPORT zprobe.\nCONSTANTS o TYPE i VALUE 1.\nDATA s TYPE string.\ns = s+o(1).", false],
  ["a constant as offset and length", "REPORT zprobe.\nCONSTANTS o TYPE i VALUE 1.\nDATA s TYPE string.\ns = s+o(o).", false],
  ["a component as offset", "REPORT zprobe.\nDATA: BEGIN OF b, o TYPE i, END OF b.\nDATA s TYPE string.\ns = s+b-o(1).", true],
  ["a subfield of a constant", "REPORT zprobe.\nCONSTANTS k TYPE c LENGTH 4 VALUE 'abcd'.\nDATA s TYPE string.\ns = k+1(2).", false],
  ["WRITE of a subfield", "REPORT zprobe.\nDATA s TYPE string.\nWRITE s+1(2).", true],
  ["a subfield of a component", "REPORT zprobe.\nDATA: BEGIN OF b, c TYPE c LENGTH 4, END OF b.\nb-c+1(2) = 'ab'.", false],
  ["a move from a constant", "REPORT zprobe.\nCONSTANTS c TYPE i VALUE 1.\nDATA i TYPE i.\ni = c.", false],
  ["a move from a built-in data object", "REPORT zprobe.\nDATA s TYPE c LENGTH 1.\ns = space.", false],
  ["a move of a built-in data object into a component",
    "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE c LENGTH 1, END OF s.\ns-a = space.", false],
  ["a move from another system field", "REPORT zprobe.\nDATA i TYPE i.\ni = sy-dbcnt.", true],
  ["a move of a structure", "REPORT zprobe.\nTYPES: BEGIN OF ty, a TYPE i, END OF ty.\nDATA x TYPE ty.\nDATA y TYPE ty.\nx = y.", false],
  ["components as sources and targets", [
    "REPORT zprobe.", "TYPES BEGIN OF ty.", "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES f TYPE abap_bool.",
    "TYPES END OF ty.", "DATA a TYPE ty.", "DATA b TYPE ty.", "DATA s TYPE string.",
    "a-k = `x`.", "a-n = 1.", "a-f = 'X'.", "b = a.", "s = a-k.", "b-n = a-n + 1.", "b-k = s+0(1).",
    "IF a-n < b-n AND a-k = b-k.", "  s = b-k+0(1).", "ENDIF.", "CASE a-n.", "  WHEN b-n.", "ENDCASE.", "b-n = s.",
  ].join("\n"), false],
  ["components of type f compared", [
    "REPORT zprobe.", "TYPES: BEGIN OF ty, f TYPE f, END OF ty.", "DATA a TYPE ty.", "DATA g TYPE f.",
    "IF a-f < g.", "ENDIF.",
  ].join("\n"), false],
  ["CLEAR of variables and components", [
    "REPORT zprobe.", "TYPES BEGIN OF ty.", "TYPES k TYPE string.", "TYPES n TYPE p LENGTH 8 DECIMALS 2.",
    "TYPES END OF ty.", "DATA a TYPE ty.", "DATA s TYPE string.", "CLEAR a.", "CLEAR a-k.", "CLEAR a-n.", "CLEAR s.",
  ].join("\n"), false],
  ["FREE of variables", "REPORT zprobe.\nDATA i TYPE i.\nDATA s TYPE string.\nFREE i.\nFREE s.", false],
  ["a move between structures with other component names",
    "REPORT zprobe.\nTYPES: BEGIN OF t1, a TYPE i, END OF t1.\nTYPES: BEGIN OF t2, b TYPE i, END OF t2.\nDATA x TYPE t1.\nDATA y TYPE t2.\nx = y.", false],
  ["a move between structures of other types",
    "REPORT zprobe.\nTYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE c LENGTH 2, END OF t1.\nTYPES: BEGIN OF t2, a TYPE c LENGTH 4, END OF t2.\nDATA x TYPE t1.\nDATA y TYPE t2.\nx = y.", false],
  ["nested structures: moves and CLEAR of them and of their components", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, b TYPE c LENGTH 2, a TYPE i, END OF t1.",
    "TYPES: BEGIN OF t2, s TYPE t1, BEGIN OF d, s TYPE t1, l TYPE STANDARD TABLE OF string WITH EMPTY KEY, END OF d,",
    "END OF t2.", "DATA x TYPE t2.", "DATA y TYPE t2.", "DATA z TYPE t1.", "DATA c TYPE c LENGTH 2.",
    "x-s-a = 1.", "x-d-s = x-s.", "y = x.", "z = y-d-s.", "CLEAR x-d.", "CLEAR x-s-b.", "c = z.", "z = c.",
    "x-s = c.", "APPEND `a` TO x-d-l.", "x-s-a = x-d-s-a + y-s-a.",
  ].join("\n"), false],
  ["comparisons of structures", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, b TYPE c LENGTH 2, a TYPE i, END OF t1.",
    "TYPES: BEGIN OF t2, s TYPE t1, k TYPE string, END OF t2.", "TYPES: BEGIN OF t3, x TYPE c LENGTH 2, y TYPE i, END OF t3.",
    "TYPES: BEGIN OF t4, c TYPE c LENGTH 2, d TYPE n LENGTH 2, END OF t4.",
    "TYPES: BEGIN OF t5, b TYPE c LENGTH 2, a TYPE i, n TYPE i, END OF t5.", "DATA x TYPE t2.", "DATA y TYPE t2.",
    "DATA z TYPE t1.", "DATA w TYPE t3.", "DATA v TYPE t4.", "DATA u TYPE t5.", "DATA c TYPE c LENGTH 2.",
    "DATA i TYPE i.",
    "IF x = y.", "ENDIF.", "IF x-s < y-s OR z <> w.", "ENDIF.", "IF z = c AND c >= z.", "ENDIF.",
    "IF v = i OR i < v OR v = x-s-b.", "ENDIF.", "IF z < u AND u > w.", "ENDIF.", "IF z BETWEEN w AND y-s.", "ENDIF.",
  ].join("\n"), false],
  ["IS INITIAL of structures", [
    "REPORT zprobe.", "TYPES tab TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "TYPES: BEGIN OF t1, b TYPE c LENGTH 2, a TYPE i, p TYPE p LENGTH 8 DECIMALS 2, f TYPE f, END OF t1.",
    "TYPES: BEGIN OF t2, s TYPE t1, k TYPE string, d TYPE decfloat34, n TYPE n LENGTH 3, t TYPE tab, END OF t2.",
    "DATA x TYPE t2.", "DATA z TYPE t1.",
    "IF x IS INITIAL.", "ENDIF.", "IF x-s IS NOT INITIAL OR NOT z IS INITIAL.", "ENDIF.",
  ].join("\n"), false],
  ["tables, moves between them and CLEAR, also as components", [
    "REPORT zprobe.", "TYPES tab TYPE STANDARD TABLE OF string WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY n k.", "TYPES BEGIN OF ty.", "TYPES t TYPE tab.",
    "TYPES u TYPE srt.", "TYPES END OF ty.", "DATA x TYPE ty.", "DATA y TYPE ty.", "DATA a TYPE tab.", "DATA b TYPE srt.",
    "a = x-t.", "x-t = a.", "y = x.", "b = y-u.", "CLEAR b.", "CLEAR x-u.",
  ].join("\n"), false],
  ["MOVE-CORRESPONDING of structures and tables", [
    "REPORT zprobe.", "TYPES: BEGIN OF r1, a TYPE c LENGTH 2, b TYPE i, END OF r1.",
    "TYPES: BEGIN OF r2, b TYPE c LENGTH 3, c TYPE i, END OF r2.", "TYPES t1 TYPE STANDARD TABLE OF r1 WITH EMPTY KEY.",
    "TYPES t2 TYPE SORTED TABLE OF r2 WITH UNIQUE KEY b.", "TYPES ts TYPE SORTED TABLE OF r1 WITH UNIQUE KEY a.",
    "TYPES ti TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES tstr TYPE STANDARD TABLE OF string WITH EMPTY KEY.",
    "TYPES: BEGIN OF d1, k TYPE c LENGTH 2, s TYPE r1, t TYPE t1, END OF d1.",
    "TYPES: BEGIN OF d2, s TYPE r2, t TYPE ts, k TYPE i, END OF d2.", "DATA x TYPE d1.", "DATA y TYPE d2.",
    "DATA a TYPE t1.", "DATA b TYPE t2.", "DATA c TYPE ti.", "DATA s TYPE tstr.",
    "MOVE-CORRESPONDING x TO y.", "MOVE-CORRESPONDING x TO y KEEPING TARGET LINES.",
    "MOVE-CORRESPONDING x TO y EXPANDING NESTED TABLES.", "MOVE-CORRESPONDING a TO b KEEPING TARGET LINES.",
    "MOVE-CORRESPONDING x-t TO b.", "MOVE-CORRESPONDING c TO s.",
  ].join("\n"), false],
  ["APPEND, INSERT INTO TABLE and sy-subrc", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES BEGIN OF ty.",
    "TYPES t TYPE STANDARD TABLE OF string WITH EMPTY KEY.", "TYPES END OF ty.", "DATA x TYPE ty.", "DATA u TYPE srt.",
    "DATA w TYPE ty_row.", "DATA s TYPE string.", "DATA n TYPE i.",
    "APPEND s TO x-t.", "APPEND s+1(2) TO x-t.", "APPEND `a` TO x-t.", "INSERT w INTO TABLE u.", "n = sy-subrc.",
    "IF sy-subrc <> 0.", "ENDIF.",
  ].join("\n"), false],
  ["READ TABLE, MODIFY, DELETE, LOOP AT and lines( )", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k n.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA w TYPE ty_row.", "DATA n TYPE i.", "DATA s TYPE string.",
    "READ TABLE t INTO w INDEX n.", "READ TABLE t TRANSPORTING NO FIELDS INDEX 2.",
    "READ TABLE u INTO w WITH TABLE KEY n = n k = s.", "MODIFY t FROM w INDEX 1.", "DELETE u INDEX n.",
    "LOOP AT t INTO w FROM n.", "  IF w-n = 1.", "    CONTINUE.", "  ENDIF.", "  LOOP AT u INTO w.", "    EXIT.",
    "  ENDLOOP.", "ENDLOOP.", "n = lines( t ).", "IF lines( u ) > 1.", "ENDIF.",
  ].join("\n"), false],
  ["READ TABLE in every form", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_s.", "TYPES a TYPE i.", "TYPES b TYPE c LENGTH 2.", "TYPES END OF ty_s.",
    "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES m TYPE p LENGTH 8 DECIMALS 2.",
    "TYPES s TYPE ty_s.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k n.",
    "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.", "DATA c TYPE c LENGTH 3.",
    "DATA l TYPE STANDARD TABLE OF i WITH DEFAULT KEY.", "DATA x TYPE i.",
    "READ TABLE t INTO w INDEX 1 - x.", "READ TABLE l INDEX c TRANSPORTING NO FIELDS.", "READ TABLE t INTO c INDEX 1.",
    "READ TABLE t FROM w INTO w.", "READ TABLE u FROM w INTO w.", "READ TABLE h FROM w TRANSPORTING NO FIELDS.",
    "READ TABLE u WITH TABLE KEY k = c n = x + 1 INTO w.", "READ TABLE h WITH TABLE KEY k = 'b' INTO w.",
    "READ TABLE t WITH KEY m = '1.5' INTO w.", "READ TABLE t WITH KEY k = c BINARY SEARCH INTO w.",
    "READ TABLE u WITH KEY k = c m = 3 INTO w.", "READ TABLE h WITH KEY k = c m = 3 INTO w.",
    "READ TABLE h WITH KEY m = 3 INTO w.", "READ TABLE t WITH KEY k+1(1) = 'b' s-a = 2 INTO w.",
    "READ TABLE l WITH KEY table_line = 2 BINARY SEARCH INTO x.",
    "READ TABLE t INDEX 1 INTO w COMPARING n m TRANSPORTING k s.", "READ TABLE t INDEX 1 INTO w COMPARING ALL FIELDS.",
  ].join("\n"), false],
  ["MODIFY and DELETE in every form", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_s.", "TYPES a TYPE i.", "TYPES b TYPE c LENGTH 2.", "TYPES END OF ty_s.",
    "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES m TYPE p LENGTH 8 DECIMALS 2.",
    "TYPES s TYPE ty_s.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k n.",
    "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.", "DATA c TYPE c LENGTH 3.",
    "DATA l TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "DATA x TYPE i.",
    "MODIFY t FROM w INDEX x.", "MODIFY u INDEX c FROM w.", "MODIFY l FROM c INDEX 1 + x.", "MODIFY l FROM 7 / 2 INDEX 1.",
    "MODIFY t FROM w INDEX 1 TRANSPORTING n k+1(1) s-a.", "MODIFY TABLE t FROM w.", "MODIFY TABLE u FROM w TRANSPORTING m.",
    "MODIFY TABLE h FROM w.", "MODIFY t FROM w TRANSPORTING m WHERE k = c AND ( n > x + 1 OR s-b CP 'a*' ).",
    "MODIFY h FROM w TRANSPORTING n WHERE m BETWEEN 1 AND x.", "MODIFY l FROM x TRANSPORTING table_line WHERE table_line IS INITIAL.",
    "DELETE t INDEX lines( t ).", "DELETE l INDEX c.", "DELETE TABLE t FROM w.", "DELETE TABLE u WITH TABLE KEY n = c k = 'b'.",
    "DELETE TABLE h WITH TABLE KEY k = x.", "DELETE TABLE l FROM 1.", "DELETE t FROM x TO c.", "DELETE u TO 2 WHERE NOT n = x.",
    "DELETE h WHERE s IS NOT INITIAL.", "DELETE ADJACENT DUPLICATES FROM t.", "DELETE ADJACENT DUPLICATES FROM u COMPARING k+0(1) s.",
    "DELETE ADJACENT DUPLICATES FROM h COMPARING ALL FIELDS.", "DELETE ADJACENT DUPLICATES FROM l.",
  ].join("\n"), false],
  ["SPLIT INTO TABLE and concat_lines_of( )", [
    "REPORT zprobe.", "TYPES strs TYPE STANDARD TABLE OF string WITH EMPTY KEY.", "TYPES BEGIN OF ty.",
    "TYPES l TYPE strs.", "TYPES k TYPE string.", "TYPES END OF ty.", "DATA r TYPE strs.", "DATA x TYPE ty.",
    "DATA p TYPE string.", "SPLIT p AT `,` INTO TABLE r.", "SPLIT p+1 AT p(1) INTO TABLE x-l.",
    "p = concat_lines_of( table = r sep = `;` ).", "x-k = concat_lines_of( table = x-l sep = p ).",
  ].join("\n"), false],
  ["SPLIT INTO TABLE, CONCATENATE LINES OF and concat_lines_of( ) of every kind of row", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES a TYPE c LENGTH 2.", "TYPES b TYPE n LENGTH 3.", "TYPES END OF ty_row.",
    "DATA t TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.", "DATA r TYPE STANDARD TABLE OF string WITH EMPTY KEY.",
    "DATA s TYPE SORTED TABLE OF d WITH NON-UNIQUE KEY table_line.", "DATA x TYPE STANDARD TABLE OF xstring WITH EMPTY KEY.",
    "DATA c TYPE c LENGTH 4.", "DATA w TYPE ty_row.", "DATA p TYPE string.", "DATA y TYPE xstring.",
    "SPLIT c AT `,` INTO TABLE r.", "SPLIT w AT c+1(1) INTO TABLE t[].", "SPLIT y AT y INTO TABLE x IN BYTE MODE.",
    "CONCATENATE LINES OF r INTO p.", "CONCATENATE LINES OF t INTO w SEPARATED BY c RESPECTING BLANKS.",
    "CONCATENATE LINES OF s INTO DATA(e) SEPARATED BY space.", "CONCATENATE LINES OF x INTO y IN BYTE MODE.",
    "c = concat_lines_of( table = r sep = p ).", "p = concat_lines_of( t ).", "w = concat_lines_of( table = s sep = c ).",
  ].join("\n"), false],
  ["SPLIT INTO TABLE, CONCATENATE LINES OF and concat_lines_of( ) not compiled", [
    "REPORT zprobe.", "DATA h TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line.",
    "DATA s TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.", "DATA p TYPE string.",
    "CONCATENATE LINES OF h INTO p.", "SPLIT p AT `,` INTO TABLE s.", "p = concat_lines_of( h ).",
  ].join("\n"), true],
  ["LOOP AT in every form", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.",
    "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.", "DATA c TYPE c LENGTH 3.",
    "DATA l TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "DATA x TYPE i.",
    "LOOP AT t INTO w FROM x TO x + 1 STEP -1.", "IF w-n = 0.", "EXIT.", "ENDIF.", "ENDLOOP.",
    "LOOP AT u INTO w WHERE k = c AND n > lines( l ).", "MODIFY u FROM w TRANSPORTING n.", "ENDLOOP.",
    "LOOP AT h TRANSPORTING NO FIELDS WHERE n BETWEEN 1 AND x.", "DELETE TABLE h FROM w.", "ENDLOOP.",
    "LOOP AT l INTO c STEP c TO x.", "INSERT x INTO l.", "LOOP AT l INTO x.", "CONTINUE.", "ENDLOOP.", "ENDLOOP.",
  ].join("\n"), false],
  ["rows deleted one by one in a LOOP: slots", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA w TYPE ty_row.", "DATA l TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "DATA x TYPE i.",
    "LOOP AT t INTO w.", "DO 2 TIMES.", "DELETE t INDEX sy-tabix.", "ENDDO.", "ENDLOOP.",
    "LOOP AT l INTO x.", "DELETE TABLE u FROM w.", "ENDLOOP.",
    "LOOP AT u INTO w.", "DELETE TABLE u WITH TABLE KEY k = w-k.", "ENDLOOP.",
    "DELETE l INDEX 1.", "LOOP AT l INTO x.", "DELETE l WHERE table_line = x.", "ENDLOOP.",
  ].join("\n"), false],
  ["field symbols: ASSIGN, UNASSIGN, IS ASSIGNED, reads and writes through them", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES BEGIN OF ty_other.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_other.",
    "CONSTANTS c TYPE i VALUE 2.", "DATA w TYPE ty_row.", "DATA x TYPE i.", "DATA t TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "FIELD-SYMBOLS <f> TYPE ty_row.", "FIELD-SYMBOLS <o> TYPE ty_other.", "FIELD-SYMBOLS <i> TYPE i.",
    "ASSIGN w TO <f>.", "<f>-n = 7.", "x = <f>-n + 1.", "CLEAR <f>.", "ASSIGN w TO <o>.", "<o>-k = 'abc'.",
    "ASSIGN <f>-n TO <i>.", "<i> = 3.", "ASSIGN <i> TO FIELD-SYMBOL(<j>).", "ASSIGN c TO <i>.", "x = <i>.",
    "ASSIGN 5 TO <j>.", "ASSIGN t TO FIELD-SYMBOL(<t>).", "APPEND 4 TO <t>.",
    "UNASSIGN <f>.", "IF <f> IS NOT ASSIGNED AND <i> IS ASSIGNED.", "x = 1.", "ENDIF.",
  ].join("\n"), false],
  ["field symbols into rows: rows next to each other where no change follows, slots where one does", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.",
    "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA l TYPE ints.", "DATA w TYPE ty_row.", "DATA x TYPE i.",
    "LOOP AT t ASSIGNING FIELD-SYMBOL(<r>) WHERE n > 1.", "<r>-n = <r>-n + 1.", "ENDLOOP.",
    "READ TABLE u ASSIGNING FIELD-SYMBOL(<s>) WITH TABLE KEY k = 'a'.", "<s>-n = 2.",
    "READ TABLE u INDEX 1 ASSIGNING <s> ELSE UNASSIGN.", "READ TABLE u INTO DATA(found) INDEX 1.",
    "LOOP AT l ASSIGNING FIELD-SYMBOL(<i>).", "x = x + <i>.", "ENDLOOP.", "APPEND 1 TO l.", "x = <i>.",
  ].join("\n"), false],
  ["field symbols of LOOP AT … ASSIGNING used only in their loop: slots only where the loop moves rows or the pointer escapes", [
    "REPORT zprobe.",
    "TYPES c2 TYPE c LENGTH 2.", "TYPES c3 TYPE c LENGTH 3.", "TYPES c4 TYPE c LENGTH 4.", "TYPES c5 TYPE c LENGTH 5.",
    "TYPES c6 TYPE c LENGTH 6.",
    "TYPES t1 TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES t2 TYPE STANDARD TABLE OF c2 WITH EMPTY KEY.",
    "TYPES t3 TYPE STANDARD TABLE OF c3 WITH EMPTY KEY.", "TYPES t4 TYPE STANDARD TABLE OF c4 WITH EMPTY KEY.",
    "TYPES t5 TYPE STANDARD TABLE OF c5 WITH EMPTY KEY.", "TYPES t6 TYPE STANDARD TABLE OF c6 WITH EMPTY KEY.",
    "TYPES t7 TYPE SORTED TABLE OF i WITH NON-UNIQUE KEY table_line.",
    "DATA a TYPE t1.", "DATA b TYPE t2.", "DATA b2 TYPE t2.", "DATA c TYPE t3.", "DATA d TYPE t4.", "DATA e TYPE t5.",
    "DATA g TYPE t6.", "DATA p TYPE t7.", "DATA x TYPE i.", "DATA y TYPE string.",
    "APPEND 1 TO a.", "LOOP AT a ASSIGNING FIELD-SYMBOL(<a>).", "<a> = <a> + 1.", "ENDLOOP.", "APPEND 2 TO a.",
    "LOOP AT b ASSIGNING FIELD-SYMBOL(<b>).", "APPEND <b> TO b2.", "ENDLOOP.",
    "LOOP AT c ASSIGNING FIELD-SYMBOL(<c>).", "y = <c>.", "ENDLOOP.", "APPEND 'a' TO c.", "y = <c>.",
    "FIELD-SYMBOLS <h> TYPE c4.", "LOOP AT d ASSIGNING FIELD-SYMBOL(<d>).", "ASSIGN <d> TO <h>.", "ENDLOOP.",
    "APPEND 'a' TO d.", "y = <h>.",
    "LOOP AT e ASSIGNING FIELD-SYMBOL(<e>).", "LOOP AT e ASSIGNING <e>.", "ENDLOOP.", "y = <e>.", "ENDLOOP.",
    "APPEND 'a' TO e.",
    "LOOP AT g ASSIGNING FIELD-SYMBOL(<g>).", "LOOP AT g ASSIGNING FIELD-SYMBOL(<k>).", "y = <g> && <k>.", "ENDLOOP.",
    "ENDLOOP.", "APPEND 'a' TO g.",
    "INSERT 3 INTO TABLE p.", "INSERT 1 INTO TABLE p.", "LOOP AT p ASSIGNING FIELD-SYMBOL(<p>).", "x = x + <p>.",
    "ENDLOOP.",
  ].join("\n"), false],
  ["pointers of READ TABLE and ASSIGN by position: slots only where a use may follow a change or the pointer escapes", [
    "REPORT zprobe.",
    "TYPES c2 TYPE c LENGTH 2.", "TYPES c3 TYPE c LENGTH 3.", "TYPES c4 TYPE c LENGTH 4.", "TYPES c5 TYPE c LENGTH 5.",
    "TYPES c6 TYPE c LENGTH 6.", "TYPES c7 TYPE c LENGTH 7.", "TYPES c8 TYPE c LENGTH 8.", "TYPES c9 TYPE c LENGTH 9.",
    "TYPES t1 TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES t2 TYPE STANDARD TABLE OF c2 WITH EMPTY KEY.",
    "TYPES t3 TYPE STANDARD TABLE OF c3 WITH EMPTY KEY.", "TYPES t4 TYPE STANDARD TABLE OF c4 WITH EMPTY KEY.",
    "TYPES t5 TYPE STANDARD TABLE OF c5 WITH EMPTY KEY.", "TYPES t6 TYPE STANDARD TABLE OF c6 WITH EMPTY KEY.",
    "TYPES t7 TYPE STANDARD TABLE OF c7 WITH EMPTY KEY.", "TYPES t8 TYPE STANDARD TABLE OF c8 WITH EMPTY KEY.",
    "TYPES t9 TYPE SORTED TABLE OF c9 WITH NON-UNIQUE KEY table_line.",
    "DATA a TYPE t1.", "DATA b TYPE t2.", "DATA c TYPE t3.", "DATA d TYPE t4.", "DATA e TYPE t5.", "DATA g TYPE t6.",
    "DATA h TYPE t7.", "DATA k TYPE t8.", "DATA q TYPE t9.", "DATA x TYPE i.", "DATA y TYPE string.", "DATA w9 TYPE c9.",
    "DATA s8 TYPE REF TO c8.", "FIELD-SYMBOLS <h> TYPE c6.", "FIELD-SYMBOLS <d> TYPE c4.",
    "APPEND 1 TO a.", "READ TABLE a ASSIGNING FIELD-SYMBOL(<a>) INDEX 1.", "<a> = <a> + 1.",
    "READ TABLE b ASSIGNING FIELD-SYMBOL(<b>) INDEX 1.", "IF sy-subrc = 0.", "y = <b>.", "ENDIF.", "APPEND 'a' TO b.",
    "READ TABLE c ASSIGNING FIELD-SYMBOL(<c>) INDEX 1.", "APPEND 'a' TO c.", "y = <c>.",
    "DO 2 TIMES.", "IF sy-index = 2.", "y = <d>.", "ENDIF.", "READ TABLE d ASSIGNING <d> INDEX 1.",
    "APPEND 'a' TO d.", "ENDDO.",
    "ASSIGN e[ 1 ] TO FIELD-SYMBOL(<e>).", "IF sy-subrc = 0.", "y = <e>.", "ENDIF.", "APPEND 'a' TO e.",
    "READ TABLE g ASSIGNING FIELD-SYMBOL(<g>) INDEX 1.", "ASSIGN <g> TO <h>.", "APPEND 'a' TO g.",
    "READ TABLE h REFERENCE INTO DATA(r7) INDEX 1.", "IF r7 IS BOUND.", "y = r7->*.", "ENDIF.", "APPEND 'a' TO h.",
    "READ TABLE k REFERENCE INTO DATA(r8) INDEX 1.", "s8 = r8.", "APPEND 'a' TO k.",
    "INSERT w9 INTO TABLE q.", "READ TABLE q ASSIGNING FIELD-SYMBOL(<q>) INDEX 1.", "y = <q>.", "DO 2 TIMES.",
    "INSERT w9 INTO TABLE q.", "ENDDO.",
  ].join("\n"), false],
  ["data references: GET REFERENCE, REF #, ->*, ->comp, IS BOUND, =, REFERENCE INTO and ASSIGN dref->*", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES refs TYPE STANDARD TABLE OF REF TO ty_row WITH EMPTY KEY.",
    "DATA t TYPE srt.", "DATA u TYPE refs.", "DATA w TYPE ty_row.", "DATA x TYPE i.", "DATA d TYPE REF TO i.",
    "DATA e TYPE REF TO i.", "FIELD-SYMBOLS <f> TYPE i.",
    "GET REFERENCE OF x INTO d.", "e = REF #( w-n ).", "d->* = d->* + e->*.", "IF d IS BOUND AND d <> e.", "e = d.", "ENDIF.",
    "LOOP AT t REFERENCE INTO DATA(r).", "r->n = r->n + 1.", "APPEND r TO u.", "ENDLOOP.",
    "READ TABLE t REFERENCE INTO r INDEX 1.", "ASSIGN d->* TO <f> ELSE UNASSIGN.", "ASSIGN r->n TO <f>.",
    "IF e IS INITIAL.", "CLEAR d.", "ENDIF.",
  ].join("\n"), false],
  ["SORT in every form", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_s.", "TYPES a TYPE i.", "TYPES b TYPE c LENGTH 2.", "TYPES END OF ty_s.",
    "TYPES ints TYPE STANDARD TABLE OF i WITH DEFAULT KEY.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.",
    "TYPES n TYPE i.", "TYPES m TYPE p LENGTH 8 DECIMALS 2.", "TYPES s TYPE ty_s.", "TYPES l TYPE ints.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA h TYPE hsh.", "DATA l TYPE ints.", "DATA e TYPE STANDARD TABLE OF ty_s WITH EMPTY KEY.",
    "SORT t.", "SORT h DESCENDING.", "SORT l STABLE.", "SORT e.", "SORT t BY n DESCENDING k+1(1) m.",
    "SORT t DESCENDING BY s ASCENDING s-b table_line.", "SORT h BY l.", "SORT l BY table_line DESCENDING.",
  ].join("\n"), false],
  ["table functions in every form", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_s.", "TYPES a TYPE i.", "TYPES b TYPE c LENGTH 2.", "TYPES END OF ty_s.",
    "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES s TYPE ty_s.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.", "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k n.",
    "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA c TYPE c LENGTH 3.", "DATA x TYPE i.",
    "DATA l TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "IF line_exists( t[ 1 ] ) AND NOT line_exists( u[ KEY primary_key INDEX x + 1 ] ).", "ENDIF.",
    "WHILE line_exists( l[ c ] ) OR line_exists( l[ table_line = x * 2 ] ).", "x = x + 1.", "ENDWHILE.",
    "x = line_index( t[ k+1(1) = c s-a = 2 ] ) + lines( t ).", "x = line_index( u[ TABLE KEY primary_key k = c ] ).",
    "x = line_index( u[ KEY primary_key COMPONENTS k = c n = x ] ).", "x = line_index( h[ k = 'b' ] ).",
    "IF line_index( h[ n = x ] ) < 0 AND line_exists( h[ TABLE KEY primary_key k = c ] ).", "ENDIF.",
    "DATA ll LIKE STANDARD TABLE OF l WITH EMPTY KEY.", "IF line_exists( ll[ 1 ][ x + 2 ] ).", "ENDIF.",
    "x = line_index( ll[ x ][ table_line = 2 ] ).", "DATA s TYPE string.",
    "s = |{ line_index( h[ k = 'b' ] ) }{ x WIDTH = line_index( ll[ x ][ table_line = 2 ] ) }|.",
  ].join("\n"), false],
  ["table functions not compiled yet", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA ll TYPE STANDARD TABLE OF ints WITH EMPTY KEY.",
    "IF line_exists( t[ (`K`) = `a` ] ).", "ENDIF.",
  ].join("\n"), true],
  ["table expressions that are read", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE c LENGTH 3.", "TYPES l TYPE ints.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.", "DATA c TYPE c LENGTH 3.", "DATA x TYPE i.",
    "w = t[ 1 ].", "c = h[ k = t[ x + 1 ]-k ]-k.", "x = t[ k = c ]-l[ 2 ] + 1.", "c = w-l[ 1 ].",
    "IF x = 1 OR t[ 2 ] = w.", "ENDIF.", "LOOP AT t[ 1 ]-l INTO x.", "ENDLOOP.",
  ].join("\n"), false],
  ["table expressions that are written", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE c LENGTH 3.", "TYPES l TYPE ints.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.", "DATA x TYPE i.",
    "t[ 1 ] = w.", "t[ x + 1 ]-k+1(1) = 'a'.", "t[ k = 'b' ]-l[ 2 ] += 1.", "h[ k = 'a' ]-l = w-l.", "CLEAR h[ k = 'a' ].",
  ].join("\n"), false],
  ["table expressions that are pointed at", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE c LENGTH 3.", "TYPES l TYPE ints.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "DATA t TYPE std.", "DATA h TYPE hsh.", "DATA x TYPE i.", "DATA d TYPE REF TO i.", "FIELD-SYMBOLS <x> TYPE i.",
    "ASSIGN t[ x + 1 ] TO FIELD-SYMBOL(<f>).", "ASSIGN h[ k = 'a' ]-l[ 2 ] TO <x> ELSE UNASSIGN.",
    "d = REF #( t[ 1 ]-l[ 2 ] ).", "DATA(e) = REF #( h[ k = 'a' ]-k ).",
  ].join("\n"), false],
  ["table expressions in VALUE and REF", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE c LENGTH 3.", "TYPES l TYPE ints.", "TYPES END OF ty_row.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.", "DATA t TYPE std.", "DATA w TYPE ty_row.",
    "DATA x TYPE i.", "DATA d TYPE REF TO i.", "x = VALUE #( t[ 1 ]-l[ 2 ] DEFAULT x + 1 ).",
    "w = VALUE #( t[ k = 'a' ] OPTIONAL ).", "x = 1 + VALUE i( t[ 1 ]-l[ 2 ] OPTIONAL ).",
    "d = REF #( t[ 1 ]-l[ 2 ] OPTIONAL ).",
  ].join("\n"), false],
  ["VALUE of structures and tables", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES rows TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "DATA w TYPE ty_row.", "DATA t TYPE rows.",
    "w = VALUE #( BASE w n = w-n + 1 ).", "t = VALUE #( BASE t ( w ) ( k = 'b' n = 2 ) ( LINES OF t ) ).",
    "t = VALUE rows( n = 1 ( k = 'c' ) ( k = 'd' ) ).", "INSERT VALUE #( k = 'e' ) INTO TABLE t.",
    "IF w = VALUE ty_row( k = 'a' ).", "ENDIF.",
  ].join("\n"), false],
  ["COND, SWITCH and LET", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES rows TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "DATA w TYPE ty_row.", "DATA t TYPE rows.",
    "DATA x TYPE i.", "DATA s TYPE string.",
    "x = COND #( WHEN x > 3 THEN x * 2 WHEN x = 1 AND s CS 'a' THEN x ELSE strlen( s ) ).",
    "s = SWITCH #( w-k WHEN 'ab' OR 'cd' THEN s WHEN 'ef' THEN 'x' ).",
    "w = COND #( LET h = x + 1 g = w IN WHEN h > 2 THEN VALUE #( k = g-k n = h ) ELSE w ).",
    "t = VALUE #( LET <h> = t[ 1 ] IN BASE t ( k = 'z' n = <h>-n ) ).",
    "t[ 1 ]-n = COND #( WHEN x = 0 THEN 1 ELSE x ).", "x = x + COND i( WHEN s = `` THEN 1 ).",
    "LOOP AT COND rows( WHEN x = 0 THEN t ) INTO w WHERE n > CONV i( LET q = x IN q ).", "ENDLOOP.",
  ].join("\n"), false],
  ["FOR and REDUCE", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY WITH NON-UNIQUE SORTED KEY s COMPONENTS n.",
    "DATA t TYPE rows.", "DATA u TYPE rows.", "DATA x TYPE i.",
    "t = VALUE #( FOR a IN u INDEX INTO i FROM 2 TO x WHERE ( n > x ) LET h = a-n * i IN ( k = a-k n = h ) ).",
    "t = VALUE rows( FOR <b> IN u USING KEY s STEP -1 FOR j = 1 THEN j * 2 UNTIL j > <b>-n ( <b> ) ).",
    "x = REDUCE #( INIT s = 0 q TYPE i FOR c IN t NEXT q = q + 1 s = s + c-n * q ).",
    "IF x > REDUCE i( INIT m = 0 FOR d = 1 WHILE d < 4 NEXT m = m + d ).", "ENDIF.",
    "u = VALUE #( FOR GROUPS g OF e IN t GROUP BY e-k ASCENDING",
    "  ( k = g n = REDUCE #( INIT o = 0 FOR f IN GROUP g NEXT o = o + f-n ) ) ).",
    "LOOP AT t INTO DATA(w) GROUP BY w-k.", "x = lines( VALUE rows( FOR v IN GROUP w ( v ) ) ).", "ENDLOOP.",
  ].join("\n"), false],
  ["CORRESPONDING", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_in.", "TYPES k TYPE c LENGTH 2.", "TYPES n TYPE i.", "TYPES END OF ty_in.",
    "TYPES ins TYPE STANDARD TABLE OF ty_in WITH EMPTY KEY.", "TYPES BEGIN OF ty_src.", "TYPES k TYPE c LENGTH 2.",
    "TYPES m TYPE i.", "TYPES t TYPE ins.", "TYPES END OF ty_src.", "TYPES BEGIN OF ty_dst.", "TYPES n TYPE i.",
    "TYPES k TYPE c LENGTH 2.", "TYPES l TYPE c LENGTH 2.", "TYPES t TYPE SORTED TABLE OF ty_in WITH UNIQUE KEY k.",
    "TYPES END OF ty_dst.", "TYPES srcs TYPE STANDARD TABLE OF ty_src WITH EMPTY KEY.",
    "TYPES dsts TYPE STANDARD TABLE OF ty_dst WITH EMPTY KEY.", "TYPES uniq TYPE HASHED TABLE OF ty_dst WITH UNIQUE KEY k.",
    "DATA a TYPE ty_src.", "DATA b TYPE ty_dst.", "DATA t TYPE srcs.", "DATA u TYPE dsts.", "DATA h TYPE uniq.",
    "b = CORRESPONDING #( a ).", "b = CORRESPONDING #( DEEP BASE ( b ) a ).", "b = CORRESPONDING #( t[ 1 ] MAPPING n = m l = k ).",
    "b = CORRESPONDING #( b MAPPING k = l l = k EXCEPT n ).", "b = CORRESPONDING #( a MAPPING l = k DEFAULT 'x' EXCEPT * ).",
    "u = CORRESPONDING #( t ).", "u = CORRESPONDING #( BASE ( u ) t MAPPING ( t = t MAPPING n = n EXCEPT k ) ).",
    "h = CORRESPONDING #( u DISCARDING DUPLICATES ).", "APPEND CORRESPONDING #( a ) TO u.",
    "ASSIGN u[ 1 ] TO FIELD-SYMBOL(<r>).", "<r> = CORRESPONDING #( b MAPPING l = k ).",
  ].join("\n"), false],
  ["FILTER", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 2.", "TYPES m TYPE c LENGTH 2.", "TYPES n TYPE i.",
    "TYPES END OF ty_row.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY WITH NON-UNIQUE SORTED KEY s COMPONENTS m.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY k m.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "TYPES ints TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.", "TYPES txts TYPE STANDARD TABLE OF string WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA l TYPE ints.", "DATA x TYPE txts.", "DATA n TYPE i.",
    "u = FILTER #( u WHERE k = 'a' AND m > 'b' ).", "u = FILTER #( u EXCEPT WHERE k <> 'a' AND m IS INITIAL ).",
    "h = FILTER #( h EXCEPT WHERE k = 'a' ).", "t = FILTER #( t USING KEY s WHERE m <= 'x' ).",
    "t = FILTER #( t IN u WHERE k = k AND m < m ).", "t = FILTER #( t EXCEPT IN h WHERE k = k ).",
    "h = FILTER #( h USING KEY primary_key IN t WHERE k = k ).", "t = FILTER #( t USING KEY s IN u WHERE m >= m ).",
    "x = FILTER txts( l WHERE table_line > n / 2 ).", "n = lines( FILTER #( l WHERE table_line = n ) ).",
  ].join("\n"), false],
  ["table expressions in the WHERE of MODIFY and DELETE", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "DATA l TYPE ints.", "DATA x TYPE i.",
    "DELETE l WHERE table_line = l[ 1 ].", "DELETE l FROM x WHERE table_line > l[ 1 ] + 1 AND table_line <> x.",
    "MODIFY l FROM l[ 2 ] TRANSPORTING table_line WHERE table_line = l[ x ].",
  ].join("\n"), false],
  ["calculations and subfields in a WHERE", [
    "REPORT zprobe.", "TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "DATA l TYPE ints.", "DATA x TYPE i.",
    "DATA s TYPE string.", "DATA p TYPE p LENGTH 5 DECIMALS 2.",
    "DELETE l WHERE table_line = x / 2 OR table_line = s+x(1).", "DELETE l FROM x WHERE table_line BETWEEN x AND p * 3.",
    "LOOP AT l INTO x WHERE table_line > s+1(1) + 1.", "ENDLOOP.",
  ].join("\n"), false],
  ["table statements not compiled yet", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k n.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA w TYPE ty_row.", "DATA c TYPE c LENGTH 2.", "DATA x TYPE string.",
    "DELETE t USING KEY (x) WHERE n = 1.",
    "SORT t AS TEXT BY k.",
  ].join("\n"), true],
  ["APPEND and INSERT not compiled yet", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE string.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA w TYPE ty_row.",
    "APPEND w TO t ASSIGNING FIELD-SYMBOL(<f>).", "INSERT INITIAL LINE INTO TABLE u ASSIGNING FIELD-SYMBOL(<g>).",
  ].join("\n"), true],
  ["APPEND and INSERT in all their forms", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY INITIAL SIZE 3.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.",
    "DATA l TYPE STANDARD TABLE OF i WITH EMPTY KEY.", "DATA s TYPE STANDARD TABLE OF string WITH EMPTY KEY.",
    "DATA c TYPE c LENGTH 3.", "DATA n TYPE i.",
    "sy-subrc = 1.", "sy-tabix = n.",
    "APPEND w TO u.", "APPEND INITIAL LINE TO t.", "APPEND c TO l.", "APPEND 7 / 2 TO l.", "APPEND c TO t.",
    "APPEND LINES OF u FROM 2 TO n TO t.", "APPEND LINES OF s TO l.", "APPEND w TO t SORTED BY n.",
    "INSERT LINES OF t INTO TABLE h.", "INSERT INITIAL LINE INTO TABLE h.", "INSERT CONV #( c ) INTO TABLE l.",
    "INSERT w INTO t INDEX n.", "INSERT LINES OF l INTO l INDEX 1 + n.", "INSERT INITIAL LINE INTO u INDEX 1.",
  ].join("\n"), false],
  ["COLLECT into every kind of table", [
    "REPORT zprobe.", "TYPES BEGIN OF ty_sum.", "TYPES p TYPE p LENGTH 8 DECIMALS 2.", "TYPES d TYPE decfloat34.",
    "TYPES END OF ty_sum.", "TYPES BEGIN OF ty_row.", "TYPES k TYPE c LENGTH 3.", "TYPES n TYPE i.", "TYPES s TYPE ty_sum.",
    "TYPES f TYPE f.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY k.", "TYPES hsh TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k n.",
    "TYPES std TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.",
    "DATA t TYPE std.", "DATA u TYPE srt.", "DATA h TYPE hsh.", "DATA w TYPE ty_row.",
    "DATA e TYPE STANDARD TABLE OF ty_sum WITH EMPTY KEY.", "DATA l TYPE STANDARD TABLE OF i WITH DEFAULT KEY.",
    "DATA m TYPE STANDARD TABLE OF int8 WITH EMPTY KEY.",
    "COLLECT w INTO t.", "COLLECT w INTO u.", "COLLECT w INTO h.", "COLLECT w-s INTO e.", "COLLECT 5 INTO l.",
    "COLLECT CONV int8( 2 ) INTO m.",
    "TYPES std2 TYPE STANDARD TABLE OF ty_row WITH NON-UNIQUE KEY k s-d.", "DATA t2 TYPE std2.", "COLLECT w INTO t2.",
  ].join("\n"), false],
  ["a sorted key of type p, rows that hold tables and comparisons of tables", [
    "REPORT zprobe.", "TYPES tab TYPE STANDARD TABLE OF string WITH EMPTY KEY.", "TYPES BEGIN OF ty_row.",
    "TYPES k TYPE p LENGTH 8 DECIMALS 2.", "TYPES END OF ty_row.",
    "TYPES srt TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY k.", "TYPES BEGIN OF ty.", "TYPES t TYPE tab.",
    "TYPES END OF ty.", "DATA x TYPE ty.", "DATA a TYPE tab.", "DATA b TYPE srt.",
    "DATA c TYPE STANDARD TABLE OF ty WITH EMPTY KEY.", "IF a = x-t.", "ENDIF.", "IF x-t = a.", "ENDIF.",
  ].join("\n"), false],
  ["a structure as an elementary operand", [
    "REPORT zprobe.", "TYPES: BEGIN OF ty, a TYPE c LENGTH 2, END OF ty.", "DATA x TYPE ty.", "DATA c TYPE c LENGTH 2.",
    "c = x.", "x = c.", "IF x = c.", "ENDIF.",
  ].join("\n"), false],
  ["a structured component and a group as the source of a move into a field", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.", "TYPES BEGIN OF t2.",
    "TYPES k TYPE i.", "TYPES s TYPE t1.", "INCLUDE TYPE t1 AS g RENAMING WITH SUFFIX _g.", "TYPES END OF t2.",
    "TYPES: BEGIN OF t3, o TYPE t2, END OF t3.", "DATA y TYPE t2.", "DATA z TYPE t3.", "DATA c TYPE c LENGTH 4.",
    "DATA n TYPE i.", "c = y-s.", "c = y-g.", "c = ( z-o-s ).", "c = z-o-g.", "n = z-o-s.",
  ].join("\n"), false],
  ["flat character-like structures as operands of the string statements", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.",
    "TYPES: BEGIN OF t2, k TYPE i, s TYPE t1, END OF t2.", "DATA x TYPE t1.", "DATA y TYPE t2.",
    "DATA c TYPE c LENGTH 4.", "DATA r TYPE string.", "DATA n TYPE i.",
    "CONCATENATE x c INTO r.", "CONCATENATE c r INTO x SEPARATED BY y-s.", "SPLIT r AT x INTO c y-s.",
    "CONDENSE x.", "TRANSLATE y-s TO UPPER CASE.", "TRANSLATE c USING x.", "OVERLAY x WITH c ONLY y-s.",
    "SHIFT x UP TO c.", "SHIFT x BY n PLACES.", "FIND x IN c MATCH COUNT n.", "REPLACE c IN x WITH y-s.",
    "REPLACE SECTION OFFSET 1 OF x WITH c.", "CLEAR x WITH 'a'.",
  ].join("\n"), false],
  ["flat character-like structures as operands of the string comparison operators", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.",
    "TYPES: BEGIN OF t2, k TYPE i, s TYPE t1, END OF t2.", "DATA x TYPE t1.", "DATA y TYPE t2.",
    "DATA c TYPE c LENGTH 4.", "DATA b TYPE abap_bool.",
    "IF x CO c.", "ENDIF.", "IF c CN x.", "ENDIF.", "IF x CA y-s.", "ENDIF.", "WHILE y-s NA x.", "ENDWHILE.",
    "IF x CS 'a'.", "ENDIF.", "b = xsdbool( c NS x ).", "IF x CP '*1'.", "ENDIF.", "IF y-s NP c.", "ENDIF.",
  ].join("\n"), false],
  ["strlen( ) and numofchar( ) of flat character-like structures", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.",
    "TYPES: BEGIN OF t2, k TYPE i, s TYPE t1, END OF t2.", "DATA x TYPE t1.", "DATA y TYPE t2.", "DATA n TYPE i.",
    "n = strlen( x ).", "n = numofchar( y-s ) * 2.", "IF strlen( x ) > 3.", "ENDIF.",
    "DO numofchar( x ) TIMES.", "ENDDO.",
  ].join("\n"), false],
  ["subfields of flat structures", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.",
    "TYPES: BEGIN OF t2, s TYPE t1, k TYPE i, z TYPE c LENGTH 2, END OF t2.", "DATA x TYPE t1.", "DATA y TYPE t2.",
    "DATA c TYPE c LENGTH 4.", "DATA n TYPE i.", "DATA o TYPE i VALUE 1.",
    "c = x+1(2).", "x+o(2) = c.", "c = y+1(3).", "y(3) = c.", "y-s+2(2) = n.", "n = x+2(2) * 3.", "CLEAR x+1(1).",
    "c = x+0(*).", "x(4) = c.", "c = y(*).", "IF x+o(1) = 'a'.", "ENDIF.",
    "CASE y+o(2).", "WHEN 'ab'.", "x+1 = c.", "ENDCASE.",
  ].join("\n"), false],
  ["DESCRIBE FIELD LENGTH IN CHARACTER MODE of flat character-like structures", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 2, b TYPE n LENGTH 2, END OF t1.",
    "TYPES: BEGIN OF t2, k TYPE i, s TYPE t1, d TYPE d, END OF t2.", "DATA x TYPE t1.", "DATA y TYPE t2.",
    "DATA n TYPE i.", "DATA c TYPE c LENGTH 4.",
    "DESCRIBE FIELD x LENGTH n IN CHARACTER MODE.", "DESCRIBE FIELD y-s LENGTH c IN CHARACTER MODE.",
    "DESCRIBE FIELD x LENGTH DATA(l) IN CHARACTER MODE.",
  ].join("\n"), false],
  ["DESCRIBE FIELD of structures with includes and groups, tables and references", [
    "REPORT zprobe.", "TYPES: BEGIN OF t1, a TYPE c LENGTH 1, b TYPE i, END OF t1.", "TYPES BEGIN OF t2.",
    "TYPES x TYPE x LENGTH 1.", "INCLUDE TYPE t1.", "INCLUDE TYPE t1 AS g RENAMING WITH SUFFIX _g.",
    "TYPES z TYPE string.", "TYPES END OF t2.", "TYPES: BEGIN OF t3, c TYPE c LENGTH 2, n TYPE n LENGTH 2, END OF t3.",
    "DATA x TYPE t2.", "DATA y TYPE t3.", "DATA tab TYPE STANDARD TABLE OF t1 WITH EMPTY KEY.", "DATA ref TYPE REF TO i.",
    "DATA n TYPE i.", "DATA c TYPE c LENGTH 1.",
    "DESCRIBE FIELD x TYPE c COMPONENTS n LENGTH n IN BYTE MODE DECIMALS n.", "DESCRIBE FIELD x-g TYPE c COMPONENTS n.",
    "DESCRIBE FIELD y LENGTH n IN CHARACTER MODE TYPE c.", "DESCRIBE FIELD tab TYPE c LENGTH n IN BYTE MODE.",
    "DESCRIBE FIELD ref TYPE DATA(t) COMPONENTS DATA(m) LENGTH DATA(l) IN BYTE MODE DECIMALS DATA(d).",
    "DESCRIBE FIELD n TYPE c COMPONENTS n.",
  ].join("\n"), false],
  ["CLEAR with an addition and of a subfield",
    "REPORT zprobe.\nDATA c TYPE c LENGTH 3.\nDATA x TYPE xstring.\nDATA b TYPE x LENGTH 1.\nDATA o TYPE i.\nCLEAR c WITH 'a'.\nCLEAR c+1(1).\nCLEAR c+o(1) WITH `b` IN CHARACTER MODE.\nCLEAR x WITH b IN BYTE MODE.", false],
  ["a move to a component", "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE i, END OF s.\ns-a = 1.", false],
  ["MOVE TO", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\nDATA s TYPE string.\nMOVE a TO b.\nMOVE EXACT a TO s.", false],
  ["MOVE PERCENTAGE", "REPORT zprobe.\nDATA c TYPE c LENGTH 4.\nMOVE c TO c PERCENTAGE 50.", true],
  ["a casting move", "REPORT zprobe.\nDATA a TYPE REF TO object.\nDATA b TYPE REF TO object.\na ?= b.", true],
  ["a move to an inline declaration", "REPORT zprobe.\nDATA(a) = 1.", false],
  ["a move to an inline declaration with FINAL", "REPORT zprobe.\nFINAL(a) = 1.", false],
  ["a chain of moves", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\na = b = 1.", false],
  ["a chain of moves of structures",
    "REPORT zprobe.\nTYPES: BEGIN OF ty, a TYPE i, END OF ty.\nDATA s TYPE ty.\nDATA t TYPE ty.\nDATA u TYPE ty.\nt = s = u.", false],
  ["a chain of moves to an inline declaration", "REPORT zprobe.\nDATA b TYPE i.\nDATA(a) = b = 1.", true],
  ["a move of a method call", "REPORT zprobe.\nDATA s TYPE string.\ns = dbmaxlen( s ).", true],
  ["WRITE of an i", "REPORT zprobe.\nDATA x TYPE i.\nWRITE x.", true],
  ["WRITE of a c", "REPORT zprobe.\nDATA x TYPE c LENGTH 3.\nWRITE x.", true],
  ["WRITE of a d", "REPORT zprobe.\nDATA x TYPE d.\nWRITE x.", true],
  ["WRITE of an xstring", "REPORT zprobe.\nDATA x TYPE xstring.\nWRITE x.", true],
  ["WRITE of sy-index", "REPORT zprobe.\nWRITE sy-index.", true],
  ["WRITE of a variable declared with LIKE", "REPORT zprobe.\nDATA a TYPE string.\nDATA b LIKE a.\nWRITE b.", true],
  ["WRITE of a constant", "REPORT zprobe.\nCONSTANTS c TYPE string VALUE `a`.\nWRITE c.", false],
  ["WRITE of a built-in data object", "REPORT zprobe.\nWRITE space.", false],
  ["WRITE of an expression", "REPORT zprobe.\nDATA x TYPE i.\nWRITE x + 1.", true],
  ["DATA of a reference", "REPORT zprobe.\nDATA x TYPE REF TO object.", true],
  ["DATA of a structure type", "REPORT zprobe.\nTYPES: BEGIN OF ty, a TYPE i, END OF ty.\nDATA x TYPE ty.", false],
  ["DATA with a constant as VALUE", "REPORT zprobe.\nCONSTANTS c TYPE i VALUE 1.\nDATA x TYPE i VALUE c.", false],
  ["DATA BEGIN OF", "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE i, END OF s.", false],
  ["DATA BEGIN OF nested, with includes and VALUE IS INITIAL", [
    "REPORT zprobe.", "TYPES: BEGIN OF inc, p TYPE c LENGTH 1, q TYPE i, END OF inc.", "DATA w TYPE inc.",
    "DATA BEGIN OF s.", "* a comment", "DATA a TYPE i VALUE IS INITIAL.", "INCLUDE TYPE inc.", "DATA BEGIN OF n.",
    "DATA k TYPE string.", "INCLUDE STRUCTURE w AS w RENAMING WITH SUFFIX _w.", "DATA END OF n.", "DATA END OF s.",
    "s-n-k = `x`.", "s-p = s-n-p_w.", "s-a = s-q + 1.",
  ].join("\n"), false],
  ["DATA BEGIN OF with a start value of a component",
    "REPORT zprobe.\nDATA: BEGIN OF s, a TYPE i VALUE 1, BEGIN OF n, b TYPE c LENGTH 1 VALUE 'x', END OF n, END OF s.", true],
  ["DATA BEGIN OF with another statement inside",
    "REPORT zprobe.\nDATA BEGIN OF s.\nCONSTANTS k TYPE i VALUE 1.\nDATA a TYPE i.\nDATA END OF s.", true],
  ["DATA BEGIN OF with OCCURS", "REPORT zprobe.\nDATA: BEGIN OF s OCCURS 0, a TYPE i, END OF s.", true],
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
  ["IF, ELSEIF and ELSE, nested, with empty branches", [
    "REPORT zprobe.",
    "DATA a TYPE i VALUE 2.", "DATA b TYPE c LENGTH 1 VALUE 'x'.",
    "IF a = 1.", "WRITE 'one'.", "ELSEIF a = 2.", "WRITE 'two'.", "ELSEIF a >= 2.", "ELSE.", "WRITE 'else'.", "ENDIF.",
    "IF a = 1.", "IF b = 'y'.", "ELSE.", "WRITE / 'inner'.", "ENDIF.", "ELSE.", "ENDIF.",
    "IF a = 2.", "ENDIF.",
  ].join("\n"), false],
  ["the relational operators in every spelling", [
    "REPORT zprobe.",
    "DATA a TYPE i.", "DATA s TYPE string.",
    "IF a = 1 OR a EQ 1 OR a <> 1 OR a NE 1 OR a >< 1 OR a < 1 OR a LT 1 OR a > 1 OR a GT 1.", "ENDIF.",
    "IF a <= 1 OR a LE 1 OR a =< 1 OR a >= 1 OR a GE 1 OR a => 1.", "ENDIF.",
    "IF s = 'x' AND s < `y` AND a = s AND 1 = a AND sy-index > 0.", "ENDIF.",
  ].join("\n"), false],
  ["NOT, AND, OR, EQUIV and parentheses", [
    "REPORT zprobe.",
    "DATA a TYPE i.", "DATA b TYPE i.",
    "IF a = 1 OR b = 2 AND a = 3 EQUIV b = 4 OR NOT a = 5.", "ENDIF.",
    "IF NOT ( a = 1 OR b = 2 ) AND NOT NOT a = 3 AND NOT NOT NOT ( b = 4 ).", "ENDIF.",
    "IF ( ( a = 1 ) ) EQUIV ( b = 2 EQUIV a = b ).", "ENDIF.",
  ].join("\n"), false],
  ["BETWEEN and NOT BETWEEN", [
    "REPORT zprobe.",
    "DATA a TYPE i.", "DATA c TYPE c LENGTH 4.",
    "IF a BETWEEN 1 AND 3.", "ENDIF.", "IF a NOT BETWEEN 1 AND c.", "ENDIF.", "IF NOT a BETWEEN c(1) AND c+1(2).", "ENDIF.",
  ].join("\n"), false],
  ["subfields and f in conditions", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 4.", "DATA s TYPE string.", "DATA f TYPE f.", "DATA g TYPE f.", "DATA i TYPE i.",
    "IF c+1(2) = 'ab' AND s+i(1) <> c(1).", "ENDIF.", "IF f < g OR f = 1 OR c(2) = s+1.", "ENDIF.",
    "WHILE c+i(1) = ' '.", "i = 3.", "ENDWHILE.",
  ].join("\n"), false],
  ["CASE with values, OR and WHEN OTHERS", [
    "REPORT zprobe.",
    "DATA a TYPE i.", "DATA t TYPE c LENGTH 3 VALUE '3'.",
    "DO 5 TIMES.", "a = sy-index.", "CASE a.", "WHEN 1 OR '2'.", "WRITE 'one or two'.", "WHEN t.", "WHEN 3 OR 4 OR t(1).",
    "WRITE 'four'.", "WHEN OTHERS.", "WRITE 'other'.", "ENDCASE.", "ENDDO.",
    "CASE t.", "WHEN '3  '.", "WRITE 'blanks'.", "ENDCASE.",
    "CASE a.", "WHEN OTHERS.", "WRITE 'only others'.", "ENDCASE.",
    "CASE a.", "ENDCASE.",
  ].join("\n"), false],
  ["CASE with statements before the first WHEN and a subfield as operand", [
    "REPORT zprobe.",
    "DATA c TYPE c LENGTH 3 VALUE 'abc'.", "DATA s TYPE string VALUE `abc`.", "DATA i TYPE i VALUE 1.",
    "CASE c+i(1).", "c = 'xyz'.", "WHEN 'b'.", "WRITE 'b'.", "WHEN c+1(1).", "WRITE 'y'.", "ENDCASE.",
    "CASE c(2).", "DATA d TYPE string.", "d = c.", "WHEN `xy`.", "ENDCASE.",
    "CASE s+1(1).", "s = `xyz`.", "WHEN 'b'.", "ENDCASE.",
    "CASE c+1.", "WHEN 'yz'.", "ENDCASE.",
  ].join("\n"), false],
  ["DO, DO n TIMES and sy-index", [
    "REPORT zprobe.",
    "DATA n TYPE i VALUE 3.", "DATA c TYPE c LENGTH 2 VALUE '2'.", "DATA s TYPE string.", "DATA i TYPE i.",
    "DO.", "IF sy-index > 2.", "EXIT.", "ENDIF.", "ENDDO.",
    "DO 3 TIMES.", "i = sy-index.", "ENDDO.", "DO n TIMES.", "DO c TIMES.", "s = sy-index.", "ENDDO.", "ENDDO.",
    "DO c(1) TIMES.", "ENDDO.", "DO -1 TIMES.", "ENDDO.", "DO 2147483648 TIMES.", "EXIT.", "ENDDO.",
  ].join("\n"), false],
  ["WHILE, EXIT, CONTINUE and CHECK in loops", [
    "REPORT zprobe.",
    "DATA i TYPE i.",
    "WHILE i < 10.", "i = sy-index.", "CHECK i <> 2.", "IF i = 3.", "CONTINUE.", "ENDIF.", "DO 2 TIMES.", "CHECK i > 4.",
    "IF i = 5.", "EXIT.", "ENDIF.", "CONTINUE.", "ENDDO.", "IF i > 6.", "EXIT.", "ENDIF.", "ENDWHILE.",
  ].join("\n"), false],
  ["CHECK, EXIT and RETURN outside loops in several blocks", [
    "REPORT zprobe.",
    "DATA i TYPE i.",
    "CHECK i = 1.", "WRITE 'a'.",
    "START-OF-SELECTION.", "CHECK i = 0.", "IF i = 0.", "EXIT.", "ENDIF.",
    "START-OF-SELECTION.", "IF i = 1.", "RETURN.", "ENDIF.", "CHECK i = 2.", "WRITE 'c'.",
  ].join("\n"), false],
  ["ASSERT", "REPORT zprobe.\nDATA i TYPE i.\nASSERT i = 0.\nASSERT i = 0 AND NOT i = 1.", false],
  ["TRY with CATCH clauses, CLEANUP and RETRY", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA s TYPE string VALUE `x`.",
    "TRY.", "i = s.", "CATCH cx_sy_conversion_error cx_sy_arithmetic_error.", "WRITE 'caught'.",
    "IF s = `x`.", "s = `1`.", "RETRY.", "ENDIF.", "CATCH cx_root.", "CLEANUP.", "WRITE 'cleanup'.", "ENDTRY.",
    "TRY.", "ENDTRY.", "TRY.", "i = 1.", "CLEANUP.", "ENDTRY.",
    "TRY.", "CATCH cx_sy_conversion_no_number.", "ENDTRY.",
  ].join("\n"), false],
  ["jumps out of TRY blocks", [
    "REPORT zprobe.",
    "DATA i TYPE i.",
    "DO 3 TIMES.", "TRY.", "IF sy-index = 1.", "CONTINUE.", "ENDIF.", "TRY.", "EXIT.", "CATCH cx_root.", "CHECK i = 1.",
    "ENDTRY.", "CATCH cx_root.", "RETURN.", "ENDTRY.", "ENDDO.",
    "TRY.", "CHECK i = 1.", "DO.", "TRY.", "EXIT.", "CLEANUP.", "ENDTRY.", "ENDDO.", "ENDTRY.",
    "START-OF-SELECTION.",
    "TRY.", "CHECK i = 1.", "ENDTRY.",
    "WHILE i = 0.", "TRY.", "TRY.", "EXIT.", "ENDTRY.", "CATCH cx_root.", "ENDTRY.", "ENDWHILE.",
  ].join("\n"), false],
  ["variables declared in nested blocks", [
    "REPORT zprobe.",
    "DATA a TYPE i.",
    "IF a = 0.", "DATA b TYPE string VALUE `b`.", "ELSE.", "DATA c TYPE i VALUE 3.", "ENDIF.",
    "DO 1 TIMES.", "DATA d TYPE string.", "ENDDO.", "WHILE a = 1.", "DATA e TYPE i.", "ENDWHILE.",
    "CASE a.", "DATA f TYPE i.", "WHEN 1.", "DATA g TYPE i.", "WHEN OTHERS.", "DATA h TYPE i.", "ENDCASE.",
    "TRY.", "DATA k TYPE i.", "CATCH cx_root.", "DATA l TYPE i.", "CLEANUP.", "DATA m TYPE i.", "ENDTRY.",
    "WRITE b.",
  ].join("\n"), false],
  ["predicates", "REPORT zprobe.\nDATA a TYPE i.\nIF a IS INITIAL.\nENDIF.\nIF a IN a.\nENDIF.", true],
  ["IN a ranges table", [
    "REPORT zprobe.", "DATA a TYPE i.", "DATA r TYPE RANGE OF i.", "DATA t TYPE STANDARD TABLE OF i WITH EMPTY KEY.",
    "IF a IN r.", "ENDIF.", "IF a + 1 NOT IN r.", "ENDIF.", "LOOP AT t INTO a WHERE table_line IN r.", "ENDLOOP.",
  ].join("\n"), false],
  ["the string operators and sy-fdpos",
    "REPORT zprobe.\nDATA s TYPE string.\nDATA k TYPE i.\nIF s CO 'ab' OR s CS 'a'.\nk = sy-fdpos.\nENDIF.", false],
  ["a constant in a condition", "REPORT zprobe.\nDATA a TYPE i.\nIF a = abap_true.\nENDIF.", false],
  ["findings in every part of an IF",
    "REPORT zprobe.\nDATA a TYPE i.\nIF a IS INITIAL.\nWRITE 1.\nELSEIF sy-dbcnt = 1.\nWRITE 'a' COLOR 1.\nELSE.\nWRITE a.\nENDIF.", true],
  ["findings in every part of a CASE", [
    "REPORT zprobe.", "DATA a TYPE i.",
    "CASE sy-dbcnt.", "WRITE 1.", "WHEN space OR 1.", "WRITE a.", "WHEN OTHERS.", "WRITE 2.", "ENDCASE.",
  ].join("\n"), true],
  ["DO VARYING", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\nDO 2 TIMES VARYING a FROM b NEXT b.\nENDDO.", true],
  ["WHILE VARY", "REPORT zprobe.\nDATA a TYPE i.\nDATA b TYPE i.\nWHILE a = 0 VARY a FROM b NEXT b.\nENDWHILE.", true],
  ["CHECK of a field", "REPORT zprobe.\nDATA a TYPE c LENGTH 1.\nCHECK a.", true],
  ["ASSERT with additions", "REPORT zprobe.\nDATA a TYPE i.\nASSERT FIELDS a CONDITION a = 1.", true],
  ["CATCH INTO and BEFORE UNWIND", [
    "REPORT zprobe.", "DATA x TYPE REF TO cx_root.",
    "TRY.", "CATCH BEFORE UNWIND cx_root INTO x.", "RESUME.", "ENDTRY.",
  ].join("\n"), true],
  ["CLEANUP INTO", "REPORT zprobe.\nDATA x TYPE REF TO cx_root.\nTRY.\nCLEANUP INTO x.\nENDTRY.", true],
  ["arithmetic in moves, by the priorities of the operators", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA j TYPE i VALUE 3.", "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA f TYPE f.",
    "DATA s TYPE string VALUE `12`.", "DATA c TYPE c LENGTH 4 VALUE '1234'.", "DATA i8 TYPE int8.",
    "i = i + 1.", "i = j - 2 * 3.", "i = ( j - 2 ) * 3.", "p = j / 4.", "i = j DIV 2 + j MOD 2.", "f = j ** 2 ** 3.",
    "i = - j.", "i = + j.", "i = - - j.", "i = -7 + j.", "i = - 7 + j.", "i = j - -7.", "f = - j ** 2.",
    "f = j ** - j ** 2.", "i = s + c.", "i = 'ab' + 1.", "i = c+1(2) * c(1).", "i8 = 2147483648 * j.",
    "i = ( ( j ) ) + ( 1 ).", "p = ( j + 1 ) / ( j - 1 ) * 2.", "i = sy-index + 1.",
  ].join("\n"), false],
  ["the assignment operators", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA c TYPE c LENGTH 4.",
    "i += 1.", "i -= 2 * i.", "p *= i + 1.", "p /= 3.", "c+1(2) += 5.",
  ].join("\n"), false],
  ["built-in functions in moves", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA f TYPE f.", "DATA s TYPE string VALUE `abc`.", "DATA c TYPE c LENGTH 4 VALUE 'ab'.",
    "i = abs( i ).", "i = abs( i - 1 ).", "f = sqrt( f + 1 ).", "i = ipow( base = i exp = 2 ).",
    "i = strlen( s ) + strlen( c ).", "i = strlen( c+1(2) ).", "i = strlen( 'ab ' ).",
    "f = - sqrt( abs( i ) ) ** 2.", "i = abs( c ).",
  ].join("\n"), false],
  ["arithmetic in comparisons", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA c TYPE c LENGTH 4 VALUE '12'.",
    "IF i + 1 > 2 OR 2 * i = p OR i <> - i.", "ENDIF.", "IF abs( i ) = 2 AND sqrt( p ) < 1 AND strlen( c ) >= i.", "ENDIF.",
    "IF abs( i ) = i + 1.", "ENDIF.", "IF ipow( base = 2 exp = i ) > 4.", "ENDIF.", "IF abs( i + 1 ) > 0.", "ENDIF.",
    "IF c+1(1) * 2 > i AND abs( c(1) ) = 1.", "ENDIF.", "WHILE i * 2 < 10.", "i += 1.", "ENDWHILE.",
    "CHECK i - 1 > 0.", "ASSERT i * i >= 0.",
  ].join("\n"), false],
  ["arithmetic in BETWEEN", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA c TYPE c LENGTH 4 VALUE '12'.",
    "IF i BETWEEN 1 AND i * 2.", "ENDIF.", "IF i + 1 NOT BETWEEN + c(1) AND 3.", "ENDIF.",
    "IF NOT abs( i ) BETWEEN 1 AND c+1(1).", "ENDIF.", "IF i BETWEEN abs( i ) AND - i.", "ENDIF.",
  ].join("\n"), false],
  ["arithmetic and functions in CASE", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA c TYPE c LENGTH 4 VALUE '12'.", "DATA s TYPE string VALUE `abc`.",
    "CASE i + 1.", "WHEN 1.", "WHEN c(1) OR strlen( s ).", "WHEN abs( i ).", "ENDCASE.",
    "CASE abs( i ).", "WHEN 1.", "ENDCASE.", "CASE strlen( c+1(2) ).", "WHEN sqrt( i ).", "ENDCASE.",
    "CASE c+1(1) * 2.", "i = 3.", "WHEN i.", "ENDCASE.",
  ].join("\n"), false],
  ["arithmetic in DO n TIMES", [
    "REPORT zprobe.",
    "DATA i TYPE i VALUE 2.", "DATA c TYPE c LENGTH 2 VALUE '3'.",
    "DO i + 1 TIMES.", "ENDDO.", "DO abs( i ) TIMES.", "ENDDO.", "DO c(1) * i TIMES.", "DO strlen( c ) TIMES.", "ENDDO.", "ENDDO.",
  ].join("\n"), false],
  ["arithmetic in TRY and in several blocks", [
    "REPORT zprobe.",
    "DATA i TYPE i.", "DATA c TYPE c LENGTH 4.",
    "TRY.", "i = 1 / i.", "CATCH cx_sy_zerodivide.", "c+1(1) = i + c+2(1).", "ENDTRY.",
    "START-OF-SELECTION.", "IF strlen( c+i(1) ) = i * 2.", "ENDIF.", "i = c+1(2) + c+1(2).",
  ].join("\n"), false],
  ["a constant in an expression", "REPORT zprobe.\nCONSTANTS k TYPE i VALUE 1.\nDATA i TYPE i.\ni = i + k.", false],
  ["a component in an expression", "REPORT zprobe.\nDATA: BEGIN OF b, a TYPE i, END OF b.\nDATA i TYPE i.\ni = b-a + 1.", false],
  ["another system field in an expression", "REPORT zprobe.\nDATA i TYPE i.\ni = sy-dbcnt * 2.", true],
  ["another built-in function in an expression", "REPORT zprobe.\nDATA i TYPE i.\ni = dbmaxlen( `a` ) + 1.", true],
  ["a string function in an expression", "REPORT zprobe.\nDATA i TYPE i.\nDATA s TYPE string.\ni = dbmaxlen( s ) + 1.", true],
  ["a bit operator", "REPORT zprobe.\nDATA x TYPE x LENGTH 1.\nx = x BIT-AND x.", false],
  ["strlen( ) of a chain", "REPORT zprobe.\nDATA i TYPE i.\nDATA s TYPE string.\ni = strlen( s && s ).", false],
  ["findings in both sides of an expression",
    "REPORT zprobe.\nCONSTANTS k TYPE i VALUE 1.\nDATA i TYPE i.\ni = sy-dbcnt + k * abs( space ) + ipow( base = k exp = sy-dbcnt ).", true],
  ["a utclong value against an arithmetic CASE operand",
    "REPORT zprobe.\nDATA i TYPE i.\nDATA u TYPE utclong.\nCASE i + 1.\nWHEN u.\nENDCASE.", true],
  ["a calculated comparison and a calculation with a component",
    "REPORT zprobe.\nCONSTANTS k TYPE i VALUE 1.\nDATA: BEGIN OF b, a TYPE i, END OF b.\nIF k + 1 > b-a.\nENDIF.\nb-a = k * 2.", false],
] as const) {
  test(`the compiler ${refused ? "refuses" : "compiles"} the report: ${name}`, () => {
    assertGolden(`report ${name}`, report(source), "zprobe", refused);
  });
}

/** A package of the class ZCL_PROBE with that source, laid out as the example classrun. */
function klass(source: string): string {
  const dir = out();
  const src = path.join(dir, "src");
  fs.cpSync(example("classrun"), dir, { recursive: true });
  fs.rmSync(path.join(src, "zcl_hello.clas.abap"));
  fs.rmSync(path.join(src, "zcl_hello.clas.xml"));
  fs.writeFileSync(path.join(src, "zcl_probe.clas.abap"), source);
  fs.writeFileSync(path.join(src, "zcl_probe.clas.xml"),
    fs.readFileSync(path.join(example("classrun"), "src", "zcl_hello.clas.xml"), "utf-8").replace(/ZCL_HELLO/g, "ZCL_PROBE"));
  return dir;
}

/**
 * A class root running body as IF_OO_ADT_CLASSRUN~MAIN; definition goes into its public section, implementation
 * after MAIN.
 */
const classrun = (body: string, definition = "", implementation = "") => `CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
${definition}
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
${body}
  ENDMETHOD.
${implementation}
ENDCLASS.
`;

test("the compiler compiles the example classrun", () => {
  assertGolden("example classrun", example("classrun"), "zcl_hello", false);
});

for (const [name, source, refused] of [
  ["an empty MAIN", classrun(""), false],
  ["out->write of literals, with and without a name",
    classrun("out->write( 'Hello' ). out->write( data = `v` name = 'n' ). out->write( data = 'v' name = `` )."), false],
  ["out->write of variables of every kind but f and decfloat", classrun([
    "DATA c TYPE c LENGTH 3 VALUE 'ab'.", "DATA n TYPE n LENGTH 4 VALUE '12'.", "DATA p TYPE p LENGTH 8 DECIMALS 2.",
    "DATA d TYPE d.", "DATA t TYPE t.", "DATA i TYPE i VALUE -7.", "DATA i8 TYPE int8.", "DATA x TYPE x LENGTH 2.",
    "DATA xs TYPE xstring.", "DATA s TYPE string VALUE `s`.", "DATA u TYPE utclong.",
    "out->write( c ). out->write( n ). out->write( p ). out->write( d ). out->write( t ). out->write( i ).",
    "out->write( i8 ). out->write( x ). out->write( xs ). out->write( s ). out->write( u ).",
    "out->write( data = i name = s ). out->write( data = c name = `` ).",
  ].join("\n")), false],
  ["out->write of a subfield and sy-index",
    classrun("DATA c TYPE c LENGTH 6 VALUE 'abcdef'.\nDATA s TYPE string VALUE `name`.\nout->write( c+1(2) ).\nDO 2 TIMES.\nout->write( data = sy-index name = s ).\nENDDO."), false],
  ["statements of a report in MAIN", classrun([
    "DATA i TYPE i.", "DATA r TYPE i.", "i = 3.", "r = i * 2 + abs( i ).",
    "IF r > 5. out->write( r ). ELSE. RETURN. ENDIF.",
    "DO 3 TIMES. CHECK sy-index > 1. out->write( sy-index ). ENDDO.",
    "TRY. r = 1 / 0. CATCH cx_sy_zerodivide. out->write( 'zero' ). ENDTRY.",
    "CHECK i = 4. out->write( 'not reached' ).",
  ].join("\n")), false],
  ["out->write of f", classrun("DATA f TYPE f.\nout->write( f )."), true],
  ["out->write of decfloat34 with a name", classrun("DATA x TYPE decfloat34.\nout->write( data = x name = `x` )."), true],
  ["out->write of a constant and of an expression",
    classrun("DATA s TYPE string.\nout->write( abap_true ). out->write( |a| ). out->write( name = s && s data = 1 )."), false],
  ["another call",
    classrun("helper( ). out->write( 'a' )->write( 'b' ).", "    METHODS helper.", "  METHOD helper.\n  ENDMETHOD."), true],
  ["a method hiding a built-in function", classrun("DATA i TYPE i.\ni = abs( i ) + 1.",
    "    METHODS abs IMPORTING val TYPE i RETURNING VALUE(r) TYPE i.", "  METHOD abs.\n  ENDMETHOD."), true],
  ["a LOOP AT … ASSIGNING in a method that appends to its table: slots",
    classrun("DATA t TYPE ty_t.\nfill( CHANGING t = t ).",
      "    TYPES ty_t TYPE STANDARD TABLE OF i WITH EMPTY KEY.\n    CLASS-METHODS fill CHANGING t TYPE ty_t.",
      "  METHOD fill.\n    APPEND 1 TO t.\n    LOOP AT t ASSIGNING FIELD-SYMBOL(<r>).\n      IF <r> < 3.\n" +
      "        APPEND <r> + 1 TO t.\n      ENDIF.\n    ENDLOOP.\n  ENDMETHOD."), false],
  ["WRITE in a class", classrun("WRITE 'a'."), true],
  ["a class not implementing IF_OO_ADT_CLASSRUN",
    "CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.\n  PUBLIC SECTION.\n    METHODS run.\nENDCLASS.\nCLASS zcl_probe IMPLEMENTATION.\n  METHOD run.\n  ENDMETHOD.\nENDCLASS.\n", true],
  ["an abstract class", classrun("").replace("PUBLIC FINAL", "PUBLIC ABSTRACT"), true],
  ["a subclass with a constructor and findings in MAIN",
    classrun("WRITE 'a'.", "    METHODS constructor.", "  METHOD constructor.\n    super->constructor( ).\n  ENDMETHOD.")
      .replace("PUBLIC FINAL", "PUBLIC FINAL INHERITING FROM cx_static_check"), true],
] as const) {
  test(`the compiler ${refused ? "refuses" : "compiles"} the class root: ${name}`, () => {
    assertGolden(`class ${name}`, klass(source), "zcl_probe", refused);
  });
}

// The cells of the rule tables (test/cells): a report whose blocks are cells, each in a function of its own.
for (const [name, input, root, refused] of [
  ["one cell", () => report("REPORT zprobe.\nDATA s TYPE string VALUE `a`.\nWRITE s."), "zprobe", false],
  ["several cells with data, control flow and CHECK", () => report([
    "REPORT zprobe.", "DATA a TYPE i VALUE 1.",
    "START-OF-SELECTION.", "DATA b TYPE p LENGTH 8 DECIMALS 2 VALUE '1.5'.", "DATA c TYPE c LENGTH 3.",
    "IF b > 1. DATA d TYPE string VALUE `d`. c = d. ENDIF.", "CHECK b > 2.", "c = 'x'.",
    "START-OF-SELECTION.",
    "START-OF-SELECTION.", "DATA e TYPE i.", "TRY. e = 1 / 0. CATCH cx_sy_zerodivide. e = -1. ENDTRY.",
    "DO 3 TIMES. e = e + sy-index. ENDDO.",
  ].join("\n")), "zprobe", false],
  ["a class root", () => example("classrun"), "zcl_hello", true],
] as const) {
  test(`the compiler ${refused ? "refuses" : "builds"} the cells: ${name}`, () => {
    assertGolden(`cells ${name}`, input(), root, refused, true);
  });
}

// The reading of the dump (ZABAP2G_DUMP=>READ): what it read, written again by ZABAP2G_DUMP=>WRITE, is the dump as
// the frontend wrote it. The nodes are written by walking the index of the children from the roots of the files, so
// the index is checked too, and references.tsv from the definitions of the tokens, in their order.

// The round trip runs in the report ZABAP2G_ROUNDTRIP (test/abap_roundtrip), compiled by abap2go with the compiler's
// classes, once for all tests.
let roundTripExe: string | undefined;

/** Checks that the round trip of the dump in dir gives its files back. */
function assertRoundTrip(dir: string): void {
  roundTripExe ??= build({ inputs: [path.join(ROOT, "compiler"), path.join(ROOT, "test", "abap_roundtrip")],
    root: "ZABAP2G_ROUNDTRIP", out: out(), linkRuntime: true });
  const back = path.join(dir, "back");
  fs.mkdirSync(back);
  const result = spawnSync(roundTripExe, [], { cwd: dir, encoding: "utf-8" });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.ok(!fs.existsSync(path.join(dir, "refused.txt")), "the reader refuses the dump");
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
    types: [["id", "kind", "length", "decimals", "text", "row", "access", "unique", "same"], [
      { id: "1", kind: "c", length: "10", decimals: "", text: "", same: "1" },
      { id: "2", kind: "p", length: "8", decimals: "0", text: "", same: "2" },
      { id: "3", kind: "string", length: "", decimals: "", text: "", same: "3" },
      { id: "4", kind: "other", length: "", decimals: "", text: "Structure:\n  a\tb \ \r", same: "4" },
      { id: "5", kind: "structure", length: "", decimals: "", text: "", same: "5" },
      { id: "6", kind: "table", length: "", decimals: "", text: "Table:\n\tsorted", row: "5", access: "sorted", unique: "X", same: "6" },
      { id: "7", kind: "table", length: "", decimals: "", text: "Table", row: "3", access: "standard", same: "7" },
    ]],
    components: [["structure", "name", "type", "group"], [
      { structure: "5", name: "a\tb", type: "1" },
      { structure: "5", name: "c", type: "3" },
      { structure: "5", name: "g", type: "5", group: "2" },
    ]],
    keys: [["table", "key", "component"], [
      { table: "6", component: "c" },
      { table: "6", component: "a\tb" },
      { table: "6", key: "s\tk", component: "sub-c" },
    ]],
    secondary_keys: [["table", "name", "access", "unique"], [{ table: "6", name: "s\tk", access: "hashed", unique: "X" }]],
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
