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
  WRITE / |[{ r }]|.
  r = s && \`x\` && c && n && 'q  ' && |t{ n }|.
  WRITE / |[{ r }]|.
  WRITE / |[{ || }]|.
  r = 'a ' && ' ' && 'c'.
  WRITE / r.
  k = |{ n }|.
  r = k.
  WRITE / r.
  WRITE / |[{ |in{ s }| }out]|.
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

test("WRITE of a template, of &&, of a string function and of a call", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`abcdef\`.
DATA n TYPE i VALUE -42.
DATA d TYPE d VALUE '20241231'.

START-OF-SELECTION.
  WRITE |{ n }|.
  WRITE / |[{ s+1(2) }{ n * 2 }]|.
  WRITE / |{ d DATE = ISO }|.
  WRITE / s && \`-\` && n.
  WRITE / to_upper( s ).
  WRITE / zcl_lib=>text( n ).
  WRITE / ||.
  WRITE / |x|.`, undefined, {
    "zcl_lib.clas.abap": `CLASS zcl_lib DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS text IMPORTING value TYPE i RETURNING VALUE(result) TYPE string.
ENDCLASS.
CLASS zcl_lib IMPLEMENTATION.
  METHOD text.
    result = |<{ value }>|.
  ENDMETHOD.
ENDCLASS.`,
  });
  assert.deepEqual(result, { stdout: "-42\n[bc-84]\n2024-12-31\nabcdef--42\nABCDEF\n<-42>\nx\n" });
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
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT } { d DATE = USER }|.
  SET COUNTRY c4.
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  SET COUNTRY s.
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  SET COUNTRY 'z4'.
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  SET COUNTRY ' Z4'.
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
  SET COUNTRY 'Z5'.
  WRITE / |{ sy-subrc } { n NUMBER = ENVIRONMENT } { d DATE = ENVIRONMENT }|.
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
  WRITE / |{ a WIDTH = w ALIGN = RIGHT PAD = pad }|.
  WRITE / |[{ a WIDTH = 6 ALIGN = CENTER }]{ p SIGN = RIGHT }/{ p DECIMALS = 1 }/{ p ZERO = NO }|.
  WRITE / |{ a WIDTH = '4' ALIGN = (align) }{ a ALIGN = ('1') WIDTH = -1 }|.
  WRITE / |{ d DATE = ISO } { t TIME = ISO } { p NUMBER = USER } { 3 STYLE = SCIENTIFIC } { x CASE = UPPER }|.
  WRITE / |<{ |{ a WIDTH = 3 ALIGN = RIGHT }| WIDTH = 5 ALIGN = LEFT }>|.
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

test("ALPHA: a template of one data object takes the length of a c target, an n target keeps the last digits", () => {
  const result = run("clas", classrun(`DATA m TYPE c LENGTH 10 VALUE '42'.
DATA big TYPE c LENGTH 10 VALUE '0000012345'.
DATA k TYPE c LENGTH 3.
DATA n TYPE n LENGTH 8.
DATA n3 TYPE n LENGTH 3.
DATA s TYPE string.
s = |{ m ALPHA = IN }|.
out->write( s ).
k = |{ m ALPHA = IN }|.
out->write( k ).
k = |{ m ALPHA = IN }-|.
out->write( k ).
n = |{ m ALPHA = OUT }|.
out->write( n ).
k = |{ big ALPHA = IN }|.
out->write( k ).
n3 = |{ big ALPHA = IN }|.
out->write( n3 ).`));
  assert.deepEqual(result, { stdout: "0000000042\n042\n000\n00000042\n123\n345\n" });
});

