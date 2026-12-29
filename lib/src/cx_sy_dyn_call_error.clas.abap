CLASS cx_sy_dyn_call_error DEFINITION PUBLIC INHERITING FROM cx_dynamic_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA classname TYPE string READ-ONLY.
    DATA methodname TYPE string READ-ONLY.
    METHODS constructor
      IMPORTING previous   LIKE previous OPTIONAL
                classname  TYPE string OPTIONAL
                methodname TYPE string OPTIONAL.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_dyn_call_error IMPLEMENTATION.
  METHOD constructor.
    super->constructor( previous = previous ).
    me->classname = classname.
    me->methodname = methodname.
  ENDMETHOD.
  METHOD if_message~get_text.
    result = `A dynamic call failed.`.
  ENDMETHOD.
ENDCLASS.
