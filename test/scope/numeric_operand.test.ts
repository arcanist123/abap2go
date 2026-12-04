import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run, syntaxCheck } from "../harness";

// A numeric built-in function as the right operand of a string, byte or bit operator is expected to pass the syntax
// check; abap2go follows the keyword documentation, which rules it out, and refuses it as out of scope (docs/spec/comparison.md, "A numeric function as the right operand"). The forms that are
// syntax errors stay abaplint's.

const decl = [
  "DATA c TYPE c LENGTH 4.",
  "DATA s TYPE string.",
  "DATA x TYPE x LENGTH 4.",
  "DATA i TYPE i.",
  "DATA f TYPE f.",
  "START-OF-SELECTION.",
].join("\n") + "\n";

const report = (condition: string) => `REPORT zp.\n${decl}IF ${condition}.\nENDIF.\n`;

const refused: string[] = [
  "c CS strlen( s )",
  "c CO abs( i )",
  "c NP sqrt( f )",
  "c CA sin( f )",
  "c NS charlen( s )",
  "x BYTE-CS xstrlen( x )",
  "x BYTE-NA strlen( s )",
  "x O strlen( s )",
  "x Z abs( i )",
  "x M xstrlen( x )",
  "NOT c CS strlen( s )",
  "i = 1 AND c CS strlen( s )",
];
for (const condition of refused) {
  test(`numeric function operand refused: ${condition}`, () => {
    const findings = syntaxCheck("prog", report(condition));
    assert.equal(findings.length, 1, findings.join("\n"));
    assert.match(findings[0], /\[numeric_function_operand\]$/);
  });
}

// syntax errors, which the scope pass leaves to abaplint
const syntaxErrors: string[] = [
  "c CS abs( strlen( s ) )",
  "c CS - strlen( s )",
  "c CS ipow( base = i exp = 2 )",
  "c CS nmax( val1 = i val2 = 2 )",
  "strlen( s ) CS c",
];
for (const condition of syntaxErrors) {
  test(`numeric function operand left to the syntax check: ${condition}`, () => {
    const findings = syntaxCheck("prog", report(condition));
    assert.ok(findings.length > 0);
    assert.ok(findings.every(f => !f.includes("[numeric_function_operand]")), findings.join("\n"));
  });
}

const accepted: string[] = [
  "c CS s",
  "c CS to_upper( s )",
  "c = strlen( s )",
  "strlen( s ) > i",
];
for (const condition of accepted) {
  test(`not a numeric function operand: ${condition}`, () => {
    assert.deepEqual(syntaxCheck("prog", report(condition)), []);
  });
}

test("numeric function operand: reported as not supported, not as a syntax error", () => {
  const { refused } = run("prog", report("c CS strlen( s )"));
  assert.ok(refused !== undefined);
  assert.match(refused, /^the packages use ABAP that abap2go does not support:\n.*\[numeric_function_operand\]$/);
});
