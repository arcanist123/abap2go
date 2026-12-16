import { test } from "node:test";
import * as assert from "node:assert/strict";
import { run } from "./harness";

// Control levels (docs/spec/grouping.md) where the cells of control_level.tsv do not go: references among the
// components, work areas in other tables, blocks left by a jump out of a TRY, and the level a SUM is in where the
// statements in front of it do not tell.

const TYPES = `REPORT zprobe.
TYPES: BEGIN OF ty_row, a TYPE c LENGTH 2, b TYPE c LENGTH 2, n TYPE i, END OF ty_row.
TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA t TYPE ty_rows.
DATA w TYPE ty_row.
DATA x TYPE i.
w-a = 'a'. w-b = 'x'. w-n = 1. APPEND w TO t.
w-a = 'a'. w-b = 'y'. w-n = 2. APPEND w TO t.
w-a = 'b'. w-b = 'y'. w-n = 4. APPEND w TO t.
`;

function outputs(body: string, expected: string) {
  assert.deepEqual(run("prog", TYPES + body), { stdout: expected });
}

test("references in the key of a level and behind it", () => {
  outputs(`TYPES: BEGIN OF ty_ref, k TYPE i, r TYPE REF TO i, n TYPE i, END OF ty_ref.
DATA rt TYPE STANDARD TABLE OF ty_ref WITH EMPTY KEY.
DATA rw TYPE ty_ref.
DATA i1 TYPE i VALUE 5.
DATA i2 TYPE i VALUE 5.
GET REFERENCE OF i1 INTO rw-r.
rw-n = 1. APPEND rw TO rt.
rw-n = 2. APPEND rw TO rt.
GET REFERENCE OF i2 INTO rw-r.
rw-n = 4. APPEND rw TO rt.
LOOP AT rt INTO rw.
  AT NEW k.
    IF rw-r IS NOT BOUND. WRITE / 'initial'. ENDIF.
  ENDAT.
  AT END OF r.
    SUM.
    WRITE / |{ rw-n } { rw-r->* }|.
  ENDAT.
ENDLOOP.`, "initial\n3 5\n4 5\n");
});

test("a work area that is a row of a table with a secondary key keeps the key in step", () => {
  outputs(`DATA u TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY WITH NON-UNIQUE SORTED KEY s COMPONENTS n.
DATA v TYPE ty_row.
v-n = 3. APPEND v TO u.
v-n = 5. APPEND v TO u.
FIELD-SYMBOLS <u> TYPE ty_row.
READ TABLE u ASSIGNING <u> INDEX 1.
LOOP AT t INTO <u>.
  AT LAST.
    SUM.
    LOOP AT u INTO v USING KEY s.
      WRITE / |{ v-n }|.
    ENDLOOP.
  ENDAT.
ENDLOOP.
LOOP AT u INTO v USING KEY s.
  WRITE / |{ v-n }|.
ENDLOOP.`, "5\n7\n4\n5\n");
});

test("CONTINUE out of a block keeps its level until an AT runs, for a SUM in a later pass", () => {
  outputs(`LOOP AT t INTO w.
  SUM.
  WRITE / |{ w-a } { w-n }|.
  AT NEW a.
    CONTINUE.
  ENDAT.
ENDLOOP.`, "a 7\na 3\nb 4\n");
});

test("blocks with TRY, RETRY and jumps out of them", () => {
  outputs(`LOOP AT t INTO w.
  AT END OF b.
    TRY.
        SUM.
        WRITE / |{ w-a } { w-n }|.
        AT NEW a.
          w-n = 9.
        ENDAT.
        IF x = 0.
          x = 1 / x.
        ENDIF.
      CATCH cx_sy_zerodivide.
        x = 1.
        RETRY.
    ENDTRY.
    IF w-b = 'y' AND w-a = 'a'.
      TRY.
          CONTINUE.
        CLEANUP.
          x = 2.
      ENDTRY.
    ENDIF.
  ENDAT.
  WRITE / |end { w-a } { w-n }|.
ENDLOOP.
DO 2 TIMES.
  LOOP AT t INTO w.
    AT FIRST.
      EXIT.
    ENDAT.
  ENDLOOP.
  WRITE / |{ w-a } { w-n }|.
ENDDO.`, "a 1\na 7\nend a 1\na 2\nb 4\nend b 4\n** 0\n** 0\n");
});

