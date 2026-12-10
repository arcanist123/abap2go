import { dtel } from "../harness";

// The types and operand values of the rule tables, written as ABAP.

/** b and s are declared through data elements of the types INT1 and INT2. */
export const DDIC = {
  ...dtel("ZBYTE", "<DATATYPE>INT1</DATATYPE><LENG>000003</LENG><OUTPUTLEN>000003</OUTPUTLEN>"),
  ...dtel("ZSHORT", "<DATATYPE>INT2</DATATYPE><LENG>000005</LENG><OUTPUTLEN>000006</OUTPUTLEN>"),
};

/** The ABAP type of a type name of the tables: pL.D, cN, nN, xN, b, s or the name of a built-in type. */
export function abapType(name: string): string {
  let m: RegExpExecArray | null;
  if ((m = /^p(\d+)\.(\d+)$/.exec(name)) !== null) {
    return `p LENGTH ${m[1]} DECIMALS ${m[2]}`;
  }
  if ((m = /^([cnx])(\d+)$/.exec(name)) !== null) {
    return `${m[1]} LENGTH ${m[2]}`;
  }
  if (/^(d|t|string|xstring|i|int8|f|decfloat16|decfloat34|utclong)$/.test(name)) {
    return name;
  }
  if (name === "b" || name === "s") {
    return name === "b" ? "zbyte" : "zshort";
  }
  throw new Error(`type ${name}`);
}

export const declare = (variable: string, type: string) => `DATA ${variable} TYPE ${abapType(type)}.`;

/** A string literal. */
function literal(text: string): string {
  const out = `\`${text.replace(/`/g, "``")}\``;
  if (out.length > 230) {
    throw new Error(`a literal of ${out.length} characters`);
  }
  return out;
}

/** The statements that move a text into a variable through a data object of the given type, which holds it first. */
function through(variable: string, type: string, text: string): string[] {
  const helper = `h${variable.replace(/-/g, "_")}`;
  return [`DATA ${helper} TYPE ${type}.`, `${helper} = ${literal(text)}.`, `${variable} = ${helper}.`];
}

/** The text that overflows into a special value (docs/spec/special_values.md, "Notation"). */
const OVERFLOWS: Record<string, string> = { "@+Inf": "1E400", "@-Inf": "-1E400", "@NaN": "NAN" };

/** The statements that give a variable a special value, as its notation says a program gets it. */
function special(variable: string, type: string, value: string): string[] {
  const caught = (statement: string) => ["TRY.", `    ${statement}`, "  CATCH cx_sy_conversion_overflow.", "ENDTRY."];
  const helper = `h${variable.replace(/-/g, "_")}`;
  const decimal = type === "decfloat16" || type === "decfloat34";
  if (value === "@-NaN") {
    if (decimal) {
      return [...special(variable, type, "@NaN"), `${variable} = - ${variable}.`];
    }
    return [declare(helper, "f"), ...special(helper, "f", "@+Inf"), `${variable} = ${helper} - ${helper}.`];
  }
  if (OVERFLOWS[value] === undefined || (type !== "f" && !decimal)) {
    throw new Error(`no special value ${value} of ${type}`);
  }
  if (type === "f") {
    return [...through(variable, "string", OVERFLOWS[value]).slice(0, 2), ...caught(`${variable} = ${helper}.`)];
  }
  if (type === "decfloat16" && value !== "@NaN") {
    return [declare(helper, "decfloat34"), `${helper} = ${literal(OVERFLOWS[value])}.`, ...caught(`${variable} = ${helper}.`)];
  }
  return [declare(helper, "f"), ...special(helper, "f", value), `${variable} = ${helper}.`];
}

/**
 * The statements that give an n any characters: a move from a c keeps the digits only, one from a d copies the
 * characters as they are, so they go through a d into the n, eight at a time. A run of equal pieces, such as the
 * blanks that pad a short value in a long n, is written in a loop, so that the program stays short.
 */
