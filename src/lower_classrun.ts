import { Dump, DumpObject, Node } from "./dump/model";
import { BuildError, lowerAll, lowerEach, notCompiled } from "./errors";
import { IRClassrun, IRStatement } from "./ir";
import { lowerSource, refuseSpecialOutput, Variables, Where } from "./lower_common";
import { BlockLowerer } from "./lower_block";

const CLASSRUN = "IF_OO_ADT_CLASSRUN";
const MAIN = "IF_OO_ADT_CLASSRUN~MAIN";

/** Lowers a class implementing IF_OO_ADT_CLASSRUN: what runs is creating an instance and calling MAIN. */
export function lowerClassrun(dump: Dump, obj: DumpObject): IRClassrun {
  const name = obj.name;
  const methods = obj.attributeValues("METHOD");
  if (!obj.attributeValues("INTERFACE").includes(CLASSRUN)) {
    throw notCompiled(`root ${name}: a class root must implement ${CLASSRUN} itself, other classes are not compiled as roots yet`);
  }
  if (obj.attribute("ABSTRACT") === "X") {
    throw new BuildError(`root ${name}: an abstract class cannot be instantiated`);
  }

  const file = obj.mainFile();
  const structure = file?.root;
  if (file === undefined || structure === undefined) {
    throw new BuildError(`root ${name}: the class pool has no main source`);
  }
  const method = structure.findAllStructures("Method").find(m =>
    m.findDirectStatement("MethodImplementation")?.findDirectExpression("MethodName")?.concatTokens().toUpperCase() === MAIN);
  if (method === undefined) {
    throw new BuildError(`root ${name}: METHOD ${MAIN.toLowerCase()} not found`);
  }

  const variables = new Variables(dump, file, new Set(methods.map(m => m.toLowerCase())));
  const lowerer = new BlockLowerer(variables, (statement, where) => {
    if (statement.isStatement("Call")) {
      return lowerOutWrite(statement, variables, where);
    }
    throw notCompiled(`statement ${statement.kind} is not compiled yet`, where);
  });
  // Creating the instance runs constructors; none are compiled yet.
  const additions = [
    ...obj.attribute("SUPER") === "" ? [] : ["INHERITING FROM"],
    ...methods.filter(m => m === "CONSTRUCTOR" || m === "CLASS_CONSTRUCTOR"),
  ];
  const [, body] = lowerAll(
    () => lowerEach(additions, addition => {
      throw notCompiled(`root ${name}: ${addition} is not compiled yet`);
    }),
    () => lowerer.lower(method.children.slice(1, -1))); // without METHOD and ENDMETHOD
  return { kind: "classrun", name, body };
}

/** out->write( x ). or out->write( data = x [name = y] ). with literals and variables. */
function lowerOutWrite(statement: Node, variables: Variables, where: Where): IRStatement {
  const unsupported = () => notCompiled(`${statement.concatTokens()}: only out->write( ... ) is compiled yet`, where);

  const chain = statement.findDirectExpression("MethodCallChain");
  const parts = chain?.children ?? [];
  if (chain === undefined || statement.children.length !== 2 || parts.length !== 3
      || parts[0].concatTokens().toLowerCase() !== "out" || parts[1].concatTokens() !== "->"
      || !(parts[2]?.isExpression())) {
    throw unsupported();
  }
  const call = parts[2];
  if (call.findDirectExpression("MethodName")?.concatTokens().toLowerCase() !== "write") {
    throw unsupported();
  }
  const param = call.findDirectExpression("MethodCallParam");
  if (param === undefined) {
    throw unsupported();
  }

  let data: Node | undefined;
  let name: Node | undefined;
  const single = param.findDirectExpression("Source");
  const list = param.findDirectExpression("ParameterListS");
  if (single !== undefined) {
    data = single;
  } else if (list !== undefined) {
    for (const p of list.findDirectExpressions("ParameterS")) {
      const pName = p.findDirectExpression("ParameterName")?.concatTokens().toLowerCase();
      const pSource = p.findDirectExpression("Source");
      if (pName === "data") {
        data = pSource;
      } else if (pName === "name") {
        name = pSource;
      }
    }
  }
  if (data === undefined) {
    throw unsupported();
  }

  // DATA is TYPE any and is converted to a string by the console; NAME is TYPE string, converted when passed.
  const dataSource = data;
  const [value, label] = lowerAll(
    () => lowerSource(dataSource, variables, where, "out->write of"),
    () => name === undefined ? undefined : lowerSource(name, variables, where, "out->write name"));
  refuseSpecialOutput(value, "out->write", where);
  return { kind: "console_write", value, name: label };
}
