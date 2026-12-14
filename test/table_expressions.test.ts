import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// Table expressions that are read, written and pointed at (docs/spec/table_expressions.md) where the cells of itab_expression.tsv do not go:
// among the operands of other statements, in conditions evaluated more than once, and inside each other's brackets.

const TYPES = `TYPES: BEGIN OF ty_row, k TYPE c LENGTH 3, n TYPE i, END OF ty_row.
TYPES: BEGIN OF ty_other, a TYPE c LENGTH 3, b TYPE i, END OF ty_other.
TYPES ints TYPE STANDARD TABLE OF i WITH EMPTY KEY.
TYPES: BEGIN OF ty_deep, k TYPE c LENGTH 3, t TYPE ints, END OF ty_deep.
DATA t TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA h TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY k.
DATA l TYPE ints.
DATA e TYPE ints.
DATA dt TYPE STANDARD TABLE OF ty_deep WITH EMPTY KEY.
DATA d TYPE ty_deep.
DATA w TYPE ty_row.
DATA o TYPE ty_other.
DATA x TYPE i.
DATA s TYPE string.
w-k = 'a'. w-n = 1. APPEND w TO t. INSERT w INTO TABLE h.
w-k = 'b'. w-n = 2. APPEND w TO t. INSERT w INTO TABLE h.
w-k = 'c'. w-n = 3. APPEND w TO t. INSERT w INTO TABLE h.
APPEND 3 TO l. APPEND 1 TO l. APPEND 2 TO l.
d-k = 'x'. d-t = l. APPEND d TO dt.
`;

/** The output of a class root whose main runs body behind TYPES. */
function outputs(body: string, expected: string) {
  assert.deepEqual(run("clas", classrun(TYPES + body)), { stdout: expected });
}

test("in conditions evaluated in every pass, and in the operands of other statements", () => {
  outputs(`x = 1.
WHILE t[ x ]-k <> 'c'.
  x = x + 1.
ENDWHILE.
s = |{ x } |.
CASE t[ 2 ]-n.
  WHEN 3. s = s && \`three \`.
  WHEN 2. s = s && \`two \`.
ENDCASE.
DO l[ 3 ] TIMES.
  s = s && |{ t[ sy-index ]-k WIDTH = 2 }|.
ENDDO.
LOOP AT t INTO w WHERE n >= l[ 3 ] AND k <> h[ n = 3 ]-k.
  s = s && |{ w-k }{ w-n } |.
ENDLOOP.
APPEND t[ 1 ] TO t.
APPEND l[ 1 ] TO l.
s = s && |{ lines( t ) }{ t[ 4 ]-k }{ l[ lines( l ) ] }|.
s = s && to_upper( t[ 3 ]-k ).
out->write( s ).`, "3 two a b b2 4a3C\n");
});

test("whole rows: compatible, of another structure, compared, and structured components of a chain", () => {
  outputs(`o = t[ 2 ].
s = |{ o-a }{ o-b } |.
w = h[ k = t[ 3 ]-k ].
IF w = t[ 3 ] AND w <> t[ 1 ]. s = s && \`equal \`. ENDIF.
IF t[ 1 ] IS NOT INITIAL. s = s && \`filled \`. ENDIF.
d = dt[ 1 ].
IF d-t = dt[ k = 'x' ]-t AND d = dt[ 1 ]. s = s && \`deep \`. ENDIF.
DATA(row) = t[ n = dt[ 1 ]-t[ 3 ] ].
e = dt[ 1 ]-t.
CLEAR dt.
s = s && |{ row-k }{ lines( e ) }|.
out->write( s ).`, "b2 equal filled deep b3\n");
});

test("a LOOP over the table of a table expression keeps its table while the operands and the outer table change", () => {
  outputs(`x = 1.
LOOP AT dt[ x ]-t INTO DATA(v).
  x = x + 5.
  APPEND d TO dt.
  APPEND d TO dt.
  s = s && |{ v } |.
ENDLOOP.
s = s && |{ x } { lines( dt ) }|.
out->write( s ).`, "3 1 2 16 7\n");
});

test("a missing row is caught, and one inside the brackets raises its exception for an empty table too", () => {
  outputs(`TRY.
    w = t[ k = 'z' ].
  CATCH cx_sy_itab_line_not_found.
    s = |{ w-k } |.
ENDTRY.
TRY.
    IF line_exists( e[ table_line = l[ 9 ] ] ). s = s && \`found \`. ENDIF.
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`inner \`.
ENDTRY.
TRY.
    IF line_exists( e[ t[ k = 'z' ]-k ] ). s = s && \`found \`. ENDIF.
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`index \`.
ENDTRY.
TRY.
    x = dt[ 9 ]-t[ 1 / 0 ].
  CATCH cx_sy_itab_line_not_found.
    s = s && \`row\`.
  CATCH cx_sy_zerodivide.
    s = s && \`operand\`.
ENDTRY.
out->write( s ).`, "c inner index operand\n");
});

test("operands of the statements on tables, and subfields", () => {
  outputs(`DELETE TABLE l FROM l[ 2 ].
s = |{ lines( l ) }{ l[ 1 ] }{ l[ 2 ] } |.
DELETE l INDEX l[ 2 ].
s = s && |{ lines( l ) }{ l[ 1 ] } |.
MODIFY t FROM t[ 1 ] INDEX 2.
INSERT t[ 3 ] INTO t INDEX 1.
LOOP AT t INTO w TO l[ 1 ].
  s = s && w-k(1).
ENDLOOP.
READ TABLE h INTO w WITH TABLE KEY k = t[ 2 ]-k.
s = s && | { w-n }|.
IF t[ 1 ]-k(1) = 'c' OR t[ 99 ]-k+1(1) = 'x'. s = s && 'sub'. ENDIF.
MOVE-CORRESPONDING t[ 2 ] TO d.
s = s && |{ d-k }{ t[ 2 ]-n * 10 + t[ 1 ]-n }|.
TRY.
    READ TABLE e INTO x WITH KEY table_line = l[ 9 ].
  CATCH cx_sy_itab_line_not_found.
    s = s && \` caught\`.
ENDTRY.
out->write( s ).`, "212 11 c 1suba13 caught\n");
});

