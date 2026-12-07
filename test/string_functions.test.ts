import { test } from "node:test";
import * as assert from "node:assert/strict";
import { classrun, run } from "./harness";

// The string functions to_upper( ), to_lower( ), to_mixed( ), from_mixed( ), find( ) and replace( ), TRANSLATE ... TO
// UPPER CASE and TO LOWER CASE, the length functions, cmax( ), cmin( ) and distance( ), the parts and rearrangements,
// moving and exchanging characters, and the call of a built-in function in general (docs/spec/functions.md, "Calling a
// built-in function", "Case mapping", "Lengths and character order", "Parts and rearrangements", "Moving and
// exchanging characters" and "Joining and splitting"), with CONCATENATE, SPLIT and segment( ). The cells of case_functions.tsv, case_translate.tsv, find_functions.tsv,
// replace_functions.tsv, length_functions.tsv, extremum_functions.tsv, distance.tsv, parts_functions.tsv,
// substring_search.tsv and the tables of moving and exchanging characters and of joining and splitting run them for data objects and subfields; these tests
// run them with the other kinds of operand, in the positions the compiler's own source uses, and with calls that
// change the operands after them.

test("string functions in moves, comparisons and APPEND", () => {
  const result = run("prog", `REPORT zprobe.
TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA s TYPE string VALUE \`Ab\\cd\\e\`.
DATA r TYPE string.
DATA k TYPE i.
DATA off TYPE i VALUE 3.
DATA lines TYPE ty_strings.
DATA line TYPE string.

START-OF-SELECTION.
  WRITE / to_upper( s ).
  WRITE / to_lower( val = s ).
  k = find( val = s sub = \`\\\` ).
  r = k.
  WRITE / r.
  k = find( val = s sub = \`\\\` off = off ).
  r = k.
  WRITE / r.
  k = find( val = s sub = \`x\` ).
  r = k.
  WRITE / r.
  WRITE / replace( val = s sub = \`\\\` with = \`\\\\\` occ = 0 ).
  WRITE / replace( val = s sub = \`\\\` with = \`/\` ).
  WRITE / replace( val = to_upper( s ) sub = |\\\\| with = |-| occ = 0 ).
  WRITE / to_lower( s+1(3) ).
  IF to_upper( s ) = \`AB\\CD\\E\` AND find( val = s sub = \`q\` ) = -1 AND find( val = s sub = \`b\` ) <> -1.
    WRITE / \`compared\`.
  ENDIF.
  APPEND to_upper( \`first\` ) TO lines.
  LOOP AT lines INTO line.
    WRITE / line.
  ENDLOOP.`);
  assert.deepEqual(result, {
    stdout: "AB\\CD\\E\nab\\cd\\e\n2\n5\n1-\nAb\\\\cd\\\\e\nAb/cd\\e\nAB-CD-E\nb\\c\ncompared\nFIRST\n",
  });
});

test("an exception of find( ) and replace( ) is caught by TRY", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`abc\`.
DATA e TYPE string.
DATA k TYPE i.
TRY.
    k = find( val = s sub = e ).
  CATCH cx_sy_strg_par_val.
    out->write( 'empty sub' ).
ENDTRY.
TRY.
    k = find( val = s sub = \`a\` off = 4 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( 'off beyond the text' ).
ENDTRY.
TRY.
    s = replace( val = s sub = e with = \`x\` occ = 0 ).
  CATCH cx_sy_strg_par_val.
    out->write( 'empty sub of replace' ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "empty sub\noff beyond the text\nempty sub of replace\n" });
});

test("operands of every character-like type, numbers of other types and case", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`aXbxc\`.
DATA c TYPE c LENGTH 8 VALUE 'abcabc'.
DATA n TYPE n LENGTH 4 VALUE '0120'.
DATA o TYPE c LENGTH 2 VALUE '2'.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '1.4'.
DATA k TYPE i.
DATA r TYPE string.

START-OF-SELECTION.
  r = to_upper( c ) && \`|\`.
  WRITE / r.
  WRITE / to_lower( val = n ).
  k = find( val = c sub = 'c' off = o ).
  r = k.
  WRITE / r.
  k = find( val = c sub = \` \` occ = -1 ).
  r = k.
  WRITE / r.
  k = find( val = s sub = 'x' case = abap_false ).
  r = k.
  WRITE / r.
  k = find( val = s sub = 'X' len = p + 2 occ = p ).
  r = k.
  WRITE / r.
  WRITE / replace( val = s sub = 'X' with = n case = abap_false occ = 0 ).
  WRITE / replace( val = c off = o len = 1 with = \`-\` ).
  WRITE / replace( val = c len = strlen( n ) with = c+5(1) ).`);
  assert.deepEqual(result, { stdout: "ABCABC|\n0120\n2\n7\n1\n1\na0120b0120c\nab-abc\ncbc\n" });
});

