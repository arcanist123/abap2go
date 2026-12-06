import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// Inline declarations DATA(x) = source: x is declared for the whole procedure with the type the frontend gives it
// (docs/spec/calculation.md, "Inline declarations"; docs/spec/substring.md, "Inline declarations"), then the source is
// moved into it. The cells of calculation.tsv, calculation_contexts.tsv, special_calculation.tsv and substring.tsv run
// them for every kind of operand; these tests run the kinds of source.

test("DATA( ) of a calculation, a literal, a template, a subfield, a structure and in a loop", () => {
  const result = run("prog", `REPORT zprobe.
TYPES: BEGIN OF ty_s,
         a TYPE i,
       END OF ty_s.
DATA x TYPE i VALUE 7.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.25'.
DATA c TYPE c LENGTH 6 VALUE 'abcdef'.
DATA st TYPE ty_s.
DATA o TYPE string.

START-OF-SELECTION.
  DATA(a) = x + 1.
  DATA(b) = p * 2.
  DATA(t) = 'xyz'.
  DATA(s) = |v{ x }|.
  DATA(u) = c+1(2).
  DATA(n) = 1.
  st-a = 5.
  DATA(r) = st.
  DO 2 TIMES.
    DATA(k) = sy-index.
  ENDDO.
  o = |{ a } { b } { t } { s } { u } { n } { r-a } { k }|.
  WRITE o.`);
  assert.deepEqual(result, { stdout: "8 3 xyz v7 bc 1 5 2\n" });
});

test("inline declarations the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA x TYPE i.

START-OF-SELECTION.
  FINAL(f) = x.`);
  assert.match(result.refused ?? "", /FINAL\(f\): only DATA\( \) is compiled as an inline declaration yet/);
});
