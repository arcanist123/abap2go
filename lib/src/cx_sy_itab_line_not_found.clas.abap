CLASS cx_sy_itab_line_not_found DEFINITION PUBLIC INHERITING FROM cx_sy_itab_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_itab_line_not_found IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The internal table has no such row.`.
  ENDMETHOD.
ENDCLASS.
