// An operand of type f, decfloat16 or decfloat34 where ABAP expects an integer: the off, len and occ of the string
// functions, the exponent of ipow( ), the dec, prec and mode of round( ) and rescale( ), the places of SHIFT, the
// SECTION of FIND and REPLACE, the bit position of SET BIT and GET BIT, the n of DO n TIMES, the offset and length of
// a subfield and the like. The keyword documentation converts the operand to i by the conversion table; abap2go
// requires the conversion to be written, CONV i( ... ), as Go and Rust do, and refuses the operand as out of scope
// (docs/aot_for_abap.md, "Integer operands"). The type must be known at build time: a data object, a calculation, a
// built-in function or a method call of such a type. An operand of a generic type keeps the documented conversion.

import * as abaplint from "@abaplint/core";
import { CheckInput, expressions, issueAt } from "../check/input";
import { builtInCallOf, callArguments, parenthesized, word } from "../check/operand";
import { chainType, componentType, namedType } from "../check/types";

const { Expressions, Statements, BasicTypes, Nodes, BuiltIn } = abaplint;

type ExpressionNode = abaplint.Nodes.ExpressionNode;

/** The floating point type of an operand, as the message names it. */
type FloatKind = "f" | "decfloat16" | "decfloat34";

/** The integer parameters of the built-in functions, by function. */
const INTEGER_PARAMETERS: Readonly<Record<string, readonly string[]>> = {
  bit_set: ["val"],
  char_off: ["add", "off"],
  contains: ["off", "len", "occ"],
  contains_any_not_of: ["off", "len", "occ"],
  contains_any_of: ["off", "len", "occ"],
  count: ["off", "len"],
  count_any_not_of: ["off", "len"],
  count_any_of: ["off", "len"],
  distance: ["max"],
  find: ["off", "len", "occ"],
  find_any_not_of: ["off", "len", "occ"],
  find_any_of: ["off", "len", "occ"],
  find_end: ["off", "len", "occ"],
  from_mixed: ["min"],
  insert: ["off"],
  ipow: ["exp"],
  match: ["occ"],
  matches: ["off", "len"],
  repeat: ["occ"],
  replace: ["off", "len", "occ"],
  rescale: ["dec", "prec", "mode"],
  round: ["dec", "prec", "mode"],
  segment: ["index"],
  shift_left: ["places", "circular"],
  shift_right: ["places", "circular"],
  substring: ["off", "len"],
  substring_after: ["len", "occ"],
  substring_before: ["len", "occ"],
  substring_from: ["len", "occ"],
  substring_to: ["len", "occ"],
  to_mixed: ["min"],
  utclong_add: ["days", "hours", "minutes"],
};

export function floatIntegerArguments(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  const report = (operand: abaplint.INode | undefined, position: string) => {
    if (!(operand instanceof Nodes.ExpressionNode)) {
      return;
    }
    const kind = operand.get() instanceof Expressions.Source ? sourceKind(operand, input) : subfieldBoundKind(operand, input);
    if (kind !== undefined) {
      issues.push(issueAt(input, operand.getFirstToken(),
        `an operand of type ${kind} as ${position}, which takes an integer: abap2go does not convert it implicitly, `
        + `write CONV i( ... )`, "float_integer_argument"));
    }
  };

  for (const statement of input.file.getStatements()) {
    for (const [operand, position] of statementOperands(statement)) {
      report(operand, position);
    }
  }
  for (const node of expressions(input.file)) {
    for (const [operand, position] of expressionOperands(node, input)) {
      report(operand, position);
    }
  }
  return issues;
}

