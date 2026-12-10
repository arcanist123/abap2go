import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { abapType, assign } from "./values";

// The types a cell file declares for itself: a line `#type <name> <definition>`, read the same way by the Go runners
// (runtime/go/abap/celltypes_test.go, which explains the notation). Here each becomes a TYPES declaration of the cell,
// its name carrying the number of the cell.

const TESTDATA = path.join(__dirname, "..", "..", "..", "runtime", "go", "abap", "testdata");

/** The definitions of the types declared in a cell file of testdata, by name. */
export function cellFileTypes(file: string): Map<string, string> {
  const types = new Map<string, string>();
  for (const line of fs.readFileSync(path.join(TESTDATA, file), "utf-8").split(/\r?\n/)) {
    const m = /^#type (\S+) (.*)$/.exec(line);
    if (m !== null) {
      assert.ok(!types.has(m[1]) && !isElementary(m[1]), `${file}: type line ${line}`);
      checkDefinition(file, types, m[2]);
      types.set(m[1], m[2]);
    }
  }
  return types;
}

function isElementary(name: string): boolean {
  try {
    abapType(name);
    return true;
  } catch {
    return false;
  }
}

/** A definition names only elementary types and types declared before it, as the Go runners require. */
function checkDefinition(file: string, types: Map<string, string>, def: string): void {
  if (def.startsWith("{")) {
    for (const c of components(def)) {
      checkDefinition(file, types, c.def);
    }
    return;
  }
  assert.ok(types.has(def) || isElementary(def), `${file}: type ${def} is neither elementary nor declared before`);
}

/**
 * The items of a value or a definition: separated by blanks outside brackets, the text in square brackets taken as it
 * is (splitItems in runtime/go/abap/structure_test.go).
 */
export function splitItems(column: string): string[] {
  if (column === "") {
    return [];
  }
  const out: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < column.length; i++) {
    const c = column[i];
    if (c === "[") {
      i = column.indexOf("]", i);
    } else if (c === "{" || c === "<") {
      depth++;
    } else if (c === "}" || c === ">") {
      depth--;
    } else if (c === " " && depth === 0) {
      out.push(column.slice(start, i));
      start = i + 1;
    }
  }
  out.push(column.slice(start));
  return out;
}

const components = (def: string) => splitItems(def.slice(1, -1)).map(item => {
  const colon = item.indexOf(":");
  return { name: item.slice(0, colon), def: item.slice(colon + 1) };
});

/** The types of one cell: the TYPES declarations it needs, and the ABAP name of each type of the file. */
export class CellTypes {
  readonly setup: string[] = [];
  private declared = new Set<string>();

  constructor(private types: Map<string, string>, private n: number) {}

  /** The ABAP type of a type of the file or an elementary type, declaring what it needs. */
  abap(name: string): string {
    const def = this.types.get(name);
    if (def === undefined) {
      return abapType(name);
    }
    const typeName = `${name}_${this.n}`;
    if (!this.declared.has(name)) {
      this.declared.add(name);
      if (def.startsWith("{")) {
        const body = this.body(def);
        this.setup.push(`TYPES: BEGIN OF ${typeName},`, ...body, `END OF ${typeName}.`);
      } else {
        this.setup.push(`TYPES ${typeName} TYPE ${this.abap(def)}.`);
      }
    }
    return typeName;
  }

  /** The components of a structure, nested structures in place, each line ending with a comma. */
  private body(def: string): string[] {
    const out: string[] = [];
    for (const c of components(def)) {
      if (c.def.startsWith("{")) {
        out.push(`BEGIN OF ${c.name},`, ...this.body(c.def), `END OF ${c.name},`);
      } else {
        out.push(`${c.name} TYPE ${this.abap(c.def)},`);
      }
    }
    return out;
  }

  /** The statements that give the data object target of a type of the file or an elementary type its value. */
  assign(target: string, name: string, value: string): string[] {
    const def = this.types.get(name) ?? name;
    if (!def.startsWith("{")) {
      if (this.types.has(def)) {
        return this.assign(target, def, value);
      }
      return assign(target, def, value.replace(/^\[/, "").replace(/\]$/, ""));
    }
    const comps = components(def);
    const items = splitItems(value.slice(1, -1));
    assert.ok(value.startsWith("{") && items.length === comps.length, `value ${value} of ${def}`);
    return comps.flatMap((c, i) => this.assignDef(`${target}-${c.name}`, c.def, items[i]));
  }

  private assignDef(target: string, def: string, value: string): string[] {
    if (def.startsWith("{")) {
      const comps = components(def);
      const items = splitItems(value.slice(1, -1));
      return comps.flatMap((c, i) => this.assignDef(`${target}-${c.name}`, c.def, items[i]));
    }
    return this.assign(target, def, value);
  }
}
