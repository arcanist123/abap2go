import * as assert from "node:assert/strict";
import { Cell, CellRun, Table } from "./runner";
import { abapType, assign, constructorTypes, declare, operand, rename } from "./values";
import { CellTypes, cellFileTypes, table } from "./types";

// What the cells of each rule table are in ABAP. The header of a table explains its columns.

const unbracket = (s: string) => s.replace(/^\[/, "").replace(/\]$/, "");

/** type[value] as its parts, the value undefined without brackets. */
function typed(column: string): { type: string; value: string | undefined } {
  const m = /^([^[]*)\[(.*)\]$/.exec(column);
  return m === null ? { type: column, value: undefined } : { type: m[1], value: m[2] };
}

/** The value of a data object of type c in a run. */
const text = (run: CellRun, name: string) => unbracket(run.value(name));

/** r is 'T' when the condition holds and 'F' when it does not. */
const holds = (condition: string, r: string) => [`IF ${condition}.`, `  ${r} = 'T'.`, "ELSE.", `  ${r} = 'F'.`, "ENDIF."];

/**
 * The declaration of the ranges table variable, its low and high of the type low, and the statements that append its
 * rows, written as comparison_in.tsv writes them: sign|option|low|high, separated by ";", [] for none; an empty low or
 * high is the initial value, the others are set as operands are.
 */
function rangesTable(variable: string, low: string, rows: string): string[] {
  const row = `${variable}_w`;
  const setup = [`TYPES ${variable}_l TYPE ${abapType(low)}.`, `DATA ${variable} TYPE RANGE OF ${variable}_l.`,
    `DATA ${row} LIKE LINE OF ${variable}.`];
  const text = rows.replace(/^\[/, "").replace(/\]$/, "");
  if (text === "") {
    return setup;
  }
  text.split(";").forEach((part, k) => {
    const [sign, option, lowValue, highValue] = part.split("|");
    assert.ok(highValue !== undefined, `row ${part}`);
    setup.push(`CLEAR ${row}.`, `${row}-sign = \`${sign}\`.`, `${row}-option = \`${option}\`.`);
    for (const [component, value] of [["low", lowValue], ["high", highValue]]) {
      if (value !== "") {
        const v = `${variable}_${component[0]}${k}`;
        setup.push(...operand(v, low, value), `${row}-${component} = ${v}.`);
      }
    }
    setup.push(`APPEND ${row} TO ${variable}.`);
  });
  return setup;
}

// source type, source value, target type[start value], expected
const conversion: Table = {
  columns: 4,
  expected: 1,
  cell([source, value, target], want, n): Cell {
    const a = `a_${n}`;
    const r = `r_${n}`;
    const { type, value: start } = typed(target);
    const setup = operand(a, source, unbracket(value));
    setup.push(declare(r, type));
    if (start !== undefined) {
      // as a move from a string sets it, a text field too
      setup.push(`DATA hr_${n} TYPE string.`, `hr_${n} = \`${start}\`.`, `${r} = hr_${n}.`);
    }
    return {
      setup,
      tested: [`${r} = ${a}.`],
      // with static types a conversion that is not supported is a syntax error
      want: want.startsWith("EXC:CX_SY_CONVERSION_NOT_SUPPORTED") ? "SYNTAX" : undefined,
      outcome: run => run.end === "" ? run.value(r) : start !== undefined ? `${run.end},${run.value(r)}` : run.end,
    };
  },
};

/** Why a cell of EXACT that is a syntax error with static types is not run. */
const INVALID_EXACT = "EXACT between these static types is a syntax error: invalid ABAP, undefined (docs/aot_for_abap.md)";

/**
 * Whether `EXACT` between operands of these types is a syntax error with static types: the pairs that raise
 * CX_SY_CONVERSION_EXACT_NOT_SUP with a generic operand, and a utclong into a c too short for any time stamp, which
 * raises CX_SY_CONVERSION_DATA_LOSS then (docs/spec/exact.md). With the static types of the cells that is invalid
 * ABAP, which abap2go does not check: its result is undefined (docs/aot_for_abap.md, "Valid input is assumed").
 */
function exactRefused(source: string, target: string, want: string): boolean {
  const c = /^c(\d+)$/.exec(target);
  return want.startsWith("EXC:CX_SY_CONVERSION_EXACT_NOT_SUP") || source === "utclong" && c !== null && +c[1] < 27;
}

/** The value of a p of type pL.D holding these digits, in the notation of conversion.tsv: 0.0, -0.1, 1234.5. */
function packedText(type: string, digits: string, negative: boolean): string {
  const m = /^p\d+\.(\d+)$/.exec(type);
  assert.ok(m !== null, `the type ${type} of packed bytes`);
  const decimals = +m[1];
  const whole = digits.slice(0, digits.length - decimals).replace(/^0+(?=\d)/, "") || "0";
  const text = decimals === 0 ? whole : `${whole}.${digits.slice(digits.length - decimals)}`;
  return negative ? `-${text}` : text;
}

// source type, source value, target type[start value], expected: the cells of conversion.tsv under EXACT
const exact: Table = {
  columns: 4,
  expected: 1,
  cell([source, value, target], want, n): Cell {
    if (value.startsWith("[@x")) {
      // Bytes that are no valid packed number, or a negative zero, only casting or overlaying bytes writes into a p:
      // outside the milestone (docs/spec/storage.md).
      const hex = value.slice(3, -1);
      const digits = hex.slice(0, -1);
      const sign = hex.slice(-1);
      if (!/^[0-9]*$/.test(digits) || !/^[A-F]$/.test(sign) || /^0*$/.test(digits) && (sign === "B" || sign === "D")) {
        return { notRun: "a p field with invalid contents or a negative zero, outside the milestone" };
      }
      // A declaration writes the sign C or D; another sign code holds the same value as the cell with C or D does
      if (sign !== "C" && sign !== "D") {
        return { notRun: "a p field with a sign code no declaration writes, the same value as with C or D" };
      }
      value = `[${packedText(source, digits, sign === "D")}]`;
    }
    const a = `a_${n}`;
    const r = `r_${n}`;
    const { type, value: start } = typed(target);
    if (exactRefused(source, type, want)) {
      return { notRun: INVALID_EXACT };
    }
    const setup = operand(a, source, unbracket(value));
    setup.push(declare(r, type));
    if (start !== undefined) {
      setup.push(`DATA hr_${n} TYPE string.`, `hr_${n} = \`${start}\`.`, `${r} = hr_${n}.`);
    }
    return {
      setup,
      tested: [`${r} = EXACT #( ${a} ).`],
      outcome: run => run.end === "" ? run.value(r) : start !== undefined ? `${run.end},${run.value(r)}` : run.end,
    };
  },
};

// source type, target type, OK or the syntax check's verdict on `EXACT` between them: a statement the syntax check
// accepts compiles, and runs to its end or raises an exception of EXACT, which the initial value of the source may
// well do (an initial c is no hexadecimal number)
const exactSyntax: Table = {
  columns: 3,
  expected: 1,
  cell([source, target], want, n): Cell {
    if (want === "SYNTAX:NOT_COMPATIBLE") {
      return { notRun: INVALID_EXACT };
    }
    const a = `a_${n}`;
    const r = `r_${n}`;
    return {
      setup: [declare(a, source), declare(r, target)],
      tested: [`${r} = EXACT #( ${a} ).`],
      want: "OK",
      outcome: run => run.end === "" || run.end.startsWith("EXC:") ? "OK" : run.end,
    };
  },
};

/** The statements on a result field that name it themselves: the assignment operators and their siblings. */
const ASSIGNMENT_OPERATOR = /^(?:r )?([-+*/]= .*)$/;
const ARITHMETIC_STATEMENT = /^(ADD|SUBTRACT|MULTIPLY|DIVIDE)\b/;
/** The floating point functions without a decfloat34 form. */
const BINARY_ONLY_FUNCTION = /\b(?:sin|cos|tan|asin|acos|atan|sinh|cosh|tanh)\( /;

// target, expression or statement, operands a, b and c, expected
const calculation: Table = {
  columns: 6,
  expected: 1,
  cell(cols, want, n): Cell {
    const [target, expression] = cols;
    if (want === "SYNTAX" && expression.startsWith("EXACT ")) {
      // an f in the expression or as the type (docs/spec/calculation.md, "EXACT"), which abap2go does not check
      return { notRun: "EXACT of a calculation with an f is a syntax error: invalid ABAP, undefined (docs/aot_for_abap.md)" };
    }
    if (want === "SYNTAX" && BINARY_ONLY_FUNCTION.test(expression)) {
      // in a calculation of type decfloat34 by the static types (docs/spec/calculation.md, "Functions")
      return { notRun: "a trigonometric or hyperbolic function in decfloat34 is a syntax error: invalid ABAP, undefined (docs/aot_for_abap.md)" };
    }
    const r = `r_${n}`;
    const setup: string[] = [];
    const names: string[] = [];
    for (const [k, name] of ["a", "b", "c"].entries()) {
      const column = cols[2 + k];
      if (column === "-") {
        continue;
      }
      if (column.startsWith("<")) {
        return { notRun: "a field symbol of a generic type, outside milestone 1 (field symbols)" };
      }
      const { type, value } = typed(column);
      setup.push(...operand(`${name}_${n}`, type, type === "utclong" ? "" : value!));
      names.push(name);
    }
    const constructed = constructorTypes(expression, n);
    setup.push(...constructed.types);
    const source = rename(constructed.text, names, n);

    if (target === "DATA") {
      return {
        setup,
        tested: [`DATA(${r}) = ${source}.`],
        outcome: run => run.end === "" ? `${run.type(r)}:${run.value(r)}`
          : want.startsWith("EXC:") ? run.end : `${run.type(r)}:${run.end}`,
      };
    }
    const { type, value: start } = typed(target);
    setup.push(declare(r, type));
    if (start !== undefined) {
      setup.push(...assign(r, type, start));
    }
    const operator = ASSIGNMENT_OPERATOR.exec(source);
    const statement = operator !== null ? `${r} ${operator[1]}.`
      : ARITHMETIC_STATEMENT.test(source) ? `${source.replace(/\b(result|r)\b/, r)}.`
        : `${r} = ${source}.`;
    return {
      setup,
      tested: [statement],
      outcome: run => run.end === "" ? run.value(r)
        : start !== undefined && want.includes(",") ? `${run.end},${run.value(r)}` : run.end,
    };
  },
};

/** What each three operators give for the three results of a comparison. */
const OPERATORS = [
  { operators: ["<", "=", ">"], results: { TFF: "<", FTF: "=", FFT: ">" } as Record<string, string> },
  { operators: ["<=", "<>", ">="], results: { TTF: "<", TFT: "=", FTT: ">" } as Record<string, string> },
];

// type of a, value of a, type of b, value of b, expected
const comparison: Table = {
  columns: 5,
  expected: 1,
  cell([typeA, valueA, typeB, valueB], want, n): Cell {
    if (typeA === "f" && typeB === "f" && `${valueA}${valueB}`.includes("NaN")) {
      return { notRun: "a static f pair with a NaN, which differs by design and is in special_comparison_expr.tsv" };
    }
    const a = operand(`a_${n}`, typeA, unbracket(valueA));
    const b = operand(`b_${n}`, typeB, unbracket(valueB));
    // the six operators agree with the result: a cell evaluates three of them, every other cell the others
    const { operators, results } = OPERATORS[n % 2];
    const flags = operators.map((_, k) => `x${k}_${n}`);
    return {
      setup: [...a, ...b, ...flags.map(x => `DATA ${x} TYPE c LENGTH 1.`)],
      tested: operators.flatMap((op, k) => [`IF a_${n} ${op} b_${n}.`, `  ${flags[k]} = 'T'.`, "ENDIF."]),
      // with static types a pair without a comparison type is a syntax error
      want: want === "DUMP:COMPARE_NOT_SUPPORTED" ? "SYNTAX" : undefined,
      outcome: run => {
        if (run.end !== "") {
          return run.end;
        }
        const pattern = flags.map(x => text(run, x) === "T" ? "T" : "F").join("");
        return results[pattern] ?? `${operators.join(" ")} give ${pattern}`;
      },
    };
  },
};

// logical expression or statement, operands name=type[value], expected
const expressions: Table = {
  columns: 3,
  expected: 1,
  cell([expression, operandColumn], want, n): Cell {
    const words = expression.split(/\s+/);
    if (want === "SYNTAX" && words.includes("IN")) {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (want === "SYNTAX" && words.some(w => STRING_OPERATORS.has(w))) {
      return { notRun: INVALID_OPERANDS };
    }
    const setup: string[] = [];
    const names: string[] = [];
    if (operandColumn !== "-") {
      // a ranges table is range(low)[rows], its rows as in comparison_in.tsv
      const operands = [...operandColumn.matchAll(/(\w+)=(range\([\w.]+\)|[\w.]+)\[([^\]]*)\]/g)];
      assert.equal(operands.map(m => m[0]).join(" "), operandColumn, `operands ${operandColumn}`);
      for (const [, name, type, value] of operands) {
        const low = /^range\(([\w.]+)\)$/.exec(type)?.[1];
        setup.push(...low !== undefined ? rangesTable(`${name}_${n}`, low, value) : operand(`${name}_${n}`, type, value));
        names.push(name);
      }
    }
    // the result, named apart from an operand r
    const r = names.includes("r") ? `res_${n}` : `r_${n}`;
    const source = (s: string) => {
      const constructed = constructorTypes(s, n);
      setup.push(...constructed.types);
      return rename(constructed.text, names, n);
    };
    const flag = (run: CellRun) => run.end || text(run, r);
    let m: RegExpExecArray | null;
    if ((m = /^DO (.*) TIMES\.$/.exec(expression)) !== null) {
      const times = source(m[1]);
      setup.push(declare(r, "i"));
      return { setup, tested: [`DO ${times} TIMES.`, `  ${r} = sy-index.`, "ENDDO."], outcome: run => run.end || `passes:${run.value(r)}` };
    }
    if ((m = /^CASE (.*)\. WHEN (.*)\.$/.exec(expression)) !== null) {
      const [compared, value] = [source(m[1]), source(m[2])];
      setup.push(declare(r, "c1"));
      return {
        setup,
        tested: [`CASE ${compared}.`, `  WHEN ${value}.`, `    ${r} = 'T'.`, "  WHEN OTHERS.", `    ${r} = 'F'.`, "ENDCASE."],
        outcome: flag,
      };
    }
    if ((m = /^r = (\S+)\. \(c TYPE c LENGTH 5 VALUE 'abcde'\)$/.exec(expression)) !== null) {
      names.push("c");
      const subfield = source(m[1]);
      setup.push(`DATA c_${n} TYPE c LENGTH 5 VALUE 'abcde'.`, declare(r, "string"));
      return { setup, tested: [`${r} = ${subfield}.`], outcome: run => run.end || run.value(r) };
    }
    const condition = source(expression);
    setup.push(declare(r, "c1"));
    return { setup, tested: holds(condition, r), outcome: flag };
  },
};

/** The string, byte and bit operators. */
const STRING_OPERATORS = new Set(["CO", "CN", "CA", "NA", "CS", "NS", "CP", "NP", "BYTE-CO", "BYTE-CN", "BYTE-CA",
  "BYTE-NA", "BYTE-CS", "BYTE-NS", "O", "Z", "M"]);

/**
 * A string, byte or bit operator with an operand of a type it does not work on: a syntax error with static types, which
 * abaplint does not report for every operator, and invalid ABAP is undefined (docs/aot_for_abap.md, "Valid input is
 * assumed").
 */
const INVALID_OPERANDS = "an operand of a type the operator does not work on: invalid ABAP, undefined (docs/aot_for_abap.md)";

// operator, type of a, value of a, type of b, value of b, expected, expected sy-fdpos
const predicates: Table = {
  columns: 7,
  expected: 2,
  cell([operator, typeA, valueA, typeB, valueB, , fdpos], want, n): Cell {
    // with static types the cells that end the program on the generic path are syntax errors
    if (want.startsWith("DUMP:")) {
      return { notRun: INVALID_OPERANDS };
    }
    const setup: string[] = [];
    for (const [name, type, value] of [["a", typeA, valueA], ["b", typeB, valueB]]) {
      if (type === "-") {
        continue; // IS INITIAL has a single operand
      }
      setup.push(...operand(`${name}_${n}`, type, unbracket(value)));
    }
    const r = `r_${n}`;
    const p = `p_${n}`;
    setup.push(declare(r, "c1"), declare(p, "i"));
    const condition = typeB === "-" ? `a_${n} ${operator}` : `a_${n} ${operator} b_${n}`;
    return {
      setup,
      tested: [...holds(condition, r), ...fdpos === "-" ? [] : [`${p} = sy-fdpos.`]],
      outcome: run => run.end || `${text(run, r)}\t${fdpos === "-" ? "-" : run.value(p)}`,
    };
  },
};

// type of a, value of a, type of low and high, the rows of the ranges table, expected result of a IN table, expected
// sy-fdpos (comparison_in.tsv)
const inTable: Table = {
  columns: 6,
  expected: 2,
  cell([typeA, valueA, typeLow, rows, , fdpos], want, n): Cell {
    // with static types, a pair that = does not compare is a syntax error
    if (want.startsWith("DUMP:COMPARE_NOT_SUPPORTED")) {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const r = `r_${n}`;
    const p = `p_${n}`;
    const setup = [...operand(`a_${n}`, typeA, unbracket(valueA)), ...rangesTable(`t_${n}`, typeLow, rows),
      declare(r, "c1"), declare(p, "i")];
    return {
      setup,
      tested: [...holds(`a_${n} IN t_${n}`, r), ...fdpos === "-" ? [] : [`${p} = sy-fdpos.`]],
      outcome: run => run.end !== "" ? `${run.end}\t-` : `${text(run, r)}\t${fdpos === "-" ? "-" : run.value(p)}`,
    };
  },
};

// a UTF-16 code unit and its upper case, which CS is expected to take for each other
const caseMapping: Table = {
  columns: 2,
  expected: 1,
  cell([lower, upper], want, n): Cell {
    const [a, b] = [lower, upper].map(c => String.fromCharCode(parseInt(c, 16)));
    const r = `r_${n}`;
    return {
      setup: [declare(r, "c1")],
      tested: holds(`\`${a}\` CS \`${b}\``, r),
      outcome: run => run.end || (text(run, r) === "T" ? want : "CS does not take them for each other"),
    };
  },
};

/**
 * A template that is a syntax error with the static type of its operand. abaplint does not report every one of them
 * (arcanist123/abaplint#38 to #42 and #102), and invalid ABAP is undefined (docs/aot_for_abap.md, "Valid input is assumed").
 */
const INVALID_TEMPLATE = "a syntax error with the static type: invalid ABAP, undefined (docs/aot_for_abap.md)";

/**
 * The user the template cells run as: u1 of template_setup.json has the settings of a session without a setup, and the
 * setup has the countries that COUNTRY names, Z2 among them.
 */
const TEMPLATE_USER = "u1";

// type, value, format options, expected
/** U+0000, U+FEFF and half a pair of surrogates are in no text of a program, so a cell with one is not run. */
const NO_PROGRAM_TEXT = /[\u0000﻿]|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;
const NOT_A_PROGRAM_TEXT = "a text with U+0000, U+FEFF or half a pair of surrogates, which no text of a program holds";

const template: Table = {
  columns: 4,
  expected: 1,
  cell([type, value, options], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: INVALID_TEMPLATE };
    }
    if (NO_PROGRAM_TEXT.test(unbracket(value))) {
      return { notRun: NOT_A_PROGRAM_TEXT };
    }
    const setup = operand(`a_${n}`, type, unbracket(value));
    const r = `r_${n}`;
    setup.push(declare(r, "string"));
    return {
      setup,
      tested: [`${r} = |{ a_${n}${options === "-" ? "" : ` ${options}`} }|.`],
      outcome: run => run.end || run.value(r),
      user: TEMPLATE_USER,
    };
  },
};

// the session (a user of template_setup.json, and after a / the country of SET COUNTRY), type, value, the embedded
// expression of the value a, format options, expected
const templateSession: Table = {
  columns: 6,
  expected: 1,
  cell([session, type, value, expression, options], want, n): Cell {
    const [user, country] = session.split("/");
    if (want === "SYNTAX") {
      return { notRun: INVALID_TEMPLATE };
    }
    const setup = operand(`a_${n}`, type, unbracket(value));
    const r = `r_${n}`;
    setup.push(declare(r, "string"));
    const embedded = expression.replace(/\ba\b/g, `a_${n}`);
    return {
      setup,
      tested: [`${r} = |{ ${embedded}${options === "-" ? "" : ` ${options}`} }|.`],
      outcome: run => run.end || run.value(r),
      user,
      country,
    };
  },
};

// type, value, target type, the template over the data object a, expected
const alphaTarget: Table = {
  columns: 5,
  expected: 1,
  cell([type, value, target, expression], _, n): Cell {
    const setup = operand(`a_${n}`, type, unbracket(value));
    const r = `r_${n}`;
    // a subfield target r+off(len), r+off or r(len): the field is of the type before the offset
    const sub = /^(\w+?)((?:\+\d+)?(?:\(\d+\))?)$/.exec(target);
    const base = sub && sub[2] !== "" ? sub[1] : target;
    setup.push(declare(r, base));
    return {
      setup,
      tested: [`${r}${target.slice(base.length)} = ${expression.replace(/\ba(?=[ +(])/g, `a_${n}`)}.`],
      outcome: run => run.end || run.value(r),
    };
  },
};

// type and value of the left operand, those of the right one, expected
const chain: Table = {
  columns: 5,
  expected: 1,
  cell([typeA, a, typeB, b], _, n): Cell {
    const setup = [...operand(`a_${n}`, typeA, unbracket(a)), ...operand(`b_${n}`, typeB, unbracket(b))];
    const r = `r_${n}`;
    setup.push(declare(r, "string"));
    return {
      setup,
      tested: [`${r} = a_${n} && b_${n}.`],
      outcome: run => run.end || run.value(r),
    };
  },
};

// an expression of string templates without data objects, expected: its text with escapes
const templateLiteral: Table = {
  columns: 2,
  expected: 1,
  cell([expression], _, n): Cell {
    const r = `r_${n}`;
    return {
      setup: [declare(r, "string")],
      tested: [`${r} = ${expression}.`],
      outcome: run => run.end || run.value(r).replaceAll("\\", "\\\\")
        .replaceAll("\n", "\\n").replaceAll("\r", "\\r").replaceAll("\t", "\\t"),
    };
  },
};

// type of the data object, the operand of VALUE, "error" (a syntax error) or "ok", the start value of an "ok" cell
const valueLiteral: Table = {
  columns: 4,
  expected: 2,
  cell([type, literal, validity, start], _, n): Cell {
    const v = `v_${n}`;
    return {
      setup: [],
      tested: [`DATA ${v} TYPE ${abapType(type)} VALUE ${literal}.`],
      want: validity === "error" ? "SYNTAX" : start,
      outcome: run => run.end || run.value(v),
    };
  },
};

/** The data objects of a column name=type[value] ..., declared and set for cell n, and their names. */
function namedOperands(column: string, n: number): { setup: string[]; names: string[] } {
  const operands = [...column.matchAll(/(\w+)=([\w.]+)\[([^\]]*)\]/g)];
  assert.equal(operands.map(m => m[0]).join(" "), column, `operands ${column}`);
  return {
    setup: operands.flatMap(([, name, type, value]) => operand(`${name}_${n}`, type, value)),
    names: operands.map(m => m[1]),
  };
}

