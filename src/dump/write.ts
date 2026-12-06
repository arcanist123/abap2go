import * as fs from "node:fs";
import * as abaplint from "@abaplint/core";
import { Row, writeTable } from "./tsv";

const { BasicTypes } = abaplint;

/**
 * Writes the dump of a world that passed the frontend (docs/dump_format.md). This and the frontend before it are the
 * only parts of abap2go that read abaplint's objects; the compiler reads the files.
 */
export function writeDump(registry: abaplint.IRegistry, dir: string): void {
  fs.mkdirSync(dir, { recursive: true });
  const w = new Writer();
  for (const obj of registry.getObjects()) {
    w.object(registry, obj);
  }
  for (const obj of registry.getObjects()) {
    if (obj instanceof abaplint.ABAPObject) {
      w.names(registry, obj);
    }
  }
  writeTable(dir, "objects", ["id", "type", "name"], w.objects);
  writeTable(dir, "attributes", ["object", "key", "value"], w.attributes);
  writeTable(dir, "files", ["id", "object", "name", "main"], w.files);
  writeTable(dir, "tokens", ["id", "file", "row", "col", "text"], w.tokens);
  writeTable(dir, "nodes", ["id", "parent", "level", "kind", "first", "last"], w.nodes);
  writeTable(dir, "definitions", ["id", "name", "token", "meta", "type"], w.definitions);
  writeTable(dir, "references", ["token", "definition"], w.references);
  writeTable(dir, "types", ["id", "kind", "length", "decimals", "text", "row", "access", "unique"], w.types);
  writeTable(dir, "components", ["structure", "name", "type"], w.components);
  writeTable(dir, "keys", ["table", "component"], w.keys);
}

class Writer {
  readonly objects: Row[] = [];
  readonly attributes: Row[] = [];
  readonly files: Row[] = [];
  readonly tokens: Row[] = [];
  readonly nodes: Row[] = [];
  readonly definitions: Row[] = [];
  readonly references: Row[] = [];
  readonly types: Row[] = [];
  readonly components: Row[] = [];
  readonly keys: Row[] = [];
  /** Token ids by file name, row and column. */
  private readonly tokenAt = new Map<string, string>();
  private readonly definitionIds = new Map<string, string>();
  private readonly referenced = new Set<string>();
  private readonly typeIds = new Map<string, string>();

  object(registry: abaplint.IRegistry, obj: abaplint.IObject): void {
    const id = String(this.objects.length + 1);
    this.objects.push({ id, type: obj.getType(), name: obj.getName().toUpperCase() });
    const attribute = (key: string, value: string | undefined) => {
      if (value !== undefined && value !== "") {
        this.attributes.push({ object: id, key, value });
      }
    };
    const xml = obj.getXML() ?? "";
    switch (obj.getType()) {
      case "PROG":
        attribute("SUBC", xmlField(xml, "SUBC"));
        break;
      case "CLAS": {
        const definition = (obj as abaplint.Objects.Class).getClassDefinition();
        attribute("SUPER", definition?.superClassName?.toUpperCase());
        attribute("ABSTRACT", definition?.isAbstract ? "X" : undefined);
        definition?.interfaces.forEach(i => attribute("INTERFACE", i.name.toUpperCase()));
        definition?.methods.forEach(m => attribute("METHOD", m.name.toUpperCase()));
        break;
      }
      case "DTEL":
        ["DOMNAME", "OUTPUTLEN", "CONVEXIT"].forEach(f => attribute(f, xmlField(xml, f)));
        break;
      case "DOMA":
        ["OUTPUTLEN", "CONVEXIT"].forEach(f => attribute(f, xmlField(xml, f)));
        break;
    }
    if (obj instanceof abaplint.ABAPObject) {
      const main = obj.getMainABAPFile();
      for (const file of obj.getABAPFiles()) {
        const fileId = String(this.files.length + 1);
        this.files.push({ id: fileId, object: id, name: file.getFilename(), main: file === main ? "X" : "" });
        const root = file.getStructure();
        if (root !== undefined) {
          this.node(root, "", fileId, file.getFilename());
        }
      }
    }
  }

