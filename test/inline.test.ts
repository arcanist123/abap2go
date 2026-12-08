import { test } from "node:test";
import * as assert from "node:assert/strict";
import { dtel, run } from "./harness";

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

// FINAL(x) declares an immutable variable: it is written only where it is declared and otherwise works as DATA(x)
// (keyword documentation, "FINAL, Inline Declaration for Immutable Variables"), so it is compiled as DATA(x) in every
// position DATA(x) is. Inside a loop the declaring position runs more than once and assigns each time.
test("FINAL( ) wherever DATA( ) is compiled", () => {
  const result = run("prog", `REPORT zprobe.
DATA x TYPE i VALUE 7.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.25'.
DATA c TYPE c LENGTH 6 VALUE 'abcdef'.
DATA s TYPE string VALUE \`a,b,a\`.
DATA h TYPE xstring VALUE '0F'.
DATA o TYPE string.

START-OF-SELECTION.
  FINAL(a) = x + 1.
  FINAL(b) = p * 2.
  FINAL(t) = 'xyz'.
  FINAL(u) = c+1(2).
  FINAL(v) = |v{ x }|.
  DO 2 TIMES.
    FINAL(k) = sy-index.
  ENDDO.
  FIND ALL OCCURRENCES OF \`a\` IN s MATCH COUNT FINAL(fc) MATCH OFFSET FINAL(fo).
  SPLIT s AT \`,\` INTO FINAL(s1) FINAL(s2) FINAL(s3).
  CONCATENATE s1 s2 INTO FINAL(cc).
  GET BIT 5 OF h INTO FINAL(bit).
  DATA(r) = s.
  REPLACE ALL OCCURRENCES OF \`a\` IN r WITH \`z\` REPLACEMENT COUNT FINAL(rc) REPLACEMENT OFFSET FINAL(ro).
  o = |{ a } { b } { t } { u } { v } { k } { fc } { fo } { s1 }{ s2 }{ s3 } { cc } { bit } { r } { rc } { ro }|.
  WRITE o.
  FINAL(w) = \`abc\`.
  WRITE / w.`);
  assert.deepEqual(result, { stdout: "8 3 xyz bc v7 2 2 4 aba ab 1 z,b,z 2 4\nabc\n" });
});

// WRITE takes a variable of the built-in type string. DATA(v) = source declares v with the type of the source, so v
// is such a variable where the source is a literal, a template, a chain of &&, a string function, boolc( ), a
// variable of the built-in type string or a subfield of one; SPLIT and CONCATENATE declare a string.
test("WRITE of a string declared inline", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`xyz\`.

START-OF-SELECTION.
  DATA(a) = \`abc\`.
  WRITE a.
  DATA(b) = |a{ 1 + 1 }|.
  WRITE / b.
  DATA(c) = \`d\` && s.
  WRITE c.
  DATA(d) = to_upper( s ).
  WRITE / d.
  DATA(e) = boolc( 1 = 1 ).
  WRITE e.
  DATA(f) = s.
  WRITE / f.
  DATA(g) = s+1.
  WRITE g.
  SPLIT \`k,l\` AT \`,\` INTO DATA(k) DATA(l).
  WRITE: / k, l.
  CONCATENATE s \`!\` INTO DATA(m).
  WRITE / m.
  a = \`changed\`.
  WRITE / a.`);
  assert.deepEqual(result, { stdout: "abc\na2 dxyz\nXYZ X\nxyz yz\nk l\nxyz!\nchanged\n" });
});

test("WRITE of a variable declared inline that is not of the built-in type string", () => {
  const files = dtel("ZSTR", "<DATATYPE>STRING</DATATYPE><LENG>000000</LENG><DECIMALS>000000</DECIMALS>");
  const cases: [string, string][] = [
    ["a text literal", "DATA(v) = 'abc'."],
    ["a number", "DATA(v) = 5."],
    ["a conversion", "DATA(v) = CONV string( 12 )."],
    ["a string of a dictionary type", "DATA d TYPE zstr VALUE `dd`.\n  DATA(v) = d."],
    ["a match offset", "FIND `b` IN `abc` MATCH OFFSET DATA(v)."],
  ];
  for (const [name, declaration] of cases) {
    const result = run("prog", `REPORT zprobe.\nSTART-OF-SELECTION.\n  ${declaration}\n  WRITE v.`, undefined, files);
    assert.match(result.refused ?? "", /WRITE of v: WRITE takes strings only/, name);
  }
});
