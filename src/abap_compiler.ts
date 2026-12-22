import * as fs from "node:fs";
import * as path from "node:path";
import { spawnSync } from "node:child_process";
import { BuildError, NotCompiled } from "./errors";

/**
 * The compiler written in ABAP (compiler/src), built from its seed: the Go source it writes for itself, kept in
 * compiler/seed (npm run build:seed builds it, npm run seed writes it again, docs/bootstrap_subset.md, "The seed").
 */
export const SEED_EXE = path.join(__dirname, "..", "seed", "abap2go_seed" + (process.platform === "win32" ? ".exe" : ""));

/**
 * Compiles one root of a dump with the compiler written in ABAP and returns the Go source. The compiler, the report
 * ZABAP2G_MAIN, runs in the dump folder: it reads compile.tsv and the files of the dump there and writes main.go, or
 * refused.txt when it refuses the root (docs/bootstrap_subset.md, "The entry point"). Throws BuildError with the
 * compiler's text when it refuses the root, NotCompiled when that is ABAP not compiled yet.
 */
export function compileWithAbap(dumpDir: string, root: string, cells: boolean, exe: string = SEED_EXE): string {
  fs.writeFileSync(path.join(dumpDir, "compile.tsv"), `root\tcells\n${root}\t${cells ? "X" : ""}\n`);
  const main = path.join(dumpDir, "main.go");
  const refused = path.join(dumpDir, "refused.txt");
  fs.rmSync(main, { force: true });
  fs.rmSync(refused, { force: true });
  const result = spawnSync(exe, [], { cwd: dumpDir, encoding: "utf-8", maxBuffer: 1 << 30 });
  if (result.error !== undefined) {
    throw result.error;
  }
  if (result.status !== 0) {
    throw new Error(`the ABAP compiler stopped with exit code ${result.status}:\n${result.stdout}${result.stderr}`);
  }
  if (fs.existsSync(refused)) {
    throw refusal(fs.readFileSync(refused, "utf-8").trimEnd());
  }
  return fs.readFileSync(main, "utf-8");
}

const NOT_COMPILED = "the root uses ABAP that abap2go does not compile yet:\n";

/** The error of a refusal: NotCompiled with its findings, one per line, as the TypeScript compiler throws it. */
function refusal(text: string): BuildError {
  if (text.startsWith(NOT_COMPILED)) {
    return new NotCompiled(text.slice(NOT_COMPILED.length).split("\n"));
  }
  return new BuildError(text);
}