/** The integer operands of the statement itself: SHIFT BY, SECTION OFFSET and LENGTH, SET and GET BIT, DO TIMES. */
function statementOperands(statement: abaplint.Nodes.StatementNode): [abaplint.INode | undefined, string][] {
  const children = statement.getChildren();
  const after = (keyword: string) => children
    .map((child, at) => [child, at] as const)
    .filter(([child, at]) => word(child) === keyword && children[at + 1]?.get() instanceof Expressions.Source)
    .map(([, at]) => children[at + 1]);
  const kind = statement.get();
  if (kind instanceof Statements.Shift) {
    return after("BY").map(o => [o, "the places of SHIFT"]);
  } else if (kind instanceof Statements.Find || kind instanceof Statements.Replace) {
    const name = kind instanceof Statements.Find ? "FIND" : "REPLACE";
    return [...after("OFFSET").map(o => [o, `the offset of ${name}`] as [abaplint.INode, string]),
      ...after("LENGTH").map(o => [o, `the length of ${name}`] as [abaplint.INode, string])];
  } else if (kind instanceof Statements.SetBit) {
    return [...after("BIT").map(o => [o, "the position of SET BIT"] as [abaplint.INode, string]),
      ...after("TO").map(o => [o, "the value of SET BIT"] as [abaplint.INode, string])];
  } else if (kind instanceof Statements.GetBit) {
    return after("BIT").map(o => [o, "the position of GET BIT"]);
  } else if (kind instanceof Statements.Do) {
    const times = children.findIndex(c => word(c) === "TIMES");
    return times > 0 ? [[children[times - 1], "n of DO n TIMES"]] : [];
  }
  return [];
}

/** The integer operands inside an expression: the arguments of the built-in functions and the bounds of a subfield. */
function expressionOperands(node: ExpressionNode, input: CheckInput): [abaplint.INode | undefined, string][] {
  const kind = node.get();
  if (kind instanceof Expressions.FieldOffset || kind instanceof Expressions.FieldLength) {
    const bound = node.getChildren().find(c => c.get() instanceof Expressions.SimpleFieldChain2);
    return [[bound, kind instanceof Expressions.FieldOffset ? "the offset of a subfield" : "the length of a subfield"]];
  } else if (kind instanceof Expressions.Source) {
    // bit-set( n ) and boolx( ) have forms of their own in the syntax tree; the lexer splits BIT-SET into three tokens
    const children = node.getChildren();
    if (word(children[0]) === "BIT" && word(children[2]) === "SET" && word(children[3]) === "(") {
      return [[children[4], "the argument of bit-set( )"]];
    } else if (word(children[0]) === "BOOLX") {
      const bit = children.findIndex((c, at) => word(c) === "BIT" && word(children[at + 1]) === "=");
      return bit < 0 ? [] : [[children[bit + 2], "bit of boolx( )"]];
    }
  } else if (kind instanceof Expressions.MethodCallChain) {
    const call = builtInCallOf(node, input);
    const parameters = call === undefined ? undefined : INTEGER_PARAMETERS[call.name.toLowerCase().replace("-", "_")];
    const list = call?.node.findDirectExpression(Expressions.MethodCallParam)?.findDirectExpression(Expressions.ParameterListS);
    if (call === undefined || parameters === undefined || list === undefined) {
      return [];
    }
    return list.findDirectExpressions(Expressions.ParameterS)
      .map(p => [p.findDirectExpression(Expressions.ParameterName)?.concatTokens().toLowerCase() ?? "", p] as const)
      .filter(([name]) => parameters.includes(name))
      .map(([name, p]) => [p.findDirectExpression(Expressions.Source), `${name} of ${call.name.toLowerCase()}( )`]);
  }
  return [];
}

/** The offset or length of a subfield, a field or a constant: its floating point type, if it has one. */
function subfieldBoundKind(chain: ExpressionNode, input: CheckInput): FloatKind | undefined {
  return floatKind(componentType(chain.getChildren(), input));
}

/** The floating point type of a type, undefined for any other. A generic decfloat counts as decfloat34. */
function floatKind(type: abaplint.AbstractType | undefined): FloatKind | undefined {
  if (type instanceof BasicTypes.FloatType) {
    return "f";
  } else if (type instanceof BasicTypes.DecFloat16Type) {
    return "decfloat16";
  } else if (type instanceof BasicTypes.DecFloat34Type || type instanceof BasicTypes.DecFloatType) {
    return "decfloat34";
  }
  return undefined;
}

/**
 * The floating point type of an operand as far as it is known at build time: of a data object, of CONV or EXACT
 * with a type name, of a built-in function and of a method call by their results, and of a calculation by its
 * calculation type, decfloat34 when an operand has a decimal floating point type, otherwise f when one has type f or
 * the calculation has a **. Undefined where the type is no floating point type or is not known here.
 */
