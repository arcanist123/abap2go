import * as path from "node:path";
import { spawnSync } from "node:child_process";
import { BuildError, NotCompiled } from "./errors";

const HOST = path.join(__dirname, "..", "..", "compiler", "host.mjs");

/** The exit code of the host for a root the compiler refuses (compiler/host.mjs). */
const REFUSED = 3;

/**
 * Compiles one root of a dump with the compiler written in ABAP, on the transpiler (npm run build:abap), and returns
 * the Go source. Throws BuildError with the compiler's text when it refuses the root, NotCompiled when that is ABAP
 * not compiled yet.
 */
export function compileWithAbap(dumpDir: string, root: string, cells: boolean): string {
  const result = spawnSync(process.execPath, [HOST, dumpDir, root, ...cells ? ["--cells"] : []],
    { encoding: "utf-8", maxBuffer: 1 << 30 });
  if (result.error !== undefined) {
    throw result.error;
  }
  if (result.status === REFUSED) {
    throw refusal(result.stderr.trimEnd());
  }
  if (result.status !== 0) {
    throw new Error(`the ABAP compiler stopped with exit code ${result.status}:\n${result.stderr}`);
  }
  return result.stdout;
}

const NOT_COMPILED = "the root uses ABAP that abap2go does not compile yet:\n";

/** The error of a refusal: NotCompiled with its findings, one per line, as the TypeScript compiler throws it. */
function refusal(text: string): BuildError {
  if (text.startsWith(NOT_COMPILED)) {
    return new NotCompiled(text.slice(NOT_COMPILED.length).split("\n"));
  }
  return new BuildError(text);
}
