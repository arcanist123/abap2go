import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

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
      s = |rounding, kept { r }|.
      WRITE / s.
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
