// Writes the seed of the compiler again (docs/bootstrap_subset.md, "The seed"):
//
//   npm run seed
//
// The seed binary compiles the compiler's source (compiler/) into compiler/seed/main.go, and the binary is built again
// from it, until it writes the Go it was built from: the fixed point. A change of how the compiler writes Go takes a
// second round, as the first one still writes the Go of the old compiler. A source that uses ABAP the seed does not
// compile yet is refused: teach the compiler the feature first, write the seed, then use the feature.
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const ROOT = path.join(import.meta.dirname, "..");
const { dump } = require(path.join(ROOT, "build", "src", "build.js"));
const { compileWithAbap } = require(path.join(ROOT, "build", "src", "abap_compiler.js"));

const SEED = path.join(ROOT, "compiler", "seed", "main.go");
const ROUNDS = 4;

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "abap2go-seed-"));
try {
  dump([path.join(ROOT, "compiler")], dir);
  for (let round = 1; round <= ROUNDS; round++) {
    const go = compileWithAbap(dir, "ZABAP2G_MAIN", false);
    if (go === fs.readFileSync(SEED, "utf-8")) {
      console.log(round === 1 ? "the seed is up to date" : `the seed is written, after ${round - 1} round(s)`);
      process.exit(0);
    }
    fs.writeFileSync(SEED, go);
    execFileSync("go", ["-C", path.dirname(SEED), "build", "-trimpath", "-o", path.join(ROOT, "build", "seed") + path.sep, "."],
      { stdio: "inherit" });
  }
  console.error(`no fixed point after ${ROUNDS} rounds: the compiler writes other Go for its own source each time`);
  process.exit(1);
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
