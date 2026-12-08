import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// The literal operator & joins character literals of one kind into one literal when the program is compiled
// (keyword documentation, "Literal Operator"): the parts keep their trailing blanks, a doubled quote in a part stands
// for one quote, and the empty text field literal '' adds nothing; parts that join to nothing are the literal '', one
// blank. Between string templates & concatenates them as && does.

test("text field literals joined with &", () => {
  const result = run("prog", `REPORT zprobe.
DATA o TYPE string.
DATA c TYPE c LENGTH 8.

START-OF-SELECTION.
  CONCATENATE '[' 'ab ' & 'c' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' '' & 'a' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' 'a' & '' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' '' & '' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' 'it''s' & 'x' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' 'a ' & ' ' & 'b  ' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  CONCATENATE '[' ' ' & 'a' ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  c = 'ab' &
      'cd'.
  o = c.
  WRITE / o.
  IF c = 'ab' & 'cd'.
    WRITE / \`equal\`.
  ENDIF.`);
  assert.deepEqual(result, {
    stdout: "[ab c]\n[a]\n[a]\n[ ]\n[it'sx]\n[a  b  ]\n[ a]\nabcd\nequal\n",
  });
});

test("string literals joined with &", () => {
  const result = run("prog", `REPORT zprobe.
DATA o TYPE string.

START-OF-SELECTION.
  o = \`ab \` & \`c\`.
  WRITE / |[{ o }]|.
  o = \`\` & \`a\` & \`\`.
  WRITE / |[{ o }]|.
  o = \`it\`\`s\` & \`x \`.
  WRITE / |[{ o }]|.
  o = \`\` & \`\`.
  WRITE / |[{ o }]|.`);
  assert.deepEqual(result, { stdout: "[ab c]\n[a]\n[it`sx ]\n[]\n" });
});

test("constants with literals joined with &", () => {
  const result = run("prog", `REPORT zprobe.
CONSTANTS k1 TYPE c LENGTH 6 VALUE 'ab' & 'cd'.
CONSTANTS k2 TYPE string VALUE \`ab\` & \`cd\`.
DATA o TYPE string.

START-OF-SELECTION.
  CONCATENATE '[' k1 ']' INTO o RESPECTING BLANKS.
  WRITE / o.
  WRITE / k2.`);
  assert.deepEqual(result, { stdout: "[abcd  ]\nabcd\n" });
});

test("DATA( ) of literals joined with &", () => {
  const result = run("prog", `REPORT zprobe.
DATA o TYPE string.
DATA t TYPE c LENGTH 1.
DATA l TYPE i.

START-OF-SELECTION.
  DATA(a) = 'ab ' & 'c'.
  DESCRIBE FIELD a TYPE t LENGTH l IN CHARACTER MODE.
  CONCATENATE '[' a ']' INTO o RESPECTING BLANKS.
  WRITE / |{ t } { l } { o }|.
  DATA(s) = \`ab \` & \`c\`.
  WRITE / |[{ s }]|.`);
  assert.deepEqual(result, { stdout: "C 4 [ab c]\n[ab c]\n" });
});

test("string templates joined with &", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`x\`.
DATA o TYPE string.

START-OF-SELECTION.
  o = |a| & |b |.
  WRITE / |[{ o }]|.
  o = |a{ s }| & |b|.
  WRITE / o.
  o = |a| & |b| && s.
  WRITE / o.
  o = s && |a| & |b|.
  WRITE / o.`);
  assert.deepEqual(result, { stdout: "[ab ]\naxb\nabx\nxab\n" });
});
