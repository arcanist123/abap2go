import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// The string functions of the subset (docs/bootstrap_subset.md, "Expressions"): to_upper( ), to_lower( ),
// find( val sub [off] ) and replace( val sub with [occ] ) of operands of type string. The cells of
// case_functions.tsv, find_functions.tsv and replace_functions.tsv run them for every kind of operand; these tests run
// them in the positions the compiler's own source uses.

test("string functions in moves, comparisons and APPEND", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA s TYPE string VALUE \`Ab\\cd\\e\`.
DATA r TYPE string.
DATA k TYPE i.
DATA off TYPE i VALUE 3.
DATA lines TYPE ty_strings.
DATA line TYPE string.

START-OF-SELECTION.
  r = to_upper( s ).
  WRITE / r.
  r = to_lower( val = s ).
  WRITE / r.
  k = find( val = s sub = \`\\\` ).
  r = k.
  WRITE / r.
  k = find( val = s sub = \`\\\` off = off ).
  r = k.
  WRITE / r.
  k = find( val = s sub = \`x\` ).
  r = k.
  WRITE / r.
  r = replace( val = s sub = \`\\\` with = \`\\\\\` occ = 0 ).
  WRITE / r.
  r = replace( val = s sub = \`\\\` with = \`/\` ).
  WRITE / r.
  r = replace( val = to_upper( s ) sub = |\\\\| with = |-| occ = 0 ).
  WRITE / r.
  r = to_lower( s+1(3) ).
  WRITE / r.
  IF to_upper( s ) = \`AB\\CD\\E\` AND find( val = s sub = \`q\` ) = -1 AND find( val = s sub = \`b\` ) <> -1.
    WRITE / \`compared\`.
  ENDIF.
  APPEND to_upper( \`first\` ) TO lines.
  LOOP AT lines INTO line.
    WRITE / line.
  ENDLOOP.`);
  assert.deepEqual(result, {
    stdout: "AB\\CD\\E\nab\\cd\\e\n2\n5\n1-\nAb\\\\cd\\\\e\nAb/cd\\e\nAB-CD-E\nb\\c\ncompared\nFIRST\n",
  });
});

test("an exception of find( ) and replace( ) is caught by TRY", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`abc\`.
DATA e TYPE string.
DATA k TYPE i.
TRY.
    k = find( val = s sub = e ).
  CATCH cx_sy_strg_par_val.
    out->write( 'empty sub' ).
ENDTRY.
TRY.
    k = find( val = s sub = \`a\` off = 4 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( 'off beyond the text' ).
ENDTRY.
TRY.
    s = replace( val = s sub = e with = \`x\` occ = 0 ).
  CATCH cx_sy_strg_par_val.
    out->write( 'empty sub of replace' ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "empty sub\noff beyond the text\nempty sub of replace\n" });
});

test("string functions the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string.
DATA c TYPE c LENGTH 5.
DATA k TYPE i.
DATA n TYPE n LENGTH 2.

START-OF-SELECTION.
  s = to_upper( c ).
  k = find( val = s sub = s case = abap_false ).
  k = find( val = s sub = s off = n ).
  s = replace( val = s off = 1 with = s ).`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:8:\d+: c: an operand of another type than string is not compiled here yet/);
  assert.match(refused, /:9:\d+: find\( val = s sub = s case = abap_false \): only to_upper\( val \)/);
  assert.match(refused, /:10:\d+: n: an operand of another type than i is not compiled here yet/);
  assert.match(refused, /:11:\d+: replace\( val = s off = 1 with = s \): only to_upper\( val \)/);
});
