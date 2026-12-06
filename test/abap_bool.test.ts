import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// abap_bool, abap_true and abap_false (docs/bootstrap_subset.md, "Types"): a program declares them itself, as a type
// c LENGTH 1 and two constants whose VALUE is a string literal, hiding those of the type pool ABAP. A string literal
// that fits a c constant becomes a text field literal of the constant's length, filled up with blanks; VALUE of a
// constant starts a variable with the constant's value.

const declarations = `TYPES abap_bool TYPE c LENGTH 1.
CONSTANTS abap_true TYPE abap_bool VALUE \`X\`.
CONSTANTS abap_false TYPE abap_bool VALUE \` \`.`;

test("a report declares abap_bool, abap_true and abap_false itself: VALUE of a constant, moves and comparisons", () => {
  const result = run("prog", `REPORT zprobe.
${declarations}
CONSTANTS three TYPE c LENGTH 3 VALUE \`ab\`.
DATA flag TYPE abap_bool VALUE abap_true.
DATA other TYPE abap_bool VALUE abap_false.
DATA initial TYPE abap_bool.

START-OF-SELECTION.
  IF flag = abap_true AND other = abap_false AND initial = abap_false AND flag <> other.
    WRITE / \`start values\`.
  ENDIF.
  other = flag.
  flag = abap_false.
  IF other = abap_true AND flag = abap_false AND flag = initial.
    WRITE / \`moves\`.
  ENDIF.
  IF abap_true = 'X' AND abap_false = ' ' AND three = 'ab'.
    WRITE / \`filled up with blanks\`.
  ENDIF.`);
  assert.deepEqual(result, { stdout: "start values\nmoves\nfilled up with blanks\n" });
});

/** The files of the global class ZCL_LIB, which declares abap_bool itself and takes and returns flags. */
const lib = {
  "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
${declarations.replace(/^/gm, "    ")}
    CLASS-METHODS negate
      IMPORTING flag     TYPE abap_bool
      RETURNING VALUE(r) TYPE abap_bool.
    CLASS-METHODS toggle
      CHANGING flag TYPE abap_bool.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD negate.
    DATA found TYPE abap_bool VALUE abap_false.
    IF flag = abap_true.
      r = abap_false.
    ELSE.
      r = abap_true.
    ENDIF.
  ENDMETHOD.
  METHOD toggle.
    flag = negate( flag ).
  ENDMETHOD.
ENDCLASS.
`,
  "zcl_lib.clas.xml": abapgit("LCL_OBJECT_CLAS",
    "   <VSEOCLASS><CLSNAME>ZCL_LIB</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>"),
};

test("a class declares abap_bool in its public section: its flags as parameters and its constants used by another class", () => {
  const result = run("clas", classrun(`DATA flag TYPE zcl_lib=>abap_bool VALUE zcl_lib=>abap_true.
DATA other TYPE zcl_lib=>abap_bool.
other = zcl_lib=>negate( flag ).
IF other = zcl_lib=>abap_false.
  out->write( 'negated' ).
ENDIF.
zcl_lib=>toggle( CHANGING flag = flag ).
zcl_lib=>toggle( CHANGING flag = other ).
IF flag = zcl_lib=>abap_false AND other = zcl_lib=>abap_true.
  out->write( 'toggled' ).
ENDIF.`), undefined, lib);
  assert.deepEqual(result, { stdout: "negated\ntoggled\n" });
});

test("a report passes its own abap_bool to the parameters typed with the abap_bool of a class", () => {
  const result = run("prog", `REPORT zprobe.
${declarations}
DATA flag TYPE abap_bool VALUE abap_true.

START-OF-SELECTION.
  zcl_lib=>toggle( CHANGING flag = flag ).
  IF flag = abap_false AND zcl_lib=>negate( flag ) = abap_true.
    WRITE / \`ok\`.
  ENDIF.`, undefined, lib);
  assert.deepEqual(result, { stdout: "ok\n" });
});

test("a string literal longer than its c constant is converted to it", () => {
  // per the ABAP keyword documentation the literal after VALUE is converted by the conversion rules
  const result = run("prog", `REPORT zprobe.
CONSTANTS two TYPE c LENGTH 1 VALUE \`XY\`.
DATA flag TYPE c LENGTH 1.
DATA s TYPE string.

START-OF-SELECTION.
  flag = two.
  s = flag.
  WRITE / s.`);
  assert.deepEqual(result, { stdout: "X\n" });
});
