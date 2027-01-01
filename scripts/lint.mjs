// Lints our ABAP with the rules of docs/abap_style.md, configured in abaplint.jsonc:
//
//   npm run lint                    all of compiler/src
//   npm run lint -- --fix           with the quick fixes
//   npm run lint -- --file <glob>   these files only. The types of all others are unknown then, so this is for the layout
//
// The linter is not the abaplint that abap2go parses with. That one is the latest release, in node_modules. The linter is
// the branch abap2go-lint of our fork, which has rules that are not released yet. It is built in external/abaplint-lint,
// the first time and whenever COMMIT changes.
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const REPOSITORY = "https://github.com/arcanist123/abaplint.git";
const COMMIT = "f00089c83ae0f9ad41c456a8dca78f871abc4e26";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const linter = join(root, "external", "abaplint-lint");
const core = join(linter, "packages", "core");
const cli = join(linter, "packages", "cli");
const built = join(linter, ".built");

/** Runs a command, and ends the script if it fails. npm and npx are scripts on Windows, which need a shell. */
function run(command, args, cwd) {
  const shell = process.platform === "win32" && command !== "git";
  const result = spawnSync(command, args, { cwd, shell, stdio: ["ignore", "ignore", "inherit"] });
  if (result.status !== 0) {
    console.error(`${command} ${args.join(" ")} failed in ${cwd}`);
    process.exit(1);
  }
}

function build() {
  console.error(`building the linter, abaplint ${COMMIT.slice(0, 9)}, in external/abaplint-lint`);
  if (!existsSync(join(linter, ".git"))) {
    mkdirSync(linter, { recursive: true });
    run("git", ["init", "--quiet"], linter);
  }
  rmSync(built, { force: true });
  run("git", ["fetch", "--quiet", "--depth", "1", REPOSITORY, COMMIT], linter);
  run("git", ["checkout", "--quiet", "--force", "FETCH_HEAD"], linter);
  run("npm", ["ci", "--no-audit", "--no-fund"], core);
  run("npm", ["run", "compile"], core);
  run("npx", ["api-extractor", "run", "--local"], core); // the types the command line is compiled against
  // not "npm ci": the lock file of the command line can be behind the version of the core
  run("npm", ["install", "--no-package-lock", "--no-audit", "--no-fund"], cli);
  // the command line uses the core built here, not the released one
  const installed = join(cli, "node_modules", "@abaplint", "core");
  rmSync(installed, { recursive: true, force: true });
  symlinkSync(core, installed, "junction");
  run("npm", ["run", "compile"], cli);
  writeFileSync(built, COMMIT);
}

if (!existsSync(built) || readFileSync(built, "utf8") !== COMMIT) {
  build();
}
const args = [join(cli, "build", "src", "cli.js"), "abaplint.jsonc", ...process.argv.slice(2)];
process.exit(spawnSync(process.execPath, args, { cwd: root, stdio: "inherit" }).status ?? 1);