test("the order of evaluation: calls first, in the order written, then the data objects, subfields and calculations", () => {
  const result = run("clas", classrun(`DATA s TYPE string.
DATA c TYPE c LENGTH 5 VALUE 'abc'.
DATA o TYPE i.
DATA z TYPE i.
DATA k TYPE i.
DATA r TYPE string.
DATA log TYPE string.
k = find( sub = zcl_probe=>t( EXPORTING tag = \`S\` v = \`b\` CHANGING log = log )
          val = zcl_probe=>t( EXPORTING tag = \`V\` v = \`abc\` CHANGING log = log )
          off = zcl_probe=>n( EXPORTING tag = \`O\` v = 0 CHANGING log = log ) ).
out->write( |{ log } { k }| ).
s = \`old\`.
k = find( val = s sub = zcl_probe=>m( EXPORTING v = \`xnew\` CHANGING c = s ) ).
out->write( |{ k }| ).
s = \`old\`.
r = replace( val = s sub = \`o\` with = zcl_probe=>m( EXPORTING v = \`ooo\` CHANGING c = s ) occ = 0 ).
out->write( r ).
s = \`old\`.
k = find( val = s sub = \`n\` off = strlen( zcl_probe=>m( EXPORTING v = \`xnew\` CHANGING c = s ) ) - 1 ).
out->write( |{ k }| ).
o = 9.
k = find( val = c+o(1) sub = \`b\` off = zcl_probe=>i( EXPORTING v = 1 CHANGING c = o ) ).
out->write( |{ k }| ).
TRY.
    k = find( val = |{ 1 / z }| sub = c+o ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
o = 9.
TRY.
    k = find( off = 1 / z val = \`abc\` sub = c+o ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS t IMPORTING tag TYPE string v TYPE string CHANGING log TYPE string RETURNING VALUE(r) TYPE string.
    CLASS-METHODS n IMPORTING tag TYPE string v TYPE i CHANGING log TYPE string RETURNING VALUE(r) TYPE i.
    CLASS-METHODS m IMPORTING v TYPE string CHANGING c TYPE string RETURNING VALUE(r) TYPE string.
    CLASS-METHODS i IMPORTING v TYPE i CHANGING c TYPE i RETURNING VALUE(r) TYPE i.`).replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD t.
    log = log && tag.
    r = v.
  ENDMETHOD.
  METHOD n.
    log = log && tag.
    r = v.
  ENDMETHOD.
  METHOD m.
    c = v.
    r = \`n\`.
  ENDMETHOD.
  METHOD i.
    c = v.
    r = 0.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`));
  assert.deepEqual(result, { stdout: "SVO 1\n1\nnnn\n1\n0\nzero divide\nrange\n" });
});

