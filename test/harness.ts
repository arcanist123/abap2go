import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { execFileSync } from "node:child_process";
import { isMainThread, workerData } from "node:worker_threads";
import { build } from "../src/build";
import { BuildError, NotCompiled } from "../src/errors";
import { loadPackages } from "../src/load";

const MANIFEST = fs.readFileSync(path.join(__dirname, "..", "..", "examples", "hello", ".abapgit.xml"), "utf-8");
const PROG_XML = (name: string) => `<?xml version="1.0" encoding="utf-8"?>
<abapGit version="v1.0.0" serializer="LCL_OBJECT_PROG" serializer_version="v1.0.0">
 <asx:abap xmlns:asx="http://www.sap.com/abapxml" version="1.0">
  <asx:values>
   <PROGDIR><NAME>${name}</NAME><SUBC>1</SUBC><FIXPT>X</FIXPT><UCCHECK>X</UCCHECK></PROGDIR>
  </asx:values>
 </asx:abap>
</abapGit>
`;
const CLAS_XML = (name: string) => `<?xml version="1.0" encoding="utf-8"?>
<abapGit version="v1.0.0" serializer="LCL_OBJECT_CLAS" serializer_version="v1.0.0">
 <asx:abap xmlns:asx="http://www.sap.com/abapxml" version="1.0">
  <asx:values>
   <VSEOCLASS><CLSNAME>${name}</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>
  </asx:values>
 </asx:abap>
</abapGit>
`;

/**
 * The folder of every package of this process, which goes when the process ends. A worker thread (test/cells/pool.ts)
 * gets that folder as workerData and makes its own inside it, as a worker is ended without its exit handlers. Each
 * package goes as soon as its test is done with it, so that a long run does not fill the disk.
 */
export const tmp = isMainThread
  ? fs.mkdtempSync(path.join(os.tmpdir(), "abap2go-test-"))
  : fs.mkdtempSync(path.join((workerData as { tmp: string }).tmp, "worker-"));
let counter = 0;
if (isMainThread) {
  process.on("exit", () => fs.rmSync(tmp, { recursive: true, force: true }));
}

const remove = (dir: string) => fs.rmSync(dir, { recursive: true, force: true });

/** Writes a package of one source file and more files, by file name, and returns its folder and root name. */
export function writePackage(kind: "prog" | "clas", source: string, files: Record<string, string>): { dir: string; name: string } {
  const dir = path.join(tmp, String(counter++));
  const name = kind === "prog" ? "ZPROBE" : "ZCL_PROBE";
  fs.mkdirSync(path.join(dir, "src"), { recursive: true });
  fs.writeFileSync(path.join(dir, ".abapgit.xml"), MANIFEST);
  fs.writeFileSync(path.join(dir, "src", `${name.toLowerCase()}.${kind}.abap`), source);
  fs.writeFileSync(path.join(dir, "src", `${name.toLowerCase()}.${kind}.xml`), kind === "prog" ? PROG_XML(name) : CLAS_XML(name));
  // last, so that a test can replace the XML of the root
  for (const [file, content] of Object.entries(files)) {
    fs.writeFileSync(path.join(dir, "src", file), content);
  }
  return { dir, name };
}

/**
 * Runs every check before the lowering (both layers of the syntax check and the scope) over a package of one source
 * file, without lowering or Go, and returns the findings as `row:col: message [key]`, empty if it passes.
 */
export function syntaxCheck(kind: "prog" | "clas", source: string, files: Record<string, string> = {}): string[] {
  const { dir } = writePackage(kind, source, files);
  try {
    loadPackages([dir]);
    return [];
  } catch (e) {
    if (!(e instanceof BuildError)) {
      throw e;
    }
    return e.message.split("\n").filter(line => /:\d+:\d+: /.test(line)).map(line => line.replace(/^.*?:(?=\d+:\d+: )/, ""));
  } finally {
    remove(dir);
  }
}

/**
 * The outcome of runCells: the output of the program and the files of its working folder afterwards, or the refusal,
 * with whether it is "not compiled yet".
 */
export type CellsRun = { stdout: string; work: Record<string, string> } | { refused: string; notCompiled: boolean };

/** Writes the files of a working folder, by file name, their bytes in hexadecimal. */
function writeWork(work: string, files: Record<string, string>): void {
  fs.mkdirSync(work, { recursive: true });
  for (const [file, hex] of Object.entries(files)) {
    fs.writeFileSync(path.join(work, file), Buffer.from(hex, "hex"));
  }
}

/** The files of a working folder, by file name, their bytes in hexadecimal. */
function readWork(work: string): Record<string, string> {
  return Object.fromEntries(fs.readdirSync(work).map(file => [file, fs.readFileSync(path.join(work, file)).toString("hex")]));
}

/** The user setup file of the cells that read the session (runtime/go/abap/testdata/template_setup.json). */
const CELL_SETUP = path.join(__dirname, "..", "..", "runtime", "go", "abap", "testdata", "template_setup.json");

/**
 * Builds a report as the cells of a rule table (BuildOptions.cells) and runs it in a working folder of its own, with
 * the files of work in it (by file name, their bytes in hexadecimal). files are more files of the package, by file
 * name (data elements, domains). With a user, the program runs as that user of the setup file of the cells.
 */
export function runCells(source: string, files: Record<string, string> = {}, work: Record<string, string> = {},
    user?: string): CellsRun {
  const { dir, name } = writePackage("prog", source, files);
  try {
    const exe = build({ inputs: [dir], root: name, out: path.join(dir, "out"), cells: true, linkRuntime: true });
    const cwd = path.join(dir, "work");
    writeWork(cwd, work);
    const args = user === undefined ? [] : ["--user-setup", CELL_SETUP, "--user", user];
    const stdout = execFileSync(exe, args, { encoding: "utf-8", maxBuffer: 1 << 29, timeout: 120_000, cwd });
    return { stdout, work: readWork(cwd) };
  } catch (e) {
    if (!(e instanceof BuildError)) {
      throw e;
    }
    return { refused: e.message, notCompiled: e instanceof NotCompiled };
  } finally {
    remove(dir);
  }
}

