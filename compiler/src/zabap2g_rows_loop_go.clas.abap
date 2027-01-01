"! The parts of the Go of a loop over rows: what stands in front of it, at the start of each pass
"! and behind it. They are written separately, as the body decides whether the loop gets a label.
CLASS zabap2g_rows_loop_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  "! The row of a pass: place is the table and at the position in it, lock that of the row, and
  "! owner the row of another table that the table is a component of.
  TYPES BEGIN OF t_row.
    TYPES place TYPE string.
    TYPES at    TYPE string.
    TYPES lock  TYPE string.
    TYPES owner TYPE string.
  TYPES END OF t_row.
  DATA before TYPE REF TO zabap2g_code READ-ONLY.
  DATA start  TYPE REF TO zabap2g_code READ-ONLY.
  DATA after  TYPE REF TO zabap2g_code READ-ONLY.
  METHODS constructor IMPORTING i_code TYPE REF TO zabap2g_code.
  "! The variable of INDEX INTO, empty where the statement has none.
  CLASS-METHODS index_variable
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    EXPORTING
      e_index TYPE string
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! Gives the row to the target of the statement at the start of a pass. e_reload are the lines
  "! that copy it into a work area of the row type.
  METHODS write_row
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_row       TYPE zabap2g_rows_loop_go=>t_row
    EXPORTING
      e_reload TYPE zabap2g_code=>t_lines
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! ELSE UNASSIGN: the field symbol is unassigned behind a loop, a Go variable, without any pass.
  METHODS write_unassign
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_loop      TYPE string.
  "! Writes the whole loop with the body, a list of statements. i_head is what stands behind for.
  METHODS write
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_head TYPE string
      i_body TYPE i
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
PRIVATE SECTION.
  DATA code TYPE REF TO zabap2g_code.
  "! The row is moved into a work area of another type.
  METHODS write_conversion
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_row       TYPE string
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! The field symbol or the reference points at the row.
  METHODS write_pointer
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_row       TYPE zabap2g_rows_loop_go=>t_row.
ENDCLASS.

CLASS zabap2g_rows_loop_go IMPLEMENTATION.
  METHOD constructor.
    me->code = i_code.
    me->before = NEW zabap2g_code( ).
    me->start = NEW zabap2g_code( ).
    me->after = NEW zabap2g_code( ).
  ENDMETHOD.

  METHOD index_variable.
    CLEAR e_index.
    DATA(l_next) = i_statement-arguments.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      IF l_argument-kind = `number`.
        e_index = zabap2g_emit=>operand_at(
          EXPORTING
            ir = i_ir
            id = l_argument-source
          CHANGING
            state = c_state
        ).
      ENDIF.
      l_next = l_argument-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD write_row.
    CLEAR e_reload.
    DATA(l_row) = |{ i_row-place }.At(int({ i_row-at }))|.
    IF i_statement-value <> 0.
      me->write_conversion(
        EXPORTING
          i_ir        = i_ir
          i_statement = i_statement
          i_row       = l_row
        CHANGING
          c_state = c_state
      ).
    ELSEIF zabap2g_ir=>has_option( i_statement = i_statement i_option = `assigning` ) = abap_true.
      me->write_pointer( i_ir = i_ir i_statement = i_statement i_row = i_row ).
    ELSEIF i_statement-target <> 0.
      DATA(l_assignment) = zabap2g_emit=>row_assignment(
        EXPORTING
          ir     = i_ir
          table  = i_ir-sources[ i_statement-variable ]-table
          target = i_statement-target
          row    = l_row
        CHANGING
          state = c_state
      ).
      APPEND l_assignment TO e_reload.
      IF i_ir-sources[ i_statement-target ]-write = abap_true.
        " the work area is a row of a table with secondary keys
        zabap2g_emit=>written_line(
          EXPORTING
            ir     = i_ir
            source = i_statement-target
          CHANGING
            lines = e_reload
        ).
      ENDIF.
      me->start->add_lines( e_reload ).
    ENDIF.
  ENDMETHOD.

  METHOD write_conversion.
    " the exceptions of a conversion end the program
    DATA(l_name) = zabap2g_emit=>go_name( i_ir-sources[ i_statement-value ] ).
    DATA l_moves TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>statement_conversions(
      EXPORTING
        ir   = i_ir
        list = i_statement-expression
      CHANGING
        state = c_state
        lines = l_moves
    ).
    me->start->add( |{ l_name } := { i_row }| ).
    me->start->add_lines( l_moves ).
  ENDMETHOD.

  METHOD write_pointer.
    DATA(l_name) = zabap2g_emit=>pointer_name( i_ir-sources[ i_statement-target ] ).
    DATA(l_reference) = zabap2g_emit=>row_reference(
      ir     = i_ir
      table  = i_statement-variable
      place  = i_row-place
      target = i_statement-target
      fn     = `RefRow`
      at     = i_row-at
      lock   = i_row-lock
      owner  = i_row-owner
    ).
    me->start->add( |{ l_name } = { l_reference }| ).
  ENDMETHOD.

  METHOD write_unassign.
    IF zabap2g_ir=>has_option( i_statement = i_statement i_option = `unassign` ) = abap_false.
      RETURN.
    ENDIF.
    DATA(l_symbol) = i_ir-sources[ i_statement-target ].
    DATA(l_name) = zabap2g_emit=>symbol_name( l_symbol ).
    DATA(l_type) = zabap2g_emit=>go_type( l_symbol ).
    me->after->open( |if { i_loop }.Subrc() != 0| ).
    me->after->add( |{ l_name } = abap.RefOf[{ l_type }]\{\}| ).
    me->after->close( ).
  ENDMETHOD.

  METHOD write.
    DATA l_lines TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>loop(
      EXPORTING
        ir         = i_ir
        head       = i_head
        before     = me->before->lines
        start      = me->start->lines
        after      = me->after->lines
        sets_index = abap_false
        body       = i_body
      CHANGING
        state = c_state
        lines = l_lines
    ).
    me->code->add_lines( l_lines ).
  ENDMETHOD.
ENDCLASS.
