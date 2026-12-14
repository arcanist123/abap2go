import * as abaplint from "@abaplint/core";
import { CheckInput, issueAt } from "./input";
import { word } from "./operand";

const { Expressions, Statements } = abaplint;

/**
 * boolx( ) and bit-set( ) after WHEN, where only a numeric function is possible (docs/spec/comparison.md, "CASE").
 * Every other operand that CASE and WHEN do not allow is a finding of abaplint.
 */
export function whenFunctions(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const statement of input.file.getStatements()) {
    if (!(statement.get() instanceof Statements.When)) {
      continue;
    }
    // WHEN a OR b
    const values = [...statement.findDirectExpressions(Expressions.Source),
      ...statement.findDirectExpressions(Expressions.Or).flatMap(o => o.findDirectExpressions(Expressions.Source))];
    for (const value of values) {
      // these have forms of their own in the syntax tree; the lexer splits BIT-SET into three tokens
      const [first, , third] = value.getChildren();
      const name = word(first) === "BOOLX" ? "boolx"
        : word(first) === "BIT" && word(third) === "SET" ? "bit-set" : undefined;
      if (name !== undefined) {
        issues.push(issueAt(input, value.getFirstToken(),
          `Built-in function "${name}" not allowed after WHEN, only a numeric function`, "when_operand"));
      }
    }
  }
  return issues;
}
