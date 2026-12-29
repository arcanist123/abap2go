CLASS cx_sy_no_handler DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA classname TYPE string.
    METHODS constructor
      IMPORTING previous  LIKE previous OPTIONAL
                classname TYPE string OPTIONAL.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_no_handler IMPLEMENTATION.
  METHOD constructor.
    super->constructor( previous = previous ).
    me->classname = classname.
  ENDMETHOD.
  METHOD if_message~get_text.
    result = `A procedure does not declare the exception that leaves it.`.
  ENDMETHOD.
ENDCLASS.
