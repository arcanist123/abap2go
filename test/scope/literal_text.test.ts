import { test } from "node:test";
import * as assert from "node:assert/strict";
import { syntaxCheck } from "../harness";

// Go takes neither U+0000 nor U+FEFF in a source file, where the text of a literal is written in UTF-8, so the
// frontend refuses a text literal holding either (docs/bootstrap_subset.md, "Text literals in the Go source").

const report = (statements: string) => `REPORT zp.\nDATA s TYPE string.\nSTART-OF-SELECTION.\n${statements}\n`;

const refused: [string, string][] = [
  ["U+0000 in a text field literal", "s = 'a\u0000b'."],
  ["U+FEFF in a text field literal", "s = 'a﻿b'."],
  ["U+0000 in a string literal", "s = `\u0000`."],
  ["U+FEFF in a string template", "s = |a﻿{ s }|."],
  ["U+0000 after an embedded expression", "s = |{ s }\u0000|."],
];
for (const [name, statements] of refused) {
  test(`literal text refused: ${name}`, () => {
    const findings = syntaxCheck("prog", report(statements));
    assert.equal(findings.length, 1, findings.join("\n"));
    assert.match(findings[0], /\[literal_text\]$/);
  });
}

const accepted: [string, string][] = [
  ["other characters", "s = 'a\u0001é\u{1F600}'."],
  ["U+FEFF in a comment", "s = 'a'. \" ﻿"],
];
for (const [name, statements] of accepted) {
  test(`literal text accepted: ${name}`, () => {
    assert.deepEqual(syntaxCheck("prog", report(statements)), []);
  });
}
