import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// Loops over groups (docs/spec/grouping.md, "LOOP AT … GROUP BY") where the cells of group_by.tsv do not go: loops left by
// RETURN and by an exception that is caught, loops that run again, groups in methods, and what is not compiled.

const TYPES = `REPORT zprobe.
TYPES: BEGIN OF ty_row, a TYPE c LENGTH 2, b TYPE c LENGTH 2, n TYPE i, END OF ty_row.
TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA t TYPE ty_rows.
DATA w TYPE ty_row.
DATA x TYPE i.
w-a = 'b'. w-b = 'x'. w-n = 1. APPEND w TO t.
w-a = 'a'. w-b = 'y'. w-n = 2. APPEND w TO t.
w-a = 'b'. w-b = 'y'. w-n = 4. APPEND w TO t.
`;

function outputs(body: string, expected: string) {
  assert.deepEqual(run("prog", TYPES + body), { stdout: expected });
}

function refuses(body: string, finding: RegExp) {
  assert.match(String(run("prog", TYPES + body).refused ?? ""), finding);
}

test("an exception of the body that is caught outside ends the loop: the target is initial, the table free", () => {
  outputs(`TRY.
    LOOP AT t INTO w GROUP BY w-a INTO DATA(k).
      LOOP AT GROUP k INTO DATA(m).
        x = 1 / ( m-n - 4 ).
      ENDLOOP.
    ENDLOOP.
  CATCH cx_sy_zerodivide.
    WRITE / |[{ k }] { m-n }|.
ENDTRY.
APPEND w TO t.
CLEAR t.
WRITE / |{ lines( t ) }|.`, "[] 4\n0\n");
});

test("a loop over groups runs again, with the size and the number of its groups anew", () => {
  outputs(`DO 2 TIMES.
  LOOP AT t ASSIGNING FIELD-SYMBOL(<f>) GROUP BY ( a = <f>-a gs = GROUP SIZE gi = GROUP INDEX ) ASCENDING INTO DATA(k).
    WRITE / |{ k-a } { k-gs } { k-gi }|.
  ENDLOOP.
  w-a = 'a'. APPEND w TO t.
ENDDO.`, "a 1 2\nb 2 1\na 2 2\nb 2 1\n");
});

test("EXIT and CONTINUE out of a TRY in the loops over groups and members", () => {
  outputs(`LOOP AT t INTO w GROUP BY w-a ASSIGNING FIELD-SYMBOL(<k>).
  TRY.
      IF <k> = 'b'.
        LOOP AT GROUP <k> INTO DATA(m).
          TRY.
              WRITE / |member { m-n }|.
              EXIT.
            CLEANUP.
              x = 9.
          ENDTRY.
        ENDLOOP.
        CONTINUE.
      ENDIF.
      WRITE / |group { <k> }|.
      EXIT.
    CLEANUP.
      x = 9.
  ENDTRY.
ENDLOOP.
IF <k> IS NOT ASSIGNED. WRITE / |free { x }|. ENDIF.
DELETE t INDEX 1.`, "member 1\ngroup a\nfree 0\n");
});

test("references as keys, equal where they point at the same data object", () => {
  outputs(`TYPES: BEGIN OF ty_ref, r TYPE REF TO i, n TYPE i, END OF ty_ref.
DATA rt TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA rw TYPE ty_ref.
DATA i1 TYPE i VALUE 5.
DATA i2 TYPE i VALUE 5.
GET REFERENCE OF i1 INTO rw-r. rw-n = 1. APPEND rw TO rt.
GET REFERENCE OF i2 INTO rw-r. rw-n = 2. APPEND rw TO rt.
GET REFERENCE OF i1 INTO rw-r. rw-n = 4. APPEND rw TO rt.
LOOP AT rt INTO rw GROUP BY rw-r.
  x = 0.
  LOOP AT GROUP rw INTO DATA(m).
    x = x + m-n.
  ENDLOOP.
  WRITE / |{ x }|.
ENDLOOP.`, "5\n2\n");
});

test("a key into a field of a structure that a field symbol points at", () => {
  outputs(`TYPES: BEGIN OF ty_key, a TYPE string, gs TYPE int8, END OF ty_key.
DATA kt TYPE STANDARD TABLE OF ty_key WITH EMPTY KEY.
DATA kw TYPE ty_key.
APPEND kw TO kt.
FIELD-SYMBOLS <k> TYPE ty_key.
READ TABLE kt ASSIGNING <k> INDEX 1.
LOOP AT t INTO w GROUP BY ( a = w-a gs = GROUP SIZE ) INTO <k>.
  READ TABLE kt INTO kw INDEX 1.
  WRITE / |{ kw-a } { kw-gs }|.
  LOOP AT GROUP <k> INTO DATA(m).
    WRITE / |{ m-n }|.
  ENDLOOP.
ENDLOOP.
READ TABLE kt INTO kw INDEX 1.
WRITE / |[{ kw-a }] { kw-gs }|.`, "b 2\n1\n4\na 1\n2\n[] 0\n");
});

