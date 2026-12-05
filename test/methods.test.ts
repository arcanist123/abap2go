import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// Static methods of global classes (docs/bootstrap_subset.md, "Methods"): IMPORTING and CHANGING parameters are
// passed by reference, the RETURNING parameter starts initial in every call and goes to its target after the method,
// and a CHANGING parameter keeps what the method wrote when an exception leaves it. The calls are statements, the
// source of =, and operands of comparisons.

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
${definition}
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
${implementation}
ENDCLASS.
`;
  return run("clas", classrun(body), undefined, lib(source));
}

// out->write( ) of an i writes it with the blank of its sign after it
const lines = (...l: (string | number)[]) => l.map(x => typeof x === "number" ? `${x} \n` : `${x}\n`).join("");

test("an IMPORTING parameter is passed by reference: it sees what the method writes to the same actual parameter through CHANGING", () => {
  const result = runWithLib(`DATA x TYPE i VALUE 1.
DATA y TYPE i.
y = zcl_lib=>alias( EXPORTING a = x CHANGING c = x ).
out->write( x ).
out->write( y ).`,
  `    CLASS-METHODS alias
      IMPORTING a        TYPE i
      CHANGING  c        TYPE i
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD alias.
    c = c + 10.
    r = a.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(11, 11) });
});

test("the RETURNING value goes to its target after the method, which reads the target's old value through IMPORTING", () => {
  const result = runWithLib(`DATA x TYPE i VALUE 1.
x = zcl_lib=>ret( x ).
out->write( x ).
IF zcl_lib=>ret( 1 ) = 101.
  out->write( 'equal' ).
ENDIF.
IF zcl_lib=>ret( 1 ) <> 101.
  out->write( 'never' ).
ENDIF.`,
  `    CLASS-METHODS ret
      IMPORTING a        TYPE i
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD ret.
    r = 100.
    r = r + a.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(101, "equal") });
});

test("strings by reference: the IMPORTING parameter sees the CHANGING write, also when the target is that actual parameter", () => {
  const result = runWithLib(`DATA s TYPE string VALUE \`s\`.
DATA t TYPE string.
t = zcl_lib=>strs( EXPORTING a = s CHANGING c = s ).
out->write( s ).
out->write( t ).
s = \`s\`.
s = zcl_lib=>strs( EXPORTING a = s CHANGING c = s ).
out->write( s ).`,
  `    CLASS-METHODS strs
      IMPORTING a        TYPE string
      CHANGING  c        TYPE string
      RETURNING VALUE(r) TYPE string.`,
  `  METHOD strs.
    c = \`x\`.
    r = a.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines("x", "x", "x") });
});

test("recursion: the RETURNING parameter and the data objects of a method are initial in every call", () => {
  const result = runWithLib(`DATA y TYPE i.
y = zcl_lib=>fresh( 2 ).
out->write( y ).
y = zcl_lib=>fresh( 4 ).
out->write( y ).`,
  `    CLASS-METHODS fresh
      IMPORTING n        TYPE i
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD fresh.
    DATA m TYPE i.
    DATA k TYPE i.
    r = r + 1.
    k = k + 1.
    IF n > 0.
      m = n - 1.
      k = fresh( m ).
      r = r + k.
    ENDIF.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(3, 5) });
});

test("a CHANGING parameter keeps what the method wrote before an exception left it; the RETURNING target keeps its value", () => {
  const result = runWithLib(`DATA x TYPE i VALUE 1.
DATA y TYPE i VALUE 2.
TRY.
    y = zcl_lib=>fail( CHANGING c = x ).
  CATCH cx_sy_zerodivide.
    out->write( 'caught' ).
ENDTRY.
out->write( x ).
out->write( y ).`,
  `    CLASS-METHODS fail
      CHANGING  c        TYPE i
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD fail.
    DATA z TYPE i.
    c = 5.
    r = 9.
    r = 1 / z.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines("caught", 5, 2) });
});

test("RETURN, and CHECK and EXIT outside a loop, leave the method", () => {
  const result = runWithLib(`DATA y TYPE i.
y = zcl_lib=>leave( 1 ).
out->write( y ).
y = zcl_lib=>leave( 2 ).
out->write( y ).
y = zcl_lib=>leave( 3 ).
out->write( y ).
y = zcl_lib=>leave( 4 ).
out->write( y ).`,
  `    CLASS-METHODS leave
      IMPORTING n        TYPE i
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD leave.
    r = 1.
    IF n = 1.
      RETURN.
    ENDIF.
    r = 2.
    CHECK n <> 2.
    r = 3.
    IF n = 3.
      EXIT.
    ENDIF.
    DO.
      r = r + 1.
      IF r > 5.
        RETURN.
      ENDIF.
    ENDDO.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(1, 2, 3, 6) });
});

