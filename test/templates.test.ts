import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, doma, dtel, run } from "./harness";

// String templates and the chaining operator && (docs/spec/templates.md): literal parts with their escapes, embedded
// data objects with and without format options, and chains of operands. The cells of the template tables of
// runtime/go/abap/testdata run them for every kind and option; these tests run them in the positions a program uses
// them: the compiler's own source, values of options that are data objects, and ALPHA with the length of the target.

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

test("SET COUNTRY: the first three characters as the key, a blank first character for the user, an unknown key", () => {
  const result = run("prog", `REPORT zprobe.
DATA d TYPE d VALUE '20241231'.
DATA n TYPE p LENGTH 8 DECIMALS 2 VALUE '1234567.89'.
DATA c4 TYPE c LENGTH 4 VALUE 'Z4 X'.
DATA s TYPE string VALUE \`Z5 X\`.
DATA r TYPE string.

START-OF-SELECTION.
  SET COUNTRY 'Z4'.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT } { d DATE = USER }|.
  WRITE / r.
  SET COUNTRY c4.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.
  SET COUNTRY s.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.
  SET COUNTRY 'z4'.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.
  SET COUNTRY ' Z4'.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.
  SET COUNTRY 'Z5'.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.
  SET COUNTRY ''.
  r = |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  WRITE / r.`, {
    users: [{ user: "u", decimalNotation: " ", dateFormat: "1", timeFormat: "0" }],
    countries: {
      Z4: { decimalNotation: " ", dateFormat: "4", timeFormat: "0" },
      Z5: { decimalNotation: "X", dateFormat: "5", timeFormat: "0" },
    },
  });
  assert.deepEqual(result, {
    stdout: "0 1.234.567,89 2024.12.31 31.12.2024\n0 1.234.567,89 2024.12.31\n0 1,234,567.89 2024/12/31\n"
      + "4 1,234,567.89 12/31/2024\n0 1.234.567,89 31.12.2024\n0 1,234,567.89 2024/12/31\n0 1.234.567,89 31.12.2024\n",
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

test("format options: keywords, literals, variables, constants and dynamic values, in the order written", () => {
  const result = run("prog", `REPORT zprobe.
CONSTANTS pad TYPE c LENGTH 1 VALUE '_'.
DATA a TYPE i VALUE 5.
DATA w TYPE i VALUE 3.
DATA align TYPE i VALUE 2.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '-1234.5'.
DATA d TYPE d VALUE '20240131'.
DATA t TYPE t VALUE '123456'.
DATA x TYPE c LENGTH 1 VALUE 'x'.
DATA r TYPE string.

START-OF-SELECTION.
  r = |{ a WIDTH = w ALIGN = RIGHT PAD = pad }|.
  WRITE / r.
  r = |[{ a WIDTH = 6 ALIGN = CENTER }]{ p SIGN = RIGHT }/{ p DECIMALS = 1 }/{ p ZERO = NO }|.
  WRITE / r.
  r = |{ a WIDTH = '4' ALIGN = (align) }{ a ALIGN = ('1') WIDTH = -1 }|.
  WRITE / r.
  r = |{ d DATE = ISO } { t TIME = ISO } { p NUMBER = USER } { 3 STYLE = SCIENTIFIC } { x CASE = UPPER }|.
  WRITE / r.
  r = |<{ |{ a WIDTH = 3 ALIGN = RIGHT }| WIDTH = 5 ALIGN = LEFT }>|.
  WRITE / r.
  TRY.
      r = |{ a WIDTH = x }|.
    CATCH cx_sy_conversion_no_number.
      WRITE / \`no number\`.
  ENDTRY.
  TRY.
      r = |{ a ALIGN = (9) }|.
    CATCH cx_sy_strg_format.
      WRITE / \`no format\`.
  ENDTRY.`);
  assert.deepEqual(result, {
    stdout: "__5\n[  5   ]1234.50-/-1234.5/-1234.50\n   55\n2024-01-31 12:34:56 -1.234,50 3E+00 X\n<  5  >\n"
      + "no number\nno format\n",
  });
});

test("ALPHA: a template of one data object takes the length of a c or n target", () => {
  const result = run("clas", classrun(`DATA m TYPE c LENGTH 10 VALUE '42'.
DATA k TYPE c LENGTH 6.
DATA n TYPE n LENGTH 8.
DATA s TYPE string.
s = |{ m ALPHA = IN }|.
out->write( s ).
k = |{ m ALPHA = IN }|.
out->write( k ).
k = |{ m ALPHA = IN }-|.
out->write( k ).
n = |{ m ALPHA = OUT }|.
out->write( n ).`));
  assert.deepEqual(result, { stdout: "0000000042\n000042\n000000\n00000042\n" });
});

test("calculations in an embedded expression and as the value of WIDTH, DECIMALS and EXPONENT", () => {
  const result = run("prog", `REPORT zprobe.
DATA n TYPE i VALUE 7.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '7.00'.
DATA d TYPE decfloat34 VALUE '1.50'.
DATA e TYPE decfloat34 VALUE '1234.5600'.
DATA s TYPE string VALUE \`abcd\`.
DATA t TYPE c LENGTH 4 VALUE '12'.
DATA r TYPE string.

START-OF-SELECTION.
  r = |[{ n + 1 }][{ p * 1 }][{ p / 1 }][{ p - p }][{ d * 1 }][{ - n }][{ ( n + 1 ) * 2 }]|.
  WRITE / r.
  r = |[{ abs( - n ) }][{ strlen( s ) }][{ sqrt( 16 ) }][{ ipow( base = 2 exp = 10 ) }][{ n / 2 }][{ n DIV 2 }]|.
  WRITE / r.
  r = |[{ n + 1 WIDTH = n - 2 ALIGN = RIGHT }][{ p * -1 SIGN = RIGHT }][{ n * 0 ZERO = NO }]|.
  WRITE / r.
  r = |[{ n DECIMALS = 7 / 2 }][{ e EXPONENT = 1 + 1 }][{ s WIDTH = strlen( s ) * 2 }]|.
  WRITE / r.
  r = |[{ t+0(2) + 1 }][{ strlen( s+1(2) ) }][{ s WIDTH = t+0(1) + 5 }]|.
  WRITE / r.
  r = |[{ |{ p * -1 }| WIDTH = 8 ALIGN = RIGHT }][{ |{ p * -1 SIGN = RIGHT }| CASE = UPPER }]|.
  WRITE / r.`);
  assert.deepEqual(result, {
    stdout: "[8][7.000][7][0][1.5][-7][16]\n" +
      "[7][4][4][1024][4][3]\n" +
      "[    8][7.000-][]\n" +
      "[7.0000][12.3456E+02][abcd    ]\n" +
      "[13][2][abcd  ]\n" +
      "[  -7.000][7.000-]\n",
  });
});

test("subfields and ALPHA where the length of the target is not known, not compiled yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string.
DATA c TYPE c LENGTH 5.
DATA n TYPE i.

START-OF-SELECTION.
  s = |{ s+1(1) }|.
  s = s+1(1) && s.
  c+1(3) = |{ c ALPHA = IN }|.
  s = |{ n ALIGN = ( CONV i( 2 ) ) }|.`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:7:\d+: s\+1\(1\): only a literal, an elementary variable, a component or a template/);
  assert.match(refused, /:8:\d+: s\+1\(1\): only a literal, an elementary variable, a component or a template/);
  assert.match(refused, /:9:\d+: .*ALPHA assigned to a subfield is not compiled yet/);
  assert.match(refused, /:10:\d+: value of ALIGN \( CONV i\( 2 \) \): only a keyword, a literal, a variable or a/);
});

test("XSD of a data element whose domain has no XML form of its own", () => {
  const files = {
    ...doma("ZFLAGS", "<DATATYPE>CHAR</DATATYPE><LENG>000001</LENG><DECIMALS>000000</DECIMALS>"),
    ...dtel("ZFLAG", "<DOMNAME>ZFLAGS</DOMNAME><REFKIND>D</REFKIND>"),
  };
  const result = run("prog", `REPORT zprobe.
DATA flag TYPE zflag VALUE 'X'.
DATA s TYPE string.

START-OF-SELECTION.
  s = |{ flag XSD = YES }|.
  WRITE s.`, undefined, files);
  assert.deepEqual(result, { stdout: "X\n" });
});
