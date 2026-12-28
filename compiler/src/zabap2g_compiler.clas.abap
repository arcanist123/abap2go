"! The compiler from the dump to Go (docs/compiler_roadmap.md, "The self-hosted compiler"), written in the
"! bootstrap subset (docs/bootstrap_subset.md). A function of the dump: the host reads the files and writes the Go.
CLASS zabap2g_compiler DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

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
    "! The row of the object in objects.tsv, 0 for none.
    CLASS-METHODS find_object
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                type      TYPE string
                name      TYPE string
      RETURNING VALUE(id) TYPE i.
ENDCLASS.

CLASS zabap2g_compiler IMPLEMENTATION.
  METHOD compile.
    DATA dump TYPE zabap2g_dump=>ty_dump.
    DATA name TYPE string.
    DATA prog TYPE i.
    DATA clas TYPE i.
    DATA ir TYPE zabap2g_ir=>ty_ir.
    DATA class TYPE zabap2g_dump=>ty_class_super.
    DATA exception TYPE zabap2g_ir=>ty_exception_class.

    dump = zabap2g_dump=>read( files ).
    zabap2g_lower=>casts( CHANGING dump = dump ).
    zabap2g_lower=>interfaces( CHANGING dump = dump ).
    zabap2g_lower=>class_supers( CHANGING dump = dump ).
    zabap2g_lower=>own_functions( CHANGING dump = dump ).
    zabap2g_lower=>static_attributes( CHANGING dump = dump ).
    zabap2g_lower=>object_types( CHANGING dump = dump ).
    name = to_upper( root ).
    prog = find_object( dump = dump type = `PROG` name = name ).
    clas = find_object( dump = dump type = `CLAS` name = name ).
    IF prog <> 0 AND clas <> 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { name }: both a program and a class have this name|.
    ENDIF.
    IF prog = 0 AND clas = 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { name }: no program or class of that name in the packages|.
    ENDIF.
    IF clas <> 0.
      ir = zabap2g_lower=>classrun( dump = dump object = clas ).
    ELSE.
      ir = zabap2g_lower=>report( dump = dump object = prog ).
    ENDIF.
    LOOP AT dump-class_supers INTO class WHERE exception = abap_true.
      exception-key = class-key.
      exception-super = class-super.
      APPEND exception TO ir-exception_classes.
    ENDLOOP.
    go = zabap2g_emit=>go( ir = ir cells = cells ).
  ENDMETHOD.

  METHOD find_object.
    DATA object TYPE zabap2g_dump=>ty_object.
    DATA index TYPE i.

    id = 0.
    LOOP AT dump-objects INTO object.
      index = index + 1.
      IF object-type = type AND object-name = name.
        id = index.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
