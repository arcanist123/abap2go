CLASS cx_sy_dyn_call_parameter_error DEFINITION PUBLIC INHERITING FROM cx_sy_dyn_call_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_dyn_call_parameter_error IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A parameter of the call is wrong.`.
  ENDMETHOD.
ENDCLASS.
