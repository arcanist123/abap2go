import { Dump } from "./dump/model";
import { BuildError } from "./errors";
import { IRRoot } from "./ir";
import { lowerReport } from "./lower_report";
import { lowerClassrun } from "./lower_classrun";

/**
 * Lowers one root to the IR. A root is an executable program or a class implementing IF_OO_ADT_CLASSRUN.
 * Anything not understood is a build error, never a guess.
 */
export function lowerRoot(dump: Dump, rootName: string): IRRoot {
  const name = rootName.toUpperCase();
  const prog = dump.object("PROG", name);
  const clas = dump.object("CLAS", name);
  if (prog !== undefined && clas !== undefined) {
    throw new BuildError(`root ${name}: both a program and a class have this name`);
  } else if (prog !== undefined) {
    return lowerReport(dump, prog);
  } else if (clas !== undefined) {
    return lowerClassrun(dump, clas);
  }
  throw new BuildError(`root ${name}: no program or class of that name in the packages`);
}
