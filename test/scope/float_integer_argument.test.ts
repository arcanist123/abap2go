import { test } from "node:test";
import * as assert from "node:assert/strict";
import { syntaxCheck } from "../harness";

// An operand of type f, decfloat16 or decfloat34 where ABAP expects an integer is refused as out of scope: abap2go
// wants the conversion written, CONV i( ... ) (docs/aot_for_abap.md, "Integer operands"). An operand of a generic
// type keeps the documented conversion.

const decl = [
  "CLASS lcl DEFINITION.",
  "  PUBLIC SECTION.",
  "    CLASS-METHODS get_f RETURNING VALUE(r) TYPE f.",
  "    CLASS-METHODS get_i RETURNING VALUE(r) TYPE i.",
  "ENDCLASS.",
  "CLASS lcl IMPLEMENTATION.",
  "  METHOD get_f.",
  "  ENDMETHOD.",
  "  METHOD get_i.",
  "  ENDMETHOD.",
  "ENDCLASS.",
  "DATA c TYPE c LENGTH 10.",
  "DATA s TYPE string.",
  "DATA x TYPE xstring.",
  "DATA i TYPE i.",
  "DATA i8 TYPE int8.",
  "DATA p TYPE p LENGTH 8 DECIMALS 2.",
  "DATA n TYPE n LENGTH 4.",
  "DATA f TYPE f.",
  "DATA d16 TYPE decfloat16.",
  "DATA d34 TYPE decfloat34.",
  "DATA ts TYPE utclong.",
  "DATA: BEGIN OF st,",
  "        f TYPE f,",
  "        i TYPE i,",
  "      END OF st.",
  "CONSTANTS cf TYPE f VALUE 2.",
  "FIELD-SYMBOLS <any> TYPE any.",
  "FIELD-SYMBOLS <num> TYPE numeric.",
  "FIELD-SYMBOLS <f> TYPE f.",
  "START-OF-SELECTION.",
].join("\n") + "\n";

const report = (statement: string) => `REPORT zp.\n${decl}${statement}\n`;

const refused: string[] = [
  "i = find( val = s sub = `a` off = f ).",
  "i = find( val = s sub = `a` len = d16 ).",
  "i = find( val = s sub = `a` occ = d34 ).",
  "i = find_end( val = s sub = `a` occ = f ).",
  "i = count( val = s sub = `a` off = f ).",
  "IF contains( val = s sub = `a` len = f ). ENDIF.",
  "s = substring( val = s off = f ).",
  "s = substring( val = s len = st-f ).",
  "s = substring_after( val = s sub = `a` occ = f ).",
  "s = segment( val = s index = f ).",
  "s = shift_left( val = s places = f ).",
  "s = shift_right( val = s circular = d34 ).",
  "s = repeat( val = s occ = f ).",
  "s = replace( val = s sub = `a` with = `b` occ = f ).",
  "s = insert( val = s sub = `a` off = f ).",
  "s = to_mixed( val = s min = f ).",
  "s = from_mixed( val = s min = d16 ).",
  "i = distance( val1 = s val2 = s max = f ).",
  "x = bit-set( f ).",
  "x = boolx( bool = i = 1 bit = f ).",
  "ts = utclong_add( val = ts days = f ).",
  "ts = utclong_add( val = ts minutes = d34 ).",
  "i = ipow( base = 2 exp = f ).",
  "d34 = round( val = d34 dec = f ).",
  "d34 = rescale( val = d34 prec = d34 ).",
  "d34 = round( val = d34 dec = 2 mode = f ).",
  "SHIFT c BY f PLACES.",
  "FIND `a` IN SECTION OFFSET f OF s.",
  "FIND `a` IN SECTION LENGTH d34 OF s.",
  "REPLACE SECTION OFFSET f OF s WITH `b`.",
  "SET BIT f OF x.",
  "SET BIT 1 OF x TO f.",
  "GET BIT f OF x INTO i.",
  "DO f TIMES. ENDDO.",
  "i = c+f(1).",
  "i = c+1(f).",
  "c+cf(1) = `a`.",
  "s = substring( val = s off = <f> ).",
  // calculations, functions and method calls by their type
  "s = substring( val = s off = f + 1 ).",
  "s = substring( val = s off = i + d16 ).",
  "s = substring( val = s off = ( f ) ).",
  "s = substring( val = s off = i ** 2 ).",
  "s = substring( val = s off = abs( f ) ).",
  "s = substring( val = s off = sqrt( i ) ).",
  "s = substring( val = s off = trunc( d34 ) ).",
  "s = substring( val = s off = nmax( val1 = i val2 = f ) ).",
  "s = substring( val = s off = round( val = p dec = 0 ) ).",
  "s = substring( val = s off = CONV f( i ) ).",
  "s = substring( val = s off = lcl=>get_f( ) ).",
  "DO abs( f ) TIMES. ENDDO.",
];
for (const statement of refused) {
  test(`float integer argument refused: ${statement}`, () => {
    const findings = syntaxCheck("prog", report(statement));
    assert.equal(findings.length, 1, findings.join("\n"));
    assert.match(findings[0], /\[float_integer_argument\]$/);
  });
}

const accepted: string[] = [
  "i = find( val = s sub = `a` off = i ).",
  "i = find( val = s sub = `a` off = i8 len = p occ = n ).",
  "i = find( val = s sub = `a` off = c ).",
  "i = find( val = s sub = `a` off = CONV i( f ) ).",
  "i = find( val = s sub = `a` off = CONV #( f ) ).",
  "i = find( val = s sub = `a` off = strlen( s ) ).",
  "i = find( val = s sub = `a` off = st-i ).",
  "i = find( val = s sub = `a` off = <any> ).",
  "i = find( val = s sub = `a` off = <num> ).",
  "i = find( val = s sub = `a` off = lcl=>get_i( ) ).",
  "i = find( val = s sub = `a` off = i + p ).",
  "i = find( val = s sub = `a` off = trunc( p ) ).",
  "i = find( val = s sub = `a` off = strlen( |{ f }| ) ).",
  // the other arguments are no integer positions
  "f = abs( f ).",
  "i = ipow( base = f exp = 2 ).",
  "d34 = round( val = f dec = 2 ).",
  "s = substring( val = |{ f }| off = 1 ).",
  "ts = utclong_add( val = ts seconds = d34 ).",
  "x = bit-set( i ).",
  "SHIFT c BY i PLACES.",
  "DO i TIMES. ENDDO.",
  "DO 3 TIMES. ENDDO.",
  "i = c+i(1).",
  "FIND `a` IN s MATCH OFFSET i.",
];
for (const statement of accepted) {
  test(`float integer argument accepted: ${statement}`, () => {
    const findings = syntaxCheck("prog", report(statement));
    assert.deepEqual(findings, []);
  });
}
