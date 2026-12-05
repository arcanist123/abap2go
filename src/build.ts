import * as fs from "node:fs";
import * as path from "node:path";
import { execFileSync } from "node:child_process";
import { Dump } from "./dump/model";
import { writeDump } from "./dump/write";
import { loadPackages } from "./load";
import { lowerRoot } from "./lower";
import { emitGo } from "./emit_go";
import { CompilerChoice, compileWithAbap, defaultCompiler } from "./abap_compiler";

/** The runtime Go module (module path abap2go). */
export const RUNTIME_MODULE = path.join(__dirname, "..", "..", "runtime", "go");

export interface BuildOptions {
  /** abapGit package folders, the world besides the built-in library. */
  inputs: string[];
  /** The root: an executable program or a class implementing IF_OO_ADT_CLASSRUN. */
  root: string;
  /** Output folder, replaced on every build. */
  out: string;
  /** For the runner of the rule table cells: see EmitOptions. */
  cells?: boolean;
  /**
   * For the tests: build against the runtime module where it is, through a replace directive, instead of a copy of
   * it in the output folder. The output folder is then not self-contained.
   */
  linkRuntime?: boolean;
  /** The compiler from the dump to Go; defaultCompiler( ) when not given. */
  compiler?: CompilerChoice;
}

/**
 * Runs the frontend over the packages and writes the dump of the world into dir (docs/dump_format.md). Throws
 * BuildError when the world is refused.
 */
export function dump(inputs: string[], dir: string): void {
  writeDump(loadPackages(inputs), dir);
}

/**
 * Compiles one root into one executable. The frontend writes the dump into the output folder, and the compiler
 * reads only that dump. As in open-steamgate's osabap, the generated code is package main under
 * cmd/<root> inside a copy of the runtime module, built with -trimpath and a stripped binary.
 * Returns the path of the executable. Throws BuildError when the root is refused.
 */
export function build(options: BuildOptions): string {
  const registry = loadPackages(options.inputs);
  fs.rmSync(options.out, { recursive: true, force: true });
  const dumpDir = path.join(options.out, "dump");
  writeDump(registry, dumpDir);
  const go = (options.compiler ?? defaultCompiler()) === "abap"
    ? compileWithAbap(dumpDir, options.root, options.cells === true)
    : emitGo(lowerRoot(Dump.read(dumpDir), options.root), { cells: options.cells });

  const name = options.root.toLowerCase().replace(/[^a-z0-9_]/g, "_");
  if (options.linkRuntime) {
    fs.mkdirSync(options.out, { recursive: true });
    const runtime = JSON.stringify(path.resolve(RUNTIME_MODULE));
    fs.writeFileSync(path.join(options.out, "go.mod"),
      `module abap2go_build\n\ngo 1.27\n\nrequire abap2go v0.0.0\n\nreplace abap2go => ${runtime}\n`);
  } else {
    fs.cpSync(RUNTIME_MODULE, options.out, { recursive: true, filter: src => !src.endsWith("_test.go") });
  }
  const cmd = path.join(options.out, "cmd", name);
  fs.mkdirSync(cmd, { recursive: true });
  fs.writeFileSync(path.join(cmd, "main.go"), go);

  const exe = name + (process.platform === "win32" ? ".exe" : "");
  execFileSync("go", ["build", "-trimpath", "-ldflags=-s -w", "-o", exe, "./cmd/" + name], { cwd: options.out, stdio: "inherit" });
  return path.join(options.out, exe);
}