// target type, subfield, operands, expected
const substring: Table = {
  columns: 4,
  expected: 1,
  cell([type, subfield, operandColumn], _, n): Cell {
    const { setup, names } = namedOperands(operandColumn, n);
    const r = `r_${n}`;
    const inline = type === "DATA";
    if (!inline) {
      setup.push(declare(r, type));
    }
    return {
      setup,
      tested: [`${inline ? `DATA(${r})` : r} = ${rename(subfield, names, n)}.`],
      outcome: run => run.end || (inline ? `${run.type(r)}:${run.value(r)}` : run.value(r)),
    };
  },
};

// assignment, operands, expected: the data object a, after an exception as EXC:<class>,<a>
const substringTarget: Table = {
  columns: 3,
  expected: 1,
  cell([statement, operandColumn], _, n): Cell {
    const { setup, names } = namedOperands(operandColumn, n);
    const a = `a_${n}`;
    return {
      setup,
      tested: [`${rename(statement, names, n)}.`],
      outcome: run => run.end === "" ? run.value(a) : `${run.end},${run.value(a)}`,
    };
  },
};

// statement, operands, expected: the data object a after the statement and, where it sets sy-subrc, sy-subrc; the end of the
// program by a runtime error is DUMP:<name>
function statementOn(setsSubrc: boolean): Table {
  return {
    columns: 3,
    expected: 1,
    cell([statement, operandColumn], _, n): Cell {
      const { setup, names } = namedOperands(operandColumn, n);
      const a = `a_${n}`;
      const rc = `rc_${n}`;
      setup.push(declare(rc, "i"));
      return {
        setup,
        tested: [`${rename(statement, names, n)}`, `${rc} = sy-subrc.`],
        outcome: run => {
          if (run.end.startsWith("DUMP:")) return run.end;
          const subrc = setsSubrc && run.end === "" ? ` sy-subrc=${run.value(rc)}` : "";
          return (run.end === "" ? run.value(a) : `${run.end},${run.value(a)}`) + subrc;
        },
      };
    },
  };
}

// statement, operands, expected: the fields t1, t2, ... after the statement, each in [], and sy-subrc
const splitStatement: Table = {
  columns: 3,
  expected: 1,
  cell([statement, operandColumn], _, n): Cell {
    const { setup, names } = namedOperands(operandColumn, n);
    const rc = `rc_${n}`;
    setup.push(declare(rc, "i"));
    const targets = names.filter(name => /^t\d$/.test(name));
    const bracketed = (value: string) => (value.startsWith("[") ? value : `[${value}]`);
    return {
      setup,
      tested: [`${rename(statement, names, n)}`, `${rc} = sy-subrc.`],
      outcome: run => run.end !== "" ? run.end
        : `${targets.map(name => bracketed(run.value(`${name}_${n}`))).join(" ")} sy-subrc=${run.value(rc)}`,
    };
  },
};

// expression, operands, expected: true or false, as IF takes the predicate function
const predicateFunction: Table = {
  columns: 3,
  expected: 1,
  cell([expression, operandColumn], _, n): Cell {
    const { setup, names } = namedOperands(operandColumn, n);
    const r = `r_${n}`;
    setup.push(declare(r, "c1"));
    return {
      setup,
      tested: holds(rename(expression, names, n), r),
      outcome: run => run.end || (text(run, r) === "T" ? "true" : "false"),
    };
  },
};

// statement, operands, expected: the data objects the expected column names, name=value with text in [], and sy-subrc
// where the statement sets it; after an exception EXC:<class> and the data objects; the end of the program by a runtime
// error is DUMP:<name>
function statementShowing(setsSubrc: boolean): Table {
  return {
    columns: 3,
    expected: 1,
    cell([statement, operandColumn], want, n): Cell {
      const { setup, names } = namedOperands(operandColumn, n);
      const types = new Map([...operandColumn.matchAll(/(\w+)=([\w.]+)\[/g)].map(m => [m[1], m[2]]));
      const rc = `rc_${n}`;
      if (setsSubrc) {
        setup.push(declare(rc, "i"));
      }
      const shown = [...want.replace(/\[[^\]]*\]/g, "[]").matchAll(/(?:^| )(\w+)=/g)].map(m => m[1]);
      const textual = (type: string) => /^(c\d+|n\d+|d|t|string|x\d+|xstring)$/.test(type);
      const show = (run: CellRun) => shown.map(name => {
        const value = run.value(`${name}_${n}`);
        return `${name}=${textual(types.get(name) ?? "") && !value.startsWith("[") ? `[${value}]` : value}`;
      }).join(" ");
      return {
        setup,
        tested: setsSubrc ? [rename(statement, names, n), `${rc} = sy-subrc.`] : [rename(statement, names, n)],
        outcome: run => run.end.startsWith("DUMP:") ? run.end
          : run.end !== "" ? `${run.end} ${show(run)}`
          : setsSubrc ? `${show(run)} sy-subrc=${run.value(rc)}` : show(run),
      };
    },
  };
}
const searchStatement = statementShowing(true);
const describeShowing = statementShowing(false);

/** Why a cell of DESCRIBE FIELD that is a syntax error abaplint does not report is not run. */
const INVALID_DESCRIBE = "a syntax error of DESCRIBE FIELD abaplint does not report: invalid ABAP, undefined (docs/aot_for_abap.md)";

