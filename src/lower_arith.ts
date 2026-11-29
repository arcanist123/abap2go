import { Node } from "./dump/model";
import { InternalError, lowerAll, notCompiled } from "./errors";
import { IRArithOp, IRCalculate, IRExpr, IRLiteral, IRTarget } from "./ir";
import { integerLiteral, lowerConstant, lowerFieldChain, lowerSource, Variables, Where } from "./lower_common";

const OPERATORS: Record<string, IRArithOp> = {
  "+": "+", "-": "-", "*": "*", "/": "/", "DIV": "DIV", "MOD": "MOD", "**": "**",
};

const FUNCTIONS = new Set(["abs", "sqrt", "ipow", "strlen"]);

/**
 * source without the parentheses around a single data object, which are expected to change nothing: ( c ) is the data
 * object c, not an arithmetic expression. Any other source as it is.
 */
export function unparenthesized(source: Node): Node {
  const [open, inner, close, ...rest] = source.children;
  if (open?.concatTokens() === "(" && close?.concatTokens() === ")" && rest.length === 0
      && inner?.isExpression() && inner.isExpression("Source")) {
    const operand = unparenthesized(inner);
    if (!isArithmetic(operand)) {
      return operand;
    }
  }
  return source;
}

/**
 * A Source that is an arithmetic expression: it has an operator, a sign, a built-in function or parentheses around
 * one of these.
 */
export function isArithmetic(source: Node): boolean {
  if (unparenthesized(source) !== source) {
    return false;
  }
  const children = source.children;
  if (children.length > 1) {
    return source.findDirectExpression("ArithOperator") !== undefined
      || isSign(children[0]) || children[0].concatTokens() === "(";
  }
  return functionName(source) !== undefined;
}

/** A Source that is one call of a built-in function (abs, sqrt, ipow, strlen) and nothing else. */
export function isFunctionCall(source: Node): boolean {
  return source.children.length === 1 && functionName(source) !== undefined;
}

/**
 * A Source that is one call of abs( ), sqrt( ) or strlen( ) on a single data object. As an operand of a comparison it
 * is a value of the type of its result, not an arithmetic expression; ipow( ) and a function of an arithmetic
 * expression or of another function are arithmetic expressions there as well.
 */
export function isDataObjectFunction(source: Node): boolean {
  if (!isFunctionCall(source) || functionName(source) === "ipow") {
    return false;
  }
  const param = source.findFirstExpression("MethodCallParam");
  const arg = param?.findDirectExpression("Source")
    ?? param?.findDirectExpression("ParameterListS")?.findDirectExpression("ParameterS")
      ?.findDirectExpression("Source");
  return arg !== undefined && !isArithmetic(arg);
}

/** target = expression. or target op= expression. (op one of + - * /) as a calculation. */
export function calculation(target: IRTarget, assignOp: "+" | "-" | "*" | "/" | undefined, expression: IRExpr): IRCalculate {
  if (assignOp !== undefined) {
    expression = { kind: "binary", op: assignOp, left: { kind: "operand", source: target }, right: expression };
  }
  return { kind: "calculate", target, expression };
}

/** An arithmetic expression (or a single numeric operand) as an IRExpr. A utclong operand is reported by abaplint. */
export function lowerArithmetic(source: Node, variables: Variables, where: Where): IRExpr {
  return lowerExpression(source, variables, where);
}

/** A sign token: - or + before an operand. abaplint gives it its own token, outside the operand. */
function isSign(node: Node): boolean {
  return !(node?.isExpression()) && (node.concatTokens() === "-" || node.concatTokens() === "+");
}

type Item =
  | { kind: "operand"; expr: IRExpr }
  | { kind: "operator"; op: IRArithOp }
  | { kind: "sign"; negate: boolean };

/**
 * abaplint parses an arithmetic Source right-recursively: sign* operand [operator Source], where an operand may be
 * ( Source ). The chain is flattened into signs, operands and operators and grouped again by ABAP's priorities.
 */
