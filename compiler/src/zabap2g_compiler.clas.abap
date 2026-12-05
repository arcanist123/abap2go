"! The compiler from the dump to Go (docs/compiler_roadmap.md, "The self-hosted compiler"), written in the
"! bootstrap subset (docs/bootstrap_subset.md). A function of the dump: the host reads the files and writes the Go.
CLASS zabap2g_compiler DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! One file of the dump: its name (objects.tsv, ...) and its text.
    TYPES ty_file TYPE zabap2g_dump=>ty_file.
    TYPES ty_files TYPE zabap2g_dump=>ty_files.

    "! Compiles one root of the dump into the Go source of cmd/&lt;root&gt;/main.go. Raises zabap2g_cx_compiler when
    "! the root is refused.
    CLASS-METHODS compile
      IMPORTING files     TYPE ty_files
                root      TYPE string
                cells     TYPE abap_bool
      RETURNING VALUE(go) TYPE string.

  PRIVATE SECTION.
    CLASS-METHODS find_object
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                type         TYPE string
                name         TYPE string
      RETURNING VALUE(found) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_compiler IMPLEMENTATION.
  METHOD compile.
    DATA dump TYPE zabap2g_dump=>ty_dump.
    DATA name TYPE string.
    DATA prog TYPE abap_bool.
    DATA clas TYPE abap_bool.

    dump = zabap2g_dump=>read( files ).
    name = to_upper( root ).
    prog = find_object( dump = dump type = `PROG` name = name ).
    clas = find_object( dump = dump type = `CLAS` name = name ).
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

  METHOD find_object.
    DATA object TYPE zabap2g_dump=>ty_object.

    found = abap_false.
    LOOP AT dump-objects INTO object.
      IF object-type = type AND object-name = name.
        found = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
