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
  ENDIF.`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:9:\d+: CONV ty_s\( st \): only CONV of a data object or an arithmetic expression into an elementary type is compiled yet/);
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

test("VALUE with FOR is not compiled yet", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_i TYPE STANDARD TABLE OF i WITH EMPTY KEY.
DATA t TYPE ty_i.
DATA u TYPE ty_i.

START-OF-SELECTION.
  t = VALUE #( FOR y IN u ( y ) ).`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:7:\d+: .*VALUE with FOR is not compiled yet/);
});

// COND, SWITCH and LET (docs/spec/constructors.md). The cells of cond_switch.tsv run them for every type and position;
// these tests run them in methods, with method calls, and where the compiler refuses them.

test("COND, SWITCH and LET with method calls, only the result chosen is evaluated", () => {
  const lib = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS note IMPORTING n TYPE i CHANGING log TYPE string RETURNING VALUE(r) TYPE i.
    CLASS-METHODS name IMPORTING n TYPE i RETURNING VALUE(r) TYPE string.
    CLASS-METHODS size IMPORTING s TYPE string RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD note.
    log = |{ log }{ n } |.
    r = n.
  ENDMETHOD.
  METHOD name.
    r = SWITCH #( n WHEN 1 THEN \`one\` WHEN 2 OR 3 THEN \`few\` ELSE |{ n }| ).
  ENDMETHOD.
  METHOD size.
    r = COND #( LET h = strlen( s ) IN WHEN h > 3 THEN h * 10 ELSE h ).
  ENDMETHOD.
ENDCLASS.
` };
  assert.deepEqual(run("clas", classrun(`DATA x TYPE i.
DATA log TYPE string.
x = COND #( WHEN zcl_lib=>note( EXPORTING n = 1 CHANGING log = log ) = 2 THEN zcl_lib=>note( EXPORTING n = 3 CHANGING log = log )
            WHEN zcl_lib=>note( EXPORTING n = 4 CHANGING log = log ) = 4 THEN zcl_lib=>note( EXPORTING n = 5 CHANGING log = log )
            WHEN zcl_lib=>note( EXPORTING n = 6 CHANGING log = log ) = 6 THEN zcl_lib=>note( EXPORTING n = 7 CHANGING log = log )
            ELSE zcl_lib=>note( EXPORTING n = 8 CHANGING log = log ) ).
out->write( |{ log }= { x }| ).
CLEAR log.
x = SWITCH #( zcl_lib=>note( EXPORTING n = 2 CHANGING log = log )
  WHEN 1 THEN zcl_lib=>note( EXPORTING n = 3 CHANGING log = log )
  WHEN 2 THEN zcl_lib=>note( EXPORTING n = 4 CHANGING log = log ) ).
out->write( |{ log }= { x }| ).
CLEAR log.
x = COND #( LET h = zcl_lib=>note( EXPORTING n = 9 CHANGING log = log )
                k = zcl_lib=>note( EXPORTING n = h CHANGING log = log ) IN WHEN h = k THEN h * k ).
out->write( |{ log }= { x }| ).
out->write( zcl_lib=>name( 1 ) && zcl_lib=>name( 3 ) && zcl_lib=>name( 7 ) ).
out->write( |{ zcl_lib=>size( \`abcd\` ) } { zcl_lib=>size( \`ab\` ) }| ).`), undefined, lib),
  { stdout: "1 4 5 = 5\n2 4 = 4\n9 9 = 81\nonefew7\n40 2\n" });
});

test("a helper field of LET has its own type in every method, and is one field in a procedure", () => {
  const lib = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS text RETURNING VALUE(r) TYPE string.
    CLASS-METHODS number RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD text.
    r = CONV #( LET h = \`abc\` IN h && h ).
  ENDMETHOD.
  METHOD number.
    DATA d TYPE REF TO i.
    r = CONV i( LET h = 7 IN h * 2 ).
    d = COND #( LET h = 5 IN WHEN h = 5 THEN REF #( h ) ).
    r = r + d->*.
    DATA(u) = CONV i( LET h = 100 IN h ).
    r = r + d->*.
  ENDMETHOD.
ENDCLASS.
` };
  assert.deepEqual(run("clas", classrun(`out->write( zcl_lib=>text( ) ).
out->write( |{ zcl_lib=>number( ) }| ).`), undefined, lib), { stdout: "abcabc\n119\n" });
});

test("COND, SWITCH and LET the compiler does not compile", () => {
  const lib = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS next RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD next.
    r = 1.
  ENDMETHOD.
ENDCLASS.
` };
  for (const [code, finding] of [
    ["x = COND #( WHEN x = 0 THEN 1 ELSE THROW cx_sy_zerodivide( ) ).", /THROW/],
    ["x = SWITCH #( x WHEN 1 THEN 2 ELSE THROW cx_sy_zerodivide( ) ).", /THROW/],
    ["x = 1 + COND i( WHEN x = 0 THEN zcl_lib=>next( ) ).", /COND .*a method call inside is not compiled in this operand yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(`DATA x TYPE i.\n${code}`), undefined, lib);
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});
