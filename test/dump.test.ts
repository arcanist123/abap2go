import { test } from "node:test";
import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { dump } from "../src/build";
import { readTable, writeTable } from "../src/dump/tsv";
import { abapgit, tmp, writePackage } from "./harness";

test("dump files keep backslashes, tabs, line feeds, carriage returns and empty values", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "abap2go-dump-"));
  const rows = [
    { id: "1", text: "`a\\tb`" },
    { id: "2", text: "x\ty\nz\r\\" },
    { id: "3", text: "" },
  ];
  writeTable(dir, "t", ["id", "text"], rows);
  assert.equal(fs.readFileSync(path.join(dir, "t.tsv"), "utf-8").split("\n").length, 5);
  assert.deepEqual(readTable(dir, "t"), rows);
});

// Table types (docs/dump_format.md, "types.tsv", "keys.tsv" and "secondary_keys.tsv"): every table type of a data
// object, its kind, its primary key with the default key resolved and its secondary keys; a table with a header line
// and a generic table type are other.
test("the dump writes every table type with its keys", () => {
  const { dir: input } = writePackage("prog", `REPORT zprobe.
TYPES BEGIN OF ty_sub.
  TYPES a TYPE n LENGTH 2.
  TYPES b TYPE f.
TYPES END OF ty_sub.
TYPES BEGIN OF ty_row.
  TYPES name TYPE string.
  TYPES n TYPE i.
  TYPES sub TYPE ty_sub.
  TYPES x TYPE xstring.
TYPES END OF ty_row.
DATA standard TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
DATA strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA sorted TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY n name.
DATA nonunique TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE KEY n.
DATA again TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY n name.
DATA nokey TYPE TABLE OF ty_row.
DATA default TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.
DATA sorteddefault TYPE SORTED TABLE OF ty_row WITH NON-UNIQUE DEFAULT KEY.
DATA ints TYPE STANDARD TABLE OF i WITH DEFAULT KEY.
DATA nested TYPE STANDARD TABLE OF ty_row WITH NON-UNIQUE KEY sub-a name.
DATA line TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
DATA hashed TYPE HASHED TABLE OF ty_row WITH UNIQUE KEY name.
DATA secondary TYPE SORTED TABLE OF ty_row WITH UNIQUE KEY name
  WITH NON-UNIQUE SORTED KEY by_n COMPONENTS n
  WITH UNIQUE HASHED KEY by_x COMPONENTS x n.
DATA tables TYPE STANDARD TABLE OF strings_t.
TYPES strings_t TYPE STANDARD TABLE OF string WITH EMPTY KEY.
DATA header TYPE STANDARD TABLE OF ty_row WITH HEADER LINE.
`.replace("DATA tables TYPE STANDARD TABLE OF strings_t.\nTYPES strings_t TYPE STANDARD TABLE OF string WITH EMPTY KEY.",
    "TYPES strings_t TYPE STANDARD TABLE OF string WITH EMPTY KEY.\nDATA tables TYPE STANDARD TABLE OF strings_t."), {});
  const dir = path.join(tmp, "dump-tables");
  dump([input], dir);
  const types = readTable(dir, "types");
  const keys = readTable(dir, "keys");
  const secondary = readTable(dir, "secondary_keys");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  const describe = (name: string) => {
    const type = typeOf(name);
    if (type.kind !== "table") {
      return type.kind;
    }
    const row = types[Number(type.row) - 1];
    const key = (k: string) => keys.filter(r => r.table === type.id && r.key === k).map(r => r.component).join(" ");
    const more = secondary.filter(k => k.table === type.id)
      .map(k => `, ${k.name} ${k.access} ${k.unique === "X" ? "unique" : "non-unique"} [${key(k.name)}]`).join("");
    return `${type.access} ${type.unique === "X" ? "unique" : "non-unique"} [${key("")}] of ${row.kind}${more}`;
  };
  assert.equal(describe("standard"), "standard non-unique [] of structure");
  assert.equal(describe("strings"), "standard non-unique [] of string");
  assert.equal(describe("sorted"), "sorted unique [n name] of structure");
  assert.equal(describe("nonunique"), "sorted non-unique [n] of structure");
  assert.equal(typeOf("again").id, typeOf("sorted").id);
  // the standard key: the character-like and byte-like components at any depth
  assert.equal(describe("nokey"), "standard non-unique [name sub-a x] of structure");
  assert.equal(typeOf("default").id, typeOf("nokey").id);
  assert.equal(describe("sorteddefault"), "sorted non-unique [name sub-a x] of structure");
  assert.equal(describe("ints"), "standard non-unique [table_line] of i");
  assert.equal(describe("nested"), "standard non-unique [sub-a name] of structure");
  assert.equal(describe("line"), "sorted unique [table_line] of string");
  assert.equal(describe("hashed"), "hashed unique [name] of structure");
  assert.equal(describe("secondary"),
    "sorted unique [name] of structure, by_n sorted non-unique [n], by_x hashed unique [x n]");
  assert.equal(describe("tables"), "standard non-unique [] of table");
  assert.equal(describe("header"), "other");
  assert.ok(Number(typeOf("standard").row) < Number(typeOf("standard").id), "the row type comes first");
  assert.match(typeOf("sorted").text, /./);
});

