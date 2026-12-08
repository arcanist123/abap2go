import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// The string, byte and bit operators and sy-fdpos (docs/spec/comparison.md). The cells of comparison_predicate.tsv,
// comparison_predicate_random.tsv and comparison_predicate_expr.tsv run them for every kind of operand; these tests run
// them in the positions of a logical expression.

test("string and byte operators set sy-fdpos", () => {
  const result = run("prog", `REPORT zprobe.
DATA c TYPE c LENGTH 4 VALUE 'abcd'.
DATA s TYPE string VALUE \`xbcx\`.
DATA x TYPE xstring VALUE '0A0B0C'.
DATA b TYPE xstring VALUE '0B'.
DATA r TYPE string.

START-OF-SELECTION.
  IF c CO 'dcba'.
    r = sy-fdpos.
    WRITE / |CO { r }|.
  ENDIF.
  IF c CS 'CD'.
    r = sy-fdpos.
    WRITE / |CS { r }|.
  ENDIF.
  IF NOT c CA s+3(1).
    r = sy-fdpos.
    WRITE / |CA { r }|.
  ENDIF.
  IF c NA \`xyz\` AND s CN c.
    r = sy-fdpos.
    WRITE / |NA CN { r }|.
  ENDIF.
  IF x BYTE-CS b.
    r = sy-fdpos.
    WRITE / |BYTE-CS { r }|.
  ENDIF.
  IF c CP '*c*' AND NOT s NP 'x++x'.
    WRITE / \`CP NP\`.
  ENDIF.`);
  assert.deepEqual(result, { stdout: "CO 4\nCS 2\nCA 4\nNA CN 0\nBYTE-CS 1\nCP NP\n" });
});

test("bit operators in a class root", () => {
  const result = run("clas", classrun(`DATA x TYPE x LENGTH 1 VALUE 'F0'.
DATA ones TYPE x LENGTH 1 VALUE '30'.
DATA zeros TYPE x LENGTH 1 VALUE '0F'.
DATA mixed TYPE x LENGTH 1 VALUE '18'.
IF x O ones AND x Z zeros AND x M mixed.
  out->write( 'O Z M' ).
ENDIF.
IF NOT x O mixed.
  out->write( 'not O' ).
ENDIF.`));
  assert.deepEqual(result, { stdout: "O Z M\nnot O\n" });
});

test("boolc( ) and xsdbool( ) wherever a data object is", () => {
  const result = run("prog", `REPORT zprobe.
TYPES abap_bool TYPE c LENGTH 1.
CONSTANTS abap_true TYPE abap_bool VALUE 'X'.
CONSTANTS abap_false TYPE abap_bool VALUE ' '.
DATA c TYPE c LENGTH 4 VALUE 'abcd'.
DATA s TYPE string.
DATA flag TYPE abap_bool.
DATA k TYPE i.

START-OF-SELECTION.
  s = boolc( c CS 'B' AND 1 < 2 ).
  WRITE / |[{ s }]|.
  s = boolc( c CO 'x' ).
  k = strlen( s ).
  s = k.
  WRITE / |boolc of false has length { s }|.
  flag = xsdbool( NOT c CA 'xyz' ).
  WRITE / |[{ flag }]|.
  IF xsdbool( 1 = 2 ) = abap_false AND boolc( 1 = 2 ) <> abap_false AND boolc( 1 = 1 ) = abap_true.
    WRITE / \`compared\`.
  ENDIF.
  WRITE / |[{ xsdbool( c CP 'a*' ) }][{ boolc( c NP 'a*' ) }]|.
  DATA(inline) = xsdbool( c IS INITIAL ).
  WRITE / |[{ inline }]|.`);
  assert.deepEqual(result, {
    // a c field embedded in a template loses its trailing blanks, a string keeps them
    stdout: "[X]\nboolc of false has length 1\n[X]\ncompared\n[X][ ]\n[]\n",
  });
});

test("boolc( ) and xsdbool( ) as arguments of functions and operands of &&", () => {
  const result = run("prog", `REPORT zprobe.
DATA c TYPE c LENGTH 4 VALUE 'abcd'.
DATA s TYPE string.
DATA k TYPE i.

START-OF-SELECTION.
  s = to_upper( boolc( c CS 'B' ) ).
  WRITE / |[{ s }]|.
  s = to_lower( boolc( c CS 'x' ) ).
  WRITE / |[{ s }]|.
  s = condense( xsdbool( c CO 'x' ) ).
  WRITE / |[{ s }]|.
  s = condense( val = boolc( c CO 'x' ) del = \`\` ).
  WRITE / |[{ s }]|.
  k = strlen( boolc( 1 = 2 ) ).
  s = k.
  WRITE / s.
  k = strlen( xsdbool( 1 = 2 ) ).
  s = k.
  WRITE / s.
  s = repeat( val = xsdbool( 1 = 1 ) occ = 3 ).
  WRITE / s.
  s = boolc( 1 = 2 ) && \`a\` && xsdbool( 1 = 2 ) && \`b\` && xsdbool( 1 = 1 ).
  WRITE / |[{ s }]|.`);
  assert.deepEqual(result, {
    // the c of length 1 of xsdbool( ) loses its trailing blank where a string is taken, the string of boolc( ) keeps it
    stdout: "[X]\n[ ]\n[]\n[ ]\n1\n0\nXXX\n[ abX]\n",
  });
});
