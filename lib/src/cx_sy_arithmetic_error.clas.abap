CLASS cx_sy_arithmetic_error DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_arithmetic_error IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A calculation failed.`.
  ENDMETHOD.
ENDCLASS.
