import { test } from "node:test";
import * as assert from "node:assert/strict";
import { abapgit, classrun, run } from "./harness";

// The string functions to_upper( ), to_lower( ), to_mixed( ), from_mixed( ), find( ) and replace( ), TRANSLATE ... TO
// UPPER CASE and TO LOWER CASE, the length functions, cmax( ), cmin( ) and distance( ), the parts and rearrangements,
// moving and exchanging characters, and the call of a built-in function in general (docs/spec/functions.md, "Calling a
// built-in function", "Case mapping", "Lengths and character order", "Parts and rearrangements", "Moving and exchanging
// characters", "Joining and splitting", "Search and replace", "Escaping", "Bits" and "Time stamps"), with CONCATENATE,
// SPLIT, segment( ), the search, count and contains functions, FIND, REPLACE, escape( ), bit-set( ), boolx( ), SET BIT,
// GET BIT, utclong_add( ), utclong_diff( ) and utclong_current( ). The cells of case_functions.tsv, case_translate.tsv,
// find_functions.tsv, replace_functions.tsv, length_functions.tsv, extremum_functions.tsv, distance.tsv,
// parts_functions.tsv, substring_search.tsv, escape_functions.tsv, bit_functions.tsv, bit_statement.tsv, the utclong
// tables and the tables of moving and exchanging characters, of joining and splitting and of search and replace run
// them for data objects and subfields; these tests run them with the other kinds of operand, in the positions the
// compiler's own source uses, and with calls that change the operands after them.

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

test("escape( ): the formats of CL_ABAP_FORMAT, every kind of argument and the exceptions", () => {
  const result = run("clas", probe(`CONSTANTS tpl TYPE i VALUE 22.
DATA s TYPE string VALUE \`<a b>&"\`.
DATA c TYPE c LENGTH 8 VALUE 'x<y'.
DATA f TYPE i VALUE 12.
DATA o TYPE i VALUE 1.
DATA k TYPE i.
DATA t TYPE string.
DATA r TYPE string.
r = escape( val = s format = cl_abap_format=>e_html_attr ).
out->write( r ).
r = |{ escape( val = c format = f ) } [{ escape( val = c+o(2) format = 0 ) }]|.
out->write( r ).
out->write( escape( val = to_upper( s ) format = cl_abap_format=>e_url_full ) ).
out->write( escape( format = tpl val = \`{x}\` ) ).
k = strlen( escape( val = s format = 12 ) ).
out->write( |{ k }| ).
IF escape( val = \`a&b\` format = cl_abap_format=>e_xml_text ) = \`a&amp;b\`.
  out->write( \`compared\` ).
ENDIF.
r = escape( val = zcl_probe=>m( EXPORTING v = \`<\` CHANGING c = t ) && t format = 4 ).
out->write( r ).
TRY.
    r = escape( val = s format = 9 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`format\` ).
ENDTRY.
TRY.
    r = escape( val = \`\` format = -1 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`empty\` ).
ENDTRY.
TRY.
    r = escape( val = c+o(9) format = 99 ).
  CATCH cx_sy_strg_par_val.
    out->write( \`format first\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "&lt;a b&gt;&amp;&quot;\nx%3Cy [&lt;y]\n%3CA%20B%3E%26%22\n\\{x\\}\n15\ncompared\nn&lt;\nformat\nempty\nrange\n",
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

test("find_end( ), find_any_of( ), find_any_not_of( ) and count( ) and its variants: every kind of argument and the exceptions", () => {
  const result = run("clas", probe(`DATA s TYPE string VALUE \`abcabc\`.
DATA c TYPE c LENGTH 8 VALUE 'abcabc'.
DATA o TYPE i VALUE 1.
DATA z TYPE i.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '1.6'.
DATA t TYPE string.
DATA k TYPE i.
DATA r TYPE string.
k = find_end( val = s sub = \`bc\` occ = 2 ).
r = |{ k }|.
k = find_any_of( val = c sub = 'cx' off = o + 1 ).
r = |{ r } { k }|.
k = find_any_not_of( val = c sub = \`abc\` occ = -1 ).
r = |{ r } { k }|.
k = count( val = to_upper( s ) sub = |B| ).
r = |{ r } { k }|.
k = count_any_of( val = c+o(5) sub = \`ab\` ).
r = |{ r } { k }|.
k = count_any_not_of( val = s sub = \`a\` off = p len = 3 ).
r = |{ r } { k }|.
k = count( val = s sub = \`B\` case = abap_false ).
r = |{ r } { k }|.
out->write( r ).
IF find_end( val = s sub = \`c\` ) = 3 AND count( val = c sub = \` \` ) = 0.
  out->write( \`compared\` ).
ENDIF.
t = \`ab\`.
k = count( val = t sub = zcl_probe=>m( EXPORTING v = \`nnn\` CHANGING c = t ) ).
out->write( |{ k }| ).
TRY.
    k = count( val = s sub = \`\` ).
  CATCH cx_sy_strg_par_val.
    out->write( \`empty sub\` ).
ENDTRY.
TRY.
    k = find_any_of( val = s sub = \`a\` off = 7 ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    k = find_end( val = s sub = \`a\` occ = 1 / z ).
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "6 2 7 2 3 2 2\ncompared\n3\nempty sub\nrange\nzero divide\n" });
});

test("contains( ) and its variants as predicates: NOT, AND, OR, xsdbool( ), WHILE, and the exceptions", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`abcabc\`.
DATA c TYPE c LENGTH 8 VALUE 'abcabc'.
DATA o TYPE i VALUE 1.
DATA z TYPE i.
DATA r TYPE string.
IF contains( val = s sub = \`bc\` occ = 2 ).
  r = r && \`1\`.
ENDIF.
IF NOT contains( val = c end = \` \` ).
  r = r && \`2\`.
ENDIF.
IF contains( val = c start = 'AB' case = abap_false ) AND NOT contains_any_of( val = s sub = \`xyz\` ).
  r = r && \`3\`.
ENDIF.
IF contains_any_not_of( val = c+o(4) start = \`a\` occ = 2 ).
  r = r && \`4\`.
ENDIF.
IF contains( val = to_upper( s ) end = |BC| ) OR 1 = 0.
  r = r && \`5\`.
ENDIF.
out->write( r ).
out->write( |[{ xsdbool( contains( val = s sub = \`ca\` ) ) }]| ).
WHILE contains( val = s sub = \`a\` ).
  s = substring( val = s off = 1 ).
ENDWHILE.
out->write( s ).
TRY.
    IF contains( val = s sub = \`b\` occ = 0 ).
      out->write( \`held\` ).
    ENDIF.
  CATCH cx_sy_strg_par_val.
    out->write( \`occ\` ).
ENDTRY.
TRY.
    IF contains( val = s end = \`b\` off = 0 len = 1 ).
      out->write( \`held\` ).
    ENDIF.
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    IF contains( val = s sub = \`b\` occ = 1 / z ).
      out->write( \`held\` ).
    ENDIF.
  CATCH cx_sy_zerodivide.
    out->write( \`zero divide\` ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "12345\n[X]\nbc\nocc\nrange\nzero divide\n" });
});

test("FIND with its additions, of literals, functions, templates, components and subfields, into results of other types", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES text TYPE c LENGTH 8.
TYPES n TYPE i.
TYPES END OF ty_row.
DATA row TYPE ty_row.
DATA s TYPE string VALUE \`abcabc\`.
DATA c TYPE c LENGTH 8 VALUE 'aBcabc'.
DATA x TYPE xstring VALUE 'AB00AB00'.
DATA x1 TYPE x LENGTH 1 VALUE '00'.
DATA o TYPE i VALUE 1.
DATA l TYPE p LENGTH 4 DECIMALS 0 VALUE 4.
DATA cnt TYPE i.
DATA off TYPE c LENGTH 3.
DATA len TYPE string.
FIND ALL OCCURRENCES OF 'bc' IN s MATCH COUNT cnt MATCH OFFSET off MATCH LENGTH len.
out->write( |{ cnt } [{ off }] [{ len }] { sy-subrc }| ).
FIND 'b' IN c IGNORING CASE MATCH OFFSET row-n.
FIND \` \` IN c MATCH OFFSET cnt.
out->write( |{ row-n } { cnt }| ).
row-text = 'xxabcabc'.
FIND SUBSTRING c+o(2) IN SECTION OFFSET o LENGTH l OF row-text MATCH COUNT cnt MATCH LENGTH len.
out->write( |{ sy-subrc } { cnt } { len }| ).
FIND to_lower( \`BC\` ) IN |{ c }| RESPECTING CASE MATCH OFFSET cnt.
out->write( |{ cnt } { sy-subrc }| ).
FIND x1 IN x IN BYTE MODE MATCH OFFSET cnt.
FIND ALL OCCURRENCES OF x1 IN SECTION OFFSET 2 OF x IN BYTE MODE MATCH COUNT row-n.
out->write( |{ cnt } { row-n }| ).
FIND \`b\` IN s.
out->write( |{ sy-subrc }| ).
TRY.
    FIND ALL OCCURRENCES OF \`\` IN s MATCH COUNT cnt.
  CATCH cx_sy_find_infinite_loop.
    out->write( \`infinite\` ).
ENDTRY.
TRY.
    FIND \`a\` IN SECTION OFFSET 7 OF s.
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    FIND \`a\` IN c+o(9).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`subfield\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "2 [ 4] [2 ] 0\n1 6\n4 0 2 \n4 0\n1 1\n0\ninfinite\nrange\nsubfield\n",
  });
});

