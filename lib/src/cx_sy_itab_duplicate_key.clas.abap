CLASS cx_sy_itab_duplicate_key DEFINITION PUBLIC INHERITING FROM cx_sy_itab_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_itab_duplicate_key IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A row with the same key is in the table already.`.
  ENDMETHOD.
ENDCLASS.
