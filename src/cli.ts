#!/usr/bin/env node
import { BuildError } from "./errors";
import { build, dump } from "./build";
import { CompilerChoice } from "./abap_compiler";

const USAGE = `usage: abap2go --input <abapGit package folder> [--input <folder>]... --root <program or class> --out <output folder> [--compiler ts|abap]
       abap2go dump --input <abapGit package folder> [--input <folder>]... --out <dump folder>`;

function parseArgs(argv: string[], needsRoot: boolean): { inputs: string[]; root: string; out: string; compiler?: CompilerChoice } {
  const inputs: string[] = [];
  let root = "";
  let out = "";
  let compiler: CompilerChoice | undefined;
  for (let i = 0; i < argv.length; i += 2) {
    const value = argv[i + 1];
    if (value === undefined) {
      usage();
    }
    switch (argv[i]) {
      case "--input": inputs.push(value); break;
      case "--root": if (!needsRoot) { usage(); } root = value; break;
      case "--out": out = value; break;
      case "--compiler":
        if (!needsRoot || (value !== "ts" && value !== "abap")) { usage(); }
        compiler = value;
        break;
      default: usage();
    }
  }
  if (inputs.length === 0 || (needsRoot && !root) || !out) {
    usage();
  }
  return { inputs, root, out, compiler };
}

function usage(): never {
  console.error(USAGE);
  process.exit(2);
}

try {
  const argv = process.argv.slice(2);
  if (argv[0] === "dump") {
    const { inputs, out } = parseArgs(argv.slice(1), false);
    dump(inputs, out);
    console.log(`dumped ${out}`);
  } else {
    console.log(`built ${build(parseArgs(argv, true))}`);
  }
} catch (e) {
  if (e instanceof BuildError) {
    console.error(`build refused: ${e.message}`);
    process.exit(1);
  }
  throw e;
}
