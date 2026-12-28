CLASS cx_sy_move_cast_error DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA source_typename TYPE string READ-ONLY.
    DATA target_typename TYPE string READ-ONLY.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_move_cast_error IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `The object is not one of the class that the target needs.`.
  ENDMETHOD.
ENDCLASS.
