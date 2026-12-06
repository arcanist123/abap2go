import { test } from "node:test";
import * as assert from "node:assert/strict";
import { doma, dtel, syntaxCheck } from "../harness";

// XSD of a data object whose data element has a domain with an XML form of its own (docs/spec/templates.md,
// "Dictionary types") is refused as out of scope; through any other domain it is accepted, and test/templates.test.ts
// runs it. These tests run in the check job, which builds no compiler, so they only check.

const technical = "<DATATYPE>CHAR</DATATYPE><LENG>000001</LENG><DECIMALS>000000</DECIMALS>";
const files = (domain: string) => ({
  ...doma(domain, technical),
  ...dtel("ZFLAG", `<DOMNAME>${domain}</DOMNAME><REFKIND>D</REFKIND>`),
});
const program = (expression: string) => `REPORT zprobe.
DATA flag TYPE zflag VALUE 'X'.
DATA s TYPE string.
START-OF-SELECTION.
  s = |${expression}|.
  WRITE s.`;

test("XSD of a data element of the domain XSDBOOLEAN: refused", () => {
  const findings = syntaxCheck("prog", program("{ flag XSD = YES }"), files("XSDBOOLEAN"));
  assert.equal(findings.length, 1, findings.join("\n"));
  assert.match(findings[0], /domain XSDBOOLEAN.*\[xsd_domain\]$/);
});

test("XSD with a dynamic value is refused too, other options are not", () => {
  assert.equal(syntaxCheck("prog", program("{ flag XSD = (1) }"), files("XSDBOOLEAN")).length, 1);
  assert.deepEqual(syntaxCheck("prog", program("{ flag WIDTH = 3 }"), files("XSDBOOLEAN")), []);
});

test("XSD of a data element of another domain: accepted", () => {
  assert.deepEqual(syntaxCheck("prog", program("{ flag XSD = YES }"), files("ZFLAGS")), []);
});
