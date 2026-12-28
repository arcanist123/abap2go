CLASS cx_sy_conversion_no_enum_value DEFINITION PUBLIC INHERITING FROM cx_sy_conversion_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_no_enum_value IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The value is not one of the enumerated type.`.
  ENDMETHOD.
ENDCLASS.