// DESCRIBE FIELD, as the string statements: an offset or length on a string or an xstring is a syntax error abaplint
// does not report, so its cells are not run
const describeStatement: Table = {
  ...describeShowing,
  cell(columns, want, n): Cell {
    const [statement, operandColumn] = columns;
    if (want === "SYNTAX" && /\ba[+(]/.test(statement) && /\ba=x?string\[/.test(operandColumn)) {
      return { notRun: INVALID_DESCRIBE };
    }
    return describeShowing.cell(columns, want, n);
  },
};

/**
 * The cells of describe_structure.tsv: statement, operands, expected, as describe_field.tsv. The first operand, a=type,
 * is the data object described, initial, of a type the file declares or an elementary one; the targets are as in
 * describe_field.tsv.
 */
const DESCRIBE_STRUCTURE_TYPES = cellFileTypes("describe_structure.tsv");
const describeStructure: Table = {
  ...describeShowing,
  cell([statement, operandColumn], want, n): Cell {
    const [object, targets = ""] = operandColumn.split(/(?<=^\S+) /);
    assert.ok(/^DESCRIBE FIELD a\b/.test(statement) && /^a=\S+$/.test(object), `${statement} with ${operandColumn}`);
    const types = new CellTypes(DESCRIBE_STRUCTURE_TYPES, n);
    const declaration = `DATA a_${n} TYPE ${types.abap(object.slice("a=".length))}.`;
    const shown = describeShowing.cell([statement.replace(/^DESCRIBE FIELD a/, `DESCRIBE FIELD a_${n}`), targets], want, n);
    return "setup" in shown ? { ...shown, setup: [...types.setup, declaration, ...shown.setup] } : shown;
  },
};

// statement, operands, the type of r with its start value, expected: r after the statement; the end of the program by a
// runtime error is DUMP:<name>. The operand - leaves r the data object the statement describes. A target of a type the
// addition does not take is a syntax error abaplint does not report, so those cells are not run.
const describeTarget: Table = {
  columns: 4,
  expected: 1,
  cell([statement, operandColumn, target], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: INVALID_DESCRIBE };
    }
    const { setup, names } = operandColumn === "-" ? { setup: [] as string[], names: [] as string[] } : namedOperands(operandColumn, n);
    const r = `r_${n}`;
    const { type, value: start } = typed(target);
    setup.push(declare(r, type));
    if (start !== undefined && start !== "") {
      setup.push(`DATA hr_${n} TYPE string.`, `hr_${n} = \`${start}\`.`, `${r} = hr_${n}.`);
    }
    return {
      setup,
      tested: [rename(statement, [...names, "r"], n)],
      outcome: run => run.end || run.value(r),
    };
  },
};

// expression, operands, expected: what the expression gives, assigned to a result of the type
function builtInFunction(type: string): Table {
  return {
    columns: 3,
    expected: 1,
    cell([expression, operandColumn], _, n): Cell {
      const { setup, names } = namedOperands(operandColumn, n);
      const r = `r_${n}`;
      setup.push(declare(r, type));
      return {
        setup,
        tested: [`${r} = ${rename(expression, names, n)}.`],
        outcome: run => run.end || run.value(r),
      };
    },
  };
}

/** A text of escape_functions.tsv: \u{hhhh} is the UTF-16 code unit, every other character stands for itself. */
const unitText = (text: string) => text.replace(/\\u\{([0-9A-Fa-f]{1,4})\}/g, (_, hex) => String.fromCharCode(parseInt(hex, 16)));

/** A result in the notation of escape_functions.tsv (escapeNotation in runtime/go/abap/escape_test.go). */
function unitNotation(value: string): string {
  const text = unbracket(value);
  let out = "";
  for (let i = 0; i < text.length; i++) {
    const u = text.charCodeAt(i);
    const low = i + 1 < text.length ? text.charCodeAt(i + 1) : 0;
    if (u >= 0xD800 && u <= 0xDBFF && low >= 0xDC00 && low <= 0xDFFF) {
      out += text.slice(i, i + 2);
      i++;
    } else if (u < 32 || (u >= 127 && u <= 159) || u === 0x2028 || u === 0x2029 || u === 0xFEFF || u === 0xFFFE
      || u === 0xFFFF || (u >= 0xD800 && u <= 0xDFFF)) {
      out += `\\u{${u.toString(16).toUpperCase().padStart(4, "0")}}`;
    } else {
      out += text[i];
    }
  }
  return `[${out}]`;
}

/**
 * The cells of escape_functions.tsv: expression, operands, expected, as builtInFunction("string"), the texts of the
 * operands and the result in the unit notation. A string operand gets its text from a string template, which writes
 * TAB, LF and CR as escapes; U+0000, U+FEFF and half a pair of surrogates are in no text of a program, so those cells
 * are not run.
 */
const escapeFunction: Table = {
  columns: 3,
  expected: 1,
  cell([expression, operandColumn], _, n): Cell {
    const operands = [...operandColumn.matchAll(/(\w+)=([\w.]+)\[([^\]]*)\]/g)];
    assert.equal(operands.map(m => m[0]).join(" "), operandColumn, `operands ${operandColumn}`);
    const setup: string[] = [];
    for (const [, name, type, value] of operands) {
      const text = unitText(value);
      if (text === value) {
        setup.push(...operand(`${name}_${n}`, type, value));
        continue;
      }
      assert.equal(type, "string", `the unit notation in ${operandColumn}`);
      if (NO_PROGRAM_TEXT.test(text)) {
        return { notRun: NOT_A_PROGRAM_TEXT };
      }
      setup.push(declare(`${name}_${n}`, "string"), `${name}_${n} = |${templateBody(text)}|.`);
    }
    const r = `r_${n}`;
    setup.push(declare(r, "string"));
    return {
      setup,
      tested: [`${r} = ${rename(expression, operands.map(m => m[1]), n)}.`],
      outcome: run => run.end || unitNotation(run.value(r)),
    };
  },
};

// expression, operands, type of the result, expected: what the expression gives, assigned to a result of that type
const typedFunction: Table = {
  columns: 4,
  expected: 1,
  cell([expression, operandColumn, type], _, n): Cell {
    const { setup, names } = namedOperands(operandColumn, n);
    const r = `r_${n}`;
    setup.push(declare(r, type));
    return {
      setup,
      tested: [`${r} = ${rename(expression, names, n)}.`],
      outcome: run => run.end || run.value(r),
    };
  },
};

// a UTF-16 code unit and its lower case
const caseLower: Table = {
  columns: 2,
  expected: 1,
  cell([upper], want, n): Cell {
    const a = `a_${n}`;
    const r = `r_${n}`;
    const unit = (hex: string) => String.fromCharCode(parseInt(hex, 16));
    return {
      setup: [declare(a, "c1"), `${a} = \`${unit(upper)}\`.`, declare(r, "string")],
      tested: [`${r} = to_lower( ${a} ).`],
      outcome: run => run.end || (text(run, r) === unit(want) ? want : run.value(r)),
    };
  },
};

/**
 * The items of a column or of a value of structure.tsv and itab.tsv: separated by blanks outside brackets, the text
 * in square brackets taken as it is (splitOperands in runtime/go/abap/structure_test.go).
 */
function splitItems(column: string): string[] {
  if (column === "") {
    return [];
  }
  const out: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < column.length; i++) {
    const c = column[i];
    if (c === "[") {
      i = column.indexOf("]", i);
    } else if (c === "{" || c === "<") {
      depth++;
    } else if (c === "}" || c === ">") {
      depth--;
    } else if (c === " " && depth === 0) {
      out.push(column.slice(start, i));
      start = i + 1;
    }
  }
  out.push(column.slice(start));
  return out;
}

/** text without its opening and closing bracket. */
function unwrap(text: string, open: string, close: string): string {
  assert.ok(text.startsWith(open) && text.endsWith(close), `${text} is not in ${open}${close}`);
  return text.slice(open.length, text.length - close.length);
}

/** The table types of structure.tsv and itab.tsv: kind, row type (s or string) and key. */
const CELL_TABLES: Record<string, { sorted: boolean; row: "s" | "string"; key: string }> = {
  std: { sorted: false, row: "s", key: "WITH EMPTY KEY" },
  strs: { sorted: false, row: "string", key: "WITH EMPTY KEY" },
  uk: { sorted: true, row: "s", key: "WITH UNIQUE KEY k" },
  nk: { sorted: true, row: "s", key: "WITH NON-UNIQUE KEY k" },
  un: { sorted: true, row: "s", key: "WITH UNIQUE KEY n" },
  nn: { sorted: true, row: "s", key: "WITH NON-UNIQUE KEY n" },
  ukn: { sorted: true, row: "s", key: "WITH UNIQUE KEY k n" },
  nkn: { sorted: true, row: "s", key: "WITH NON-UNIQUE KEY n k" },
};

/** The statements that set the variable or component target of type s to a value {[k] n [f]}. */
function structureValue(target: string, value: string): string[] {
  const [k, number, flag] = /^\{\[(.*)\] (-?\d+) \[(.)\]\}$/.exec(value)?.slice(1) ?? [];
  assert.ok(flag !== undefined, `structure ${value}`);
  return [`${target}-k = \`${k.replace(/`/g, "``")}\`.`, `${target}-n = ${number}.`, `${target}-f = '${flag}'.`];
}

/**
 * The cells of structure.tsv and itab.tsv: statements, operands name=type value, expected name=value of every
 * operand, perhaps with sy-subrc. A table is filled as the generic path fills it: a standard table with APPEND from
 * the first row, a sorted table with INSERT ... INTO TABLE from the last row, through a work area of the row type.
 */
