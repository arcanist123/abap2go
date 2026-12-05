"! The compiler from the dump to Go (docs/compiler_roadmap.md, "The self-hosted compiler"), written in the
"! bootstrap subset (docs/bootstrap_subset.md). A function of the dump: the host reads the files and writes the Go.
CLASS zabap2g_compiler DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! One file of the dump: its name (objects.tsv, ...) and its text.
    TYPES: BEGIN OF ty_file,
             name TYPE string,
             text TYPE string,
           END OF ty_file,
           ty_files TYPE SORTED TABLE OF ty_file WITH UNIQUE KEY name.

    "! Compiles one root of the dump into the Go source of cmd/&lt;root&gt;/main.go. Raises zabap2g_cx_compiler when
    "! the root is refused.
    CLASS-METHODS compile
      IMPORTING files     TYPE ty_files
                root      TYPE string
                cells     TYPE abap_bool
      RETURNING VALUE(go) TYPE string.

  PRIVATE SECTION.
    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    "! A row of objects.tsv.
    TYPES: BEGIN OF ty_object,
             id   TYPE i,
             type TYPE string,
             name TYPE string,
           END OF ty_object,
           ty_objects TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY.

    CLASS-METHODS read_objects
      IMPORTING files          TYPE ty_files
      RETURNING VALUE(objects) TYPE ty_objects.

    CLASS-METHODS find_object
      IMPORTING objects      TYPE ty_objects
                type         TYPE string
                name         TYPE string
      RETURNING VALUE(found) TYPE abap_bool.

    "! The lines of a dump file after its header, without the empty one after the last line feed.
    CLASS-METHODS rows
      IMPORTING files       TYPE ty_files
                name        TYPE string
      RETURNING VALUE(rows) TYPE ty_strings.

    "! The header of a dump file: its column names.
    CLASS-METHODS header
      IMPORTING files          TYPE ty_files
                name           TYPE string
      RETURNING VALUE(columns) TYPE ty_strings.

    "! The position of a column in the header, from 1.
    CLASS-METHODS column
      IMPORTING columns         TYPE ty_strings
                name            TYPE string
      RETURNING VALUE(position) TYPE i.

    "! The value at a position of a row; "" when the row is shorter. Not unescaped (docs/dump_format.md, "Files"):
    "! no column read so far can hold an escaped character.
    CLASS-METHODS value
      IMPORTING row          TYPE string
                position     TYPE i
      RETURNING VALUE(value) TYPE string.

    CLASS-METHODS file_text
      IMPORTING files       TYPE ty_files
                name        TYPE string
      RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS zabap2g_compiler IMPLEMENTATION.
  METHOD compile.
    DATA objects TYPE ty_objects.
    DATA name TYPE string.
    DATA prog TYPE abap_bool.
    DATA clas TYPE abap_bool.

    objects = read_objects( files ).
    name = to_upper( root ).
    prog = find_object( objects = objects type = `PROG` name = name ).
    clas = find_object( objects = objects type = `CLAS` name = name ).
    IF prog = abap_true AND clas = abap_true.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { name }: both a program and a class have this name|.
    ENDIF.
    IF prog = abap_false AND clas = abap_false.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { name }: no program or class of that name in the packages|.
    ENDIF.
    RAISE EXCEPTION TYPE zabap2g_cx_compiler
      EXPORTING text = |root { name }: the ABAP compiler does not compile a root yet|.
  ENDMETHOD.

  METHOD read_objects.
    DATA columns TYPE ty_strings.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.
    DATA object TYPE ty_object.
    DATA id TYPE i.
    DATA type TYPE i.
    DATA name TYPE i.

    columns = header( files = files name = `objects.tsv` ).
    id = column( columns = columns name = `id` ).
    type = column( columns = columns name = `type` ).
    name = column( columns = columns name = `name` ).
    lines = rows( files = files name = `objects.tsv` ).
    LOOP AT lines INTO line.
      object-id = value( row = line position = id ).
      object-type = value( row = line position = type ).
      object-name = value( row = line position = name ).
      APPEND object TO objects.
    ENDLOOP.
  ENDMETHOD.

  METHOD find_object.
    DATA object TYPE ty_object.

    found = abap_false.
    LOOP AT objects INTO object.
      IF object-type = type AND object-name = name.
        found = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD rows.
    DATA text TYPE string.

    text = file_text( files = files name = name ).
    SPLIT text AT |\n| INTO TABLE rows.
    DELETE rows INDEX 1.
  ENDMETHOD.

  METHOD header.
    DATA text TYPE string.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.

    text = file_text( files = files name = name ).
    SPLIT text AT |\n| INTO TABLE lines.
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
      EXPORTING text = |the dump has no column { name }|.
  ENDMETHOD.

  METHOD value.
    DATA values TYPE ty_strings.

    SPLIT row AT |\t| INTO TABLE values.
    CLEAR value.
    READ TABLE values INTO value INDEX position.
    IF sy-subrc <> 0.
      CLEAR value.
    ENDIF.
  ENDMETHOD.

  METHOD file_text.
    DATA file TYPE ty_file.

    READ TABLE files INTO file WITH TABLE KEY name = name.
    IF sy-subrc <> 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |the dump has no file { name }|.
    ENDIF.
    text = file-text.
  ENDMETHOD.
ENDCLASS.
