// An order of data references: the keyword documentation leaves the order of two references to the kernel ("defined
// internally", abenlogexp_rules_operands_ref), so abap2go gives them none and refuses every operation that needs one
// (docs/spec/references.md, "No order of references"): <, >, <=, >= and BETWEEN of references and of structures and
// tables that hold them, also in a WHERE condition; SORT by a key that holds a reference; a sorted key, primary or
// secondary, that holds one; and READ TABLE ... BINARY SEARCH by one. Equality needs no order and stays: =, <>,
// hashed keys, free keys and DELETE ADJACENT DUPLICATES.

import * as abaplint from "@abaplint/core";
import { CheckInput, expressions, issueAt } from "../check/input";
import { chainType, componentType, operandType } from "../check/types";

const { Expressions, Statements, BasicTypes, Nodes } = abaplint;

type ExpressionNode = abaplint.Nodes.ExpressionNode;
type AbstractType = abaplint.AbstractType;

/** The comparison operators that order their operands. */
const ORDERING: ReadonlySet<string> = new Set(["<", ">", "<=", ">=", "=<", "=>", "LT", "GT", "LE", "GE"]);

const KEY = "reference_order";

export function referenceOrder(input: CheckInput): abaplint.Issue[] {
  const issues: abaplint.Issue[] = [];
  const report = (token: abaplint.Token, what: string) =>
    issues.push(issueAt(input, token, `${what}: references have no order in abap2go, which does not compile it`, KEY));

  for (const node of expressions(input.file)) {
    const kind = node.get();
    if (!(kind instanceof Expressions.Compare) && !(kind instanceof Expressions.ComponentCompare)) {
      continue;
    }
    const operator = comparisonOperator(node);
    if (operator === undefined) {
      continue;
    }
    const types = node.findDirectExpressions(Expressions.Source).map(s => operandType(s, input));
    if (kind instanceof Expressions.ComponentCompare) {
      types.push(rowComponent(node.findDirectExpression(Expressions.ComponentChainSimple), tableOfStatement(node, input)));
    }
    if (types.some(holdsReference)) {
      report(node.getFirstToken(), `${operator} of references`);
    }
  }

  for (const statement of input.file.getStatements()) {
    const kind = statement.get();
    if (kind instanceof Statements.Sort) {
      const target = statement.findDirectExpression(Expressions.Target);
      const table = target === undefined ? undefined : componentType(target.getChildren(), input);
      if (!(table instanceof BasicTypes.TableType)) {
        continue;
      }
      const by = statement.findDirectExpressions(Expressions.ComponentChain);
      const keys = by.length > 0 ? by.map(c => rowComponent(c, table)) : primaryKey(table);
      if (keys.some(holdsReference)) {
        report(statement.getFirstToken(), "SORT by a reference");
      }
    } else if (kind instanceof Statements.ReadTable && statement.concatTokens().toUpperCase().includes(" BINARY SEARCH")) {
      const table = tableOfStatement(statement, input);
      const keys = statement.findDirectExpressions(Expressions.ComponentCompareSimple)
        .flatMap(c => c.findDirectExpressions(Expressions.ComponentChainSimple)).map(c => rowComponent(c, table));
      if (keys.some(holdsReference)) {
        report(statement.getFirstToken(), "BINARY SEARCH by a reference");
      }
    }
  }

  for (const identifier of declarations(input)) {
    if (sortedKeyWithReference(identifier.getType())) {
      report(identifier.getToken(), `the sorted key of ${identifier.getName()}`);
    }
  }
  return issues;
}

/** The operator of a comparison that orders its operands, BETWEEN included; undefined for any other. */
function comparisonOperator(node: ExpressionNode): string | undefined {
  const operator = node.findDirectExpression(Expressions.CompareOperator)?.concatTokens().toUpperCase();
  if (operator !== undefined) {
    return ORDERING.has(operator) ? operator : undefined;
  }
  return node.getChildren().some(c => c instanceof Nodes.TokenNode && c.concatTokens().toUpperCase() === "BETWEEN")
    ? "BETWEEN" : undefined;
}

