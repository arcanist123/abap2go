import * as fs from "node:fs";
import * as abaplint from "@abaplint/core";
import { Row, writeTable } from "./tsv";

const { BasicTypes } = abaplint;

/** Whether a structure of the code is a declaration in which INCLUDE is possible: TYPES, DATA, CLASS-DATA or STATICS BEGIN OF. */
function isDeclaration(kind: unknown): boolean {
  const { Structures } = abaplint;
  return kind instanceof Structures.Types || kind instanceof Structures.Data
    || kind instanceof Structures.ClassData || kind instanceof Structures.Statics;
}

/**
 * The type of the data object behind INCLUDE STRUCTURE: a name, class=>attr or a field symbol, then any number of -comp,
 * ->attr and ->*. at gives the type of what the name at a node refers to. Undefined where a part of it is not found.
 */
function chainType(parts: readonly abaplint.INode[], at: (node: abaplint.INode) => abaplint.AbstractType | undefined): abaplint.AbstractType | undefined {
  const { Expressions } = abaplint;
  let type: abaplint.AbstractType | undefined;
  for (const part of parts) {
    const kind = part.get();
    if (kind instanceof Expressions.SourceField || kind instanceof Expressions.SourceFieldSymbol) {
      type = at(part);
    } else if (kind instanceof Expressions.Dereference) {
      type = type instanceof BasicTypes.DataReference ? type.getType() : undefined;
    } else if (kind instanceof Expressions.ComponentName) {
      type = type instanceof BasicTypes.StructureType ? type.getComponentByName(part.getFirstToken().getStr()) : undefined;
    } else if (kind instanceof Expressions.AttributeName) {
      // dref->comp is a component of the structure behind the reference
      const row = type instanceof BasicTypes.DataReference ? type.getType() : undefined;
      type = row instanceof BasicTypes.StructureType ? row.getComponentByName(part.getFirstToken().getStr()) : at(part);
    }
  }
  return type;
}

/**
 * Writes the dump of a world that passed the frontend (docs/dump_format.md). This and the frontend before it are the
 * only parts of abap2go that read abaplint's objects; the compiler reads the files.
 */
