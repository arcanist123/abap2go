#!/bin/sh
# The quick loop for a change in abaplint: compiles the checkout of the integration branch and copies what differs into
# node_modules, uncommitted changes included. Before committing here, push the branch and run
# scripts/abaplint-package.sh.
#
# usage: scripts/abaplint-local.sh [<abaplint checkout>]   default ../abaplint-abap2go
#        scripts/abaplint-local.sh --restore               back to the package named in package.json
set -e
cd "$(dirname "$0")/.."
if [ "$1" = "--restore" ]; then
  rm -rf node_modules/@abaplint/core && npm install --no-audit --no-fund -s
  exit 0
fi
core=${1:-../abaplint-abap2go}/packages/core
[ -d "$core/node_modules" ] || { echo "no abaplint with its packages installed in $core"; exit 1; }
to=node_modules/@abaplint/core/build
# into a directory of its own that Git ignores, so that an unchanged file is not compiled again and the checkout's build is left alone
(cd "$core" && node node_modules/typescript/bin/tsc --outDir node_modules/.abap2go-build --incremental --tsBuildInfoFile node_modules/.abap2go-build/.tsbuildinfo)
version=$(node -p "require('./node_modules/@abaplint/core/package.json').version")
node - "$core/node_modules/.abap2go-build/src" "$to/src" "$version" <<'JS'
const fs = require("fs"), path = require("path"), [from, to, version] = process.argv.slice(2);
let copied = 0, removed = 0;
const files = (d, base = "") => fs.readdirSync(path.join(d, base), {withFileTypes: true})
  .flatMap(e => e.isDirectory() ? files(d, path.join(base, e.name)) : e.name.endsWith(".js") ? [path.join(base, e.name)] : []);
const now = files(from);
for (const f of now) {
  const text = fs.readFileSync(path.join(from, f), "utf8").replaceAll("{{ VERSION }}", version), target = path.join(to, f);
  if (fs.existsSync(target) && fs.readFileSync(target, "utf8") === text) continue;
  fs.mkdirSync(path.dirname(target), {recursive: true});
  fs.writeFileSync(target, text); copied++;
}
const keep = new Set(now);
for (const f of files(to)) if (!keep.has(f)) { fs.rmSync(path.join(to, f)); removed++; }
console.log(`abaplint in node_modules: ${copied} files copied, ${removed} removed`);
JS
