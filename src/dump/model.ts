import { IRType } from "../ir";
import { readTable, Row } from "./tsv";

/** The compiler's view of a world, read from a dump (docs/dump_format.md). */

export type Level = "structure" | "statement" | "expression" | "token";

export class Token {
  constructor(readonly id: number, readonly file: SourceFile, readonly row: number, readonly col: number, readonly text: string) {}

  /** The column after the token, on its row. */
  get end(): number {
    return this.col + this.text.length;
  }

  /** The other token starts where this one ends. */
  touches(next: Token): boolean {
    return this.row === next.row && this.end === next.col;
  }
}

export class Node {
  readonly children: Node[] = [];

  constructor(readonly id: number, readonly parent: Node | undefined, readonly level: Level, readonly kind: string,
      readonly first: Token, readonly last: Token) {}

  get file(): SourceFile {
    return this.first.file;
  }

  is(level: Level, kind?: string): boolean {
    return this.level === level && (kind === undefined || this.kind === kind);
  }

  isStructure(kind?: string): boolean {
    return this.is("structure", kind);
  }

  isStatement(kind?: string): boolean {
    return this.is("statement", kind);
  }

  isExpression(kind?: string): boolean {
    return this.is("expression", kind);
  }

  isToken(): boolean {
    return this.level === "token";
  }

  /** The tokens of the node joined as abaplint's concatTokens does (docs/dump_format.md, "tokens.tsv"). */
  concatTokens(): string {
    let text = "";
    let prev: Token | undefined;
    for (const token of this.tokens()) {
      text += prev === undefined ? token.text : prev.touches(token) ? token.text : ` ${token.text}`;
      prev = token;
    }
    return text;
  }

  /** The tokens of the node, in order. */
  tokens(): Token[] {
    return this.first.file.tokens.slice(this.first.id - this.first.file.tokens[0].id, this.last.id - this.first.file.tokens[0].id + 1);
  }

  findDirect(level: Level, kind: string): Node | undefined {
    return this.children.find(c => c.is(level, kind));
  }

  findDirectAll(level: Level, kind: string): Node[] {
    return this.children.filter(c => c.is(level, kind));
  }

  findDirectExpression(kind: string): Node | undefined {
    return this.findDirect("expression", kind);
  }

  findDirectExpressions(kind: string): Node[] {
    return this.findDirectAll("expression", kind);
  }

  findDirectStatement(kind: string): Node | undefined {
    return this.findDirect("statement", kind);
  }

  findDirectStructure(kind: string): Node | undefined {
    return this.findDirect("structure", kind);
  }

  findDirectStructures(kind: string): Node[] {
    return this.findDirectAll("structure", kind);
  }

  /** A token directly below the node, compared without regard to case. */
  findDirectTokenByText(text: string): Node | undefined {
    return this.children.find(c => c.isToken() && c.first.text.toUpperCase() === text.toUpperCase());
  }

  /** The first expression of kind, depth first, the node itself included. */
  findFirstExpression(kind: string): Node | undefined {
    if (this.isExpression(kind)) {
      return this;
    }
    for (const child of this.children) {
      const found = child.findFirstExpression(kind);
      if (found !== undefined) {
        return found;
      }
    }
    return undefined;
  }

  /** Every structure of kind below the node, however deep, depth first. */
  findAllStructures(kind: string): Node[] {
    return this.children.flatMap(c => [...c.isStructure(kind) ? [c] : [], ...c.findAllStructures(kind)]);
  }

  /** The first statement in the node, the node itself included. */
  firstStatement(): Node | undefined {
    if (this.isStatement()) {
      return this;
    }
    for (const child of this.children) {
      const found = child.firstStatement();
      if (found !== undefined) {
        return found;
      }
    }
    return undefined;
  }
}

export class SourceFile {
  readonly tokens: Token[] = [];
  root: Node | undefined;

  constructor(readonly id: number, readonly object: DumpObject, readonly name: string, readonly main: boolean) {}
}

export class DumpObject {
  readonly files: SourceFile[] = [];
  private readonly attributes = new Map<string, string[]>();

