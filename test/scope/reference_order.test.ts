import { test } from "node:test";
import * as assert from "node:assert/strict";
import { syntaxCheck } from "../harness";

// References have no order in abap2go (docs/spec/references.md, "No order of references"): every operation that needs
// one is refused as out of scope, equality is not.

const decl = [
  "TYPES: BEGIN OF sr, k TYPE c LENGTH 3, d TYPE REF TO i, END OF sr.",
  "TYPES: BEGIN OF srn, a TYPE i, s TYPE sr, END OF srn.",
  "TYPES tsr TYPE STANDARD TABLE OF sr WITH EMPTY KEY.",
  "TYPES tsrk TYPE STANDARD TABLE OF sr WITH NON-UNIQUE KEY d.",
  "TYPES tsrh TYPE HASHED TABLE OF sr WITH UNIQUE KEY d.",
  "TYPES dri TYPE REF TO i.",
  "TYPES tdi TYPE STANDARD TABLE OF dri WITH DEFAULT KEY.",
  "TYPES tsrd TYPE STANDARD TABLE OF sr WITH DEFAULT KEY.",
  "DATA t TYPE tsr.",
  "DATA u TYPE tsr.",
  "DATA tk TYPE tsrk.",
  "DATA th TYPE tsrh.",
  "DATA td TYPE tdi.",
  "DATA tsd TYPE tsrd.",
  "DATA w TYPE sr.",
  "DATA v TYPE sr.",
  "DATA n TYPE srn.",
  "DATA m TYPE srn.",
  "DATA d TYPE REF TO i.",
  "DATA e TYPE REF TO i.",
  "START-OF-SELECTION.",
].join("\n") + "\n";

const report = (code: string, types = "") => `REPORT zp.\n${types === "" ? decl : decl.replace("START-OF-SELECTION.", `${types}\nSTART-OF-SELECTION.`)}${code}\n`;

const refused: string[] = [
  "IF d < e. ENDIF.",
  "IF d >= e. ENDIF.",
  "IF w > v. ENDIF.",
  "IF n LE m. ENDIF.",
  "IF t < u. ENDIF.",
  "IF w-d BETWEEN d AND e. ENDIF.",
  "LOOP AT t INTO w WHERE d > e. ENDLOOP.",
  "DELETE t WHERE d < e.",
  "SORT t BY d.",
  "SORT t BY k d DESCENDING.",
  "SORT tk.",
  "SORT td.",
  "READ TABLE t INTO w WITH KEY d = e BINARY SEARCH.",
];
for (const code of refused) {
  test(`order of references refused: ${code}`, () => {
    const findings = syntaxCheck("prog", report(code));
    assert.equal(findings.length, 1, findings.join("\n"));
    assert.match(findings[0], /\[reference_order\]$/);
  });
}

const sortedKeys: string[] = [
  "TYPES tss TYPE SORTED TABLE OF sr WITH UNIQUE KEY d.",
  "TYPES tsl TYPE SORTED TABLE OF dri WITH NON-UNIQUE KEY table_line.",
  "TYPES tsc TYPE STANDARD TABLE OF sr WITH EMPTY KEY WITH NON-UNIQUE SORTED KEY s COMPONENTS d.",
  "TYPES: BEGIN OF so, t TYPE SORTED TABLE OF sr WITH UNIQUE KEY k d, END OF so.",
];
for (const types of sortedKeys) {
  test(`sorted key of a reference refused: ${types}`, () => {
    const findings = syntaxCheck("prog", report("", types));
    assert.equal(findings.length, 1, findings.join("\n"));
    assert.match(findings[0], /\[reference_order\]$/);
  });
}

// equality, and orders of other components
const accepted: string[] = [
  "IF d = e. ENDIF.",
  "IF w <> v. ENDIF.",
  "IF t = u. ENDIF.",
  "IF w-k < v-k. ENDIF.",
  "LOOP AT t INTO w WHERE d = e AND k > 'a'. ENDLOOP.",
  "READ TABLE t INTO w WITH KEY d = e.",
  "READ TABLE t INTO w WITH KEY k = 'a' BINARY SEARCH.",
  "DELETE ADJACENT DUPLICATES FROM t COMPARING d.",
  "SORT t BY k.",
  "SORT tsd.",
  "INSERT w INTO TABLE th.",
];
for (const code of accepted) {
  test(`equality of references accepted: ${code}`, () => {
    assert.deepEqual(syntaxCheck("prog", report(code)), []);
  });
}
