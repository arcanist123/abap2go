import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// Table expressions that are read (docs/spec/table_expressions.md) where the cells of itab_expression.tsv do not go:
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

test("what is not compiled yet is refused, also next to a read", () => {
  for (const [code, finding] of [
    ["l[ 1 ] = 5.", /only a variable, a component or a subfield is compiled as target yet/],
    ["ASSIGN l[ 1 ] TO FIELD-SYMBOL(<f>).", /ASSIGN of a table expression is not compiled yet/],
    ["DATA(r) = REF #( l[ 1 ] ).", /a reference to a table expression is not compiled yet/],
    ["GET REFERENCE OF l[ 1 ] INTO DATA(r).", /a reference to a table expression is not compiled yet/],
    ["x = VALUE #( l[ 9 ] OPTIONAL ).", /not compiled yet|is compiled yet/],
    ["IF line_exists( dt[ 1 ]-t[ 2 ] ). ENDIF.", /only line_exists\( \) of a table expression on a table variable/],
    ["DELETE l WHERE table_line = l[ 1 ].", /a table expression in a condition of WHERE is compiled only in LOOP AT yet/],
  ] as [string, RegExp][]) {
    const result = run("clas", classrun(TYPES + code));
    assert.match(result.refused ?? "", finding, `${code}: ${JSON.stringify(result)}`);
  }
});
