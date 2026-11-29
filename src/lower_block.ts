import { Dump, Node } from "./dump/model";
import { lowerAll, lowerEach, notCompiled } from "./errors";
import { IRCase, IRComparand, IRCondition, IRDo, IRStatement, IRTry } from "./ir";
import { isArithmetic, lowerArithmetic } from "./lower_arith";
import { isNoop, lowerData, lowerMove, lowerSource, position, Variables, Where } from "./lower_common";
import { caseOperand, caseValue, lowerAssert, lowerCondition } from "./lower_cond";

/**
 * Lowers the statements of one processing block, with control structures. leaf lowers what belongs to the kind of
 * root (WRITE, out->write( ), REPORT, ...): it returns undefined for a statement that does nothing.
 */
export class BlockLowerer {
  private loops = 0;

  constructor(private readonly variables: Variables,
      private readonly leaf: (statement: Node, where: Where) => IRStatement | undefined) {}

  /**
   * The statements and structures of nodes, in order. Every one is lowered, also after one that is not compiled yet,
   * so that all findings are reported together.
   */
  lower(nodes: readonly Node[]): IRStatement[] {
    return lowerEach(nodes, node => {
      if (node.isStatement()) {
        const s = this.statement(node);
        return s === undefined ? [] : [s];
      }
      return node.isStructure() ? this.structure(node) : [];
    }).flat();
  }

  private structure(node: Node): IRStatement[] {
    if (node.isStructure("Any") || node.isStructure("Normal") || node.isStructure("Body")) {
      return this.lower(node.children);
    } else if (node.isStructure("If")) {
      return [this.lowerIf(node)];
    } else if (node.isStructure("Case")) {
      return [this.lowerCase(node)];
    } else if (node.isStructure("Do")) {
      return [this.lowerDo(node)];
    } else if (node.isStructure("While")) {
      return [this.lowerWhile(node)];
    } else if (node.isStructure("Try")) {
      return [this.lowerTry(node)];
    }
    // a structure that is not compiled is reported, and then what the blocks inside it lack
    const where = this.where(node);
    lowerAll(() => {
      throw notCompiled(`${node.kind} is not compiled yet`, where);
    }, () => this.blocksInside(node));
    return [];
  }

  /** Lowers every Body below node, however deep, for its findings. */
  private blocksInside(node: Node): void {
    lowerEach(node.children, child => {
      if (child.isStructure()) {
        if (child.isStructure("Body")) {
          this.lower(child.children);
        } else {
          this.blocksInside(child);
        }
      }
    });
  }

  private statement(statement: Node): IRStatement | undefined {
    const where = this.where(statement);
    if (isNoop(statement)) {
      return undefined;
    } else if (statement.isStatement("Data")) {
      return lowerData(statement, this.variables, where);
    } else if (statement.isStatement("Move")) {
      return lowerMove(statement, this.variables, where);
    } else if (statement.isStatement("Assert")) {
      return lowerAssert(statement, this.variables, where);
    } else if (statement.isStatement("Exit") || statement.isStatement("Continue") || statement.isStatement("Check")
        || statement.isStatement("Return")) {
      return this.leaveStatement(statement, where);
    } else if (statement.isStatement("Retry")) {
      return { kind: "retry" };
    }
    return this.leaf(statement, where);
  }

  /**
   * RETURN, EXIT, CONTINUE and CHECK. In a loop, the last three refer to the innermost one. Outside a loop, EXIT and
   * CHECK leave the processing block, as RETURN does everywhere.
   */
  private leaveStatement(statement: Node, where: Where): IRStatement {
    if (statement.isStatement("Check")) {
      const cond = statement.findDirectExpression("Cond");
      if (cond === undefined) {
        throw notCompiled(`${statement.concatTokens()}: only CHECK <condition>. is compiled yet`, where);
      }
      const leaves = this.loops === 0 ? "block" : "pass";
      return { kind: "check", condition: lowerCondition(cond, this.variables, where), leaves };
    }
    if (statement.children.length !== 2) {
      throw notCompiled(`${statement.concatTokens()}: no additions are compiled yet`, where);
    }
    if (statement.isStatement("Continue")) {
      // outside a loop, a syntax error of layer 2 (src/check/loops.ts)
      return { kind: "continue" };
    }
    return statement.isStatement("Exit") && this.loops > 0 ? { kind: "exit" } : { kind: "return" };
  }

