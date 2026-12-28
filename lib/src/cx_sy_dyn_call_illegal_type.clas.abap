CLASS cx_sy_dyn_call_illegal_type DEFINITION PUBLIC INHERITING FROM cx_sy_dyn_call_parameter_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_dyn_call_illegal_type IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A parameter of the call has the wrong type.`.
  ENDMETHOD.
ENDCLASS.
