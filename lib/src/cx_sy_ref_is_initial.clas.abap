CLASS cx_sy_ref_is_initial DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_ref_is_initial IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A method is called with the initial reference.`.
  ENDMETHOD.
ENDCLASS.
