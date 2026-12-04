// A numeric built-in function as the right operand of a string, byte or bit operator, c CS strlen( s ): expected to
// pass the syntax check, but the keyword documentation wants character-like or byte-like operands, so abap2go refuses
// it and does not specify its result (docs/spec/comparison.md, "A numeric function as the right operand"). The
// forms that are syntax errors are not reported here: a calculation (abs( a + 1 ), - strlen( s ),
// ipow( base = a exp = 2 )) and a function on the left are layer 1's.

import * as abaplint from "@abaplint/core";
import { CheckInput, expressions, issueAt } from "../check/input";
import { builtInCall, isCalculationOperand, isNumericFunction, withoutParentheses } from "../check/operand";

const { Expressions, Nodes } = abaplint;

/** The string operators, the byte operators and the operators for bit patterns. */
const OPERATORS: ReadonlySet<string> = new Set(["CO", "CN", "CA", "NA", "CS", "NS", "CP", "NP", "BYTE-CO", "BYTE-CN",
  "BYTE-CA", "BYTE-NA", "BYTE-CS", "BYTE-NS", "O", "Z", "M"]);

export function numericFunctionOperands(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const node of expressions(input.file)) {
    if (!(node.get() instanceof Expressions.Compare)) {
      continue;
    }
    const children = node.getChildren();
    const at = children.findIndex(c => c.get() instanceof Expressions.CompareOperator);
    const operator = at < 0 ? "" : children[at].concatTokens().toUpperCase().replace(/\s+/g, "");
    const right = children[at + 1];
    if (!OPERATORS.has(operator) || !(right instanceof Nodes.ExpressionNode) || !(right.get() instanceof Expressions.Source)
        || isCalculationOperand(right, input)) {
      continue;
    }
    const call = builtInCall(withoutParentheses(right), input);
    if (call !== undefined && isNumericFunction(call)) {
      issues.push(issueAt(input, right.getFirstToken(),
        `the numeric function ${call.name}( ) as the right operand of ${operator}: abap2go does not compile it`,
        "numeric_function_operand"));
    }
  }
  return issues;
}