test("REPLACE and REPLACE SECTION of variables, components and subfields, the REPLACEMENT additions and sy-subrc", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_row.
TYPES text TYPE c LENGTH 6.
TYPES n TYPE i.
TYPES END OF ty_row.
DATA row TYPE ty_row.
DATA s TYPE string VALUE \`abcabc\`.
DATA c TYPE c LENGTH 6 VALUE 'abcabc'.
DATA x TYPE x LENGTH 4 VALUE 'AB00AB00'.
DATA x1 TYPE x LENGTH 1 VALUE '00'.
DATA ff TYPE x LENGTH 2 VALUE 'FFFF'.
DATA o TYPE i VALUE 1.
DATA cnt TYPE i.
DATA roff TYPE n LENGTH 2.
DATA rlen TYPE i.
REPLACE ALL OCCURRENCES OF 'b' IN s WITH \`XY\` REPLACEMENT COUNT cnt REPLACEMENT OFFSET roff REPLACEMENT LENGTH rlen.
out->write( |{ s } { cnt } { roff } { rlen } { sy-subrc }| ).
REPLACE ALL OCCURRENCES OF \`b\` IN c WITH 'XY' REPLACEMENT COUNT cnt REPLACEMENT LENGTH rlen.
out->write( |[{ c }] { cnt } { rlen } { sy-subrc }| ).
row-text = 'abc'.
REPLACE 'B' IN row-text WITH 'x' IGNORING CASE.
REPLACE \`c\` IN row-text+o(3) WITH \`ZZ\` REPLACEMENT OFFSET row-n.
out->write( |[{ row-text }] { row-n } { sy-subrc }| ).
REPLACE 'q' IN s WITH 'r' REPLACEMENT COUNT cnt REPLACEMENT OFFSET rlen.
out->write( |{ cnt } { rlen } { sy-subrc }| ).
REPLACE x1 IN x WITH ff IN BYTE MODE.
out->write( |{ x } { sy-subrc }| ).
REPLACE SECTION OFFSET o LENGTH 2 OF s WITH to_upper( \`q\` ).
REPLACE SECTION LENGTH 1 OF c+o(2) WITH |--|.
out->write( |{ s } [{ c }] { sy-subrc }| ).
TRY.
    REPLACE ALL OCCURRENCES OF \`\` IN s WITH \`x\`.
  CATCH cx_sy_replace_infinite_loop.
    out->write( \`infinite\` ).
ENDTRY.
TRY.
    REPLACE SECTION OFFSET 9 OF s WITH \`x\`.
  CATCH cx_sy_range_out_of_bounds.
    out->write( |range { s }| ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "aXYcaXYc 2 05 2 0\n[aXYcaX] 2 1 2\n[axZZ] 1 0\n0 1 4\nABFFFFAB 2\naQcaXYc [a--caX] 2\ninfinite\nrange aQcaXYc\n",
  });
});

// The results that take an inline declaration: i for the counts, offsets and lengths and for GET BIT, string or, in
// byte mode, xstring for CONCATENATE and SPLIT. The variable belongs to the whole method, so in a loop a MATCH OFFSET
// that finds nothing keeps the value of the round before.
test("inline declarations as the results of FIND, REPLACE, CONCATENATE, SPLIT and GET BIT", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`a,b,c\`.
DATA x TYPE xstring VALUE 'AABBCC'.
DATA sep TYPE x LENGTH 1 VALUE 'BB'.
DATA t TYPE c LENGTH 1.
FIND ALL OCCURRENCES OF \`,\` IN s MATCH COUNT DATA(cnt) MATCH OFFSET DATA(off) MATCH LENGTH DATA(len).
DESCRIBE FIELD off TYPE t.
out->write( |{ cnt } { off } { len } { t }| ).
REPLACE ALL OCCURRENCES OF \`,\` IN s WITH \`;;\` REPLACEMENT COUNT DATA(rcnt) REPLACEMENT OFFSET DATA(roff)
  REPLACEMENT LENGTH DATA(rlen).
DESCRIBE FIELD rlen TYPE t.
out->write( |{ s } { rcnt } { roff } { rlen } { t }| ).
CONCATENATE s \`!\` INTO DATA(joined).
DESCRIBE FIELD joined TYPE t.
out->write( |{ joined } { t }| ).
CONCATENATE x x INTO DATA(xjoined) IN BYTE MODE.
DESCRIBE FIELD xjoined TYPE t.
out->write( |{ xjoined } { t }| ).
SPLIT \`a-b-c\` AT \`-\` INTO DATA(p1) DATA(p2).
DESCRIBE FIELD p2 TYPE t.
out->write( |[{ p1 }] [{ p2 }] { t }| ).
SPLIT x AT sep INTO DATA(x1) DATA(x2) IN BYTE MODE.
DESCRIBE FIELD x2 TYPE t.
out->write( |{ x1 } { x2 } { t }| ).
GET BIT 7 OF x INTO DATA(bit).
DESCRIBE FIELD bit TYPE t.
out->write( |{ bit } { t }| ).
DO 2 TIMES.
  FIND \`b\` IN s MATCH OFFSET DATA(found) MATCH COUNT DATA(fcnt).
  out->write( |{ found } { fcnt } { sy-subrc }| ).
  s = \`xyz\`.
ENDDO.`));
  assert.deepEqual(result, {
    stdout: "2 3 1 I\na;;b;;c 2 4 2 I\na;;b;;c! g\nAABBCCAABBCC y\n[a] [b-c] g\nAA CC y\n1 I\n3 1 0\n3 0 4\n",
  });
});

