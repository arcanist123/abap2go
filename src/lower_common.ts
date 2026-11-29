import { Dump, DumpType, Node, SourceFile, Token } from "./dump/model";
import { InternalError, lowerAll, notCompiled, Where } from "./errors";
import { IRCalculate, IRData, IRLiteral, IRMove, IRSource, IRSubstring, IRSystemField, IRTarget, IRType, IRVariable } from "./ir";
import { calculation, isArithmetic, lowerArithmetic, unparenthesized } from "./lower_arith";

export type { Where };

export function position(node: Node): Where {
  return { file: node.file.name, row: node.first.row, col: node.first.col };
}

/** Comments and empty statements, which do nothing. */
export function isNoop(statement: Node): boolean {
  return statement.isStatement("Comment") || statement.isStatement("Empty");
}

/** A literal as written in the source. */
export interface Literal {
  /** A text field literal '...' (type c) or a string literal `...` (type string). */
  type: "c" | "string";
  /** Its characters, quotes removed and doubled quotes undone. A text field literal '' holds one blank. */
  value: string;
}

function textLiteral(literal: Node): Literal {
  const raw = literal.first.text;
  const quote = raw[0];
  const value = raw.slice(1, -1).split(quote + quote).join(quote);
  if (quote === "'") {
    return { type: "c", value: value === "" ? " " : value };
  }
  return { type: "string", value };
}

/**
 * Where the type of a variable comes from, as far as WRITE cares: a built-in type has the output length of
 * docs/spec/write.md, a data element brings its own.
 */
export type TypeOrigin =
  | { kind: "builtin" }
  | { kind: "data_element"; name: string }
  | { kind: "other"; text: string };

const BUILTIN_TYPE = /^(c|n|x|p|d|t|i|int8|f|decfloat16|decfloat34|string|xstring|utclong)$/i;

/**
 * The variables of one source file, typed by abaplint's syntax check and read from the dump. The compiler's types
 * come from there, so a type abaplint does not know is a build error, never a guess. b and s only come from DDIC
 * types (INT1, INT2).
 */
export class Variables {
  private readonly origins = new Map<string, TypeOrigin>();

  /** methods: the method names of the class being lowered, lower case; a method hides a built-in function. */
  constructor(readonly dump: Dump, private readonly file: SourceFile, private readonly methods: ReadonlySet<string> = new Set()) {}

  /** A method of this name is visible, so name( ) calls it, not a built-in function. */
  hasMethod(name: string): boolean {
    return this.methods.has(name.toLowerCase());
  }

  /** Records where the type of a declared variable comes from, from its DATA statement. */
  declare(name: string, statement: Node): void {
    const text = statement.concatTokens();
    const typeName = /\bTYPE\s+([^\s.]+)/i.exec(text)?.[1];
    let origin: TypeOrigin;
    if (/\bLIKE\b/i.test(text)) {
      origin = { kind: "other", text: "LIKE" };
    } else if (typeName === undefined || BUILTIN_TYPE.test(typeName)) {
      origin = { kind: "builtin" };
    } else if (this.dump.object("DTEL", typeName) !== undefined) {
      origin = { kind: "data_element", name: typeName.toUpperCase() };
    } else {
      origin = { kind: "other", text: typeName };
    }
    this.origins.set(name.toLowerCase(), origin);
  }

