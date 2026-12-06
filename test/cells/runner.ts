import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { pool } from "./pool";
import { DDIC } from "./values";

// The runner of a rule table end to end: the cells of runtime/go/abap/testdata/<table> become the processing blocks
// of reports, many to a report, built as cells (BuildOptions.cells) and run. As on the generic path
// (runtime/go/abap/table_test.go), a cell
//   - passes, or
//   - is pending: it runs, or is refused as a syntax error, and that differs. testdata/compiled/<table> lists these
//     cells, line for line, or
//   - is unsupported: the compiler refuses it as not compiled yet or out of its scope, or the runtime cannot hold a
//     value of it, or
//   - is not run: it says nothing about statically typed operands.
// A test fails when a cell that is not listed differs, when a listed cell passes, when a listed line is no pending cell
// any more, when the number of passing cells is not the one the list records (so that no compiled cell turns into a
// refused one unnoticed), and when a data object of any cell breaks an invariant of docs/spec/storage.md. After a
// change of the compiler, the runtime or a table, `UPDATE_CELLS=1 npm test` rewrites the lists; every line it adds is
// a cell that differs, so read them. CELLS_REPORT=1 prints what each of them gives, and why cells are unsupported or
// not run.

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");
const LISTS = path.join(TESTDATA, "compiled");
const UPDATE = process.env.UPDATE_CELLS === "1";
const REPORT = process.env.CELLS_REPORT === "1";
// CELLS_MATCH=<regex> runs only the lines of a table that match it, to check a change quickly. The list is then compared
// for these lines only, without the number of passing cells, which is that of the whole table; UPDATE_CELLS is refused.
const MATCH = process.env.CELLS_MATCH === undefined ? undefined : new RegExp(process.env.CELLS_MATCH);
if (MATCH !== undefined && UPDATE) {
  throw new Error("CELLS_MATCH runs part of a table, UPDATE_CELLS needs all of it");
}

/** The cells of one program: enough to keep builds short, few enough that a defect is found in good time. */
const CELLS_PER_PROGRAM = 2000;

/** How a cell of a program ran. */
export interface CellRun {
  /** "" at its end, else EXC:<class>, DUMP:<runtime error> or PANIC:<message>. */
  end: string;
  /** The type and the value of a data object of the cell, by name, as abap.TypeName and abap.Notation write them. */
  type(name: string): string;
  value(name: string): string;
  /** The bytes of a file of the working folder after the program, in hexadecimal; undefined when there is none. */
  file(name: string): string | undefined;
}

/** The ABAP of a cell. Its data objects carry the cell's number, so cells of one program share none. */
export interface CellCode {
  /** Declarations and the statements that give the operands their values. */
  setup: string[];
  /** The statements the cell tests: a syntax error on one of them is an outcome of the cell, "SYNTAX". */
  tested: string[];
  /** The outcome of a run, in the notation of the table's expected column. */
  outcome(run: CellRun): string;
  /** The expected outcome with statically typed operands, where it is not the table's. */
  want?: string;
  /** The files in the working folder of the program before it runs, by file name, their bytes in hexadecimal. */
  files?: Record<string, string>;
  /**
   * The user of runtime/go/abap/testdata/template_setup.json the program runs as, for the cells that read the session;
   * without one it runs without a setup. Cells of different users are in different programs.
   */
  user?: string;
  /**
   * The country key of SET COUNTRY, which the runner puts ahead of the cell's setup. Cells of different countries are in
   * different programs, as the country lasts for the session.
   */
  country?: string;
}

export type Cell = CellCode | { unsupported: string } | { notRun: string };

export interface Table {
  /** The columns of a line, the last `expected` of them the expected outcome. */
  columns: number;
  expected: number;
  /** The cell of a line; n is a number no other cell of the table has. */
  cell(cols: string[], want: string, n: number): Cell;
}

interface Pending {
  line: number;
  text: string;
  want: string;
  got: string;
  /** The finding of a refusal. */
  note: string;
}