test("the order of the operands of FIND and REPLACE: calls and subfields where they stand, expressions waiting", () => {
  // rx( ) raises ZCX_PROBE ("call"); c+o(1), n+o(1) and c+p(1) are beyond their fields; z is 0; bad is no number;
  // big does not fit into an i
  const cases: [string, string][] = [
    ["FIND c+o(1) IN rx( `abc` ).", "range"],
    ["FIND rx( `b` ) IN c+o(1).", "call"],
    ["FIND |{ 1 / z }| IN c+o(1).", "range"],
    ["FIND |{ 1 / z }| IN rx( `abc` ).", "zerodivide"],
    ["FIND |{ rx( `b` ) }| IN c+o(1).", "range"],
    ["FIND `b` IN SECTION OFFSET 1 / z OF rx( `abc` ).", "zerodivide"],
    ["FIND rx( `b` ) IN SECTION OFFSET 1 / z OF `abc`.", "call"],
    ["FIND `b` IN SECTION OFFSET 1 / z LENGTH n+o(1) OF `abc`.", "range"],
    ["FIND `b` IN SECTION OFFSET 1 / z LENGTH n+o(1) + 0 OF `abc`.", "range"],
    ["FIND `b` IN SECTION OFFSET strlen( |{ 1 / z }| ) LENGTH n+o(1) OF `abc`.", "range"],
    ["FIND `b` IN SECTION OFFSET bad + 0 LENGTH 1 / z OF `abc`.", "no_number"],
    ["FIND `b` IN SECTION OFFSET 1 / z LENGTH bad + 0 OF `abc`.", "zerodivide"],
    ["FIND |{ 1 / z }| IN SECTION OFFSET n+o(1) + 0 OF `abc`.", "range"],
    ["REPLACE SECTION OFFSET 1 / z OF t WITH c+o(1).", "range"],
    ["REPLACE SECTION OFFSET n+o(1) + 0 OF t WITH |{ 1 / z }|.", "range"],
    ["REPLACE `a` IN c+o(2) WITH rx( `X` ).", "call"],
    ["REPLACE SECTION OFFSET 1 / z OF c+o(1) WITH `X`.", "range"],
    ["REPLACE SECTION OFFSET 1 / z OF c+o(1) WITH rx( `X` ).", "zerodivide"],
    ["REPLACE c+o(1) IN t WITH rx( `X` ).", "range"],
    ["REPLACE rx( `b` ) IN t WITH c+o(1).", "call"],
    ["FIND rx( `b` ) IN SECTION OFFSET bad OF `abc`.", "call"],
    ["FIND c+o(1) IN SECTION OFFSET big OF `abc`.", "range"],
    ["FIND `b` IN SECTION OFFSET big LENGTH 1 / z OF `abc`.", "zerodivide"],
    ["REPLACE SECTION OFFSET big OF t WITH rx( `X` ).", "call"],
    ["FIND rx( `b` ) IN `abc` MATCH COUNT c+o(1).", "call"],
    ["FIND `b` IN SECTION OFFSET 1 / z OF `abc` MATCH COUNT c+o(1).", "range"],
    ["FIND c+o(1) IN `abc` MATCH COUNT c+p(1).", "range"],
    ["REPLACE `a` IN t WITH |{ 1 / z }| REPLACEMENT LENGTH c+o(1).", "range"],
    ["FIND `b` IN SECTION OFFSET 3000000000 * 2 OF `abc`.", "overflow"],
    ["FIND |{ rx( `b` ) }| IN SECTION OFFSET 1 / z OF `abc`.", "call"],
    ["REPLACE SECTION OFFSET 1 / z OF t WITH |{ rx( `X` ) }|.", "zerodivide"],
    ["FIND to_upper( rx( `b` ) ) IN SECTION OFFSET 1 / z OF `abc`.", "call"],
    ["REPLACE SECTION OFFSET 1 / z OF t WITH to_upper( rx( `X` ) ).", "zerodivide"],
    ["FIND `b` IN SECTION OFFSET 1 / z LENGTH strlen( rx( `b` ) ) OF `abc`.", "zerodivide"],
    ["FIND `b` IN SECTION OFFSET 1 / z LENGTH strlen( c+o(1) ) OF `abc`.", "zerodivide"],
    ["FIND |{ c+o(1) }| IN SECTION OFFSET 1 / z OF `abc`.", "range"],
    ["REPLACE SECTION OFFSET 1 / z OF t WITH |{ c+o(1) }|.", "zerodivide"],
    ["FIND to_upper( c+o(1) ) IN SECTION OFFSET 1 / z OF `abc`.", "range"],
    ["FIND |{ 1 / z }| IN SECTION OFFSET strlen( c+o(1) ) OF `abc`.", "zerodivide"],
  ];
  const classes: [string, string][] = [["zcx_probe", "call"], ["cx_sy_zerodivide", "zerodivide"],
    ["cx_sy_range_out_of_bounds", "range"], ["cx_sy_conversion_no_number", "no_number"],
    ["cx_sy_arithmetic_overflow", "overflow"]];
  const files = {
    "zcx_probe.clas.abap": `CLASS zcx_probe DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
ENDCLASS.

CLASS zcx_probe IMPLEMENTATION.
ENDCLASS.
`,
    "zcx_probe.clas.xml": abapgit("LCL_OBJECT_CLAS",
      `   <VSEOCLASS><CLSNAME>ZCX_PROBE</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><CATEGORY>40</CATEGORY><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>`),
  };
  const result = run("clas", classrun(`DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA n TYPE n LENGTH 5.
DATA t TYPE string VALUE \`abc\`.
DATA o TYPE i VALUE 9.
DATA p TYPE i VALUE 9.
DATA z TYPE i.
DATA bad TYPE string VALUE \`abc\`.
DATA big TYPE p LENGTH 8 VALUE 3000000000.
${cases.map(([statement]) => `TRY.
    ${statement}
    out->write( \`none\` ).
${classes.map(([name, short]) => `  CATCH ${name}.
    out->write( \`${short}\` ).`).join("\n")}
ENDTRY.`).join("\n")}`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS rx IMPORTING v TYPE string RETURNING VALUE(r) TYPE string.`)
    .replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD rx.
    r = v.
    RAISE EXCEPTION TYPE zcx_probe.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`), undefined, files);
  assert.deepEqual(result, { stdout: cases.map(([, winner]) => `${winner}\n`).join("") });
});