function sourceKind(source: ExpressionNode, input: CheckInput): FloatKind | undefined {
  const inner = parenthesized(source);
  if (inner !== undefined) {
    return sourceKind(inner, input);
  }
  const children = source.getChildren();
  const keyword = word(children[0]);
  if (keyword === "CONV" || keyword === "EXACT") {
    const name = children[1];
    return children.length === 5 && name !== undefined && name.concatTokens() !== "#"
      ? floatKind(namedType(name.concatTokens(), source, input)) : undefined;
  } else if (keyword === "BIT" || keyword === "BOOLC" || keyword === "XSDBOOL"
      || children.some(c => c.get() instanceof Expressions.ArithOperator && c.concatTokens().toUpperCase().startsWith("BIT-"))) {
    return undefined;
  }
  const kinds: (FloatKind | undefined)[] = [];
  let power = false;
  for (const child of children) {
    const kind = child.get();
    if (kind instanceof Expressions.Source) {
      kinds.push(sourceKind(child as ExpressionNode, input));
    } else if (kind instanceof Expressions.FieldChain) {
      kinds.push(floatKind(chainType((child as ExpressionNode).getChildren(), input)));
    } else if (kind instanceof Expressions.MethodCallChain) {
      kinds.push(callKind(child as ExpressionNode, input));
    } else if (kind instanceof Expressions.ArithOperator) {
      power = power || child.concatTokens() === "**";
    } else if (!(child instanceof Nodes.TokenNode) && !(kind instanceof Expressions.Constant)) {
      // a string template, a constructor or table expression: not a number known here
      return undefined;
    }
  }
  return calculationKind(kinds, power);
}

/** The calculation type of operands of these floating point types, as far as a floating point type decides it. */
function calculationKind(kinds: readonly (FloatKind | undefined)[], power: boolean): FloatKind | undefined {
  if (kinds.length === 1 && !power) {
    return kinds[0];
  } else if (kinds.some(k => k === "decfloat16" || k === "decfloat34")) {
    return "decfloat34";
  }
  return power || kinds.includes("f") ? "f" : undefined;
}

/** The floating point type of the result of a call of a built-in function or of a method. */
function callKind(chain: ExpressionNode, input: CheckInput): FloatKind | undefined {
  const call = builtInCallOf(chain, input);
  if (call === undefined) {
    return methodKind(chain, input);
  }
  const name = call.name.toUpperCase();
  if (String(BuiltIn.floatingPoint(name)) === "decimal") {
    return "decfloat34";
  }
  const named = call.node.findDirectExpression(Expressions.MethodCallParam)?.findDirectExpression(Expressions.ParameterListS)
    ?.findDirectExpressions(Expressions.ParameterS);
  const argumentKinds = (names: readonly string[] | undefined) => named === undefined
    ? callArguments(call).map(a => sourceKind(a, input))
    : named.filter(p => names === undefined
        || names.includes(p.findDirectExpression(Expressions.ParameterName)?.concatTokens().toUpperCase() ?? ""))
      .map(p => p.findDirectExpression(Expressions.Source))
      .map(s => s === undefined ? undefined : sourceKind(s, input));
  if (BuiltIn.isDecimalFloatingFunction(name)) {
    return argumentKinds(undefined).some(k => k === "decfloat16" || k === "decfloat34") ? "decfloat34" : "f";
  } else if (String(BuiltIn.floatingPoint(name)) === "binary") {
    return "f";
  }
  const calculated = BuiltIn.getCalculationArguments(name);
  return calculated === undefined ? undefined : calculationKind(argumentKinds(calculated), false);
}

/** The floating point type of the result of a functional method call, if abaplint resolved the method. */
function methodKind(chain: ExpressionNode, input: CheckInput): FloatKind | undefined {
  const last = chain.getChildren()[chain.getChildren().length - 1];
  const name = last instanceof Nodes.ExpressionNode && last.get() instanceof Expressions.MethodCall
    ? last.findDirectExpression(Expressions.MethodName) : undefined;
  if (name === undefined) {
    return undefined;
  }
  const start = name.getFirstToken().getStart();
  const filename = input.file.getFilename();
  for (let scope = input.spaghetti.lookupPosition(start, filename); scope !== undefined; scope = scope.getParent()) {
    const reference = scope.getData().references.find(r => r.referenceType === abaplint.ReferenceType.MethodReference
      && r.position.getFilename() === filename && r.position.getStart().equals(start));
    const resolved = reference?.resolved;
    if (resolved instanceof abaplint.Types.MethodDefinition) {
      return floatKind(resolved.getParameters().getReturning()?.getType());
    } else if (reference !== undefined) {
      return undefined;
    }
  }
  return undefined;
}