  /**
   * Refused unless WRITE formats the variable by the rules of docs/spec/write.md: a built-in type, or a
   * data element with the output length of its built-in type and no conversion exit (the sign flag of a domain
   * does not change the output).
   */
  checkWriteFormat(v: IRVariable, where: Where): void {
    const origin = this.origins.get(v.name) ?? { kind: "other", text: "an unknown declaration" };
    if (origin.kind === "builtin") {
      return;
    }
    if (origin.kind === "other") {
      throw notCompiled(`WRITE of ${v.name}: typed with ${origin.text}; only built-in types and data elements are compiled yet`, where);
    }
    const dtel = this.dump.object("DTEL", origin.name);
    const domainName = dtel?.attribute("DOMNAME") ?? "";
    const attributes = domainName === "" ? dtel : this.dump.object("DOMA", domainName);
    if (attributes === undefined) {
      throw notCompiled(`WRITE of ${v.name}: domain ${domainName} of data element ${origin.name} not found`, where);
    }
    const convexit = attributes.attribute("CONVEXIT");
    if (convexit !== "") {
      throw notCompiled(`WRITE of ${v.name}: conversion exit ${convexit} of data element ${origin.name} is not compiled yet`, where);
    }
    const builtin = outputLength(v.type);
    const outputLen = parseInt(attributes.attribute("OUTPUTLEN") || "0", 10);
    if (builtin === undefined || outputLen !== builtin) {
      throw notCompiled(`WRITE of ${v.name}: data element ${origin.name} has output length ${outputLen}, `
        + `only the output length of the built-in type (${builtin ?? "none"}) is compiled yet`, where);
    }
  }

  /** The variable that token names; refused if it is not a variable of the root. */
  find(token: Token, where: Where): IRVariable {
    const name = token.text;
    const found = this.dump.definitionAt(token);
    if (found === undefined) {
      throw new InternalError(`${name}: variable not found`, where);
    }
    // built-in data objects (abap_true, space, sy) and constants are not variables of the root
    if (found.token?.file !== this.file || found.meta.includes("read_only")) {
      throw notCompiled(`${name}: only variables declared with DATA in the root are compiled yet, not constants or built-in data objects`, where);
    }
    return { kind: "variable", name: name.toLowerCase(), type: irType(found.type, name, where) };
  }
}

/** The output length WRITE gives a built-in type (docs/spec/write.md); undefined for string and xstring. */
export function outputLength(t: IRType): number | undefined {
  switch (t.kind) {
    case "c": case "n": return t.length;
    case "x": return 2 * t.length;
    case "p": return 2 * t.length + (t.decimals > 0 ? 1 : 0);
    case "d": return 8;
    case "t": return 6;
    case "i": return 11;
    case "int8": return 20;
    case "b": return 3;
    case "s": return 6;
    case "f": case "decfloat16": return 24;
    case "decfloat34": return 46;
    case "utclong": return 30;
    case "string": case "xstring": return undefined;
  }
}

/** The elementary type abaplint gives a variable; any other is refused. */
export function irType(type: DumpType, name: string, where: Where): IRType {
  if (type.kind === "other") {
    throw notCompiled(`${name}: type ${type.text} is not compiled yet, only elementary types`, where);
  }
  return type;
}

const SIMPLE_NAME = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** A Source that is a literal, a variable or a subfield of a variable, perhaps in parentheses; any other is refused. */
/**
 * WRITE and out->write( ) of an f or a decimal floating point number are refused: either can hold an infinity or a
 * NaN, whose output is not specified (docs/spec/special_values.md). String templates will take their place.
 */
export function refuseSpecialOutput(value: IRSource, statement: string, where: Where): void {
  const k = value.type.kind;
  if (k === "f" || k === "decfloat16" || k === "decfloat34") {
    throw notCompiled(`${statement} of ${k} is not compiled: it can hold an infinity or a NaN, whose output is not specified`, where);
  }
}

export function lowerSource(node: Node, variables: Variables, where: Where, what: string): IRSource {
  const source = unparenthesized(node);
  const constant = source.children.length === 1 ? source.findDirectExpression("Constant") : undefined;
  if (constant !== undefined) {
    return lowerConstant(constant, where);
  }
  const text = source.concatTokens();
  if (SIMPLE_NAME.test(text)) {
    return variables.find(source.first, where);
  }
  const chain = source.children.length === 1 ? source.findDirectExpression("FieldChain") : undefined;
  if (chain !== undefined) {
    const field = lowerFieldChain(chain, variables, where);
    if (field !== undefined) {
      return field;
    }
  }
  throw notCompiled(`${what} ${text}: only a literal, a variable or a subfield is compiled yet`, where);
}

/**
 * A FieldChain that is a variable, with or without offset/length: the variable or its subfield; sy-index. undefined
 * for any other chain (components, other system fields, references, ...).
 */
