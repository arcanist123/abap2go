import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// DESCRIBE FIELD with TYPE, LENGTH and DECIMALS (docs/spec/describe.md). Each result and each target is a cell of
// testdata/describe_field.tsv and describe_targets.tsv; these are the forms the cells leave out.

const DECLARATIONS = `DATA p TYPE p LENGTH 6 DECIMALS 3.
DATA c5 TYPE c LENGTH 5 VALUE 'abcde'.
DATA d TYPE d.
DATA t TYPE c LENGTH 1 VALUE 'x'.
DATA l TYPE i VALUE 77.
DATA r TYPE i.
DATA c TYPE c LENGTH 1.
DATA off TYPE i.
DATA len TYPE i.
`;

const cases: [string, string, string][] = [
  ["LENGTH, TYPE and DECIMALS are stored in this order, whatever the order written",
    "DESCRIBE FIELD p DECIMALS r LENGTH r IN BYTE MODE. out->write( r ).\nDESCRIBE FIELD p TYPE c LENGTH c IN BYTE MODE. out->write( c ).\nDESCRIBE FIELD p DECIMALS c TYPE c. out->write( c ).",
    "3 \nP\n3\n"],
  ["inline declarations: a c of length 1 for TYPE, an i for LENGTH and DECIMALS",
    "DESCRIBE FIELD p TYPE DATA(it) LENGTH DATA(il) IN BYTE MODE DECIMALS DATA(id).\nout->write( |{ it } { il } { id }| ).\nDESCRIBE FIELD c5 LENGTH DATA(ic) IN CHARACTER MODE. out->write( ic ).",
    "P 6 3\n5 \n"],
  ["a subfield as the target", "DESCRIBE FIELD c5 LENGTH c5+1(3) IN BYTE MODE. out->write( c5 ).", "a10 e\n"],
  ["a subfield with variable bounds is described as it turns out",
    "off = 0. len = 8. DESCRIBE FIELD d+off(len) TYPE t LENGTH l IN BYTE MODE. out->write( |{ t } { l }| ).\nlen = 4. DESCRIBE FIELD d+off(len) TYPE t LENGTH l IN BYTE MODE. out->write( |{ t } { l }| ).",
    "D 16\nN 8\n"],
];
for (const [name, body, stdout] of cases) {
  test(`describe: ${name}`, () => {
    assert.deepEqual(run("clas", classrun(DECLARATIONS + body)), { stdout });
  });
}

// A subfield out of bounds, of the data object or of a target, raises before any result is stored.
const outOfBounds: [string, string][] = [
  ["of the data object", "off = 5. DESCRIBE FIELD c5+off TYPE t LENGTH l IN BYTE MODE."],
  ["of a target", "off = 5. DESCRIBE FIELD c5 TYPE t LENGTH l IN BYTE MODE DECIMALS c5+off(1)."],
];
for (const [name, body] of outOfBounds) {
  test(`describe: a subfield out of bounds ${name}`, () => {
    const result = run("clas", classrun(DECLARATIONS + `TRY.\n${body}\nCATCH cx_sy_range_out_of_bounds.\nout->write( |{ t } { l } { c5 }| ).\nENDTRY.`));
    assert.deepEqual(result, { stdout: "x 77 abcde\n" });
  });
}

// The cells describe these in byte mode; these are the inline declarations and the character mode.
test("describe: sy-tabix, sy-datum, sy-uzeit, sy-langu and sy-mandt by their type", () => {
  const body = "DESCRIBE FIELD sy-tabix TYPE DATA(it) LENGTH DATA(il) IN BYTE MODE DECIMALS DATA(id).\n"
    + "out->write( |{ it } { il } { id }| ).\n"
    + ["datum", "uzeit", "langu", "mandt"]
      .map(f => `DESCRIBE FIELD sy-${f} TYPE t LENGTH l IN CHARACTER MODE. out->write( |{ t } { l }| ).`).join("\n");
  assert.deepEqual(run("clas", classrun(DECLARATIONS + body)), { stdout: "I 4 0\nD 8\nT 6\nC 1\nC 3\n" });
});

test("describe: the value of sy-datum is still not compiled", () => {
  const result = run("clas", classrun(DECLARATIONS + "r = sy-datum."));
  assert.notEqual(result.refused, undefined);
});

test("describe: the other additions are not compiled yet", () => {
  const result = run("clas", classrun(DECLARATIONS + "DESCRIBE FIELD c5 OUTPUT-LENGTH l."));
  assert.match(result.refused ?? "", /only DESCRIBE FIELD with TYPE, LENGTH and DECIMALS is compiled yet/);
});