function lowerExpression(source: Node, variables: Variables, where: Where): IRExpr {
  return group(flatten(source, variables, where), where);
}

function flatten(source: Node, variables: Variables, where: Where): Item[] {
  const children = source.children;
  const signs: Item[] = [];
  let i = 0;
  while (children[i] !== undefined && isSign(children[i])) {
    signs.push({ kind: "sign", negate: children[i].concatTokens() === "-" });
    i++;
  }
  const first = children[i];
  const unsupported = () => notCompiled(`${source.concatTokens()}: not compiled in an arithmetic expression yet`, where);
  let operand: () => Item[];
  if (first?.concatTokens() === "(" && !(first?.isExpression())) {
    const inner = children[i + 1];
    if (!(inner?.isExpression()) || children[i + 2]?.concatTokens() !== ")") {
      throw new InternalError(`${source.concatTokens()}: unexpected parentheses`, where);
    }
    operand = () => [{ kind: "operand", expr: lowerExpression(inner, variables, where) }];
    i += 3;
  } else if (first?.isExpression()) {
    operand = () => lowerOperand(first, variables, where);
    i++;
  } else {
    throw unsupported();
  }

  const op = children[i];
  if (op === undefined) {
    return [...signs, ...operand()];
  }
  const rest = children[i + 1];
  const opText = op.concatTokens().toUpperCase();
  if (!(op?.isExpression()) || !(op.isExpression("ArithOperator"))
      || OPERATORS[opText] === undefined || !(rest?.isExpression())
      || !(rest.isExpression("Source")) || i + 2 !== children.length) {
    // what follows an operator that is not compiled is not looked at: it need not be arithmetic. The operand
    // before it is, and lowerAll throws what it and the operator lack.
    return lowerAll(operand, (): never => {
      throw unsupported();
    })[0];
  }
  const [left, right] = lowerAll(operand, () => flatten(rest, variables, where));
  return [...signs, ...left, { kind: "operator", op: OPERATORS[opText] }, ...right];
}

/**
 * Recursive descent over the priorities of docs/spec/calculation.md, from the strongest binding: ** (from the
 * right), the sign, * / DIV MOD, + -. So a sign applies to a power, not to its base, also right of **:
 * - a ** b is -( a ** b ) and b ** - c ** b is b ** -( c ** b ).
 */
function group(items: Item[], where: Where): IRExpr {
  let pos = 0;
  const malformed = () => new InternalError("malformed arithmetic expression", where);
  const operatorAt = (ops: IRArithOp[]): IRArithOp | undefined => {
    const item = items[pos];
    return item?.kind === "operator" && ops.includes(item.op) ? item.op : undefined;
  };
  const power = (): IRExpr => {
    const item = items[pos++];
    if (item?.kind !== "operand") {
      throw malformed();
    }
    if (operatorAt(["**"]) === undefined) {
      return item.expr;
    }
    pos++;
    return { kind: "binary", op: "**", left: item.expr, right: signed() };
  };
  const signed = (): IRExpr => {
    const item = items[pos];
    if (item?.kind !== "sign") {
      return power();
    }
    pos++;
    const operand = signed();
    return item.negate ? { kind: "unary", fn: "-", operand } : operand;
  };
  const level = (ops: IRArithOp[], next: () => IRExpr) => (): IRExpr => {
    let left = next();
    for (let op = operatorAt(ops); op !== undefined; op = operatorAt(ops)) {
      pos++;
      left = { kind: "binary", op, left, right: next() };
    }
    return left;
  };
  const e = level(["+", "-"], level(["*", "/", "DIV", "MOD"], signed))();
  if (pos !== items.length) {
    throw malformed();
  }
  return e;
}

