CLASS cx_sy_conversion_error DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_error IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A value cannot be converted.`.
  ENDMETHOD.
ENDCLASS.