const tableStatements: Table = {
  columns: 3,
  expected: 1,
  cell([statements, operands], want, n): Cell {
    const types = new Set<string>();
    const setup: string[] = [];
    const names: string[] = [];
    const typeName = (type: string) => `${type}_${n}`;
    const rowArea = { s: `fs_${n}`, string: `fl_${n}` };
    const need = (type: string) => {
      if (types.has(type)) {
        return;
      }
      types.add(type);
      if (type === "s") {
        setup.push(`TYPES BEGIN OF ${typeName("s")}.`, "TYPES k TYPE string.", "TYPES n TYPE i.", "TYPES f TYPE abap_bool.",
          `TYPES END OF ${typeName("s")}.`, `DATA ${rowArea.s} TYPE ${typeName("s")}.`);
      } else if (type === "string") {
        setup.push(`DATA ${rowArea.string} TYPE string.`);
      } else if (type === "ds") {
        ["s", "std", "strs", "uk"].forEach(need);
        setup.push(`TYPES BEGIN OF ${typeName("ds")}.`, "TYPES k TYPE string.", `TYPES t TYPE ${typeName("std")}.`,
          `TYPES l TYPE ${typeName("strs")}.`, `TYPES u TYPE ${typeName("uk")}.`, `TYPES END OF ${typeName("ds")}.`);
      } else if (type === "ns") {
        need("s");
        setup.push(`TYPES BEGIN OF ${typeName("ns")}.`, "TYPES k TYPE string.", `TYPES s TYPE ${typeName("s")}.`,
          "TYPES n TYPE i.", `TYPES END OF ${typeName("ns")}.`);
      } else if (type === "dn") {
        need("ds");
        setup.push(`TYPES BEGIN OF ${typeName("dn")}.`, "TYPES k TYPE string.", `TYPES d TYPE ${typeName("ds")}.`,
          `TYPES END OF ${typeName("dn")}.`);
      } else if (type === "gs") {
        need("s");
        setup.push(`TYPES BEGIN OF ${typeName("gs")}.`, "TYPES k TYPE string.",
          `INCLUDE TYPE ${typeName("s")} AS g RENAMING WITH SUFFIX _g.`, "TYPES n TYPE i.", `TYPES END OF ${typeName("gs")}.`);
      } else {
        const table = CELL_TABLES[type];
        need(table.row);
        const row = table.row === "s" ? typeName("s") : "string";
        setup.push(`TYPES ${typeName(type)} TYPE ${table.sorted ? "SORTED" : "STANDARD"} TABLE OF ${row} ${table.key}.`);
      }
    };
    const fill = (target: string, type: string, value: string) => {
      const table = CELL_TABLES[type];
      const rows = splitItems(unwrap(value, "<", ">"));
      const area = rowArea[table.row];
      for (const row of table.sorted ? [...rows].reverse() : rows) {
        setup.push(...table.row === "s" ? structureValue(area, row) : [`${area} = \`${unbracket(row).replace(/`/g, "``")}\`.`],
          table.sorted ? `INSERT ${area} INTO TABLE ${target}.` : `APPEND ${area} TO ${target}.`);
      }
    };
    const text = (target: string, value: string) => `${target} = \`${unbracket(value).replace(/`/g, "``")}\`.`;
    const deep = (target: string, value: string) => {
      const [k, t, l, u] = splitItems(unwrap(value, "{", "}"));
      setup.push(text(`${target}-k`, k));
      fill(`${target}-t`, "std", t);
      fill(`${target}-l`, "strs", l);
      fill(`${target}-u`, "uk", u);
    };
    for (const op of splitItems(operands)) {
      const m = /^(\w+)=(\w+)(.*)$/.exec(op);
      assert.ok(m !== null, `operand ${op}`);
      const [, name, type, value] = m;
      const variable = `${name}_${n}`;
      names.push(name);
      if (type === "i" || type === "string") {
        setup.push(declare(variable, type), ...assign(variable, type, unbracket(value)));
        continue;
      }
      need(type);
      setup.push(`DATA ${variable} TYPE ${typeName(type)}.`);
      if (type === "s") {
        setup.push(...structureValue(variable, value));
      } else if (type === "ds") {
        deep(variable, value);
      } else if (type === "ns") {
        const [k, inner, number] = splitItems(unwrap(value, "{", "}"));
        setup.push(text(`${variable}-k`, k), ...structureValue(`${variable}-s`, inner),
          `${variable}-n = ${unbracket(number)}.`);
      } else if (type === "dn") {
        const [k, inner] = splitItems(unwrap(value, "{", "}"));
        setup.push(text(`${variable}-k`, k));
        deep(`${variable}-d`, inner);
      } else if (type === "gs") {
        // the components the group spans by their own names, so that the setup does not depend on the group
        const [k, kg, ng, fg, number] = splitItems(unwrap(value, "{", "}"));
        setup.push(text(`${variable}-k`, k), text(`${variable}-k_g`, kg), `${variable}-n_g = ${unbracket(ng)}.`,
          `${variable}-f_g = '${unbracket(fg)}'.`, `${variable}-n = ${unbracket(number)}.`);
      } else {
        assert.ok(CELL_TABLES[type] !== undefined, `operand ${op}: type ${type}`);
        fill(variable, type, value);
      }
    }
    // the operands get the number of the cell, not the components (w-n) nor the key components of WITH TABLE KEY
    const operand = new RegExp(`(?<![-\\w])(${names.join("|")})\\b`, "g");
    const keyComponent = new RegExp(`\\b(\\w+)_${n} = `, "g");
    const renamed = statements.split(/(`[^`]*`)/).map((part, k) => k % 2 === 1 ? part
      : part.replace(operand, `$1_${n}`).replace(/WITH TABLE KEY [^.]*/g, key => key.replace(keyComponent, "$1 = ")))
      .join("");
    const tested = renamed.split(/(?<=\.) /);
    // sy-subrc is 99 before the statements on the generic path; the cells that show it run a statement that sets it
    const showsSubrc = want.includes(" sy-subrc=");
    const setsSubrc = /\b(INSERT|READ TABLE|MODIFY|DELETE|LOOP AT|SPLIT)\b/.test(statements);
    const rc = `rc_${n}`;
    if (showsSubrc && setsSubrc) {
      setup.push(`DATA ${rc} TYPE i.`);
      tested.push(`${rc} = sy-subrc.`);
    }
    return {
      setup,
      tested,
      outcome: run => {
        if (run.end !== "") {
          return run.end;
        }
        const values = names.map(name => `${name}=${run.value(`${name}_${n}`)}`);
        if (showsSubrc) {
          values.push(`sy-subrc=${setsSubrc ? unbracket(run.value(rc)) : "99"}`);
        }
        return values.join(" ");
      },
    };
  },
};

/**
 * The cells of structure_move.tsv: source type, source value, target type, target value before, expected. The types
 * are those the file declares (#type lines) or elementary ones.
 */
const STRUCTURE_MOVE_TYPES = cellFileTypes("structure_move.tsv");
const structureMove: Table = {
  columns: 5,
  expected: 1,
  cell([source, value, target, before], want, n): Cell {
    if ((source === "x2" || source === "xstring") && STRUCTURE_MOVE_TYPES.has(target)) {
      return { notRun: "abaplint refuses a byte-like field into a character-like structure, which ABAP takes as a c" };
    }
    if ((source === "ci1i" && target === "cs1i") || (source === "cs1i" && target === "ci1i")) {
      return { notRun: "abaplint lays out a plain INCLUDE TYPE as its components flattened, not as a substructure" };
    }
    const types = new CellTypes(STRUCTURE_MOVE_TYPES, n);
    const a = `a_${n}`;
    const r = `r_${n}`;
    const declarations = [`DATA ${a} TYPE ${types.abap(source)}.`, `DATA ${r} TYPE ${types.abap(target)}.`];
    return {
      setup: [...types.setup, ...declarations, ...types.assign(a, source, value), ...types.assign(r, target, before)],
      tested: [`${r} = ${a}.`],
      outcome: run => run.end === "" ? run.value(r) : `${run.end},${run.value(r)}`,
    };
  },
};

/**
 * The cells of structure_comparison.tsv: type of a, value of a, type of b, value of b, expected, as comparison.tsv. The
 * types are those the file declares (#type lines) or elementary ones.
 */
const STRUCTURE_COMPARISON_TYPES = cellFileTypes("structure_comparison.tsv");
const structureComparison: Table = {
  columns: 5,
  expected: 1,
  cell([typeA, valueA, typeB, valueB], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const types = new CellTypes(STRUCTURE_COMPARISON_TYPES, n);
    const a = `a_${n}`;
    const b = `b_${n}`;
    const declarations = [`DATA ${a} TYPE ${types.abap(typeA)}.`, `DATA ${b} TYPE ${types.abap(typeB)}.`];
    const assignments = [...types.assign(a, typeA, valueA), ...types.assign(b, typeB, valueB)];
    // the six operators agree with the result: a cell evaluates three of them, every other cell the others
    const { operators, results } = OPERATORS[n % 2];
    const flags = operators.map((_, k) => `x${k}_${n}`);
    return {
      setup: [...types.setup, ...declarations, ...assignments, ...flags.map(x => `DATA ${x} TYPE c LENGTH 1.`)],
      tested: operators.flatMap((op, k) => [`IF ${a} ${op} ${b}.`, `  ${flags[k]} = 'T'.`, "ENDIF."]),
      outcome: run => {
        if (run.end !== "") {
          return run.end;
        }
        const pattern = flags.map(x => text(run, x) === "T" ? "T" : "F").join("");
        return results[pattern] ?? `${operators.join(" ")} give ${pattern}`;
      },
    };
  },
};

/**
 * The cells of structure_initial.tsv: type of a, value of a, expected T or F for "a IS INITIAL". The types are those
 * the file declares or elementary ones. Every other cell asks "NOT a IS NOT INITIAL", which must agree.
 */
const STRUCTURE_INITIAL_TYPES = cellFileTypes("structure_initial.tsv");
const structureInitial: Table = {
  columns: 3,
  expected: 1,
  cell([typeA, valueA], _want, n): Cell {
    const types = new CellTypes(STRUCTURE_INITIAL_TYPES, n);
    const a = `a_${n}`;
    const r = `r_${n}`;
    const condition = n % 2 === 0 ? `${a} IS INITIAL` : `NOT ${a} IS NOT INITIAL`;
    // the types are declared as they are used, so types.setup is complete only afterwards
    const declaration = `DATA ${a} TYPE ${types.abap(typeA)}.`;
    const assignments = types.assign(a, typeA, valueA);
    return {
      setup: [...types.setup, declaration, ...assignments, declare(r, "c1")],
      tested: holds(condition, r),
      outcome: run => run.end || text(run, r),
    };
  },
};

/**
 * The cells of structure_operand.tsv: statement, operands, expected. An operand is name=type[value], elementary, or
 * name=type{value ...}, a structure of a type the file declares; the expected column names the data objects it shows
 * and ends with sy-subrc where the statement sets it. A statement without a period is a comparison with a string
 * operator: T or F and sy-fdpos. A runtime error is DUMP:<name> alone.
 */
const STRUCTURE_OPERAND_TYPES = cellFileTypes("structure_operand.tsv");
const SETS_SUBRC = /^(CONCATENATE|SPLIT|OVERLAY|SHIFT|FIND|REPLACE)\b/;
const structureOperand: Table = {
  columns: 3,
  expected: 1,
  cell([statement, operandColumn], want, n): Cell {
    const types = new CellTypes(STRUCTURE_OPERAND_TYPES, n);
    const ops = splitItems(operandColumn).map(item => {
      const m = /^(\w+)=([\w.]+)([[{].*)$/.exec(item);
      assert.ok(m !== null, `operand ${item}`);
      return { name: m[1], type: m[2], value: m[3] };
    });
    const names = ops.map(o => o.name);
    // the types are declared as they are used, so types.setup is complete only afterwards
    const declarations = ops.flatMap(o => STRUCTURE_OPERAND_TYPES.has(o.type)
      ? [`DATA ${o.name}_${n} TYPE ${types.abap(o.type)}.`, ...types.assign(`${o.name}_${n}`, o.type, o.value)]
      : operand(`${o.name}_${n}`, o.type, unbracket(o.value)));
    const rc = `rc_${n}`;
    const textual = (type: string) => /^(c\d+|n\d+|d|t|string)$/.test(type);
    const shown = [...want.replace(/\[[^\]]*\]/g, "[]").matchAll(/(?:^| )(\w+)=/g)].map(m => m[1]);
    const show = (run: CellRun) => shown.map(name => {
      const value = run.value(`${name}_${n}`);
      const type = ops.find(o => o.name === name)?.type ?? "";
      return `${name}=${textual(type) && !value.startsWith("[") ? `[${value}]` : value}`;
    }).join(" ");
    if (!statement.endsWith(".")) {
      // a comparison with a string operator, the condition of IF: its truth and sy-fdpos
      const r = `holds_${n}`;
      const p = `fdpos_${n}`;
      return {
        setup: [...types.setup, ...declarations, declare(r, "c1"), declare(p, "i")],
        tested: [...holds(rename(statement, names, n), r), `${p} = sy-fdpos.`],
        outcome: run => run.end || `${text(run, r)} sy-fdpos=${run.value(p)}`,
      };
    }
    const subrc = SETS_SUBRC.test(statement);
    return {
      setup: [...types.setup, ...declarations, declare(rc, "i")],
      tested: [rename(statement, names, n), `${rc} = sy-subrc.`],
      outcome: run => run.end.startsWith("DUMP:") ? run.end
        : run.end !== "" ? `${run.end} ${show(run)}`
        : subrc ? `${show(run)} sy-subrc=${run.value(rc)}` : show(run),
    };
  },
};

/**
 * The cells of move_corresponding.tsv: the statement (a the source, b the target), the type of a and its value, the
 * type of b and its value before, the expected value of b. The types are those the file declares or elementary ones.
 */
const MOVE_CORRESPONDING_TYPES = cellFileTypes("move_corresponding.tsv");
const moveCorresponding: Table = {
  columns: 6,
  expected: 1,
  cell([statement, source, value, target, before], want, n): Cell {
    const types = new CellTypes(MOVE_CORRESPONDING_TYPES, n);
    const a = `a_${n}`;
    const b = `b_${n}`;
    const declarations = [`DATA ${a} TYPE ${types.abap(source)}.`, `DATA ${b} TYPE ${types.abap(target)}.`];
    return {
      setup: [...types.setup, ...declarations, ...types.assign(a, source, value), ...types.assign(b, target, before)],
      tested: [statement.replace(/(?<= )([ab])(?=[- .])/g, `$1_${n}`)],
      outcome: run => run.end === "" ? run.value(b)
        : run.end.startsWith("EXC:") ? `${run.end},${run.value(b)}` : run.end,
    };
  },
};

/**
 * The cells of itab_types.tsv: the statement, the type of a and its value, the type of b and its value (empty where
 * the statement has none), the expected result. A move (b = a.) gives b, a comparison (a ? b) < = or >, IS INITIAL T or
 * F, DESCRIBE TABLE its targets, sy-tfill and sy-tleng, READ TABLE sy-subrc, sy-tfill and sy-tleng. The types are those
 * the file declares or elementary ones.
 */
const ITAB_TYPES = cellFileTypes("itab_types.tsv");
export const itabTypes: Table = {
  columns: 6,
  expected: 1,
  cell([statement, typeA, valueA, typeB, valueB], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const types = new CellTypes(ITAB_TYPES, n);
    const a = `a_${n}`;
    const b = `b_${n}`;
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${a} TYPE ${types.abap(typeA)}.`, ...types.assign(a, typeA, valueA)];
    if (typeB !== "") {
      data.push(`DATA ${b} TYPE ${types.abap(typeB)}.`, ...types.assign(b, typeB, valueB));
    }
    if (statement === "a ? b") {
      // the six operators agree with the result: a cell evaluates three of them, every other cell the others
      const { operators, results } = OPERATORS[n % 2];
      const flags = operators.map((_, k) => `x${k}_${n}`);
      return {
        setup: [...types.setup, ...data, ...flags.map(x => `DATA ${x} TYPE c LENGTH 1.`)],
        tested: operators.flatMap((op, k) => [`IF ${a} ${op} ${b}.`, `  ${flags[k]} = 'T'.`, "ENDIF."]),
        outcome: run => run.end || (results[flags.map(x => text(run, x) === "T" ? "T" : "F").join("")]
          ?? `${operators.join(" ")} give ${flags.map(x => text(run, x)).join("")}`),
      };
    }
    if (statement === "a IS INITIAL") {
      const r = `r_${n}`;
      const condition = n % 2 === 0 ? `${a} IS INITIAL` : `NOT ${a} IS NOT INITIAL`;
      return {
        setup: [...types.setup, ...data, declare(r, "c1")],
        tested: holds(condition, r),
        outcome: run => run.end || text(run, r),
      };
    }
    if (statement.startsWith("DESCRIBE TABLE")) {
      const targets = [...statement.matchAll(/ (?:KIND|LINES|OCCURS) ([klo])\b/g)].map(m => m[1]);
      const [tfill, tleng] = [`tfill_${n}`, `tleng_${n}`];
      return {
        setup: [...types.setup, ...data, declare(`k_${n}`, "c1"), declare(`l_${n}`, "i"), declare(`o_${n}`, "i"),
          declare(tfill, "i"), declare(tleng, "i")],
        tested: [statement.replace(/(?<= )([aklo])(?=[ .])/g, `$1_${n}`), `${tfill} = sy-tfill.`, `${tleng} = sy-tleng.`],
        outcome: run => run.end || [...targets.map(t => `${t}=${text(run, `${t}_${n}`)}`),
          `sy-tfill=${text(run, tfill)}`, `sy-tleng=${text(run, tleng)}`].join(" "),
      };
    }
    if (statement.startsWith("READ TABLE")) {
      const fields = ["subrc", "tfill", "tleng"].map(f => [f, `${f}_${n}`]);
      return {
        setup: [...types.setup, ...data, ...fields.map(([, v]) => declare(v, "i"))],
        tested: [statement.replace(/(?<= )a(?= )/, a), ...fields.map(([f, v]) => `${v} = sy-${f}.`)],
        outcome: run => run.end || fields.map(([f, v]) => `sy-${f}=${text(run, v)}`).join(" "),
      };
    }
    return {
      setup: [...types.setup, ...data],
      tested: [statement.replace(/(?<=^| )([ab])(?=[ .])/g, `$1_${n}`)],
      outcome: run => run.end === "" ? run.value(b)
        : run.end.startsWith("EXC:") ? `${run.end},${run.value(b)}` : run.end,
    };
  },
};

/**
 * The cells of itab_insert.tsv: the statement (t the table, w the work area or the source table), the type of t and its
 * value, the type of w and its value (empty where the statement has none), the expected result: t afterwards, then
 * sy-subrc and sy-tabix, both 99 before the statement. The types are those the file declares or elementary ones.
 */