interface Runnable {
  line: number;
  text: string;
  want: string;
  n: number;
  code: CellCode;
}

class Counts {
  private counts = new Map<string, number>();
  add(reason: string) {
    this.counts.set(reason, (this.counts.get(reason) ?? 0) + 1);
  }
  get total() {
    return [...this.counts.values()].reduce((a, b) => a + b, 0);
  }
  lines(heading: string): string[] {
    return [...this.counts].sort().map(([reason, count]) => `  ${heading}: ${count}, ${reason}`);
  }
}

class Results {
  cells = 0;
  passed = 0;
  pending: Pending[] = [];
  unsupported = new Counts();
  notRun = new Counts();
  /** Defects that no list excuses. */
  invalid: string[] = [];

  judge(cell: Runnable, got: string, note = "") {
    const want = cell.code.want ?? cell.want;
    if (got === want) {
      this.passed++;
    } else {
      this.pending.push({ line: cell.line, text: cell.text, want, got, note });
    }
  }
}

/** *{n} and 0{n} in an expected column stand for n asterisks and n zeros. */
const expandRepeats = (s: string) => s.replace(/([*0])\{(\d+)\}/g, (_, c: string, n: string) => c.repeat(Number(n)));

/** Registers one test per table: its cells, compiled and run. */
export function runTable(name: string, table: Table): void {
  test(`compiled cells: ${name}`, async t => {
    const results = new Results();
    const runnable: Runnable[] = [];
    fs.readFileSync(path.join(TESTDATA, name), "utf-8").split(/\r?\n/).forEach((text, i) => {
      if (text === "" || text.startsWith("#") || (MATCH !== undefined && !MATCH.test(text))) {
        return;
      }
      const cols = text.split("\t");
      assert.equal(cols.length, table.columns, `${name} line ${i + 1}: columns`);
      const want = expandRepeats(cols.slice(table.columns - table.expected).join("\t"));
      const n = ++results.cells;
      const cell = table.cell(cols, want, n);
      if ("unsupported" in cell) {
        results.unsupported.add(cell.unsupported);
      } else if ("notRun" in cell) {
        results.notRun.add(cell.notRun);
      } else {
        runnable.push({ line: i + 1, text, want, n, code: cell });
      }
    });
    const programs: Promise<void>[] = [];
    // a program per session: a user and the country of SET COUNTRY
    const sessions = new Map<string, Runnable[]>();
    for (const cell of runnable) {
      const key = `${cell.code.user ?? ""}/${cell.code.country ?? ""}`;
      const cells = sessions.get(key) ?? [];
      cells.push(cell);
      sessions.set(key, cells);
    }
    for (const cells of sessions.values()) {
      for (let from = 0; from < cells.length; from += CELLS_PER_PROGRAM) {
        programs.push(runProgram(cells.slice(from, from + CELLS_PER_PROGRAM), results, cells[0].code.user));
      }
    }
    await Promise.all(programs);
    const summary = `${name}: ${results.cells} cells, ${results.passed} pass, ${results.pending.length} pending, `
      + `${results.unsupported.total} unsupported, ${results.notRun.total} not run`;
    const reasons = [...results.unsupported.lines("unsupported"), ...results.notRun.lines("not run")];
    t.diagnostic([summary, ...REPORT ? reasons : []].join("\n"));
    check(name, results);
  });
}

/** The lines of a statement, broken at blanks outside literals where it is longer than an ABAP line may be. */
function wrap(line: string): string[] {
  const out: string[] = [];
  let current = "";
  for (const token of line.match(/'[^']*'|`(?:[^`]|``)*`|\|[^|]*\||[^ ]+| /g) ?? []) {
    if (current.length + token.length > 250 && current.trim() !== "") {
      out.push(current.trimEnd());
      current = "  ";
    }
    current += token;
  }
  out.push(current.trimEnd());
  return out;
}

