import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { compileWithAbap } from "../src/abap_compiler";
import { dump } from "../src/build";
import { BuildError } from "../src/errors";
import { classrun, run, tmp } from "./harness";

// The compiler compiling its own source (docs/compiler_roadmap.md, "The self-hosted compiler", steps 4 and 5): the
// report ZABAP2G_MAIN and the classes of compiler/src compiled into one executable, which compiles a root of a dump in
// its working directory (docs/bootstrap_subset.md, "The entry point"). The first tests run the features its source needed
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

// The fixed point (docs/bootstrap_subset.md, "The seed"): the seed binary, built from compiler/seed/main.go, compiles
// the compiler's source into that same Go. The binary of what it writes is then the seed binary itself, so each later
// stage writes it again. When this fails after a change of compiler/src, `npm run seed` writes the seed again.

test("the seed compiles the compiler's source into the seed", () => {
  const work = fs.mkdtempSync(path.join(tmp, "self-"));
  try {
    dump([COMPILER], work);
    const go = compileWithAbap(work, "ZABAP2G_MAIN", false);
    assert.ok(go === fs.readFileSync(path.join(COMPILER, "seed", "main.go"), "utf-8"),
      "the seed is not what the compiler writes for its own source: run npm run seed");
    assert.throws(() => compileWithAbap(work, "ZNOPE", false),
      (e: unknown) => e instanceof BuildError && e.message === "root ZNOPE: no program or class of that name in the packages");
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});
