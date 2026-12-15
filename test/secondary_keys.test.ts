import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// Tables with secondary keys (docs/spec/secondary_keys.md) where the cells of secondary_key.tsv do not go: as
// parameters, in structures and in other tables, and their rows written through parameters.

const TYPES = `TYPES: BEGIN OF ty_row, k TYPE c LENGTH 3, n TYPE i, v TYPE string, END OF ty_row.
TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY
  WITH NON-UNIQUE SORTED KEY s COMPONENTS k n WITH UNIQUE HASHED KEY h COMPONENTS v.
TYPES: BEGIN OF ty_deep, id TYPE i, t TYPE ty_rows, END OF ty_deep.
TYPES ty_deeps TYPE SORTED TABLE OF ty_deep WITH UNIQUE KEY id WITH NON-UNIQUE SORTED KEY d COMPONENTS id.
`;

const FILL = `DATA t TYPE ty_rows.
DATA w TYPE ty_row.
DATA s TYPE string.
w-k = 'b'. w-n = 1. w-v = \`one\`. APPEND w TO t.
w-k = 'a'. w-n = 2. w-v = \`two\`. APPEND w TO t.
w-k = 'c'. w-n = 3. w-v = \`three\`. APPEND w TO t.
w-k = 'a'. w-n = 1. w-v = \`four\`. APPEND w TO t.
`;

/** A class whose main runs body, with methods on the types above. */
const program = (body: string) => `CLASS zcl_probe DEFINITION PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
  PRIVATE SECTION.
    ${TYPES.trimEnd().split("\n").join("\n    ")}
    CLASS-METHODS order IMPORTING t TYPE ty_rows RETURNING VALUE(r) TYPE string.
    CLASS-METHODS without_a IMPORTING t TYPE ty_rows RETURNING VALUE(r) TYPE string.
    CLASS-METHODS add CHANGING t TYPE ty_rows.
    CLASS-METHODS set_key CHANGING k TYPE ty_row-k.
    CLASS-METHODS set_row CHANGING row TYPE ty_row.
    CLASS-METHODS set_text CHANGING v TYPE string.
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD order.
    DATA w TYPE ty_row.
    LOOP AT t INTO w USING KEY s.
      r = r && |{ w-k }{ w-n } |.
    ENDLOOP.
  ENDMETHOD.
  METHOD without_a.
    DATA u TYPE ty_rows.
    u = t.
    DELETE u USING KEY s WHERE k = 'a'.
    r = order( u ).
  ENDMETHOD.
  METHOD add.
    DATA w TYPE ty_row.
    w-k = 'aa'. w-n = 5. w-v = \`new\`.
    INSERT w INTO TABLE t.
    DELETE TABLE t WITH TABLE KEY h COMPONENTS v = \`three\`.
  ENDMETHOD.
  METHOD set_key.
    k = 'z'.
  ENDMETHOD.
  METHOD set_row.
    row-k = '0'.
    row-v = row-v && \`!\`.
  ENDMETHOD.
  METHOD set_text.
    v = \`changed\`.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.
${FILL}${body}
  ENDMETHOD.
ENDCLASS.
`;

function outputs(body: string, expected: string) {
  assert.deepEqual(run("clas", program(body)), { stdout: expected });
}

test("as parameters, in structures and in tables", () => {
  outputs(`out->write( order( t ) ).
out->write( without_a( t ) ).
add( CHANGING t = t ).
out->write( order( t ) ).
DATA d TYPE ty_deep.
DATA dt TYPE ty_deeps.
d-id = 2. d-t = t. INSERT d INTO TABLE dt.
CLEAR t.
DELETE d-t USING KEY s WHERE k = 'a'.
d-id = 1. INSERT d INTO TABLE dt.
LOOP AT dt INTO d USING KEY d.
  out->write( |{ d-id }: { order( d-t ) }{ d-t[ KEY h v = \`new\` ]-n }| ).
ENDLOOP.
IF t IS INITIAL. out->write( \`empty\` ). ENDIF.`,
    "a1 a2 b1 c3 \nb1 c3 \na1 a2 aa5 b1 \n1: aa5 b1 5\n2: a1 a2 aa5 b1 5\nempty\n");
});

test("rows written through changing parameters, field symbols of components, and references", () => {
  outputs(`FIELD-SYMBOLS <w> TYPE ty_row.
READ TABLE t ASSIGNING <w> WITH TABLE KEY h COMPONENTS v = \`two\`.
ASSIGN <w>-k TO FIELD-SYMBOL(<k>).
set_key( CHANGING k = <k> ).
out->write( order( t ) ).
set_row( CHANGING row = <w> ).
out->write( |{ order( t ) }{ t[ KEY h v = \`two!\` ]-n }| ).
ASSIGN <w>-v TO FIELD-SYMBOL(<v>).
set_text( CHANGING v = <v> ).
READ TABLE t INTO w WITH TABLE KEY h COMPONENTS v = \`changed\`.
out->write( |{ w-k }{ sy-subrc }| ).
READ TABLE t REFERENCE INTO DATA(r) INDEX 1.
r->k = 'y'. r->n = r->n + 7.
t[ 3 ]-k = 'x'.
out->write( order( t ) ).
MODIFY t FROM w TRANSPORTING n WHERE k = 'x'.
out->write( order( t ) ).`,
    "a1 b1 c3 z2 \n02 a1 b1 c3 2\n00\n02 a1 x3 y8 \n02 a1 x2 y8 \n");
});

test("every way to change the rows keeps each key in step", () => {
  outputs(`SORT t BY n DESCENDING k.
out->write( order( t ) ).
DATA u TYPE ty_rows.
u = t.
LOOP AT u ASSIGNING FIELD-SYMBOL(<u>).
  <u>-v = <u>-v && \`2\`.
  <u>-k = 'm'.
ENDLOOP.
APPEND LINES OF u FROM 2 TO 3 USING KEY s TO t.
out->write( |{ order( t ) }/ { order( u ) }| ).
TRY.
    LOOP AT u INTO w.
      INSERT w INTO TABLE t.
    ENDLOOP.
  CATCH cx_sy_itab_duplicate_key.
    out->write( |{ lines( t ) } { order( t ) }| ).
ENDTRY.
DELETE ADJACENT DUPLICATES FROM t USING KEY s COMPARING k.
out->write( order( t ) ).
FREE t.
APPEND LINES OF u TO t.
out->write( order( t ) ).`,
    "a1 a2 b1 c3 \na1 a2 b1 c3 m1 m2 / m1 m1 m2 m3 \n7 a1 a2 b1 c3 m1 m2 m3 \na1 b1 c3 m1 \nm1 m1 m2 m3 \n");
});