export function lowerFieldChain(chain: Node, variables: Variables, where: Where): IRVariable | IRSubstring | IRSystemField | undefined {
  if (/^sy-index$/i.test(chain.concatTokens())) {
    return { kind: "system_field", name: "index", type: { kind: "i" } };
  }
  const [field, ...rest] = chain.children;
  if (!(field?.isExpression()) || !(field.isExpression("SourceField"))
      || !SIMPLE_NAME.test(field.concatTokens()) || !rest.every(isOffsetOrLength)) {
    return undefined;
  }
  const base = variables.find(field.first, where);
  return rest.length === 0 ? base : lowerSubstring(base, rest, variables, where);
}

function isOffsetOrLength(node: Node): boolean {
  return node?.isExpression()
    && (node.isExpression("FieldOffset") || node.isExpression("FieldLength"));
}

/** A Target that is a variable or a subfield of a flat variable; any other is refused. */
export function lowerTarget(target: Node, variables: Variables, where: Where): IRTarget {
  const [field, ...rest] = target.children;
  if (!(field?.isExpression()) || !(field.isExpression("TargetField"))
      || !SIMPLE_NAME.test(field.concatTokens()) || !rest.every(isOffsetOrLength)) {
    throw notCompiled(`${target.concatTokens()}: only a variable or a subfield is compiled as target yet`, where);
  }
  const base = variables.find(field.first, where);
  return rest.length === 0 ? base : lowerSubstring(base, rest, variables, where);
}

/**
 * The subfield of base given by its FieldOffset and FieldLength nodes. A subfield of a utclong, a static length of 0
 * in a flat field and static bounds outside a c or x field are reported by abaplint, static bounds outside an n, d
 * or t field by layer 2 (src/check/substring.ts). Offset/length access to a numeric field that passes both is valid
 * ABAP and not compiled yet.
 */
function lowerSubstring(base: IRVariable, nodes: (Node)[],
    variables: Variables, where: Where): IRSubstring {
  const offsetNode = nodes.find(n => n.isExpression() && n.isExpression("FieldOffset"));
  const lengthNode = nodes.find(n => n.isExpression() && n.isExpression("FieldLength"));
  const text = `${base.name}${nodes.map(n => n.concatTokens()).join("")}`;
  const size = flatLength(base.type);
  const flat = base.type.kind !== "string" && base.type.kind !== "xstring";
  if (flat && size === undefined) {
    throw notCompiled(`${text}: offset/length access to a field of type ${base.type.kind} is not compiled yet`, where);
  }

  // the offset or length: an integer or a variable
  const position = (node: Node | undefined): IRLiteral | IRVariable | undefined => {
    if (node === undefined) {
      return undefined;
    }
    const value = (node as Node).children.filter(c => !["+", "(", ")"].includes(c.concatTokens()));
    const valueText = value.map(c => c.concatTokens()).join("");
    if (/^\d+$/.test(valueText)) {
      return { kind: "literal", type: { kind: "i" }, value: String(parseInt(valueText, 10)) };
    }
    if (value.length === 1 && value[0]?.isExpression() && SIMPLE_NAME.test(valueText)) {
      return variables.find(value[0].first, where);
    }
    throw notCompiled(`${text}: only an integer or a variable is compiled as offset or length yet`, where);
  };
  const [offset, length] = lowerAll(() => position(offsetNode), () => position(lengthNode));

  const staticOffset = offset === undefined ? 0 : offset.kind === "literal" ? parseInt(offset.value, 10) : undefined;
  const staticLength = length?.kind === "literal" ? parseInt(length.value, 10) : undefined;

  // only the rest of a field from a static offset has a length of its own that is known here
  const rest = size !== undefined && length === undefined && staticOffset !== undefined;
  const subLength = staticLength ?? (rest ? size - staticOffset : size);
  let type: IRType;
  switch (base.type.kind) {
    case "c": type = { kind: "c", length: subLength ?? 0 }; break;
    case "n": case "d": case "t": type = { kind: "n", length: subLength ?? 0 }; break;
    case "x": type = { kind: "x", length: subLength ?? 0 }; break;
    default: type = base.type;
  }
  return { kind: "substring", base, offset, length, type };
}

