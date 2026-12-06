import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// The exception class of the bootstrap subset (docs/bootstrap_subset.md, "The exception class"): a global class
// INHERITING FROM cx_no_check with a READ-ONLY attribute set by its instance constructor, raised with RAISE EXCEPTION
// TYPE ... EXPORTING and caught with CATCH ... INTO a reference, whose attribute is then read. As the ABAP keyword
// documentation describes it: the CLEANUP blocks of the TRYs the exception leaves run before the CATCH block, a
// clause that does not catch leaves its reference as it was, and an attribute read through the initial reference
// ends the program with the uncatchable OBJECTS_OBJREF_NOT_ASSIGNED.

/** The files of a global class with that source. */
const clas = (name: string, source: string) => ({
  [`${name.toLowerCase()}.clas.abap`]: source,
  [`${name.toLowerCase()}.clas.xml`]: abapgit("LCL_OBJECT_CLAS",
    `   <VSEOCLASS><CLSNAME>${name}</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><CATEGORY>40</CATEGORY><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>`),
});

/** ZCX_LIB, the exception class of the subset; ZCX_PLAIN, one without a constructor; ZCL_LIB=>FAIL raises ZCX_LIB. */
const files = {
  ...clas("ZCX_LIB", `CLASS zcx_lib DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA text TYPE string READ-ONLY.

    METHODS constructor
      IMPORTING text TYPE string.

  PRIVATE SECTION.
ENDCLASS.

CLASS zcx_lib IMPLEMENTATION.
  METHOD constructor.
    super->constructor( ).
    me->text = text.
  ENDMETHOD.
ENDCLASS.
`),
  ...clas("ZCX_PLAIN", `CLASS zcx_plain DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA text TYPE string READ-ONLY.
  PRIVATE SECTION.
ENDCLASS.

CLASS zcx_plain IMPLEMENTATION.
ENDCLASS.
`),
  ...clas("ZCL_LIB", `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS fail
      IMPORTING t TYPE string.
  PRIVATE SECTION.
ENDCLASS.

CLASS zcl_lib IMPLEMENTATION.
  METHOD fail.
    RAISE EXCEPTION TYPE zcx_lib EXPORTING text = t.
  ENDMETHOD.
ENDCLASS.
`),
};

const runMain = (body: string, more: Record<string, string> = {}) => run("clas", classrun(body), undefined, { ...files, ...more });

test("CATCH ... INTO: the exception raised in another method arrives with its text", () => {
  const result = runMain(`DATA cx TYPE REF TO zcx_lib.
DATA s TYPE string.
TRY.
    zcl_lib=>fail( \`boom\` ).
  CATCH zcx_lib INTO cx.
    s = cx->text.
    out->write( s ).
    out->write( cx->text ).
ENDTRY.`);
  assert.deepEqual(result, { stdout: "boom\nboom\n" });
});

test("the CLEANUP block runs before the CATCH block of a superclass, and the object reaches CATCH ... INTO after it", () => {
  const result = runMain(`DATA cx TYPE REF TO zcx_lib.
TRY.
    TRY.
        zcl_lib=>fail( \`two\` ).
      CLEANUP.
        out->write( 'cleanup' ).
    ENDTRY.
  CATCH cx_root.
    out->write( 'cx_root' ).
ENDTRY.
TRY.
    TRY.
        zcl_lib=>fail( \`three\` ).
      CLEANUP.
        out->write( 'cleanup' ).
    ENDTRY.
  CATCH zcx_lib INTO cx.
    out->write( cx->text ).
ENDTRY.
TRY.
    zcl_lib=>fail( \`four\` ).
  CATCH cx_no_check.
    out->write( 'cx_no_check' ).
ENDTRY.`);
  assert.deepEqual(result, { stdout: "cleanup\ncx_root\ncleanup\nthree\ncx_no_check\n" });
});

test("a class without a constructor: its attribute stays initial; a clause that does not catch leaves its reference", () => {
  const result = runMain(`DATA cx TYPE REF TO zcx_lib.
DATA cp TYPE REF TO zcx_plain.
TRY.
    RAISE EXCEPTION TYPE zcx_plain.
  CATCH zcx_plain INTO cp.
    IF cp->text = \`\`.
      out->write( 'initial' ).
    ENDIF.
ENDTRY.
TRY.
    zcl_lib=>fail( \`first\` ).
  CATCH zcx_lib INTO cx.
ENDTRY.
TRY.
    RAISE EXCEPTION TYPE zcx_plain.
  CATCH zcx_lib INTO cx.
    out->write( 'wrong' ).
  CATCH zcx_plain.
    out->write( cx->text ).
ENDTRY.
TRY.
    zcl_lib=>fail( \`second\` ).
  CATCH zcx_lib INTO cx.
ENDTRY.
out->write( cx->text ).`);
  assert.deepEqual(result, { stdout: "initial\nfirst\nsecond\n" });
});