// Types that differ only in their names (docs/dump_format.md, "types.tsv"): a row each, with the first of them in same.
test("the dump tells types of other names apart and names the first that is equal", () => {
  const { dir: input } = writePackage("prog", `REPORT zprobe.
TYPES BEGIN OF ty_a.
  TYPES n TYPE i.
TYPES END OF ty_a.
TYPES BEGIN OF ty_b.
  TYPES n TYPE i.
TYPES END OF ty_b.
TYPES BEGIN OF ty_c.
  TYPES m TYPE i.
TYPES END OF ty_c.
TYPES ty_ta TYPE STANDARD TABLE OF ty_a WITH EMPTY KEY.
TYPES ty_tb TYPE STANDARD TABLE OF ty_b WITH EMPTY KEY.
DATA a TYPE ty_a.
DATA again TYPE ty_a.
DATA b TYPE ty_b.
DATA c TYPE ty_c.
DATA ta TYPE ty_ta.
DATA tb TYPE ty_tb.
`, {});
  const dir = path.join(tmp, "dump-names");
  dump([input], dir);
  const types = readTable(dir, "types");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  assert.equal(typeOf("again").id, typeOf("a").id);
  assert.notEqual(typeOf("b").id, typeOf("a").id);
  assert.equal(typeOf("a").same, typeOf("a").id);
  assert.equal(typeOf("b").same, typeOf("a").id);
  assert.equal(typeOf("c").same, typeOf("c").id);
  assert.notEqual(typeOf("tb").id, typeOf("ta").id);
  assert.equal(typeOf("tb").same, typeOf("ta").same);
});

// Data references (docs/dump_format.md, "types.tsv") and groups (docs/dump_format.md, "components.tsv").
test("the dump writes data references with their type and groups with the components they span", () => {
  const { dir: input } = writePackage("prog", `REPORT zprobe.
TYPES BEGIN OF ty_inc.
  TYPES x TYPE i.
  TYPES y TYPE string.
TYPES END OF ty_inc.
TYPES BEGIN OF ty_s.
  TYPES k TYPE c LENGTH 3.
  INCLUDE TYPE ty_inc AS grp RENAMING WITH SUFFIX _g.
TYPES END OF ty_s.
DATA s TYPE ty_s.
DATA ri TYPE REF TO i.
DATA rs TYPE REF TO ty_s.
DATA rd TYPE REF TO data.
DATA(r2) = REF #( s ).
FIELD-SYMBOLS <fs> TYPE ty_s.
`, {});
  const dir = path.join(tmp, "dump-references");
  dump([input], dir);
  const types = readTable(dir, "types");
  const components = readTable(dir, "components");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  const target = (name: string) => types[Number(typeOf(name).row) - 1];
  assert.equal(typeOf("ri").kind, "dref");
  assert.equal(target("ri").kind, "i");
  assert.equal(target("rs").id, typeOf("s").id);
  assert.equal(typeOf("r2").id, typeOf("rs").id);
  assert.equal(typeOf("rd").kind, "other");
  assert.equal(typeOf("<fs>").id, typeOf("s").id);
  const rows = components.filter(c => c.structure === typeOf("s").id).map(c => `${c.name}${c.group ? `/${c.group}` : ""}`);
  assert.deepEqual(rows, ["k", "x_g", "y_g", "grp/2"]);
});