function characters(variable: string, length: number, value: string): string[] {
  const helper = `h${variable.replace(/-/g, "_")}`;
  const padded = value.padEnd(length);
  const out = [`DATA ${helper} TYPE d.`];
  for (let from = 0; from < length;) {
    const piece = padded.slice(from, from + 8);
    out.push(`DATA c${from}${helper} TYPE c LENGTH 8.`, `c${from}${helper} = ${literal(piece)}.`,
      `${helper} = c${from}${helper}.`);
    let run = 1;
    while (piece.length === 8 && padded.slice(from + 8 * run, from + 8 * run + 8) === piece) {
      run++;
    }
    if (run >= LOOP_RUN) {
      const offset = `o${from}${helper}`;
      out.push(`DATA ${offset} TYPE i.`, `${offset} = ${from}.`, `DO ${run} TIMES.`, `  ${variable}+${offset}(8) = ${helper}.`,
        `  ${offset} = ${offset} + 8.`, "ENDDO.");
      from += 8 * run;
    } else {
      const target = length <= 8 ? variable : `${variable}+${from}(${Math.min(8, length - from)})`;
      out.push(`${target} = ${helper}.`);
      from += 8;
    }
  }
  return out;
}

/** The pieces of a run that characters( ) writes in a loop rather than one by one. */
const LOOP_RUN = 4;

/**
 * The statements that give a declared variable the value of a cell, as the header of testdata/conversion.tsv sets it:
 * a c, n, d or t holds exactly the characters given, padded with blanks, any other type gets the text converted to
 * it.
 */
export function assign(variable: string, type: string, value: string): string[] {
  if (value.startsWith("@")) {
    return special(variable, type, value);
  }
  const n = /^n(\d+)$/.exec(type);
  if (n !== null) {
    const length = Number(n[1]);
    return value.length === length && /^\d*$/.test(value) ? through(variable, "string", value)
      : characters(variable, length, value);
  }
  if (type === "d") {
    return through(variable, "c LENGTH 8", value); // copied as it is
  }
  if (type === "t") {
    // a move from a shorter text fills up with zeros, so the helper holds all six characters
    return through(variable, "c LENGTH 6", value);
  }
  if (type === "utclong" && value === "") {
    return [];
  }
  if (type === "string" || /^c\d+$/.test(type)) {
    return [`${variable} = ${literal(value)}.`];
  }
  return through(variable, "string", value);
}

/** The declaration of a variable of a type of the tables and the statements that give it a value (see assign). */
export const operand = (variable: string, type: string, value: string) =>
  [declare(variable, type), ...assign(variable, type, value)];

/** text with the operand names given the number of the cell, outside literals. */
export function rename(text: string, names: string[], n: number): string {
  if (names.length === 0) {
    return text;
  }
  // not the type of a constructor expression, which can be named as an operand is
  const name = new RegExp(`(?<!\\b(?:CONV|EXACT) )\\b(${names.join("|")})\\b`, "g");
  return text.split(/('[^']*'|`[^`]*`)/).map((part, k) => k % 2 === 1 ? part : part.replace(name, `$1_${n}`)).join("");
}

/**
 * The TYPES statements of the types a constructor expression names, written as p8_2 or p8.2 or c10, and the
 * expression that names them.
 */
export function constructorTypes(text: string, n: number): { types: string[]; text: string } {
  const types = new Map<string, string>();
  const out = text.replace(/\b(CONV|EXACT) (p\d+\.\d+|\w+)\(/g, (_, operator: string, name: string) => {
    const packed = /^p(\d+)[._](\d+)$/.exec(name);
    const sized = /^([cnx])(\d+)$/.exec(name);
    if (packed === null && sized === null) {
      return `${operator} ${name}(`;
    }
    const own = `${name.replace(".", "_")}_${n}`;
    const type = packed !== null ? `p LENGTH ${packed[1]} DECIMALS ${packed[2]}` : `${sized![1]} LENGTH ${sized![2]}`;
    types.set(own, `TYPES ${own} TYPE ${type}.`);
    return `${operator} ${own}(`;
  });
  return { types: [...types.values()], text: out };
}