  /** The node and its children, depth first; the tokens get their ids in that order, which is that of the source. */
  private node(node: abaplint.INode, parent: string, fileId: string, filename: string): void {
    const id = String(this.nodes.length + 1);
    const row: Row = { id, parent, level: level(node), kind: "", first: "", last: "" };
    this.nodes.push(row);
    if (node instanceof abaplint.Nodes.TokenNode) {
      const token = node.getFirstToken();
      const tokenId = String(this.tokens.length + 1);
      this.tokens.push({ id: tokenId, file: fileId, row: String(token.getRow()), col: String(token.getCol()), text: token.getStr() });
      this.tokenAt.set(`${filename}|${token.getRow()}|${token.getCol()}`, tokenId);
      row.kind = token.constructor.name;
      row.first = row.last = tokenId;
      return;
    }
    row.kind = (node.get() as object).constructor.name;
    const before = this.tokens.length;
    for (const child of node.getChildren()) {
      this.node(child, id, fileId, filename);
    }
    row.first = String(before + 1);
    row.last = String(this.tokens.length);
    if (this.tokens.length === before) {
      throw new Error(`dump: ${filename}: a ${row.level} ${row.kind} without tokens`);
    }
  }

  /** The definitions and references of the data objects that the syntax check of obj resolves. */
  names(registry: abaplint.IRegistry, obj: abaplint.ABAPObject): void {
    const spaghetti = new abaplint.SyntaxLogic(registry, obj).run().spaghetti;
    const walk = (scope: abaplint.ISpaghettiScopeNode) => {
      const data = scope.getData();
      for (const variable of Object.values(data.vars)) {
        const definition = this.definition(variable);
        const token = this.tokenAt.get(key(variable));
        if (token !== undefined) {
          this.reference(token, definition);
        }
      }
      for (const ref of data.references) {
        if ((ref.referenceType === abaplint.ReferenceType.DataReadReference
            || ref.referenceType === abaplint.ReferenceType.DataWriteReference)
            && ref.resolved instanceof abaplint.TypedIdentifier) {
          const token = this.tokenAt.get(key(ref.position));
          if (token !== undefined) {
            this.reference(token, this.definition(ref.resolved));
          }
        } else if (ref.referenceType === abaplint.ReferenceType.InferredType
            && ref.resolved instanceof abaplint.TypedIdentifier) {
          // the type of a constructor expression, CONV or EXACT, at the token of its type: # or the type's name
          const token = this.tokenAt.get(key(ref.position));
          if (token !== undefined) {
            this.reference(token, this.definition(ref.resolved, "type"));
          }
        }
      }
      scope.getChildren().forEach(walk);
    };
    walk(spaghetti.getTop());
  }

  private reference(token: string, definition: string): void {
    if (!this.referenced.has(token)) {
      this.referenced.add(token);
      this.references.push({ token, definition });
    }
  }

  private definition(variable: abaplint.TypedIdentifier, meta?: string): string {
    // the name and the type too: abaplint declares the built-in data objects at one position, me and super again for
    // each class, with the class's type
    const type = this.type(variable.getType());
    const k = `${key(variable)}|${variable.getName().toLowerCase()}|${type}|${meta ?? ""}`;
    let id = this.definitionIds.get(k);
    if (id === undefined) {
      id = String(this.definitions.length + 1);
      this.definitionIds.set(k, id);
      this.definitions.push({
        id, name: variable.getName().toLowerCase(), token: this.tokenAt.get(key(variable)) ?? "",
        meta: meta ?? variable.getMeta().join(","), type,
      });
    }
    return id;
  }

  private type(type: abaplint.AbstractType): string {
    if (type instanceof BasicTypes.StructureType) {
      return this.structure(type);
    }
    if (type instanceof BasicTypes.TableType) {
      const table = this.table(type);
      if (table !== undefined) {
        return table;
      }
    }
    return this.typeId(typeRow(type), []);
  }

  /**
   * A table type of the kinds the dump has (docs/dump_format.md, "types.tsv"): its row type first, then its row and
   * the rows of its key. undefined for any other table type, which is written as other.
   */
  private table(type: abaplint.BasicTypes.TableType): string | undefined {
    const options = type.getOptions();
    const primary = options.primaryKey;
    if (options.withHeader || (options.secondary ?? []).length > 0 || primary === undefined) {
      return undefined;
    }
    let access: string;
    if (type.getAccessType() === BasicTypes.TableAccessType.standard
        && options.keyType === BasicTypes.TableKeyType.empty) {
      access = "standard";
    } else if (type.getAccessType() === BasicTypes.TableAccessType.sorted
        && options.keyType === BasicTypes.TableKeyType.user && primary.keyFields.length > 0
        && !primary.keyFields.some(f => f.toUpperCase() === "TABLE_LINE")) {
      access = "sorted";
    } else {
      // with abaplint, a table without a key addition has the key type USER and no key fields: the default key
      return undefined;
    }
    const keys = access === "sorted" ? primary.keyFields.map(f => f.toLowerCase()) : [];
    const unique = access === "sorted" && primary.isUnique ? "X" : "";
    const row = this.type(type.getRowType());
    return this.typeId({ kind: "table", length: "", decimals: "", text: type.toText(0), row, access, unique }, keys,
      id => keys.forEach(component => this.keys.push({ table: id, component })));
  }

