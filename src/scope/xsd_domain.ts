// XSD of a data object typed with a data element whose domain gives it a form of its own in XML (a truth value
// written true or false, a date whose initial value is empty, ...). Per the keyword documentation XSD = YES then
// writes the form of the domain, which docs/spec/templates.md ("Dictionary types") does not specify, so abap2go
// refuses XSD on such an operand. The rule goes when those forms are specified.

import * as abaplint from "@abaplint/core";
import { CheckInput, expressions, issueAt } from "../check/input";
import { operandType } from "../check/types";

const { Expressions } = abaplint;

/** The domains of the keyword documentation's mapping of further XML schema data types, but XSDQNAME, which XSD = YES
 * writes as any other data object. */
const DOMAINS: ReadonlySet<string> = new Set(["XSDBOOLEAN", "XSDDATE_D", "XSDTIME_T", "XSDDATETIME_Z",
  "XSDDATETIME_LONG_Z", "XSDDATETIME_OFFSET", "XSDDATETIME_LOCAL", "XSDDATETIME_LOCAL_DT", "XSDUUID_RAW",
  "XSDUUID_CHAR", "XSDUUID_BASE64", "XSDLANGUAGE", "XSDCURRCODE", "XSDUNITCODE", "XSDGEO", "XSDANY"]);

export function xsdDomains(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  for (const node of expressions(input.file)) {
    if (!(node.get() instanceof Expressions.StringTemplateSource)) {
      continue;
    }
    const formatting = node.findDirectExpression(Expressions.StringTemplateFormatting);
    const operand = node.findDirectExpression(Expressions.Source);
    if (formatting === undefined || operand === undefined
        || !formatting.getChildren().some(c => c.concatTokens().toUpperCase() === "XSD")) {
      continue;
    }
    const element = operandType(operand, input)?.getDDICName();
    const dtel = element === undefined ? undefined : input.registry.getObject("DTEL", element);
    const domain = dtel instanceof abaplint.Objects.DataElement ? dtel.getDomainName()?.toUpperCase() : undefined;
    if (domain !== undefined && DOMAINS.has(domain)) {
      issues.push(issueAt(input, operand.getFirstToken(),
        `XSD of a data object of the domain ${domain}, whose XML form is not specified: abap2go does not compile it`,
        "xsd_domain"));
    }
  }
  return issues;
}