// Dictionary structures and table types (docs/dump_format.md, "types.tsv"): typed as abaplint reads their XML.
test("the dump writes dictionary structures and table types", () => {
  const field = (name: string, type: string, length: number) =>
    `<DD03P><FIELDNAME>${name}</FIELDNAME><ADMINFIELD>0</ADMINFIELD><DATATYPE>${type}</DATATYPE>` +
    `<LENG>${String(length).padStart(6, "0")}</LENG><MASK>  ${type}</MASK></DD03P>`;
  const tabl = abapgit("LCL_OBJECT_TABL", `   <DD02V><TABNAME>ZST</TABNAME><DDLANGUAGE>E</DDLANGUAGE><TABCLASS>INTTAB</TABCLASS>` +
    `<DDTEXT>t</DDTEXT><EXCLASS>1</EXCLASS></DD02V>
   <DD03P_TABLE>${field("K", "CHAR", 3)}${field("N", "INT4", 10)}</DD03P_TABLE>`);
  const ttyp = (name: string, access: string, keydef: string, keys: string[]) =>
    abapgit("LCL_OBJECT_TTYP", `   <DD40V><TYPENAME>${name}</TYPENAME><DDLANGUAGE>E</DDLANGUAGE><ROWTYPE>ZST</ROWTYPE>` +
      `<ROWKIND>S</ROWKIND><DATATYPE>STRU</DATATYPE><ACCESSMODE>${access}</ACCESSMODE><KEYDEF>${keydef}</KEYDEF>` +
      `<KEYKIND>${access === "H" ? "U" : "N"}</KEYKIND><DDTEXT>t</DDTEXT></DD40V>` +
      (keys.length === 0 ? "" : `
   <DD42V>${keys.map((k, i) => `<DD42V><TYPENAME>${name}</TYPENAME><SEQNF>${String(i + 1).padStart(4, "0")}</SEQNF>` +
        `<KEYFDPOS>${String(i + 1).padStart(4, "0")}</KEYFDPOS><KEYFIELD>${k}</KEYFIELD></DD42V>`).join("")}</DD42V>`));
  const { dir: input } = writePackage("prog", `REPORT zprobe.
DATA s TYPE zst.
DATA standard TYPE zt_std.
DATA hashed TYPE zt_hash.
DATA empty TYPE zt_empty.
`, {
    "zst.tabl.xml": tabl,
    "zt_std.ttyp.xml": ttyp("ZT_STD", "T", "D", []),
    "zt_hash.ttyp.xml": ttyp("ZT_HASH", "H", "K", ["N"]),
    "zt_empty.ttyp.xml": ttyp("ZT_EMPTY", "T", "E", []),
  });
  const dir = path.join(tmp, "dump-ddic");
  dump([input], dir);
  const types = readTable(dir, "types");
  const keys = readTable(dir, "keys");
  const components = readTable(dir, "components");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  assert.equal(typeOf("s").kind, "structure");
  assert.deepEqual(components.filter(c => c.structure === typeOf("s").id).map(c => c.name), ["k", "n"]);
  const key = (name: string) => keys.filter(k => k.table === typeOf(name).id).map(k => k.component).join(" ");
  assert.equal(`${typeOf("standard").access} [${key("standard")}]`, "standard [k]");
  assert.equal(`${typeOf("hashed").access} ${typeOf("hashed").unique} [${key("hashed")}]`, "hashed X [n]");
  assert.equal(`${typeOf("empty").access} [${key("empty")}]`, "standard []");
  assert.equal(typeOf("standard").row, typeOf("s").id);
});

