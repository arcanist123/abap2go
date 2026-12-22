"! A root the compiler refuses, or an internal error of the compiler. The host reports text and writes no Go.
CLASS zabap2g_cx_compiler DEFINITION PUBLIC INHERITING FROM cx_no_check CREATE PUBLIC.
  PUBLIC SECTION.
    DATA text TYPE string READ-ONLY.

    METHODS constructor
      IMPORTING text TYPE string.

  PRIVATE SECTION.
ENDCLASS.

CLASS zabap2g_cx_compiler IMPLEMENTATION.
  METHOD constructor.
    super->constructor( ).
    me->text = text.
  ENDMETHOD.
ENDCLASS.