test("a work area of a compatible type with other component names", () => {
  outputs(`TYPES: BEGIN OF ty_deep, k TYPE string, l TYPE ty_rows, n TYPE i, END OF ty_deep.
TYPES: BEGIN OF ty_other, o TYPE string, p TYPE ty_rows, q TYPE i, END OF ty_other.
DATA dt TYPE STANDARD TABLE OF ty_deep WITH EMPTY KEY.
DATA d TYPE ty_deep.
DATA o TYPE ty_other.
d-k = \`k\`. d-l = t. d-n = 1. APPEND d TO dt.
d-n = 2. APPEND d TO dt.
CLEAR d-l. d-n = 4. APPEND d TO dt.
LOOP AT dt INTO o.
  AT FIRST.
    WRITE / |{ lines( o-p ) } { o-q }|.
  ENDAT.
  AT END OF l.
    SUM.
    WRITE / |{ o-o } { lines( o-p ) } { o-q }|.
  ENDAT.
ENDLOOP.
READ TABLE dt INTO o INDEX 1.
WRITE / |{ lines( o-p ) } { o-q } { lines( dt ) }|.`, "0 0\nk 3 3\nk 0 4\n3 1 3\n");
});

test("SUM outside a LOOP and over a table component ends the program", () => {
  assert.match(run("prog", `${TYPES}SUM.`).failed ?? "", /SUM_NO_INTERNAL_TABLE/);
  assert.match(run("prog", `${TYPES}TYPES: BEGIN OF ty_deep, k TYPE i, l TYPE ty_rows, END OF ty_deep.
DATA dt TYPE STANDARD TABLE OF ty_deep WITH EMPTY KEY.
DATA d TYPE ty_deep.
APPEND d TO dt.
LOOP AT dt INTO d.
  AT NEW k.
    SUM.
  ENDAT.
ENDLOOP.`).failed ?? "", /ITAB_NON_NUMERIC_COMPONENT/);
});

test("not compiled yet: a component named dynamically, with what its block lacks", () => {
  const refused = run("prog", `${TYPES}DATA name TYPE string VALUE \`A\`.
LOOP AT t INTO w.
  AT NEW (name).
    SUM.
    WAIT UP TO x SECONDS.
  ENDAT.
ENDLOOP.`).refused ?? "";
  assert.match(refused, /AT NEW \( ?name ?\).*only AT FIRST, AT LAST, AT NEW comp and AT END OF comp/);
  assert.match(refused, /statement Wait is not compiled yet/);
  assert.equal(refused.split("\n").length, 3, refused);
});

test("not compiled yet: a level named by a field symbol, and the levels of a loop that is not compiled", () => {
  const field = run("prog", `${TYPES}FIELD-SYMBOLS <f> TYPE c.
LOOP AT t INTO w.
  AT NEW <f>.
  ENDAT.
ENDLOOP.`).refused ?? "";
  assert.match(field, /AT NEW <f>.*only AT FIRST, AT LAST, AT NEW comp and AT END OF comp/);
  const loop = run("prog", `${TYPES}DATA name TYPE string.
LOOP AT t INTO w USING KEY (name).
  AT NEW a.
    SUM.
    WAIT UP TO x SECONDS.
  ENDAT.
ENDLOOP.`).refused ?? "";
  assert.match(loop, /USING KEY \(name\)/);
  assert.match(loop, /statement Wait is not compiled yet/);
  assert.equal(loop.split("\n").length, 3, loop);
});
