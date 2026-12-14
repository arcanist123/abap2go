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

test("what is not compiled yet is refused, also next to a read", () => {
  for (const [code, finding] of [
    ["DATA(r) = REF #( l[ 9 ] OPTIONAL ).", /not compiled yet|is compiled yet/],
    ["x = VALUE #( l[ 9 ] OPTIONAL ).", /not compiled yet|is compiled yet/],
    ["IF line_exists( dt[ 1 ]-t[ 2 ] ). ENDIF.", /only line_exists\( \) of a table expression on a table variable/],
    ["DELETE l WHERE table_line = l[ 1 ].", /a table expression in a condition of WHERE is compiled only in LOOP AT yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(TYPES + code));
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});