/** Builds one program of the cells, without those the compiler refuses, runs it and judges every cell. */
async function runProgram(cells: Runnable[], results: Results, user?: string): Promise<void> {
  let left = cells;
  let stdout: string | undefined;
  let after: Record<string, string> = {};
  for (let round = 1; stdout === undefined; round++) {
    assert.ok(round <= 20, "the compiler still refuses cells after 20 builds");
    // a program declares abap_bool, abap_true and abap_false itself (docs/bootstrap_subset.md, "Types")
    const source = ["REPORT zprobe.", "TYPES abap_bool TYPE c LENGTH 1.", "CONSTANTS abap_true TYPE abap_bool VALUE `X`.",
      "CONSTANTS abap_false TYPE abap_bool VALUE ` `."];
    // per line of the source, from line 1: its cell, and whether it is one of the tested statements
    const owners: ({ cell: Runnable; tested: boolean } | undefined)[] = source.map(() => undefined);
    owners.unshift(undefined);
    const add = (line: string, cell: Runnable, tested: boolean) => {
      for (const l of wrap(line)) {
        source.push(l);
        owners.push({ cell, tested });
      }
    };
    for (const cell of left) {
      add("START-OF-SELECTION.", cell, false);
      if (cell.code.country !== undefined) {
        add(`SET COUNTRY '${cell.code.country}'.`, cell, false);
      }
      cell.code.setup.forEach(l => add(l, cell, false));
      // set when the operands have their values, so that an exception of the setup is not taken for one of the cell
      add(`DATA ready_${cell.n} TYPE c LENGTH 1.`, cell, false);
      add(`ready_${cell.n} = 'X'.`, cell, false);
      cell.code.tested.forEach(l => add(l, cell, true));
    }
    const work = Object.assign({}, ...left.map(cell => cell.code.files ?? {})) as Record<string, string>;
    const run = await pool.run(source.join("\n") + "\n", DDIC, work, user);
    if ("stdout" in run) {
      stdout = run.stdout;
      after = run.work;
    } else {
      const refused = refusals(run.refused, run.notCompiled, owners);
      for (const [cell, refusal] of refused) {
        if (refusal.unsupported !== undefined) {
          results.unsupported.add(refusal.unsupported);
        } else if (refusal.scope !== undefined) {
          results.judge(cell, "SCOPE", refusal.scope);
        } else {
          results.judge(cell, "SYNTAX", refusal.syntax);
        }
      }
      left = left.filter(c => !refused.has(c));
    }
  }

  const lines = stdout.split("\n").filter(l => l !== "");
  // the first block holds the statements before the first START-OF-SELECTION, here none
  assert.equal(lines.length, left.length + 1, "one line of output per cell");
  left.forEach((cell, k) => {
    const report = JSON.parse(lines[k + 1]) as { end?: string; data: Record<string, [string, string]>; invalid?: string[] };
    for (const finding of report.invalid ?? []) {
      results.invalid.push(`line ${cell.line}: ${cell.text}: ${finding}`);
    }
    if (report.invalid !== undefined) {
      return;
    }
    const data = (name: string) => {
      const d = report.data[name.toLowerCase()];
      assert.ok(d !== undefined, `line ${cell.line}: no data object ${name}`);
      return d;
    };
    const end = report.end ?? "";
    if (cell.code.setup.length > 0 && data(`ready_${cell.n}`)[1] !== "[X]") {
      results.judge(cell, `SET:${end}`);
    } else {
      results.judge(cell, cell.code.outcome({ end, type: n => data(n)[0], value: n => data(n)[1], file: n => after[n] }));
    }
  });
}

/**
 * The cells a refusal is about, each with its outcome: unsupported when the compiler does not compile it, out of scope
 * ("SCOPE") when the scope pass refuses one of its tested statements, or the syntax error. Every finding must be about
 * a cell, and a syntax error about its tested statements: elsewhere it is a defect of the runner or of the compiler.
 */
