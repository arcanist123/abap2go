CLASS cx_sy_dyn_call_illegal_method DEFINITION PUBLIC INHERITING FROM cx_sy_dyn_call_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_dyn_call_illegal_method IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The method called is not implemented.`.
  ENDMETHOD.
ENDCLASS.