export function writeDump(registry: abaplint.IRegistry, dir: string): void {
  fs.mkdirSync(dir, { recursive: true });
  const w = new Writer(registry);
  for (const obj of registry.getObjects()) {
    w.object(registry, obj);
  }
  // the includes of every structured type before any type is written
  for (const obj of registry.getObjects()) {
    w.includes(obj);
  }
  for (const obj of registry.getObjects()) {
    if (obj instanceof abaplint.ABAPObject) {
      w.names(obj);
    }
  }
  writeTable(dir, "objects", ["id", "type", "name"], w.objects);
  writeTable(dir, "attributes", ["object", "key", "value"], w.attributes);
  writeTable(dir, "files", ["id", "object", "name", "main"], w.files);
  writeTable(dir, "tokens", ["id", "file", "row", "col", "text"], w.tokens);
  writeTable(dir, "nodes", ["id", "parent", "level", "kind", "first", "last"], w.nodes);
  writeTable(dir, "definitions", ["id", "name", "token", "meta", "type"], w.definitions);
  writeTable(dir, "references", ["token", "definition"], w.references);
  writeTable(dir, "types", ["id", "kind", "length", "decimals", "text", "row", "access", "unique", "same"], w.types);
  writeTable(dir, "components", ["structure", "name", "type", "group"], w.components);
  writeTable(dir, "keys", ["table", "key", "component"], w.keys);
  writeTable(dir, "secondary_keys", ["table", "name", "access", "unique"], w.secondaryKeys);
  writeTable(dir, "enum_constants", ["enum", "name", "token"], w.enumConstants);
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
  readonly secondaryKeys: Row[] = [];
  readonly enumConstants: Row[] = [];
  /** Token ids by file name, row and column. */
  private readonly tokenAt = new Map<string, string>();
  /**
   * The earlier tokens written for the same word of the source, by the token id tokenAt gives: the words in front of
   * the colon of a chain (APPEND w TO: t, u.) belong to each of its statements, and so does what they refer to.
   */
  private readonly repeated = new Map<string, string[]>();
  private readonly definitionIds = new Map<string, string>();
  private readonly referenced = new Set<string>();
  private readonly typeIds = new Map<string, string>();
  /** The first type of each set of types that differ only in their names. */
  private readonly sameIds = new Map<string, string>();
  /** The plain includes of each structured type declared in the world, by the type (see includes). */
  private readonly declaredIncludes = new Map<abaplint.BasicTypes.StructureType, Include[]>();
  /** The syntax result of each ABAP object, computed once. */
  private readonly spaghettis = new Map<abaplint.IObject, abaplint.ISpaghettiScope>();

  constructor(private readonly registry: abaplint.IRegistry) {}

  private spaghetti(obj: abaplint.ABAPObject): abaplint.ISpaghettiScope {
    let spaghetti = this.spaghettis.get(obj);
    if (spaghetti === undefined) {
      spaghetti = new abaplint.SyntaxLogic(this.registry, obj).run().spaghetti;
      this.spaghettis.set(obj, spaghetti);
    }
    return spaghetti;
  }

  /**
   * The plain includes (INCLUDE TYPE | STRUCTURE without AS name, a dictionary .INCLUDE without a group name) of the
   * structured types the object declares, which abaplint's type of a structure keeps no trace of: its components are
   * those of the include in place. They are read from the declaration, TYPES, DATA, CLASS-DATA or STATICS BEGIN OF and
   * its nested structures, or a dictionary structure's fields.
   */
  includes(obj: abaplint.IObject): void {
    if (obj instanceof abaplint.Objects.Table) {
      const type = obj.parseType(this.registry);
      if (type instanceof BasicTypes.StructureType) {
        this.declaredIncludes.set(type, this.dictionaryIncludes(obj, type));
      }
      return;
    }
    if (!(obj instanceof abaplint.ABAPObject)) {
      return;
    }
    // the identifiers of the object by the position of their names, and what the name of a type or a data object
    // at a token refers to
    const declared = new Map<string, abaplint.TypedIdentifier>();
    const referred = new Map<string, abaplint.TypedIdentifier>();
    const walk = (scope: abaplint.ISpaghettiScopeNode) => {
      const data = scope.getData();
      for (const id of [...Object.values(data.types), ...Object.values(data.vars)]) {
        declared.set(key(id), id);
      }
      for (const ref of data.references) {
        if (ref.resolved instanceof abaplint.TypedIdentifier) {
          declared.set(key(ref.resolved), ref.resolved);
          if (ref.referenceType === abaplint.ReferenceType.TypeReference
              || ref.referenceType === abaplint.ReferenceType.DataReadReference) {
            referred.set(key(ref.position), ref.resolved);
          }
        }
      }
      scope.getChildren().forEach(walk);
    };
    const spaghetti = this.spaghetti(obj);
    walk(spaghetti.getTop());
    for (const file of obj.getABAPFiles()) {
      const filename = file.getFilename();
      const included = (statement: abaplint.Nodes.StatementNode): abaplint.BasicTypes.StructureType => {
        // TYPE names a type, STRUCTURE a data object
        const name = statement.findDirectExpression(abaplint.Expressions.TypeName)
          ?? statement.findDirectExpression(abaplint.Expressions.IncludeStructureName);
        const at = (node: abaplint.INode) => {
          const token = node.getFirstToken();
          return referred.get(`${filename}|${token.getRow()}|${token.getCol()}`)?.getType();
        };
        let type: abaplint.AbstractType | undefined;
        if (name?.get() instanceof abaplint.Expressions.IncludeStructureName) {
          type = chainType(name.getChildren(), at);
        } else if (name !== undefined) {
          type = at(name);
        }
        if (type === undefined && name !== undefined) {
          const text = name.concatTokens();
          const scope = spaghetti.lookupPosition(statement.getStart(), filename);
          const tabl = this.registry.getObject("TABL", text.toUpperCase());
          type = scope?.findType(text)?.getType()
            ?? (tabl instanceof abaplint.Objects.Table ? tabl.parseType(this.registry) : undefined);
        }
        if (type instanceof BasicTypes.TableType) {
          type = type.getRowType();
        }
        if (!(type instanceof BasicTypes.StructureType)) {
          throw new Error(`dump: ${filename}: the type of ${statement.concatTokens()} is not found`);
        }
        return type;
      };
      const visit = (node: abaplint.INode) => {
        if (node instanceof abaplint.Nodes.StructureNode && isDeclaration(node.get())) {
          const begin = node.getFirstStatement();
          const name = (begin?.findFirstExpression(abaplint.Expressions.DefinitionName)
            ?? begin?.findFirstExpression(abaplint.Expressions.NamespaceSimpleName))?.getFirstToken();
          const type = name === undefined ? undefined
            : declared.get(`${filename}|${name.getRow()}|${name.getCol()}`)?.getType();
          if (type instanceof BasicTypes.StructureType) {
            this.declaration(node, type, included, filename);
          }
          return;
        }
        node.getChildren().forEach(visit);
      };
      const root = file.getStructure();
      if (root !== undefined) {
        visit(root);
      }
    }
  }

  /**
   * The plain includes of the structured type a declaration (isDeclaration) declares, and of its nested structures: the
   * statements of the declaration in order, each component one, each include as many as its type has.
   */
  private declaration(node: abaplint.Nodes.StructureNode, type: abaplint.BasicTypes.StructureType,
      included: (statement: abaplint.Nodes.StatementNode) => abaplint.BasicTypes.StructureType, filename: string): void {
    const storage = type.getComponents().filter(c => c.asInclude !== true);
    const includes: Include[] = [];
    let at = 0;
    for (const child of node.getChildren()) {
      const kind = child.get();
      if (child instanceof abaplint.Nodes.StructureNode && isDeclaration(kind)) {
        const nested = storage[at]?.type;
        if (nested instanceof BasicTypes.StructureType) {
          this.declaration(child, nested, included, filename);
        }
        at++;
      } else if (child instanceof abaplint.Nodes.StatementNode
          && (kind instanceof abaplint.Statements.Type || kind instanceof abaplint.Statements.Data
            || kind instanceof abaplint.Statements.ClassData || kind instanceof abaplint.Statements.Static)) {
        at++;
      } else if (child instanceof abaplint.Nodes.StatementNode && kind instanceof abaplint.Statements.IncludeType) {
        const inner = included(child);
        const count = storageCount(inner);
        if (child.findExpressionAfterToken("AS") === undefined) {
          includes.push({ first: at, count, type: inner });
        }
        at += count;
      }
    }
    if (at !== storage.length) {
      throw new Error(`dump: ${filename}: the declaration of ${node.concatTokens().slice(0, 60)} has ${at} components, `
        + `its type ${storage.length}`);
    }
    this.declaredIncludes.set(type, includes);
  }

  /** The plain includes of a dictionary structure: its fields in order, each .INCLUDE as many as its structure has. */
  private dictionaryIncludes(tabl: abaplint.Objects.Table, type: abaplint.BasicTypes.StructureType): Include[] {
    const includes: Include[] = [];
    let at = 0;
    for (const [, field] of (tabl.getXML() ?? "").matchAll(/<DD03P>([\s\S]*?)<\/DD03P>/g)) {
      const name = xmlField(field, "FIELDNAME");
      if (name !== ".INCLUDE" && !name.startsWith(".INCLU-")) {
        at++;
        continue;
      }
      const inner = this.registry.getObject("TABL", xmlField(field, "PRECFIELD"));
      const innerType = inner instanceof abaplint.Objects.Table ? inner.parseType(this.registry) : undefined;
      if (!(innerType instanceof BasicTypes.StructureType)) {
        continue;
      }
      const count = storageCount(innerType);
      if (xmlField(field, "GROUPNAME") === "") {
        includes.push({ first: at, count, type: innerType });
      }
      at += count;
    }
    if (at !== storageCount(type)) {
      throw new Error(`dump: the dictionary structure ${tabl.getName()} has ${at} components, its type ${storageCount(type)}`);
    }
    return includes;
  }

  /**
   * The plain includes of a structured type: those of its declaration, or of a type with the same components, as TYPES
   * t TYPE s copies the type s; none for a type that is not declared, such as one built from a group.
   */
  private includesOf(type: abaplint.BasicTypes.StructureType): Include[] {
    const own = this.declaredIncludes.get(type);
    if (own !== undefined) {
      return own;
    }
    const components = type.getComponents();
    for (const [declared, includes] of this.declaredIncludes) {
      const other = declared.getComponents();
      if (other.length === components.length && other.every((c, i) => c === components[i])) {
        return includes;
      }
    }
    return [];
  }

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
      // the escape character of !name is not part of the name: the token starts behind it
      const escaped = token instanceof abaplint.Tokens.Identifier && /^!./.test(token.getStr());
      const text = escaped ? token.getStr().slice(1) : token.getStr();
      this.tokens.push({ id: tokenId, file: fileId, row: String(token.getRow()), col: String(token.getCol() + (escaped ? 1 : 0)), text });
      const position = `${filename}|${token.getRow()}|${token.getCol()}`;
      const earlier = this.tokenAt.get(position);
      if (earlier !== undefined && this.tokens[Number(earlier) - 1].text === text) {
        this.repeated.set(tokenId, [...this.repeated.get(earlier) ?? [], earlier]);
      }
      this.tokenAt.set(position, tokenId);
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
  names(obj: abaplint.ABAPObject): void {
    const spaghetti = this.spaghetti(obj);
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
          // RETURN expr has a reference to the RETURNING parameter at the first word of expr, whatever that names
          if (token !== undefined && !(ref.resolved.getMeta().includes(abaplint.IdentifierMeta.MethodReturning)
              && this.tokens[Number(token) - 1].text.toLowerCase() !== ref.resolved.getName().toLowerCase())) {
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
    // the parameters of a method that has no implementation are in no scope
    const parameters = (scope: abaplint.ISpaghettiScopeNode) => {
      const data = scope.getData();
      for (const owner of [...Object.values(data.idefs), ...Object.values(data.cdefs)]) {
        for (const method of owner.getMethodDefinitions().getAll()) {
          for (const parameter of method.getParameters().getAll()) {
            const token = this.tokenAt.get(key(parameter));
            if (token !== undefined && !this.referenced.has(token)) {
              this.reference(token, this.definition(parameter));
            }
          }
        }
        // and those of an event, which a method for it takes as its own
        for (const event of owner.getEvents()) {
          for (const parameter of event.getParameters()) {
            const token = this.tokenAt.get(key(parameter));
            if (token !== undefined && !this.referenced.has(token)) {
              this.reference(token, this.definition(parameter, "importing,read_only"));
            }
          }
        }
      }
      scope.getChildren().forEach(parameters);
    };
    parameters(spaghetti.getTop());
  }

  private reference(token: string, definition: string): void {
    if (!this.referenced.has(token)) {
      this.referenced.add(token);
      for (const id of [...this.repeated.get(token) ?? [], token]) {
        this.references.push({ token: id, definition });
      }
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
    } else if (meta === undefined && variable.getMeta().includes(abaplint.IdentifierMeta.AttributeReadOnly)) {
      // abaplint declares an attribute in the scope of its class without READ-ONLY, and the walk may see that first
      const row = this.definitions[Number(id) - 1];
      if (!row.meta.split(",").includes(abaplint.IdentifierMeta.AttributeReadOnly)) {
        row.meta = variable.getMeta().join(",");
      }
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
    if (type instanceof BasicTypes.EnumType) {
      const enumerated = this.enum(type);
      if (enumerated !== undefined) {
        return enumerated;
      }
    }
    if (type instanceof BasicTypes.DataReference) {
      // a data reference to a complete type; REF TO data and the other generic types are other
      const target = this.type(type.getType());
      if (this.types[Number(target) - 1].kind !== "other") {
        return this.typeId({ kind: "dref", length: "", decimals: "", text: "", row: target });
      }
    }
    if (type instanceof BasicTypes.StringType) {
      // the conversion exit a string has from its domain, which WRITE would call
      return this.typeId({ ...typeRow(type), text: type.getConversionExit()?.toUpperCase() ?? "" });
    }
    if (type instanceof BasicTypes.ObjectReferenceType) {
      return this.typeId({ ...typeRow(type), text: this.className(type) });
    }
    return this.typeId(typeRow(type));
  }

  /**
   * The class or interface of an object reference, upper case: the name of a global one; a local one, which hides a
   * global one of its name, with the id of the object that defines it in front, <object>=<name>.
   */
  private className(type: abaplint.BasicTypes.ObjectReferenceType): string {
    const name = type.getIdentifierName().toUpperCase();
    const file = this.files.find(f => f.name === type.getIdentifier().getFilename());
    const object = file === undefined ? undefined : this.objects[Number(file.object) - 1];
    if (object === undefined || object.name === name && (object.type === "CLAS" || object.type === "INTF")) {
      return name;
    }
    return `${object.id}=${name}`;
  }

  /**
   * An enumerated type: its base type first, then its row, with the length and the decimals of the base type, and the
   * rows of its constants. Two declarations are two types, whatever their constants. undefined where the base type is
   * not known.
   */
  private enum(type: abaplint.BasicTypes.EnumType): string | undefined {
    const base = type.getBaseType();
    const constants = type.getConstants();
    if (base === undefined || constants.length === 0) {
      return undefined;
    }
    const { kind, length, decimals } = typeRow(base);
    if (kind === "other" || kind === "ref") {
      return undefined;
    }
    const row = this.type(base);
    return this.typeId({ kind: "enum", length, decimals, text: "", row }, typeName(type),
      () => [key(constants[0].identifier)],
      id => constants.forEach(c => this.enumConstants.push({ enum: id, name: c.identifier.getName().toLowerCase(),
        token: this.tokenAt.get(key(c.identifier)) ?? "" })));
  }

  /**
   * A table type (docs/dump_format.md, "types.tsv"): its row type first, then its row, the rows of its keys and of its
   * secondary keys. The default key is resolved to its components, also for a standard table without a key
   * addition, as the type of a data object is never generic. undefined for a table with a header line and for a
   * generic table type, which are written as other.
   */
  private table(type: abaplint.BasicTypes.TableType): string | undefined {
    const options = type.getOptions();
    const primary = options.primaryKey;
    const access = TABLE_ACCESS[type.getAccessType() ?? ""];
    if (options.withHeader || primary === undefined || access === undefined) {
      return undefined;
    }
    const rowType = type.getRowType();
    let keys: string[];
    if (options.keyType === BasicTypes.TableKeyType.empty || this.ddicEmptyKey(type)) {
      keys = [];
    } else if (options.keyType === BasicTypes.TableKeyType.default
        || access === "standard" && primary.keyFields.length === 0) {
      // with abaplint, a table without a key addition has the key type USER and no key fields: the default key
      keys = defaultKey(rowType);
    } else {
      keys = primary.keyFields.map(f => f.toLowerCase());
    }
    if (access !== "standard" && keys.length === 0) {
      return undefined;
    }
    const secondary = (options.secondary ?? []).map(k => ({
      name: k.name.toLowerCase(), access: k.type === BasicTypes.TableAccessType.hashed ? "hashed" : "sorted",
      unique: k.isUnique ? "X" : "", components: k.keyFields.map(f => f.toLowerCase()),
    }));
    const unique = access !== "standard" && primary.isUnique ? "X" : "";
    const row = this.type(rowType);
    const signature = [...keys, ...secondary.map(k => `${k.name} ${k.access} ${k.unique} ${k.components.join(" ")}`)];
    return this.typeId({ kind: "table", length: "", decimals: "", text: type.toText(0), row, access, unique }, typeName(type),
      () => signature,
      id => {
        keys.forEach(component => this.keys.push({ table: id, key: "", component }));
        for (const k of secondary) {
          this.secondaryKeys.push({ table: id, name: k.name, access: k.access, unique: k.unique });
          k.components.forEach(component => this.keys.push({ table: id, key: k.name, component }));
        }
      });
  }

  /**
   * Whether the table type is a dictionary table type with the empty key (KEYDEF E), which abaplint reads as a key
   * not specified.
   */
  private ddicEmptyKey(type: abaplint.BasicTypes.TableType): boolean {
    const name = type.getDDICName();
    const xml = name === undefined ? undefined : this.registry.getObject("TTYP", name)?.getXML();
    return xml !== undefined && xmlField(xml, "KEYDEF") === "E";
  }

  /**
   * A structured type: the types of its components first, then its row and the rows of its components. A group
   * (INCLUDE ... AS name) follows the components it spans, with their number, and so does a plain include, without a
   * name: it tells the type from one of the same components without it, as an include is laid out as a substructure.
   */
  private structure(type: abaplint.BasicTypes.StructureType): string {
    const rows = type.getComponents().map(c => ({
      name: c.name.toLowerCase(), type: this.type(c.type),
      group: c.asInclude === true && c.type instanceof BasicTypes.StructureType ? String(storageCount(c.type)) : "",
      spans: c.asInclude === true && c.type instanceof BasicTypes.StructureType
        ? c.type.getComponents().filter(i => i.asInclude !== true).map(i => this.same(this.type(i.type))) : [],
    }));
    const grouped = groupsAfterSpans(rows, type.getDDICName() !== undefined, id => this.same(id))
      .map(({ spans: _, ...c }) => c);
    // a plain include follows the components it spans, as a group does, without a name
    const includes = this.includesOf(type).map(i => ({ end: i.first + i.count, name: "", type: this.type(i.type),
      group: String(i.count) }));
    const components: typeof grouped = [];
    let seen = 0;
    const includesEndingAt = (end: number) => includes.filter(i => i.end === end).map(({ end: _, ...c }) => c);
    for (const c of grouped) {
      if (c.group === "") {
        components.push(...includesEndingAt(seen));
        seen++;
      }
      components.push(c);
    }
    components.push(...includesEndingAt(seen));
    return this.typeId({ kind: "structure", length: "", decimals: "", text: "" }, typeName(type),
      id => components.map(c => `${c.name} ${id(c.type)} ${c.group}`),
      id => components.forEach(c => this.components.push({ structure: id, ...c })));
  }

  /** The first of the types that differ from the type only in their names. */
  private same(type: string): string {
    return this.types[Number(type) - 1].same;
  }

  /**
   * The id of a type: a new row for a type not written yet, then its children (the rows of its components or its
   * key), otherwise the row of the equal type of the same name. key gives what tells the type from others beside its
   * row, with the types it names as id maps them.
   */
  private typeId(row: Row, name = "", key: (id: (type: string) => string) => string[] = () => [],
      children: (id: string) => void = () => {}): string {
    // the text of a string is its conversion exit: strings with and without one are the same type
    const signature = (id: (type: string) => string) => [row.kind, row.length, row.decimals,
      row.kind === "string" ? "" : row.text,
      row.row === undefined ? "" : id(row.row), row.access ?? "", row.unique ?? "", ...key(id)].join("|");
    const k = `${row.kind === "string" ? row.text : name}|${signature(type => type)}`;
    let id = this.typeIds.get(k);
    if (id === undefined) {
      id = String(this.types.length + 1);
      this.typeIds.set(k, id);
      const unnamed = signature(type => this.same(type));
      const same = this.sameIds.get(unnamed) ?? id;
      this.sameIds.set(unnamed, same);
      this.types.push({ id, ...row, same });
      children(id);
    }
    return id;
  }
}

/** The name a structured type or a table type was declared with, "" for a type without one. */
function typeName(type: abaplint.AbstractType): string {
  return (type.getQualifiedName() ?? type.getDDICName() ?? "").toUpperCase();
}

/** A plain include of a structured type: the position of its first component, their number and the type included. */
interface Include {
  first: number;
  count: number;
  type: abaplint.BasicTypes.StructureType;
}

/** The kinds of table the dump has, by abaplint's access type; INDEX and ANY are generic. */
const TABLE_ACCESS: Record<string, string | undefined> = { STANDARD: "standard", SORTED: "sorted", HASHED: "hashed" };

/**
 * The components of a structured type with each group right after the components it spans, as the dump has them
 * (docs/dump_format.md, "components.tsv"). abaplint puts the group of INCLUDE TYPE ... AS name after them, and that of
 * an include with a group name of a dictionary structure in front of them; which side a group spans is checked by the
 * types of the components against those of the group's type, the side of its origin tried first.
 */
function groupsAfterSpans<T extends { name: string; type: string; group: string; spans: string[] }>(rows: T[],
    dictionary: boolean, same: (type: string) => string): T[] {
  const storage = rows.filter(r => r.group === "");
  const ends = new Map<T, number>();
  let seen = 0;
  for (const row of rows) {
    if (row.group === "") {
      seen++;
      continue;
    }
    const n = row.spans.length;
    const fits = (start: number) => start >= 0 && start + n <= storage.length
      && row.spans.every((type, k) => same(storage[start + k].type) === type);
    const start = (dictionary ? [seen, seen - n] : [seen - n, seen]).find(fits);
    if (start === undefined) {
      throw new Error(`dump: the group ${row.name} spans no components of its type`);
    }
    ends.set(row, start + n);
  }
  const out: T[] = [];
  const groupsEndingAt = (end: number) => rows.filter(r => ends.get(r) === end);
  storage.forEach((row, i) => out.push(...groupsEndingAt(i), row));
  out.push(...groupsEndingAt(storage.length));
  return out;
}

/** The number of components of a structured type that have storage: all but its groups. */
function storageCount(type: abaplint.BasicTypes.StructureType): number {
  return type.getComponents().filter(c => c.asInclude !== true).length;
}

/**
 * The components of the standard key of a table of the row type (abenitab_standard_key): of a structured row every
 * component of type c, n, d, t, string, x or xstring at any depth of its nested structures, in their order, a-b for a
 * component of a nested structure, one of an enumerated type as one of its base type; table_line for an elementary row and a reference; none for a row of a table type.
 */
function defaultKey(row: abaplint.AbstractType): string[] {
  if (row instanceof BasicTypes.TableType) {
    return [];
  }
  if (!(row instanceof BasicTypes.StructureType)) {
    return ["table_line"];
  }
  const keys: string[] = [];
  const walk = (type: abaplint.BasicTypes.StructureType, prefix: string) => {
    for (const c of type.getComponents()) {
      if (c.asInclude === true) {
        continue;
      }
      const name = prefix + c.name.toLowerCase();
      if (c.type instanceof BasicTypes.StructureType) {
        walk(c.type, name + "-");
        continue;
      }
      const type = c.type instanceof BasicTypes.EnumType ? c.type.getBaseType() : c.type;
      if (type instanceof BasicTypes.CharacterType || type instanceof BasicTypes.NumericType
          || type instanceof BasicTypes.DateType || type instanceof BasicTypes.TimeType
          || type instanceof BasicTypes.StringType || type instanceof BasicTypes.HexType
          || type instanceof BasicTypes.XStringType) {
        keys.push(name);
      }
    }
  };
  walk(row, "");
  return keys;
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
  } else if (type instanceof BasicTypes.GenericObjectReferenceType) {
    // REF TO object, as a reference to a class of that name
    return { kind: "ref", length: "", decimals: "", text: "OBJECT" };
  }
  return { kind: "other", length: "", decimals: "", text: type.toText(0) };
}