  constructor(readonly id: number, readonly type: string, readonly name: string) {}

  /** The value of an attribute, "" if it has none. */
  attribute(key: string): string {
    return this.attributes.get(key)?.[0] ?? "";
  }

  /** Every value of an attribute that can occur more than once. */
  attributeValues(key: string): readonly string[] {
    return this.attributes.get(key) ?? [];
  }

  addAttribute(key: string, value: string): void {
    this.attributes.set(key, [...this.attributeValues(key), value]);
  }

  /** The main source of the object. */
  mainFile(): SourceFile | undefined {
    return this.files.find(f => f.main);
  }
}

/** A type of types.tsv: an elementary type, or one the compiler does not know, with abaplint's description. */
export type DumpType = IRType | { kind: "other"; text: string };

export interface Definition {
  readonly name: string;
  /** The token that declares it; undefined for a built-in data object. */
  readonly token: Token | undefined;
  readonly meta: readonly string[];
  readonly type: DumpType;
}

export class Dump {
  readonly objects: DumpObject[] = [];
  private readonly byKey = new Map<string, DumpObject>();
  private readonly referenceOf = new Map<Token, Definition>();

  /** The object of a type and name, undefined if the world has none. */
  object(type: string, name: string): DumpObject | undefined {
    return this.byKey.get(`${type}|${name.toUpperCase()}`);
  }

  /** The data object a token names, undefined if it names none. */
  definitionAt(token: Token): Definition | undefined {
    return this.referenceOf.get(token);
  }

  /** Reads a dump folder. */
  static read(dir: string): Dump {
    const dump = new Dump();
    const ids = <T>(rows: Row[], make: (row: Row) => T): Map<string, T> => new Map(rows.map(r => [r.id, make(r)]));

    const objects = ids(readTable(dir, "objects"), r => new DumpObject(Number(r.id), r.type, r.name));
    for (const obj of objects.values()) {
      dump.objects.push(obj);
      dump.byKey.set(`${obj.type}|${obj.name}`, obj);
    }
    for (const r of readTable(dir, "attributes")) {
      objects.get(r.object)!.addAttribute(r.key, r.value);
    }
    const files = ids(readTable(dir, "files"), r => {
      const file = new SourceFile(Number(r.id), objects.get(r.object)!, r.name, r.main === "X");
      file.object.files.push(file);
      return file;
    });
    const tokens = ids(readTable(dir, "tokens"), r => {
      const file = files.get(r.file)!;
      const token = new Token(Number(r.id), file, Number(r.row), Number(r.col), r.text);
      file.tokens.push(token);
      return token;
    });
    const nodes = new Map<string, Node>();
    for (const r of readTable(dir, "nodes")) {
      const parent = r.parent === "" ? undefined : nodes.get(r.parent)!;
      const node = new Node(Number(r.id), parent, r.level as Level, r.kind, tokens.get(r.first)!, tokens.get(r.last)!);
      nodes.set(r.id, node);
      if (parent === undefined) {
        node.file.root = node;
      } else {
        parent.children.push(node);
      }
    }
    const types = ids(readTable(dir, "types"), typeOf);
    const definitions = ids(readTable(dir, "definitions"), (r): Definition => ({
      name: r.name, token: r.token === "" ? undefined : tokens.get(r.token)!,
      meta: r.meta === "" ? [] : r.meta.split(","), type: types.get(r.type)!,
    }));
    for (const r of readTable(dir, "references")) {
      dump.referenceOf.set(tokens.get(r.token)!, definitions.get(r.definition)!);
    }
    return dump;
  }
}

function typeOf(r: Row): DumpType {
  const length = Number(r.length);
  switch (r.kind) {
    case "c": case "n": case "x": return { kind: r.kind, length };
    case "p": return { kind: "p", length, decimals: Number(r.decimals) };
    case "d": case "t": case "i": case "int8": case "b": case "s": case "f": case "decfloat16": case "decfloat34":
    case "string": case "xstring": case "utclong":
      return { kind: r.kind };
    default:
      return { kind: "other", text: r.text };
  }
}
