// The host of the ABAP compiler on the transpiler (docs/compiler_roadmap.md, "The self-hosted compiler", step 2):
//
//   node compiler/host.mjs <dump folder> <root> [--cells]
//
// It reads the .tsv files of the dump, calls ZABAP2G_COMPILER=>COMPILE as transpiled into build/abap
// (npm run build:abap) and writes the Go source to stdout. A root the compiler refuses ends with exit code 3 and the
// text of the exception on stderr. Once the compiler is compiled, the report ZABAP2G_MAIN takes this host's place
// (docs/bootstrap_subset.md, "The entry point").
import { abapClass, dumpFiles } from "./transpiled.mjs";

const REFUSED = 3;

const [dumpDir, root, ...flags] = process.argv.slice(2);
if (dumpDir === undefined || root === undefined || flags.some(f => f !== "--cells")) {
  console.error("usage: node compiler/host.mjs <dump folder> <root> [--cells]");
  process.exit(2);
}

const compiler = await abapClass("zabap2g_compiler");
const files = dumpFiles(dumpDir);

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