// abaplint puts the group of a dictionary include in front of the components it spans; the dump has it after them, as
// for INCLUDE TYPE ... AS (docs/dump_format.md, "components.tsv"). Two includes of the same structure in a row span
// components of the same types on both sides of the second group: the side of the dictionary is taken first.
test("the dump writes the groups of dictionary includes after the components they span", () => {
  const field = (name: string, rest: string) => `<DD03P><FIELDNAME>${name}</FIELDNAME><ADMINFIELD>0</ADMINFIELD>${rest}</DD03P>`;
  const char = "<INTTYPE>C</INTTYPE><INTLEN>000004</INTLEN><DATATYPE>CHAR</DATATYPE><LENG>000002</LENG><MASK>  CHAR</MASK>";
  const include = (fieldname: string, group: string) =>
    field(fieldname, `<PRECFIELD>ZINC</PRECFIELD><GROUPNAME>${group}</GROUPNAME><MASK>      S</MASK><COMPTYPE>S</COMPTYPE>`);
  const tabl = (name: string, fields: string) => abapgit("LCL_OBJECT_TABL", `   <DD02V><TABNAME>${name}</TABNAME>` +
    `<DDLANGUAGE>E</DDLANGUAGE><TABCLASS>INTTAB</TABCLASS><DDTEXT>t</DDTEXT><EXCLASS>1</EXCLASS></DD02V>
   <DD03P_TABLE>${fields}</DD03P_TABLE>`);
  const { dir: input } = writePackage("prog", `REPORT zprobe.
DATA s TYPE zgroups.
`, {
    "zinc.tabl.xml": tabl("ZINC", field("X", char) + field("Y", char)),
    "zgroups.tabl.xml": tabl("ZGROUPS", field("K", char) + include(".INCLU-_A", "A") + include(".INCLU-_B", "B")),
  });
  const dir = path.join(tmp, "dump-ddic-groups");
  dump([input], dir);
  const types = readTable(dir, "types");
  const components = readTable(dir, "components");
  const definitions = readTable(dir, "definitions");
  const s = types[Number(definitions.find(d => d.name === "s")!.type) - 1];
  const rows = components.filter(c => c.structure === s.id).map(c => `${c.name}${c.group ? `/${c.group}` : ""}`);
  assert.deepEqual(rows, ["k", "x_a", "y_a", "a/2", "x_b", "y_b", "b/2"]);
});

// A plain include (docs/dump_format.md, "components.tsv") is a row without a name after the components it spans, read
// from the declaration: abaplint's type of the structure has the components in place and no trace of it. It tells the
// type from one of the same components without it, which is laid out otherwise.
test("the dump writes plain includes after the components they span", () => {
  const { dir: input } = writePackage("prog", `REPORT zprobe.
TYPES: BEGIN OF ty_inc, p TYPE c LENGTH 1, q TYPE i, END OF ty_inc.
TYPES BEGIN OF ty_s.
  TYPES a TYPE x LENGTH 1.
  INCLUDE TYPE ty_inc.
  INCLUDE TYPE ty_inc AS g RENAMING WITH SUFFIX _g.
  INCLUDE TYPE ty_inc RENAMING WITH SUFFIX _s.
  TYPES z TYPE x LENGTH 1.
TYPES END OF ty_s.
TYPES ty_copy TYPE ty_s.
TYPES: BEGIN OF ty_flat, a TYPE x LENGTH 1, p TYPE c LENGTH 1, q TYPE i, p_g TYPE c LENGTH 1, q_g TYPE i,
  p_s TYPE c LENGTH 1, q_s TYPE i, z TYPE x LENGTH 1, END OF ty_flat.
DATA w TYPE ty_inc.
DATA: BEGIN OF d, k TYPE c LENGTH 1.
  INCLUDE STRUCTURE w.
  DATA: BEGIN OF nested, m TYPE i.
    INCLUDE TYPE ty_inc.
  DATA: END OF nested.
DATA: END OF d.
DATA s TYPE ty_s.
DATA c TYPE ty_copy.
DATA f TYPE ty_flat.
`, {});
  const dir = path.join(tmp, "dump-includes");
  dump([input], dir);
  const types = readTable(dir, "types");
  const components = readTable(dir, "components");
  const definitions = readTable(dir, "definitions");
  const typeOf = (name: string) => types[Number(definitions.find(d => d.name === name)!.type) - 1];
  const rows = (type: string) => components.filter(c => c.structure === type)
    .map(c => `${c.name === "" ? "*" : c.name}${c.group ? `/${c.group}` : ""}`);
  assert.deepEqual(rows(typeOf("s").id), ["a", "p", "q", "*/2", "p_g", "q_g", "g/2", "p_s", "q_s", "*/2", "z"]);
  assert.deepEqual(rows(typeOf("c").id), rows(typeOf("s").id));
  assert.equal(typeOf("c").same, typeOf("s").same);
  assert.notEqual(typeOf("f").same, typeOf("s").same);
  assert.deepEqual(rows(typeOf("d").id), ["k", "p", "q", "*/2", "nested"]);
  const nested = components.find(c => c.structure === typeOf("d").id && c.name === "nested")!;
  assert.deepEqual(rows(nested.type), ["m", "p", "q", "*/2"]);
});