test("an exception the runtime raises is caught INTO a reference, and RAISE EXCEPTION of a class of the runtime", () => {
  const result = runMain(`DATA r TYPE REF TO cx_sy_zerodivide.
DATA z TYPE i.
DATA x TYPE i.
TRY.
    x = 1 / z.
  CATCH cx_sy_zerodivide INTO r.
    out->write( 'zerodivide' ).
ENDTRY.
TRY.
    RAISE EXCEPTION TYPE cx_sy_zerodivide.
  CATCH cx_sy_arithmetic_error.
    out->write( 'arithmetic' ).
ENDTRY.`);
  assert.deepEqual(result, { stdout: "zerodivide\narithmetic\n" });
});

test("a report raises and catches the exception class", () => {
  const result = run("prog", `REPORT zprobe.
DATA cx TYPE REF TO zcx_lib.
TRY.
    RAISE EXCEPTION TYPE zcx_lib EXPORTING text = \`report\`.
  CATCH zcx_lib INTO cx.
    IF cx->text = \`report\`.
      WRITE 'ok'.
    ENDIF.
ENDTRY.`, undefined, files);
  assert.deepEqual(result, { stdout: "ok\n" });
});

test("an exception nothing catches ends the program", () => {
  const result = runMain(`out->write( 'before' ).
zcl_lib=>fail( \`lost\` ).
out->write( 'after' ).`);
  assert.equal(result.stdout, "before\n");
  assert.match(result.failed ?? "", /exception ZCX_LIB not caught/);
});

test("an attribute read through the initial reference ends the program, also inside a TRY", () => {
  const result = runMain(`DATA cx TYPE REF TO zcx_lib.
DATA s TYPE string.
TRY.
    s = cx->text.
  CATCH cx_root.
    out->write( 'caught' ).
ENDTRY.`);
  assert.equal(result.stdout, "");
  assert.match(result.failed ?? "", /OBJECTS_OBJREF_NOT_ASSIGNED/);
});

for (const [name, body, more, finding] of [
  ["CATCH ... INTO a reference to a class with subclasses", "DATA r TYPE REF TO cx_root.\nTRY.\n  CATCH cx_root INTO r.\nENDTRY.", {},
    "CATCH ... INTO r: only a reference to the one class caught, which has no subclasses, is compiled yet"],
  ["a reference to a class that is no exception class", "DATA r TYPE REF TO zcl_lib.", {},
    "ZCL_LIB: only references to global exception classes are compiled yet"],
  ["a move of a reference", "DATA a TYPE REF TO zcx_lib.\nDATA b TYPE REF TO zcx_lib.\na = b.", {},
    "a reference is compiled only as the target of CATCH ... INTO and before -> yet"],
  ["the constructor of a superclass", "RAISE EXCEPTION TYPE zcx_sub EXPORTING text = `x`.",
    clas("ZCX_SUB", "CLASS zcx_sub DEFINITION PUBLIC INHERITING FROM zcx_lib CREATE PUBLIC.\n  PUBLIC SECTION.\n  PRIVATE SECTION.\nENDCLASS.\nCLASS zcx_sub IMPLEMENTATION.\nENDCLASS.\n"),
    "the instance constructor of the superclass ZCX_LIB is not compiled yet"],
  ["an attribute without me->", "RAISE EXCEPTION TYPE zcx_bare EXPORTING t = `x`.",
    clas("ZCX_BARE", "CLASS zcx_bare DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.\n  PUBLIC SECTION.\n    DATA text TYPE string READ-ONLY.\n    METHODS constructor IMPORTING t TYPE string.\n  PRIVATE SECTION.\nENDCLASS.\nCLASS zcx_bare IMPLEMENTATION.\n  METHOD constructor.\n    super->constructor( ).\n    text = t.\n  ENDMETHOD.\nENDCLASS.\n"),
    "text: an attribute is compiled only as an instance attribute through a reference, ref->attr, yet"],
] as const) {
  test(`exceptions: refused: ${name}`, () => {
    const result = runMain(body, more);
    assert.ok(result.refused?.includes(finding), JSON.stringify(result));
  });
}
