import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// String templates and the chaining operator && (docs/spec/templates.md), as far as the subset uses them
// (docs/bootstrap_subset.md, "Expressions"): literal parts with their escapes, embedded data objects without format
// options, and chains of operands. The cells of template.tsv, template_chain.tsv and template_literals.tsv run them
// for every kind; these tests run them in the positions the compiler's own source uses.

test("templates and chains in moves, comparisons and APPEND", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA s TYPE string VALUE \`ab \`.
DATA n TYPE i VALUE -42.
DATA c TYPE c LENGTH 5 VALUE 'xy'.
DATA r TYPE string.
DATA k TYPE i.
DATA lines TYPE ty_strings.
DATA line TYPE string.

START-OF-SELECTION.
  r = |a\\{{ s }b{ n }\\|-\\\\-{ c }.|.
  r = |[{ r }]|.
  WRITE / r.
  r = s && \`x\` && c && n && 'q  ' && |t{ n }|.
  r = |[{ r }]|.
  WRITE / r.
  r = |[{ || }]|.
  WRITE / r.
  r = 'a ' && ' ' && 'c'.
  WRITE / r.
  k = |{ n }|.
  r = k.
  WRITE / r.
  r = |[{ |in{ s }| }out]|.
  WRITE / r.
  IF |{ s }| = \`ab \` AND s && \`-\` <> \`ab-\`.
    WRITE / \`compared\`.
  ENDIF.
  APPEND |first { n }| TO lines.
  APPEND s && \`second\` TO lines.
  LOOP AT lines INTO line.
    WRITE / line.
  ENDLOOP.`);
  assert.deepEqual(result, {
    stdout: "[a{ab b-42|-\\-xy.]\n[ab xxy-42qt-42]\n[]\nac\n42-\n[inab out]\ncompared\nfirst -42\nab second\n",
  });
});

test("the escapes of literal parts: a line feed, a carriage return and a tab", () => {
  const result = run("clas", classrun(`DATA r TYPE string.
r = |a\\nb\\rc\\td|.
IF strlen( r ) = 7 AND r+1(1) = |\\n| AND r+3(1) = |\\r| AND r+5(1) = |\\t|.
  out->write( 'escapes' ).
ENDIF.`));
  assert.deepEqual(result, { stdout: "escapes\n" });
});

test("format options, calculations and subfields in a template, and operands of && the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string.
DATA n TYPE i.

START-OF-SELECTION.
  s = |{ n WIDTH = 5 }|.
  s = |{ n + 1 }|.
  s = |{ s+1(1) }|.
  s = s+1(1) && s.`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:6:\d+: n WIDTH = 5: an embedded expression with format options is not compiled yet/);
  assert.match(refused, /:7:\d+: embedded expression n \+ 1: only a literal, a variable, a component or a subfield/);
  assert.match(refused, /:8:\d+: s\+1\(1\): only a literal, an elementary variable, a component or a template/);
  assert.match(refused, /:9:\d+: s\+1\(1\): only a literal, an elementary variable, a component or a template/);
});
