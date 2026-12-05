// The classes of compiler/src as the transpiler writes them into build/abap (npm run build:abap), for the hosts of
// the compiler on the transpiler: compiler/host.mjs and compiler/roundtrip.mjs.
import * as fs from "node:fs";
import * as path from "node:path";
import { pathToFileURL } from "node:url";

const transpiled = path.join(import.meta.dirname, "..", "build", "abap");
await import(pathToFileURL(path.join(transpiled, "init.mjs")).href);

/** The transpiled global class of that name, lower case. */
export async function abapClass(name) {
  const module = await import(pathToFileURL(path.join(transpiled, "project", `${name}.clas.mjs`)).href);
  return module[name];
}

const dump = await abapClass("zabap2g_dump");

/** The .tsv files of a dump folder as a ZABAP2G_DUMP=>TY_FILES. */
export function dumpFiles(dir) {
  const files = dump.ty_files.clone();
  for (const name of fs.readdirSync(dir).filter(n => n.endsWith(".tsv")).sort()) {
    const file = dump.ty_file.clone();
    file.get().name.set(name);
    file.get().text.set(fs.readFileSync(path.join(dir, name), "utf-8"));
    abap.statements.insertInternal({ data: file, table: files });
  }
  return files;
}