test("in methods, and as actual parameters, whose rows stay in their place while the method changes the table", () => {
  const lib = {
    "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_t TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    CLASS-METHODS at
      IMPORTING t TYPE ty_t
                n TYPE i
      RETURNING VALUE(r) TYPE i.
    CLASS-METHODS grow
      IMPORTING p TYPE i
      CHANGING t TYPE ty_t
      RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD at.
    r = t[ n ] + t[ table_line = t[ 1 ] ].
  ENDMETHOD.
  METHOD grow.
    DO 20 TIMES.
      APPEND sy-index TO t.
    ENDDO.
    MODIFY t FROM 50 INDEX 1.
    r = p.
  ENDMETHOD.
ENDCLASS.
`,
    "zcl_lib.clas.xml": abapgit("LCL_OBJECT_CLAS",
      "   <VSEOCLASS><CLSNAME>ZCL_LIB</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>"),
  };
  const body = `DATA l TYPE zcl_lib=>ty_t.
DATA x TYPE i.
DATA s TYPE string.
APPEND 2 TO l.
APPEND 7 TO l.
x = zcl_lib=>at( t = l n = 2 ).
s = |{ x } |.
x = zcl_lib=>at( t = l n = l[ 1 ] ).
s = s && |{ x } |.
x = zcl_lib=>grow( EXPORTING p = l[ 1 ] CHANGING t = l ).
s = s && |{ x }|.
out->write( s ).`;
  assert.deepEqual(run("clas", classrun(body), undefined, lib), { stdout: "9 9 50\n" });
});

test("written: operators, SET BIT, references, chains, and operands that are table expressions themselves", () => {
  outputs(`TYPES: BEGIN OF ty_ref, d TYPE REF TO ty_row, s TYPE string, x TYPE x LENGTH 1, END OF ty_ref.
DATA r TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA f TYPE ty_ref.
APPEND f TO r.
l[ 1 ] = 7.
l[ 2 ] = l[ 1 ] * 2.
l[ lines( l ) ] *= l[ 2 ] - 4.
s = |{ l[ 1 ] } { l[ 2 ] } { l[ 3 ] }|.
r[ 1 ]-s &&= \`ab\`.
r[ 1 ]-s &&= |{ t[ 2 ]-k WIDTH = 2 }c|.
SET BIT 3 OF r[ 1 ]-x.
r[ 1 ]-d = REF #( w ).
r[ 1 ]-d->n = 8.
r[ 1 ]-d->k+1(1) = 'q'.
s = s && | { r[ 1 ]-s } { r[ 1 ]-x } { w-k }{ w-n }|.
h[ k = t[ 3 ]-k ]-n -= 5.
t[ n = 2 ] = h[ k = 'c' ].
s = s && | { t[ 2 ]-k }{ t[ 2 ]-n }|.
t[ k = 'a' ]-k = 'zz'.
t[ 1 ]-n = t[ 1 ]-n + t[ 1 ]-n.
l[ l[ 3 ] - 19 ] = 4.
dt[ k = 'x' ]-t[ 3 ] += dt[ 1 ]-t[ 1 ].
dt[ 1 ]-t[ table_line = 1 ] = lines( dt[ 1 ]-t ).
s = s && | { t[ 1 ]-k }{ t[ 1 ]-n } { l[ 1 ] } { dt[ 1 ]-t[ 3 ] }{ dt[ 1 ]-t[ 2 ] }|.
CLEAR t[ 3 ].
CLEAR dt[ 1 ]-t[ 1 ].
CLEAR r[ 1 ]-s.
s = s && | [{ t[ 3 ]-k }{ t[ 3 ]-n }] { dt[ 1 ]-t[ 1 ] } [{ r[ 1 ]-s }]|.
out->write( s ).`, "7 14 20 abb c 20 cq8 c-2 zz2 4 53 [0] 0 []\n");
});

test("written: the row is found before the source is evaluated", () => {
  outputs(`TRY.
    l[ 9 ] = l[ 1 / 0 ].
  CATCH cx_sy_itab_line_not_found.
    s = \`row \`.
  CATCH cx_sy_zerodivide.
    s = \`operand \`.
ENDTRY.
TRY.
    l[ 9 ] += 1 / 0.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`row \`.
  CATCH cx_sy_zerodivide.
    s = s && \`operand \`.
ENDTRY.
TRY.
    CLEAR l[ 9 ].
  CATCH cx_sy_itab_line_not_found.
    s = s && \`clear \`.
ENDTRY.
TRY.
    t[ 1 ]-n = 2147483647 + t[ 9 ]-n.
  CATCH cx_sy_itab_line_not_found.
    s = s && |source { t[ 1 ]-n }|.
ENDTRY.
out->write( s ).`, "row row clear source 1\n");
});