function refusals(message: string, notCompiled: boolean, owners: ({ cell: Runnable; tested: boolean } | undefined)[]) {
  const out = new Map<Runnable, { syntax?: string; scope?: string; unsupported?: string }>();
  let scope = false;
  for (const text of message.split("\n")) {
    // the headings of loadPackages: the findings of the syntax check come before those of the scope
    if (text.startsWith("the packages ")) {
      scope = text.includes("does not support");
      continue;
    }
    const finding = /zprobe\.prog\.abap:(\d+):\d+: (.*)$/i.exec(text);
    if (finding === null) {
      continue;
    }
    const owner = owners[Number(finding[1])];
    assert.ok(owner !== undefined, `a finding outside the cells: ${text}`);
    const { cell, tested } = owner;
    if (scope && tested && !notCompiled) {
      if (!out.has(cell)) {
        out.set(cell, { scope: finding[2] });
      }
    } else if (notCompiled || scope) {
      // without the statement it quotes and the names and numbers of the cell, so that the reasons can be counted
      const reason = finding[2].replace(/^.*: (?=only |the operator )/, "").replace(/\b\w+_\d+\b/g, "x").replace(/\d+/g, "9");
      out.set(cell, { unsupported: reason.length > 90 ? `${reason.slice(0, 90)}...` : reason });
    } else {
      assert.ok(tested, `line ${cell.line}: ${cell.text}: refused outside the tested statements: ${finding[2]}`);
      if (!out.has(cell)) {
        out.set(cell, { syntax: finding[2] });
      }
    }
  }
  assert.ok(out.size > 0, message);
  return out;
}

/** Compares the results with the list of the table, or rewrites the list. */
function check(name: string, results: Results): void {
  const file = path.join(LISTS, name);
  const findings = results.invalid.map(f => `a broken invariant, ${f}`);
  const pending = results.pending.sort((a, b) => a.line - b.line);
  if (REPORT) {
    for (const p of pending) {
      console.log(`${name} line ${p.line}: ${p.text}\n  got ${JSON.stringify(p.got)}, want ${JSON.stringify(p.want)}`
        + (p.note === "" ? "" : `\n  ${p.note}`));
    }
  }
  if (UPDATE) {
    const header = [
      `# The cells of ../${name} compiled and run end to end, see test/cells/runner.ts: how many pass, and then,`,
      "# line for line, those that differ. Remove a line once its cell passes.",
    ];
    fs.mkdirSync(LISTS, { recursive: true });
    fs.writeFileSync(file, [...header, `passes\t${results.passed}`, ...pending.map(p => p.text)].join("\n") + "\n");
  } else {
    const lines = fs.existsSync(file) ? fs.readFileSync(file, "utf-8").split(/\r?\n/) : [];
    const content = lines.filter(l => l !== "" && !l.startsWith("#"));
    const passes = content.find(l => l.startsWith("passes\t"))?.slice("passes\t".length);
    const listed = new Set(content.filter(l => !l.startsWith("passes\t")));
    for (const p of pending) {
      if (!listed.has(p.text)) {
        findings.push(`line ${p.line}: ${p.text}: got ${short(p.got)}, want ${short(p.want)}${p.note && `: ${p.note}`}`);
      }
    }
    const still = new Set(pending.map(p => p.text));
    for (const text of listed) {
      if (!still.has(text) && (MATCH === undefined || MATCH.test(text))) {
        findings.push(`${file} lists a line that is no pending cell: ${text}`);
      }
    }
    if (MATCH === undefined && passes !== String(results.passed)) {
      findings.push(`${results.passed} cells pass, ${file} records ${passes ?? "none"}`);
    }
  }
  assert.deepEqual(findings.slice(0, 60), [], `${findings.length} findings in ${results.cells} cells`);
}

const short = (s: string) => JSON.stringify(s.length > 120 ? `${s.slice(0, 100)}... (${s.length} characters)` : s);
