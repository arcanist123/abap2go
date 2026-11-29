import * as abaplint from "@abaplint/core";
import { CheckInput, expressions, issueAt } from "./input";
import {
  builtInCall, isArithmetic, isCalculationOperand, isDataObject, parenthesized, unnamedArgument, withoutParentheses,
} from "./operand";

const { Expressions, BasicTypes } = abaplint;

type ExpressionNode = abaplint.Nodes.ExpressionNode;

/**
 * Outside a calculation a data object as the argument of a numeric function cannot be in parentheses,
 * IF abs( ( a ) ) = 1., while abs( ( a ) ) = b + 1 is a calculation. The operands of a logical expression share the
 * calculation, so one of them being calculated is enough; in a WHERE condition each operand is on its own.
 */
export function argumentParentheses(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const node of expressions(input.file)) {
    const sources = node.findDirectExpressions(Expressions.Source);
    if (node.get() instanceof Expressions.Compare) {
      issues.push(...operandParentheses(sources, input));
    } else if (node.get() instanceof Expressions.ComponentCompare) {
      issues.push(...sources.flatMap(s => operandParentheses([s], input)));
    }
  }
  return issues;
}

/** The findings of the rule above on operands that share a calculation; CASE applies it to its operand. */
export function operandParentheses(operands: readonly ExpressionNode[], input: CheckInput): abaplint.Issue[] {
  if (operands.some(o => isCalculationOperand(o, input))) {
    return [];
  }
  const issues: abaplint.Issue[] = [];
  for (const operand of operands) {
    const call = builtInCall(withoutParentheses(operand), input);
    if (call === undefined || !abaplint.BuiltIn.hasUnnamedArgument(call.name)) {
      continue;
    }
    const parameter = abaplint.BuiltIn.searchBuiltin(call.name.toUpperCase())?.getParameters().getImporting()[0];
    if (!(parameter?.getType() instanceof BasicTypes.NumericGenericType)) {
      continue;
    }
    const argument = unnamedArgument(call);
    const inner = argument === undefined ? undefined : parenthesized(argument);
    if (inner !== undefined && isDataObject(withoutParentheses(inner))) {
      issues.push(issueAt(input, argument!.getFirstToken(),
        `Parentheses around the argument of "${call.name}" are only allowed in a calculation`, "argument_parentheses"));
    }
  }
  return issues;
}
