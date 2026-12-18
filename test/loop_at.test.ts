import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// LOOP AT leaves its table however it ends (docs/spec/table_statements.md, "LOOP AT"): by ENDLOOP, EXIT, a RETURN out
// of the method or an exception that a TRY outside it catches. A loop that stayed with its table would take the short
// form INSERT … INTO t of a LOOP around it over the same table, which goes in front of the current row of the
// innermost LOOP over the table.

/** The files of the global class ZCL_LIB with that source. */
const lib = (source: string) => ({
  "zcl_lib.clas.abap": source,
  "zcl_lib.clas.xml": abapgit("LCL_OBJECT_CLAS",
    "   <VSEOCLASS><CLSNAME>ZCL_LIB</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>"),
});

/** A class root whose main runs body, with the class ZCL_LIB of that definition and implementation. */
function runWithLib(body: string, definition: string, implementation: string) {
  const source = `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_t TYPE STANDARD TABLE OF i WITH EMPTY KEY.
${definition}
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
${implementation}
ENDCLASS.
`;
  return run("clas", classrun(body), undefined, lib(source));
}

/** The caller: a LOOP over t = 1 2 3 that calls first, and then inserts 9 in front of its current row, row 1. */
const caller = (call: string) => `DATA t TYPE zcl_lib=>ty_t.
DATA w TYPE i.
DATA s TYPE string.
APPEND 1 TO t.
APPEND 2 TO t.
APPEND 3 TO t.
LOOP AT t INTO w.
  IF w = 1.
    ${call}
    INSERT 9 INTO t.
  ENDIF.
ENDLOOP.
LOOP AT t INTO w.
  s = s && |{ w } |.
ENDLOOP.
out->write( s ).`;

test("a RETURN out of a LOOP leaves the table: the short form works on the LOOP around the call", () => {
  const result = runWithLib(caller("zcl_lib=>last( CHANGING t = t )."),
    `    CLASS-METHODS last
      CHANGING t TYPE ty_t.`,
    `  METHOD last.
    DATA w TYPE i.
    LOOP AT t INTO w.
      IF sy-tabix = 3.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: "9 1 2 3 \n" });
});

test("an exception out of a LOOP that a TRY around the call catches leaves the table", () => {
  const result = runWithLib(caller(`TRY.
        zcl_lib=>fail( CHANGING t = t ).
      CATCH cx_sy_zerodivide.
    ENDTRY.`),
    `    CLASS-METHODS fail
      CHANGING t TYPE ty_t.`,
    `  METHOD fail.
    DATA w TYPE i.
    DATA x TYPE i.
    LOOP AT t INTO w.
      IF sy-tabix = 3.
        x = 1 / x.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: "9 1 2 3 \n" });
});

// table_line of a structured row in WHERE is the whole row, compared as a structure (docs/spec/table_statements.md).
test("table_line of a structured row in WHERE of LOOP AT, MODIFY and DELETE", () => {
  assert.deepEqual(run("clas", classrun(`TYPES: BEGIN OF ty_row, k TYPE c LENGTH 2, n TYPE i, END OF ty_row.
DATA t TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA w TYPE ty_row.
DATA o TYPE ty_row.
DATA s TYPE string.
t = VALUE #( ( k = 'a' n = 1 ) ( k = 'b' n = 2 ) ( ) ( k = 'b' n = 2 ) ( k = 'c' n = 3 ) ).
w = VALUE #( k = 'b' n = 2 ).
LOOP AT t INTO o WHERE table_line = w.
  s = |{ s }{ sy-tabix }|.
ENDLOOP.
LOOP AT t INTO o WHERE table_line IS INITIAL.
  s = |{ s } { sy-tabix }|.
ENDLOOP.
LOOP AT t INTO o WHERE table_line > w.
  s = |{ s } { o-k }|.
ENDLOOP.
MODIFY t FROM VALUE #( k = 'z' n = 9 ) TRANSPORTING k WHERE table_line = w.
DELETE t WHERE table_line IS INITIAL OR table_line < w.
LOOP AT t INTO o.
  s = |{ s } { o-k }{ o-n }|.
ENDLOOP.
out->write( s ).`)), { stdout: "24 3 c z2 z2 c3\n" });
});