test("ALPHA: the length of a subfield target, also with a variable offset and length, and of a string parameter", () => {
  const result = run("clas", classrun(`DATA a TYPE c LENGTH 10 VALUE '0000012345'.
DATA b TYPE c LENGTH 10 VALUE '  12'.
DATA r TYPE c LENGTH 10.
DATA n TYPE n LENGTH 10 VALUE '9999999999'.
DATA d TYPE d VALUE '20241231'.
DATA o TYPE i VALUE 2.
DATA l TYPE i VALUE 5.
DATA s TYPE string.
r = '..........'.
r+o(l) = |{ a ALPHA = IN }|.
out->write( r ).
r = '..........'.
r+o = |{ a ALPHA = IN }|.
out->write( r ).
r = '..........'.
r+2(5) = |{ b ALPHA = OUT }|.
out->write( r ).
r = '..........'.
l = 3.
r+o(l) = |{ a ALPHA = IN }|.
out->write( r ).
l = 5.
n+o(l) = |{ b ALPHA = IN }|.
out->write( n ).
d+4(4) = |{ b ALPHA = IN }|.
out->write( d ).
r = '..........'.
r+1(3) = |x{ b ALPHA = IN }|.
out->write( r ).
s = zcl_probe=>echo( |{ b ALPHA = IN }| ).
out->write( s ).`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS echo IMPORTING text TYPE string RETURNING VALUE(r) TYPE string.`)
    .replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD echo.
    r = text.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, {
    stdout: "..12345...\n..00012345\n..12   ...\n..123.....\n9900012999\n20240012\n.x00......\n0000000012\n",
  });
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
  WRITE / |[{ n + 1 }][{ p * 1 }][{ p / 1 }][{ p - p }][{ d * 1 }][{ - n }][{ ( n + 1 ) * 2 }]|.
  WRITE / |[{ abs( - n ) }][{ strlen( s ) }][{ sqrt( 16 ) }][{ ipow( base = 2 exp = 10 ) }][{ n / 2 }][{ n DIV 2 }]|.
  WRITE / |[{ n + 1 WIDTH = n - 2 ALIGN = RIGHT }][{ p * -1 SIGN = RIGHT }][{ n * 0 ZERO = NO }]|.
  WRITE / |[{ n DECIMALS = 7 / 2 }][{ e EXPONENT = 1 + 1 }][{ s WIDTH = strlen( s ) * 2 }]|.
  WRITE / |[{ t+0(2) + 1 }][{ strlen( s+1(2) ) }][{ s WIDTH = t+0(1) + 5 }]|.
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

test("CONV and EXACT as embedded expressions and as values of options", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_p TYPE p LENGTH 8 DECIMALS 2.
DATA p TYPE ty_p VALUE '2.50'.
DATA a TYPE i VALUE 7.
DATA f TYPE f VALUE '1.6'.
DATA s TYPE string VALUE \`x\`.

START-OF-SELECTION.
  WRITE / |[{ CONV i( p ) }][{ EXACT string( a ) }][{ CONV i( a / 2 ) }][{ CONV ty_p( a ) }][{ EXACT ty_p( a / 4 ) }]|.
  WRITE / |[{ CONV d( '20261208' ) DATE = ISO }][{ CONV i( p ) + 1 }]|.
  WRITE / |[{ p DECIMALS = CONV i( f ) }][{ s WIDTH = 3 ALIGN = CONV i( 2 ) }]|.
  WRITE / |[{ s }{ CONV i( p ) WIDTH = CONV i( '4' ) }]|.
  TRY.
      WRITE / |[{ EXACT i( p ) }]|.
    CATCH cx_sy_conversion_rounding.
      WRITE / 'rounding'.
  ENDTRY.`);
  assert.deepEqual(result, {
    stdout: "[3][7 ][4][7.00][1.75]\n" +
      "[2026-12-08][4]\n" +
      "[2.50][  x]\n" +
      "[x3   ]\n" +
      "rounding\n",
  });
});

test("subfields, string functions and calls as embedded expressions, operands of && and values of options", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`abcdef\`.
DATA c TYPE c LENGTH 6 VALUE 'xyz'.
DATA n TYPE i VALUE 21.
DATA r TYPE string.
r = |[{ s+1(2) }][{ c+1 }][{ s+2(3) WIDTH = 5 ALIGN = RIGHT }]|.
out->write( r ).
r = |[{ to_upper( s ) }][{ find( val = s sub = \`d\` ) }][{ to_lower( s+0(2) ) CASE = UPPER }]|.
out->write( r ).
r = |[{ zcl_probe=>echo( s ) }][{ zcl_probe=>twice( n ) }][{ zcl_probe=>twice( n ) WIDTH = 4 ALIGN = RIGHT }]|.
out->write( r ).
r = s+1(1) && c+2 && to_upper( s ) && zcl_probe=>twice( n ) && zcl_probe=>echo( \`!\` ).
out->write( r ).
s = \`ab\`.
c = '62x'.
n = 7.
r = |[{ s WIDTH = zcl_probe=>twice( 2 ) }][{ n WIDTH = c+0(1) ALIGN = (c+1(1)) }][{ s+1 WIDTH = c+0(1) ALIGN = RIGHT }]|.
out->write( r ).
r = |[{ zcl_probe=>twice( n ) WIDTH = zcl_probe=>twice( 2 ) ALIGN = CENTER }]|.
out->write( r ).`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS echo IMPORTING text TYPE string RETURNING VALUE(r) TYPE string.
    CLASS-METHODS twice IMPORTING k TYPE i RETURNING VALUE(r) TYPE i.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD echo.
    r = text.
  ENDMETHOD.
  METHOD twice.
    r = k + k.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, {
    stdout: "[bc][yz][  cde]\n" +
      "[ABCDEF][3][AB]\n" +
      "[abcdef][42][  42]\n" +
      "bzABCDEF42!\n" +
      "[ab  ][     7][     b]\n" +
      "[ 14 ]\n",
  });
});

