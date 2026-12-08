import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// The bit expressions BIT-AND, BIT-OR, BIT-XOR and BIT-NOT (docs/spec/functions.md, "Bit expressions"). The cells of
// bit_expression.tsv run the operators, the lengths and the targets; these tests run the other forms of operand and
// target, the order of the checks and what is not compiled yet.

test("bit expressions: subfields as target and operands, inline declarations, COMPUTE and a chained assignment", () => {
  const result = run("prog", `REPORT zprobe.
DATA a TYPE x LENGTH 4 VALUE '0123ABCD'.
DATA b TYPE x LENGTH 1 VALUE 'FF'.
DATA r TYPE x LENGTH 4 VALUE '11223344'.
DATA s TYPE xstring.
DATA c5 TYPE c LENGTH 5.
DATA str TYPE string.
CONSTANTS k TYPE x LENGTH 2 VALUE '0F0F'.

START-OF-SELECTION.
  r+1(2) = a BIT-XOR b.
  WRITE / |{ r }|.
  DATA(d) = b BIT-OR a.
  WRITE / |{ d } { xstrlen( d ) }|.
  FINAL(f) = BIT-NOT b.
  WRITE / |{ f } { xstrlen( f ) }|.
  s = k BIT-AND a.
  WRITE / |{ s }|.
  r = '11223344'.
  r = r BIT-XOR r+1(1).
  WRITE / |{ r }|.
  c5 = b BIT-AND b.
  WRITE / |[{ c5 }]|.
  COMPUTE s = a BIT-AND b.
  WRITE / |{ s }|.
  s = r = BIT-NOT b.
  WRITE / |{ s } { r }|.
  s = ( a BIT-OR b ) BIT-AND BIT-NOT ( k ).
  WRITE / |{ s }|.
  str = a BIT-OR b.
  WRITE / str.`);
  assert.equal(result.stdout, "11FE2344\nFF23ABCD 4\n00 1\n01030000\n33223344\n[FF]\n01000000\n00000000 00000000\n" +
    "F020ABCD\nFF23ABCD\n", JSON.stringify(result));
});

test("bit expressions: bit-set( ) and boolx( ) as operands", () => {
  const result = run("prog", `REPORT zprobe.
DATA b TYPE x LENGTH 1 VALUE 'FF'.
DATA s TYPE xstring.
DATA n TYPE i VALUE 12.

START-OF-SELECTION.
  s = bit-set( n ) BIT-OR b.
  WRITE / |{ s }|.
  s = boolx( bool = n > 1 bit = 3 ) BIT-XOR BIT-NOT b.
  WRITE / |{ s }|.
  s = bit-set( -4 ) BIT-AND boolx( bool = n < 1 bit = 3 ).
  WRITE / |{ s }|.
  s = BIT-NOT bit-set( -4 ).
  WRITE / |{ s }|.`);
  assert.equal(result.stdout, "FF10\n20\n00\n0F\n", JSON.stringify(result));
});

test("bit expressions: every subfield is checked before an operand is converted, the target unchanged", () => {
  const result = run("prog", `REPORT zprobe.
DATA a TYPE x LENGTH 4 VALUE '0123ABCD'.
DATA b TYPE x LENGTH 1 VALUE 'FF'.
DATA r TYPE x LENGTH 4 VALUE '11223344'.
DATA s TYPE xstring VALUE '99'.
DATA o TYPE i VALUE 9.
DATA t TYPE string VALUE \`x\`.

START-OF-SELECTION.
  TRY.
      r+o(1) = a BIT-XOR b.
    CATCH cx_sy_range_out_of_bounds.
      WRITE / |target { r }|.
  ENDTRY.
  TRY.
      r = a+o(1) BIT-XOR b.
    CATCH cx_sy_range_out_of_bounds.
      WRITE / |operand { r }|.
  ENDTRY.
  TRY.
      s = bit-set( t ) BIT-XOR a+o(1).
    CATCH cx_sy_range_out_of_bounds.
      WRITE / |before bit-set { s }|.
  ENDTRY.
  TRY.
      s = bit-set( t ) BIT-XOR a.
    CATCH cx_sy_conversion_no_number.
      WRITE / |bit-set { s }|.
  ENDTRY.`);
  assert.equal(result.stdout, "target 11223344\noperand 11223344\nbefore bit-set 99\nbit-set 99\n", JSON.stringify(result));
});

test("bit expressions: not compiled yet in a comparison, a template or a constructor expression", () => {
  const result = run("prog", `REPORT zprobe.
DATA a TYPE x LENGTH 2.
DATA s TYPE xstring.

START-OF-SELECTION.
  IF a BIT-AND a = s.
  ENDIF.
  IF BIT-NOT a = s.
  ENDIF.
  WRITE |{ a BIT-OR a }|.
  s = CONV xstring( a BIT-OR a ).`);
  assert.match(result.refused ?? "", /a BIT-AND a/, JSON.stringify(result));
  assert.match(result.refused ?? "", /BIT-NOT a: a bit expression is compiled only as the source of = yet/, JSON.stringify(result));
  assert.match(result.refused ?? "", /a BIT-OR a/, JSON.stringify(result));
});
