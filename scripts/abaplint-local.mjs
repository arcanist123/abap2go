// Which abaplint is in node_modules: a build of the local checkout of the integration branch, or the package that
// package.json names. A build takes seconds, as only what changed is compiled and copied, uncommitted changes included.
// Before committing a change that needs it, push the branch and run scripts/abaplint-package.sh.
//
// usage: node scripts/abaplint-local.mjs [<abaplint checkout>]   default ../abaplint-abap2go
//        node scripts/abaplint-local.mjs --restore               back to the package
//        node scripts/abaplint-local.mjs --test                  what `npm test` runs first: the checkout if there is one,
//                                                                else the package; ABAPLINT=pinned and CI take the package
import {execFileSync, execSync} from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const installed = path.join(root, "node_modules/@abaplint/core");
// names the local build while one is in node_modules; npm removes it together with the package
const marker = path.join(installed, "build/.abap2go-local");
const json = file => JSON.parse(fs.readFileSync(file, "utf8"));
const fail = message => { console.error(`abaplint: ${message}`); process.exit(1); };

function restore() {
  fs.rmSync(installed, {recursive: true, force: true});
  execSync("npm install --no-save --no-audit --no-fund -s", {cwd: root, stdio: "inherit"});
}

function usePackage(reason) {
  if (fs.existsSync(marker) || !fs.existsSync(installed)) restore();
  console.log(`abaplint: the package ${json(path.join(installed, "package.json")).version} (${reason})`);
}

function useCheckout(checkout) {
  const core = path.join(checkout, "packages/core");
  const tsc = path.join(core, "node_modules/typescript/bin/tsc");
  if (!fs.existsSync(tsc)) fail(`no abaplint with its packages installed in ${core}`);
  if (!fs.existsSync(installed)) restore();

  // only compiled code is copied, so the packages it needs have to be those that are installed
  const pkg = json(path.join(installed, "package.json"));
  const sorted = o => JSON.stringify(Object.entries(o.dependencies ?? {}).sort());
  if (sorted(pkg) !== sorted(json(path.join(core, "package.json")))) {
    fail("the dependencies of the checkout differ from those of the package: push the branch and run "
      + "scripts/abaplint-package.sh, or test with ABAPLINT=pinned");
  }

  // into a directory of its own that Git ignores, so that an unchanged file is not compiled again and the checkout's build
  // is left alone
  const out = path.join(core, "node_modules/.abap2go-build");
  try {
    execFileSync(process.execPath, [tsc, "--outDir", out, "--incremental", "--tsBuildInfoFile", path.join(out, ".tsbuildinfo")],
      {cwd: core, stdio: "inherit"});
  } catch {
    fail(`${checkout} does not compile; ABAPLINT=pinned npm test takes the package instead`);
  }

  const git = (...args) => execFileSync("git", ["-C", checkout, ...args], {encoding: "utf8"}).trim();
  const changed = git("status", "--porcelain", "--", "packages/core/src") !== "";
  const name = `${git("rev-parse", "--short=9", "HEAD")}${changed ? " with uncommitted changes" : ""}`;
  fs.writeFileSync(marker, `${name}\n`);

  const from = path.join(out, "src"), to = path.join(installed, "build/src");
  const files = (dir, base = "") => fs.readdirSync(path.join(dir, base), {withFileTypes: true}).flatMap(e =>
    e.isDirectory() ? files(dir, path.join(base, e.name)) : e.name.endsWith(".js") ? [path.join(base, e.name)] : []);
  // tsc leaves the output of a source file that is gone
  const now = files(from).filter(f => fs.existsSync(path.join(core, "src", f.replace(/\.js$/, ".ts"))));
  let copied = 0, removed = 0;
  for (const f of now) {
    const text = fs.readFileSync(path.join(from, f), "utf8").replaceAll("{{ VERSION }}", pkg.version), target = path.join(to, f);
    if (fs.existsSync(target) && fs.readFileSync(target, "utf8") === text) continue;
    fs.mkdirSync(path.dirname(target), {recursive: true});
    fs.writeFileSync(target, text);
    copied++;
  }
  const keep = new Set(now);
  for (const f of files(to)) if (!keep.has(f)) { fs.rmSync(path.join(to, f)); removed++; }
  console.log(`abaplint: ${checkout} at ${name}, ${copied} files copied, ${removed} removed`);
}

const [arg] = process.argv.slice(2);
const standard = path.resolve(root, "../abaplint-abap2go");
if (arg === "--restore") {
  restore();
} else if (arg === "--test") {
  const {ABAPLINT, CI} = process.env;
  if (ABAPLINT !== undefined && ABAPLINT !== "" && ABAPLINT !== "pinned") fail(`ABAPLINT=${ABAPLINT}: only "pinned" is known`);
  if (ABAPLINT === "pinned") usePackage("ABAPLINT=pinned");
  else if (CI) usePackage("CI");
  else if (!fs.existsSync(standard)) usePackage(`no checkout in ${standard}`);
  else useCheckout(standard);
} else {
  useCheckout(arg === undefined ? standard : path.resolve(arg));
}