const ITAB_INSERT_TYPES = cellFileTypes("itab_insert.tsv");
export const itabInsert: Table = {
  columns: 6,
  expected: 1,
  cell([statement, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const types = new CellTypes(ITAB_INSERT_TYPES, n);
    const t = `t_${n}`;
    const w = `w_${n}`;
    const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    if (typeW !== "") {
      data.push(`DATA ${w} TYPE ${types.abap(typeW)}.`, ...types.assign(w, typeW, valueW));
    }
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", statement.replace(/(?<=^| )([tw])(?=[ .])/g, `$1_${n}`),
        `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? `${run.value(t)} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`
        : run.end.startsWith("EXC:") ? `${run.end},${run.value(t)}` : run.end,
    };
  },
};

/**
 * The cells of itab_collect.tsv: the statement (t the table, w the work area), the type of t and its value, the type of
 * w and its value (empty where the statement has none), the expected result: t afterwards, then sy-subrc and sy-tabix,
 * both 99 before the statement. A row type named in the statement (VALUE r( … )) is the one the file declares.
 */
const ITAB_COLLECT_TYPES = cellFileTypes("itab_collect.tsv");
export const itabCollect: Table = {
  columns: 6,
  expected: 1,
  cell([statement, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const types = new CellTypes(ITAB_COLLECT_TYPES, n);
    const t = `t_${n}`;
    const w = `w_${n}`;
    const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    if (typeW !== "") {
      data.push(`DATA ${w} TYPE ${types.abap(typeW)}.`, ...types.assign(w, typeW, valueW));
    }
    const tested = statement.replace(/(?<=^| )([tw])(?=[ .])/g, `$1_${n}`)
      .replace(/(?<=VALUE )(\w+)(?=\( )/, name => types.abap(name));
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", tested, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? `${run.value(t)} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`
        : run.end.startsWith("EXC:") ? `${run.end},${run.value(t)}` : run.end,
    };
  },
};

/**
 * The cells of itab_read.tsv: the statement (t the table, w the work area), the type of t and its value, the type of w
 * and its value (empty where the statement has none), the expected result: w afterwards where the statement has one,
 * then sy-subrc and sy-tabix, both 99 before the statement. A type named in the statement (VALUE r( … ), VALUE
 * rnest-s( … )) is the one the file declares.
 */
const ITAB_READ_TYPES = cellFileTypes("itab_read.tsv");
export const itabRead: Table = {
  columns: 6,
  expected: 1,
  cell([statement, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (/ (COMPARING|TRANSPORTING) .*\+\d/.test(statement)) {
      return { notRun: "a subfield after COMPARING or TRANSPORTING of READ TABLE, which is not compiled yet" };
    }
    const types = new CellTypes(ITAB_READ_TYPES, n);
    const t = `t_${n}`;
    const w = `w_${n}`;
    const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    if (typeW !== "") {
      data.push(`DATA ${w} TYPE ${types.abap(typeW)}.`, ...types.assign(w, typeW, valueW));
    }
    const tested = statement.replace(/(?<=^| )([tw])(?=[ .])/g, `$1_${n}`)
      .replace(/(?<=VALUE )(\w+)(?=[-(])/, name => types.abap(name));
    const result = (run: CellRun) =>
      `${typeW !== "" ? `${run.value(w)} ` : ""}sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`;
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", tested, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? result(run) : run.end,
    };
  },
};

/**
 * The cells of itab_change.tsv: the statement (t the table, w the work area), the type of t and its value, the type of
 * w and its value (empty where the statement has none), the expected result: t afterwards, then sy-subrc and sy-tabix,
 * both 99 before the statement. A row type named in the statement (VALUE r( … )) is the one the file declares.
 */
const ITAB_CHANGE_TYPES = cellFileTypes("itab_change.tsv");
export const itabChange: Table = {
  columns: 6,
  expected: 1,
  cell([statement, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (/^(DELETE t( FROM \S+)?|MODIFY t FROM w)\.$/.test(statement)) {
      return { notRun: "an ambiguous statement, which abap2go refuses (docs/abaplint_ambiguous_parsing.md)" };
    }
    const types = new CellTypes(ITAB_CHANGE_TYPES, n);
    const t = `t_${n}`;
    const w = `w_${n}`;
    const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    if (typeW !== "") {
      data.push(`DATA ${w} TYPE ${types.abap(typeW)}.`, ...types.assign(w, typeW, valueW));
    }
    const tested = statement.replace(/(?<=^| )([tw])(?=[ .-])/g, `$1_${n}`)
      .replace(/(?<=VALUE )(\w+)(?=\()/, name => types.abap(name));
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", tested, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? `${run.value(t)} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`
        : run.end.startsWith("EXC:") ? `${run.end},${run.value(t)}` : run.end,
    };
  },
};

/**
 * The cells of itab_loop.tsv: the code (t the table, w the work area, x a variable of type i), the type of t and its
 * value, the type of w and its value (empty where the code has none), the expected result: the passes of the first
 * LOOP of the code, each as sy-tabix:w as it starts, t and w afterwards, then sy-subrc and sy-tabix behind the code,
 * both 99 before it. A type named in the code (VALUE ti( … )) is the one the file declares. Each pass appends sy-tabix
 * and w to tables of their own and gives sy-tabix back its value, as APPEND sets it.
 */
const ITAB_LOOP_TYPES = cellFileTypes("itab_loop.tsv");
export const itabLoop: Table = {
  columns: 6,
  expected: 1,
  cell([code, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (/(^|\. )(DELETE t|MODIFY t FROM \S+)\./.test(code)) {
      return { notRun: "an ambiguous statement, which abap2go refuses (docs/abaplint_ambiguous_parsing.md)" };
    }
    const types = new CellTypes(ITAB_LOOP_TYPES, n);
    const [t, w, x] = [`t_${n}`, `w_${n}`, `x_${n}`];
    const [rc, tabix, saved, passT, passW] = [`rc_${n}`, `tabix_${n}`, `saved_${n}`, `pt_${n}`, `pw_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT), declare(x, "i"),
      declare(saved, "i"), `DATA ${passT} TYPE STANDARD TABLE OF i WITH EMPTY KEY.`];
    if (typeW !== "") {
      data.push(`DATA ${w} TYPE ${types.abap(typeW)}.`, ...types.assign(w, typeW, valueW),
        `DATA ${passW} LIKE STANDARD TABLE OF ${w} WITH EMPTY KEY.`);
    }
    // t, w and x renamed outside literals, the statements split at their periods
    const renamed = code.split(/('[^']*'|`[^`]*`)/).map((part, i) => i % 2 === 1 ? part
      : part.replace(/(?<=^|[ (])([twx])(?=[ .)-]|$)/g, `$1_${n}`)
        .replace(/(?<=VALUE )(\w+)(?=\()/g, name => types.abap(name))).join("");
    const statements = renamed.match(/(?:'[^']*'|`[^`]*`|[^.'`])+\./g) ?? [];
    const tested: string[] = [];
    let logged = false;
    for (const statement of statements) {
      tested.push(statement.trim());
      if (!logged && statement.trim().startsWith("LOOP AT")) {
        logged = true;
        tested.push(`${saved} = sy-tabix.`, `APPEND ${saved} TO ${passT}.`,
          ...(typeW !== "" ? [`APPEND ${w} TO ${passW}.`] : []), `sy-tabix = ${saved}.`);
      }
    }
    const result = (run: CellRun) => {
      const tabixes = splitItems(unwrap(run.value(passT), "<", ">"));
      const values = typeW !== "" ? splitItems(unwrap(run.value(passW), "<", ">")) : [];
      const passes = tabixes.map((p, i) => typeW !== "" ? `${p}:${values[i]}` : p).join(" ");
      return `passes=<${passes}> t=${run.value(t)}${typeW !== "" ? ` w=${run.value(w)}` : ""}` +
        ` sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`;
    };
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", ...tested, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? result(run) : run.end,
    };
  },
};

/**
 * The cells of itab_sort.tsv: the code (t the table), the type of t and its value, the expected result: t afterwards,
 * then sy-subrc and sy-tabix behind the code, both 99 before it.
 */
const ITAB_SORT_TYPES = cellFileTypes("itab_sort.tsv");
export const itabSort: Table = {
  columns: 4,
  expected: 1,
  cell([code, typeT, valueT], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    const types = new CellTypes(ITAB_SORT_TYPES, n);
    const t = `t_${n}`;
    const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    // t renamed where it names the table, not where it names a component of BY
    const statements = (code.replace(/(?<=(?:SORT|TABLE|FROM) )t(?=[ .])/g, t).match(/[^.]+\./g) ?? []).map(s => s.trim());
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", ...statements, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ? `${run.value(t)} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}` : run.end,
    };
  },
};

/**
 * The cells of itab_functions.tsv: the expression (t the table), the type of t and its value, the expected result: the
 * value of the expression, true or false for a logical one, then sy-subrc and sy-tabix behind it, both 99 before it.
 * A type named in the expression (VALUE ti( … )) is the one the file declares.
 */
const ITAB_FUNCTIONS_TYPES = cellFileTypes("itab_functions.tsv");
export const itabFunctions: Table = {
  columns: 4,
  expected: 1,
  cell([expression, typeT, valueT], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (expression.includes("table_line = VALUE ti(")) {
      return { notRun: "table_line of a table of tables as a key component, which is not compiled yet" };
    }
    const types = new CellTypes(ITAB_FUNCTIONS_TYPES, n);
    const t = `t_${n}`;
    const [r, rc, tabix] = [`r_${n}`, `rc_${n}`, `tabix_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [`DATA ${t} TYPE ${types.abap(typeT)}.`, ...types.assign(t, typeT, valueT)];
    const code = expression.replace(/(?<=[ (])t(?=\[| )/g, t)
      .replace(/(?<=VALUE )(\w+)(?=\( )/g, name => types.abap(name));
    const logical = /line_exists\(/.test(expression);
    return {
      setup: [...types.setup, ...data, declare(r, logical ? "string" : "i"), declare(rc, "i"), declare(tabix, "i")],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.",
        ...(logical ? [`IF ${code}.`, `${r} = \`true\`.`, "ELSE.", `${r} = \`false\`.`, "ENDIF."] : [`${r} = ${code}.`]),
        `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`],
      outcome: run => run.end === "" ?
        `${logical ? text(run, r) : run.value(r)} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}` : run.end,
    };
  },
};

/** The bytes of the notation of datasets.tsv: \n, \r, \t, \\ and \xHH escaped, everything else UTF-8. */
function unescapeBytes(text: string): Buffer {
  const out: Buffer[] = [];
  let plain = "";
  const flush = () => {
    out.push(Buffer.from(plain, "utf-8"));
    plain = "";
  };
  for (let i = 0; i < text.length; i++) {
    if (text[i] !== "\\") {
      plain += text[i];
      continue;
    }
    const c = text[++i];
    if (c === "x") {
      flush();
      out.push(Buffer.from(text.slice(i + 1, i + 3), "hex"));
      i += 2;
    } else {
      const escaped: Record<string, string> = { n: "\n", r: "\r", t: "\t", "\\": "\\" };
      assert.ok(escaped[c] !== undefined, `escape \\${c} in ${text}`);
      plain += escaped[c];
    }
  }
  flush();
  return Buffer.concat(out);
}

/** bytes in the notation of datasets.tsv (escapeBytes in runtime/go/abap/dataset_test.go). */
function escapeBytes(bytes: Buffer): string {
  const escaped: Record<string, string> = { "\n": "\\n", "\r": "\\r", "\t": "\\t", "\\": "\\\\" };
  let out = "";
  let i = 0;
  while (i < bytes.length) {
    const b = bytes[i];
    const size = b < 0x80 ? 1 : b >= 0xf0 ? 4 : b >= 0xe0 ? 3 : b >= 0xc0 ? 2 : 1;
    const part = bytes.subarray(i, i + size);
    const char = part.toString("utf-8");
    // a valid sequence decodes to one character and encodes back to its bytes
    const valid = part.length === size && [...char].length === 1 && Buffer.from(char, "utf-8").equals(part);
    if (valid && escaped[char] !== undefined) {
      out += escaped[char];
    } else if (valid && char !== "]" && /^[\p{L}\p{M}\p{N}\p{P}\p{S}\p{Zs}]$/u.test(char)) {
      out += char;
    } else {
      // a character that is not graphic, or a byte that starts no valid sequence: byte by byte
      const n = valid ? size : 1;
      for (const c of bytes.subarray(i, i + n)) {
        out += `\\x${c.toString(16).toUpperCase().padStart(2, "0")}`;
      }
      i += n;
      continue;
    }
    i += size;
  }
  return out;
}

/** text as the body of a string template: its line feeds, carriage returns and tabs escaped. */
const templateBody = (text: string) =>
  text.replace(/[\\|{}]/g, c => `\\${c}`).replace(/\n/g, "\\n").replace(/\r/g, "\\r").replace(/\t/g, "\\t");

/**
 * The cells of datasets.tsv: statements, operands name=string[text], files f and g, expected. f and g are constants
 * of the cell holding the file names f_<n>.txt and g_<n>.txt of the working folder of the program.
 */
const datasetStatements: Table = {
  columns: 4,
  expected: 1,
  cell([statements, operands, files], want, n): Cell {
    const setup: string[] = [];
    const names: string[] = [];
    for (const op of splitItems(operands)) {
      const m = /^(\w+)=string\[(.*)\]$/.exec(op);
      assert.ok(m !== null, `operand ${op}`);
      const text = unescapeBytes(m[2]).toString("utf-8");
      if (NO_PROGRAM_TEXT.test(text)) {
        return { notRun: NOT_A_PROGRAM_TEXT };
      }
      names.push(m[1]);
      setup.push(`DATA ${m[1]}_${n} TYPE string.`, `${m[1]}_${n} = |${templateBody(text)}|.`);
    }
    const datasets: string[] = [];
    const work: Record<string, string> = {};
    for (const file of splitItems(files)) {
      const m = /^(\w+)=(-|\[(.*)\])$/.exec(file);
      assert.ok(m !== null, `file ${file}`);
      datasets.push(m[1]);
      setup.push(`CONSTANTS ${m[1]}_${n} TYPE string VALUE \`${m[1]}_${n}.txt\`.`);
      if (m[3] !== undefined) {
        work[`${m[1]}_${n}.txt`] = unescapeBytes(m[3]).toString("hex");
      }
    }
    const operand = new RegExp(`(?<![-\\w])(${[...names, ...datasets].join("|")})\\b`, "g");
    const tested = statements.split(/(`[^`]*`)/).map((part, k) => k % 2 === 1 ? part : part.replace(operand, `$1_${n}`))
      .join("").split(/(?<=\.) /);
    const rc = `rc_${n}`;
    setup.push(`DATA ${rc} TYPE i.`);
    tested.push(`${rc} = sy-subrc.`);
    return {
      setup,
      tested,
      files: work,
      outcome: run => {
        const values = names.map(name =>
          `${name}=[${escapeBytes(Buffer.from(unbracket(run.value(`${name}_${n}`)), "utf-8"))}]`);
        for (const name of datasets) {
          const hex = run.file(`${name}_${n}.txt`);
          values.push(hex === undefined ? `${name}=-` : `${name}=[${escapeBytes(Buffer.from(hex, "hex"))}]`);
        }
        return run.end !== "" ? `${run.end} ${values.join(" ")}` : `${values.join(" ")} sy-subrc=${unbracket(run.value(rc))}`;
      },
    };
  },
};

/** The code with a \u0001 in front of each name that stands in front of = inside parentheses or brackets. */
const markComponents = (code: string): string => {
  let depth = 0;
  return code.replace(/'[^']*'|`[^`]*`|[(\[]|[)\]]|(?<=[ (])\w+(?= = )/g, part => {
    if (part === "(" || part === "[") {
      depth++;
    } else if (part === ")" || part === "]") {
      depth--;
    } else if (depth > 0 && /^\w/.test(part)) {
      return "\u0001" + part;
    }
    return part;
  });
};

/** The names of a cell that stay: they are no data object of it. */
const FIXED_NAMES = /^(sy|table_line|space|abap_true|abap_false|cx_\w+)$/;

const CONSTRUCTORS = /^(VALUE|CORRESPONDING|COND|SWITCH|CONV|REF|REDUCE|FILTER|NEW|EXACT)$/;

/** What stands between two parentheses or brackets, see renameCell. */
interface CellScope {
  /** A name in front of = is a component: in VALUE, a row of it, a structured group key and a table expression. */
  row: boolean;
  /** The condition of WHERE: a name in front of a comparison operator is a component. */
  where: boolean;
  /** Within LET ... IN, or within the condition of a FOR, a name in front of = is a data object again. */
  /** Behind MAPPING and EXCEPT every name is a component, but for the operand behind DEFAULT. */
  mode: "" | "helpers" | "condition" | "mapping" | "default";
  /** The parentheses of FILTER, with in behind IN: its WHERE has no parentheses, and compares with components there. */
  filter?: "table" | "in";
  /** Behind WITH KEY or WITH TABLE KEY: a name in front of = is a component, up to the end of the statement. */
  key?: boolean;
}

/**
 * The code of a cell with COND, SWITCH, LET, FOR, REDUCE, CORRESPONDING or FILTER, each data object and field symbol in it renamed to
 * <name>_<n>, each type named in it to typeOf. All cells of a program are one procedure, in which a variable of LET, FOR
 * or INIT is one for each name. Components, methods and literals stay as they are.
 */
const renameCell = (code: string, n: number, typeOf: (name: string) => string): string => {
  const scopes: CellScope[] = [{ row: false, where: false, mode: "" }];
  // the two tokens in front of the current one, blanks left out
  let [before, previous] = ["", ""];
  let out = "";
  // the string templates around the current position: the number of scopes where each expression in braces started
  const templates: number[] = [];
  let text = false;
  const token = /'[^']*'|`[^`]*`|<\w+>|\w+|\s+|[^]/gy;
  const templateText = /(?:\\[^]|[^\\{|])*[{|]/gy;
  for (let at = 0; at < code.length;) {
    const pattern = text ? templateText : token;
    pattern.lastIndex = at;
    const part = pattern.exec(code)![0];
    const behind = code.slice(at + part.length);
    const front = code.slice(Math.max(0, at - 2), at);
    at += part.length;
    if (text) {
      text = false;
      if (part.endsWith("{")) {
        templates.push(scopes.length);
      }
      out += part;
      [before, previous] = [previous, part.slice(-1)];
      continue;
    }
    if (part === "|" || part === "}" && templates[templates.length - 1] === scopes.length) {
      text = true;
      if (part === "}") {
        templates.pop();
      }
      out += part;
      continue;
    }
    if (/^\s/.test(part)) {
      out += part;
      continue;
    }
    const scope = scopes[scopes.length - 1];
    const attached = !/\s$/.test(front) && front !== "";
    let renamed = part;
    if (part === "[") {
      scopes.push({ row: true, where: false, mode: "" });
    } else if (part === "(") {
      if (attached) {
        // the arguments of a function are named with = too
        const named = /^[a-z]/.test(previous) && !CONSTRUCTORS.test(before) && !/^(xsdbool|boolc)$/.test(previous);
        scopes.push({ row: before === "VALUE" || named, where: false, mode: "", filter: before === "FILTER" ? "table" : undefined });
      } else if (scope.mode === "mapping" || scope.mode === "default") {
        scopes.push({ row: false, where: false, mode: "mapping" });
      } else if (scope.mode === "condition" && /^(UNTIL|WHILE|AND|OR|NOT|\()$/.test(previous)) {
        scopes.push({ row: false, where: false, mode: "" });
      } else {
        scope.mode = scope.mode === "condition" ? "" : scope.mode;
        const where = previous === "WHERE" || scope.where;
        scopes.push({ row: !where && (scope.row || previous === "BY"), where, mode: "" });
      }
    } else if (part === ")" || part === "]") {
      scopes.pop();
    } else if (part === "." && scopes.length === 1) {
      scope.where = false;
      scope.key = false;
    } else if (part === "KEY" && /^(WITH|TABLE)$/.test(previous)) {
      scope.key = true;
    } else if (scope.filter !== undefined && /^(EXCEPT|IN|WHERE)$/.test(part)) {
      scope.filter = part === "IN" ? "in" : scope.filter;
      scope.where = part === "WHERE";
    } else if (part === "MAPPING" || part === "EXCEPT") {
      scope.mode = "mapping";
    } else if (part === "DEFAULT" && scope.mode === "mapping") {
      scope.mode = "default";
    } else if (part === "LET") {
      scope.mode = "helpers";
    } else if (part === "IN" && scope.mode === "helpers" || part === "FOR") {
      scope.mode = "";
    } else if (part === "UNTIL" || part === "WHILE") {
      scope.mode = "condition";
    } else if (part === "WHERE" && scopes.length === 1) {
      scope.where = true;
    } else if (/^<\w+>$/.test(part)) {
      renamed = `<${part.slice(1, -1)}_${n}>`;
    } else if (/^([a-z]\w*|[A-Z])$/.test(part) && !FIXED_NAMES.test(part) && !/\S-$|->$/.test(front)) {
      if (scope.mode === "default" && behind.startsWith(" = ")) {
        scope.mode = "mapping";
      }
      if (scope.filter !== undefined && scope.where && (scope.filter === "in" || /^(WHERE|AND)$/.test(previous))) {
        renamed = part;
      } else if (behind.startsWith("(") && !/^\(\w+\)/.test(behind)) {
        // a call or a constructor; w(x), with no blank, is a subfield
        renamed = CONSTRUCTORS.test(previous) ? typeOf(part) : part;
      } else if (previous === "TYPE" || before === "REF" && previous === "TO"
        || before === "RANGE" && previous === "OF" && /\bTYPE RANGE OF \w+$/.test(code.slice(0, at))) {
        renamed = typeOf(part);
      } else if (previous === "KEY" || previous === "TRANSPORTING" || scope.key && behind.startsWith(" = ")
        || scope.mode === "mapping" || previous === "BY" && code.startsWith("SORT ")
        || scope.row && scope.mode === "" && previous !== "FOR" && behind.startsWith(" = ")
        || scope.where && /^(WHERE|AND|OR|NOT|\()$/.test(previous) && /^ ([<>=]|[A-Z]{2})/.test(behind)) {
        renamed = part;
      } else {
        renamed = `${part}_${n}`;
      }
    }
    out += renamed;
    [before, previous] = [previous, part];
  }
  return out;
};

/** The cells of cond_switch.tsv in which abaplint gives # another type than that of the first result, with the position. */
const OTHER_FIRST_TYPE = new Map([
  ["DATA(u) = |[{ COND #( WHEN 1 = 2 THEN 'ab' ELSE 'cdefg' ) }]|.", "in a string template"],
  ["DATA(u) = |[{ COND #( WHEN 1 = 2 THEN 1 ELSE '2.5' ) }]|.", "in a string template"],
  ["DATA(u) = |{ COND #( WHEN 1 = 1 THEN 5 ) WIDTH = 4 ALIGN = RIGHT }|.", "in a string template"],
  ["DATA(u) = |{ SWITCH #( x WHEN 1 THEN 'ab' ELSE 'cdef' ) }|.", "in a string template"],
  ["x = COND #( WHEN x = 0 THEN '1.5' ) + COND #( WHEN x = 0 THEN '1.5' ).",
    "in the first operand of a calculation"],
  ["x = SWITCH #( COND #( WHEN x = 1 THEN 'a' ELSE 'ab' ) WHEN 'ab' THEN 5 ELSE 6 ).",
    "in the operand of SWITCH"],
]);

/** Why a cell of cond_switch.tsv, for_reduce.tsv, corresponding.tsv, filter.tsv, ranges.tsv or string_table.tsv is not run, undefined for one that is. */
function conditionalNotRun(code: string): string | undefined {
  if (/\bTHROW\b/.test(code)) {
    return "THROW, which is not part of the milestone and which the compiler refuses";
  }
  if (/\bNEW /.test(code)) {
    return "waits for NEW";
  }
  if (/\b(THEN|ELSE) LET\b/.test(code)) {
    return "abaplint does not parse LET behind THEN and ELSE (arcanist123/abaplint#151)";
  }
  if (/\bEXACT \S+\( LET\b/.test(code)) {
    return "abaplint does not parse LET in EXACT (arcanist123/abaplint#152)";
  }
  if (/\b(?:LET h|INIT s) = '(\w+)'.*\b(?:LET h|INIT s) = '(?!\1')/.test(code)) {
    return "abaplint refuses a helper field used again with another length (arcanist123/abaplint#153)";
  }
  if (/^(LOOP AT COND|APPEND LINES OF (COND|FILTER)) #/.test(code)) {
    return "abaplint gives # no type behind LOOP AT and LINES OF (arcanist123/abaplint#154)";
  }
  if (/\[ (COND|REDUCE) #/.test(code)) {
    return "abaplint gives # in the index of a table expression the type of the row (arcanist123/abaplint#155)";
  }
  if (/= - (COND|REDUCE) /.test(code)) {
    return "abaplint does not check a constructor expression behind a sign (arcanist123/abaplint#156)";
  }
  if (/\bsy-datum\b/.test(code)) {
    return "reads sy-datum, which is not compiled yet";
  }
  if (/\bFOR <\w+> IN \S+ INDEX INTO\b/.test(code)) {
    return "abaplint refuses INDEX INTO behind FOR <fs> (arcanist123/abaplint#162)";
  }
  if (/\bFOR \w+ IN \S+ FROM \S+ INDEX INTO\b/.test(code)) {
    return "abaplint does not parse FROM in front of INDEX INTO (arcanist123/abaplint#140)";
  }
  if (/\bINIT\b[^()]* <\w+> TYPE\b/.test(code)) {
    return "abaplint does not parse INIT <fs> TYPE (arcanist123/abaplint#163)";
  }
  if (/\bREDUCE (i|string)\( INIT [^()]*\bTYPE (?!i\b)/.test(code)) {
    return "abaplint gives a variable of INIT x TYPE t the type of the REDUCE (arcanist123/abaplint#165)";
  }
  if (/\bFOR GROUPS( \w+)? OF \w+ IN GROUP\b/.test(code)) {
    return "abaplint does not parse FOR GROUPS ... IN GROUP (arcanist123/abaplint#164)";
  }
  if (/\bAS TEXT\b/.test(code)) {
    return "the order AS TEXT, which is not compiled yet";
  }
  if (/\bCONSTANTS: BEGIN OF\b/.test(code)) {
    return "a structured constant, which is not compiled yet";
  }
  if (/\bMAPPING\b.* = \w+ DISCARDING\b/.test(code)) {
    return "abaplint does not parse DISCARDING DUPLICATES in a mapping (arcanist123/abaplint#169)";
  }
  if (/\bFILTER [^ ]+\( .* USING KEY \w+ EXCEPT\b/.test(code)) {
    return "abaplint does not parse EXCEPT behind USING KEY in FILTER (arcanist123/abaplint#170)";
  }
  if (/\bSPLIT .* INTO TABLE (DATA|FINAL)\(/.test(code)) {
    return "abaplint gives the inline table of SPLIT ... INTO TABLE no table kind and no primary key (arcanist123/abaplint#175)";
  }
  if (/= (CONV|EXACT) \w+\( FILTER\b/.test(code)) {
    return "CONV and EXACT of a table of another kind, which are not compiled yet";
  }
  const position = OTHER_FIRST_TYPE.get(code);
  if (position !== undefined) {
    return `abaplint does not give # the type of the first result ${position} (arcanist123/abaplint#157)`;
  }
  return undefined;
}

/** The tables, grouped as the test files run them. */
/**
 * The cells of reference.tsv: the code (t the table, w the work area, x a variable of type i; the code declares its own
 * field symbols <f> and <g>, data references d and e, a table u, a constant c), the type of t and its value, the type
 * of w and its value (empty where the code has none), the expected result: t, w and x afterwards (x where the code
 * names it), each field symbol and data reference the code declares, then sy-subrc and sy-tabix behind the code, both
 * 99 before it. A field symbol is read behind the code into a variable of its own where it is assigned; a data
 * reference is a data object of the cell.
 * In itab_expression.tsv (expressions) the code may also declare a variable v, shown with the others, and a catchable
 * exception is followed by the data objects; a field symbol of such a cell was never assigned, so its flag tells so.
 * In secondary_key.tsv (keyed) the result starts with the passes of the first LOOP of the code, sy-tabix and the row it
 * took, logged as in itab_loop.tsv, and t is followed by its rows in the order of each secondary key, read by LOOP ...
 * USING KEY behind the code, behind a catchable exception too.
 * In value_constructor.tsv (constructed) the code may declare a variable u, the passes of a LOOP are called trace, and a
 * name in front of = inside parentheses or brackets is a component, not a data object of the cell.
 * In cond_switch.tsv, for_reduce.tsv, corresponding.tsv and filter.tsv (conditional) every variable is renamed (renameCell), also those of LET, FOR
 * and INIT. A LOOP over groups has the trace of group_by.tsv.
 * In ranges.tsv (ranges) the code declares the ranges table d, shown with u and the field symbols but no other variable it
 * declares, and may declare types of its own with TYPES, which are renamed as its variables are.
 */
const referenceCells = (file: string, contrasts: boolean, expressions = false, secondaryKeys = false,
  constructed = false, conditional = false, ranges = false): Table => {
  const REFERENCE_TYPES = cellFileTypes(file);
  return {
    columns: 6,
    expected: 1,
    cell([code, typeT, valueT, typeW, valueW], want, n): Cell {
      if (want === "SYNTAX") {
        return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
      }
      const reason = conditional ? conditionalNotRun(code) : undefined;
      if (reason !== undefined) {
        return { notRun: reason };
      }
      if (conditional && /=(nonunique|unique|hashed):s>/.test(REFERENCE_TYPES.get(typeT) ?? "")) {
        return { notRun: "a secondary key with a structure as its component, which is not compiled yet" };
      }
      const keyed = secondaryKeys
        || constructed && (/\bLOOP AT\b/.test(code) || / \w+=\w+:/.test(REFERENCE_TYPES.get(typeT) ?? ""));
      if (want.startsWith("EXC:") && !expressions) {
        return { notRun: "a field symbol after a catchable exception, which the reads behind the code do not reach" };
      }
      if (keyed && /(^|\. )(DELETE t|MODIFY t FROM \S+)\./.test(code)) {
        return { notRun: "an ambiguous statement, which abap2go refuses (docs/abaplint_ambiguous_parsing.md)" };
      }
      if (constructed && /^t = w = VALUE #\( x = /.test(code)) {
        return { notRun: "abaplint gives # behind two targets the type of the first one, not of the last (arcanist123/abaplint#149)" };
      }
      if (contrasts && !/<\w+>|REF TO|REF #|REFERENCE/.test(code)) {
        return { notRun: "a contrast without field symbols and references, run end to end in itab_loop.tsv" };
      }
      const types = new CellTypes(REFERENCE_TYPES, n);
      const [rc, tabix] = [`rc_${n}`, `tabix_${n}`];
      // the types are declared as they are used, so types.setup is complete only afterwards
      const data = [declare(`x_${n}`, "i")];
      if (typeT !== "") {
        data.push(`DATA t_${n} TYPE ${types.abap(typeT)}.`, ...types.assign(`t_${n}`, typeT, valueT));
      }
      if (typeW !== "") {
        data.push(`DATA w_${n} TYPE ${types.abap(typeW)}.`, ...types.assign(`w_${n}`, typeW, valueW));
      }
      const saved = `saved_${n}`;
      const keys = keyed ? types.secondary(typeT) : [];
      // in ranges.tsv the first LOOP may run over a table the code declares: the rows it takes go into a table like that one
      const looped = ranges && keyed ? /(?:^|\. )LOOP AT (\w+)/.exec(code)?.[1] : undefined;
      const other = looped !== undefined && looped !== "t";
      if (keyed) {
        const row = types.row(typeT);
        data.push(declare(saved, "i"), `DATA pt_${n} TYPE STANDARD TABLE OF i WITH EMPTY KEY.`, `DATA kw_${n} TYPE ${row}.`,
          ...[...other ? [] : [`pw_${n}`], ...keys.map(k => `k${k}_${n}`)]
            .map(name => `DATA ${name} TYPE STANDARD TABLE OF ${row} WITH EMPTY KEY.`));
      }
      const variables = /(?<=^|[ (])(?<!(?:KEY|WHERE|COMPARING|TRANSPORTING|AND|OR) )(w2|[twxudecyv])(?=[ .)-]|$)|(?<=(?:^|[ (]))[tw](?=\[)/g;
      const own = new Set(ranges ? [...code.matchAll(/\bTYPES (\w+)/g)].map(m => m[1]) : []);
      const typeOf = (name: string) => own.has(name) ? `${name}_${n}` : REFERENCE_TYPES.has(name) ? types.abap(name) : name;
      // the names of the cell renamed outside literals, the types it names by their ABAP names
      const renamed = conditional ? renameCell(code, n, typeOf) : (constructed ? markComponents(code) : code).split(/('[^']*'|`[^`]*`)/).map((part, i) => i % 2 === 1 ? part
        // w2 becomes wb: CellTypes names the rows it fills w2_n; a row component after KEY, WHERE, COMPARING,
      // TRANSPORTING, AND or OR keeps its name
        : part.replace(variables, (name: string, _: string | undefined, at: number, text: string) =>
          // v = 20 within a statement names a component in a row specification
          expressions && /^v = /.test(text.slice(at)) && !/\.\s*$/.test(text.slice(0, at)) ? name : `${name === "w2" ? "wb" : name}_${n}`)
          .replace(/<([fgh])>/g, `<$1_${n}>`)
          .replace(/\bTYPE (REF TO )?(\w+)/g, (_, ref, name) => `TYPE ${ref ?? ""}${types.abap(name)}`)
          .replace(/\b(VALUE|CONV|REF) (\w+)\(/g, (_, keyword, name) => `${keyword} ${types.abap(name)}(`)).join("").replace(/\u0001/g, "");
      const statements = (renamed.match(/(?:'[^']*'|`[^`]*`|[^.'`])+\./g) ?? []).map(s => s.trim());
      const first = keyed ? statements.findIndex(s => s.startsWith("LOOP AT")) : -1;
      let passRows = false;
      // LOOP ... REFERENCE INTO: the row the reference points at, behind ->
      let passReference = false;
      // the loop runs over groups; groupTarget: which are bound to a target of their own
      let groups = false;
      let groupTarget = false;
      if (first >= 0) {
        const m = /(?<!REFERENCE )(?:INTO|ASSIGNING) (?:[\w-]+\()?(<?\w+>?)/.exec(statements[first]);
        passRows = m !== null;
        groups = statements[first].includes(" GROUP BY ");
        const bound = / GROUP BY .*(?:INTO|ASSIGNING) (?:[\w-]+\()(<?\w+>?)/.exec(statements[first])?.[1];
        groupTarget = bound !== undefined;
        const reference = constructed && m === null ? /REFERENCE INTO (?:DATA\()?(\w+)/.exec(statements[first]) : null;
        if (reference !== null) {
          passRows = passReference = true;
        }
        const row = reference !== null ? [`APPEND ${reference[1]}->* TO pw_${n}.`] : m === null ? [] : [`APPEND ${m[1]} TO pw_${n}.`];
        statements.splice(first + 1, 0, ...other ? [`DATA pw_${n} LIKE ${looped}_${n}.`] : [], `${saved} = sy-tabix.`,
          `APPEND ${saved} TO pt_${n}.`,
          ...(groupTarget && m![1].startsWith("<") ? [`IF ${m![1]} IS ASSIGNED.`, ...row, "ENDIF."] : row),
          ...(groupTarget ? [`DATA(kv_${n}) = ${bound}.`, `DATA kt_${n} LIKE STANDARD TABLE OF kv_${n} WITH EMPTY KEY.`,
            `APPEND kv_${n} TO kt_${n}.`] : []), `sy-tabix = ${saved}.`);
      }
      // the class of the exception the cell expects, caught so that the keys and the field symbols are read behind it
      const caught = keyed || constructed && code.includes("FIELD-SYMBOL") ? /^EXC:(\w+)/.exec(want)?.[1] : undefined;
      const orders = keys.flatMap(k => [`LOOP AT t_${n} INTO kw_${n} USING KEY ${k}.`, `APPEND kw_${n} TO k${k}_${n}.`, "ENDLOOP."]);
      // the field symbols and data references the code declares, in the order of their first declaration
      const declared: string[] = [];
      const shown = ranges ? /FIELD-SYMBOLS (<\w+>)|FIELD-SYMBOL\((<\w+>)\)|DATA (d) (?:TYPE|LIKE) |DATA\((u)\)|DATA (u) TYPE/g
        : /FIELD-SYMBOLS (<\w+>)|FIELD-SYMBOL\((<\w+>)\)|DATA ([de]) TYPE REF TO|(?:DATA|FINAL)\(([devu])\)|DATA (u) TYPE/g;
      for (const m of code.matchAll(shown)) {
        const name = m[1] ?? m[2] ?? m[3] ?? m[4] ?? (conditional ? m[5] : undefined);
        if (name !== undefined && !declared.includes(name) && (name !== "v" || expressions)) {
          declared.push(name);
        }
      }
      const fieldSymbols = declared.filter(name => name.startsWith("<"));
      const read = fieldSymbols.flatMap(name => {
        const f = name.slice(1, -1);
        return [`IF <${f}_${n}> IS ASSIGNED.`, `  fa_${f}_${n} = 'X'.`, `  DATA(fv_${f}_${n}) = <${f}_${n}>.`, "ENDIF."];
      });
      const namesX = /(^|[^\w'-])x([^\w'-]|$)/.test(code.replace(/'[^']*'|`[^`]*`/g, "''"));
      const result = (run: CellRun) => {
        const parts: string[] = [];
        if (first >= 0) {
          const rows = splitItems(unwrap(run.value(`pw_${n}`), "<", ">"));
          const passes = splitItems(unwrap(run.value(`pt_${n}`), "<", ">"));
          const keyValues = groupTarget ? splitItems(unwrap(run.value(`kt_${n}`), "<", ">")) : [];
          parts.push(`${constructed ? "trace" : "passes"}=<${passes.map((p, i) => groupTarget
            ? `G${p}:${keyValues[i]} ROW:${rows[i] ?? "unassigned"}`
            : `${groups ? "G" : ""}${p}${passRows ? `:${passReference ? "->" : ""}${rows[i]}` : ""}`).join(" ")}>`);
        }
        if (typeT !== "") {
          parts.push(`t=${run.value(`t_${n}`)}`);
        }
        keys.forEach(k => parts.push(`${k}=${run.value(`k${k}_${n}`)}`));
        if (typeW !== "") {
          parts.push(`w=${run.value(`w_${n}`)}`);
        }
        if (namesX) {
          parts.push(`x=${run.value(`x_${n}`)}`);
        }
        for (const name of declared) {
          if (name.startsWith("<")) {
            const f = name.slice(1, -1);
            parts.push(`${name}=${run.value(`fa_${f}_${n}`) === "[X]" ? run.value(`fv_${f}_${n}`) : "unassigned"}`);
          } else {
            parts.push(`${name}=${run.value(`${name}_${n}`)}`);
          }
        }
        const end = caught !== undefined && run.end === "" && run.value(`exc_${n}`) === "[X]" ? `EXC:${caught}` : run.end;
        return end !== "" ? `${end},${parts.join(" ")}`
          : `${parts.join(" ")} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`;
      };
      return {
        setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i"),
          ...fieldSymbols.map(name => declare(`fa_${name.slice(1, -1)}_${n}`, "c1")),
          ...(caught !== undefined ? [declare(`exc_${n}`, "c1")] : [])],
        tested: ["sy-subrc = 99.", "sy-tabix = 99.", ...(caught !== undefined ? ["TRY."] : []), ...statements,
          `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`,
          ...(caught !== undefined ? [`CATCH ${caught.toLowerCase()}.`, `exc_${n} = 'X'.`, "ENDTRY."] : []), ...orders, ...read],
        outcome: run => run.end === "" || expressions && run.end.startsWith("EXC:") ? result(run) : run.end,
      };
    },
  };
};
/** reference.tsv has contrasts without field symbols and references; in reference_component.tsv every type holds one. */
export const reference = referenceCells("reference.tsv", true);
export const referenceComponent = referenceCells("reference_component.tsv", false);
/** The cells of a table expression, read, written and pointed at. */
export const itabExpression = referenceCells("itab_expression.tsv", false, true);
/** The cells of a table with secondary keys. */
export const secondaryKey = referenceCells("secondary_key.tsv", false, true, true);

/** The cells of the constructor operator VALUE. */
export const valueConstructor = referenceCells("value_constructor.tsv", false, true, false, true);
/** The cells of the constructor operators COND and SWITCH and of LET. */
export const condSwitch = referenceCells("cond_switch.tsv", false, true, false, true, true);
/** The cells of FOR and of the constructor operator REDUCE. */
export const forReduce = referenceCells("for_reduce.tsv", false, true, false, true, true);
/** The cells of the component operator CORRESPONDING. */
export const corresponding = referenceCells("corresponding.tsv", false, true, false, true, true);
/** The cells of the constructor operator FILTER. */
export const filter = referenceCells("filter.tsv", false, true, false, true, true);
/** The cells of ranges tables and IN. */
export const ranges = referenceCells("ranges.tsv", false, true, false, true, true, true);
/** The cells of CONCATENATE LINES OF, SPLIT ... INTO TABLE and concat_lines_of( ). */
export const stringTable = referenceCells("string_table.tsv", false, true, false, true, true);

/**
 * The cells of control_level.tsv: the columns and the data objects of the result as in reference.tsv. Where the code has
 * a LOOP, the result starts with the trace: an entry as a pass starts (sy-tabix), as the block of an AT is entered
 * (FIRST, LAST, NEW(comp), END(comp)), behind a SUM and behind an ENDAT, each with what the target of the innermost LOOP
 * holds then. The entries go into a table of texts and the targets into a table per target, whose rows the entries of
 * that target take in their order.
 */
const CONTROL_LEVEL_TYPES = cellFileTypes("control_level.tsv");
export const controlLevel: Table = {
  columns: 6,
  expected: 1,
  cell([code, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (/\bNEW (#|\w+)\(/.test(code)) {
      return { notRun: "NEW, which is not compiled yet (step 9 of milestone 2)" };
    }
    if (/(^|\. )(DELETE t|MODIFY t FROM \S+)\./.test(code)) {
      return { notRun: "an ambiguous statement, which abap2go refuses (docs/abaplint_ambiguous_parsing.md)" };
    }
    const types = new CellTypes(CONTROL_LEVEL_TYPES, n);
    const [rc, tabix, saved, entry, trace] = [`rc_${n}`, `tabix_${n}`, `saved_${n}`, `entry_${n}`, `trace_${n}`];
    // the types are declared as they are used, so types.setup is complete only afterwards
    const data = [declare(`x_${n}`, "i"), declare(saved, "i"), declare(entry, "string"),
      `DATA ${trace} TYPE STANDARD TABLE OF string WITH EMPTY KEY.`,
      `DATA t_${n} TYPE ${types.abap(typeT)}.`, ...types.assign(`t_${n}`, typeT, valueT),
      `DATA w_${n} TYPE ${types.abap(typeW)}.`, ...types.assign(`w_${n}`, typeW, valueW)];
    // the names of the cell renamed outside literals, but not a component after AT NEW, AT END OF or WHERE
    const renamed = code.split(/('[^']*'|`[^`]*`)/).map((part, i) => i % 2 === 1 ? part
      : part.replace(/(?<=^|[ (])(?<!(?:NEW|OF|WHERE) )([twxudv])(?=[ .)-]|$)/g, `$1_${n}`)
        .replace(/<([fg])>/g, `<$1_${n}>`)
        .replace(/\bTYPE (\w+)/g, (_, name) => `TYPE ${types.abap(name)}`)
        .replace(/\bVALUE (\w+)\(/g, (_, name) => `VALUE ${types.abap(name)}(`)).join("");
    const statements = (renamed.match(/(?:'[^']*'|`[^`]*`|[^.'`])+\./g) ?? []).map(s => s.trim());
    // the target of each LOOP around a statement: the letter of its name, how it is read, "" for NO FIELDS
    const loops: { name: string; read: string; reference: boolean }[] = [];
    const logged = new Set<string>();
    const log = (text: string): string[] => {
      const { name, read } = loops[loops.length - 1];
      if (name !== "" && !logged.has(name)) {
        logged.add(name);
        data.push(`DATA l${name}_${n} ${name === "w" ? `LIKE STANDARD TABLE OF w_${n}`
          : `TYPE STANDARD TABLE OF ${types.row(typeT)}`} WITH EMPTY KEY.`);
      }
      return [`${saved} = sy-tabix.`, `${entry} = |{ ${text} }:${name}|.`, `APPEND ${entry} TO ${trace}.`,
        ...(name !== "" ? [`APPEND ${read} TO l${name}_${n}.`] : []), `sy-tabix = ${saved}.`];
    };
    const tested: string[] = [];
    for (const statement of statements) {
      tested.push(statement);
      if (statement.startsWith("LOOP AT ")) {
        const m = /(REFERENCE )?(?:INTO|ASSIGNING) (?:[\w-]+\()?(<?(\w)_\w+>?)/.exec(statement);
        const reference = m?.[1] !== undefined;
        loops.push(m === null ? { name: "", read: "", reference } : { name: m[3], read: reference ? `${m[2]}->*` : m[2], reference });
        tested.push(...log(saved));
      } else if (statement === "ENDLOOP.") {
        loops.pop();
      } else if (loops.length > 0) {
        const at = /^AT (?:(FIRST|LAST)|(NEW|END)(?: OF)? (\S+))\.$/.exec(statement);
        if (at !== null) {
          tested.push(...log(`\`${at[1] ?? `${at[2]}(${at[3]})`}\``));
        } else if (statement === "SUM." || statement === "ENDAT.") {
          tested.push(...log(`\`${statement.slice(0, -1)}\``));
        }
      }
    }
    const declared = [...new Set([...code.matchAll(/FIELD-SYMBOL\((<\w>)\)|DATA\((d)\)/g)].map(m => m[1] ?? m[2]))];
    const fieldSymbols = declared.filter(name => name.startsWith("<")).map(name => name[1]);
    const read = fieldSymbols.flatMap(f =>
      [`IF <${f}_${n}> IS ASSIGNED.`, `  fa_${f}_${n} = 'X'.`, `  DATA(fv_${f}_${n}) = <${f}_${n}>.`, "ENDIF."]);
    const namesX = /(^|[^\w'-])x([^\w'-]|$)/.test(code.replace(/'[^']*'|`[^`]*`/g, "''"));
    const references = /REFERENCE INTO/.test(code);
    const result = (run: CellRun) => {
      const parts: string[] = [];
      if (code.includes("LOOP AT")) {
        const rows = new Map([...logged].map(name => [name, splitItems(unwrap(run.value(`l${name}_${n}`), "<", ">"))]));
        const entries = splitItems(unwrap(run.value(trace), "<", ">")).map(item => {
          const [, text, name] = /^(.*):(\w?)$/.exec(unbracket(item))!;
          return name === "" ? text : `${text}:${references && name === "d" ? "->" : ""}${rows.get(name)!.shift()}`;
        });
        parts.push(`trace=<${entries.join(" ")}>`);
      }
      parts.push(`t=${run.value(`t_${n}`)}`, `w=${run.value(`w_${n}`)}`);
      if (namesX) {
        parts.push(`x=${run.value(`x_${n}`)}`);
      }
      for (const name of declared) {
        const f = name[1];
        parts.push(name === "d" ? `d=${run.value(`d_${n}`)}`
          : `${name}=${run.value(`fa_${f}_${n}`) === "[X]" ? run.value(`fv_${f}_${n}`) : "unassigned"}`);
      }
      return run.end !== "" ? `${run.end},${parts.join(" ")}`
        : `${parts.join(" ")} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`;
    };
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i"),
        ...fieldSymbols.map(f => declare(`fa_${f}_${n}`, "c1"))],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", ...tested, `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`, ...read],
      outcome: run => run.end === "" || run.end.startsWith("EXC:") ? result(run) : run.end,
    };
  },
};

/**
 * The cells of group_by.tsv: the columns and the data objects of the result as in control_level.tsv. The trace has an
 * entry as each pass of a loop starts: sy-tabix and the target of its rows, or for a loop over groups G and sy-tabix,
 * and what is bound to the group, and behind that, where it is the key, ROW and the target of the rows. What a target
 * holds goes into a table per target, an entry names that table; a reference or a field symbol that points at nothing has
 * an entry without a row.
 */
const GROUP_BY_TYPES = cellFileTypes("group_by.tsv");
export const groupBy: Table = {
  columns: 6,
  expected: 1,
  cell([code, typeT, valueT, typeW, valueW], want, n): Cell {
    if (want === "SYNTAX") {
      return { notRun: "a syntax error with static types, which abap2go assumes valid ABAP does not have" };
    }
    if (/\bNEW (#|\w+)\(/.test(code)) {
      return { notRun: "NEW, which is not compiled yet (step 9 of milestone 2)" };
    }
    if (code.includes("TYPE REF TO data")) {
      return { notRun: "a reference variable of the generic type data, which is not compiled yet" };
    }
    const types = new CellTypes(GROUP_BY_TYPES, n);
    const caught = /^EXC:(\w+)/.exec(want)?.[1];
    const [rc, tabix, saved, entry, trace] = [`rc_${n}`, `tabix_${n}`, `saved_${n}`, `entry_${n}`, `trace_${n}`];
    const data = [declare(`x_${n}`, "i"), declare(saved, "i"), declare(entry, "string"),
      `DATA ${trace} TYPE STANDARD TABLE OF string WITH EMPTY KEY.`,
      `DATA t_${n} TYPE ${types.abap(typeT)}.`, ...types.assign(`t_${n}`, typeT, valueT),
      `DATA w_${n} TYPE ${types.abap(typeW)}.`, ...types.assign(`w_${n}`, typeW, valueW)];
    // the names of the cell renamed outside literals, but not the components of a key or of a table expression
    let depth = 0;
    const renamed = code.split(/('[^']*'|`[^`]*`)/).map((part, i) => i % 2 === 1 ? part
      : part.replace(/[(\[\])]|(?<=^|[ (])(?:[twxuvdekm]|kr|k2)(?=[ .)\-[]|$)/g, (token, at: number) => {
        if (/[(\[]/.test(token)) {
          depth++;
        } else if (/[\])]/.test(token)) {
          depth--;
        } else if (depth === 0 || !part.slice(at + token.length).startsWith(" = ")) {
          return `${token}_${n}`;
        }
        return token;
      }).replace(/<([a-z])>/g, `<$1_${n}>`)
        .replace(/\bTYPE (?!c LENGTH|REF)(\w+)/g, (_, name) => `TYPE ${types.abap(name)}`)).join("");
    const statements = (renamed.match(/(?:'[^']*'|`[^`]*`|[^.'`])+\./g) ?? []).map(s => s.trim());
    // the targets of the loops by how they are written
    const logged = new Map<string, number>();
    const log = (text: string, binding: string): string[] => {
      const m = /(REFERENCE )?(?:INTO|ASSIGNING) (?:[\w-]+\()?(<?\w+>?(?:-\w+)?)/.exec(binding);
      const end = [`APPEND ${entry} TO ${trace}.`, `sy-tabix = ${saved}.`];
      if (m === null) {
        return [`${saved} = sy-tabix.`, `${entry} = |${text}:|.`, ...end];
      }
      const [, reference, target] = m;
      const first = !logged.has(target);
      if (first) {
        logged.set(target, logged.size);
      }
      const value = `value${logged.get(target)}_${n}`;
      const copy = [
        ...(reference ? [`ASSIGN ${target}->* TO ${first ? `FIELD-SYMBOL(<${value}>)` : `<${value}>`}.`] : []),
        `${first ? `DATA(${value})` : value} = ${reference ? `<${value}>` : target}.`,
        ...(first ? [`DATA log${value} LIKE STANDARD TABLE OF ${value} WITH EMPTY KEY.`] : []),
        `APPEND ${value} TO log${value}.`];
      const set = `${entry} = |${text}:${logged.get(target)}${reference ? "r" : ""}|.`;
      const unset = `${entry} = |${text}:${reference ? "initial" : "unassigned"}|.`;
      const there = reference ? `${target} IS BOUND` : target.startsWith("<") ? `${target} IS ASSIGNED` : "";
      return [`${saved} = sy-tabix.`,
        ...(there === "" ? [...copy, set] : [`IF ${there}.`, ...copy, set, "ELSE.", unset, "ENDIF."]), ...end];
    };
    const tested: string[] = [];
    for (const statement of statements) {
      tested.push(statement);
      if (statement.startsWith("LOOP AT ")) {
        const [rows, group] = statement.split(" GROUP BY ");
        const key = /(?:REFERENCE INTO|INTO|ASSIGNING) \S+\.$/.exec(group ?? "");
        const number = `{ ${saved} }`;
        tested.push(...log(group === undefined ? number : `G${number}`, key === null ? rows : key[0]),
          ...(key === null ? [] : log("ROW", rows)));
      }
    }
    const names = /FIELD-SYMBOLS (<\w+>)|FIELD-SYMBOL\((<\w+>)\)|DATA (kr?) TYPE|DATA\((d|e|kr?|k2)\)/g;
    const declared = [...new Set([...code.matchAll(names)].map(m => m[1] ?? m[2] ?? m[3] ?? m[4]))].filter(name => name !== "<t>");
    const fieldSymbols = declared.filter(name => name.startsWith("<")).map(name => name[1]);
    const read = fieldSymbols.flatMap(f =>
      [`IF <${f}_${n}> IS ASSIGNED.`, `  fa_${f}_${n} = 'X'.`, `  DATA(fv_${f}_${n}) = <${f}_${n}>.`, "ENDIF."]);
    const namesX = /(^|[^\w'-])x([^\w'-]|$)/.test(code.replace(/'[^']*'|`[^`]*`/g, "''"));
    const result = (run: CellRun) => {
      const parts: string[] = [];
      const rows = [...logged.values()].map(i => splitItems(unwrap(run.value(`logvalue${i}_${n}`), "<", ">")));
      const entries = splitItems(unwrap(run.value(trace), "<", ">")).map(item => {
        const [, text, holds] = /^(.*):(\w*)$/.exec(unbracket(item))!;
        const m = /^(\d+)(r?)$/.exec(holds);
        return holds === "" ? text : `${text}:${m === null ? holds : (m[2] === "" ? "" : "->") + rows[Number(m[1])].shift()}`;
      });
      parts.push(`trace=<${entries.join(" ")}>`, `t=${run.value(`t_${n}`)}`, `w=${run.value(`w_${n}`)}`);
      if (namesX) {
        parts.push(`x=${run.value(`x_${n}`)}`);
      }
      for (const name of declared) {
        const f = name[1];
        parts.push(!name.startsWith("<") ? `${name}=${run.value(`${name}_${n}`)}`
          : `${name}=${run.value(`fa_${f}_${n}`) === "[X]" ? run.value(`fv_${f}_${n}`) : "unassigned"}`);
      }
      const end = caught !== undefined && run.end === "" && run.value(`exc_${n}`) === "[X]" ? `EXC:${caught}` : run.end;
      return end !== "" ? `${end},${parts.join(" ")}`
        : `${parts.join(" ")} sy-subrc=${run.value(rc)} sy-tabix=${run.value(tabix)}`;
    };
    return {
      setup: [...types.setup, ...data, declare(rc, "i"), declare(tabix, "i"),
        ...fieldSymbols.map(f => declare(`fa_${f}_${n}`, "c1")),
        ...(caught !== undefined ? [declare(`exc_${n}`, "c1")] : [])],
      tested: ["sy-subrc = 99.", "sy-tabix = 99.", ...(caught !== undefined ? ["TRY."] : []), ...tested,
        `${rc} = sy-subrc.`, `${tabix} = sy-tabix.`,
        ...(caught !== undefined ? [`CATCH ${caught.toLowerCase()}.`, `exc_${n} = 'X'.`, "ENDTRY."] : []), ...read],
      outcome: run => run.end === "" || run.end.startsWith("EXC:") ? result(run) : run.end,
    };
  },
};

export const GROUPS: Record<string, Record<string, Table>> = {
  functions: {
    "case_functions.tsv": builtInFunction("string"),
    "case_translate.tsv": substringTarget,
    "case_lower.tsv": caseLower,
    "length_functions.tsv": builtInFunction("i"),
    "extremum_functions.tsv": builtInFunction("string"),
    "distance.tsv": builtInFunction("i"),
    "parts_functions.tsv": builtInFunction("string"),
    "substring_search.tsv": builtInFunction("string"),
    "condense_functions.tsv": builtInFunction("string"),
    "shift_functions.tsv": builtInFunction("string"),
    "translate_functions.tsv": builtInFunction("string"),
    "condense_statement.tsv": statementOn(false),
    "shift_statement.tsv": statementOn(true),
    "translate_statement.tsv": statementOn(false),
    "overlay_statement.tsv": statementOn(true),
    "concatenate_statement.tsv": statementOn(true),
    "clear_statement.tsv": statementOn(false),
    "split_statement.tsv": splitStatement,
    "segment_function.tsv": builtInFunction("string"),
    "find_functions.tsv": builtInFunction("i"),
    "count_functions.tsv": builtInFunction("i"),
    "contains_functions.tsv": predicateFunction,
    "replace_functions.tsv": builtInFunction("string"),
    "escape_functions.tsv": escapeFunction,
    "bit_functions.tsv": builtInFunction("xstring"),
    "utclong_add_functions.tsv": builtInFunction("utclong"),
    "utclong_diff_functions.tsv": builtInFunction("decfloat34"),
    "utclong_diff_targets.tsv": typedFunction,
    "bit_statement.tsv": searchStatement,
    "bit_expression.tsv": typedFunction,
    "describe_field.tsv": describeStatement,
    "describe_targets.tsv": describeTarget,
    "describe_structure.tsv": describeStructure,
    "find_statement.tsv": searchStatement,
    "replace_statement.tsv": searchStatement,
  },
  conversion: {
    "conversion.tsv": conversion,
    "conversion_edges.tsv": conversion,
    "conversion_random.tsv": conversion,
    "conversion_target.tsv": conversion,
    "special_conversion.tsv": conversion,
    "exact_conversion.tsv": exact,
    "exact_extra.tsv": exact,
    "exact_target.tsv": exact,
    "exact_syntax.tsv": exactSyntax,
  },
  calculation: {
    "calculation.tsv": calculation,
    "calculation_contexts.tsv": calculation,
    "calculation_exact.tsv": calculation,
    "special_calculation.tsv": calculation,
  },
  comparison: {
    "comparison.tsv": comparison,
    "comparison_random.tsv": comparison,
    "special_comparison.tsv": comparison,
  },
  substring: {
    "substring.tsv": substring,
    "substring_target.tsv": substringTarget,
  },
  expressions: {
    "comparison_expr.tsv": expressions,
    "comparison_predicate_expr.tsv": expressions,
    "special_comparison_expr.tsv": expressions,
    "comparison_predicate.tsv": predicates,
    "comparison_predicate_random.tsv": predicates,
    "comparison_in.tsv": inTable,
    "comparison_in_random.tsv": inTable,
    "case_upper.tsv": caseMapping,
    "template.tsv": template,
    "template_options.tsv": template,
    "template_numbers.tsv": template,
    "template_xsd_alpha.tsv": template,
    "template_alpha_target.tsv": alphaTarget,
    "template_chain.tsv": chain,
    "template_literals.tsv": templateLiteral,
    "special_template.tsv": template,
    "template_session.tsv": templateSession,
    "template_timezone.tsv": templateSession,
    "value_literal.tsv": valueLiteral,
  },
  structures: {
    "structure.tsv": tableStatements,
    "itab.tsv": tableStatements,
    "structure_move.tsv": structureMove,
    "move_corresponding.tsv": moveCorresponding,
    "structure_comparison.tsv": structureComparison,
    "structure_initial.tsv": structureInitial,
    "structure_operand.tsv": structureOperand,
    "itab_types.tsv": itabTypes,
    "itab_insert.tsv": itabInsert,
    "itab_collect.tsv": itabCollect,
    "itab_read.tsv": itabRead,
    "itab_change.tsv": itabChange,
    "itab_loop.tsv": itabLoop,
    "itab_sort.tsv": itabSort,
    "itab_functions.tsv": itabFunctions,
    "reference.tsv": reference,
    "reference_component.tsv": referenceComponent,
    "itab_expression.tsv": itabExpression,
    "secondary_key.tsv": secondaryKey,
    "control_level.tsv": controlLevel,
    "group_by.tsv": groupBy,
    "value_constructor.tsv": valueConstructor,
    "cond_switch.tsv": condSwitch,
    "for_reduce.tsv": forReduce,
    "corresponding.tsv": corresponding,
    "filter.tsv": filter,
    "ranges.tsv": ranges,
    "string_table.tsv": stringTable,
  },
  datasets: {
    "datasets.tsv": datasetStatements,
  },
};

/**
 * The tables that do not run end to end: escape_units.tsv lists the result for one code unit and a format, which the
 * cells of escape_functions.tsv run end to end as texts.
 */
export const NOT_RUN = ["escape_units.tsv"];

