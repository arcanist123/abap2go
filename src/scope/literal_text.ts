// A text literal, or the literal text of a string template, holding U+0000 or U+FEFF. The Go source holds the text of
// literals in UTF-8, and Go does not take either character in a source file. The compiler, written in the bootstrap
// subset, has no code units of characters to escape them, so the frontend refuses them (docs/bootstrap_subset.md,
// "Text literals in the Go source"). The rule goes when the subset can name the code unit of a character.

import * as abaplint from "@abaplint/core";
import { CheckInput, issueAt } from "../check/input";

const { Tokens } = abaplint;

const FORBIDDEN = /[\u0000﻿]/;

export function literalText(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const statement of input.file.getStatements()) {
    for (const token of statement.getTokens()) {
      if (!(token instanceof Tokens.StringToken || token instanceof Tokens.StringTemplate
          || token instanceof Tokens.StringTemplateBegin || token instanceof Tokens.StringTemplateMiddle
          || token instanceof Tokens.StringTemplateEnd)) {
        continue;
      }
      const found = FORBIDDEN.exec(token.getStr());
      if (found !== null) {
        const name = found[0] === "\u0000" ? "U+0000" : "U+FEFF";
        issues.push(issueAt(input, token, `a text literal holding ${name}: abap2go does not compile it`, "literal_text"));
      }
    }
  }
  return issues;
}
