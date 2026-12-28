CLASS cx_sy_unsupported_function DEFINITION PUBLIC INHERITING FROM cx_sy_arithmetic_error FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_unsupported_function IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The function is not supported for this value.`.
  ENDMETHOD.
ENDCLASS.
