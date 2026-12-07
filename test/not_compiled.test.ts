import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// What the lowering cannot compile yet is reported all at once: every statement, every part of a control structure and
// every operand is looked at, also after one that is not compiled (docs/aot_for_abap.md, "Four kinds of refusal").
// Nothing here builds, so these tests need no Go.

const HEADING = "the root uses ABAP that abap2go does not compile yet:";

/** The findings of a refused root as `row: message`, or `message` for one without a position, in their order. */
function findings(kind: "prog" | "clas", source: string): string[] {
  const result = run(kind, source);
  assert.ok(result.refused !== undefined, `built, stdout ${JSON.stringify(result.stdout)}`);
  const [heading, ...lines] = result.refused.split("\n");
  assert.equal(heading, HEADING, result.refused);
  return lines.map(line => line.replace(/^.*?\.abap:(\d+):\d+: /, "$1: "));
}

/** A report whose body starts at row 2. */
const report = (...body: string[]) => findings("prog", ["REPORT zprobe.", ...body].join("\n"));

/** Asserts that the findings are, in this order, at these rows and match these patterns. */
function expect(actual: string[], expected: [number, RegExp][]): void {
  const shown = actual.join("\n");
  assert.deepEqual(actual.map(f => Number(/^(\d+):/.exec(f)?.[1])), expected.map(e => e[0]), shown);
  expected.forEach(([, pattern], k) => assert.match(actual[k], pattern, shown));
}

test("not compiled yet: every statement of every block", () => {
  expect(report(
    "DATA i TYPE i.",
    "FREE i.",
    "i = 1.",
    "ADD 1 THEN 2 UNTIL 3 TO i.",
    "START-OF-SELECTION.",
    "WRITE 'a' COLOR 1.",
    "START-OF-SELECTION.",
    "FREE i.",
  ), [
    [3, /statement Free is not compiled yet/],
    [5, /only ADD source TO target is compiled yet/],
    [7, /only WRITE/],
    [9, /statement Free is not compiled yet/],
  ]);
});

test("not compiled yet: the conditions and blocks of IF", () => {
  expect(report(
    "DATA i TYPE i.",
    "IF i IN i.",
    "  FREE i.",
    "ELSEIF NOT i IN i.",
    "  FREE i.",
    "ELSE.",
    "  FREE i.",
    "ENDIF.",
  ), [
    [3, /not IN or other predicates/],
    [4, /statement Free/],
    [5, /not IN or other predicates/],
    [6, /statement Free/],
    [8, /statement Free/],
  ]);
});

test("not compiled yet: CASE, its operand, the statements before WHEN, the values and the blocks", () => {
  expect(report(
    "DATA i TYPE i.",
    "CASE numofchar( `i` ).",
    "  FREE i.",
    "  WHEN sy-tabix OR sy-dbcnt.",
    "    FREE i.",
    "  WHEN OTHERS.",
    "    FREE i.",
    "ENDCASE.",
  ), [
    [3, /numofchar\( `i` \)/],
    [4, /statement Free/],
    [5, /sy-tabix/],
    [5, /sy-dbcnt/],
    [6, /statement Free/],
    [8, /statement Free/],
  ]);
});

test("not compiled yet: DO and WHILE", () => {
  expect(report(
    "DATA i TYPE i.",
    "DATA j TYPE i.",
    "DATA k TYPE i.",
    "DO numofchar( `i` ) TIMES.",
    "  FREE i.",
    "ENDDO.",
    "WHILE i IN i VARY i FROM j NEXT k.",
    "  FREE i.",
    "ENDWHILE.",
  ), [
    [5, /numofchar\( `i` \)/],
    [6, /statement Free/],
    [8, /VARY is not compiled yet/],
    [8, /not IN or other predicates/],
    [9, /statement Free/],
  ]);
});

