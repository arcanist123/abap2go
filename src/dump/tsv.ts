import * as fs from "node:fs";
import * as path from "node:path";

/** One row of a dump file: its values by column name, "" for none. */
export type Row = Record<string, string>;

// Most values hold none of the characters escaped, and a dump has hundreds of thousands of them: those are taken as
// they are.
const ESCAPED = /[\\\t\n\r]/;

function escape(value: string): string {
  if (!ESCAPED.test(value)) {
    return value;
  }
  return value.replace(/\\/g, "\\\\").replace(/\t/g, "\\t").replace(/\n/g, "\\n").replace(/\r/g, "\\r");
}

function unescape(value: string): string {
  if (!value.includes("\\")) {
    return value;
  }
  return value.replace(/\\(.)/g, (_, c: string) => c === "t" ? "\t" : c === "n" ? "\n" : c === "r" ? "\r" : c);
}

/** Writes a dump file (docs/dump_format.md, "Files"): a header line, then one line per row. */
export function writeTable(dir: string, name: string, columns: readonly string[], rows: readonly Row[]): void {
  const lines = [columns.join("\t"), ...rows.map(row => columns.map(c => escape(row[c] ?? "")).join("\t"))];
  fs.writeFileSync(path.join(dir, `${name}.tsv`), lines.join("\n") + "\n", "utf-8");
}

/** Reads a dump file into its rows; the header names the columns. */
export function readTable(dir: string, name: string): Row[] {
  const lines = fs.readFileSync(path.join(dir, `${name}.tsv`), "utf-8").split("\n");
  if (lines[lines.length - 1] === "") {
    lines.pop();
  }
  const columns = lines[0].split("\t");
  return lines.slice(1).map(line => {
    const values = line.split("\t");
    const row: Row = {};
    columns.forEach((c, i) => row[c] = unescape(values[i] ?? ""));
    return row;
  });
}