  /** A structured type: the types of its components first, then its row and the rows of its components. */
  private structure(type: abaplint.BasicTypes.StructureType): string {
    const components = type.getComponents().map(c => ({ name: c.name.toLowerCase(), type: this.type(c.type) }));
    const key = components.map(c => `${c.name} ${c.type}`);
    return this.typeId({ kind: "structure", length: "", decimals: "", text: "" }, key,
      id => components.forEach(c => this.components.push({ structure: id, ...c })));
  }

  /**
   * The id of a type: a new row for a type not written yet, then its children (the rows of its components or its
   * key), otherwise the row of the equal type.
   */
  private typeId(row: Row, key: string[], children: (id: string) => void = () => {}): string {
    const k = [row.kind, row.length, row.decimals, row.text, row.row ?? "", row.access ?? "", row.unique ?? "", ...key]
      .join("|");
    let id = this.typeIds.get(k);
    if (id === undefined) {
      id = String(this.types.length + 1);
      this.typeIds.set(k, id);
      this.types.push({ id, ...row });
      children(id);
    }
    return id;
  }
}

function key(id: abaplint.Identifier): string {
  return `${id.getFilename()}|${id.getStart().getRow()}|${id.getStart().getCol()}`;
}

function level(node: abaplint.INode): string {
  if (node instanceof abaplint.Nodes.StructureNode) {
    return "structure";
  } else if (node instanceof abaplint.Nodes.StatementNode) {
    return "statement";
  } else if (node instanceof abaplint.Nodes.ExpressionNode) {
    return "expression";
  }
  return "token";
}

/** The value of an element of abapGit XML, "" if it is missing. */
function xmlField(xml: string, field: string): string {
  return new RegExp(`<${field}>([^<]*)</${field}>`).exec(xml)?.[1].trim() ?? "";
}

/** A type as a row of types.tsv, without its id. */
function typeRow(type: abaplint.AbstractType): Row {
  const row = (kind: string, length = "", decimals = ""): Row => ({ kind, length, decimals, text: "" });
  if (type instanceof BasicTypes.CharacterType) {
    return row("c", String(type.getLength()));
  } else if (type instanceof BasicTypes.NumericType) {
    return row("n", String(type.getLength()));
  } else if (type instanceof BasicTypes.HexType) {
    return row("x", String(type.getLength()));
  } else if (type instanceof BasicTypes.PackedType) {
    return row("p", String(type.getLength()), String(type.getDecimals()));
  } else if (type instanceof BasicTypes.DateType) {
    return row("d");
  } else if (type instanceof BasicTypes.TimeType) {
    return row("t");
  } else if (type instanceof BasicTypes.StringType) {
    return row("string");
  } else if (type instanceof BasicTypes.XStringType) {
    return row("xstring");
  } else if (type instanceof BasicTypes.IntegerType) {
    // the size tells DDIC INT1 (b) and INT2 (s) from i
    switch (type.getBytes()) {
      case 1: return row("b");
      case 2: return row("s");
      default: return row("i");
    }
  } else if (type instanceof BasicTypes.Integer8Type) {
    return row("int8");
  } else if (type instanceof BasicTypes.FloatType) {
    return row("f");
  } else if (type instanceof BasicTypes.DecFloat16Type) {
    return row("decfloat16");
  } else if (type instanceof BasicTypes.DecFloat34Type) {
    return row("decfloat34");
  } else if (type instanceof BasicTypes.UTCLongType) {
    return row("utclong");
  } else if (type instanceof BasicTypes.ObjectReferenceType) {
    return { kind: "ref", length: "", decimals: "", text: type.getIdentifierName().toUpperCase() };
  }
  return { kind: "other", length: "", decimals: "", text: type.toText(0) };
}
