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
  if (def.startsWith("<")) {
    const t = table(def);
    assert.ok(/^(std|sorted|hashed)$/.test(t.kind) && /^(empty|default|(non)?unique:[\w,-]+)$/.test(t.key) &&
      t.options.every((o, i) => i === 0 && /^size:\d+$/.test(o) || SECONDARY.test(o)),
      `${file}: table type ${def}`);
    checkDefinition(file, types, t.row);
    return;
  }
  if (def.startsWith("{")) {
    for (const c of components(def)) {
      checkDefinition(file, types, c.def);
    }
    return;
  }
  if (def.startsWith("&")) {
    checkDefinition(file, types, def.slice(1));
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

/** A secondary key of a table definition: name=nonunique:components, name=unique:components or name=hashed:components. */
const SECONDARY = /^(\w+)=(nonunique|unique|hashed):([\w,-]+)$/;
const SECONDARY_KINDS: Record<string, string> =
  { nonunique: "NON-UNIQUE SORTED", unique: "UNIQUE SORTED", hashed: "UNIQUE HASHED" };

/** The parts of a table definition <kind key row size:n name=key ...>, n the INITIAL SIZE, both kinds of option optional. */
export const table = (def: string) => {
  const [kind, key, row, ...options] = splitItems(def.slice(1, -1));
  const size = options.find(o => o.startsWith("size:"));
  const secondary = options.flatMap(o => {
    const m = SECONDARY.exec(o);
    return m === null ? [] : [{ name: m[1], kind: m[2], components: m[3].split(",") }];
  });
  return { kind, key, row, options, size, secondary };
};

const KINDS: Record<string, string> = { std: "STANDARD", sorted: "SORTED", hashed: "HASHED" };

/** The types of one cell: the TYPES declarations it needs, and the ABAP name of each type of the file. */
export class CellTypes {
  readonly setup: string[] = [];
  private declared = new Set<string>();
  private rows = 0;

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
      if (def.startsWith("{") && /[{ ]\*\w*:/.test(def)) {
        this.setup.push(...this.statements(typeName, def));
      } else if (def.startsWith("{")) {
        const body = this.body(def);
        this.setup.push(`TYPES: BEGIN OF ${typeName},`, ...body, `END OF ${typeName}.`);
      } else if (def.startsWith("<")) {
        this.setup.push(`TYPES ${typeName} TYPE ${this.tableType(def)}.`);
      } else if (def.startsWith("&")) {
        this.setup.push(`TYPES ${typeName} TYPE REF TO ${this.named(def.slice(1))}.`);
      } else {
        this.setup.push(`TYPES ${typeName} TYPE ${this.abap(def)}.`);
      }
    }
    return typeName;
  }

  /**
   * The name of a type of the file or an elementary type, for TABLE OF and REF TO, which take no LENGTH: an elementary
   * type with a length gets a type of its own.
   */
  private named(name: string): string {
    if (this.types.has(name)) {
      return this.abap(name);
    }
    if (!/LENGTH/.test(abapType(name))) {
      return abapType(name);
    }
    const typeName = `${name.replace(".", "_")}_${this.n}`;
    if (!this.declared.has(typeName)) {
      this.declared.add(typeName);
      this.setup.push(`TYPES ${typeName} TYPE ${abapType(name)}.`);
    }
    return typeName;
  }

  /** The ABAP type of the rows of a table type of the file. */
  row(name: string): string {
    return this.named(table(this.types.get(name)!).row);
  }

  /** The names of the secondary keys of a table type of the file. */
  secondary(name: string): string[] {
    return table(this.types.get(name)!).secondary.map(k => k.name);
  }

  /** The ABAP of a table definition, after TYPE: its row a type of the file or an elementary type, given a name. */
  private tableType(def: string): string {
    const t = table(def);
    const row = this.named(t.row);
    const [unique, components] = t.key.split(":");
    const key = t.key === "empty" ? "EMPTY KEY" : t.key === "default" ? "DEFAULT KEY"
      : `${unique === "unique" ? "UNIQUE" : "NON-UNIQUE"} KEY ${components.split(",").join(" ")}`;
    const size = t.size === undefined ? "" : ` INITIAL SIZE ${t.size.slice("size:".length)}`;
    const secondary = t.secondary
      .map(k => ` WITH ${SECONDARY_KINDS[k.kind]} KEY ${k.name} COMPONENTS ${k.components.join(" ")}`).join("");
    return `${KINDS[t.kind]} TABLE OF ${row}${size} WITH ${key}${secondary}`;
  }

  /** The components of a structure, nested structures in place, each line ending with a comma. */
  private body(def: string): string[] {
    const out: string[] = [];
    for (const c of components(def)) {
      if (c.def.startsWith("{")) {
        out.push(`BEGIN OF ${c.name},`, ...this.body(c.def), `END OF ${c.name},`);
      } else if (c.def.startsWith("<")) {
        out.push(`${c.name} TYPE ${this.tableType(c.def)},`);
      } else if (c.def.startsWith("&")) {
        out.push(`${c.name} TYPE REF TO ${this.named(c.def.slice(1))},`);
      } else {
        out.push(`${c.name} TYPE ${this.abap(c.def)},`);
      }
    }
    return out;
  }

  /**
   * A structure with an include as statements of their own, as INCLUDE TYPE ends a chain: a component *:type is a
   * plain INCLUDE TYPE of a type of the file, *g:type one with AS g.
   */
  private statements(name: string, def: string): string[] {
    const out = [`TYPES BEGIN OF ${name}.`];
    for (const c of components(def)) {
      const group = /^\*(\w*)$/.exec(c.name);
      if (group !== null) {
        out.push(`INCLUDE TYPE ${this.abap(c.def)}${group[1] === "" ? "" : ` AS ${group[1]}`}.`);
      } else if (c.def.startsWith("{")) {
        out.push(...this.statements(c.name, c.def));
      } else {
        out.push(`TYPES ${this.body(`{${c.name}:${c.def}}`)[0].replace(/,$/, ".")}`);
      }
    }
    out.push(`TYPES END OF ${name}.`);
    return out;
  }

  /** The statements that give the data object target of a type of the file or an elementary type its value. */
  assign(target: string, name: string, value: string): string[] {
    const def = this.types.get(name) ?? name;
    if (def.startsWith("&")) {
      // a value given before the code holds the initial reference only, which a declaration has
      assert.equal(value, "initial", `reference value ${value}`);
      return [];
    }
    if (def.startsWith("<")) {
      return this.fill(target, def, value);
    }
    if (!def.startsWith("{")) {
      if (this.types.has(def)) {
        return this.assign(target, def, value);
      }
      return assign(target, def, value.replace(/^\[/, "").replace(/\]$/, ""));
    }
    const comps = this.spliced(def);
    const items = splitItems(value.slice(1, -1));
    assert.ok(value.startsWith("{") && items.length === comps.length, `value ${value} of ${def}`);
    return comps.flatMap((c, i) => this.assignDef(`${target}-${c.name}`, c.def, items[i]));
  }

  /**
   * The statements that fill the table target, empty before, with the rows of value through a work area each: a
   * standard table by APPEND, a hashed one by INSERT in the order given, a sorted one by INSERT from the last row, so
   * that rows of an equal key keep the order given, but one with secondary keys too in the order given, which the order
   * of equal secondary keys depends on.
   */
  private fill(target: string, def: string, value: string): string[] {
    const t = table(def);
    const rows = splitItems(value.slice(1, -1));
    assert.ok(value.startsWith("<"), `value ${value} of ${def}`);
    const out: string[] = [];
    const order = t.kind === "sorted" && t.secondary.length === 0 ? [...rows.keys()].reverse() : [...rows.keys()];
    for (const k of order) {
      const w = `w${++this.rows}_${this.n}`;
      const rowType = this.named(t.row);
      out.push(`DATA ${w} TYPE ${rowType}.`, ...this.assign(w, t.row, rows[k]),
        t.kind === "std" ? `APPEND ${w} TO ${target}.` : `INSERT ${w} INTO TABLE ${target}.`);
    }
    return out;
  }

  private assignDef(target: string, def: string, value: string): string[] {
    if (def.startsWith("<")) {
      return this.fill(target, def, value);
    }
    if (def.startsWith("{")) {
      const comps = this.spliced(def);
      const items = splitItems(value.slice(1, -1));
      return comps.flatMap((c, i) => this.assignDef(`${target}-${c.name}`, c.def, items[i]));
    }
    return this.assign(target, def, value);
  }

  /** The components of a structure as a value lists them: those of an include, *:type or *g:type, spliced in. */
  private spliced(def: string): { name: string, def: string }[] {
    return components(def).flatMap(c => c.name.startsWith("*") ? this.spliced(this.types.get(c.def) ?? c.def) : [c]);
  }
}