test("the order of the operands of SPLIT: as in FIND, the results bound after the calls", () => {
  // rx( ) raises ZCX_PROBE ("call"); c+o(1) is beyond its field; z is 0
  const cases: [string, string][] = [
    ["SPLIT c+o(1) AT rx( `-` ) INTO a b.", "range"],
    ["SPLIT rx( `a-b` ) AT c+o(1) INTO a b.", "call"],
    ["SPLIT |{ 1 / z }| AT rx( `-` ) INTO a b.", "zerodivide"],
    ["SPLIT |{ 1 / z }| AT c+o(1) INTO a b.", "range"],
    ["SPLIT t && |{ 1 / z }| AT c+o(1) INTO a b.", "range"],
    ["SPLIT |{ rx( `a` ) }| AT c+o(1) INTO a b.", "range"],
    ["SPLIT |{ 1 / z }| AT to_upper( rx( `-` ) ) INTO a b.", "zerodivide"],
    ["SPLIT to_upper( rx( `a` ) ) AT |{ 1 / z }| INTO a b.", "call"],
    ["SPLIT to_upper( c+o(1) ) AT |{ 1 / z }| INTO a b.", "range"],
    ["SPLIT |{ 1 / z }| AT to_upper( c+o(1) ) INTO a b.", "zerodivide"],
    ["SPLIT t AT rx( `-` ) INTO c+o(1) b.", "call"],
    ["SPLIT |{ 1 / z }| AT t INTO c+o(1) b.", "range"],
    ["SPLIT t AT t && rx( `-` ) INTO c+o(1) b.", "range"],
    ["SPLIT |{ rx( `a` ) }| AT t INTO c+o(1) b.", "range"],
  ];
  const classes: [string, string][] = [["zcx_probe", "call"], ["cx_sy_zerodivide", "zerodivide"],
    ["cx_sy_range_out_of_bounds", "range"]];
  const files = {
    "zcx_probe.clas.abap": `CLASS zcx_probe DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
ENDCLASS.

CLASS zcx_probe IMPLEMENTATION.
ENDCLASS.
`,
    "zcx_probe.clas.xml": abapgit("LCL_OBJECT_CLAS",
      `   <VSEOCLASS><CLSNAME>ZCX_PROBE</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><CATEGORY>40</CATEGORY><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>`),
  };
  const result = run("clas", classrun(`DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA t TYPE string VALUE \`x-y\`.
DATA a TYPE string.
DATA b TYPE string.
DATA o TYPE i VALUE 9.
DATA z TYPE i.
${cases.map(([statement]) => `TRY.
    ${statement}
    out->write( \`none\` ).
${classes.map(([name, short]) => `  CATCH ${name}.
    out->write( \`${short}\` ).`).join("\n")}
ENDTRY.`).join("\n")}`).replace(`    INTERFACES if_oo_adt_classrun.`, `    INTERFACES if_oo_adt_classrun.
    CLASS-METHODS rx IMPORTING v TYPE string RETURNING VALUE(r) TYPE string.`)
    .replace(`  METHOD if_oo_adt_classrun~main.`, `  METHOD rx.
    r = v.
    RAISE EXCEPTION TYPE zcx_probe.
  ENDMETHOD.
  METHOD if_oo_adt_classrun~main.`), undefined, files);
  assert.deepEqual(result, { stdout: cases.map(([, winner]) => `${winner}\n`).join("") });
});