test("which of two arguments raises: calls and templates, then subfields, calculations, conversions, checks", () => {
  const calls = [
    "k = find( val = to_upper( c+o ) sub = |{ 1 / z }| ).",
    "k = find( val = `abc` sub = `b` occ = 1 / z off = bad ).",
    "k = find( val = `abc` sub = `b` occ = bad off = 1 / z ).",
    "k = find( val = `abc` sub = `b` off = bad occ = big ).",
    "k = find( val = `abc` sub = `b` len = bad off = big ).",
    "s = replace( val = `abc` len = bad off = big with = `x` ).",
    "k = find( val = `abc` sub = `` occ = 1 / z ).",
    "k = find( val = `abc` sub = `b` off = 3000000000 * 2 occ = bad ).",
  ];
  const classes = ["zerodivide", "range_out_of_bounds", "conversion_no_number", "conversion_overflow",
    "arithmetic_overflow", "strg_par_val"];
  const result = run("clas", classrun(`DATA s TYPE string.
DATA c TYPE c LENGTH 5 VALUE 'abc'.
DATA o TYPE i VALUE 9.
DATA z TYPE i.
DATA k TYPE i.
DATA bad TYPE string VALUE \`abc\`.
DATA big TYPE p LENGTH 8 VALUE 3000000000.
${calls.map(call => `TRY.
    ${call}
${classes.map(name => `  CATCH cx_sy_${name}.
    out->write( \`${name}\` ).`).join("\n")}
ENDTRY.`).join("\n")}`));
  assert.deepEqual(result, {
    stdout: "range_out_of_bounds\nzerodivide\nzerodivide\nconversion_no_number\nconversion_overflow\n" +
      "conversion_overflow\nzerodivide\narithmetic_overflow\n",
  });
});

test("to_mixed( ) and from_mixed( ) with sep, case and min, and their exceptions", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`AB_CD_eF\`.
DATA c TYPE c LENGTH 12 VALUE 'x-y-zzz-w'.
DATA e TYPE string.
DATA k TYPE c LENGTH 1 VALUE 'a'.
DATA m TYPE p LENGTH 4 DECIMALS 1 VALUE '2.4'.
DATA bad TYPE string VALUE \`abc\`.
DATA r TYPE string.
out->write( to_mixed( \`ab_cd\` ) ).
out->write( to_mixed( val = s ) ).
out->write( to_mixed( val = c sep = \`-\` case = 'A' min = 3 ) ).
r = from_mixed( \`aBcDe\` ).
out->write( r ).
out->write( from_mixed( val = \`aBcDe\` sep = \`-\` case = k ) ).
out->write( |{ from_mixed( val = \`aBCD\` min = m ) }| ).
IF to_mixed( from_mixed( \`aBc\` ) ) = \`ABc\`.
  out->write( \`compared\` ).
ENDIF.
TRY.
    r = to_mixed( val = s sep = e ).
  CATCH cx_sy_strg_par_val.
    out->write( \`empty sep\` ).
ENDTRY.
TRY.
    r = from_mixed( val = s min = -1 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`negative min\` ).
ENDTRY.
TRY.
    r = to_mixed( val = s min = bad ).
  CATCH cx_sy_conversion_no_number.
    out->write( \`min no number\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "abCd\nAbCdEf\nX-yZzzW\nA_BC_DE\na-bc-de\nAB_CD\ncompared\nempty sep\nnegative min\nmin no number\n",
  });
});

test("TRANSLATE ... TO UPPER CASE and TO LOWER CASE of variables, components and subfields", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES name TYPE c LENGTH 6.
TYPES text TYPE string.
TYPES END OF ty_row.
DATA c TYPE c LENGTH 8 VALUE 'abcdefgh'.
DATA s TYPE string VALUE \`MiXeD \`.
DATA row TYPE ty_row.
DATA o TYPE i VALUE 7.
TRANSLATE c+2(3) TO UPPER CASE.
out->write( |{ c }| ).
TRANSLATE c TO LOWER CASE.
TRANSLATE c+o TO UPPER CASE.
out->write( |{ c }| ).
TRANSLATE s TO UPPER CASE.
out->write( |[{ s }]| ).
row-name = 'Name'.
row-text = \`Text\`.
TRANSLATE row-name TO UPPER CASE.
TRANSLATE row-text TO LOWER CASE.
out->write( |{ row-name }/{ row-text }| ).
TRY.
    TRANSLATE c+o(2) TO UPPER CASE.
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range { c }| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "abCDEfgh\nabcdefgH\n[MIXED ]\nNAME/text\nrange abcdefgH\n",
  });
});

const probe = (main: string) => classrun(main).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS m IMPORTING v TYPE string CHANGING c TYPE string RETURNING VALUE(r) TYPE string.`)
  .replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD m.
    c = v.
    r = \`n\`.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`);

