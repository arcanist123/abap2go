CLASS cx_sy_arithmetic_overflow DEFINITION PUBLIC INHERITING FROM cx_sy_arithmetic_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_arithmetic_overflow IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The result of a calculation is too large.`.
  ENDMETHOD.
ENDCLASS.
