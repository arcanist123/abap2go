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
