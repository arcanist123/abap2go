import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// CONV type( x ) and EXACT type( x ) of elementary types: computed ahead of the statement as a value of the type, of a
// data object by the conversion rules or EXACT's checks, of an arithmetic expression with the type as its result
// (docs/spec/calculation.md, "Other places an expression is calculated"). The cells of exact_*.tsv,
// calculation_contexts.tsv and special_calculation.tsv run them for every kind of operand; these tests run them in
// the positions a statement can hold them.

test("CONV and EXACT as sources, operands and in conditions", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_p8_2 TYPE p LENGTH 8 DECIMALS 2.
DATA a TYPE i VALUE 7.
DATA r TYPE ty_p8_2.
DATA s TYPE string.
DATA f TYPE f.

START-OF-SELECTION.
  r = CONV #( a ).
  s = r.
  WRITE / s.
  r = CONV ty_p8_2( a / 3 ).
  s = r.
  WRITE / s.
  s = EXACT string( a ).
  WRITE / s.
  r = EXACT #( a ) + CONV i( a / 2 ) * 2.
  s = r.
  WRITE / s.
  s = CONV string( ( a + 1 ) / 2 ).
  WRITE / s.
  f = CONV f( a ).
  IF CONV i( a / 2 ) = 4 AND f > CONV f( 6 ).
    WRITE / 'compared'.
  ENDIF.
  TRY.
      r = EXACT ty_p8_2( a / 3 ).
    CATCH cx_sy_conversion_rounding.
      WRITE / |rounding, kept { r }|.
  ENDTRY.
  TRY.
      s = CONV string( EXACT i( \`7.5\` ) ).
    CATCH cx_sy_conversion_rounding.
      WRITE / 'rounding of a text'.
  ENDTRY.`);
  assert.deepEqual(result, {
    stdout: "7.00\n2.33\n7\n15.00\n4\ncompared\nrounding, kept 15.00\nrounding of a text\n",
  });
});

test("CONV and EXACT the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
TYPES: BEGIN OF ty_s,
         a TYPE i,
       END OF ty_s.
DATA a TYPE i.
DATA st TYPE ty_s.

START-OF-SELECTION.
  IF CONV ty_s( st ) = st.
  ENDIF.
  a = CONV i( LET x = 1 IN x ).`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:9:\d+: CONV ty_s\( st \): only CONV of a data object or an arithmetic expression into an elementary type is compiled yet/);
  assert.match(refused, /:11:\d+: CONV i\( LET x = 1 IN x \): only CONV of a data object/);
});

// VALUE for structures and internal tables (docs/spec/constructors.md). The cells of value_constructor.tsv run it for
// every kind of table and target; these tests run it where a cell has no place for it: in methods, with method calls,
// with components of an included structure, and in loops inside one another.

test("VALUE with method calls, parameters and a RETURNING result", () => {
  const lib = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES BEGIN OF ty_r.
    TYPES k TYPE c LENGTH 2.
    TYPES n TYPE i.
    TYPES END OF ty_r.
    TYPES ty_t TYPE STANDARD TABLE OF ty_r WITH EMPTY KEY.
    CLASS-METHODS next CHANGING n TYPE i RETURNING VALUE(r) TYPE i.
    CLASS-METHODS fill IMPORTING n TYPE i RETURNING VALUE(r) TYPE ty_t.
    CLASS-METHODS add CHANGING c TYPE ty_t.
    CLASS-METHODS show IMPORTING i TYPE ty_t RETURNING VALUE(r) TYPE string.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD next.
    n = n + 1.
    r = n.
  ENDMETHOD.
  METHOD fill.
    r = VALUE #( ( k = 'a' n = n ) ( k = 'b' n = n + 1 ) ).
  ENDMETHOD.
  METHOD add.
    c = VALUE #( BASE c ( k = 'z' n = lines( c ) ) ).
  ENDMETHOD.
  METHOD show.
    DATA w TYPE ty_r.
    LOOP AT i INTO w.
      r = |{ r }{ w-k }{ w-n } |.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
` };
  assert.deepEqual(run("clas", classrun(`DATA t TYPE zcl_lib=>ty_t.
DATA u TYPE zcl_lib=>ty_t.
DATA w TYPE zcl_lib=>ty_r.
DATA n TYPE i.
t = VALUE #( ( k = 'p' n = zcl_lib=>next( CHANGING n = n ) ) ( k = 'q' n = zcl_lib=>next( CHANGING n = n ) ) ).
out->write( zcl_lib=>show( t ) ).
w = VALUE #( k = 'w' n = zcl_lib=>next( CHANGING n = n ) ).
u = zcl_lib=>fill( 5 ).
u = VALUE #( BASE u ( w ) ( LINES OF t FROM 2 ) ).
zcl_lib=>add( CHANGING c = u ).
out->write( zcl_lib=>show( u ) ).
out->write( zcl_lib=>show( VALUE #( ( k = 'x' n = 1 ) ( LINES OF t ) ) ) ).`), undefined, lib),
  { stdout: "p1 q2 \na5 b6 w3 q2 z4 \nx1 p1 q2 \n" });
});