test("written: the row stays the one found while a method in the source changes the table", () => {
  const lib = {
    "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_t TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    CLASS-METHODS grow CHANGING t TYPE ty_t RETURNING VALUE(r) TYPE i.
    CLASS-METHODS front CHANGING t TYPE ty_t RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD grow.
    DO 20 TIMES.
      APPEND sy-index TO t.
    ENDDO.
    r = 70.
  ENDMETHOD.
  METHOD front.
    INSERT 9 INTO t INDEX 1.
    r = 80.
  ENDMETHOD.
ENDCLASS.
`,
    "zcl_lib.clas.xml": abapgit("LCL_OBJECT_CLAS",
      "   <VSEOCLASS><CLSNAME>ZCL_LIB</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>"),
  };
  const body = `DATA l TYPE zcl_lib=>ty_t.
DATA s TYPE string.
APPEND 2 TO l.
APPEND 7 TO l.
l[ 2 ] = zcl_lib=>grow( CHANGING t = l ).
s = |{ l[ 2 ] }|.
l[ 2 ] = zcl_lib=>front( CHANGING t = l ).
s = s && | { l[ 1 ] } { l[ 2 ] } { l[ 3 ] }|.
out->write( s ).`;
  assert.deepEqual(run("clas", classrun(body), undefined, lib), { stdout: "70 9 2 80\n" });
  // an actual parameter that the method writes
  const refused = run("clas", classrun(`DATA t TYPE STANDARD TABLE OF zcl_lib=>ty_t WITH EMPTY KEY.
DATA x TYPE i.
x = zcl_lib=>grow( CHANGING t = t[ 1 ] ).`), undefined, lib);
  assert.match(refused.refused ?? "", /only a variable, a component or a subfield is compiled as target yet/, JSON.stringify(refused));
});

test("ASSIGN: the search sets sy-subrc and sy-tabix before the next brackets are evaluated, not before a calculation", () => {
  outputs(`TYPES: BEGIN OF ty_ref, k TYPE c LENGTH 3, d TYPE REF TO ty_row, END OF ty_ref.
DATA r TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA p TYPE STANDARD TABLE OF REF TO i WITH EMPTY KEY.
DATA f TYPE ty_ref.
FIELD-SYMBOLS <i> TYPE i.
APPEND f TO r.
f-d = REF #( w ).
APPEND f TO r.
APPEND REF #( x ) TO p.
x = 7.
ASSIGN p[ 1 ]->* TO <i>.
s = |{ sy-subrc }{ sy-tabix }{ <i> }|.
ASSIGN p[ 9 ]->* TO <i>.
s = s && | { sy-subrc }{ sy-tabix }{ <i> }|.
ASSIGN r[ 2 ]-d->n TO <i>.
s = s && | { sy-subrc }{ sy-tabix }{ <i> }|.
<i> = 8.
sy-tabix = 2.
ASSIGN dt[ 1 ]-t[ sy-tabix ] TO <i>.
s = s && | { w-n } { sy-subrc }{ sy-tabix }{ <i> }|.
sy-tabix = 2.
ASSIGN dt[ 1 ]-t[ sy-tabix + 1 ] TO <i>.
s = s && | { sy-subrc }{ sy-tabix }{ <i> }|.
sy-tabix = 2.
sy-subrc = 5.
TRY.
    ASSIGN dt[ 1 ]-t[ dt[ 9 ]-t[ 1 ] ] TO <i>.
  CATCH cx_sy_itab_line_not_found.
    s = s && | { sy-subrc }{ sy-tabix }|.
ENDTRY.
TRY.
    ASSIGN dt[ 9 ]-t[ 1 / 0 ] TO <i>.
  CATCH cx_sy_zerodivide.
    s = s && | zero|.
ENDTRY.
ASSIGN r[ 9 ]-d->n TO <i> ELSE UNASSIGN.
s = s && | { sy-subrc }{ sy-tabix }|.
IF <i> IS NOT ASSIGNED. s = s && | unassigned|. ENDIF.
out->write( s ).`, "017 407 023 8 013 032 52 zero 40 unassigned\n");
});

test("ASSIGN and REF: rows and components of every kind of table, which stay in their place while the table grows", () => {
  outputs(`FIELD-SYMBOLS <o> TYPE ty_other.
ASSIGN t[ k = 'b' ] TO <o>.
ASSIGN h[ k = 'c' ]-n TO FIELD-SYMBOL(<n>).
s = |{ sy-subrc }{ sy-tabix }|.
DATA(rl) = REF #( l[ 1 ] ).
DATA(rt) = REF #( t[ 1 ] ).
DATA(rn) = REF #( h[ k = 'a' ]-n ).
DATA(rd) = REF #( dt[ k = 'x' ]-t[ 2 ] ).
DATA(ri) = REF #( dt[ 1 ]-t ).
DO 40 TIMES.
  APPEND sy-index TO l.
  APPEND w TO t.
  w-k = |{ sy-index }|.
  INSERT w INTO TABLE h.
  APPEND d TO dt.
  APPEND sy-index TO ri->*.
ENDDO.
<o>-b = 20.
<n> = 30.
rl->* = 40.
rt->n = 50.
rn->* = 60.
rd->* = 70.
s = s && | { t[ 2 ]-n } { h[ k = 'c' ]-n } { l[ 1 ] } { t[ 1 ]-n } { h[ k = 'a' ]-n } { dt[ 1 ]-t[ 2 ] } { lines( dt[ 1 ]-t ) }|.
TRY.
    rl = REF #( l[ 99 ] ).
  CATCH cx_sy_itab_line_not_found.
    s = s && | { rl->* }|.
ENDTRY.
DELETE l INDEX 1.
IF rl IS NOT BOUND. s = s && | unbound|. ENDIF.
out->write( s ).`, "00 20 30 40 50 60 70 43 40 unbound\n");
});

test("VALUE: the additions cover a missing row, not what fails in the brackets or behind DEFAULT", () => {
  outputs(`DATA st TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA c TYPE c LENGTH 5.
APPEND \`ab\` TO st.
TRY.
    x = 9.
    x = VALUE #( dt[ 9 ]-t[ 1 / 0 ] OPTIONAL ).
  CATCH cx_sy_zerodivide.
    s = s && |1:zero{ x } |.
ENDTRY.
TRY.
    x = VALUE #( dt[ 9 ]-t[ l[ 9 ] ] OPTIONAL ).
  CATCH cx_sy_itab_line_not_found.
    s = s && |2:row{ x } |.
ENDTRY.
x = VALUE #( dt[ 9 ]-t[ 'x' ] OPTIONAL ).
s = s && |3:{ x } |.
TRY.
    x = 9.
    x = VALUE i( l[ 9 ] DEFAULT 'x' ).
  CATCH cx_sy_conversion_no_number.
    s = s && |4:conv{ x } |.
ENDTRY.
TRY.
    x = 9.
    x = VALUE #( l[ 9 ] DEFAULT 'x' ) + 1.
  CATCH cx_sy_conversion_no_number.
    s = s && |5:conv{ x } |.
ENDTRY.
TRY.
    x = 9.
    x = VALUE string( st[ 1 ] ).
  CATCH cx_sy_conversion_no_number.
    s = s && |6:conv{ x } |.
ENDTRY.
TRY.
    c = 'abc'.
    c = VALUE string( l[ 9 ] DEFAULT 1 / 0 ).
  CATCH cx_sy_zerodivide.
    s = s && |7:zero{ c } |.
ENDTRY.
TRY.
    x = 9.
    x = VALUE #( l[ 9 ] DEFAULT 1 / 0 ).
  CATCH cx_sy_zerodivide.
    s = s && |8:zero{ x }|.
ENDTRY.
out->write( s ).`, "1:zero9 2:row9 3:0 4:conv0 5:conv9 6:conv0 7:zeroabc 8:zero9\n");
});