/** The built-in function a Source consists of (abs, sqrt, ipow, strlen), undefined if it is something else. */
function functionName(node: Node): string | undefined {
  const chain = node.isExpression("MethodCallChain") ? node : node.findDirectExpression("MethodCallChain");
  if (chain === undefined || (node !== chain && node.children.length !== 1)) {
    return undefined;
  }
  const calls = chain.children;
  if (calls.length !== 1 || !(calls[0]?.isExpression()) || !(calls[0].isExpression("MethodCall"))) {
    return undefined;
  }
  const name = calls[0].findDirectExpression("MethodName")?.concatTokens().toLowerCase();
  return name !== undefined && FUNCTIONS.has(name) ? name : undefined;
}

/**
 * A variable or its subfield, a literal (a number beyond the range of i is a p) or abs( ), sqrt( ), ipow( ),
 * strlen( ). A number literal is
 * negative when its minus touches the digits (-7); a minus separated by a blank (- 7) is a sign before 7.
 */
function lowerOperand(node: Node, variables: Variables, where: Where): Item[] {
  const operand = (expr: IRExpr): Item => ({ kind: "operand", expr });
  if (node.isExpression("Constant")) {
    const literal = numberOrConstant(node, where);
    const integer = node.findDirectExpression("Integer");
    const first = integer?.first;
    const digits = integer?.last;
    if (first !== undefined && digits !== undefined && first !== digits && first.text === "-"
        && !first.touches(digits)) {
      const positive = numberOrConstant(node, where, digits.text);
      return [{ kind: "sign", negate: true }, operand({ kind: "operand", source: positive })];
    }
    return [operand({ kind: "operand", source: literal })];
  }
  if (node.isExpression("FieldChain")) {
    const field = lowerFieldChain(node, variables, where);
    if (field === undefined) {
      throw notCompiled(`${node.concatTokens()}: only variables and their subfields are compiled as operands yet`, where);
    }
    return [operand({ kind: "operand", source: field })];
  }
  if (node.isExpression("MethodCallChain")) {
    return [operand(lowerFunction(node, variables, where))];
  }
  throw notCompiled(`${node.concatTokens()}: not compiled as an operand yet`, where);
}

/** A constant as lowerConstant; text overrides an integer's written form (its digits without the sign). */
function numberOrConstant(constant: Node, where: Where, text?: string): IRLiteral {
  return text !== undefined ? integerLiteral(text) : lowerConstant(constant, where);
}

function lowerFunction(node: Node, variables: Variables, where: Where): IRExpr {
  const name = functionName(node);
  if (name === undefined) {
    throw notCompiled(`${node.concatTokens()}: method calls are not compiled in arithmetic expressions yet`, where);
  }
  if (variables.hasMethod(name)) {
    throw notCompiled(`${name}( ): a method of the same name hides the built-in function; not compiled yet`, where);
  }
  const param = node.findFirstExpression("MethodCallParam");
  const args = new Map<string, Node>();
  const single = param?.findDirectExpression("Source");
  if (single !== undefined) {
    args.set("val", single);
  }
  for (const p of param?.findDirectExpression("ParameterListS")?.findDirectExpressions("ParameterS") ?? []) {
    const pName = p.findDirectExpression("ParameterName")?.concatTokens().toLowerCase();
    const pSource = p.findDirectExpression("Source");
    if (pName !== undefined && pSource !== undefined) {
      args.set(pName, pSource);
    }
  }
  // abaplint reports missing, unknown and repeated arguments, so each one asked for is there
  const arg = (n: string): IRExpr => lowerExpression(args.get(n)!, variables, where);
  if (name === "strlen") {
    // a character-like expression position: the argument is not calculated
    return { kind: "strlen", arg: lowerSource(args.get("val")!, variables, where, "strlen( ) of") };
  }
  if (name === "ipow") {
    const [base, exp] = lowerAll(() => arg("base"), () => arg("exp"));
    return { kind: "ipow", base, exp };
  }
  return { kind: "unary", fn: name as "abs" | "sqrt", operand: arg("val") };
}
