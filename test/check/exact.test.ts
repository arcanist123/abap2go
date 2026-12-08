import { test } from "node:test";
import * as assert from "node:assert/strict";
import { syntaxCheck } from "../harness";

// The lossless calculation, per the ABAP keyword documentation ("arith_exp - Lossless Calculations" and "COMPUTE"):
// EXACT type( arith_exp ) and COMPUTE EXACT lhs = rhs take a simplified arithmetic expression, only +, -, * and /,
// only the functions abs, sign, ceil, floor, trunc, frac, round and rescale (and, beyond the documentation's list,
// nmax and nmin), no operand of type f, x or xstring, and no type f. COMPUTE EXACT is a lossless calculation also of
// a single operand; EXACT of a data object or of a function that is not numeric is the lossless assignment, which the
// rules leave alone. COMPUTE takes no inline declaration.

const DECL = ["REPORT zprobe.", "DATA x TYPE i.", "DATA f TYPE f.", "DATA s TYPE string.",
  "DATA p TYPE p LENGTH 8 DECIMALS 2.", "DATA h TYPE x LENGTH 2."];

const SIMPLIFIED = "a lossless calculation takes only the operators +, -, *, / and the functions abs, sign, ceil, "
  + "floor, trunc, frac, round, rescale, nmax and nmin [lossless_calculation]";
const NO_TYPE = "a lossless calculation takes no operand of type f, x or xstring, and has no type f [lossless_calculation]";

const invalid: [string, string][] = [
  ["x = EXACT #( 2 ** 2 ).", SIMPLIFIED],
  ["x = EXACT #( x DIV 2 ).", SIMPLIFIED],
  ["x = EXACT #( x MOD 2 ).", SIMPLIFIED],
  ["x = EXACT #( sqrt( 4 ) ).", SIMPLIFIED],
  ["x = EXACT #( strlen( s ) ).", SIMPLIFIED],
  ["x = EXACT #( strlen( s ) + 1 ).", SIMPLIFIED],
  ["x = EXACT #( x + strlen( s ) ).", SIMPLIFIED],
  ["x = EXACT #( abs( x ) + ipow( base = x exp = 2 ) ).", SIMPLIFIED],
  ["x = EXACT #( nmax( val1 = x val2 = f ) ).", NO_TYPE],
  ["x = EXACT i( sqrt( x ) ).", SIMPLIFIED],
  ["x = EXACT #( CONV i( f ) + 1 ).", SIMPLIFIED],
  ["x = EXACT i( f + 1 ).", NO_TYPE],
  ["x = EXACT #( abs( f ) ).", NO_TYPE],
  ["x = EXACT #( h + 1 ).", NO_TYPE],
  ["f = EXACT #( x + 1 ).", NO_TYPE],
  ["f = EXACT f( x + 1 ).", NO_TYPE],
  ["COMPUTE EXACT x = x DIV 2.", SIMPLIFIED],
  ["COMPUTE EXACT x = strlen( s ).", SIMPLIFIED],
  ["COMPUTE EXACT x = to_upper( s ).", SIMPLIFIED],
  ["COMPUTE EXACT x = CONV i( f ).", SIMPLIFIED],
  ["COMPUTE EXACT x = f.", NO_TYPE],
  ["COMPUTE EXACT x = - f.", NO_TYPE],
  ["COMPUTE EXACT f = 1.", NO_TYPE],
  ["COMPUTE DATA(z) = 3.", "COMPUTE takes no inline declaration [compute_inline]"],
];

test("a lossless calculation that is not simplified, and COMPUTE with an inline declaration", () => {
  for (const [statement, message] of invalid) {
    const findings = syntaxCheck("prog", [...DECL, statement].join("\n"));
    assert.deepEqual(findings.map(f => f.replace(/^\d+:\d+: /, "")), [message], statement);
  }
});

const valid = [
  "x = EXACT #( f ).",
  "f = EXACT #( x ).",
  "s = EXACT #( to_upper( s ) ).",
  "x = EXACT #( abs( x ) ).",
  "x = EXACT #( - x ).",
  "x = EXACT #( round( val = p dec = 1 ) ).",
  "x = EXACT #( frac( p ) + rescale( val = p dec = 1 ) ).",
  "x = EXACT #( nmax( val1 = x val2 = 2 ) ).",
  "x = EXACT i( nmin( val1 = x / 3 val2 = p ) + 1 ).",
  "COMPUTE EXACT x = nmax( val1 = x val2 = p ).",
  "COMPUTE EXACT x = - x.",
  "COMPUTE EXACT x = ( x + 1 ) * 2.",
  "COMPUTE EXACT p = x / 3.",
  "COMPUTE EXACT x = `12`.",
  "COMPUTE x = f.",
  "COMPUTE x = 1 + 2.",
];

test("lossless calculations and assignments that are valid", () => {
  assert.deepEqual(syntaxCheck("prog", [...DECL, ...valid].join("\n")), []);
});