  /** IF cond. ... [ELSEIF cond. ...]* [ELSE. ...] ENDIF. */
  private lowerIf(node: Node): IRStatement {
    const clauses = [
      { statement: node.findDirectStatement("If")!, block: node },
      ...node.findDirectStructures("ElseIf").map(
        block => ({ statement: block.findDirectStatement("ElseIf")!, block })),
    ];
    const elseNode = node.findDirectStructure("Else");
    const [branches, otherwise] = lowerAll(
      () => lowerEach(clauses, ({ statement, block }) => {
        const [condition, body] = lowerAll(() => this.condition(statement), () => this.body(block));
        return { condition, body };
      }),
      () => elseNode === undefined ? undefined : this.body(elseNode));
    return { kind: "if", branches, otherwise };
  }

  /**
   * CASE operand. WHEN a [OR b ...]. ... [WHEN OTHERS. ...] ENDCASE. In a program outside classes, statements may
   * stand before the first WHEN, and there may be no WHEN at all.
   */
  private lowerCase(node: Node): IRCase {
    const caseStatement = node.findDirectStatement("Case")!;
    const where = this.where(caseStatement);
    let compared: IRComparand | undefined;
    const [operand, first, clauses] = lowerAll(
      () => compared = caseOperand(caseStatement.findDirectExpression("Source")!, this.variables, where),
      () => this.lower(node.findDirectStructures("Normal")),
      () => lowerEach(node.children, child => this.caseClause(child, compared)));
    const branches: IRCase["branches"] = [];
    let otherwise: IRStatement[] | undefined;
    for (const clause of clauses) {
      if (clause?.values !== undefined) {
        branches.push({ values: clause.values, body: clause.body });
      } else if (clause !== undefined) {
        otherwise = clause.body;
      }
    }
    return { kind: "case", operand, first, branches, otherwise };
  }

  /**
   * A direct child of a CASE: a WHEN with its block, without values for WHEN OTHERS; undefined for what is lowered
   * elsewhere or does nothing. operand is undefined when the operand of CASE is not compiled.
   */
  private caseClause(child: Node, operand: IRComparand | undefined):
      { values: IRCase["branches"][number]["values"] | undefined; body: IRStatement[] } | undefined {
    if (child.isStatement() && !isNoop(child) && !(child.isStatement("Case"))
        && !(child.isStatement("EndCase"))) {
      throw notCompiled(`${child.concatTokens()}: not compiled in CASE yet`, this.where(child));
    }
    if (!(child.isStructure()) || !(child.isStructure("When"))) {
      return undefined;
    }
    const whenStatement = child.findDirectStatement("When");
    if (whenStatement === undefined) { // WHEN OTHERS
      return { values: undefined, body: this.body(child) };
    }
    const where = this.where(whenStatement);
    const sources = [whenStatement.findDirectExpression("Source")!,
      ...whenStatement.findDirectExpressions("Or").map(o => o.findDirectExpression("Source")!)];
    const [values, body] = lowerAll(
      () => lowerEach(sources, s => caseValue(operand, s, this.variables, where)),
      () => this.body(child));
    return { values, body };
  }

  /** DO [n TIMES]. ... ENDDO. */
  private lowerDo(node: Node): IRStatement {
    const statement = node.findDirectStatement("Do")!;
    const where = this.where(statement);
    const [times, body] = lowerAll(() => this.times(statement, where), () => this.loopBody(node));
    return { kind: "do", times, body };
  }

  /** The number of passes of DO n TIMES, undefined for DO without it. */
  private times(statement: Node, where: Where): IRDo["times"] {
    const children = statement.children;
    if (children.length === 4 && children[2].concatTokens().toUpperCase() === "TIMES"
        && children[1]?.isExpression() && children[1].isExpression("Source")) {
      return isArithmetic(children[1])
        ? { kind: "into_i", expression: lowerArithmetic(children[1], this.variables, where) }
        : lowerSource(children[1], this.variables, where, "DO");
    } else if (children.length !== 2) {
      throw notCompiled(`${statement.concatTokens()}: only DO and DO n TIMES are compiled yet, not VARYING`, where);
    }
    return undefined;
  }