test("the length functions of every kind of operand, in moves, calculations, comparisons and CASE", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`ab  \`.
DATA c TYPE c LENGTH 6 VALUE 'xyz'.
DATA x TYPE x LENGTH 3 VALUE '0A0B0C'.
DATA xs TYPE xstring VALUE '0102'.
DATA o TYPE i VALUE 1.
DATA k TYPE i.
DATA r TYPE string.
DATA t TYPE string.
k = numofchar( s ).
r = |{ k }|.
k = charlen( c ).
r = |{ r } { k }|.
k = numofchar( |{ s }{ c }| ).
r = |{ r } { k }|.
k = strlen( s && \`.\` ).
r = |{ r } { k }|.
k = numofchar( to_upper( s ) ).
r = |{ r } { k }|.
k = charlen( c+o(2) ).
r = |{ r } { k }|.
k = strlen( zcl_probe=>m( EXPORTING v = \`abc\` CHANGING c = t ) ).
out->write( |{ r } { k }| ).
k = xstrlen( x ).
r = |{ k }|.
k = xstrlen( xs ).
r = |{ r } { k }|.
k = xstrlen( x+o ).
r = |{ r } { k }|.
k = xstrlen( CONV xstring( x ) ).
r = |{ r } { k }|.
k = numofchar( s ) + charlen( c ) * 10 - xstrlen( xs ).
out->write( |{ r } { k }| ).
IF numofchar( s ) = 2 AND xstrlen( xs ) < 3 AND charlen( s ) IS NOT INITIAL AND numofchar( c ) BETWEEN 3 AND 4.
  out->write( \`compared\` ).
ENDIF.
CASE xstrlen( x ).
  WHEN 3.
    out->write( \`three\` ).
ENDCASE.
TRY.
    k = numofchar( c+o(9) ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "2 1 7 5 2 1 1\n3 2 2 3 10\ncompared\nthree\nrange\n" });
});

test("cmax( ), cmin( ) and distance( ): every kind of argument, the order of evaluation and the exceptions", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`b \`.
DATA c TYPE c LENGTH 4 VALUE 'b'.
DATA i TYPE i VALUE -12.
DATA o TYPE i VALUE 9.
DATA z TYPE i.
DATA bad TYPE string VALUE \`abc\`.
DATA k TYPE i.
DATA r TYPE string.
r = cmax( val1 = s val2 = c ).
out->write( |[{ r }]| ).
r = cmin( val2 = c val1 = s val3 = to_upper( s ) ).
out->write( |[{ r }]| ).
out->write( cmax( val1 = |{ i }| val2 = CONV i( i ) val3 = \`-1\` ) ).
out->write( cmin( val1 = CONV int8( 7 ) val2 = c && \`x\` ) ).
k = distance( val1 = s val2 = c ).
r = |{ k }|.
k = distance( val1 = \`kitten\` val2 = \`sitting\` max = 1 + 1 ).
r = |{ r } { k }|.
k = distance( val1 = to_upper( \`abc\` ) val2 = |abd| ).
out->write( |{ r } { k }| ).
IF distance( val1 = s val2 = c ) = 1 AND cmax( val1 = s val2 = c ) = \`b \`.
  out->write( \`compared\` ).
ENDIF.
k = distance( val1 = s val2 = zcl_probe=>m( EXPORTING v = \`xyz\` CHANGING c = s ) ).
r = cmax( val1 = s val2 = zcl_probe=>m( EXPORTING v = \`a\` CHANGING c = s ) ).
out->write( |{ k } { r }| ).
TRY.
    k = distance( val1 = s val2 = c max = 0 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`max 0\` ).
ENDTRY.
TRY.
    k = distance( val1 = s val2 = c max = bad ).
  CATCH cx_sy_conversion_no_number.
    out->write( \`max no number\` ).
ENDTRY.
TRY.
    k = distance( val1 = c+o val2 = |{ 1 / z }| ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    k = distance( max = 1 / z val1 = c+o val2 = s ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    r = cmin( val1 = c+o val2 = |{ 1 / z }| ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[b ]\n[B ]\n-12\n7\n1 2 3\ncompared\n3 n\nmax 0\nmax no number\nzero divide\nrange\nzero divide\n",
  });
});

test("the parts and rearrangements: every kind of argument, the order of evaluation and the exceptions", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`abcabc\`.
DATA c TYPE c LENGTH 8 VALUE 'xyz'.
DATA o TYPE i VALUE 1.
DATA z TYPE i.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '2.4'.
DATA t TYPE string.
DATA r TYPE string.
r = substring( val = s off = o len = o + 1 ).
r = |{ r } { substring( len = p val = c ) } { substring( val = c off = 1 ) }|.
out->write( r ).
r = substring_after( val = s sub = \`B\` case = abap_false occ = -1 ).
r = |{ r } { substring_to( val = s && c sub = c+1(1) ) } { substring_before( val = s sub = \`c\` len = 1 ) }|.
r = |{ r } { substring_from( val = to_upper( s ) sub = \`CA\` ) }|.
out->write( r ).
r = repeat( val = c occ = o + 2 ).
r = |{ r } { reverse( c ) } { reverse( to_upper( s ) ) } { insert( val = c sub = \`-\` off = strlen( c ) ) }|.
out->write( r ).
IF reverse( s ) = \`cbacba\` AND substring( val = s off = 3 ) = \`abc\`.
  out->write( \`compared\` ).
ENDIF.
t = \`ab\`.
r = insert( val = t sub = zcl_probe=>m( EXPORTING v = \`X\` CHANGING c = t ) off = 1 ).
out->write( r ).
TRY.
    r = repeat( val = s occ = -1 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`occ\` ).
ENDTRY.
TRY.
    r = insert( val = s sub = \`\` off = 7 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`off\` ).
ENDTRY.
TRY.
    r = substring_from( val = s sub = \`\` ).
  CATCH cx_sy_strg_par_val.
    out->write( \`sub\` ).
ENDTRY.
TRY.
    r = substring_after( val = s sub = \`zz\` len = -1 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`len\` ).
ENDTRY.
TRY.
    r = substring( val = c+o(9) len = 1 / z ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    r = substring( off = c+o(9) val = |{ 1 / z }| ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "bc xy yz\nc abcabcxy b CABC\nxyzxyzxyz zyx CBACBA xyz-\ncompared\nXn\nocc\noff\nsub\nlen\nrange\nzero divide\n",
  });
});

test("condense( ), shift_left( ), shift_right( ) and translate( ): every kind of argument, the order, the exceptions", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`  ab  cd  \`.
DATA c TYPE c LENGTH 8 VALUE 'xxabxx'.
DATA o TYPE i VALUE 1.
DATA z TYPE i.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '1.6'.
DATA t TYPE string.
DATA r TYPE string.
r = |[{ condense( s ) }][{ condense( val = c del = 'x' ) }][{ condense( val = s from = \` \` to = \`\` ) }]|.
out->write( r ).
r = |[{ shift_left( val = s places = o + 1 ) }][{ shift_right( val = c circular = p ) }]|.
r = |{ r }[{ shift_left( s ) }][{ shift_right( val = c sub = \`x\` ) }]|.
out->write( r ).
r = translate( val = to_upper( s ) from = \`AC \` to = \`ca\` ).
out->write( r ).
IF condense( s ) = \`ab cd\` AND shift_left( val = c places = 2 ) = \`abxx\`.
  out->write( \`compared\` ).
ENDIF.
t = \`abc\`.
r = translate( val = t from = zcl_probe=>m( EXPORTING v = \`n\` CHANGING c = t ) to = \`N\` ).
out->write( r ).
TRY.
    r = shift_left( val = s places = 11 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`places\` ).
ENDTRY.
TRY.
    r = shift_right( val = s circular = -1 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`circular\` ).
ENDTRY.
TRY.
    r = shift_left( val = c+o(9) places = 1 / z ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[ab cd][ab][abcd]\n[ab  cd  ][xxxxab][ab  cd  ][xxab]\ncBaD\ncompared\nN\nplaces\ncircular\nrange\n",
  });
});

test("CONDENSE, SHIFT and TRANSLATE ... USING of variables, components and subfields, and sy-subrc", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES name TYPE c LENGTH 6.
TYPES text TYPE string.
TYPES END OF ty_row.
DATA c TYPE c LENGTH 8 VALUE ' a  b c'.
DATA s TYPE string VALUE \`  a  b  \`.
DATA x TYPE x LENGTH 4 VALUE '00AB00CD'.
DATA row TYPE ty_row.
DATA o TYPE i VALUE 2.
DATA n TYPE p LENGTH 4 DECIMALS 1 VALUE '1.5'.
CONDENSE c.
CONDENSE s NO-GAPS.
out->write( |[{ c }][{ s }]| ).
s = \`abcabc\`.
SHIFT s UP TO 'ca'.
out->write( |[{ s }] { sy-subrc }| ).
SHIFT s UP TO \`zz\`.
out->write( |{ sy-subrc }| ).
SHIFT c RIGHT DELETING TRAILING ' '.
out->write( |[{ c }]| ).
SHIFT c BY n PLACES CIRCULAR.
out->write( |[{ c }]| ).
SHIFT x BY o PLACES RIGHT IN BYTE MODE.
out->write( |{ x }| ).
row-name = 'xxab'.
row-text = \`a-b-c\`.
SHIFT row-name LEFT DELETING LEADING 'x'.
TRANSLATE row-text USING '-+'.
out->write( |{ row-name }/{ row-text }| ).
c = 'abcdefgh'.
SHIFT c+o(3).
out->write( |[{ c }] { sy-subrc }| ).
TRY.
    SHIFT c+o(9) BY 1 PLACES.
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range { c }| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[a b c][ab]\n[cabc] 0\n4\n[   a b c]\n[ a b c]\n000000AB\nab/a+b+c\n[abde fgh] 0\nrange abde fgh\n",
  });
});

test("OVERLAY with and without ONLY, of variables and subfields, and sy-subrc", () => {
  const result = run("clas", classrun(`DATA c TYPE c LENGTH 8 VALUE 'a b c'.
DATA s TYPE string VALUE \`x y\`.
DATA o TYPE i VALUE 1.
OVERLAY c WITH 'XYZWVUTS'.
out->write( |[{ c }] { sy-subrc }| ).
OVERLAY s WITH c+o(2) ONLY 'xy'.
out->write( |[{ s }] { sy-subrc }| ).
OVERLAY s WITH \`abc\` ONLY \`q\`.
out->write( |[{ s }] { sy-subrc }| ).
TRY.
    OVERLAY c+o(9) WITH s.
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range { c }| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[aYbWcUTS] 0\n[Y y] 0\n[Y y] 4\nrange aYbWcUTS\n",
  });
});

test("segment( ): every kind of argument, the order of evaluation and the exceptions", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`a,b,,c\`.
DATA c TYPE c LENGTH 8 VALUE 'x y  z'.
DATA o TYPE i VALUE 1.
DATA z TYPE i.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '1.6'.
DATA t TYPE string.
DATA r TYPE string.
r = |[{ segment( val = s index = 2 sep = \`,\` ) }][{ segment( val = s index = -1 sep = ',' ) }]|.
r = |{ r }[{ segment( val = c index = o + 2 ) }][{ segment( val = c index = p space = \` \` ) }]|.
out->write( r ).
r = segment( val = to_upper( s ) index = o sep = |{ \`,\` }| ).
out->write( r ).
IF segment( val = c+o(5) index = 1 space = \` \` ) = \`y\`.
  out->write( \`compared\` ).
ENDIF.
t = \`a;b\`.
r = segment( val = t index = 1 sep = zcl_probe=>m( EXPORTING v = \`a;b,c\` CHANGING c = t ) ).
out->write( r ).
TRY.
    r = segment( val = s index = 0 sep = \`,\` ).
  CATCH cx_sy_strg_par_val.
    out->write( \`index\` ).
ENDTRY.
TRY.
    r = segment( val = s index = 2 sep = \`\` ).
  CATCH cx_sy_strg_par_val.
    out->write( \`sep\` ).
ENDTRY.
TRY.
    r = segment( val = c+o(9) index = 1 / z ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[b][c][][y]\nA\ncompared\na;b,c\nindex\nsep\nrange\n",
  });
});

test("CONCATENATE of variables, components, literals and subfields, into each of them, and sy-subrc", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES name TYPE c LENGTH 6.
TYPES text TYPE string.
TYPES END OF ty_row.
DATA c TYPE c LENGTH 4 VALUE 'ab'.
DATA s TYPE string VALUE \`cd \`.
DATA x TYPE x LENGTH 2 VALUE 'AB00'.
DATA xs TYPE xstring VALUE 'CD'.
DATA ff TYPE x LENGTH 1 VALUE 'FF'.
DATA row TYPE ty_row.
DATA o TYPE i VALUE 1.
DATA r TYPE string.
DATA rx TYPE xstring.
CONCATENATE c s 'e ' INTO r.
out->write( |[{ r }] { sy-subrc }| ).
CONCATENATE c s INTO r SEPARATED BY '-' RESPECTING BLANKS.
out->write( |[{ r }]| ).
CONCATENATE x xs INTO rx IN BYTE MODE SEPARATED BY ff.
out->write( |{ rx }| ).
CONCATENATE c s c INTO row-name.
out->write( |[{ row-name }] { sy-subrc }| ).
CONCATENATE row-name c+o(2) \`!\` INTO row-text.
out->write( |[{ row-text }] { sy-subrc }| ).
CONCATENATE 'xy' c INTO c.
out->write( |[{ c }] { sy-subrc }| ).
CONCATENATE s s INTO c+o(2).
out->write( |[{ c }] { sy-subrc }| ).
TRY.
    CONCATENATE s c+o(9) INTO r.
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range [{ r }]| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[abcd e] 0\n[ab  -cd ]\nAB00FFCD\n[abcd a] 4\n[abcd ab!] 0\n[xyab] 0\n[xcdb] 4\nrange [ab  -cd ]\n",
  });
});

test("SPLIT into variables, components and subfields, in both modes, and sy-subrc", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES name TYPE c LENGTH 2.
TYPES text TYPE string.
TYPES END OF ty_row.
DATA c TYPE c LENGTH 12 VALUE 'ab ,cd,e'.
DATA s TYPE string VALUE \`ab ,cd,e\`.
DATA x TYPE xstring VALUE 'AA00BB00CC'.
DATA x1 TYPE x LENGTH 1.
DATA row TYPE ty_row.
DATA o TYPE i VALUE 1.
DATA a TYPE string.
DATA b TYPE string.
DATA xa TYPE xstring.
DATA xb TYPE xstring.
SPLIT c AT ',' INTO a b.
out->write( |[{ a }][{ b }] { sy-subrc }| ).
SPLIT s AT \`,\` INTO a b row-text.
out->write( |[{ a }][{ b }][{ row-text }] { sy-subrc }| ).
SPLIT s AT ',' INTO row-name a.
out->write( |[{ row-name }][{ a }] { sy-subrc }| ).
SPLIT x AT x1 INTO xa xb IN BYTE MODE.
out->write( |{ xa } { xb } { sy-subrc }| ).
SPLIT s AT ',' INTO a a b.
out->write( |[{ a }][{ b }]| ).
SPLIT s AT 'q' INTO a b.
out->write( |[{ a }][{ b }] { sy-subrc }| ).
c = 'xxxxxx'.
SPLIT s+o(5) AT ',' INTO c+o(2) a.
out->write( |[{ c }][{ a }] { sy-subrc }| ).
SPLIT c AT 'x' INTO a s.
out->write( |[{ a }][{ s }] { sy-subrc }| ).
TRY.
    SPLIT s AT ',' INTO a c+o(12).
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range [{ a }]| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "[ab][cd,e] 0\n[ab ][cd][e] 0\n[ab][cd,e] 4\nAA BB00CC 0\n[cd][e]\n[ab ,cd,e][] 0\n[xb xxx][cd] 0\n[][b xxx] 0\nrange []\n",
  });
});

test("string functions the compiler does not compile yet", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string.
DATA x TYPE x LENGTH 2.
DATA k TYPE i.

START-OF-SELECTION.
  k = find( val = s pcre = \`a\` ).
  s = replace( val = s sub = s off = 1 with = s ).
  k = find( val = s sub = s off = x ).
  s = substring_after( val = s pcre = \`a\` ).`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:7:\d+: find\( val = s pcre = `a` \): the parameter pcre is not compiled yet/);
  assert.match(refused, /:8:\d+: replace\( val = s sub = s off = 1 with = s \): sub together with off or len is not compiled/);
  assert.match(refused, /:10:\d+: substring_after\( val = s pcre = `a` \): the parameter pcre is not compiled yet/);
});