test("VALUE names the components of an included structure directly, with the group or as a whole", () => {
  const result = run("prog", `REPORT zprobe.
TYPES: BEGIN OF ty_g,
         a TYPE i,
         b TYPE i,
       END OF ty_g.
TYPES: BEGIN OF ty_s,
         k TYPE c LENGTH 1.
         INCLUDE TYPE ty_g AS g.
TYPES:   z TYPE i,
       END OF ty_s.
DATA s TYPE ty_s.

START-OF-SELECTION.
  s = VALUE #( k = 'x' a = 1 b = 2 z = 3 ).
  WRITE / |{ s-k } { s-a } { s-b } { s-z }|.
  s = VALUE #( g-a = 4 g-b = 5 ).
  WRITE / |{ s-k } { s-a } { s-b } { s-z }|.
  s = VALUE #( BASE s z = 9 g = VALUE #( b = 7 ) ).
  WRITE / |{ s-k } { s-a } { s-b } { s-z }|.`);
  assert.deepEqual(result, { stdout: "x 1 2 3\n 4 5 0\n 0 7 9\n" });
});

test("VALUE in loops, with tables in rows", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_i TYPE STANDARD TABLE OF i WITH EMPTY KEY.
TYPES: BEGIN OF ty_o,
         id TYPE i,
         l  TYPE ty_i,
       END OF ty_o.
DATA o TYPE SORTED TABLE OF ty_o WITH UNIQUE KEY id.
DATA w TYPE ty_o.
DATA n TYPE i.
DATA sum TYPE i.

START-OF-SELECTION.
  DO 3 TIMES.
    o = VALUE #( BASE o ( id = 4 - sy-index l = VALUE #( ( sy-index ) ( sy-index * 10 ) ) ) ).
  ENDDO.
  LOOP AT o INTO w.
    sum = 0.
    w-l = VALUE #( BASE w-l ( lines( w-l ) ) ).
    LOOP AT w-l INTO n.
      sum = sum + n.
    ENDLOOP.
    WRITE / |{ w-id } { lines( w-l ) } { sum }|.
  ENDLOOP.`);
  assert.deepEqual(result, { stdout: "1 3 35\n2 3 24\n3 3 13\n" });
});

test("VALUE with LET and FOR is not compiled yet", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_i TYPE STANDARD TABLE OF i WITH EMPTY KEY.
DATA t TYPE ty_i.
DATA u TYPE ty_i.

START-OF-SELECTION.
  t = VALUE #( LET x = 1 IN ( x ) ).
  t = VALUE #( FOR y IN u ( y ) ).`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:7:\d+: .*VALUE with LET is not compiled yet/);
  assert.match(refused, /:8:\d+: .*VALUE with FOR is not compiled yet/);
});
