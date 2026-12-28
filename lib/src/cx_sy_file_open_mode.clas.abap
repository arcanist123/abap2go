CLASS cx_sy_file_open_mode DEFINITION PUBLIC INHERITING FROM cx_sy_file_access_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_file_open_mode IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The file is not open in the mode that the statement needs.`.
  ENDMETHOD.
ENDCLASS.
