CLASS cx_sy_file_io DEFINITION PUBLIC INHERITING FROM cx_sy_file_access_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_file_io IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `Reading or writing a file failed.`.
  ENDMETHOD.
ENDCLASS.
