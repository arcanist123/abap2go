// The host of the ABAP compiler on the transpiler (docs/compiler_roadmap.md, "The self-hosted compiler", step 2):
//
//   node compiler/host.mjs <dump folder> <root> [--cells]
//
// It reads the .tsv files of the dump, calls ZABAP2G_COMPILER=>COMPILE as transpiled into build/abap
// (npm run build:abap) and writes the Go source to stdout. A root the compiler refuses ends with exit code 3 and the
// text of the exception on stderr. The Go main that replaces this host once the compiler is compiled keeps the
// same interface.
import * as fs from "node:fs";
import * as path from "node:path";
import { pathToFileURL } from "node:url";

const REFUSED = 3;

const [dumpDir, root, ...flags] = process.argv.slice(2);
if (dumpDir === undefined || root === undefined || flags.some(f => f !== "--cells")) {
  console.error("usage: node compiler/host.mjs <dump folder> <root> [--cells]");
  process.exit(2);
}

const transpiled = path.join(import.meta.dirname, "..", "build", "abap");
await import(pathToFileURL(path.join(transpiled, "init.mjs")).href);
const { zabap2g_compiler: compiler } =
  await import(pathToFileURL(path.join(transpiled, "project", "zabap2g_compiler.clas.mjs")).href);

const files = compiler.ty_files.clone();
for (const name of fs.readdirSync(dumpDir).filter(n => n.endsWith(".tsv")).sort()) {
  const file = compiler.ty_file.clone();
  file.get().name.set(name);
  file.get().text.set(fs.readFileSync(path.join(dumpDir, name), "utf-8"));
  abap.statements.insertInternal({ data: file, table: files });
}

let go;
try {
  go = await compiler.compile({
    files,
    root: new abap.types.String().set(root),
    cells: flags.includes("--cells") ? abap.builtin.abap_true : abap.builtin.abap_false,
  });
} catch (e) {
  if (e?.constructor?.INTERNAL_NAME === "ZABAP2G_CX_COMPILER") {
    console.error(e.text.get());
    process.exit(REFUSED);
  }
  throw e;
}
process.stdout.write(go.get());
