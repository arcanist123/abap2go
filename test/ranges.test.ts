import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// IN with a ranges table (docs/spec/comparison.md, "IN"). The cells of ranges.tsv, comparison_in.tsv and
// comparison_in_random.tsv run it for every option, type and position; these tests run it in methods, with a method
// call as its operand, which is called once whatever the rows, and where the compiler refuses it.

const RANGES_LIB = { "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_numbers TYPE RANGE OF i.
    TYPES: BEGIN OF ty_row, k TYPE c LENGTH 2, n TYPE i, END OF ty_row.
    TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    CLASS-METHODS next CHANGING calls TYPE i RETURNING VALUE(r) TYPE i.
    CLASS-METHODS rows RETURNING VALUE(r) TYPE ty_rows.
    CLASS-METHODS among IMPORTING n TYPE i numbers TYPE ty_numbers RETURNING VALUE(r) TYPE abap_bool.
    CLASS-METHODS text IMPORTING rows TYPE ty_rows numbers TYPE ty_numbers RETURNING VALUE(r) TYPE string.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD next.
    calls = calls + 1.
    r = calls.
  ENDMETHOD.
  METHOD rows.
    r = VALUE #( ( k = 'a' n = 1 ) ( k = 'b' n = 2 ) ( k = 'c' n = 3 ) ).
  ENDMETHOD.
  METHOD among.
    r = xsdbool( n IN numbers ).
  ENDMETHOD.
  METHOD text.
    LOOP AT rows INTO DATA(o) WHERE n NOT IN numbers.
      r = |{ r }{ o-k }|.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
` };

test("IN in methods, with a method call as its operand", () => {
  assert.deepEqual(run("clas", classrun(`DATA numbers TYPE zcl_lib=>ty_numbers.
DATA calls TYPE i.
numbers = VALUE #( ( sign = 'I' option = 'GE' low = 2 ) ( sign = 'E' option = 'EQ' low = 3 ) ( sign = 'I' option = 'EQ' low = 9 ) ).
IF zcl_lib=>next( CHANGING calls = calls ) IN numbers.
  out->write( \`in\` ).
ELSE.
  out->write( |not in, { calls } call| ).
ENDIF.
out->write( |{ zcl_lib=>among( n = 2 numbers = numbers ) }{ zcl_lib=>among( n = 3 numbers = numbers ) }| ).
DATA(rows) = zcl_lib=>rows( ).
out->write( zcl_lib=>text( rows = rows numbers = numbers ) ).`), undefined, RANGES_LIB),
  { stdout: "not in, 1 call\nX\nac\n" });
});

test("IN the compiler does not compile", () => {
  const result = run("prog", `REPORT zprobe.
DATA a TYPE i.
DATA t TYPE STANDARD TABLE OF i WITH EMPTY KEY.

START-OF-SELECTION.
  IF a IN t.
  ENDIF.`);
  assert.equal(result.stdout, undefined);
  assert.match(result.refused ?? "", /:6:\d+: IN t: a ranges table is a table of rows of four components/);
});
