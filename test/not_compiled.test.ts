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
    "WAIT UP TO i SECONDS.",
    "i = 1.",
    "ADD 1 THEN 2 UNTIL 3 TO i.",
    "START-OF-SELECTION.",
    "WRITE 'a' COLOR 1.",
    "START-OF-SELECTION.",
    "WAIT UP TO i SECONDS.",
  ), [
    [3, /statement Wait is not compiled yet/],
    [5, /only ADD source TO target is compiled yet/],
    [7, /only WRITE/],
    [9, /statement Wait is not compiled yet/],
  ]);
});

test("not compiled yet: the conditions and blocks of IF", () => {
  expect(report(
    "DATA i TYPE i.",
    "IF i IN i.",
    "  WAIT UP TO i SECONDS.",
    "ELSEIF NOT i IN i.",
    "  WAIT UP TO i SECONDS.",
    "ELSE.",
    "  WAIT UP TO i SECONDS.",
    "ENDIF.",
  ), [
    [3, /a ranges table is a table of rows of four components/],
    [4, /statement Wait/],
    [5, /a ranges table is a table of rows of four components/],
    [6, /statement Wait/],
    [8, /statement Wait/],
  ]);
});

test("not compiled yet: CASE, its operand, the statements before WHEN, the values and the blocks", () => {
  expect(report(
    "DATA i TYPE i.",
    "CASE dbmaxlen( `i` ).",
    "  WAIT UP TO i SECONDS.",
    "  WHEN sy-dbcnt OR sy-dbcnt.",
    "    WAIT UP TO i SECONDS.",
    "  WHEN OTHERS.",
    "    WAIT UP TO i SECONDS.",
    "ENDCASE.",
  ), [
    [3, /dbmaxlen\( `i` \)/],
    [4, /statement Wait/],
    [5, /sy-dbcnt/],
    [6, /statement Wait/],
    [8, /statement Wait/],
  ]);
});

test("not compiled yet: DO and WHILE", () => {
  expect(report(
    "DATA i TYPE i.",
    "DATA j TYPE i.",
    "DATA k TYPE i.",
    "DO dbmaxlen( `i` ) TIMES.",
    "  WAIT UP TO i SECONDS.",
    "ENDDO.",
    "WHILE i IN i VARY i FROM j NEXT k.",
    "  WAIT UP TO i SECONDS.",
    "ENDWHILE.",
  ), [
    [5, /dbmaxlen\( `i` \)/],
    [6, /statement Wait/],
    [8, /VARY is not compiled yet/],
    [8, /a ranges table is a table of rows of four components/],
    [9, /statement Wait/],
  ]);
});

test("not compiled yet: TRY, CATCH and CLEANUP", () => {
  expect(report(
    "DATA i TYPE i.",
    "TRY.",
    "    TRY.",
    "        WAIT UP TO i SECONDS.",
    "      CATCH BEFORE UNWIND cx_sy_zerodivide INTO DATA(x).",
    "        WAIT UP TO i SECONDS.",
    "      CLEANUP INTO DATA(y).",
    "        WAIT UP TO i SECONDS.",
    "    ENDTRY.",
    "  CATCH cx_root.",
    "    WAIT UP TO i SECONDS.",
    "ENDTRY.",
  ), [
    [5, /statement Wait/],
    [6, /BEFORE UNWIND/],
    [6, /CATCH \.\.\. INTO/],
    [7, /statement Wait/],
    [8, /CLEANUP INTO/],
    [9, /statement Wait/],
    [12, /statement Wait/],
  ]);
});

test("not compiled yet: a structure that is not compiled, and what its blocks lack", () => {
  expect(report(
    "DATA i TYPE f.",
    "DATA itab TYPE HASHED TABLE OF f WITH UNIQUE KEY table_line.",
    "LOOP AT itab INTO i.",
    "  i = i + 1.",
    "  IF i = 1.",
    "    WAIT UP TO i SECONDS.",
    "  ENDIF.",
    "ENDLOOP.",
    "FORM f.",
    "  WAIT UP TO i SECONDS.",
    "ENDFORM.",
  ), [
    // the declaration of the table, and the table of the loop
    [3, /itab: type .* is not compiled yet/],
    [4, /itab: type .* is not compiled yet/],
    [7, /statement Wait/],
    [10, /Form is not compiled yet/],
    [11, /statement Wait/],
  ]);
});

