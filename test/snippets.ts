import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { isMethodBody, Outcome, runBatch } from "./batch";
import { abapgit, dtel, run } from "./harness";

// The snippets of the tests of abaplint/transpiler (test/transpiler) and open-steamgate (test/steamgate), both MIT, see
// LICENSES/, each compiled and run end to end. A .txt file holds the snippets of one source test file, and the class they
// test, if there is one, is the .clas.abap file of the same name beside it:
//
//   *** <name of the source test>
//   * <status lines, if any>
//   <ABAP source>
//
// Without a status line the snippet must run to its end: every ASSERT holds and nothing is output. Status lines:
//   * fails: <name>     the program ends with this runtime error or uncaught exception class
//   * syntax error      the snippet is not valid ABAP, so the compiler must refuse it
//   * abaplint: <issue> the released abaplint refuses or misreads the snippet: it is not run, but with ABAPLINT_GAPS=1,
//                       where it fails as soon as it passes, until the line is removed
//   * waits: <reason>   a statement or operand is not compiled yet; the snippet runs as a todo, so it shows when
//                       it passes, without failing the suite
//
// Snippets without a status line are built many in one program (batch.ts), every other one as a report of its own.

const ROOT = path.join(__dirname, "..", "..", "test");
const FOLDERS = ["transpiler", "steamgate"];

export interface Snippet {
  /** The file, with its folder. */
  file: string;
  name: string;
  line: number;
  fails: string | undefined;
  syntaxError: boolean;
  waits: string | undefined;
  abaplint: string | undefined;
  source: string;
}

export function readSnippets(): Snippet[] {
  const snippets: Snippet[] = [];
  const files = FOLDERS.flatMap(folder => fs.readdirSync(path.join(ROOT, folder)).filter(f => f.endsWith(".txt")).sort()
    .map(f => `${folder}/${f}`));
  for (const file of files) {
    let current: Snippet | undefined;
    const lines: string[] = [];
    const finish = () => {
      if (current !== undefined) {
        current.source = lines.join("\n") + "\n";
        snippets.push(current);
      }
      lines.length = 0;
    };
    fs.readFileSync(path.join(ROOT, file), "utf-8").split(/\r?\n/).forEach((text, i) => {
      if (text.startsWith("*** ")) {
        finish();
        current = { file, name: text.slice(4), line: i + 1, fails: undefined, syntaxError: false, waits: undefined, abaplint: undefined, source: "" };
        return;
      }
      if (current === undefined) {
        return; // the header
      }
      let m: RegExpExecArray | null;
      if (lines.length === 0 && (m = /^\* (fails: |waits: |abaplint: |syntax error$)(.*)$/.exec(text)) !== null) {
        if (m[1] === "fails: ") {
          current.fails = m[2];
        } else if (m[1] === "waits: ") {
          current.waits = m[2];
        } else if (m[1] === "abaplint: ") {
          current.abaplint = m[2];
        } else {
          current.syntaxError = true;
        }
      } else if (text.trim() !== "") {
        lines.push(text);
      }
    });
    finish();
  }
  return snippets;
}

// INT1 and INT2 as data elements of their built-in types
const DDIC = {
  ...dtel("INT1", "<DATATYPE>INT1</DATATYPE><LENG>000003</LENG><OUTPUTLEN>000003</OUTPUTLEN>"),
  ...dtel("INT2", "<DATATYPE>INT2</DATATYPE><LENG>000005</LENG><OUTPUTLEN>000006</OUTPUTLEN>"),
};
const BATCH = 40;

/** The files of the package besides the program: the data elements, and the class the snippets of the file test. */
function packageFiles(file: string): Record<string, string> {
  const name = path.basename(file, ".txt");
  const source = path.join(ROOT, path.dirname(file), `${name}.clas.abap`);
  if (!fs.existsSync(source)) {
    return DDIC;
  }
  return {
    ...DDIC,
    [`${name}.clas.abap`]: fs.readFileSync(source, "utf-8"),
    [`${name}.clas.xml`]: abapgit("LCL_OBJECT_CLAS", `   <VSEOCLASS><CLSNAME>${name.toUpperCase()}</CLSNAME><LANGU>E</LANGU><STATE>1</STATE><FIXPT>X</FIXPT><UNICODE>X</UNICODE></VSEOCLASS>`),
  };
}

function check(s: Snippet, result: Outcome & { stdout?: string }): void {
  const where = `test/${s.file}:${s.line}`;
  if (s.syntaxError) {
    assert.ok(result.refused !== undefined, `${where}: built, but the snippet is not valid ABAP`);
    return;
  }
  assert.equal(result.refused, undefined, `${where}: refused`);
  if (s.fails !== undefined) {
    assert.match(result.failed ?? "", new RegExp(`\\b${s.fails}\\b`), `${where}: expected ${s.fails}`);
  } else {
    assert.equal(result.failed, undefined, `${where}: failed`);
  }
  assert.equal(result.stdout ?? "", "", `${where}: output`);
}

/** Runs a snippet that waits for a release of abaplint: one that passes fails, as its status line has to go. */
function runGap(s: Snippet, say: (line: string) => void): void {
  const result = run("prog", s.source, undefined, packageFiles(s.file));
  try {
    check(s, result);
  } catch (e) {
    say(`still waits for abaplint, ${s.abaplint}: ${result.refused ?? (e as Error).message}`);
    return;
  }
  assert.fail(`test/${s.file}:${s.line}: passes with this abaplint, remove the line "* abaplint: ${s.abaplint}"`);
}

/** Runs share k of n of the snippets: each share is a test file of its own (snippets_<k>.test.ts), run in parallel. */
export function runSnippets(k: number, n: number): void {
  const snippets = readSnippets();
  const title = (s: Snippet) => `${s.file.replace(/\.txt$/, "")}: ${s.name}`;
  assert.equal(new Set(snippets.map(title)).size, snippets.length, "the snippet names are unique per file");
  const plain = (s: Snippet) => s.fails === undefined && !s.syntaxError && s.waits === undefined && s.abaplint === undefined && isMethodBody(s.source);

  const programs: Snippet[][] = snippets.filter(s => !plain(s)).map(s => [s]);
  // the snippets of a file with a class share a program with each other only
  const groups = new Map<string, Snippet[]>();
  for (const s of snippets.filter(plain)) {
    const key = packageFiles(s.file) === DDIC ? "" : s.file;
    groups.set(key, [...groups.get(key) ?? [], s]);
  }
  for (const group of groups.values()) {
    for (let i = 0; i < group.length; i += BATCH) {
      programs.push(group.slice(i, i + BATCH));
    }
  }
  for (const program of programs.filter((_, i) => i % n === k - 1)) {
    if (program.length === 1) {
      const [s] = program;
      if (s.abaplint !== undefined) {
        test(title(s), { skip: process.env.ABAPLINT_GAPS !== "1" && `abaplint: ${s.abaplint}` }, t => runGap(s, line => t.diagnostic(line)));
        continue;
      }
      test(title(s), { todo: s.waits }, () => check(s, run("prog", s.source, undefined, packageFiles(s.file))));
      continue;
    }
    let outcomes: Outcome[] | undefined;
    program.forEach((s, i) => test(title(s), () => {
      outcomes ??= runBatch(program.map(p => p.source), packageFiles(program[0].file));
      check(s, outcomes[i]);
    }));
  }
}
