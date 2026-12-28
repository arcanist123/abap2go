CLASS cx_sy_conversion_codepage_ex DEFINITION PUBLIC INHERITING FROM cx_sy_conversion_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_codepage_ex IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A text cannot be converted between code pages.`.
  ENDMETHOD.
ENDCLASS.