test("VALUE: as an operand of calculations, statements, conditions and table expressions", () => {
  outputs(`DATA c TYPE c LENGTH 5.
x = 2.
x = VALUE #( l[ 9 ] DEFAULT x + 1 ).
s = |{ x }|.
x = 1 + VALUE i( l[ 9 ] DEFAULT 5 ) * 2.
s = s && | { x }|.
e = VALUE #( dt[ 9 ]-t OPTIONAL ).
s = s && | { lines( e ) }|.
e = VALUE #( dt[ 9 ]-t DEFAULT l ).
s = s && | { lines( e ) }|.
LOOP AT VALUE ints( dt[ 1 ]-t OPTIONAL ) INTO x.
  s = s && | { x }|.
ENDLOOP.
c = VALUE #( dt[ 9 ]-k DEFAULT 'zzzz' ).
s = s && | { c } { VALUE string( dt[ 9 ]-k DEFAULT 'q' ) } { VALUE i( l[ 2 ] OPTIONAL ) }|.
IF VALUE i( l[ 9 ] OPTIONAL ) = 0. s = s && | yes|. ENDIF.
l[ 1 ] = VALUE #( l[ 9 ] DEFAULT 7 ).
l[ 1 ] += VALUE i( l[ 2 ] OPTIONAL ).
s = s && | { l[ 1 ] }|.
x = l[ VALUE i( l[ 9 ] DEFAULT 2 ) ].
s = s && | { x }|.
LOOP AT t INTO w WHERE n = VALUE i( l[ 9 ] DEFAULT 2 ).
  s = s && | { w-k }|.
ENDLOOP.
APPEND VALUE #( l[ 9 ] DEFAULT 8 ) TO l.
s = s && | { l[ 4 ] }|.
APPEND VALUE #( t[ k = 'b' ] OPTIONAL ) TO t.
s = s && | { t[ 4 ]-k }|.
DO VALUE i( l[ 9 ] DEFAULT 2 ) TIMES.
  s = s && | { sy-index }|.
ENDDO.
x = 0.
WHILE VALUE i( l[ x + 1 ] DEFAULT -1 ) <> -1.
  x = x + 1.
ENDWHILE.
s = s && | { x }|.
out->write( s ).`, "3 11 0 3 3 1 2 zzzz q 1 yes 8 1 b 8 b 1 2 4\n");
});

test("VALUE: structures of another type, components behind a reference, additions inside each other", () => {
  outputs(`TYPES: BEGIN OF ty_ref, d TYPE REF TO ty_row, END OF ty_ref.
DATA r TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA f TYPE ty_ref.
DATA c TYPE c LENGTH 5.
f-d = REF #( w ).
APPEND f TO r.
o = VALUE #( t[ 2 ] OPTIONAL ).
s = |{ o-a }{ o-b }|.
o = VALUE ty_row( t[ 9 ] DEFAULT t[ 1 ] ).
s = s && | { o-a }{ o-b }|.
w-n = 6.
x = VALUE #( r[ 1 ]-d->n OPTIONAL ).
s = s && | { x }|.
x = VALUE #( r[ 2 ]-d->n DEFAULT VALUE #( l[ 9 ] DEFAULT VALUE #( l[ 1 ] ) ) ).
s = s && | { x }|.
c = 'abcde'.
c+1(2) = VALUE #( t[ 9 ]-k DEFAULT 'xyz' ).
s = s && | { c }|.
c+1(2) = VALUE #( t[ 2 ]-k OPTIONAL ).
s = s && | { c }|.
dt[ 1 ]-t[ 2 ] = VALUE #( dt[ 1 ]-t[ 9 ] DEFAULT dt[ 1 ]-t[ 3 ] + 4 ).
s = s && | { dt[ 1 ]-t[ 2 ] }|.
DATA(v) = VALUE ty_row( h[ k = 'z' ] DEFAULT h[ k = 'c' ] ).
s = s && | { v-k }{ v-n }|.
out->write( s ).`, "b2 a1 6 3 axyde ab de 6 c3\n");
});