/**
 * Builds the root from one source file and returns its stdout, or the refusal message, or the runtime error.
 * With a user setup, the executable runs with --user-setup pointing at it; a run it rejects (exit code 2) gives
 * rejected with its message. files are more files of the package, by file name (data elements, domains).
 */
export function run(kind: "prog" | "clas", source: string, userSetup?: object, files: Record<string, string> = {}): { stdout?: string; refused?: string; failed?: string; rejected?: string } {
  const { dir, name } = writePackage(kind, source, files);
  try {
    return buildAndRun(dir, name, userSetup);
  } finally {
    remove(dir);
  }
}

/**
 * Builds the root from one source file and runs it in a working folder of its own, with the files of work in it (by
 * file name, their bytes in hexadecimal), as run does; work is then what the folder holds afterwards.
 */
export function runInFolder(kind: "prog" | "clas", source: string, work: Record<string, string>): { stdout?: string; refused?: string; failed?: string; work?: Record<string, string> } {
  const { dir, name } = writePackage(kind, source, {});
  try {
    const cwd = path.join(dir, "work");
    writeWork(cwd, work);
    const result = buildAndRun(dir, name, undefined, cwd);
    return result.refused !== undefined ? result : { ...result, work: readWork(cwd) };
  } finally {
    remove(dir);
  }
}

function buildAndRun(dir: string, name: string, userSetup?: object, cwd?: string): { stdout?: string; refused?: string; failed?: string; rejected?: string } {
  let exe: string;
  try {
    exe = build({ inputs: [dir], root: name, out: path.join(dir, "out"), linkRuntime: true });
  } catch (e) {
    if (e instanceof BuildError) {
      return { refused: e.message };
    }
    throw e;
  }
  const args: string[] = [];
  if (userSetup !== undefined) {
    const file = path.join(dir, "users.json");
    fs.writeFileSync(file, JSON.stringify(userSetup));
    args.push("--user-setup", file);
  }
  try {
    return { stdout: execFileSync(exe, args, { encoding: "utf-8", stdio: ["ignore", "pipe", "pipe"], cwd }) };
  } catch (e) {
    const err = e as { status?: number; stdout?: string; stderr?: string };
    if (err.status === 1) {
      return { stdout: err.stdout, failed: err.stderr };
    }
    if (err.status === 2) {
      return { stdout: err.stdout, rejected: err.stderr };
    }
    throw e;
  }
}

export const classrun = (body: string) => `CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_probe IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
${body}
  ENDMETHOD.
ENDCLASS.
`;
/** An abapGit object file with the given values. */
export const abapgit = (serializer: string, values: string) => `<?xml version="1.0" encoding="utf-8"?>
<abapGit version="v1.0.0" serializer="${serializer}" serializer_version="v1.0.0">
 <asx:abap xmlns:asx="http://www.sap.com/abapxml" version="1.0">
  <asx:values>
${values}
  </asx:values>
 </asx:abap>
</abapGit>
`;
export const dtel = (name: string, fields: string) => ({
  [`${name.toLowerCase()}.dtel.xml`]: abapgit("LCL_OBJECT_DTEL", `   <DD04V><ROLLNAME>${name}</ROLLNAME><DDLANGUAGE>E</DDLANGUAGE>${fields}<DDTEXT>t</DDTEXT></DD04V>`),
});
export const doma = (name: string, fields: string) => ({
  [`${name.toLowerCase()}.doma.xml`]: abapgit("LCL_OBJECT_DOMA", `   <DD01V><DOMNAME>${name}</DOMNAME><DDLANGUAGE>E</DDLANGUAGE>${fields}<DDTEXT>t</DDTEXT></DD01V>`),
});
/** A dictionary structure (TABL of kind structure) of the given DD03P rows, made with dd03p. */
export const tabl = (name: string, fields: string[]) => ({
  [`${name.toLowerCase()}.tabl.xml`]: abapgit("LCL_OBJECT_TABL", `   <DD02V><TABNAME>${name}</TABNAME><DDLANGUAGE>E</DDLANGUAGE><TABCLASS>INTTAB</TABCLASS><DDTEXT>t</DDTEXT><EXCLASS>1</EXCLASS></DD02V>
   <DD03P_TABLE>
${fields.map(f => `    ${f}`).join("\n")}
   </DD03P_TABLE>`),
});
/** A component of a dictionary structure: its name and the fields that type it. */
export const dd03p = (name: string, fields: string) => `<DD03P><FIELDNAME>${name}</FIELDNAME><ADMINFIELD>0</ADMINFIELD>${fields}</DD03P>`;
/** A dictionary table type (TTYP) of a structured row type, a standard table with the key definition keydef. */
export const ttyp = (name: string, row: string, keydef: string) => ({
  [`${name.toLowerCase()}.ttyp.xml`]: abapgit("LCL_OBJECT_TTYP", `   <DD40V><TYPENAME>${name}</TYPENAME><DDLANGUAGE>E</DDLANGUAGE><ROWTYPE>${row}</ROWTYPE><ROWKIND>S</ROWKIND><DATATYPE>STRU</DATATYPE><ACCESSMODE>T</ACCESSMODE><KEYDEF>${keydef}</KEYDEF><KEYKIND>N</KEYKIND><DDTEXT>t</DDTEXT></DD40V>`),
});
