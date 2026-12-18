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

// An include is laid out as a substructure of the included type (docs/spec/describe.md, "Structures, tables and
// references"): {x1 INCLUDE {c1 i} x1} is 16 bytes, its components flattened 12. The cells declare includes with
// INCLUDE TYPE in TYPES; these are the other forms of the declaration, DATA BEGIN OF among them.
test("describe: includes in every form of the declaration", () => {
  const types = `TYPES: BEGIN OF inc, p TYPE c LENGTH 1, q TYPE i, END OF inc.
DATA w TYPE inc.
TYPES BEGIN OF s.
TYPES a TYPE x LENGTH 1.
INCLUDE TYPE inc.
TYPES z TYPE x LENGTH 1.
TYPES END OF s.
TYPES copy TYPE s.
TYPES BEGIN OF suffixed.
TYPES a TYPE x LENGTH 1.
INCLUDE TYPE inc RENAMING WITH SUFFIX _s.
TYPES z TYPE x LENGTH 1.
TYPES END OF suffixed.
TYPES BEGIN OF outer.
TYPES k TYPE x LENGTH 1.
INCLUDE TYPE s.
TYPES END OF outer.
TYPES: BEGIN OF flat, a TYPE x LENGTH 1, p TYPE c LENGTH 1, q TYPE i, z TYPE x LENGTH 1, END OF flat.
DATA BEGIN OF ds.
DATA a TYPE x LENGTH 1.
INCLUDE STRUCTURE w.
DATA BEGIN OF nested.
DATA k TYPE x LENGTH 1.
INCLUDE TYPE inc.
DATA END OF nested.
DATA END OF ds.
DATA: BEGIN OF d1, a TYPE x LENGTH 1. INCLUDE TYPE inc. DATA: z TYPE x LENGTH 1, END OF d1.
DATA v1 TYPE s.
DATA v2 TYPE copy.
DATA v3 TYPE suffixed.
DATA v4 TYPE outer.
DATA v5 TYPE flat.
`;
  const body = ["v1", "v2", "v3", "v4", "v5", "ds", "ds-nested", "d1"]
    .map(v => `DESCRIBE FIELD ${v} COMPONENTS DATA(n_${v.replace("-", "_")}) TYPE t LENGTH l IN BYTE MODE.`
      + ` out->write( |${v} { n_${v.replace("-", "_")} } { l }| ).`).join("\n");
  assert.deepEqual(run("clas", classrun(DECLARATIONS + types + body)),
    { stdout: "v1 4 16\nv2 4 16\nv3 4 16\nv4 5 20\nv5 4 12\nds 4 24\nds-nested 3 12\nd1 4 16\n" });
});

test("describe: the value of sy-datum is still not compiled", () => {
  const result = run("clas", classrun(DECLARATIONS + "r = sy-datum."));
  assert.notEqual(result.refused, undefined);
});

test("describe: the other additions are not compiled yet", () => {
  const result = run("clas", classrun(DECLARATIONS + "DESCRIBE FIELD c5 OUTPUT-LENGTH l."));
  assert.match(result.refused ?? "", /only DESCRIBE FIELD with TYPE, COMPONENTS, LENGTH and DECIMALS is compiled yet/);
});
