"! Go that is written, line by line. Only this class knows about the indentation.
CLASS zabap2g_code DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  TYPES t_lines TYPE STANDARD TABLE OF string WITH EMPTY KEY.
  DATA lines TYPE zabap2g_code=>t_lines READ-ONLY.
  "! Adds a line at the current indentation.
  METHODS add IMPORTING i_line TYPE string.
  "! Adds lines that are indented among themselves.
  METHODS add_lines IMPORTING i_lines TYPE zabap2g_code=>t_lines.
  "! Begins a block: the line gets its brace. A block without a head is only for its variables.
  METHODS open IMPORTING i_head TYPE string DEFAULT ``.
  "! Ends the block of an if and begins that of its else.
  METHODS otherwise.
  "! Begins a branch of a switch, which is an open block: case and its value, or default. The line
  "! is at the indentation of the switch.
  METHODS add_case IMPORTING i_head TYPE string.
  "! Ends a block. What follows its brace on the line is given.
  METHODS close IMPORTING i_rest TYPE string DEFAULT ``.
PRIVATE SECTION.
  DATA indentation TYPE string.
ENDCLASS.

CLASS zabap2g_code IMPLEMENTATION.
  METHOD add.
    APPEND |{ me->indentation }{ i_line }| TO me->lines.
  ENDMETHOD.

  METHOD add_lines.
    LOOP AT i_lines INTO DATA(l_line).
      me->add( l_line ).
    ENDLOOP.
  ENDMETHOD.

  METHOD open.
    IF i_head IS INITIAL.
      me->add( `{` ).
    ELSE.
      me->add( |{ i_head } \{| ).
    ENDIF.
    me->indentation = |{ me->indentation }\t|.
  ENDMETHOD.

  METHOD otherwise.
    me->indentation = substring( val = me->indentation off = 1 ).
    me->open( `} else` ).
  ENDMETHOD.

  METHOD add_case.
    DATA(l_outer) = substring( val = me->indentation off = 1 ).
    APPEND |{ l_outer }{ i_head }:| TO me->lines.
  ENDMETHOD.

  METHOD close.
    me->indentation = substring( val = me->indentation off = 1 ).
    me->add( |\}{ i_rest }| ).
  ENDMETHOD.
ENDCLASS.
