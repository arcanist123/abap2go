// Reads a dump with ZABAP2G_DUMP=>READ and writes it again with ZABAP2G_DUMP=>WRITE, so that the tests can check the
// reader against the files the frontend wrote (test/abap_compiler.test.ts):
//
//   node compiler/roundtrip.mjs <dump folder> <out folder>
import * as fs from "node:fs";
import * as path from "node:path";
import { abapClass, dumpFiles } from "./transpiled.mjs";

const [dumpDir, outDir] = process.argv.slice(2);
if (dumpDir === undefined || outDir === undefined) {
  console.error("usage: node compiler/roundtrip.mjs <dump folder> <out folder>");
  process.exit(2);
}
const dump = await abapClass("zabap2g_dump");
const files = await dump.write({ dump: await dump.read({ files: dumpFiles(dumpDir) }) });
fs.mkdirSync(outDir, { recursive: true });
for (const file of files.array()) {
  fs.writeFileSync(path.join(outDir, file.get().name.get()), file.get().text.get(), "utf-8");
}
