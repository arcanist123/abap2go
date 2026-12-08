import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// MOVE source TO target and MOVE EXACT source TO target: per the ABAP keyword documentation the first works as
// target = source and the second as target = EXACT #( source ), the target left as it was when EXACT raises. The
// cells of the conversion and exact_*.tsv tables run the conversions; these tests run the statement's forms.

test("MOVE and MOVE EXACT", () => {
  const result = run("prog", `REPORT zprobe.
TYPES BEGIN OF ty_s.
TYPES a TYPE i.
TYPES t TYPE string.
TYPES END OF ty_s.
DATA a TYPE i VALUE 7.
DATA b TYPE i.
DATA n TYPE n LENGTH 4.
DATA s TYPE string.
DATA c TYPE c LENGTH 6 VALUE 'abcdef'.
DATA st1 TYPE ty_s.
DATA st2 TYPE ty_s.

START-OF-SELECTION.
  MOVE a TO b.
  s = b.
  WRITE / s.
  MOVE a TO n.
  s = n.
  WRITE / s.
  MOVE 'xy ' TO s.
  s = |[{ s }]|.
  WRITE / s.
  MOVE strlen( s ) TO b.
  s = b.
  WRITE / s.
  MOVE c+2(3) TO s.
  WRITE / s.
  MOVE a TO c+1(2).
  s = c.
  WRITE / s.
  MOVE EXACT a TO n.
  s = n.
  WRITE / s.
  st1-a = 3.
  st1-t = \`three\`.
  MOVE st1 TO st2.
  WRITE / |{ st2-a } { st2-t }|.
  b = 1.
  TRY.
      MOVE EXACT \`7.5\` TO b.
    CATCH cx_sy_conversion_rounding.
      WRITE / |rounding, kept { b }|.
  ENDTRY.`);
  assert.deepEqual(result, {
    stdout: "7\n0007\n[xy]\n4\ncde\na7 def\n0007\n3 three\nrounding, kept 1\n",
  });
});

test("MOVE the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA c TYPE c LENGTH 6.
DATA d TYPE c LENGTH 6.

START-OF-SELECTION.
  MOVE c TO d PERCENTAGE 50.`);
  assert.equal(result.stdout, undefined);
  assert.match(result.refused ?? "", /:6:\d+: MOVE c TO d PERCENTAGE 50\.?: only MOVE \[EXACT\] source TO target is compiled yet/);
});

// FREE of an elementary field works as CLEAR: the field holds its initial value afterwards
test("FREE of elementary fields", () => {
  const result = run("prog", `REPORT zprobe.
DATA i TYPE i VALUE 7.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.5'.
DATA c TYPE c LENGTH 3 VALUE 'abc'.
DATA s TYPE string VALUE \`xyz\`.

START-OF-SELECTION.
  FREE i.
  FREE p.
  FREE c.
  FREE s.
  WRITE / |{ i }/{ p }/[{ c }]/[{ s }]|.`);
  assert.equal(result.stdout, "0/0.00/[]/[]\n", JSON.stringify(result));
});
