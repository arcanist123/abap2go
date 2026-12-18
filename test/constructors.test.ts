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

test("VALUE with FOR builds the table in the target", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_i TYPE STANDARD TABLE OF i WITH EMPTY KEY.
DATA t TYPE ty_i.
DATA u TYPE ty_i.

START-OF-SELECTION.
  u = VALUE #( ( 3 ) ( 5 ) ).
  t = VALUE #( FOR y IN u INDEX INTO i ( y * i ) ).
  WRITE / |{ lines( t ) } { t[ 1 ] } { t[ 2 ] }|.
  t = VALUE #( FOR z IN t ( z ) ).
  WRITE / |{ lines( t ) }|.`);
  assert.deepEqual(result, { stdout: "2 3 10\n0\n" });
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

// FOR and REDUCE (docs/spec/constructors.md). The cells of for_reduce.tsv run them for every kind of table, addition and
// position; these tests run them in methods, with method calls, and where the compiler refuses them.

const FOR_LIB = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_row, k TYPE string, n TYPE i, END OF ty_row.
    TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    TYPES ty_ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    CLASS-METHODS rows RETURNING VALUE(r) TYPE ty_rows.
    CLASS-METHODS twice IMPORTING n TYPE i RETURNING VALUE(r) TYPE i.
    CLASS-METHODS squares IMPORTING up_to TYPE i RETURNING VALUE(r) TYPE ty_ints.
    CLASS-METHODS fact IMPORTING n TYPE i RETURNING VALUE(r) TYPE i.
    CLASS-METHODS keys IMPORTING rows TYPE ty_rows RETURNING VALUE(r) TYPE string.
    CLASS-METHODS sum IMPORTING rows TYPE ty_rows RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD rows.
    r = VALUE #( ( k = \`a\` n = 1 ) ( k = \`b\` n = 2 ) ( k = \`a\` n = 4 ) ( k = \`c\` n = 8 ) ).
  ENDMETHOD.
  METHOD twice.
    r = n * 2.
  ENDMETHOD.
  METHOD squares.
    r = VALUE #( FOR i = 1 UNTIL i > up_to ( i * i ) ).
  ENDMETHOD.
  METHOD fact.
    r = REDUCE #( INIT p = 1 FOR i = 2 WHILE i <= n NEXT p = p * i ).
  ENDMETHOD.
  METHOD keys.
    r = REDUCE #( INIT s = \`\` FOR GROUPS g OF l IN rows GROUP BY l-k
      NEXT s = |{ s }{ g }{ REDUCE i( INIT n = 0 FOR m IN GROUP g NEXT n = n + m-n ) } | ).
  ENDMETHOD.
  METHOD sum.
    r = REDUCE i( INIT s = 0 FOR l IN rows NEXT s = s + l-n ).
  ENDMETHOD.
ENDCLASS.
` };
const FOR_DATA = `DATA x TYPE i.
DATA t TYPE zcl_lib=>ty_rows.
DATA u TYPE zcl_lib=>ty_ints.
t = zcl_lib=>rows( ).
`;

test("FOR and REDUCE in methods, and with method calls as their operands", () => {
  assert.deepEqual(run("clas", classrun(`${FOR_DATA}u = zcl_lib=>squares( 4 ).
out->write( |{ lines( u ) } { u[ 4 ] } { zcl_lib=>fact( 5 ) } { zcl_lib=>keys( t ) }| ).
out->write( |{ zcl_lib=>sum( VALUE #( FOR l IN t WHERE ( k = \`a\` ) ( l ) ) ) }| ).
out->write( |{ zcl_lib=>twice( REDUCE #( INIT s = 0 FOR l IN t NEXT s = s + l-n ) ) }| ).
x = REDUCE #( INIT s = 0 FOR j = zcl_lib=>twice( 1 ) THEN zcl_lib=>twice( j ) UNTIL zcl_lib=>twice( j ) > 40 NEXT s = s + j ).
out->write( |{ x }| ).
t = VALUE #( FOR l IN zcl_lib=>rows( ) FROM zcl_lib=>twice( 1 ) LET h = zcl_lib=>twice( l-n ) IN ( k = l-k n = h ) ).
out->write( zcl_lib=>keys( t ) ).`), undefined, FOR_LIB),
  { stdout: "4 16 120 a5 b2 c8 \n5\n30\n30\nb4 a8 c16 \n" });
});

test("FOR ... IN GROUP runs over the members of a loop around the statement, also in a condition", () => {
  assert.deepEqual(run("clas", classrun(`${FOR_DATA}LOOP AT t INTO DATA(w) GROUP BY w-k INTO DATA(g).
  x = REDUCE i( INIT s = 0 FOR m IN GROUP g NEXT s = s + m-n ).
  IF lines( VALUE zcl_lib=>ty_rows( FOR m IN GROUP g ( m ) ) ) > 1.
    out->write( |{ g }: { x }| ).
  ENDIF.
  LOOP AT GROUP g INTO DATA(o) WHERE n < REDUCE i( INIT s = 0 FOR m IN GROUP g NEXT s = s + m-n ).
    out->write( |{ o-k }{ o-n }| ).
  ENDLOOP.
ENDLOOP.
u = VALUE #( FOR GROUPS h OF l IN t GROUP BY ( k = l-k size = GROUP SIZE ) DESCENDING
  FOR q IN GROUP h ( h-size * 10 + q-n ) ).
LOOP AT u INTO x.
  out->write( |{ x }| ).
ENDLOOP.`), undefined, FOR_LIB), { stdout: "a: 5\na1\na4\n18\n12\n21\n24\n" });
});

