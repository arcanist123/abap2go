CLASS cx_sy_strg_par_val DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_strg_par_val IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A parameter of a string function has an invalid value.`.
  ENDMETHOD.
ENDCLASS.
