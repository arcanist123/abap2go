import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { execFileSync } from "node:child_process";
import { build, dump } from "../src/build";
import { classrun, run, tmp } from "./harness";

// The compiler compiling its own source (docs/compiler_roadmap.md, "The self-hosted compiler", step 4): the report
// ZABAP2G_MAIN and the classes of compiler/src compiled into one executable, which compiles a root of a dump in its
// working directory (docs/bootstrap_subset.md, "The entry point"). The first tests run the features its source needed
// last: IS INITIAL, the result of READ TABLE after the key, and templates and chains as actual parameters.

const COMPILER = path.join(__dirname, "..", "..", "compiler");

test("IS INITIAL and IS NOT INITIAL of string, i, c and a method's result", () => {
  const result = run("clas", classrun(`DATA s TYPE string.
DATA k TYPE i.
DATA c TYPE c LENGTH 2 VALUE \` \`.
IF s IS INITIAL AND k IS INITIAL AND c IS INITIAL.
  out->write( \`initial\` ).
ENDIF.
s = \` \`.
k = -1.
c = \` x\`.
IF s IS NOT INITIAL AND NOT k IS INITIAL AND c IS NOT INITIAL.
  out->write( \`not initial\` ).
ENDIF.
IF zcl_probe=>twice( k ) IS NOT INITIAL AND zcl_probe=>twice( 0 ) IS INITIAL.
  out->write( \`results\` ).
ENDIF.`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS twice IMPORTING k TYPE i RETURNING VALUE(r) TYPE i.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD twice.
    r = k + k.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, { stdout: "initial\nnot initial\nresults\n" });
});

test("READ TABLE with the result after the key", () => {
  const result = run("prog", `REPORT zprobe.
TYPES BEGIN OF ty_row.
TYPES name TYPE string.
TYPES n TYPE i.
TYPES END OF ty_row.
TYPES ty_rows TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY name.
DATA rows TYPE ty_rows.
DATA row TYPE ty_row.
DATA s TYPE string.

START-OF-SELECTION.
  row-name = \`b\`.
  row-n = 2.
  INSERT row INTO TABLE rows.
  CLEAR row.
  READ TABLE rows WITH TABLE KEY name = \`b\` INTO row.
  s = |{ sy-subrc } { row-n }|.
  WRITE / s.
  READ TABLE rows WITH TABLE KEY name = \`a\` TRANSPORTING NO FIELDS.
  s = |{ sy-subrc }|.
  WRITE / s.`);
  assert.deepEqual(result, { stdout: "0 2\n4\n" });
});

test("templates and chains as actual parameters", () => {
  const result = run("clas", classrun(`DATA n TYPE i VALUE 7.
DATA s TYPE string VALUE \`x\`.
DATA r TYPE string.
r = zcl_probe=>echo( |n = { n }| ).
out->write( r ).
r = zcl_probe=>echo( text = s && \`-\` && |{ n }| ).
out->write( r ).
r = zcl_probe=>echo( |\\t| ).
IF r = |\\t|.
  out->write( \`tab\` ).
ENDIF.`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS echo IMPORTING text TYPE string RETURNING VALUE(r) TYPE string.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD echo.
    r = text.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, { stdout: "n = 7\nx-7\ntab\n" });
});

/** Runs the compiled compiler in dir on root and returns main.go, or the text of refused.txt. */
function compileIn(exe: string, dir: string, root: string): { go?: string; refused?: string } {
  fs.writeFileSync(path.join(dir, "compile.tsv"), `root\tcells\n${root}\t\n`);
  for (const file of ["main.go", "refused.txt"]) {
    fs.rmSync(path.join(dir, file), { force: true });
  }
  execFileSync(exe, [], { cwd: dir, timeout: 300_000 });
  const read = (file: string) => fs.existsSync(path.join(dir, file)) ? fs.readFileSync(path.join(dir, file), "utf-8") : undefined;
  return { go: read("main.go"), refused: read("refused.txt") };
}

test("the compiled compiler compiles its own source into the same Go", () => {
  const out = fs.mkdtempSync(path.join(tmp, "self-"));
  try {
    const exe = build({ inputs: [COMPILER], root: "ZABAP2G_MAIN", out: path.join(out, "stage1"), linkRuntime: true });
    const stage1 = fs.readFileSync(path.join(out, "stage1", "cmd", "zabap2g_main", "main.go"), "utf-8");
    const work = path.join(out, "work");
    dump([COMPILER], work);
    const stage2 = compileIn(exe, work, "ZABAP2G_MAIN");
    assert.equal(stage2.refused, undefined);
    assert.ok(stage2.go === stage1, "the compiled compiler writes other Go for its own source");
    assert.deepEqual(compileIn(exe, work, "ZNOPE"),
      { go: undefined, refused: "root ZNOPE: no program or class of that name in the packages\n" });
  } finally {
    fs.rmSync(out, { recursive: true, force: true });
  }
});
