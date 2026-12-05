"! The IR of the compiler written in ABAP (src/ir.ts in the TypeScript compiler), as flat tables whose rows link by
"! id, the id of a row being its index (docs/bootstrap_subset.md, "Trees as flat tables"). A link to no row is 0.
CLASS zabap2g_ir DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_ids TYPE STANDARD TABLE OF i WITH EMPTY KEY.

    "! An operand. kind: literal, variable, system_field (sy-index) or substring. type: the kind of its ABAP type
    "! (c, string, i, p, ...), as types.tsv names it; length: that of a c, n, x or p, 0 for the others; decimals:
    "! those of a p. value: the characters of a text literal, the decimal digits of an integer, with its sign.
    "! empty: the text field literal '', which holds one blank. name: a variable's ABAP name, lower case.
    "! A substring is the subfield base+offset(sub_length) of a variable of type c, n, d, t, string, x or xstring
    "! (IRSubstring in src/ir.ts): base the variable, offset and sub_length an i literal or a variable, 0 when not
    "! given. Its type is that of the subfield, with the length known at build time: the length of base when it is
    "! not; the runtime gives the real one (abap.Substring), which also checks the bounds.
    TYPES BEGIN OF ty_source.
      TYPES kind TYPE string.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES value TYPE string.
      TYPES empty TYPE abap_bool.
      TYPES name TYPE string.
      TYPES base TYPE i.
      TYPES offset TYPE i.
      TYPES sub_length TYPE i.
    TYPES END OF ty_source.
    TYPES ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY.

    "! A statement of a list. next: the next statement of the list, 0 for the last. kind:
    "! - list_write: WRITE [/] of value, a text literal or a string variable, onto the basic list; new_line for /.
    "! - data: DATA variable [VALUE value]; value 0 for the initial value. The variable exists from the start.
    "! - move: variable = value, value converted to the type of variable (docs/spec/conversion.md); variable is a
    "!   variable or a substring.
    TYPES BEGIN OF ty_statement.
      TYPES kind TYPE string.
      TYPES next TYPE i.
      TYPES new_line TYPE abap_bool.
      TYPES value TYPE i.
      TYPES variable TYPE i.
    TYPES END OF ty_statement.
    TYPES ty_statements TYPE STANDARD TABLE OF ty_statement WITH EMPTY KEY.

    "! A list of statements, by its first and last statement, 0 for an empty list.
    TYPES BEGIN OF ty_list.
      TYPES first TYPE i.
      TYPES last TYPE i.
    TYPES END OF ty_list.
    TYPES ty_lists TYPE STANDARD TABLE OF ty_list WITH EMPTY KEY.

    "! One root. kind: report. name: upper case. line_size: LINE-SIZE of REPORT, 0 when not given. blocks: the lists
    "! of the START-OF-SELECTION blocks in the order they run, the first one holding the statements before any event
    "! keyword.
    TYPES BEGIN OF ty_ir.
      TYPES kind TYPE string.
      TYPES name TYPE string.
      TYPES line_size TYPE i.
      TYPES blocks TYPE ty_ids.
      TYPES lists TYPE ty_lists.
      TYPES statements TYPE ty_statements.
      TYPES sources TYPE ty_sources.
    TYPES END OF ty_ir.

    "! A new empty list.
    CLASS-METHODS new_list
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Appends a statement to the end of a list.
    CLASS-METHODS append_statement
      IMPORTING list      TYPE i
                statement TYPE ty_statement
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    CLASS-METHODS add_source
      IMPORTING source    TYPE ty_source
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

  PRIVATE SECTION.
ENDCLASS.

CLASS zabap2g_ir IMPLEMENTATION.
  METHOD new_list.
    DATA list TYPE ty_list.

    APPEND list TO ir-lists.
    id = lines( ir-lists ).
  ENDMETHOD.

  METHOD append_statement.
    DATA row TYPE ty_statement.
    DATA entry TYPE ty_list.
    DATA before TYPE ty_statement.

    row = statement.
    row-next = 0.
    APPEND row TO ir-statements.
    id = lines( ir-statements ).
    READ TABLE ir-lists INTO entry INDEX list.
    IF entry-last = 0.
      entry-first = id.
    ELSE.
      READ TABLE ir-statements INTO before INDEX entry-last.
      before-next = id.
      MODIFY ir-statements FROM before INDEX entry-last.
    ENDIF.
    entry-last = id.
    MODIFY ir-lists FROM entry INDEX list.
  ENDMETHOD.

  METHOD add_source.
    APPEND source TO ir-sources.
    id = lines( ir-sources ).
  ENDMETHOD.
ENDCLASS.
