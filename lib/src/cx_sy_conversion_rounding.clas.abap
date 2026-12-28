CLASS cx_sy_conversion_rounding DEFINITION PUBLIC INHERITING FROM cx_sy_conversion_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_rounding IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The value cannot be converted without rounding.`.
  ENDMETHOD.
ENDCLASS.