// each statement raises CX_SY_RANGE_OUT_OF_BOUNDS; its attributes OFFSET, LENGTH and SIZE are written
const rangeAttributes = (declarations: string, cases: string[]) => run("clas", classrun(`${declarations}
DATA rg TYPE REF TO cx_sy_range_out_of_bounds.
${cases.map(statement => `TRY.
    ${statement}
    out->write( \`none\` ).
  CATCH cx_sy_range_out_of_bounds INTO rg.
    out->write( |{ rg->offset } { rg->length } { rg->size }| ).
ENDTRY.`).join("\n")}`));

test("CX_SY_RANGE_OUT_OF_BOUNDS: the part asked for and the size of the data object as attributes", () => {
  const cases: [string, string][] = [
    ["r = c5+o9(1).", "9 1 5"],
    ["r = c5+o9.", "9 0 5"],
    ["r = c5+m1(1).", "-1 1 5"],
    ["r = c5+1(z).", "1 0 5"],
    ["r = c5+1(m1).", "1 -1 5"],
    ["r = c5(o9).", "0 9 5"],
    ["c5+o9(1) = 'x'.", "9 1 5"],
    ["r = s+o4(1).", "4 1 3"],
    ["r = s+o4.", "4 0 3"],
    ["r = s+1(m1).", "1 -1 3"],
    ["xs = x2+o3(1).", "3 1 2"],
    ["r = substring( val = s off = 9 ).", "9 0 3"],
    ["r = substring( val = s off = 1 len = 9 ).", "1 9 3"],
    ["r = substring( val = s len = -1 ).", "0 -1 3"],
    ["r = shift_left( val = s places = 9 ).", "0 9 3"],
    ["r = shift_right( val = s circular = 9 ).", "0 9 3"],
    ["r = insert( val = s sub = `x` off = 9 ).", "9 0 3"],
    ["r = substring_after( val = s sub = `a` len = 9 ).", "1 9 3"],
    ["r = substring_before( val = s sub = `c` len = 9 ).", "-7 9 3"],
    ["r = substring_after( val = s sub = `b` len = -1 ).", "0 -1 3"],
    ["k = find( val = s sub = `a` off = 1 len = 9 ).", "1 9 3"],
    ["k = count( val = s sub = `a` off = -1 ).", "-1 0 3"],
    ["k = find( val = s6 sub = `a` occ = -1 off = 2 len = 5 ).", "-3 5 6"],
    ["k = find( val = s6 sub = `a` occ = -1 len = 9 ).", "-3 9 6"],
    ["FIND `a` IN SECTION OFFSET o9 OF s.", "9 -1 3"],
    ["FIND `a` IN SECTION OFFSET 1 LENGTH o9 OF s.", "1 9 3"],
    ["FIND `a` IN SECTION OFFSET 1 LENGTH m2 OF s6.", "1 -2 6"],
    ["REPLACE SECTION OFFSET o9 OF t WITH `x`.", "9 -1 3"],
    ["FIND `a` IN SECTION OFFSET o9 OF c5.", "9 -1 5"],
  ];
  const result = rangeAttributes(`DATA c5 TYPE c LENGTH 5 VALUE 'abcde'.
DATA x2 TYPE x LENGTH 2 VALUE 'AABB'.
DATA xs TYPE xstring.
DATA s TYPE string VALUE \`abc\`.
DATA s6 TYPE string VALUE \`abcabc\`.
DATA t TYPE string VALUE \`abc\`.
DATA r TYPE string.
DATA k TYPE i.
DATA z TYPE i.
DATA o3 TYPE i VALUE 3.
DATA o4 TYPE i VALUE 4.
DATA o9 TYPE i VALUE 9.
DATA m1 TYPE i VALUE -1.
DATA m2 TYPE i VALUE -2.`, cases.map(([statement]) => statement));
  assert.deepEqual(result, { stdout: cases.map(([, attributes]) => `${attributes}\n`).join("") });
});

test("CONCATENATE and SPLIT: which subfield beyond its field is checked first", () => {
  // c+o(1) and d+p(1) are beyond their fields, told apart by their offset and size
  const cases: [string, string][] = [
    ["CONCATENATE c+o(1) d+p(1) INTO a.", "9 1 5"],
    ["CONCATENATE d+p(1) c+o(1) INTO a.", "8 1 6"],
    ["CONCATENATE a a INTO c+o(1) SEPARATED BY d+p(1).", "9 1 5"],
    ["CONCATENATE a a INTO d+p(1) SEPARATED BY c+o(1).", "8 1 6"],
    ["CONCATENATE c+o(1) a INTO d+p(1).", "8 1 6"],
    ["CONCATENATE a d+p(1) INTO c+o(1).", "9 1 5"],
    ["CONCATENATE a c+o(1) INTO a SEPARATED BY d+p(1).", "8 1 6"],
    ["CONCATENATE a d+p(1) INTO a SEPARATED BY c+o(1).", "9 1 5"],
    ["CONCATENATE a a INTO c+1(o) SEPARATED BY d+1(p).", "1 9 5"],
    ["SPLIT d+p(1) AT `-` INTO c+o(1) b.", "8 1 6"],
    ["SPLIT `x` AT d+p(1) INTO c+o(1) b.", "8 1 6"],
    ["SPLIT `x` AT `-` INTO c+o(1) d+p(1).", "9 1 5"],
    ["SPLIT `x` AT `-` INTO d+p(1) c+o(1).", "8 1 6"],
    ["SPLIT c+o(1) AT d+p(1) INTO a b.", "9 1 5"],
    ["SPLIT d+p(1) AT c+o(1) INTO a b.", "8 1 6"],
  ];
  const result = rangeAttributes(`DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA d TYPE c LENGTH 6 VALUE 'uvwxyz'.
DATA a TYPE string.
DATA b TYPE string.
DATA o TYPE i VALUE 9.
DATA p TYPE i VALUE 8.`, cases.map(([statement]) => statement));
  assert.deepEqual(result, { stdout: cases.map(([, attributes]) => `${attributes}\n`).join("") });
});

test("FIND and REPLACE: calculations as OFFSET and LENGTH, the results in their own order", () => {
  const result = run("clas", classrun(`DATA t TYPE string.
DATA o TYPE i VALUE 9.
DATA r TYPE i VALUE -1.
DATA pv TYPE p LENGTH 4 DECIMALS 1 VALUE '1.5'.
FIND \`bcd\` IN \`xxbcd\` MATCH OFFSET r MATCH COUNT r.
out->write( |{ r }| ).
FIND \`bcd\` IN \`xxbcd\` MATCH LENGTH r MATCH OFFSET r.
out->write( |{ r }| ).
t = \`xxbcd\`.
REPLACE \`bcd\` IN t WITH \`XXXX\` REPLACEMENT LENGTH r REPLACEMENT COUNT r.
out->write( |{ t } { r }| ).
FIND \`b\` IN SECTION OFFSET o - 8 LENGTH o - 7 OF \`abcb\` MATCH OFFSET r.
out->write( |{ sy-subrc } { r }| ).
FIND \`b\` IN SECTION OFFSET pv + 0 OF \`abcb\` MATCH OFFSET r.
out->write( |{ sy-subrc } { r }| ).
t = \`abc\`.
REPLACE SECTION OFFSET o - 8 LENGTH strlen( t ) - 2 OF t WITH to_upper( t ).
out->write( t ).
t = \`abcabc\`.
REPLACE ALL OCCURRENCES OF \`b\` IN SECTION OFFSET o / 3 OF t WITH |{ o }| REPLACEMENT COUNT r.
out->write( |{ t } { r }| ).`));
  assert.deepEqual(result, { stdout: "2\n3\nxxXXXX 4\n0 1\n0 3\naABCc\nabca9c 1\n" });
});

