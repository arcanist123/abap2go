import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, runInFolder } from "./harness";

// The dataset statements of the subset (docs/bootstrap_subset.md, "Statements"; docs/spec/datasets.md): OPEN DATASET
// FOR INPUT and FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET, TRANSFER and CLOSE DATASET.
// The cells of datasets.tsv run each rule; these tests run them as the report ZABAP2G_MAIN will: a file read line by
// line and the lines joined, a text written, and the statements in a static method.

const hex = (text: string) => Buffer.from(text, "utf-8").toString("hex");
const text = (bytes: string | undefined) => bytes === undefined ? undefined : Buffer.from(bytes, "hex").toString("utf-8");

test("a file read line by line, joined and written to another", () => {
  const result = runInFolder("prog", `REPORT zprobe.
TYPES abap_bool TYPE c LENGTH 1.
CONSTANTS abap_true TYPE abap_bool VALUE \`X\`.
CONSTANTS abap_false TYPE abap_bool VALUE \` \`.
CONSTANTS input TYPE string VALUE \`compile.tsv\`.
CONSTANTS output TYPE string VALUE \`main.go\`.
DATA line TYPE string.
DATA all TYPE string.
DATA first TYPE abap_bool VALUE abap_true.
DATA length TYPE i.

START-OF-SELECTION.
  OPEN DATASET input FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  IF sy-subrc <> 0.
    WRITE / \`no input\`.
    RETURN.
  ENDIF.
  DO.
    READ DATASET input INTO line.
    IF sy-subrc <> 0.
      EXIT.
    ENDIF.
    IF first = abap_true.
      all = line.
      first = abap_false.
    ELSE.
      all = all && |\\n| && line.
    ENDIF.
  ENDDO.
  CLOSE DATASET input.
  OPEN DATASET output FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  TRANSFER all TO output NO END OF LINE.
  length = strlen( all ).
  TRANSFER |\\n// { length }| TO output.
  CLOSE DATASET output.
  WRITE / \`done\`.`, { "compile.tsv": hex("root\tcells\nZHELLO\tX\nä😀 \n") });
  assert.equal(result.stdout, "done\n", result.refused ?? result.failed);
  assert.equal(text(result.work?.["main.go"]), "root\tcells\nZHELLO\tX\nä😀 \n// 24\n");
});

test("a missing input file sets sy-subrc 8", () => {
  const result = runInFolder("prog", `REPORT zprobe.
CONSTANTS input TYPE string VALUE \`compile.tsv\`.

START-OF-SELECTION.
  OPEN DATASET input FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  IF sy-subrc <> 0.
    WRITE / \`no input\`.
  ENDIF.
  CLOSE DATASET input.`, {});
  assert.equal(result.stdout, "no input\n", result.refused ?? result.failed);
  assert.deepEqual(result.work, {});
});

test("the statements in static methods, the name and the text passed as parameters", () => {
  const result = runInFolder("clas", classrun(`DATA name TYPE string VALUE \`out.txt\`.
DATA s TYPE string VALUE \`one\`.
zcl_probe=>put( name = name text = s ).
s = \`two\`.
zcl_probe=>put( name = name text = s ).
CLEAR s.
zcl_probe=>get( EXPORTING name = name CHANGING text = s ).
out->write( s ).`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS put IMPORTING name TYPE string text TYPE string.
    CLASS-METHODS get IMPORTING name TYPE string CHANGING text TYPE string.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD put.
    OPEN DATASET name FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
    TRANSFER text TO name.
    CLOSE DATASET name.
  ENDMETHOD.
  METHOD get.
    OPEN DATASET name FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
    READ DATASET name INTO text.
    CLOSE DATASET name.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`), {});
  assert.equal(result.stdout, "two\n", result.refused ?? result.failed);
  assert.equal(text(result.work?.["out.txt"]), "two\n");
});

test("an exception of a dataset statement is caught by TRY, and a file left open is written at the end", () => {
  const result = runInFolder("prog", `REPORT zprobe.
CONSTANTS f TYPE string VALUE \`f.txt\`.
DATA s TYPE string.

START-OF-SELECTION.
  TRY.
      READ DATASET f INTO s.
    CATCH cx_sy_file_open_mode.
      WRITE / \`not open\`.
  ENDTRY.
  OPEN DATASET f FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  TRY.
      OPEN DATASET f FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
    CATCH cx_sy_file_open.
      WRITE / \`open already\`.
  ENDTRY.
  TRANSFER \`left open\` TO f.`, {});
  assert.equal(result.stdout, "not open\nopen already\n", result.refused ?? result.failed);
  assert.equal(text(result.work?.["f.txt"]), "left open\n");
});

test("dataset statements the compiler does not compile yet", () => {
  const result = runInFolder("prog", `REPORT zprobe.
TYPES BEGIN OF ty_s.
TYPES t TYPE string.
TYPES END OF ty_s.
CONSTANTS f TYPE string VALUE \`f.txt\`.
DATA s TYPE ty_s.
DATA c TYPE c LENGTH 5.
DATA msg TYPE string.

START-OF-SELECTION.
  OPEN DATASET f FOR APPENDING IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  OPEN DATASET f FOR INPUT IN BINARY MODE.
  OPEN DATASET f FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED MESSAGE msg.
  OPEN DATASET f FOR INPUT IN TEXT MODE ENCODING DEFAULT.
  READ DATASET f INTO s-t.
  READ DATASET f INTO c.
  TRANSFER c TO f.
  TRANSFER msg TO f LENGTH 2.
  CLOSE DATASET c.`, {});
  assert.ok(result.refused !== undefined, result.stdout);
  const findings = result.refused.split("\n").filter(line => /zprobe\.prog\.abap:\d+/.test(line))
    .map(line => line.replace(/^.*zprobe\.prog\.abap:(\d+):\d+: /, "$1: "));
  assert.deepEqual(findings, [
    "11: OPEN DATASET f FOR APPENDING IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are compiled yet",
    "12: OPEN DATASET f FOR INPUT IN BINARY MODE.: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are compiled yet",
    "13: OPEN DATASET f FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED MESSAGE msg.: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are compiled yet",
    "14: OPEN DATASET f FOR INPUT IN TEXT MODE ENCODING DEFAULT.: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are compiled yet",
    "15: s-t: only a variable of type string is compiled as the target of READ DATASET yet",
    "16: c: only a variable of type string is compiled as the target of READ DATASET yet",
    "17: c: an operand of another type than string is not compiled here yet",
    "18: TRANSFER msg TO f LENGTH 2.: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are compiled yet",
    "19: c: an operand of another type than string is not compiled here yet",
  ]);
});