test("VALUE in the brackets is evaluated for an empty table too, what it does not need is not", () => {
  outputs(`TRY.
    IF line_exists( e[ table_line = VALUE i( l[ 9 ] ) ] ). ENDIF.
    s = \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = \`row \`.
ENDTRY.
TRY.
    IF line_exists( e[ table_line = VALUE i( l[ 1 ] DEFAULT l[ 9 ] ) ] ). ENDIF.
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`row \`.
ENDTRY.
IF line_exists( l[ table_line = VALUE i( l[ 9 ] DEFAULT 2 ) ] ). s = s && \`found\`. ENDIF.
out->write( s ).`, "row none found\n");
});

test("VALUE: as an actual parameter, with a method call behind DEFAULT, which runs only for a missing row", () => {
  const lib = {
    "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_t TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    TYPES ty_tt TYPE STANDARD TABLE OF ty_t WITH EMPTY KEY.
    CLASS-METHODS sum IMPORTING t TYPE ty_t n TYPE i RETURNING VALUE(r) TYPE i.
    CLASS-METHODS next CHANGING n TYPE i RETURNING VALUE(r) TYPE i.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD sum.
    DATA v TYPE i.
    r = n.
    LOOP AT t INTO v.
      r = r + v.
    ENDLOOP.
  ENDMETHOD.
  METHOD next.
    n = n + 1.
    r = n.
  ENDMETHOD.
ENDCLASS.
`,
    "zcl_lib.clas.xml": abapgit("LCL_OBJECT_CLAS",
      "   <VSEOCLASS><CLSNAME>ZCL_LIB</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>"),
  };
  const data = `DATA l TYPE zcl_lib=>ty_t.
DATA tt TYPE zcl_lib=>ty_tt.
DATA n TYPE i.
DATA x TYPE i.
DATA s TYPE string.
APPEND 2 TO l.
APPEND 7 TO l.
APPEND l TO tt.
`;
  assert.deepEqual(run("clas", classrun(`${data}x = zcl_lib=>sum( t = VALUE #( tt[ 1 ] OPTIONAL ) n = VALUE #( l[ 9 ] DEFAULT 1 ) ).
s = |{ x }|.
x = zcl_lib=>sum( t = VALUE #( tt[ 2 ] OPTIONAL ) n = VALUE #( l[ 2 ] ) ).
s = s && | { x }|.
x = VALUE #( l[ 1 ] DEFAULT zcl_lib=>next( CHANGING n = n ) ).
s = s && | { x }{ n }|.
x = VALUE #( l[ 9 ] DEFAULT zcl_lib=>next( CHANGING n = n ) ).
s = s && | { x }{ n }|.
IF l = VALUE zcl_lib=>ty_t( tt[ 1 ] OPTIONAL ). s = s && | equal|. ENDIF.
out->write( s ).`), undefined, lib), { stdout: "10 7 20 11 equal\n" });
  const refused = run("clas", classrun(`${data}x = 1 + VALUE i( l[ 9 ] DEFAULT zcl_lib=>next( CHANGING n = n ) ).`), undefined, lib);
  assert.match(refused.refused ?? "", /a method call behind DEFAULT is compiled only where VALUE is assigned/, JSON.stringify(refused));
});

test("REF with OPTIONAL and DEFAULT: the row where it exists, and neither system field set", () => {
  outputs(`DATA r TYPE REF TO i.
r = REF #( h[ k = 'b' ]-n OPTIONAL ).
r->* = 20.
s = |{ h[ k = 'b' ]-n }|.
r = REF #( h[ k = 'z' ]-n OPTIONAL ).
IF r IS INITIAL. s = s && | initial|. ENDIF.
r = REF #( l[ 9 ] DEFAULT REF #( x ) ).
r->* = 4.
s = s && | { x }|.
r = REF #( l[ 9 ] DEFAULT REF #( l[ 2 ] ) ).
r->* = 5.
s = s && | { l[ 2 ] }|.
r = REF #( dt[ 9 ]-t[ 1 ] OPTIONAL ).
IF r IS INITIAL. s = s && | chain|. ENDIF.
r = REF #( dt[ 1 ]-t[ 1 ] OPTIONAL ).
DO 30 TIMES.
  APPEND d TO dt.
ENDDO.
r->* = 9.
s = s && | { dt[ 1 ]-t[ 1 ] }|.
sy-tabix = 7.
sy-subrc = 3.
r = REF #( l[ 9 ] OPTIONAL ).
s = s && | { sy-subrc }{ sy-tabix }|.
out->write( s ).`, "20 initial 4 5 chain 9 37\n");
});

test("line_exists( ) and line_index( ) of a chain: false and 0 where any row of it is missing", () => {
  outputs(`TYPES: BEGIN OF ty_top, k TYPE c LENGTH 3, d LIKE dt, h LIKE h, r TYPE REF TO ints, END OF ty_top.
DATA tt TYPE STANDARD TABLE OF ty_top WITH EMPTY KEY.
DATA top TYPE ty_top.
top-k = 'p'. top-d = dt. top-h = h. top-r = REF #( l ).
APPEND top TO tt.
sy-subrc = 3.
sy-tabix = 7.
IF line_exists( tt[ 1 ]-d[ k = 'x' ]-t[ 3 ] ). s = s && \`1\`. ENDIF.
IF line_exists( tt[ 1 ]-d[ k = 'x' ]-t[ 4 ] ). s = s && \`2\`. ENDIF.
IF line_exists( tt[ 1 ]-d[ k = 'y' ]-t[ 1 ] ). s = s && \`3\`. ENDIF.
IF line_exists( tt[ 2 ]-d[ k = 'x' ]-t[ 1 ] ). s = s && \`4\`. ENDIF.
IF NOT line_exists( tt[ 2 ]-h[ k = 'a' ] ) AND line_exists( tt[ k = 'p' ]-h[ k = 'a' ] ). s = s && \`5\`. ENDIF.
x = line_index( tt[ 1 ]-h[ k = 'b' ] ).
s = s && | { x }|.
x = line_index( tt[ 2 ]-h[ k = 'b' ] ).
s = s && | { x }|.
x = line_index( tt[ 1 ]-r->*[ table_line = 2 ] ).
s = s && | { x }|.
x = line_index( tt[ 2 ]-r->*[ table_line = 2 ] ).
s = s && | { x }|.
x = line_index( dt[ 1 ]-t[ table_line = dt[ 1 ]-t[ 2 ] ] ) + line_index( dt[ 1 ]-t[ table_line = '2' ] ) * 10.
s = s && | { x }|.
x = 1.
WHILE line_exists( dt[ 1 ]-t[ x ] ).
  x = x + 1.
ENDWHILE.
s = s && | { x } { l[ line_index( dt[ 1 ]-t[ table_line = 2 ] ) ] } { sy-subrc }{ sy-tabix }|.
out->write( s ).`, "15 -1 0 3 0 32 4 2 37\n");
});

test("line_index( ) as an embedded expression and as the value of a format option", () => {
  outputs(`sy-subrc = 3.
sy-tabix = 7.
s = |{ line_index( t[ k = 'b' ] ) }|.
s = s && |,{ line_index( t[ k = 'z' ] ) }{ line_index( h[ k = 'b' ] ) }|.
s = s && |,{ line_index( dt[ 1 ]-t[ table_line = 2 ] ) }{ line_index( dt[ 9 ]-t[ table_line = 2 ] ) }|.
s = s && |,{ line_index( t[ k = 'c' ] ) WIDTH = 4 ALIGN = RIGHT PAD = '.' }{ line_index( h[ k = 'a' ] ) SIGN = RIGHT }|.
x = 2.
s = s && |,{ x WIDTH = line_index( t[ k = 'c' ] ) }{ line_index( t[ n = x ] ) + 1 }|.
TRY.
    s = s && |{ line_index( t[ n = 1 / 0 ] ) }|.
  CATCH cx_sy_zerodivide.
    s = s && \`,zero\`.
ENDTRY.
TRY.
    s = s && |{ line_index( dt[ 9 ]-t[ table_line = l[ 9 ] ] ) }|.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`,row\`.
ENDTRY.
s = s && |,{ sy-subrc }{ sy-tabix }|.
out->write( s ).
s = |{ line_index( l[ table_line = 2 ] ) EXPONENT = 1 }|.
s = s && |,{ line_index( l[ table_line = 2 ] ) DECIMALS = 2 }|.
s = s && |,{ line_index( l[ table_line = 2 ] ) STYLE = SCIENTIFIC }|.
s = s && |,{ '1.5' WIDTH = line_index( l[ table_line = 2 ] ) + 2 }|.
s = s && |,{ 5 DECIMALS = line_index( l[ table_line = 2 ] ) }|.
out->write( s ).`, "2,0-1,30,...31-,2  3,zero,row,37\n3,3.00,3E+00,1.5  ,5.000\n");
});

test("line_index( ) in a template: a call in its brackets changes only the parts after it", () => {
  const source = classrun(`${TYPES}DATA k TYPE i VALUE 1.
s = |{ k }{ line_index( l[ table_line = zcl_probe=>m( CHANGING c = k ) ] ) }{ k }|.
k = 1.
s = s && |,{ k }{ line_index( l[ table_line = zcl_probe=>m( CHANGING c = k ) ] ) + 1 }{ k }|.
k = 1.
s = s && |,{ k }{ line_index( l[ table_line = zcl_probe=>m( CHANGING c = k ) ] ) WIDTH = k }{ k }|.
k = 1.
s = s && |,{ k }{ line_index( l[ table_line = k ] ) }{ zcl_probe=>m( CHANGING c = k ) }{ line_index( l[ table_line = k ] ) }|.
out->write( s ).`).replace("    INTERFACES if_oo_adt_classrun.", `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS m CHANGING c TYPE i RETURNING VALUE(r) TYPE i.`).replace("  METHOD if_oo_adt_classrun~main.", `  METHOD m.
    c = 9.
    r = 2.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`);
  assert.deepEqual(run("clas", source), { stdout: "139,149,13        9,1220\n" });
});

test("line_exists( ) of a chain evaluates what stands in its brackets also behind a missing row", () => {
  outputs(`TRY.
    IF line_exists( dt[ 9 ]-t[ 1 / 0 ] ). ENDIF.
    s = \`none \`.
  CATCH cx_sy_zerodivide.
    s = \`zero \`.
ENDTRY.
TRY.
    IF line_exists( dt[ 9 ]-t[ l[ 9 ] ] ). ENDIF.
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`index \`.
ENDTRY.
TRY.
    IF line_exists( dt[ 9 ]-t[ table_line = l[ 9 ] ] ). ENDIF.
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`key \`.
ENDTRY.
TRY.
    x = line_index( dt[ l[ 9 ] ]-t[ table_line = 1 ] ).
    s = s && \`none\`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`front \`.
ENDTRY.
IF NOT line_exists( dt[ 9 ]-t[ 'x' ] ). s = s && \`none\`. ENDIF.
out->write( s ).`, "zero index key front none\n");
});

test("in the WHERE of MODIFY and DELETE: the operands taken once, before any row changes", () => {
  outputs(`FIELD-SYMBOLS <f> TYPE i.
DATA r TYPE REF TO i.
APPEND 3 TO l.
e = l.
DELETE e WHERE table_line = e[ 1 ].
s = |{ lines( e ) }{ e[ 1 ] }|.
e = l.
MODIFY e FROM 7 TRANSPORTING table_line WHERE table_line = e[ 1 ].
s = s && | { e[ 1 ] }{ e[ 4 ] }|.
e = l.
MODIFY e FROM l[ 3 ] TRANSPORTING table_line WHERE table_line = l[ 2 ] + 2.
s = s && | { e[ 1 ] }{ e[ 2 ] }{ e[ 4 ] }|.
e = l.
DELETE e FROM 2 TO l[ 1 ] WHERE table_line BETWEEN l[ 2 ] AND dt[ 1 ]-t[ 3 ].
s = s && | { lines( e ) }{ e[ 2 ] }|.
e = l.
DELETE e WHERE NOT table_line = VALUE i( l[ 9 ] DEFAULT 2 ).
s = s && | { lines( e ) }{ e[ 1 ] }|.
e = l.
READ TABLE e INDEX 1 ASSIGNING <f>.
MODIFY e FROM 7 TRANSPORTING table_line WHERE table_line = <f>.
s = s && | { e[ 1 ] }{ e[ 4 ] }|.
e = l.
READ TABLE e INDEX 1 REFERENCE INTO r.
MODIFY e FROM 7 TRANSPORTING table_line WHERE table_line = r->*.
s = s && | { e[ 1 ] }{ e[ 4 ] }|.
DELETE t WHERE k = t[ 2 ]-k AND n = h[ k = 'b' ]-n.
s = s && | { lines( t ) }{ t[ 2 ]-k }|.
MODIFY h FROM w TRANSPORTING n WHERE k = h[ n = 2 ]-k OR n = h[ k = 'a' ]-n.
s = s && | { h[ k = 'a' ]-n }{ h[ k = 'b' ]-n }{ h[ k = 'c' ]-n }|.
DELETE h WHERE k = h[ k = 'b' ]-k.
s = s && | { lines( h ) }|.
DELETE dt WHERE t = dt[ 1 ]-t.
s = s && | { lines( dt ) }|.
out->write( s ).`, "21 77 212 23 12 77 77 2c 333 2 0\n");
});

test("in the WHERE of MODIFY and DELETE: a missing row raises also where no row is compared, behind the other operands", () => {
  const statements: [string, string][] = [
    ["DELETE l WHERE table_line = 99 AND table_line = l[ 9 ].", "row"],
    ["DELETE l WHERE table_line > 0 OR table_line = l[ 9 ].", "row"],
    ["DELETE e WHERE table_line = l[ 9 ].", "row"],
    ["MODIFY e FROM 7 TRANSPORTING table_line WHERE table_line = l[ 9 ].", "row"],
    ["DELETE l FROM 9 WHERE table_line = l[ 9 ].", "row"],
    ["DELETE l FROM 0 WHERE table_line = l[ 9 ].", "row"],
    ["DELETE l FROM 1 / 0 WHERE table_line = l[ 9 ].", "zero"],
    ["DELETE l TO 1 / 0 WHERE table_line = l[ 9 ].", "zero"],
  ];
  outputs(statements.map(([statement]) => `TRY.
    sy-subrc = 7.
    sy-tabix = 2.
    ${statement}
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && |row{ sy-subrc }{ sy-tabix }{ lines( l ) } |.
  CATCH cx_sy_zerodivide.
    s = s && |zero{ sy-subrc }{ sy-tabix }{ lines( l ) } |.
ENDTRY.
`).join("") + "s = s && `end`.\nout->write( s ).", statements.map(([, caught]) => `${caught}723 `).join("") + "end\n");
});

test("in a WHERE: a calculation and a subfield computed once, with the values from before the first row", () => {
  outputs(`FIELD-SYMBOLS <w> TYPE ty_row.
DATA p TYPE p LENGTH 4 DECIMALS 2 VALUE '0.33'.
DATA str TYPE string VALUE \`12\`.
DATA c1 TYPE c LENGTH 1 VALUE '2'.
x = 2.
LOOP AT l INTO w-n WHERE table_line < x + 1.
  x = 9.
  s = s && |{ w-n }|.
ENDLOOP.
x = 2.
e = l.
DELETE e WHERE table_line = p * 3 + '0.01'.
s = s && | { lines( e ) }|.
e = l.
DELETE e WHERE table_line BETWEEN x AND sqrt( 9 ).
s = s && | { lines( e ) }|.
e = l.
DELETE e WHERE table_line = str+1(1).
s = s && | { lines( e ) }{ e[ 2 ] }|.
e = l.
DELETE e WHERE table_line = str+1(1) + 1 OR table_line = str+0(1) * 1.
s = s && | { lines( e ) }{ e[ 1 ] }|.
e = l.
DELETE e WHERE table_line BETWEEN c1 AND str+1(1) + 1.
s = s && | { lines( e ) }{ e[ 1 ] }|.
LOOP AT l INTO x WHERE table_line = str+1(1) OR table_line = l[ 1 ] - l[ 3 ].
  str = \`99\`.
  s = s && | { x }|.
ENDLOOP.
s = s && \` \`.
LOOP AT t INTO w WHERE k = t[ 2 ]-k+0(1) OR k+0(1) = h[ n = 3 ]-k+0(1).
  s = s && w-k.
ENDLOOP.
w-k = 'a'. w-n = 4. APPEND w TO t.
w-k = 'zzz'.
READ TABLE t INDEX 1 ASSIGNING <w>.
MODIFY t FROM w TRANSPORTING k WHERE k = <w>-k+0(1).
s = s && | { t[ 1 ]-k }{ t[ 2 ]-k }{ t[ 4 ]-k }|.
out->write( s ).`, "12 2 1 21 12 11 1 2 bc zzzbzzz\n");
});

test("in a WHERE: what a calculation and a subfield raise, also where no row is compared, and in which order", () => {
  const conditions: [string, string][] = [
    ["table_line = 1 / z", "zero"],
    ["table_line = 99 AND table_line = 1 / z", "zero"],
    ["table_line BETWEEN 1 AND 1 / z", "zero"],
    ["table_line = c1 + 1", "number"],
    ["table_line = 1 + str+0(1)", "number"],
    ["table_line = l[ 1 ] * 2000000000", "overflow"],
    // a data object next to a calculation is converted for a row only
    ["table_line BETWEEN c1 AND 1 + 1", "none"],
    ["table_line BETWEEN 1 + 1 AND c1", "none"],
    // the subfields of data objects first
    ["table_line = str+o5(1)", "range"],
    ["table_line = 1 / z OR table_line = str+o5(1)", "range"],
    ["table_line = l[ 9 ] OR table_line = str+o5(1)", "range"],
    ["table_line = t[ 9 ]-k+0(1) OR table_line = str+o5(1)", "range"],
    ["table_line = t[ 9 ]-n OR table_line = str+o5(1) + 1", "range"],
    // then from left to right, the subfields of table expressions among them
    ["table_line = 1 / z OR table_line = t[ 1 ]-k+o5(1)", "zero"],
    ["table_line = 1 / z OR table_line = t[ 9 ]-k+0(1)", "zero"],
    ["table_line = t[ 1 ]-k+o5(1) OR table_line = 1 / z", "range"],
    // the table expressions of a calculation before it
    ["table_line = l[ 9 ] + 1 / z", "row"],
    ["table_line = 1 / z + l[ 9 ]", "row"],
  ];
  const statements: [string, string][] = [
    ...conditions.map(([condition, caught]): [string, string] => [`DELETE e WHERE ${condition}.`, caught]),
    ...conditions.map(([condition, caught]): [string, string] => [`LOOP AT e INTO x WHERE ${condition}. ENDLOOP.`, caught]),
    ["MODIFY e FROM 7 TRANSPORTING table_line WHERE table_line = 1 / z.", "zero"],
    ["MODIFY e FROM l[ 9 ] TRANSPORTING table_line WHERE table_line = str+o5(1).", "row"],
    ["DELETE e FROM 1 / z WHERE table_line = str+o5(1).", "zero"],
    ["DELETE l WHERE table_line = 1 / z.", "zero"],
  ];
  outputs(`DATA z TYPE i.
DATA o5 TYPE i VALUE 5.
DATA c1 TYPE c LENGTH 1 VALUE 'x'.
DATA str TYPE string VALUE \`ab\`.
` + statements.map(([statement]) => `TRY.
    ${statement}
    s = s && \`none \`.
  CATCH cx_sy_itab_line_not_found.
    s = s && \`row \`.
  CATCH cx_sy_zerodivide.
    s = s && \`zero \`.
  CATCH cx_sy_range_out_of_bounds.
    s = s && \`range \`.
  CATCH cx_sy_conversion_no_number.
    s = s && \`number \`.
  CATCH cx_sy_arithmetic_overflow.
    s = s && \`overflow \`.
ENDTRY.
`).join("") + "s = s && |{ lines( l ) }|.\nout->write( s ).", statements.map(([, caught]) => `${caught} `).join("") + "3\n");
});

test("in a WHERE: structures and their characters as operands", () => {
  outputs(`TYPES: BEGIN OF ty_text, a TYPE c LENGTH 1, b TYPE c LENGTH 2, END OF ty_text.
DATA u TYPE STANDARD TABLE OF ty_text WITH EMPTY KEY.
DATA v TYPE ty_text.
TYPES BEGIN OF ty_group.
INCLUDE TYPE ty_text AS text.
TYPES n TYPE i.
TYPES END OF ty_group.
DATA g TYPE ty_group.
v-a = 'b'. APPEND v TO u.
v-a = 'a'. v-b = 'bc'. APPEND v TO u.
LOOP AT t INTO w WHERE k = u[ 1 ].
  s = s && w-k.
ENDLOOP.
LOOP AT t INTO w WHERE k = v+0(1).
  s = s && w-k.
ENDLOOP.
DELETE t WHERE k = u[ 1 ].
s = s && |{ lines( t ) }|.
DELETE t WHERE k = v+0(1).
s = s && |{ lines( t ) }|.
g-a = 'c'.
LOOP AT t INTO w WHERE k = g-text.
  s = s && w-k.
ENDLOOP.
DELETE t WHERE k = g-text.
s = s && |{ lines( t ) }|.
out->write( s ).`, "ba21c0\n");
});

test("IS BOUND in the WHERE of LOOP and DELETE", () => {
  outputs(`TYPES: BEGIN OF ty_ref, d TYPE REF TO i, END OF ty_ref.
DATA q TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA a TYPE ty_ref.
APPEND a TO q.
GET REFERENCE OF x INTO a-d.
APPEND a TO q.
LOOP AT q INTO a WHERE d IS BOUND.
  s = s && \`bound \`.
ENDLOOP.
DELETE q WHERE d IS NOT BOUND.
s = s && |{ lines( q ) }|.
DELETE q WHERE d = q[ 1 ]-d.
s = s && | { lines( q ) }|.
out->write( s ).`, "bound 1 0\n");
});

test("what is not compiled yet is refused, also next to a read", () => {
  for (const [code, finding] of [
    ["l = VALUE #( ( 1 ) ( 2 ) ).", /only VALUE of a table expression is compiled yet/],
    ["w = VALUE #( k = 'a' ).", /only VALUE of a table expression is compiled yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(TYPES + code));
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});