  /** WHILE cond. ... ENDWHILE. */
  private lowerWhile(node: Node): IRStatement {
    const statement = node.findDirectStatement("While")!;
    const [, condition, body] = lowerAll(
      () => {
        if (statement.children.length !== 3) {
          throw notCompiled(`${statement.concatTokens()}: VARY is not compiled yet`, this.where(statement));
        }
      },
      () => this.condition(statement),
      () => this.loopBody(node));
    return { kind: "while", condition, body };
  }

  /** TRY. ... [CATCH cx ... . ...]* [CLEANUP. ...] ENDTRY. */
  private lowerTry(node: Node): IRStatement {
    const cleanupNode = node.findDirectStructure("Cleanup");
    const [body, catches, cleanup] = lowerAll(
      () => this.body(node),
      () => lowerEach(node.findDirectStructures("Catch"), c => this.lowerCatch(c)),
      () => cleanupNode === undefined ? undefined : this.lowerCleanup(cleanupNode));
    return { kind: "try", body, catches, cleanup };
  }

  /** CATCH cx ... . and its block. */
  private lowerCatch(node: Node): IRTry["catches"][number] {
    const statement = node.findDirectStatement("Catch")!;
    const where = this.where(statement);
    const [, , classes, body] = lowerAll(
      () => {
        if (statement.findDirectTokenByText("UNWIND") !== undefined) {
          throw notCompiled("CATCH BEFORE UNWIND is not compiled yet", where);
        }
      },
      () => {
        if (statement.findDirectExpression("Target") !== undefined) {
          throw notCompiled("CATCH ... INTO is not compiled yet: object references are not compiled", where);
        }
      },
      () => lowerEach(statement.findDirectExpressions("ClassName"),
        name => catchClasses(this.variables.dump, name.concatTokens(), where)),
      () => this.body(node));
    return { classes: [...new Set(classes.flat())].sort(), body };
  }

  /** CLEANUP. and its block. */
  private lowerCleanup(node: Node): IRStatement[] {
    const statement = node.findDirectStatement("Cleanup")!;
    const [, body] = lowerAll(
      () => {
        if (statement.findDirectExpression("Target") !== undefined) {
          throw notCompiled("CLEANUP INTO is not compiled yet: object references are not compiled", this.where(statement));
        }
      },
      () => this.body(node));
    return body;
  }

  private loopBody(node: Node): IRStatement[] {
    this.loops++;
    try {
      return this.body(node);
    } finally {
      this.loops--;
    }
  }

  /** The Body directly below node, or nothing. */
  private body(node: Node): IRStatement[] {
    const body = node.findDirectStructure("Body");
    return body === undefined ? [] : this.lower(body.children);
  }

  private condition(statement: Node): IRCondition {
    return lowerCondition(statement.findDirectExpression("Cond")!, this.variables, this.where(statement));
  }

  private where(node: Node): Where {
    return position(node.firstStatement()!);
  }
}

/**
 * The global classes a CATCH of name catches: the class and all its subclasses in the world, upper case. The
 * runtime raises exceptions by the name of their class, so a CATCH clause is the set of names it matches. The
 * exception classes the runtime raises are in the built-in library.
 */
function catchClasses(dump: Dump, name: string, where: Where): string[] {
  const upper = name.toUpperCase();
  const parents = new Map<string, string | undefined>();
  for (const obj of dump.objects) {
    if (obj.type === "CLAS") {
      parents.set(obj.name, obj.attribute("SUPER") || undefined);
    }
  }
  if (!parents.has(upper)) {
    throw notCompiled(`CATCH ${name}: only global exception classes are compiled yet`, where);
  }
  const ancestors = (c: string): string[] => {
    const out: string[] = [];
    for (let p: string | undefined = c; p !== undefined && !out.includes(p); p = parents.get(p)) {
      out.push(p);
    }
    return out;
  };
  return [...parents.keys()].filter(c => ancestors(c).includes(upper));
}