/** Whether a type is or holds a data reference: a structure at any depth, the row of a table. */
function holdsReference(type: AbstractType | undefined): boolean {
  if (type instanceof BasicTypes.DataReference) {
    return true;
  } else if (type instanceof BasicTypes.StructureType) {
    return type.getComponents().some(c => holdsReference(c.type));
  } else if (type instanceof BasicTypes.TableType) {
    return holdsReference(type.getRowType());
  }
  return false;
}

/** The table a statement works on: that of READ TABLE and LOOP AT, or the target of DELETE, MODIFY and SORT. */
function tableOfStatement(node: abaplint.INode, input: CheckInput): AbstractType | undefined {
  const statement = input.file.getStatements().find(s => contains(s, node));
  if (statement === undefined) {
    return undefined;
  }
  const source = statement.findFirstExpression(Expressions.SimpleSource2)?.findDirectExpression(Expressions.FieldChain);
  if (source !== undefined) {
    return chainType(source.getChildren(), input);
  }
  const target = statement.findDirectExpression(Expressions.Target);
  return target === undefined ? undefined : componentType(target.getChildren(), input);
}

function contains(node: abaplint.INode, inner: abaplint.INode): boolean {
  return node === inner || node.getChildren().some(c => contains(c, inner));
}

/** The type of a component of the row of table, comp-comp or table_line; undefined where it is not known. */
function rowComponent(chain: ExpressionNode | undefined, table: AbstractType | undefined): AbstractType | undefined {
  if (chain === undefined || !(table instanceof BasicTypes.TableType)) {
    return undefined;
  }
  return componentPath(table.getRowType(), chain.getChildren().filter(c => c.get() instanceof Expressions.ComponentName)
    .map(c => c.concatTokens()));
}

function componentPath(row: AbstractType, path: readonly string[]): AbstractType | undefined {
  let type: AbstractType | undefined = row;
  for (const name of path) {
    if (name.toLowerCase() === "table_line") {
      continue;
    }
    type = type instanceof BasicTypes.StructureType ? type.getComponentByName(name) : undefined;
  }
  return type;
}

/** The types of the components of the primary key of a table, its standard key worked out. */
function primaryKey(table: abaplint.BasicTypes.TableType): (AbstractType | undefined)[] {
  const options = table.getOptions();
  const row = table.getRowType();
  if (options.keyType === BasicTypes.TableKeyType.empty) {
    return [];
  } else if (options.keyType === BasicTypes.TableKeyType.default || (options.primaryKey?.keyFields.length ?? 0) === 0) {
    // the standard key: a structured row leaves references out (abenitab_standard_key), any other row is the key
    return row instanceof BasicTypes.StructureType || row instanceof BasicTypes.TableType ? [] : [row];
  }
  return options.primaryKey!.keyFields.map(f => componentPath(row, f.split("-")));
}

/** Whether a table type, or one in a structure or row of it, has a sorted key holding a reference. */
function sortedKeyWithReference(type: AbstractType, seen = new Set<AbstractType>()): boolean {
  if (seen.has(type)) {
    return false;
  }
  seen.add(type);
  if (type instanceof BasicTypes.StructureType) {
    return type.getComponents().some(c => sortedKeyWithReference(c.type, seen));
  } else if (!(type instanceof BasicTypes.TableType)) {
    return false;
  }
  const options = type.getOptions();
  const row = type.getRowType();
  const sorted = (type.getAccessType() === BasicTypes.TableAccessType.sorted && primaryKey(type).some(holdsReference))
    || (options.secondary ?? []).some(k => k.type === BasicTypes.TableAccessType.sorted
      && k.keyFields.some(f => holdsReference(componentPath(row, f.split("-")))));
  return sorted || sortedKeyWithReference(row, seen);
}

/** The data objects and types declared in the file. */
function declarations(input: CheckInput): abaplint.TypedIdentifier[] {
  const out: abaplint.TypedIdentifier[] = [];
  const walk = (node: abaplint.ISpaghettiScopeNode) => {
    const data = node.getData();
    for (const identifier of [...Object.values(data.vars), ...Object.values(data.types)]) {
      if (identifier.getFilename() === input.file.getFilename() && !out.includes(identifier)) {
        out.push(identifier);
      }
    }
    node.getChildren().forEach(walk);
  };
  walk(input.spaghetti.getTop());
  return out;
}