test("an exception in a FOR leaves the rows inserted so far, and a condition is evaluated for every pass of WHILE", () => {
  assert.deepEqual(run("clas", classrun(`${FOR_DATA}TRY.
    t = VALUE #( BASE t FOR i = 1 UNTIL i > 3 ( n = 1 / ( i - 2 ) ) ).
  CATCH cx_sy_zerodivide.
    out->write( |{ lines( t ) }| ).
ENDTRY.
x = 20.
WHILE x > REDUCE i( INIT s = 0 FOR l IN t WHERE ( n > 0 ) NEXT s = s + l-n ).
  x = x - 1.
ENDWHILE.
out->write( |{ x }| ).`), undefined, FOR_LIB), { stdout: "5\n15\n" });
});

test("FOR and REDUCE the compiler does not compile", () => {
  for (const [code, finding] of [
    ["x = strlen( REDUCE string( INIT s = `` FOR l IN t NEXT s = s && zcl_lib=>twice( l-n ) ) ).",
      /a method call inside is not compiled in this operand yet/],
    ["t = VALUE #( FOR GROUPS g OF l IN t GROUP BY l-k ASCENDING AS TEXT ( k = g ) ).", /the order AS TEXT is not compiled yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(FOR_DATA + code), undefined, FOR_LIB);
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});

// CORRESPONDING (docs/spec/corresponding.md). The cells of corresponding.tsv run it for every kind of table, addition and
// position; these tests run it in methods, with method calls, and where the compiler refuses it.

const CORR_LIB = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_row, k TYPE string, n TYPE i, END OF ty_row.
    TYPES: BEGIN OF ty_out, n TYPE i, id TYPE string, k TYPE string, END OF ty_out.
    TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    TYPES ty_outs TYPE SORTED TABLE OF ty_out WITH UNIQUE KEY k.
    CLASS-METHODS rows RETURNING VALUE(r) TYPE ty_rows.
    CLASS-METHODS row IMPORTING n TYPE i RETURNING VALUE(r) TYPE ty_row.
    CLASS-METHODS outs IMPORTING rows TYPE ty_rows RETURNING VALUE(r) TYPE ty_outs.
    CLASS-METHODS swap CHANGING c TYPE ty_out.
    CLASS-METHODS text IMPORTING outs TYPE ty_outs RETURNING VALUE(r) TYPE string.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD rows.
    r = VALUE #( ( k = \`b\` n = 1 ) ( k = \`a\` n = 2 ) ( k = \`b\` n = 4 ) ).
  ENDMETHOD.
  METHOD row.
    r = VALUE #( k = |r{ n }| n = n ).
  ENDMETHOD.
  METHOD outs.
    r = CORRESPONDING #( rows DISCARDING DUPLICATES MAPPING id = k ).
  ENDMETHOD.
  METHOD swap.
    c = CORRESPONDING #( BASE ( c ) c MAPPING k = id id = k ).
  ENDMETHOD.
  METHOD text.
    LOOP AT outs INTO DATA(o).
      r = |{ r }{ o-k }/{ o-id }/{ o-n } |.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
` };
const CORR_DATA = `DATA t TYPE zcl_lib=>ty_rows.
DATA u TYPE zcl_lib=>ty_outs.
DATA o TYPE zcl_lib=>ty_out.
`;

test("CORRESPONDING in methods, and with method calls as its operands", () => {
  assert.deepEqual(run("clas", classrun(`${CORR_DATA}t = zcl_lib=>rows( ).
u = zcl_lib=>outs( t ).
out->write( zcl_lib=>text( u ) ).
out->write( zcl_lib=>text( CORRESPONDING #( t DISCARDING DUPLICATES ) ) ).
u = CORRESPONDING #( zcl_lib=>rows( ) DISCARDING DUPLICATES MAPPING k = DEFAULT \`c\` ).
out->write( zcl_lib=>text( u ) ).
o = CORRESPONDING #( zcl_lib=>row( 7 ) MAPPING id = k DEFAULT \`none\` ).
out->write( |{ o-k }/{ o-id }/{ o-n }| ).
o-id = \`x\`.
zcl_lib=>swap( CHANGING c = o ).
out->write( |{ o-k }/{ o-id }/{ o-n }| ).
u = VALUE #( FOR r IN zcl_lib=>rows( ) WHERE ( n < 3 ) ( CORRESPONDING #( r EXCEPT n ) ) ).
out->write( zcl_lib=>text( u ) ).`), undefined, CORR_LIB),
  { stdout: "a/a/2 b/b/1 \na//2 b//1 \nc//1 \nr7/r7/7\nx/r7/7\na//0 b//0 \n" });
});

