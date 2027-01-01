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
  "! Ends a block.
  METHODS close.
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

  METHOD close.
    me->indentation = substring( val = me->indentation off = 1 ).
    me->add( `}` ).
  ENDMETHOD.
ENDCLASS.