test("a call as a statement, m( ) within the class, and the constants and types of a class used by another", () => {
  const result = runWithLib(`DATA n TYPE zcl_lib=>ty_n.
DATA s TYPE string.
zcl_lib=>add( CHANGING n = n ).
zcl_lib=>add( CHANGING n = n ).
out->write( n ).
s = zcl_lib=>c_text.
out->write( s ).
IF n = zcl_lib=>c_step + zcl_lib=>c_step.
  out->write( 'twice' ).
ENDIF.
s = zcl_lib=>text( ).
out->write( s ).`,
  `    TYPES ty_n TYPE i.
    CONSTANTS c_text TYPE string VALUE \`abc\`.
    CONSTANTS c_step TYPE i VALUE 3.
    CLASS-METHODS add
      CHANGING n TYPE ty_n.
    CLASS-METHODS text
      RETURNING VALUE(r) TYPE string.
  PRIVATE SECTION.
    CLASS-METHODS step
      RETURNING VALUE(r) TYPE i.`,
  `  METHOD add.
    DATA k TYPE ty_n.
    k = step( ).
    n = n + k.
  ENDMETHOD.
  METHOD step.
    r = c_step.
  ENDMETHOD.
  METHOD text.
    CONSTANTS c_local TYPE string VALUE \`local\`.
    r = c_local.
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(6, "abc", "twice", "local") });
});

test("structures and tables as parameters, a structure as the RETURNING value, a component as an actual parameter", () => {
  const result = runWithLib(`DATA rows TYPE zcl_lib=>ty_rows.
DATA row TYPE zcl_lib=>ty_row.
DATA n TYPE i.
row = zcl_lib=>make( \`a\` ).
zcl_lib=>add( EXPORTING row = row CHANGING rows = rows ).
row = zcl_lib=>make( \`b\` ).
zcl_lib=>add( EXPORTING row = row CHANGING rows = rows ).
n = zcl_lib=>count( rows ).
out->write( n ).
n = zcl_lib=>size( row-k ).
out->write( n ).
LOOP AT rows INTO row.
  out->write( row-k ).
  out->write( row-n ).
ENDLOOP.`,
  `    TYPES BEGIN OF ty_row.
      TYPES k TYPE string.
      TYPES n TYPE i.
    TYPES END OF ty_row.
    TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    CLASS-METHODS make
      IMPORTING k          TYPE string
      RETURNING VALUE(row) TYPE ty_row.
    CLASS-METHODS add
      IMPORTING row  TYPE ty_row
      CHANGING  rows TYPE ty_rows.
    CLASS-METHODS count
      IMPORTING rows     TYPE ty_rows
      RETURNING VALUE(n) TYPE i.
    CLASS-METHODS size
      IMPORTING s        TYPE string
      RETURNING VALUE(n) TYPE i.`,
  `  METHOD make.
    row-k = k.
    row-n = strlen( k ).
  ENDMETHOD.
  METHOD add.
    APPEND row TO rows.
  ENDMETHOD.
  METHOD count.
    n = lines( rows ).
  ENDMETHOD.
  METHOD size.
    n = strlen( s ).
  ENDMETHOD.`);
  assert.deepEqual(result, { stdout: lines(2, 1, "a", 1, "b", 1) });
});

test("a report calls the static methods of a global class", () => {
  const source = `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS twice
      IMPORTING a        TYPE i
      RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD twice.
    r = a + a.
  ENDMETHOD.
ENDCLASS.
`;
  const result = run("prog", `REPORT zprobe.
DATA x TYPE i VALUE 21.
x = zcl_lib=>twice( x ).
IF x = 42.
  WRITE 'ok'.
ENDIF.`, undefined, lib(source));
  assert.deepEqual(result, { stdout: "ok\n" });
});

for (const [name, body, definition, implementation, finding] of [
  ["a parameter passed by value", "zcl_lib=>m( 1 ).", "    CLASS-METHODS m IMPORTING VALUE(a) TYPE i.", "  METHOD m.\n  ENDMETHOD.",
    "only a parameter passed by reference, without OPTIONAL, DEFAULT or PREFERRED PARAMETER, is compiled yet"],
  ["an OPTIONAL parameter", "zcl_lib=>m( ).", "    CLASS-METHODS m IMPORTING a TYPE i OPTIONAL.", "  METHOD m.\n  ENDMETHOD.",
    "only a parameter passed by reference, without OPTIONAL, DEFAULT or PREFERRED PARAMETER, is compiled yet"],
  ["an EXPORTING parameter", "DATA x TYPE i.\nzcl_lib=>m( IMPORTING a = x ).", "    CLASS-METHODS m EXPORTING a TYPE i.", "  METHOD m.\n  ENDMETHOD.",
    "only IMPORTING, CHANGING and RETURNING are compiled yet"],
  ["a component as a CHANGING actual parameter", "DATA s TYPE zcl_lib=>ty_s.\nzcl_lib=>m( CHANGING a = s-n ).",
    "    TYPES BEGIN OF ty_s.\n      TYPES n TYPE i.\n    TYPES END OF ty_s.\n    CLASS-METHODS m CHANGING a TYPE i.", "  METHOD m.\n  ENDMETHOD.",
    "only a variable is compiled as the actual parameter of a yet"],
  ["an actual parameter of another type", "zcl_lib=>m( 'abc' ).", "    CLASS-METHODS m IMPORTING a TYPE string.", "  METHOD m.\n  ENDMETHOD.",
    "only an actual parameter of the type of a is compiled yet"],
  ["a call in a calculation", "DATA x TYPE i.\nx = zcl_lib=>m( ) + 1.", "    CLASS-METHODS m RETURNING VALUE(r) TYPE i.", "  METHOD m.\n  ENDMETHOD.",
    "method calls are not compiled in arithmetic expressions yet"],
  ["a component and a CHANGING actual parameter of the same structure",
    "DATA s TYPE zcl_lib=>ty_s.\nzcl_lib=>m( EXPORTING a = s-n CHANGING b = s ).",
    "    TYPES BEGIN OF ty_s.\n      TYPES n TYPE i.\n    TYPES END OF ty_s.\n    CLASS-METHODS m IMPORTING a TYPE i CHANGING b TYPE ty_s.", "  METHOD m.\n  ENDMETHOD.",
    "a component of a structure that is also a CHANGING actual parameter is not compiled yet"],
] as const) {
  test(`a static method call is refused: ${name}`, () => {
    const result = runWithLib(body, definition, implementation);
    assert.ok(result.refused?.includes(finding), JSON.stringify(result));
  });
}
