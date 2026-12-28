CLASS cx_sy_strg_format DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_strg_format IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A formatting option does not fit the value.`.
  ENDMETHOD.
ENDCLASS.
