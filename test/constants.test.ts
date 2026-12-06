import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// CONSTANTS and TYPES of the elementary types. A constant whose literal has its own type and length is that literal
// where it is used; any other is a variable that starts with its value, converted as the VALUE of DATA is
// (docs/spec/conversion.md), and is never written to. The built-in constants space, abap_true, abap_false,
// abap_undefined, abap_on and abap_off are text field literals of length 1.

test("constants of every elementary type", () => {
  const result = run("prog", `REPORT zprobe.
CONSTANTS c TYPE c LENGTH 4 VALUE 'ab'.
CONSTANTS n TYPE n LENGTH 4 VALUE '12'.
CONSTANTS d TYPE d VALUE '20240229'.
CONSTANTS t TYPE t VALUE ''.
CONSTANTS x TYPE x LENGTH 2 VALUE 'AB'.
CONSTANTS xs TYPE xstring VALUE 'FF01'.
CONSTANTS p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.25'.
CONSTANTS i TYPE i VALUE 7.
CONSTANTS i8 TYPE int8 VALUE 3000000000.
CONSTANTS f TYPE f VALUE '1.5'.
CONSTANTS df16 TYPE decfloat16 VALUE '0.1'.
CONSTANTS df34 TYPE decfloat34 VALUE '2.50'.
CONSTANTS s TYPE string VALUE 'a '.
CONSTANTS u TYPE utclong VALUE IS INITIAL.
CONSTANTS z TYPE i VALUE IS INITIAL.
DATA r TYPE string.

START-OF-SELECTION.
  r = |[{ c }]|.
  WRITE / r.
  r = n.
  WRITE / r.
  r = d.
  WRITE / r.
  r = t.
  WRITE / r.
  r = x.
  WRITE / r.
  r = xs.
  WRITE / r.
  r = p.
  WRITE / r.
  r = i.
  WRITE / r.
  r = i8.
  WRITE / r.
  r = f.
  WRITE / r.
  r = df16.
  WRITE / r.
  r = df34.
  WRITE / r.
  r = |[{ s }]|.
  WRITE / r.
  IF u IS INITIAL.
    WRITE / \`u initial\`.
  ENDIF.
  r = z.
  WRITE / r.`);
  assert.deepEqual(result, {
    stdout: "[ab]\n0012\n20240229\n000000\nAB00\nFF01\n1.25\n7\n3000000000\n1.5000000000000000E+00\n0.1\n2.50\n[a]\nu initial\n0\n",
  });
});

test("constants as operands", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_amount TYPE p LENGTH 8 DECIMALS 2.
CONSTANTS rate TYPE ty_amount VALUE '1.5'.
CONSTANTS twice TYPE ty_amount VALUE rate.
CONSTANTS limit TYPE n LENGTH 3 VALUE '5'.
CONSTANTS text TYPE c LENGTH 6 VALUE 'abcdef'.
DATA amount TYPE ty_amount VALUE rate.
DATA k TYPE i VALUE 4.
DATA r TYPE string.

START-OF-SELECTION.
  amount = amount * k + twice.
  r = amount.
  WRITE / r.
  IF k < limit AND amount > rate.
    WRITE / \`compared\`.
  ENDIF.
  r = text+2(3).
  WRITE / r.
  r = CONV i( rate ).
  WRITE / r.
  DATA(copy) = limit.
  r = copy.
  WRITE / r.
  DO limit TIMES.
    r = sy-index.
  ENDDO.
  WRITE / r.
  CASE k.
    WHEN limit.
      WRITE / \`limit\`.
    WHEN OTHERS.
      WRITE / \`other\`.
  ENDCASE.`);
  assert.deepEqual(result, {
    stdout: "7.50\ncompared\ncde\n2\n005\n5\nother\n",
  });
});