// The dump carries every type of milestone 2 (docs/dump_format.md); what the lowering does not compile of them yet is
// refused, never compiled as another type.
test("not compiled yet: a dynamic key name, subfields of groups and generic data references", () => {
  expect(report(
    "TYPES BEGIN OF ty_inc.",
    "  TYPES x TYPE c LENGTH 2.",
    "TYPES END OF ty_inc.",
    "TYPES BEGIN OF ty_s.",
    "  TYPES k TYPE string.",
    "  INCLUDE TYPE ty_inc AS grp.",
    "TYPES END OF ty_s.",
    "DATA secondary TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line WITH NON-UNIQUE SORTED KEY s COMPONENTS table_line.",
    "DATA s TYPE ty_s.",
    "DATA r TYPE REF TO data.",
    "s-grp+1(1) = 'a'.",
    "DATA name TYPE string VALUE `S`.",
    "DELETE secondary INDEX 1 USING KEY (name).",
    "LOOP AT secondary INTO DATA(i) USING KEY (name).",
    "ENDLOOP.",
    "DATA hashed TYPE STANDARD TABLE OF f WITH EMPTY KEY WITH UNIQUE HASHED KEY h COMPONENTS table_line.",
  ), [
    [11, /r: type .*REF TO .*data.* is not compiled yet/],
    [12, /s-grp: a group is compiled as a target only of a move, CLEAR, FREE and MOVE-CORRESPONDING, and without a subfield, yet/],
    [14, /DELETE secondary INDEX 1 USING KEY \(name\)/],
    [15, /LOOP AT secondary INTO DATA\(i\) USING KEY \(name\)/],
    [17, /hashed: type .* is not compiled yet/],
  ]);
});

test("not compiled yet: both sides of a logical expression and of a comparison", () => {
  expect(report(
    "DATA i TYPE i.",
    "ASSERT i IN i AND ( sy-dbcnt = 1 OR dbmaxlen( `1` ) = dbmaxlen( `2` ) ).",
    "ASSERT dbmaxlen( `3` ) BETWEEN dbmaxlen( `4` ) AND 5.",
  ), [
    [3, /a ranges table is a table of rows of four components/],
    [3, /comparison of sy-dbcnt/],
    [3, /dbmaxlen\( `1` \)/],
    [3, /dbmaxlen\( `2` \)/],
    // the operand of BETWEEN is compared twice and reported once
    [4, /dbmaxlen\( `3` \)/],
    [4, /dbmaxlen\( `4` \)/],
  ]);
});

test("not compiled yet: the target, the operands, function arguments and subfield bounds", () => {
  expect(report(
    "DATA i TYPE i.",
    "DATA c TYPE c LENGTH 8.",
    "DATA ref TYPE REF TO data.",
    "DATA x TYPE x LENGTH 2.",
    "ref->* = dbmaxlen( `i` ).",
    "i = dbmaxlen( `1` ) + i * dbmaxlen( `2` ) - ipow( base = dbmaxlen( `3` ) exp = dbmaxlen( `4` ) ).",
    "CHECK x BIT-AND x = x.",
    "c+sy-subrc = c(sy-fdpos).",
  ), [
    [4, /ref: type .*REF TO .*data.* is not compiled yet/],
    [6, /ref->\*: only a variable, a component or a subfield is compiled as target yet/],
    [6, /dbmaxlen\( `i` \)/],
    [7, /dbmaxlen\( `1` \)/],
    [7, /dbmaxlen\( `2` \)/],
    [7, /dbmaxlen\( `3` \)/],
    [7, /dbmaxlen\( `4` \)/],
    [8, /x BIT-AND x: not compiled in an arithmetic expression yet/],
    [9, /c\+sy-subrc: only an integer or a variable/],
    [9, /c\(sy-fdpos\): only an integer or a variable/],
  ]);
});

test("not compiled yet: a class root and the statements of its method", () => {
  const source = classrun(`DATA i TYPE i.
WAIT UP TO i SECONDS.
out->write( data = dbmaxlen( 'a' ) name = dbmaxlen( 'b' ) ).`).replace("INTERFACES if_oo_adt_classrun.",
    "INTERFACES if_oo_adt_classrun.\n    METHODS constructor.").replace("CLASS zcl_probe IMPLEMENTATION.",
    "CLASS zcl_probe IMPLEMENTATION.\n  METHOD constructor.\n  ENDMETHOD.");
  const [root, ...rest] = findings("clas", source);
  assert.equal(root, "root ZCL_PROBE: CONSTRUCTOR is not compiled yet");
  assert.equal(rest.length, 3, rest.join("\n"));
  assert.match(rest[0], /statement Wait/);
  assert.match(rest[1], /dbmaxlen\( 'a' \)/);
  assert.match(rest[2], /dbmaxlen\( 'b' \)/);
});