test("a missing row as the operand of CORRESPONDING leaves the target", () => {
  assert.deepEqual(run("clas", classrun(`${CORR_DATA}t = zcl_lib=>rows( ).
o = CORRESPONDING #( t[ lines( t ) ] MAPPING id = k ).
out->write( |{ o-k }/{ o-id }/{ o-n }| ).
TRY.
    o = CORRESPONDING #( t[ k = \`z\` ] ).
  CATCH cx_sy_itab_line_not_found.
    out->write( |none { o-k }/{ o-id }/{ o-n }| ).
ENDTRY.`), undefined, CORR_LIB), { stdout: "b/b/4\nnone b/b/4\n" });
});

test("CORRESPONDING the compiler does not compile", () => {
  for (const [code, finding] of [
    ["o = CORRESPONDING #( EXACT t[ 1 ] ).", /EXACT is not compiled/],
    ["out->write( zcl_lib=>text( CORRESPONDING #( zcl_lib=>rows( ) ) ) ).",
      /a method call inside is not compiled in this operand yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(CORR_DATA + code), undefined, CORR_LIB);
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});

// FILTER (docs/spec/constructors.md). The cells of filter.tsv run it for every kind of key, operator and position; these
// tests run it in methods, with method calls, and where the compiler refuses it.

const FILTER_LIB = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_row, k TYPE string, n TYPE i, END OF ty_row.
    TYPES ty_rows TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY k n.
    TYPES ty_keys TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line.
    CLASS-METHODS rows RETURNING VALUE(r) TYPE ty_rows.
    CLASS-METHODS key IMPORTING k TYPE string RETURNING VALUE(r) TYPE string.
    CLASS-METHODS only IMPORTING rows TYPE ty_rows keys TYPE ty_keys RETURNING VALUE(r) TYPE ty_rows.
    CLASS-METHODS without IMPORTING n TYPE i CHANGING rows TYPE ty_rows.
    CLASS-METHODS text IMPORTING rows TYPE ty_rows RETURNING VALUE(r) TYPE string.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD rows.
    r = VALUE #( ( k = \`b\` n = 1 ) ( k = \`a\` n = 2 ) ( k = \`b\` n = 4 ) ( k = \`c\` n = 3 ) ).
  ENDMETHOD.
  METHOD key.
    r = k.
  ENDMETHOD.
  METHOD only.
    r = FILTER #( rows IN keys WHERE k = table_line ).
  ENDMETHOD.
  METHOD without.
    rows = FILTER #( rows EXCEPT WHERE k = \`b\` AND n >= n ).
  ENDMETHOD.
  METHOD text.
    LOOP AT rows INTO DATA(o).
      r = |{ r }{ o-k }{ o-n } |.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
` };
const FILTER_DATA = `DATA t TYPE zcl_lib=>ty_rows.
`;

test("FILTER in methods, and with method calls as its operands", () => {
  assert.deepEqual(run("clas", classrun(`${FILTER_DATA}t = zcl_lib=>rows( ).
DATA(keys) = VALUE zcl_lib=>ty_keys( ( \`a\` ) ( \`c\` ) ).
DATA(some) = zcl_lib=>only( rows = t keys = keys ).
out->write( zcl_lib=>text( some ) ).
out->write( zcl_lib=>text( FILTER #( t WHERE k > \`a\` ) ) ).
zcl_lib=>without( EXPORTING n = 2 CHANGING rows = t ).
out->write( zcl_lib=>text( t ) ).
t = FILTER zcl_lib=>ty_rows( zcl_lib=>rows( ) WHERE k = zcl_lib=>key( \`b\` ) AND n < 10 / 4 ).
out->write( zcl_lib=>text( t ) ).`), undefined, FILTER_LIB), { stdout: "a2 c3 \nb1 b4 c3 \na2 b1 c3 \nb1 \n" });
});

test("a missing row as an operand of FILTER leaves the target", () => {
  assert.deepEqual(run("clas", classrun(`${FILTER_DATA}t = zcl_lib=>rows( ).
TRY.
    t = FILTER #( t WHERE k = t[ k = \`z\` ]-k ).
  CATCH cx_sy_itab_line_not_found.
    out->write( zcl_lib=>text( t ) ).
ENDTRY.`), undefined, FILTER_LIB), { stdout: "a2 b1 b4 c3 \n" });
});

test("FILTER the compiler does not compile", () => {
  for (const [code, finding] of [
    ["t = FILTER #( t WHERE k(1) = `b` ).", /a subfield of a component is not compiled/],
    ["t = FILTER #( t WHERE k+1(1) = `b` ).", /a subfield of a component is not compiled/],
    ["t = FILTER #( t WHERE k = `b` OR k = `c` ).", /this condition is not compiled/],
    ["out->write( zcl_lib=>text( FILTER zcl_lib=>ty_rows( zcl_lib=>rows( ) WHERE k = `b` ) ) ).",
      /a method call inside is not compiled in this operand yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(FILTER_DATA + code), undefined, FILTER_LIB);
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});