test("bit-set( ) and boolx( ): every kind of argument, the condition before bit, and the exceptions", () => {
  const result = run("clas", probe(`TYPES BEGIN OF ty_pair.
  TYPES n TYPE i.
  TYPES x TYPE x LENGTH 2.
TYPES END OF ty_pair.
CONSTANTS c_bit TYPE i VALUE 10.
DATA pair TYPE ty_pair.
DATA r TYPE xstring.
DATA x1 TYPE x LENGTH 1.
DATA t TYPE string.
DATA c TYPE c LENGTH 4 VALUE '1716'.
DATA big TYPE p LENGTH 16 DECIMALS 0 VALUE '100000000000000000000'.
pair-n = -12.
r = bit-set( c_bit ).
out->write( |{ r }| ).
r = bit-set( pair-n ).
out->write( |{ r }| ).
r = bit-set( c+2(2) ).
out->write( |{ r }| ).
x1 = bit-set( 3 ).
out->write( |{ x1 }| ).
IF bit-set( 16 ) = boolx( bool = pair-n < 0 bit = 16 ).
  out->write( \`equal\` ).
ENDIF.
r = boolx( bool = m( EXPORTING v = \`12\` CHANGING c = t ) = \`n\` bit = t ).
out->write( |{ r }| ).
r = boolx( bit = big bool = NOT pair-n < 0 ).
out->write( |[{ r }]| ).
TRY.
    r = bit-set( big ).
  CATCH cx_sy_conversion_overflow.
    out->write( \`overflow\` ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "0040\nFFF0\n0001\n20\nequal\n0010\n[]\noverflow\n" });
});

test("SET BIT and GET BIT of variables, components and subfields, into targets of other types, and sy-subrc", () => {
  const result = run("clas", classrun(`TYPES BEGIN OF ty_pair.
  TYPES n TYPE i.
  TYPES x TYPE x LENGTH 2.
TYPES END OF ty_pair.
CONSTANTS c_pos TYPE i VALUE 4.
DATA pair TYPE ty_pair.
DATA s TYPE xstring.
DATA c TYPE c LENGTH 5 VALUE 'abcde'.
DATA o TYPE i VALUE 1.
DATA p TYPE p LENGTH 4 DECIMALS 1 VALUE '9.4'.
pair-x = 'A5A5'.
SET BIT c_pos OF pair-x.
out->write( |{ pair-x } { sy-subrc }| ).
SET BIT 1 OF pair-x+o(1) TO 0.
out->write( |{ pair-x } { sy-subrc }| ).
SET BIT p OF pair-x TO '0'.
out->write( |{ pair-x } { sy-subrc }| ).
SET BIT 17 OF pair-x TO 5.
out->write( |{ pair-x } { sy-subrc }| ).
SET BIT 1 OF s.
out->write( |[{ s }] { sy-subrc }| ).
GET BIT 3 OF pair-x INTO pair-n.
out->write( |{ pair-n } { sy-subrc }| ).
GET BIT c_pos OF pair-x+o INTO c+o(2).
out->write( |[{ c }] { sy-subrc }| ).
pair-n = 7.
GET BIT 99 OF pair-x INTO pair-n.
out->write( |{ pair-n } { sy-subrc }| ).`));
  assert.deepEqual(result, { stdout: "B5A5 0\nB525 0\nB525 0\nB525 4\n[] 4\n1 0\n[a0 de] 0\n0 4\n" });
});

test("SET BIT and GET BIT: the subfields before the conversions, the sources in the order written, then the target", () => {
  // a+o(1), s+q(1) and r+q(1) are beyond their fields, told apart by their offset and size
  const cases: [string, string][] = [
    ["SET BIT ns OF a+o(1).", "5 1 2"],
    ["SET BIT 1 OF a+o(1) TO ns.", "5 1 2"],
    ["SET BIT z OF a+o(1).", "5 1 2"],
    ["GET BIT ns OF a+o(1) INTO r.", "5 1 2"],
    ["GET BIT ns OF a INTO r+q(1).", "9 1 5"],
    ["GET BIT z OF a INTO r+q(1).", "9 1 5"],
    ["GET BIT 99 OF a INTO r+q(1).", "9 1 5"],
    ["GET BIT 1 OF a+o(1) INTO r+q(1).", "5 1 2"],
    ["SET BIT s+q(1) OF a+o(1).", "9 1 3"],
    ["SET BIT 1 OF a+o(1) TO s+q(1).", "9 1 3"],
    ["SET BIT z OF a TO s+q(1).", "9 1 3"],
    ["SET BIT s+q(1) OF a TO s+o(1).", "9 1 3"],
    ["GET BIT s+q(1) OF a INTO r+o(1).", "9 1 3"],
    ["GET BIT s+q(1) OF a+o(1) INTO r.", "9 1 3"],
  ];
  const result = rangeAttributes(`DATA a TYPE x LENGTH 2 VALUE 'FFFF'.
DATA s TYPE c LENGTH 3 VALUE '123'.
DATA r TYPE c LENGTH 5.
DATA ns TYPE string VALUE \`x\`.
DATA z TYPE i.
DATA o TYPE i VALUE 5.
DATA q TYPE i VALUE 9.`, cases.map(([statement]) => statement));
  assert.deepEqual(result, { stdout: cases.map(([, attributes]) => `${attributes}\n`).join("") });
});

test("SET BIT and GET BIT end the program with the runtime errors of the position and the value", () => {
  for (const [statement, error] of [
    ["SET BIT z OF a.", "BIT_OFFSET_NOT_POSITIVE"],
    ["SET BIT 1 OF a TO 2.", "BIT_NO_ZERO_OR_ONE"],
    ["GET BIT ns OF a INTO z.", "CONVT_NO_NUMBER"],
    ["SET BIT 1 OF a TO ns.", "CONVT_NO_NUMBER"],
  ]) {
    const result = run("clas", classrun(`DATA a TYPE x LENGTH 2 VALUE 'FFFF'.
DATA ns TYPE string VALUE \`x\`.
DATA z TYPE i.
${statement}
out->write( \`not reached\` ).`));
    assert.doesNotMatch(result.stdout ?? "", /not reached/, statement);
    assert.match(result.failed ?? "", new RegExp(error), statement);
  }
});

// The places of SHIFT, pos and the val of SET BIT and pos of GET BIT are numeric expression positions of type i
// (keyword documentation, "SHIFT", "SET BIT", "GET BIT"): a calculation or a function there is calculated with the i
// it is converted to, after the subfields, so a subfield out of range comes before an overflow of the calculation
test("a calculation or a function as the places of SHIFT and the position and value of SET BIT and GET BIT", () => {
  const result = run("clas", classrun(`DATA c TYPE c LENGTH 10 VALUE 'abcdefghij'.
DATA x TYPE x LENGTH 2 VALUE '0000'.
DATA n TYPE i VALUE 2.
DATA r TYPE i.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.25'.
DATA s TYPE string VALUE \`abc\`.
DATA big TYPE i VALUE 2000000000.
DATA o TYPE i VALUE 20.
DATA sc TYPE c LENGTH 4 VALUE '1234'.
SHIFT c BY n + 1 PLACES.
out->write( c ).
c = 'abcdefghij'.
SHIFT c BY strlen( s ) PLACES RIGHT CIRCULAR.
out->write( c ).
c = 'abcdefghij'.
SHIFT c BY p * 2 PLACES.
out->write( c ).
c = 'abcdefghij'.
SHIFT c BY find( val = s sub = \`c\` ) + 1 PLACES.
out->write( c ).
SET BIT n * 2 OF x.
SET BIT n + 3 OF x TO n - 1.
SET BIT 1 OF x TO p - '0.75'.
SET BIT p * 6 OF x.
SET BIT 9 OF x TO 3 / 2 - 1.
out->write( x ).
SET BIT n * 9 OF x.
out->write( |{ sy-subrc }| ).
GET BIT p * 4 OF x INTO r.
out->write( |{ r }| ).
GET BIT find( val = s sub = \`c\` ) OF x INTO r.
out->write( |{ r }| ).
TRY.
    SHIFT c BY big * 2 PLACES.
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
ENDTRY.
TRY.
    SET BIT big * 2 OF x TO sc+o(1).
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    GET BIT big * 2 OF x+o(1) INTO r.
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    SHIFT c+o(1) BY big * 2 PLACES.
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`range\` ).
ENDTRY.
TRY.
    SET BIT 1 OF x TO big * 2.
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "defghij\nhijabcdefg\ndefghij\ndefghij\n9980\n4\n1\n0\noverflow\nrange\nrange\nrange\noverflow\n",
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
  s = substring_after( val = s pcre = \`a\` ).
  FIND REGEX \`a\` IN s.
  REPLACE \`a\` WITH \`b\` INTO s.
  IF contains( val = s pcre = \`a\` ).
  ENDIF.`);
  assert.equal(result.stdout, undefined);
  const refused = result.refused ?? "";
  assert.match(refused, /:7:\d+: find\( val = s pcre = `a` \): the parameter pcre is not compiled yet/);
  assert.match(refused, /:8:\d+: replace\( val = s sub = s off = 1 with = s \): sub together with off or len is not compiled/);
  assert.match(refused, /:10:\d+: substring_after\( val = s pcre = `a` \): the parameter pcre is not compiled yet/);
  assert.match(refused, /:11:\d+: FIND REGEX `a` IN s\.: FIND with REGEX is not compiled yet/);
  assert.match(refused, /:12:\d+: REPLACE `a` WITH `b` INTO s\.: REPLACE with INTO is not compiled yet/);
  assert.match(refused, /:13:\d+: contains\( val = s pcre = `a` \): the parameter pcre is not compiled yet/);
});

test("utclong_add( ), utclong_diff( ) and utclong_current( ): every kind of argument, nested, in moves, comparisons and templates", () => {
  const result = run("clas", probe(`TYPES BEGIN OF ty_pair.
  TYPES u TYPE utclong.
  TYPES n TYPE int8.
TYPES END OF ty_pair.
CONSTANTS c_days TYPE i VALUE 2.
DATA pair TYPE ty_pair.
DATA u TYPE utclong.
DATA w TYPE utclong.
DATA d TYPE decfloat34.
DATA k TYPE i.
DATA p TYPE p LENGTH 8 DECIMALS 2.
DATA t TYPE string.
DATA c TYPE c LENGTH 4 VALUE '0002'.
DATA hs TYPE string VALUE \`2024-02-29 12:00:00\`.
u = utclong_add( val = u days = c_days hours = c+2(2) ).
out->write( |{ u }| ).
w = utclong_add( seconds = '0.5' val = u minutes = -60 ).
out->write( |{ w }| ).
d = utclong_diff( high = w low = u ).
p = d.
out->write( |{ d } { p }| ).
k = utclong_diff( high = utclong_add( val = u days = 1 + c_days * 2 ) low = u ).
out->write( |{ k }| ).
pair-n = 3.
pair-u = utclong_add( val = utclong_add( val = u hours = 24 ) minutes = pair-n ).
out->write( |{ pair-u } { utclong_diff( high = pair-u low = u ) }| ).
IF utclong_diff( high = w low = u ) < 0 AND utclong_current( ) > pair-u.
  out->write( \`ordered\` ).
ENDIF.
u = hs.
w = utclong_add( val = u hours = t days = strlen( m( EXPORTING v = \`5\` CHANGING c = t ) ) ).
out->write( |{ w }| ).`));
  assert.deepEqual(result, {
    stdout: "0001-01-03 02:00:00.0000000\n0001-01-03 01:00:00.5000000\n-3599.5 -3599.50\n432000\n"
      + "0001-01-04 02:03:00.0000000 86580\nordered\n2024-03-01 17:00:00.0000000\n",
  });
});

test("utclong_add( ): the steps in the order days, hours, minutes, seconds, and the exceptions", () => {
  const result = run("clas", classrun(`DATA u TYPE utclong.
DATA w TYPE utclong.
DATA hs TYPE string VALUE \`9999-12-30 23:59:59.5\`.
DATA x TYPE string VALUE \`x\`.
DATA k TYPE i VALUE 1.
u = hs.
w = utclong_add( val = u seconds = -1 days = k ).
out->write( |{ w }| ).
w = utclong_add( val = u seconds = '-0.5' days = k ).
out->write( |{ w }| ).
TRY.
    w = utclong_add( val = u minutes = -2880 days = k + 1 ).
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
ENDTRY.
TRY.
    w = utclong_add( val = u minutes = x days = 2 ).
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow first\` ).
  CATCH cx_sy_conversion_no_number.
    out->write( \`no number\` ).
ENDTRY.
TRY.
    w = utclong_add( val = u hours = x seconds = '1E40' ).
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
  CATCH cx_sy_conversion_no_number.
    out->write( \`no number first\` ).
ENDTRY.
out->write( |{ w }| ).`));
  assert.deepEqual(result, {
    stdout: "9999-12-31 23:59:58.5000000\n9999-12-31 23:59:59.9999999\noverflow\noverflow first\nno number first\n"
      + "9999-12-31 23:59:59.9999999\n",
  });
});

// minutes and seconds are numeric expression positions of type int8 and decfloat34 (keyword documentation,
// "utclong_add"): a calculation there is calculated in int8 or decfloat34, so 60 * 50000000 minutes do not overflow
// and 1 / 3 seconds keep their fraction, rounded to seven decimals
test("utclong_add( ): a calculation as minutes is calculated as int8, as seconds as decfloat34", () => {
  const result = run("clas", classrun(`DATA u TYPE utclong.
DATA w TYPE utclong.
DATA k TYPE i VALUE 60.
DATA one TYPE i VALUE 1.
DATA p TYPE p LENGTH 8 DECIMALS 2 VALUE '1.25'.
DATA hs TYPE string VALUE \`2024-02-29 12:00:00\`.
u = hs.
w = utclong_add( val = u minutes = k * 50000000 ).
out->write( |{ w }| ).
w = utclong_add( val = u seconds = one / 3 ).
out->write( |{ w }| ).
w = utclong_add( val = u seconds = one / 4 + p * 2 minutes = - k * 24 ).
out->write( |{ w }| ).
w = utclong_add( val = u seconds = 2 / 3 * 3 ).
out->write( |{ w }| ).
w = utclong_add( val = u minutes = 7 / 2 ).
out->write( |{ w }| ).
TRY.
    w = utclong_add( val = u minutes = k * 50000000 * 1000 ).
    out->write( |{ w }| ).
  CATCH cx_sy_arithmetic_overflow.
    out->write( \`overflow\` ).
ENDTRY.`));
  assert.deepEqual(result, {
    stdout: "7728-02-19 20:00:00.0000000\n2024-02-29 12:00:00.3333333\n2024-02-28 12:00:02.7500000\n"
      + "2024-02-29 12:00:02.0000000\n2024-02-29 12:04:00.0000000\noverflow\n",
  });
});

test("the search, count and distance functions and utclong_diff( ) as operands of a calculation", () => {
  const result = run("prog", `REPORT zprobe.
DATA s TYPE string VALUE \`abcb\`.
DATA i TYPE i.
DATA p TYPE p LENGTH 8 DECIMALS 2.
DATA f TYPE f.
DATA d TYPE decfloat34.
DATA r TYPE string.
DATA t1 TYPE utclong VALUE '2024-01-01 00:00:00'.
DATA t2 TYPE utclong VALUE '2024-01-01 00:01:30.5'.

START-OF-SELECTION.
  i = find( val = s sub = 'b' ) + 1.
  r = i.
  WRITE / r.
  i = count( val = s sub = 'b' ) * 2 + strlen( s ).
  r = i.
  WRITE / r.
  i = - find( val = s sub = \`c\` ) * 3.
  r = i.
  WRITE / r.
  i = abs( find( val = s sub = \`z\` ) ) + count_any_of( val = s sub = \`ab\` ).
  r = i.
  WRITE / r.
  i = 7 DIV ( find_any_not_of( val = s sub = \`a\` ) + 1 ).
  r = i.
  WRITE / r.
  i = find_end( val = s sub = \`bc\` ) ** 2 - distance( val1 = s val2 = \`abc\` ).
  r = i.
  WRITE / r.
  i = ipow( base = find( val = s sub = \`c\` ) exp = count( val = s sub = \`b\` ) + 1 ).
  r = i.
  WRITE / r.
  f = sqrt( distance( val1 = s val2 = \`xyz\` ) * 4 ).
  r = |{ f NUMBER = RAW }|.
  WRITE / r.
  d = utclong_diff( high = t2 low = t1 ) * 2.
  r = d.
  WRITE / r.
  p = utclong_diff( high = t2 low = t1 ) / 7.
  r = p.
  WRITE / r.
  i = 1.
  i += count( val = s sub = \`b\` ).
  r = i.
  WRITE / r.`);
  assert.deepEqual(result, { stdout: "2\n8\n6-\n4\n3\n8\n8\n4\n181.0\n12.93\n3\n" });
});

test("built-in functions in calculations of conditions, loops, templates and arguments", () => {
  const result = run("clas", classrun(`DATA s TYPE string VALUE \`aaaa\`.
DATA i TYPE i.
WHILE count( val = s sub = \`a\` ) * 2 > 2.
  s = s+1.
  out->write( s ).
ENDWHILE.
IF find( val = \`abcb\` sub = \`b\` off = 2 ) - 1 = 2.
  out->write( \`compared\` ).
ENDIF.
DO find( val = \`abc\` sub = \`c\` ) + 1 TIMES.
  out->write( \`do\` ).
ENDDO.
CASE find( val = s sub = \`a\` ) + 1.
  WHEN 1.
    out->write( \`case\` ).
ENDCASE.
out->write( |{ find( val = s sub = \`a\` ) + 5 }/{ strlen( s ) + count( val = s sub = \`a\` ) }| ).
out->write( substring( val = \`abcb\` off = find( val = \`abcb\` sub = \`b\` ) + 1 len = 2 ) ).
TRY.
    i = find( val = s sub = \`a\` off = 9 ) + 1.
  CATCH cx_sy_range_out_of_bounds.
    out->write( \`off beyond the text\` ).
ENDTRY.`));
  assert.deepEqual(result, { stdout: "aaa\naa\na\ncompared\ndo\ndo\ndo\ncase\n5/2\ncb\noff beyond the text\n" });
});

// A string expression is an operand of an arithmetic expression only as the argument of a description function, per
// the ABAP keyword documentation: |12| + 1 and abs( |12| ) are invalid code, strlen( |abc| ) + 1 is valid.
test("a template as the argument of a description function in a calculation", () => {
  const result = run("prog", `REPORT zprobe.
DATA i TYPE i.
DATA r TYPE string.
DATA s TYPE string VALUE \`12\`.

START-OF-SELECTION.
  i = strlen( |abc| ) + 1.
  r = i.
  WRITE / r.
  i = numofchar( |a{ s }  | ) * 2.
  r = i.
  WRITE / r.
  i = abs( strlen( |{ s }{ s }| ) - 9 ).
  r = i.
  WRITE / r.
  DO strlen( |ab| ) + 1 TIMES.
    WRITE / |do|.
  ENDDO.
  IF xstrlen( CONV xstring( |AB| ) ) + 1 = 2.
    WRITE / |x|.
  ENDIF.`);
  assert.deepEqual(result, { stdout: "4\n6\n5\ndo\ndo\ndo\nx\n" });
});