test("RETURN and an exception out of a method end all loops, free the table and keep the key", () => {
  assert.deepEqual(run("clas", `CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_row, a TYPE string, n TYPE i, END OF ty_row.
    TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    CLASS-METHODS first_above
      IMPORTING limit TYPE i
      CHANGING rows TYPE ty_rows
      RETURNING VALUE(key) TYPE string.
    CLASS-METHODS divide
      CHANGING rows TYPE ty_rows
               key TYPE string.
    TYPES ty_ref TYPE REF TO string.
    CLASS-METHODS point
      CHANGING rows TYPE ty_rows
               ref TYPE ty_ref.
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    DATA rows TYPE ty_rows.
    DATA row TYPE ty_row.
    DATA found TYPE string.
    row-a = \`b\`. row-n = 1. APPEND row TO rows.
    row-a = \`a\`. row-n = 2. APPEND row TO rows.
    row-a = \`b\`. row-n = 4. APPEND row TO rows.
    found = first_above( EXPORTING limit = 1 CHANGING rows = rows ).
    out->write( found ).
    APPEND row TO rows.
    found = first_above( EXPORTING limit = 9 CHANGING rows = rows ).
    out->write( |[{ found }] { lines( rows ) }| ).
    CLEAR rows.
    row-a = \`z\`. row-n = 0. APPEND row TO rows.
    TRY.
        divide( CHANGING rows = rows key = found ).
      CATCH cx_sy_zerodivide.
        CLEAR rows.
        out->write( found ).
    ENDTRY.
    GET REFERENCE OF found INTO DATA(ref).
    APPEND row TO rows.
    point( CHANGING rows = rows ref = ref ).
    IF ref IS NOT BOUND AND ref IS NOT INITIAL.
      out->write( \`freed\` ).
    ENDIF.
  ENDMETHOD.
  METHOD first_above.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<row>) GROUP BY <row>-a ASCENDING INTO key.
      LOOP AT GROUP key ASSIGNING FIELD-SYMBOL(<member>) WHERE n > limit.
        RETURN.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.
  METHOD divide.
    DATA x TYPE i.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<row>) GROUP BY <row>-a INTO key.
      x = 1 / x.
    ENDLOOP.
  ENDMETHOD.
  METHOD point.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<row>) GROUP BY <row>-a REFERENCE INTO ref.
      RETURN.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.`), { stdout: "a\n[] 4\nz\nfreed\n" });
});

test("the rows into a work area of another type", () => {
  outputs(`DATA c TYPE c LENGTH 2.
DATA ct TYPE STANDARD TABLE OF i WITH EMPTY KEY.
x = 12. APPEND x TO ct.
x = 34. APPEND x TO ct.
x = 12. APPEND x TO ct.
DATA s TYPE string.
LOOP AT ct INTO s GROUP BY s.
  WRITE / |[{ s }]|.
  LOOP AT GROUP s INTO c.
    WRITE / |{ c }, { sy-tabix }|.
  ENDLOOP.
ENDLOOP.`, "[12 ]\n12, 1\n12, 3\n[34 ]\n34, 2\n");
});

test("a DELETE through a field symbol that takes a row ends the program in a loop over groups", () => {
  assert.match(run("prog", `${TYPES}ASSIGN t TO FIELD-SYMBOL(<t>).
LOOP AT t INTO w GROUP BY w-a.
  DELETE <t> WHERE n = 1.
ENDLOOP.`).failed ?? "", /TABLE_ILLEGAL_STATEMENT/);
});

test("not compiled yet: AS TEXT, an order by references, and statements that point the target of a key elsewhere", () => {
  refuses("LOOP AT t INTO w GROUP BY w-a ASCENDING AS TEXT. ENDLOOP.", /the order AS TEXT is not compiled yet/);
  refuses(`LOOP AT t INTO w GROUP BY w ASSIGNING FIELD-SYMBOL(<k>).
  READ TABLE t ASSIGNING <k> INDEX 1.
ENDLOOP.`, /the field symbol points at the key of a group/);
  refuses(`LOOP AT t REFERENCE INTO DATA(d) GROUP BY d ASCENDING. ENDLOOP.`, /an order by references is not compiled yet/);
  // what the loop lacks is reported once, with what its body lacks
  refuses(`LOOP AT t INTO w GROUP BY w-a ASCENDING AS TEXT INTO DATA(k).
  LOOP AT GROUP k INTO DATA(m).
  ENDLOOP.
ENDLOOP.`, /no loop over groups around it that is compiled has the group k/);
});
