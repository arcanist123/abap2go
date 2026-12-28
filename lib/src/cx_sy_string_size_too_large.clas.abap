CLASS cx_sy_string_size_too_large DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_string_size_too_large IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The string would be too long.`.
  ENDMETHOD.
ENDCLASS.
