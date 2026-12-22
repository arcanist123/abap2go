import * as abaplint from "@abaplint/core";
import { CheckInput, issueAt } from "./input";
import { builtInCall, builtInCallOf, isNumericFunction, parenthesized, word } from "./operand";
import { chainType, namedType } from "./types";

const { Expressions, Statements, BasicTypes, Nodes } = abaplint;

type ExpressionNode = abaplint.Nodes.ExpressionNode;

/** The built-in functions a lossless calculation may call. */
// nmax and nmin too, which the keyword documentation does not list; ABAP is expected to accept them
const ALLOWED = new Set(["ABS", "SIGN", "CEIL", "FLOOR", "TRUNC", "FRAC", "ROUND", "RESCALE", "NMAX", "NMIN"]);

const NO_INLINE = "COMPUTE takes no inline declaration";
const SIMPLIFIED = "a lossless calculation takes only the operators +, -, *, / and the functions abs, sign, ceil, "
  + "floor, trunc, frac, round, rescale, nmax and nmin";
const NO_TYPE = "a lossless calculation takes no operand of type f, x or xstring, and has no type f";

/**
 * The lossless calculation, per the ABAP keyword documentation ("arith_exp - Lossless Calculations" and "COMPUTE"):
 * EXACT type( arith_exp ) with an arithmetic expression as its argument, and COMPUTE EXACT lhs = rhs, whose rhs is
 * a lossless calculation also when it is a single operand. Its expression is simplified: only the operators +, -, *
 * and /, only the functions abs, sign, ceil, floor, trunc, frac, round, rescale, nmax and nmin, no method or other call, no
 * constructor expression, and no operand of type f, x or xstring; the type of the result is not f. Also COMPUTE with
 * an inline declaration as its target, which the documentation excludes. One finding per expression.
 */
export function losslessCalculation(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const statement of input.file.getStatements()) {
    if (statement.get() instanceof Statements.Compute) {
      const target = statement.findDirectExpression(Expressions.Target);
      const inline = target?.findDirectExpression(Expressions.InlineData);
      if (inline !== undefined) {
        issues.push(issueAt(input, inline.getFirstToken(), NO_INLINE, "compute_inline"));
        continue;
      }
      const exact = statement.getChildren().some(c => word(c) === "EXACT");
      const source = statement.findDirectExpression(Expressions.Source);
      if (exact && target !== undefined && source !== undefined) {
        const message = simplified(source, input)
          ?? (isFloat(chainType(target.getChildren(), input)) ? NO_TYPE : undefined);
        if (message !== undefined) {
          issues.push(issueAt(input, statement.getFirstToken(), message, "lossless_calculation"));
        }
      }
    }
    for (const source of statement.findAllExpressions(Expressions.Source)) {
      const message = exactArgument(source, statement, input);
      if (message !== undefined) {
        issues.push(issueAt(input, source.getFirstToken(), message, "lossless_calculation"));
      }
    }
  }
  return issues;
}

/** The finding of EXACT type( arith_exp ) when the source is that and breaks a rule, otherwise undefined. */
function exactArgument(source: ExpressionNode, statement: abaplint.Nodes.StatementNode,
    input: CheckInput): string | undefined {
  const children = source.getChildren();
  if (word(children[0]) !== "EXACT") {
    return undefined;
  }
  const [, name, , body] = children;
  if (!(body instanceof Nodes.ExpressionNode)) {
    return undefined;
  }
  const argument = body.get() instanceof Expressions.Source ? body : body.findDirectExpression(Expressions.Source);
  if (argument === undefined || !isCalculation(argument, input)) {
    return undefined;
  }
  const rules = simplified(argument, input);
  if (rules !== undefined) {
    return rules;
  }
  // the type: named, or # with the type of the target of an assignment
  const text = name?.concatTokens() ?? "#";
  let type: abaplint.AbstractType | undefined;
  if (text !== "#") {
    type = namedType(text, source, input);
  } else if (statement.get() instanceof Statements.Move && statement.findDirectExpression(Expressions.Source) === source) {
    const target = statement.findDirectExpression(Expressions.Target);
    type = target === undefined ? undefined : chainType(target.getChildren(), input);
  }
  return isFloat(type) ? NO_TYPE : undefined;
}

/**
 * Whether EXACT takes the argument as an arithmetic expression: a sign or an arithmetic operator at its top, or a
 * call of a numeric built-in function, also inside parentheses. Otherwise EXACT is the lossless assignment.
 */
function isCalculation(argument: ExpressionNode, input: CheckInput): boolean {
  const inner = parenthesized(argument);
  if (inner !== undefined) {
    return isCalculation(inner, input);
  }
  const children = argument.getChildren();
  if (["+", "-"].includes(word(children[0]) ?? "") || children.some(c => c.get() instanceof Expressions.ArithOperator)) {
    return true;
  }
  const call = builtInCall(argument, input);
  return call !== undefined && isNumericFunction(call);
}

/** The finding of an operand of a lossless calculation that breaks a rule, undefined if none does. */
function simplified(source: ExpressionNode, input: CheckInput): string | undefined {
  let typeFinding: string | undefined;
  for (const child of source.getChildren()) {
    if (child instanceof Nodes.TokenNode) {
      // a sign or a parenthesis
      continue;
    } else if (child.get() instanceof Expressions.ArithOperator) {
      if (!["+", "-", "*", "/"].includes(child.concatTokens())) {
        return SIMPLIFIED;
      }
    } else if (child.get() instanceof Expressions.Source) {
      const finding = simplified(child, input);
      if (finding === SIMPLIFIED) {
        return finding;
      }
      typeFinding = typeFinding ?? finding;
    } else if (child.get() instanceof Expressions.Constant) {
      continue;
    } else if (child.get() instanceof Expressions.FieldChain) {
      if (child.findFirstExpression(Expressions.TableExpression) !== undefined) {
        return SIMPLIFIED;
      }
      const type = chainType(child.getChildren(), input);
      if (isFloat(type) || type instanceof BasicTypes.HexType || type instanceof BasicTypes.XStringType) {
        typeFinding = typeFinding ?? NO_TYPE;
      }
    } else if (child.get() instanceof Expressions.MethodCallChain) {
      const finding = call(child, input);
      if (finding === SIMPLIFIED) {
        return finding;
      }
      typeFinding = typeFinding ?? finding;
    } else {
      // a constructor expression, a string template, a text symbol, a dereference
      return SIMPLIFIED;
    }
  }
  return typeFinding;
}

/** The finding of a call: a built-in function of the allowed ones, with its arguments checked. */
function call(chain: ExpressionNode, input: CheckInput): string | undefined {
  const found = builtInCallOf(chain, input);
  if (found === undefined || !ALLOWED.has(found.name.toUpperCase())) {
    return SIMPLIFIED;
  }
  let typeFinding: string | undefined;
  for (const argument of found.node.findAllExpressions(Expressions.Source)) {
    const finding = simplified(argument, input);
    if (finding === SIMPLIFIED) {
      return finding;
    }
    typeFinding = typeFinding ?? finding;
  }
  return typeFinding;
}

function isFloat(type: abaplint.AbstractType | undefined): boolean {
  return type instanceof BasicTypes.FloatType;
}
