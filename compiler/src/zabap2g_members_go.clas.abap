"! Writes the Go of LOOP AT GROUP, and of FOR over the members of a group, which is the same
"! statement with the option iteration: it changes no system field.
CLASS zabap2g_members_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  METHODS constructor IMPORTING i_code TYPE REF TO zabap2g_code.
  "! Writes the statement as a block.
  METHODS write
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
PRIVATE SECTION.
  "! The loop and the Go for its parts.
  TYPES BEGIN OF t_loop.
    TYPES statement    TYPE zabap2g_ir=>ty_statement.
    TYPES is_hashed    TYPE abap_bool.
    TYPES is_iteration TYPE abap_bool.
    "! The variable of the loop, which the names of all others begin with.
    TYPES name TYPE string.
    "! The table that the members are rows of.
    TYPES place TYPE string.
    "! The variable of INDEX INTO.
    TYPES index TYPE string.
  TYPES END OF t_loop.
  DATA rows_loop TYPE REF TO zabap2g_rows_loop_go.
  METHODS write_start
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_members_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_index IMPORTING i_loop TYPE zabap2g_members_go=>t_loop.
  METHODS write_behind IMPORTING i_loop TYPE zabap2g_members_go=>t_loop.
ENDCLASS.

CLASS zabap2g_members_go IMPLEMENTATION.
  METHOD constructor.
    me->rows_loop = NEW zabap2g_rows_loop_go( i_code ).
  ENDMETHOD.

  METHOD write.
    DATA(l_group) = i_statement-index.
    DATA(l_table_type) = i_ir-sources[ i_statement-variable ]-table.
    DATA(l_loop) = VALUE zabap2g_members_go=>t_loop( statement = i_statement ).
    l_loop-is_hashed = xsdbool( i_ir-tables[ l_table_type ]-kind = `hashed` ).
    l_loop-is_iteration = zabap2g_ir=>has_option(
      i_statement = i_statement
      i_option    = `iteration`
    ).
    " the number of the label that the loop gets
    l_loop-name = |l{ c_state-labels + 1 }|.
    l_loop-place = zabap2g_grouping_go=>table( i_ir = i_ir i_number = l_group ).
    IF l_loop-is_iteration = abap_true.
      zabap2g_rows_loop_go=>index_variable(
        EXPORTING
          i_ir        = i_ir
          i_statement = i_statement
        IMPORTING
          e_index = l_loop-index
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    me->write_start(
      EXPORTING
        i_ir   = i_ir
        i_loop = l_loop
      CHANGING
        c_state = c_state
    ).
    DATA(l_head) = |{ l_loop-name }.Next()|.
    IF i_statement-condition <> 0.
      DATA(l_match) = zabap2g_emit=>where_function(
        EXPORTING
          ir        = i_ir
          statement = i_statement
        CHANGING
          state = c_state
      ).
      l_head = |{ l_loop-place }.NextMember({ l_loop-name }, { l_match })|.
    ENDIF.
    me->write_index( l_loop ).
    DATA(l_lock) = zabap2g_grouping_go=>lock( i_ir = i_ir i_number = l_group ).
    DATA(l_owner) = zabap2g_grouping_go=>owner( i_ir = i_ir i_number = l_group ).
    DATA(l_row) = VALUE zabap2g_rows_loop_go=>t_row(
      place = l_loop-place
      at    = |{ l_loop-name }.Current|
      lock  = l_lock
      owner = l_owner
    ).
    me->rows_loop->write_row(
      EXPORTING
        i_ir        = i_ir
        i_statement = i_statement
        i_row       = l_row
      CHANGING
        c_state = c_state
    ).
    me->write_behind( l_loop ).
    CLEAR c_state-entry.
    IF l_loop-is_iteration = abap_false.
      c_state-entry-ender = |{ l_loop-name }Loop.End()|.
      c_state-entry-restore = |session.Sy.Tabix = { l_loop-name }Tabix|.
    ENDIF.
    me->rows_loop->write(
      EXPORTING
        i_ir   = i_ir
        i_head = l_head
        i_body = i_statement-body
      CHANGING
        c_state = c_state
    ).
  ENDMETHOD.

  METHOD write_start.
    DATA(l_name) = i_loop-name.
    DATA(l_group) = i_loop-statement-index.
    DATA(l_before) = me->rows_loop->before.
    IF i_loop-is_iteration = abap_false.
      l_before->add( |{ l_name }Tabix := session.Sy.Tabix| ).
    ENDIF.
    IF i_loop-statement-otherwise <> 0.
      DATA l_moves TYPE zabap2g_code=>t_lines.
      zabap2g_emit=>statement_conversions(
        EXPORTING
          ir   = i_ir
          list = i_loop-statement-otherwise
        CHANGING
          state = c_state
          lines = l_moves
      ).
      l_before->add_lines( l_moves ).
    ENDIF.
    IF i_ir-groupings[ l_group ]-shared = abap_true.
      l_before->add( |{ l_name } := g{ l_group }Members.Again()| ).
    ELSE.
      l_before->add( |{ l_name } := g{ l_group }.Members()| ).
    ENDIF.
    IF i_loop-index IS NOT INITIAL AND i_loop-is_hashed = abap_false.
      l_before->add( |{ l_name }At := int32(0)| ).
    ENDIF.
    IF i_loop-is_iteration = abap_false.
      " an exception that leaves the loop restores sy-tabix
      l_before->add( |{ l_name }Loop := session.StartGroups(nil)| ).
    ENDIF.
  ENDMETHOD.

  METHOD write_index.
    DATA(l_start) = me->rows_loop->start.
    IF i_loop-is_iteration = abap_false AND i_loop-is_hashed = abap_true.
      l_start->add( `session.Sy.Tabix = 0` ).
    ELSEIF i_loop-is_iteration = abap_false.
      l_start->add( |session.Sy.Tabix = { i_loop-name }.Current| ).
    ELSEIF i_loop-index IS NOT INITIAL AND i_loop-is_hashed = abap_true.
      l_start->add( |{ i_loop-index } = 0| ).
    ELSEIF i_loop-index IS NOT INITIAL.
      l_start->add( |{ i_loop-name }At = { i_loop-name }.Current| ).
      l_start->add( |{ i_loop-index } = { i_loop-name }At| ).
    ENDIF.
  ENDMETHOD.

  METHOD write_behind.
    DATA(l_name) = i_loop-name.
    DATA(l_after) = me->rows_loop->after.
    IF i_loop-is_iteration = abap_false.
      l_after->add( |{ l_name }Loop.End()| ).
      l_after->add( |session.Sy.Tabix = { l_name }Tabix| ).
      l_after->add( `session.Sy.Subrc = 0` ).
    ELSEIF i_loop-index IS NOT INITIAL AND i_loop-is_hashed = abap_false.
      l_after->open( |if { l_name }At > 0| ).
      l_after->add( |{ i_loop-index } = { l_name }At + 1| ).
      l_after->close( ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