test("VALUE of a constant works as the constant's literal", () => {
  // per the ABAP keyword documentation of DATA, a constant after VALUE works as the literal after VALUE of its own
  // declaration, not as its value: '123' into i, not the 23 of the n LENGTH 2
  const result = run("prog", `REPORT zprobe.
CONSTANTS short TYPE n LENGTH 2 VALUE '123'.
CONSTANTS wide TYPE i VALUE short.
CONSTANTS wider TYPE int8 VALUE wide.
DATA from_short TYPE i VALUE short.
DATA cut TYPE c LENGTH 3 VALUE 'abcdef'.
CONSTANTS cut2 TYPE c LENGTH 2 VALUE 'abcdef'.
DATA from_cut2 TYPE c LENGTH 4 VALUE cut2.
DATA r TYPE string.

START-OF-SELECTION.
  r = short.
  WRITE / r.
  r = wide.
  WRITE / r.
  r = wider.
  WRITE / r.
  r = from_short.
  WRITE / r.
  r = cut.
  WRITE / r.
  r = from_cut2.
  WRITE / r.`);
  assert.deepEqual(result, { stdout: "23\n123\n123\n123\nabc\nabcd\n" });
});

test("constants in a block and in a method", () => {
  const result = run("clas", `CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
    CONSTANTS step TYPE i VALUE 2.
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    CONSTANTS half TYPE p LENGTH 4 DECIMALS 1 VALUE '0.5'.
    DATA s TYPE string.
    s = half.
    out->write( s ).
    s = step.
    out->write( s ).
  ENDMETHOD.
ENDCLASS.`);
  // out->write( ) keeps the blank of the sign that the conversion to string leaves; WRITE drops trailing blanks
  assert.deepEqual(result, { stdout: "0.5 \n2 \n" });
});

test("the built-in constants", () => {
  const result = run("prog", `REPORT zprobe.
DATA flag TYPE abap_bool VALUE abap_true.
DATA c TYPE c LENGTH 1.
DATA r TYPE string.

START-OF-SELECTION.
  IF flag = abap_true AND flag <> abap_false.
    WRITE / \`true\`.
  ENDIF.
  flag = abap_false.
  IF flag IS INITIAL AND flag = space AND flag = abap_off.
    WRITE / \`false\`.
  ENDIF.
  flag = abap_on.
  c = abap_undefined.
  r = |{ flag }{ c }[{ space }]|.
  WRITE / r.`);
  assert.deepEqual(result, { stdout: "true\nfalse\nX-[]\n" });
});

test("TYPES of the elementary types", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_text TYPE string.
TYPES ty_name TYPE ty_text.
TYPES ty_code(5) TYPE c.
TYPES ty_flag.
TYPES ty_num TYPE n LENGTH 4.
DATA v TYPE p LENGTH 4 DECIMALS 1.
TYPES ty_like LIKE v.
DATA name TYPE ty_name VALUE \`name\`.
DATA code TYPE ty_code VALUE 'abcdefg'.
DATA flag TYPE ty_flag VALUE 'xy'.
DATA num TYPE ty_num VALUE '42'.
DATA like TYPE ty_like VALUE '2.25'.
DATA r TYPE string.

START-OF-SELECTION.
  WRITE / name.
  r = |{ code }{ flag }|.
  WRITE / r.
  r = num.
  WRITE / r.
  r = like.
  WRITE / r.
  r = CONV ty_num( 7 ).
  WRITE / r.
  TYPES ty_local TYPE decfloat16.
  DATA(local) = CONV ty_local( '1.50' ).
  r = local.
  WRITE / r.`);
  assert.deepEqual(result, { stdout: "name\nabcdex\n0042\n2.3\n0007\n1.50\n" });
});

test("constants and types the compiler does not compile yet", () => {
  const result = run("clas", `CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
    CONSTANTS rate TYPE p LENGTH 8 DECIMALS 2 VALUE '1.5'.
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    DATA s TYPE string.
    s = rate.
    out->write( s ).
  ENDMETHOD.
ENDCLASS.`);
  assert.equal(result.stdout, undefined);
  assert.match(result.refused ?? "", /:9:\d+: rate: only a constant of the procedure, or one that is a literal of its own type, is compiled yet/);

  const structured = run("prog", `REPORT zprobe.
CONSTANTS BEGIN OF k.
CONSTANTS a TYPE i VALUE 1.
CONSTANTS END OF k.`);
  assert.equal(structured.stdout, undefined);
  assert.match(structured.refused ?? "", /:2:\d+: Constants is not compiled yet/);
});
