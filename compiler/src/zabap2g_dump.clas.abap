"! The dump of the frontend (docs/dump_format.md), read into one standard table per file, written in the bootstrap
"! subset (docs/bootstrap_subset.md). The row of an id is the row at that index (READ TABLE … INDEX id); a link to no
"! row is 0, an empty value "". The values are unescaped.
CLASS zabap2g_dump DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

    "! One file of the dump: its name (objects.tsv, ...) and its text.
    TYPES BEGIN OF ty_file.
      TYPES name TYPE string.
      TYPES text TYPE string.
    TYPES END OF ty_file.
    TYPES ty_files TYPE SORTED TABLE OF ty_file WITH UNIQUE KEY name.

    "! A row of objects.tsv.
    TYPES BEGIN OF ty_object.
      TYPES type TYPE string.
      TYPES name TYPE string.
    TYPES END OF ty_object.
    TYPES ty_objects TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY.

    "! A row of attributes.tsv; the rows of an object are in the order of the file.
    TYPES BEGIN OF ty_attribute.
      TYPES object TYPE i.
      TYPES key TYPE string.
      TYPES value TYPE string.
    TYPES END OF ty_attribute.
    TYPES ty_attributes TYPE STANDARD TABLE OF ty_attribute WITH EMPTY KEY.

    "! A row of files.tsv. root: the node of the file's structure, 0 for a file without one.
    TYPES BEGIN OF ty_source.
      TYPES object TYPE i.
      TYPES name TYPE string.
      TYPES main TYPE abap_bool.
      TYPES root TYPE i.
    TYPES END OF ty_source.
    TYPES ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY.

    "! A row of tokens.tsv. definition: the data object the token names (references.tsv), 0 for none. node: the node of
    "! level token that holds it (nodes.tsv), 0 for none, so that a token's place in the syntax tree is found without a
    "! walk from the root of its file.
    TYPES BEGIN OF ty_token.
      TYPES file TYPE i.
      TYPES row TYPE i.
      TYPES col TYPE i.
      TYPES text TYPE string.
      TYPES definition TYPE i.
      TYPES node TYPE i.
    TYPES END OF ty_token.
    TYPES ty_tokens TYPE STANDARD TABLE OF ty_token WITH EMPTY KEY.

    "! A row of nodes.tsv (parent 0 for the root of a file) and the index of its children: the first and the last
    "! child, 0 for none, and the next sibling, 0 for the last child.
    TYPES BEGIN OF ty_node.
      TYPES parent TYPE i.
      TYPES level TYPE string.
      TYPES kind TYPE string.
      TYPES first TYPE i.
      TYPES last TYPE i.
      TYPES first_child TYPE i.
      TYPES last_child TYPE i.
      TYPES next_sibling TYPE i.
    TYPES END OF ty_node.
    TYPES ty_nodes TYPE STANDARD TABLE OF ty_node WITH EMPTY KEY.

    "! A row of definitions.tsv. token: 0 for a built-in data object; meta: comma separated, as in the file.
    TYPES BEGIN OF ty_definition.
      TYPES name TYPE string.
      TYPES token TYPE i.
      TYPES meta TYPE string.
      TYPES type TYPE i.
    TYPES END OF ty_definition.
    TYPES ty_definitions TYPE STANDARD TABLE OF ty_definition WITH EMPTY KEY.

    "! A row of types.tsv. kind: an elementary kind, structure, table, ref, dref or other. length and decimals: 0 where
    "! the file has none. row: a table type's row type, the type a data reference (dref) points at, a row of the types;
    "! access and unique: a table type's kind, standard, sorted or hashed, and whether its primary key is unique; 0, ""
    "! and abap_false for other kinds. text: of a string, its conversion exit. same: the first type that differs from it only in its name, itself where there is none
    "! before it. An enumerated type, enum in the file, has the kind enum<same>:<kind of its base type>, as in enum12:i,
    "! so that two enumerated types are two kinds; its length and decimals are those of its base type.
    TYPES BEGIN OF ty_type.
      TYPES kind TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES text TYPE string.
      TYPES row TYPE i.
      TYPES access TYPE string.
      TYPES unique TYPE abap_bool.
      TYPES same TYPE i.
    TYPES END OF ty_type.
    TYPES ty_types TYPE STANDARD TABLE OF ty_type WITH EMPTY KEY.

    "! A row of components.tsv: a component of the structured type structure, a row of the types; name in lower case.
    "! The components of a structure are rows one after the other, in the order of the structure. group: for a group
    "! (INCLUDE ... AS name) and a plain include (INCLUDE without AS name, name empty), which have no storage, the
    "! number of components before it that it spans; 0 otherwise.
    TYPES BEGIN OF ty_component.
      TYPES structure TYPE i.
      TYPES name TYPE string.
      TYPES type TYPE i.
      TYPES group TYPE i.
    TYPES END OF ty_component.
    TYPES ty_components TYPE STANDARD TABLE OF ty_component WITH EMPTY KEY.

    "! A row of keys.tsv: a component of a key of the table type table, a row of the types; key: the name of a secondary
    "! key, empty for the primary key; component in lower case, a-b for a component of a nested structure, table_line
    "! for the row. The components of a key are rows one after the other, in the order of the key.
    TYPES BEGIN OF ty_key.
      TYPES table TYPE i.
      TYPES key TYPE string.
      TYPES component TYPE string.
    TYPES END OF ty_key.
    TYPES ty_keys TYPE STANDARD TABLE OF ty_key WITH EMPTY KEY.

    "! A row of secondary_keys.tsv: a secondary key of the table type table, a row of the types; its name in lower
    "! case, its access, sorted or hashed, and whether it is unique. The keys of a table are rows one after the other,
    "! in the order of their declaration; their components are the rows of keys.tsv with their name.
    TYPES BEGIN OF ty_secondary_key.
      TYPES table TYPE i.
      TYPES name TYPE string.
      TYPES access TYPE string.
      TYPES unique TYPE abap_bool.
    TYPES END OF ty_secondary_key.
    TYPES ty_secondary_keys TYPE STANDARD TABLE OF ty_secondary_key WITH EMPTY KEY.

    "! A row of enum_constants.tsv: a constant of the enumerated type enum, a row of the types; its name in lower case,
    "! and its token in the declaration. The constants of a type are rows one after the other, in their order.
    TYPES BEGIN OF ty_enum_constant.
      TYPES enum TYPE i.
      TYPES name TYPE string.
      TYPES token TYPE i.
    TYPES END OF ty_enum_constant.
    TYPES ty_enum_constants TYPE STANDARD TABLE OF ty_enum_constant WITH EMPTY KEY.

    "! An interface: key as the methods name it, node its structure Interface, file the row of its source.
    TYPES BEGIN OF ty_interface.
      TYPES key TYPE string.
      TYPES node TYPE i.
      TYPES file TYPE i.
    TYPES END OF ty_interface.
    TYPES ty_interfaces TYPE STANDARD TABLE OF ty_interface WITH EMPTY KEY.

    "! An interface that a class or an interface, owner, includes and no superclass has: node the statement INTERFACES, 0
    "! for a component interface of one it names.
    TYPES BEGIN OF ty_implementation.
      TYPES owner TYPE string.
      TYPES interface TYPE string.
      TYPES node TYPE i.
    TYPES END OF ty_implementation.
    TYPES ty_implementations TYPE STANDARD TABLE OF ty_implementation WITH EMPTY KEY.

    "! A class: key and super, its superclass, as the methods name them; exception: it is CX_ROOT or a subclass of it.
    TYPES BEGIN OF ty_class_super.
      TYPES key TYPE string.
      TYPES super TYPE string.
      TYPES exception TYPE abap_bool.
    TYPES END OF ty_class_super.
    TYPES ty_class_supers TYPE STANDARD TABLE OF ty_class_super WITH EMPTY KEY.

    "! ALIASES name FOR target in the class or interface owner, both upper case; node the statement.
    TYPES BEGIN OF ty_alias.
      TYPES owner TYPE string.
      TYPES name TYPE string.
      TYPES target TYPE string.
      TYPES node TYPE i.
    TYPES END OF ty_alias.
    TYPES ty_aliases TYPE STANDARD TABLE OF ty_alias WITH EMPTY KEY.

    "! An attribute that an interface declares, no constant: name upper case, definition its row of the definitions.
    TYPES BEGIN OF ty_interface_attribute.
      TYPES interface TYPE string.
      TYPES name TYPE string.
      TYPES definition TYPE i.
    TYPES END OF ty_interface_attribute.
    TYPES ty_interface_attributes TYPE STANDARD TABLE OF ty_interface_attribute WITH EMPTY KEY.

    "! The dump. references.tsv has no table of its own: it is the column definition of the tokens. The tables from
    "! interfaces on are no files: the lowering fills them (ZABAP2G_LOWER=>INTERFACES and CLASS_SUPERS).
    TYPES BEGIN OF ty_dump.
      TYPES objects TYPE ty_objects.
      TYPES attributes TYPE ty_attributes.
      TYPES sources TYPE ty_sources.
      TYPES tokens TYPE ty_tokens.
      TYPES nodes TYPE ty_nodes.
      TYPES definitions TYPE ty_definitions.
      TYPES types TYPE ty_types.
      TYPES components TYPE ty_components.
      TYPES keys TYPE ty_keys.
      TYPES secondary_keys TYPE ty_secondary_keys.
      TYPES enum_constants TYPE ty_enum_constants.
      TYPES interfaces TYPE ty_interfaces.
      TYPES class_supers TYPE ty_class_supers.
      TYPES implementations TYPE ty_implementations.
      TYPES aliases TYPE ty_aliases.
      TYPES interface_attributes TYPE ty_interface_attributes.
      TYPES any_object TYPE abap_bool.
    TYPES END OF ty_dump.

    "! Reads the files of a dump. Raises zabap2g_cx_compiler for a missing file or column, and for a row whose id is
    "! not its position.
    CLASS-METHODS read
      IMPORTING files       TYPE ty_files
      RETURNING VALUE(dump) TYPE ty_dump.

    "! The files of a dump as the frontend writes them, from what read keeps: write( read( files ) ) gives the files
    "! back, the order of the rows of references.tsv apart (they come in the order of the tokens). The tests check
    "! read with it.
    CLASS-METHODS write
      IMPORTING dump         TYPE ty_dump
      RETURNING VALUE(files) TYPE ty_files.

    "! The kind of the base type of an enumerated type, enum12:i is i; any other kind as it is.
    CLASS-METHODS base_kind
      IMPORTING kind        TYPE string
      RETURNING VALUE(base) TYPE string.

  PRIVATE SECTION.
    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    CLASS-METHODS read_objects
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_attributes
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_sources
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_tokens
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    "! Also builds the index of the children and the roots of the files, so the tokens are read before.
    CLASS-METHODS read_nodes
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_definitions
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    "! Into the column definition of the tokens, so the tokens are read before.
    CLASS-METHODS read_references
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_types
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_components
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_keys
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_secondary_keys
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    CLASS-METHODS read_enum_constants
      IMPORTING files TYPE ty_files
      CHANGING  dump  TYPE ty_dump.

    "! The lines of a dump file, its header first, without the empty one after the last line feed.
    CLASS-METHODS file_lines
      IMPORTING files        TYPE ty_files
                name         TYPE string
      RETURNING VALUE(lines) TYPE ty_strings.

    "! The column names of the header, the first of the lines.
    CLASS-METHODS header
      IMPORTING lines          TYPE ty_strings
      RETURNING VALUE(columns) TYPE ty_strings.

    "! The position of a column in the header, from 1.
    CLASS-METHODS column
      IMPORTING columns         TYPE ty_strings
                file            TYPE string
                name            TYPE string
      RETURNING VALUE(position) TYPE i.

    "! The value at a position of a row, unescaped; "" when the row is shorter.
    CLASS-METHODS field
      IMPORTING values      TYPE ty_strings
                position    TYPE i
      RETURNING VALUE(text) TYPE string.

    "! Raises zabap2g_cx_compiler unless the id at position is expected, the position of the row in its file.
    CLASS-METHODS check_id
      IMPORTING values   TYPE ty_strings
                position TYPE i
                expected TYPE i
                file     TYPE string.

    "! A value of a dump file with its escapes undone (docs/dump_format.md, "Files").
    CLASS-METHODS unescape
      IMPORTING value       TYPE string
      RETURNING VALUE(text) TYPE string.

    "! A value as a dump file holds it: \, tab, line feed and carriage return escaped.
    CLASS-METHODS escape
      IMPORTING value       TYPE string
      RETURNING VALUE(text) TYPE string.

    "! A link as a dump file holds it: "" for 0.
    CLASS-METHODS link
      IMPORTING id          TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The lines joined into the text of a file, each ended by a line feed.
    CLASS-METHODS join
      IMPORTING lines       TYPE ty_strings
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_objects
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_attributes
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_sources
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_tokens
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    "! The nodes found from the roots of the files through the index of the children, depth first: the rows of the
    "! file in its order when the index is right.
    CLASS-METHODS write_nodes
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_node
      IMPORTING dump  TYPE ty_dump
                node  TYPE i
      CHANGING  lines TYPE ty_strings.

    CLASS-METHODS write_definitions
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_references
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_types
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_components
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_keys
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_secondary_keys
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.

    CLASS-METHODS write_enum_constants
      IMPORTING dump        TYPE ty_dump
      RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS zabap2g_dump IMPLEMENTATION.
  METHOD read.
    read_objects( EXPORTING files = files CHANGING dump = dump ).
    read_attributes( EXPORTING files = files CHANGING dump = dump ).
    read_sources( EXPORTING files = files CHANGING dump = dump ).
    read_tokens( EXPORTING files = files CHANGING dump = dump ).
    read_nodes( EXPORTING files = files CHANGING dump = dump ).
    read_definitions( EXPORTING files = files CHANGING dump = dump ).
    read_references( EXPORTING files = files CHANGING dump = dump ).
    read_types( EXPORTING files = files CHANGING dump = dump ).
    read_components( EXPORTING files = files CHANGING dump = dump ).
    read_keys( EXPORTING files = files CHANGING dump = dump ).
    read_secondary_keys( EXPORTING files = files CHANGING dump = dump ).
    read_enum_constants( EXPORTING files = files CHANGING dump = dump ).
  ENDMETHOD.

  METHOD read_objects.
    CONSTANTS file TYPE string VALUE `objects.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA type TYPE i.
    DATA name TYPE i.
    DATA object TYPE ty_object.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    type = column( columns = columns file = file name = `type` ).
    name = column( columns = columns file = file name = `name` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      object-type = field( values = values position = type ).
      object-name = field( values = values position = name ).
      APPEND object TO dump-objects.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_attributes.
    CONSTANTS file TYPE string VALUE `attributes.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA object TYPE i.
    DATA key TYPE i.
    DATA value TYPE i.
    DATA attribute TYPE ty_attribute.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    object = column( columns = columns file = file name = `object` ).
    key = column( columns = columns file = file name = `key` ).
    value = column( columns = columns file = file name = `value` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      attribute-object = field( values = values position = object ).
      attribute-key = field( values = values position = key ).
      attribute-value = field( values = values position = value ).
      APPEND attribute TO dump-attributes.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_sources.
    CONSTANTS file TYPE string VALUE `files.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA object TYPE i.
    DATA name TYPE i.
    DATA main TYPE i.
    DATA flag TYPE string.
    DATA source TYPE ty_source.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    object = column( columns = columns file = file name = `object` ).
    name = column( columns = columns file = file name = `name` ).
    main = column( columns = columns file = file name = `main` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      source-object = field( values = values position = object ).
      source-name = field( values = values position = name ).
      flag = field( values = values position = main ).
      IF flag = `X`.
        source-main = abap_true.
      ELSE.
        source-main = abap_false.
      ENDIF.
      APPEND source TO dump-sources.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_tokens.
    CONSTANTS file TYPE string VALUE `tokens.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA source TYPE i.
    DATA row TYPE i.
    DATA col TYPE i.
    DATA text TYPE i.
    DATA token TYPE ty_token.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    source = column( columns = columns file = file name = `file` ).
    row = column( columns = columns file = file name = `row` ).
    col = column( columns = columns file = file name = `col` ).
    text = column( columns = columns file = file name = `text` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      token-file = field( values = values position = source ).
      token-row = field( values = values position = row ).
      token-col = field( values = values position = col ).
      token-text = field( values = values position = text ).
      APPEND token TO dump-tokens.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_nodes.
    CONSTANTS file TYPE string VALUE `nodes.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA parent TYPE i.
    DATA level TYPE i.
    DATA kind TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA node TYPE ty_node.
    DATA above TYPE ty_node.
    DATA before TYPE ty_node.
    DATA token TYPE ty_token.
    DATA source TYPE ty_source.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    parent = column( columns = columns file = file name = `parent` ).
    level = column( columns = columns file = file name = `level` ).
    kind = column( columns = columns file = file name = `kind` ).
    first = column( columns = columns file = file name = `first` ).
    last = column( columns = columns file = file name = `last` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      CLEAR node.
      node-parent = field( values = values position = parent ).
      node-level = field( values = values position = level ).
      node-kind = field( values = values position = kind ).
      node-first = field( values = values position = first ).
      node-last = field( values = values position = last ).
      APPEND node TO dump-nodes.
      " a parent comes before its children and the children in their order, so a node is the last child of its
      " parent so far
      IF node-parent = 0.
        READ TABLE dump-tokens INTO token INDEX node-first.
        READ TABLE dump-sources INTO source INDEX token-file.
        source-root = expected.
        MODIFY dump-sources FROM source INDEX token-file.
      ENDIF.
      " the nodes come depth first, so the first leaf of a token is the one a walk down from the root finds
      IF node-level = `token`.
        READ TABLE dump-tokens INTO token INDEX node-first.
        IF sy-subrc = 0 AND token-node = 0.
          token-node = expected.
          MODIFY dump-tokens FROM token INDEX node-first.
        ENDIF.
      ENDIF.
      IF node-parent <> 0.
        READ TABLE dump-nodes INTO above INDEX node-parent.
        IF above-last_child = 0.
          above-first_child = expected.
        ELSE.
          READ TABLE dump-nodes INTO before INDEX above-last_child.
          before-next_sibling = expected.
          MODIFY dump-nodes FROM before INDEX above-last_child.
        ENDIF.
        above-last_child = expected.
        MODIFY dump-nodes FROM above INDEX node-parent.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_definitions.
    CONSTANTS file TYPE string VALUE `definitions.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA name TYPE i.
    DATA token TYPE i.
    DATA meta TYPE i.
    DATA type TYPE i.
    DATA definition TYPE ty_definition.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    name = column( columns = columns file = file name = `name` ).
    token = column( columns = columns file = file name = `token` ).
    meta = column( columns = columns file = file name = `meta` ).
    type = column( columns = columns file = file name = `type` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      definition-name = field( values = values position = name ).
      definition-token = field( values = values position = token ).
      definition-meta = field( values = values position = meta ).
      definition-type = field( values = values position = type ).
      APPEND definition TO dump-definitions.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_references.
    CONSTANTS file TYPE string VALUE `references.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA token TYPE i.
    DATA definition TYPE i.
    DATA id TYPE i.
    DATA row TYPE ty_token.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    token = column( columns = columns file = file name = `token` ).
    definition = column( columns = columns file = file name = `definition` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      id = field( values = values position = token ).
      READ TABLE dump-tokens INTO row INDEX id.
      row-definition = field( values = values position = definition ).
      MODIFY dump-tokens FROM row INDEX id.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_types.
    CONSTANTS file TYPE string VALUE `types.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA expected TYPE i.
    DATA id TYPE i.
    DATA kind TYPE i.
    DATA length TYPE i.
    DATA decimals TYPE i.
    DATA text TYPE i.
    DATA row TYPE i.
    DATA access TYPE i.
    DATA unique TYPE i.
    DATA same TYPE i.
    DATA type TYPE ty_type.
    DATA base TYPE ty_type.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    id = column( columns = columns file = file name = `id` ).
    kind = column( columns = columns file = file name = `kind` ).
    length = column( columns = columns file = file name = `length` ).
    decimals = column( columns = columns file = file name = `decimals` ).
    text = column( columns = columns file = file name = `text` ).
    row = column( columns = columns file = file name = `row` ).
    access = column( columns = columns file = file name = `access` ).
    unique = column( columns = columns file = file name = `unique` ).
    same = column( columns = columns file = file name = `same` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      expected = expected + 1.
      check_id( values = values position = id expected = expected file = file ).
      type-kind = field( values = values position = kind ).
      type-length = field( values = values position = length ).
      type-decimals = field( values = values position = decimals ).
      type-text = field( values = values position = text ).
      type-row = field( values = values position = row ).
      type-access = field( values = values position = access ).
      type-unique = field( values = values position = unique ).
      type-same = field( values = values position = same ).
      IF type-kind = `enum`.
        " its base type is a row before it
        READ TABLE dump-types INTO base INDEX type-row.
        type-kind = |enum{ type-same }:{ base-kind }|.
      ENDIF.
      APPEND type TO dump-types.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_components.
    CONSTANTS file TYPE string VALUE `components.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA structure TYPE i.
    DATA name TYPE i.
    DATA type TYPE i.
    DATA group TYPE i.
    DATA component TYPE ty_component.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    structure = column( columns = columns file = file name = `structure` ).
    name = column( columns = columns file = file name = `name` ).
    type = column( columns = columns file = file name = `type` ).
    group = column( columns = columns file = file name = `group` ).
    LOOP AT lines INTO line.
      SPLIT line AT |	| INTO TABLE values.
      component-structure = field( values = values position = structure ).
      component-name = field( values = values position = name ).
      component-type = field( values = values position = type ).
      component-group = field( values = values position = group ).
      APPEND component TO dump-components.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_keys.
    CONSTANTS file TYPE string VALUE `keys.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA table TYPE i.
    DATA name TYPE i.
    DATA component TYPE i.
    DATA key TYPE ty_key.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    table = column( columns = columns file = file name = `table` ).
    name = column( columns = columns file = file name = `key` ).
    component = column( columns = columns file = file name = `component` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      key-table = field( values = values position = table ).
      key-key = field( values = values position = name ).
      key-component = field( values = values position = component ).
      APPEND key TO dump-keys.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_secondary_keys.
    CONSTANTS file TYPE string VALUE `secondary_keys.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA table TYPE i.
    DATA name TYPE i.
    DATA access TYPE i.
    DATA unique TYPE i.
    DATA key TYPE ty_secondary_key.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    table = column( columns = columns file = file name = `table` ).
    name = column( columns = columns file = file name = `name` ).
    access = column( columns = columns file = file name = `access` ).
    unique = column( columns = columns file = file name = `unique` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      key-table = field( values = values position = table ).
      key-name = field( values = values position = name ).
      key-access = field( values = values position = access ).
      key-unique = field( values = values position = unique ).
      APPEND key TO dump-secondary_keys.
    ENDLOOP.
  ENDMETHOD.

  METHOD file_lines.
    DATA file TYPE ty_file.

    READ TABLE files INTO file WITH TABLE KEY name = name.
    IF sy-subrc <> 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |the dump has no file { name }|.
    ENDIF.
    SPLIT file-text AT |\n| INTO TABLE lines.
  ENDMETHOD.

  METHOD header.
    DATA line TYPE string.

    READ TABLE lines INTO line INDEX 1.
    SPLIT line AT |\t| INTO TABLE columns.
  ENDMETHOD.

  METHOD column.
    DATA column TYPE string.

    position = 0.
    LOOP AT columns INTO column.
      position = position + 1.
      IF column = name.
        RETURN.
      ENDIF.
    ENDLOOP.
    RAISE EXCEPTION TYPE zabap2g_cx_compiler
      EXPORTING text = |the dump's { file } has no column { name }|.
  ENDMETHOD.

  METHOD field.
    DATA raw TYPE string.

    READ TABLE values INTO raw INDEX position.
    IF sy-subrc <> 0.
      CLEAR raw.
    ENDIF.
    text = unescape( raw ).
  ENDMETHOD.

  METHOD check_id.
    DATA text TYPE string.
    DATA id TYPE i.

    text = field( values = values position = position ).
    id = text.
    IF id <> expected.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |the dump's { file }: row { expected } has the id { text }|.
    ENDIF.
  ENDMETHOD.

  METHOD unescape.
    DATA at TYPE i.
    DATA off TYPE i.
    DATA len TYPE i.
    DATA part TYPE string.
    DATA escaped TYPE string.

    at = find( val = value sub = `\` ).
    IF at < 0.
      text = value.
      RETURN.
    ENDIF.
    off = 0.
    WHILE at >= 0.
      len = at - off.
      part = value+off(len).
      text = text && part.
      off = at + 1.
      escaped = value+off(1).
      CASE escaped.
        WHEN `t`.
          text = text && |\t|.
        WHEN `n`.
          text = text && |\n|.
        WHEN `r`.
          text = text && |\r|.
        WHEN OTHERS.
          text = text && escaped.
      ENDCASE.
      off = off + 1.
      at = find( val = value sub = `\` off = off ).
    ENDWHILE.
    part = value+off.
    text = text && part.
  ENDMETHOD.

  METHOD escape.
    text = replace( val = value sub = `\` with = `\\` occ = 0 ).
    text = replace( val = text sub = |\t| with = `\t` occ = 0 ).
    text = replace( val = text sub = |\n| with = `\n` occ = 0 ).
    text = replace( val = text sub = |\r| with = `\r` occ = 0 ).
  ENDMETHOD.

  METHOD read_enum_constants.
    CONSTANTS file TYPE string VALUE `enum_constants.tsv`.
    DATA lines TYPE ty_strings.
    DATA columns TYPE ty_strings.
    DATA line TYPE string.
    DATA values TYPE ty_strings.
    DATA enum TYPE i.
    DATA name TYPE i.
    DATA token TYPE i.
    DATA constant TYPE ty_enum_constant.

    lines = file_lines( files = files name = file ).
    columns = header( lines ).
    DELETE lines INDEX 1.
    enum = column( columns = columns file = file name = `enum` ).
    name = column( columns = columns file = file name = `name` ).
    token = column( columns = columns file = file name = `token` ).
    LOOP AT lines INTO line.
      SPLIT line AT |\t| INTO TABLE values.
      constant-enum = field( values = values position = enum ).
      constant-name = field( values = values position = name ).
      constant-token = field( values = values position = token ).
      APPEND constant TO dump-enum_constants.
    ENDLOOP.
  ENDMETHOD.

  METHOD base_kind.
    DATA colon TYPE i.

    base = kind.
    colon = find( val = kind sub = `:` ).
    IF colon > 0.
      colon = colon + 1.
      base = kind+colon.
    ENDIF.
  ENDMETHOD.

  METHOD link.
    IF id = 0.
      CLEAR text.
    ELSE.
      text = |{ id }|.
    ENDIF.
  ENDMETHOD.

  METHOD join.
    DATA lf TYPE string.

    lf = |\n|.
    text = concat_lines_of( table = lines sep = lf ).
    text = text && lf.
  ENDMETHOD.

  METHOD write.
    DATA file TYPE ty_file.

    file-name = `objects.tsv`.
    file-text = write_objects( dump ).
    INSERT file INTO TABLE files.
    file-name = `attributes.tsv`.
    file-text = write_attributes( dump ).
    INSERT file INTO TABLE files.
    file-name = `files.tsv`.
    file-text = write_sources( dump ).
    INSERT file INTO TABLE files.
    file-name = `tokens.tsv`.
    file-text = write_tokens( dump ).
    INSERT file INTO TABLE files.
    file-name = `nodes.tsv`.
    file-text = write_nodes( dump ).
    INSERT file INTO TABLE files.
    file-name = `definitions.tsv`.
    file-text = write_definitions( dump ).
    INSERT file INTO TABLE files.
    file-name = `references.tsv`.
    file-text = write_references( dump ).
    INSERT file INTO TABLE files.
    file-name = `types.tsv`.
    file-text = write_types( dump ).
    INSERT file INTO TABLE files.
    file-name = `components.tsv`.
    file-text = write_components( dump ).
    INSERT file INTO TABLE files.
    file-name = `keys.tsv`.
    file-text = write_keys( dump ).
    INSERT file INTO TABLE files.
    file-name = `secondary_keys.tsv`.
    file-text = write_secondary_keys( dump ).
    INSERT file INTO TABLE files.
    file-name = `enum_constants.tsv`.
    file-text = write_enum_constants( dump ).
    INSERT file INTO TABLE files.
  ENDMETHOD.

  METHOD write_objects.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA object TYPE ty_object.
    DATA id TYPE i.
    DATA type TYPE string.
    DATA name TYPE string.

    line = |id\ttype\tname|.
    APPEND line TO lines.
    LOOP AT dump-objects INTO object.
      id = id + 1.
      type = escape( object-type ).
      name = escape( object-name ).
      line = |{ id }\t{ type }\t{ name }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_attributes.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA attribute TYPE ty_attribute.
    DATA object TYPE i.
    DATA key TYPE string.
    DATA value TYPE string.

    line = |object\tkey\tvalue|.
    APPEND line TO lines.
    LOOP AT dump-attributes INTO attribute.
      object = attribute-object.
      key = escape( attribute-key ).
      value = escape( attribute-value ).
      line = |{ object }\t{ key }\t{ value }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_sources.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA source TYPE ty_source.
    DATA id TYPE i.
    DATA object TYPE i.
    DATA name TYPE string.
    DATA main TYPE string.

    line = |id\tobject\tname\tmain|.
    APPEND line TO lines.
    LOOP AT dump-sources INTO source.
      id = id + 1.
      object = source-object.
      name = escape( source-name ).
      CLEAR main.
      IF source-main = abap_true.
        main = `X`.
      ENDIF.
      line = |{ id }\t{ object }\t{ name }\t{ main }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_tokens.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA token TYPE ty_token.
    DATA id TYPE i.
    DATA file TYPE i.
    DATA row TYPE i.
    DATA col TYPE i.
    DATA value TYPE string.

    line = |id\tfile\trow\tcol\ttext|.
    APPEND line TO lines.
    LOOP AT dump-tokens INTO token.
      id = id + 1.
      file = token-file.
      row = token-row.
      col = token-col.
      value = escape( token-text ).
      line = |{ id }\t{ file }\t{ row }\t{ col }\t{ value }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_nodes.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA source TYPE ty_source.

    line = |id\tparent\tlevel\tkind\tfirst\tlast|.
    APPEND line TO lines.
    LOOP AT dump-sources INTO source.
      IF source-root <> 0.
        write_node( EXPORTING dump = dump node = source-root CHANGING lines = lines ).
      ENDIF.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_node.
    DATA row TYPE ty_node.
    DATA line TYPE string.
    DATA parent TYPE string.
    DATA level TYPE string.
    DATA kind TYPE string.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA child TYPE i.

    READ TABLE dump-nodes INTO row INDEX node.
    parent = link( row-parent ).
    level = escape( row-level ).
    kind = escape( row-kind ).
    first = row-first.
    last = row-last.
    line = |{ node }\t{ parent }\t{ level }\t{ kind }\t{ first }\t{ last }|.
    APPEND line TO lines.
    child = row-first_child.
    WHILE child <> 0.
      write_node( EXPORTING dump = dump node = child CHANGING lines = lines ).
      READ TABLE dump-nodes INTO row INDEX child.
      child = row-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD write_definitions.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA definition TYPE ty_definition.
    DATA id TYPE i.
    DATA name TYPE string.
    DATA token TYPE string.
    DATA meta TYPE string.
    DATA type TYPE i.

    line = |id\tname\ttoken\tmeta\ttype|.
    APPEND line TO lines.
    LOOP AT dump-definitions INTO definition.
      id = id + 1.
      name = escape( definition-name ).
      token = link( definition-token ).
      meta = escape( definition-meta ).
      type = definition-type.
      line = |{ id }\t{ name }\t{ token }\t{ meta }\t{ type }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_references.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA token TYPE ty_token.
    DATA id TYPE i.
    DATA definition TYPE i.

    line = |token\tdefinition|.
    APPEND line TO lines.
    LOOP AT dump-tokens INTO token.
      id = id + 1.
      IF token-definition <> 0.
        definition = token-definition.
        line = |{ id }\t{ definition }|.
        APPEND line TO lines.
      ENDIF.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_types.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA type TYPE ty_type.
    DATA id TYPE i.
    DATA kind TYPE string.
    DATA length TYPE string.
    DATA decimals TYPE string.
    DATA value TYPE string.
    DATA row TYPE string.
    DATA access TYPE string.
    DATA base TYPE string.

    line = |id\tkind\tlength\tdecimals\ttext\trow\taccess\tunique\tsame|.
    APPEND line TO lines.
    LOOP AT dump-types INTO type.
      id = id + 1.
      kind = escape( type-kind ).
      base = base_kind( type-kind ).
      IF base <> type-kind.
        kind = `enum`.
      ENDIF.
      CLEAR length.
      CLEAR decimals.
      IF base = `c` OR base = `n` OR base = `x` OR base = `p`.
        length = link( type-length ).
      ENDIF.
      IF base = `p`.
        decimals = |{ type-decimals }|.
      ENDIF.
      value = escape( type-text ).
      row = link( type-row ).
      access = escape( type-access ).
      line = |{ id }\t{ kind }\t{ length }\t{ decimals }\t{ value }\t{ row }\t{ access }\t{ type-unique }\t{ type-same }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_components.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA component TYPE ty_component.
    DATA name TYPE string.
    DATA group TYPE string.

    line = |structure\tname\ttype\tgroup|.
    APPEND line TO lines.
    LOOP AT dump-components INTO component.
      name = escape( component-name ).
      " a component has no group: an empty value
      group = ``.
      IF component-group <> 0.
        group = |{ component-group }|.
      ENDIF.
      line = |{ component-structure }\t{ name }\t{ component-type }\t{ group }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_keys.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA key TYPE ty_key.
    DATA name TYPE string.
    DATA component TYPE string.

    line = |table\tkey\tcomponent|.
    APPEND line TO lines.
    LOOP AT dump-keys INTO key.
      name = escape( key-key ).
      component = escape( key-component ).
      line = |{ key-table }\t{ name }\t{ component }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_secondary_keys.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA key TYPE ty_secondary_key.
    DATA name TYPE string.

    line = |table\tname\taccess\tunique|.
    APPEND line TO lines.
    LOOP AT dump-secondary_keys INTO key.
      name = escape( key-name ).
      line = |{ key-table }\t{ name }\t{ key-access }\t{ key-unique }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.

  METHOD write_enum_constants.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA constant TYPE ty_enum_constant.
    DATA name TYPE string.
    DATA token TYPE string.

    line = |enum\tname\ttoken|.
    APPEND line TO lines.
    LOOP AT dump-enum_constants INTO constant.
      name = escape( constant-name ).
      token = link( constant-token ).
      line = |{ constant-enum }\t{ name }\t{ token }|.
      APPEND line TO lines.
    ENDLOOP.
    text = join( lines ).
  ENDMETHOD.
ENDCLASS.