test("not compiled yet: TRY, CATCH and CLEANUP", () => {
  expect(report(
    "DATA i TYPE i.",
    "TRY.",
    "    TRY.",
    "        FREE i.",
    "      CATCH BEFORE UNWIND cx_sy_zerodivide INTO DATA(x).",
    "        FREE i.",
    "      CLEANUP INTO DATA(y).",
    "        FREE i.",
    "    ENDTRY.",
    "  CATCH cx_root.",
    "    FREE i.",
    "ENDTRY.",
  ), [
    [5, /statement Free/],
    [6, /BEFORE UNWIND/],
    [6, /CATCH \.\.\. INTO/],
    [7, /statement Free/],
    [8, /CLEANUP INTO/],
    [9, /statement Free/],
    [12, /statement Free/],
  ]);
});

test("not compiled yet: a structure that is not compiled, and what its blocks lack", () => {
  expect(report(
    "DATA i TYPE i.",
    "DATA itab TYPE STANDARD TABLE OF i.",
    "LOOP AT itab INTO i.",
    "  i = i + 1.",
    "  IF i = 1.",
    "    FREE i.",
    "  ENDIF.",
    "ENDLOOP.",
    "FORM f.",
    "  FREE i.",
    "ENDFORM.",
  ), [
    // the declaration of the table, and the table of the loop
    [3, /itab: type .* is not compiled yet/],
    [4, /itab: type .* is not compiled yet/],
    [7, /statement Free/],
    [10, /Form is not compiled yet/],
    [11, /statement Free/],
  ]);
});

test("not compiled yet: both sides of a logical expression and of a comparison", () => {
  expect(report(
    "DATA i TYPE i.",
    "ASSERT i IN i AND ( i CO 'a' OR numofchar( `1` ) = numofchar( `2` ) ).",
    "ASSERT numofchar( `3` ) BETWEEN numofchar( `4` ) AND 5.",
  ), [
    [3, /not IN or other predicates/],
    [3, /the operator CO is not compiled yet/],
    [3, /numofchar\( `1` \)/],
    [3, /numofchar\( `2` \)/],
    // the operand of BETWEEN is compared twice and reported once
    [4, /numofchar\( `3` \)/],
    [4, /numofchar\( `4` \)/],
  ]);
});

test("not compiled yet: the target, the operands, function arguments and subfield bounds", () => {
  expect(report(
    "DATA i TYPE i.",
    "DATA c TYPE c LENGTH 8.",
    "DATA ref TYPE REF TO i.",
    "DATA x TYPE x LENGTH 2.",
    "ref->* = numofchar( `i` ).",
    "i = numofchar( `1` ) + i * numofchar( `2` ) - ipow( base = numofchar( `3` ) exp = numofchar( `4` ) ).",
    "x = x BIT-AND x.",
    "c+sy-subrc = c(sy-fdpos).",
  ), [
    [4, /ref: type .* is not compiled yet/],
    [6, /ref->\*: only a variable, a component or a subfield is compiled as target yet/],
    [6, /numofchar\( `i` \)/],
    [7, /numofchar\( `1` \)/],
    [7, /numofchar\( `2` \)/],
    [7, /numofchar\( `3` \)/],
    [7, /numofchar\( `4` \)/],
    [8, /x BIT-AND x: not compiled in an arithmetic expression yet/],
    [9, /c\+sy-subrc: only an integer or a variable/],
    [9, /c\(sy-fdpos\): only an integer or a variable/],
  ]);
});

test("not compiled yet: a class root and the statements of its method", () => {
  const source = classrun(`DATA i TYPE i.
FREE i.
out->write( data = numofchar( 'a' ) name = numofchar( 'b' ) ).`).replace("INTERFACES if_oo_adt_classrun.",
    "INTERFACES if_oo_adt_classrun.\n    METHODS constructor.").replace("CLASS zcl_probe IMPLEMENTATION.",
    "CLASS zcl_probe IMPLEMENTATION.\n  METHOD constructor.\n  ENDMETHOD.");
  const [root, ...rest] = findings("clas", source);
  assert.equal(root, "root ZCL_PROBE: CONSTRUCTOR is not compiled yet");
  assert.equal(rest.length, 3, rest.join("\n"));
  assert.match(rest[0], /statement Free/);
  assert.match(rest[1], /numofchar\( 'a' \)/);
  assert.match(rest[2], /numofchar\( 'b' \)/);
});
