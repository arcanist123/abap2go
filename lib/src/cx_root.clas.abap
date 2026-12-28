CLASS cx_root DEFINITION PUBLIC ABSTRACT CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_message.
    ALIASES get_text FOR if_message~get_text.
    DATA previous TYPE REF TO cx_root READ-ONLY.
    DATA is_resumable TYPE abap_bool READ-ONLY.
    METHODS constructor
      IMPORTING previous LIKE previous OPTIONAL.
ENDCLASS.

CLASS cx_root IMPLEMENTATION.
  METHOD constructor.
    me->previous = previous.
  ENDMETHOD.
  METHOD if_message~get_text.
    result = `An exception was raised.`.
  ENDMETHOD.
ENDCLASS.
