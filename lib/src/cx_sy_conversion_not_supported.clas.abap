CLASS cx_sy_conversion_not_supported DEFINITION PUBLIC INHERITING FROM cx_sy_conversion_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_not_supported IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `These types cannot be converted.`.
  ENDMETHOD.
ENDCLASS.