/** The length in characters or bytes of a flat type with subfields. */
function flatLength(t: IRType): number | undefined {
  switch (t.kind) {
    case "c": case "n": case "x": return t.length;
    case "d": return 8;
    case "t": return 6;
  }
  return undefined;
}

/**
 * A number literal: type i within its range, beyond it type p without decimals, of length 8 for up to 15 digits and
 * length 16 for up to 31. Leading zeros and the sign do not count. More than 31 digits are reported by layer 2
 * (src/check/literals.ts).
 */
export function integerLiteral(digits: string): IRLiteral {
  const value = BigInt(digits);
  if (value >= -(2n ** 31n) && value < 2n ** 31n) {
    return { kind: "literal", type: { kind: "i" }, value: value.toString() };
  }
  const count = (value < 0n ? -value : value).toString().length;
  return { kind: "literal", type: { kind: "p", length: count <= 15 ? 8 : 16, decimals: 0 }, value: value.toString() };
}

/** A Constant: a text field literal, a string literal (no & chains) or a number literal (i, or p beyond i). */
export function lowerConstant(constant: Node, where: Where): IRLiteral {
  const text = constant.findDirectExpression("ConstantString");
  if (text !== undefined && text.children.length === 1) {
    const literal = textLiteral(text);
    return literal.type === "c"
      ? { kind: "literal", type: { kind: "c", length: literal.value.length }, value: literal.value } // UTF-16 code units
      : { kind: "literal", type: { kind: "string" }, value: literal.value };
  }
  const integer = constant.findDirectExpression("Integer");
  if (integer !== undefined) {
    return integerLiteral(integer.concatTokens().replace(/\s+/g, ""));
  }
  throw notCompiled(`${constant.concatTokens()}: this literal is not compiled yet`, where);
}

/** DATA name TYPE elementary [VALUE literal | VALUE IS INITIAL]. */
export function lowerData(statement: Node, variables: Variables, where: Where): IRData {
  const definitionName = statement.findFirstExpression("DefinitionName");
  if (definitionName === undefined) {
    throw notCompiled(`${statement.concatTokens()}: not compiled yet`, where);
  }
  const name = definitionName.concatTokens();
  const variable = variables.find(definitionName.first, where);
  variables.declare(name, statement);
  const valueNode = statement.findFirstExpression("Value");
  let value: IRLiteral | undefined;
  if (valueNode !== undefined && !/^VALUE\s+IS\s+INITIAL$/i.test(valueNode.concatTokens())) {
    const constant = valueNode.findDirectExpression("Constant");
    if (constant === undefined) {
      throw notCompiled(`${valueNode.concatTokens()}: only a literal is compiled as VALUE yet`, where);
    }
    value = lowerConstant(constant, where);
  }
  return { kind: "data", variable, value };
}

/**
 * target = source. with a variable as target and a literal, a variable or an arithmetic expression as source, and
 * target += -= *= /= source.
 */
export function lowerMove(statement: Node, variables: Variables, where: Where): IRMove | IRCalculate {
  const targets = statement.findDirectExpressions("Target");
  const sources = statement.findDirectExpressions("Source");
  const children = statement.children;
  const operator = children.slice(1, -2).map(c => c.concatTokens()).join("");
  if (targets.length !== 1 || sources.length !== 1 || targets[0].findDirectExpression("InlineData") !== undefined
      || !["=", "+=", "-=", "*=", "/="].includes(operator)) {
    throw notCompiled(`${statement.concatTokens()}: only variable = literal, variable or arithmetic expression is compiled yet`, where);
  }
  const target = () => lowerTarget(targets[0], variables, where);
  if (operator !== "=" || isArithmetic(sources[0])) {
    const [variable, expression] = lowerAll(target, () => lowerArithmetic(sources[0], variables, where));
    return calculation(variable, operator === "=" ? undefined : operator[0] as "+" | "-" | "*" | "/", expression);
  }
  const [variable, source] = lowerAll(target, () => lowerSource(sources[0], variables, where, "assignment of"));
  return { kind: "move", target: variable, source };
}
