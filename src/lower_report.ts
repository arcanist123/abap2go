import { Dump, DumpObject, Node } from "./dump/model";
import { BuildError, InternalError, lowerEach, notCompiled } from "./errors";
import { IRReport, IRStatement } from "./ir";
import { BlockLowerer } from "./lower_block";
import { lowerSource, Variables, Where } from "./lower_common";

/** Lowers an executable program. Only START-OF-SELECTION is compiled, explicit or implicit, in one or more blocks. */
export function lowerReport(dump: Dump, obj: DumpObject): IRReport {
  const subc = obj.attribute("SUBC");
  if (subc !== "1") {
    throw notCompiled(`root ${obj.name}: only executable programs (SUBC 1) are compiled as roots yet, this one has SUBC ${subc || "unknown"}`);
  }
  const files = obj.files;
  if (files.length !== 1) {
    throw new BuildError(`root ${obj.name}: expected one source file, found ${files.length}`);
  }
  const file = files[0];
  const variables = new Variables(dump, file);

  let lineSize: number | undefined;
  const structure = file.root;
  if (structure === undefined) {
    throw new InternalError(`root ${obj.name}: the program does not parse`);
  }
  const lowerer = new BlockLowerer(variables, (statement, where) => {
    if (statement.isStatement("Report")) {
      lineSize = lowerReportStatement(statement, where);
      return undefined;
    } else if (statement.isStatement("Write")) {
      return lowerWrite(statement, variables, where);
    }
    throw notCompiled(`statement ${statement.kind} is not compiled yet`, where);
  });
  // each START-OF-SELECTION starts a block; the statements before the first one are a block of their own
  const parts: Node[][] = [[]];
  for (const node of structure.children) {
    if (node.isStatement() && node.isStatement("StartOfSelection")) {
      parts.push([]);
    } else {
      parts[parts.length - 1].push(node);
    }
  }
  const blocks: IRStatement[][] = lowerEach(parts, nodes => lowerer.lower(nodes));
  return { kind: "report", name: obj.name, lineSize, blocks };
}

/** REPORT: returns LINE-SIZE if given. */
function lowerReportStatement(statement: Node, where: Where): number | undefined {
  // The additions after REPORT <name>. abaplint splits LINE-SIZE into three tokens, so match on the joined text.
  let rest = statement.concatTokens().toUpperCase().replace(/^REPORT\s+\S+/, "").replace(/\.$/, "").trim();
  let lineSize: number | undefined;
  while (rest !== "") {
    let m: RegExpExecArray | null;
    if ((m = /^NO\s+STANDARD\s+PAGE\s+HEADING\b/.exec(rest)) !== null) {
      // The standard page header is not written to the text list (as in open-abap-gui's list processor), so this
      // only matters once TOP-OF-PAGE is compiled.
    } else if ((m = /^LINE-SIZE\s+(\d+)\b/.exec(rest)) !== null) {
      lineSize = parseInt(m[1], 10);
    } else {
      throw notCompiled(`REPORT addition ${rest.split(/\s+/)[0]} is not compiled yet`, where);
    }
    rest = rest.slice(m[0].length).trim();
  }
  return lineSize;
}

/** WRITE [/] of a text literal or a variable of the built-in type string: the list is plain output of strings. */
function lowerWrite(statement: Node, variables: Variables, where: Where): IRStatement {
  const children = statement.children;
  let index = 1; // after WRITE
  let newLine = false;

  const offsetLength = statement.findDirectExpression("WriteOffsetLength");
  if (offsetLength !== undefined) {
    if (offsetLength.concatTokens() !== "/") {
      throw notCompiled(`WRITE position ${offsetLength.concatTokens()} is not compiled yet`, where);
    }
    newLine = true;
    index++;
  }

  const source = children[index];
  // WRITE ( x ) is not taken as WRITE x: it is not compiled
  if (!(source?.isExpression()) || !(source.isExpression("Source")) || index + 2 !== children.length
      || source.first.text === "(") {
    throw notCompiled("only WRITE [/] <text literal or string variable>. is compiled, no additions", where);
  }
  const value = lowerSource(source, variables, where, "WRITE of");
  const text = value.kind === "literal" && (value.type.kind === "c" || value.type.kind === "string");
  const string = value.kind === "variable" && value.type.kind === "string" && variables.isBuiltinType(value);
  if (!text && !string) {
    throw notCompiled(`WRITE of ${source.concatTokens()}: WRITE takes strings only, a text literal or a variable of type string`, where);
  }
  return { kind: "list_write", newLine, value };
}
