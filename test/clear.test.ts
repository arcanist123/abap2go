import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// CLEAR of a subfield and CLEAR ... WITH val (docs/spec/functions.md, "CLEAR … WITH val"). The cells of
// clear_statement.tsv run the values; these tests run the forms of the statement.

test("CLEAR of a subfield", () => {
  const result = run("prog", `REPORT zprobe.
DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA n TYPE n LENGTH 5 VALUE '12345'.
DATA d TYPE d VALUE '20261208'.
DATA t TYPE t VALUE '123456'.
DATA x TYPE x LENGTH 3 VALUE 'ABCDEF'.
DATA i TYPE i VALUE 7.
DATA o TYPE i.
DATA l TYPE i.

START-OF-SELECTION.
  CLEAR c+1(2).
  CLEAR n+1(2).
  CLEAR d+4(2).
  CLEAR t+2(2).
  CLEAR x+1(1).
  CLEAR i+0(4).
  WRITE / |[{ c }] { n } { d } { t } { x } { i }|.
  c = 'abcde'.
  CLEAR c+2.
  WRITE / |[{ c }]|.
  c = 'abcde'.
  CLEAR c(2).
  WRITE / |[{ c }]|.
  c = 'abcde'.
  FREE c+1(3).
  WRITE / |[{ c }]|.
  d = '20261208'.
  l = 8.
  CLEAR d+o(l).
  WRITE / |{ d }|.
  c = 'abcde'.
  o = 4.
  l = 2.
  TRY.
      CLEAR c+o(l).
    CATCH cx_sy_range_out_of_bounds.
      WRITE / |range [{ c }]|.
  ENDTRY.`);
  assert.equal(result.stdout, "[a  de] 10045 20260008 120056 AB00EF 0\n[ab]\n[  cde]\n[a   e]\n00000000\nrange [abcde]\n",
    JSON.stringify(result));
});

test("CLEAR ... WITH val in character mode", () => {
  const result = run("prog", `REPORT zprobe.
DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA n TYPE n LENGTH 5 VALUE '12345'.
DATA d TYPE d VALUE '20261208'.
DATA t TYPE t VALUE '123456'.
DATA s TYPE string VALUE \`ab  \`.
DATA e TYPE string.
DATA c1 TYPE c LENGTH 1 VALUE 'y'.
DATA n1 TYPE n LENGTH 1 VALUE '7'.
DATA s1 TYPE string VALUE \`z\`.
DATA o TYPE i VALUE 1.

START-OF-SELECTION.
  FIND 'z' IN 'abc'.
  CLEAR c WITH 'x'.
  CLEAR n WITH 'a'.
  CLEAR d WITH '9' IN CHARACTER MODE.
  CLEAR t WITH c1.
  CLEAR s WITH 'q'.
  CLEAR e WITH 'q'.
  WRITE / |[{ c }] { n } { d } { t } [{ s }] [{ e }] { sy-subrc }|.
  CLEAR c WITH s1.
  WRITE / |[{ c }]|.
  CLEAR c WITH n1.
  WRITE / |[{ c }]|.
  CLEAR c WITH \`w\`.
  WRITE / |[{ c }]|.
  CLEAR c WITH ' '.
  WRITE / |[{ c }]|.
  s = \`abc\`.
  CLEAR c WITH s+o(1).
  WRITE / |[{ c }]|.
  c = 'abcde'.
  CLEAR c+1(2) WITH 'x'.
  WRITE / |[{ c }]|.
  c = 'abcde'.
  CLEAR c+o WITH 'z'.
  WRITE / |[{ c }]|.
  c = 'abcde'.
  o = 9.
  TRY.
      CLEAR c+o(1) WITH s.
    CATCH cx_sy_range_out_of_bounds.
      WRITE / |range [{ c }]|.
  ENDTRY.`);
  assert.equal(result.stdout,
    "[xxxxx] aaaaa 99999999 yyyyyy [qqqq] [] 4\n[zzzzz]\n[77777]\n[wwwww]\n[]\n[bbbbb]\n[axxde]\n[azzzz]\nrange [abcde]\n",
    JSON.stringify(result));
});

test("CLEAR ... WITH val IN BYTE MODE", () => {
  const result = run("prog", `REPORT zprobe.
DATA x TYPE x LENGTH 3 VALUE 'ABCDEF'.
DATA xs TYPE xstring.
DATA e TYPE xstring.
DATA x1 TYPE x LENGTH 1 VALUE 'FF'.

START-OF-SELECTION.
  xs = '0000'.
  CLEAR x WITH x1 IN BYTE MODE.
  CLEAR xs WITH x1 IN BYTE MODE.
  CLEAR e WITH x1 IN BYTE MODE.
  WRITE / |{ x } { xs } [{ e }]|.
  x = 'ABCDEF'.
  CLEAR x+1(1) WITH x1 IN BYTE MODE.
  WRITE / |{ x }|.`);
  assert.equal(result.stdout, "FFFFFF FFFF []\nABFFEF\n", JSON.stringify(result));
});

// a value that is not one character or byte long ends the program, a string when the statement runs
for (const [name, body, error] of <[string, string, string][]>[
  ["a string of two characters", "DATA s1 TYPE string VALUE `ab`.\nCLEAR c WITH s1.", "CLEAR_VALUE_WRONG_LENGTH"],
  ["an empty string", "DATA s1 TYPE string.\nCLEAR c WITH s1.", "CLEAR_VALUE_WRONG_LENGTH"],
  ["a string literal of two characters", "CLEAR c WITH `ab`.", "CLEAR_VALUE_WRONG_LENGTH"],
  ["an xstring of two bytes", "DATA x TYPE x LENGTH 3.\nDATA xs TYPE xstring VALUE 'FFFF'.\nCLEAR x WITH xs IN BYTE MODE.",
    "CLEAR_VALUE_BYTEMODE_WRONG_LEN"],
]) {
  test(`CLEAR ... WITH val: ${name}`, () => {
    const result = run("prog", `REPORT zprobe.\nDATA c TYPE c LENGTH 5 VALUE 'abcde'.\n${body}\nWRITE / |{ c }|.`);
    assert.equal(result.stdout ?? "", "", JSON.stringify(result));
    assert.match(result.failed ?? "", new RegExp(error), JSON.stringify(result));
  });
}

// a value of a static length other than 1, or of the other kind, is a syntax error in ABAP, and the syntax check rejects it
for (const [name, body, refused] of <[string, string, RegExp][]>[
  ["a text literal of two characters", "CLEAR c WITH 'ab'.", /"'ab'" must have the length 1/],
  ["a byte value in character mode", "DATA x1 TYPE x LENGTH 1.\nCLEAR c WITH x1.", /"x1" must be character-like/],
  ["a numeric data object", "DATA i TYPE i.\nCLEAR i WITH 'a'.", /"i" must be character-like/],
]) {
  test(`CLEAR ... WITH val rejected: ${name}`, () => {
    const result = run("prog", `REPORT zprobe.\nDATA c TYPE c LENGTH 5.\n${body}`);
    assert.equal(result.stdout, undefined, JSON.stringify(result));
    assert.match(result.refused ?? "", refused, JSON.stringify(result));
  });
}