test("the parts of a template or a chain in the order written: a call changes only the parts after it", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`old\`.
DATA r TYPE string.
DATA k TYPE i VALUE 1.
r = |{ s }{ zcl_probe=>m( CHANGING c = s ) }{ s }|.
out->write( r ).
s = \`old\`.
r = s && zcl_probe=>m( CHANGING c = s ) && s.
out->write( r ).
s = \`old\`.
s = s && zcl_probe=>m( CHANGING c = s ).
out->write( s ).
s = \`abcdef\`.
r = |{ s+1(2) }{ zcl_probe=>m( CHANGING c = s ) }{ s+1(2) }|.
out->write( r ).
r = |{ k }{ zcl_probe=>n( CHANGING c = k ) }{ k }|.
out->write( r ).
k = 1.
r = |{ k WIDTH = 3 }{ zcl_probe=>n( CHANGING c = k ) WIDTH = k }{ k }|.
out->write( r ).
s = \`abc\`.
r = |{ to_upper( s ) }{ zcl_probe=>m( CHANGING c = s ) }{ to_upper( s ) }|.
out->write( r ).`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS m CHANGING c TYPE string RETURNING VALUE(r) TYPE string.
    CLASS-METHODS n CHANGING c TYPE i RETURNING VALUE(r) TYPE i.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD m.
    c = \`new\`.
    r = \`M\`.
  ENDMETHOD.
  METHOD n.
    c = 9.
    r = 5.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, { stdout: "oldMnew\noldMnew\noldM\nbcMew\n159\n1  5        9\nABCMNEW\n" });
});

test("&&= of a subfield, a number, a function and a template, into a string, an i and a c", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`ab\`.
DATA c TYPE c LENGTH 4 VALUE '62x'.
DATA n TYPE i VALUE 7.
DATA r TYPE string.

START-OF-SELECTION.
  r = \`<\`.
  r &&= c+2(1).
  r &&= n.
  r &&= to_upper( s ).
  r &&= |{ s+0(1) }>|.
  WRITE / r.
  n = -7.
  n &&= \`1\`.
  WRITE / |{ n }|.
  c = 'ab'.
  c &&= n.
  r = c.
  WRITE / r.`);
  assert.deepEqual(result, { stdout: "<x7ABa>\n-71\nab-7\n" });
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
