"! Writes the Go of a loop over groups, that of LOOP AT with GROUP BY and of FOR GROUPS. The latter
"! has the option iteration: the system fields stay, but for sy-subrc behind groups that have their
"! members.
CLASS zabap2g_group_loop_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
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
    TYPES statement TYPE zabap2g_ir=>ty_statement.
    TYPES grouping  TYPE zabap2g_ir=>ty_grouping.
    "! The statement that reads the rows.
    TYPES rows         TYPE zabap2g_ir=>ty_statement.
    TYPES is_hashed    TYPE abap_bool.
    TYPES is_iteration TYPE abap_bool.
    "! The variable of the groups, which the names of all others begin with.
    TYPES name TYPE string.
    "! The table.
    TYPES place TYPE string.
    "! The type of the key.
    TYPES type TYPE string.
    "! The variable of INDEX INTO.
    TYPES index TYPE string.
  TYPES END OF t_loop.
  DATA rows_loop TYPE REF TO zabap2g_rows_loop_go.
  "! The table stays the same to the end of the loop, whatever the body makes of a field symbol or a
  "! reference to it, and so does what the pointers to its rows need.
  METHODS write_table
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! Gives a variable its value, one that is declared in front of the procedure where it is shared.
  METHODS write_variable
    IMPORTING
      i_loop  TYPE zabap2g_group_loop_go=>t_loop
      i_name  TYPE string
      i_value TYPE string.
  "! Reads the rows into the groups.
  METHODS write_groups
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_order
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop.
  "! The function that sets GROUP SIZE and GROUP INDEX in a key, nil where there is none of them.
  CLASS-METHODS count_function
    IMPORTING
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    RETURNING
      VALUE(r_result) TYPE string.
  METHODS write_start
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! The function that runs as the loop ends, also by an exception that the procedure catches: the
  "! target of the group loses what it holds.
  METHODS write_leave
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_pass
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! Without a target of the group, that of the rows has the first member.
  METHODS write_first_member
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_key
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_index
    IMPORTING
      i_loop  TYPE zabap2g_group_loop_go=>t_loop
      i_index TYPE string.
  METHODS write_behind
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_group_loop_go=>t_loop.
  CLASS-METHODS block
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_list TYPE i
      i_code TYPE REF TO zabap2g_code
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
ENDCLASS.

CLASS zabap2g_group_loop_go IMPLEMENTATION.
  METHOD constructor.
    me->rows_loop = NEW zabap2g_rows_loop_go( i_code ).
  ENDMETHOD.

  METHOD write.
    DATA(l_number) = i_statement-index.
    DATA(l_loop) = VALUE zabap2g_group_loop_go=>t_loop( statement = i_statement ).
    l_loop-grouping = i_ir-groupings[ l_number ].
    l_loop-rows = i_ir-statements[ l_loop-grouping-rows ].
    DATA(l_table_type) = i_ir-sources[ l_loop-grouping-table ]-table.
    l_loop-is_hashed = xsdbool( i_ir-tables[ l_table_type ]-kind = `hashed` ).
    l_loop-is_iteration = zabap2g_ir=>has_option(
      i_statement = i_statement
      i_option    = `iteration`
    ).
    l_loop-name = |g{ l_number }|.
    l_loop-place = zabap2g_grouping_go=>table( i_ir = i_ir i_number = l_number ).
    l_loop-type = zabap2g_emit=>go_type( i_ir-sources[ l_loop-grouping-key ] ).
    IF l_loop-is_iteration = abap_true.
      zabap2g_rows_loop_go=>index_variable(
        EXPORTING
          i_ir        = i_ir
          i_statement = l_loop-rows
        IMPORTING
          e_index = l_loop-index
        CHANGING
          c_state = c_state
      ).
    ELSE.
      me->rows_loop->before->add( |{ l_loop-name }Tabix := session.Sy.Tabix| ).
    ENDIF.
    IF l_loop-grouping-outer = 0.
      me->write_table(
        EXPORTING
          i_ir   = i_ir
          i_loop = l_loop
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    me->write_groups(
      EXPORTING
        i_ir   = i_ir
        i_loop = l_loop
      CHANGING
        c_state = c_state
    ).
    me->write_order( i_ir = i_ir i_loop = l_loop ).
    me->write_start(
      EXPORTING
        i_ir   = i_ir
        i_loop = l_loop
      CHANGING
        c_state = c_state
    ).
    me->write_pass(
      EXPORTING
        i_ir   = i_ir
        i_loop = l_loop
      CHANGING
        c_state = c_state
    ).
    me->write_behind( i_ir = i_ir i_loop = l_loop ).
    " a RETURN leaves the target of the group as it is
    c_state-entry = VALUE #( ender = |{ l_loop-name }Loop.Return()| ).
    IF l_loop-is_iteration = abap_false.
      c_state-entry-restore = |session.Sy.Tabix = { l_loop-name }Tabix|.
    ENDIF.
    me->rows_loop->write(
      EXPORTING
        i_ir   = i_ir
        i_head = |{ l_loop-name }.Next()|
        i_body = i_statement-body
      CHANGING
        c_state = c_state
    ).
  ENDMETHOD.

  METHOD write_table.
    DATA(l_grouping) = i_loop-grouping.
    DATA(l_table) = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = l_grouping-table
      CHANGING
        state = c_state
    ).
    me->write_variable( i_loop = i_loop i_name = i_loop-place i_value = l_table ).
    DATA(l_lock) = zabap2g_grouping_go=>table_lock( i_ir = i_ir i_grouping = l_grouping ).
    IF zabap2g_grouping_go=>is_kept( l_lock ) = abap_true.
      me->write_variable(
        i_loop  = i_loop
        i_name  = |{ i_loop-name }Lock|
        i_value = l_lock
      ).
      me->rows_loop->before->add( |_ = { i_loop-name }Lock| ).
    ENDIF.
    DATA(l_owner) = zabap2g_emit=>row_owner( ir = i_ir table = l_grouping-table ).
    IF zabap2g_grouping_go=>is_kept( l_owner ) = abap_true.
      me->write_variable(
        i_loop  = i_loop
        i_name  = |{ i_loop-name }Owner|
        i_value = l_owner
      ).
      me->rows_loop->before->add( |_ = { i_loop-name }Owner| ).
    ENDIF.
  ENDMETHOD.

  METHOD write_variable.
    DATA(l_operator) = COND string( WHEN i_loop-grouping-shared = abap_true THEN `=` ELSE `:=` ).
    me->rows_loop->before->add( |{ i_name } { l_operator } { i_value }| ).
  ENDMETHOD.

  METHOD write_groups.
    DATA(l_value) = zabap2g_emit=>key_value(
      ir    = i_ir
      table = i_loop-grouping-keys
      type  = i_loop-type
    ).
    DATA(l_members) = zabap2g_emit=>go_bool( i_loop-grouping-members ).
    DATA(l_before) = me->rows_loop->before.
    l_before->add(
      |{ i_loop-name } := abap.NewGroups({ l_value }, { l_members })|
    ).
    DATA(l_outer) = c_state-grouping.
    c_state-grouping = i_loop-statement-index.
    zabap2g_group_loop_go=>block(
      EXPORTING
        i_ir   = i_ir
        i_list = i_loop-statement-otherwise
        i_code = l_before
      CHANGING
        c_state = c_state
    ).
    c_state-grouping = l_outer.
  ENDMETHOD.

  METHOD write_order.
    DATA(l_grouping) = i_loop-grouping.
    DATA(l_type) = i_loop-type.
    DATA(l_keys) = l_grouping-keys.
    DATA(l_set) = zabap2g_group_loop_go=>count_function( i_loop ).
    DATA(l_descending) = COND string(
      WHEN l_grouping-order = `descending` THEN `true`
      ELSE `false`
    ).
    DATA(l_order) = `nil`.
    IF l_grouping-text = abap_true.
      " AS TEXT: by the sort keys of the texts in the key, if there are any
      l_order = zabap2g_emit=>text_key_order( ir = i_ir table = l_keys type = l_type ).
    ENDIF.
    IF l_order <> `nil`.
      me->rows_loop->before->add(
        |abap.FinishText({ i_loop-name }, { l_set }, { l_order }, { l_descending })|
      ).
      RETURN.
    ENDIF.
    IF l_grouping-order IS NOT INITIAL.
      l_order = zabap2g_emit=>key_order( ir = i_ir table = l_keys type = l_type ).
    ENDIF.
    me->rows_loop->before->add(
      |{ i_loop-name }.Finish({ l_set }, { l_order }, { l_descending })|
    ).
  ENDMETHOD.

  METHOD count_function.
    DATA(l_size) = i_loop-grouping-size.
    DATA(l_index) = i_loop-grouping-index.
    IF l_size IS INITIAL AND l_index IS INITIAL.
      r_result = `nil`.
      RETURN.
    ENDIF.
    r_result = |func(k *{ i_loop-type }, size, number int32) \{ |.
    IF l_size IS NOT INITIAL.
      r_result = |{ r_result }{ zabap2g_emit=>key_access( row = `k` path = l_size ) } = size; |.
    ENDIF.
    IF l_index IS NOT INITIAL.
      r_result = |{ r_result }{ zabap2g_emit=>key_access( row = `k` path = l_index ) } = number; |.
    ENDIF.
    r_result = |{ r_result }\}|.
  ENDMETHOD.

  METHOD write_start.
    DATA(l_name) = i_loop-name.
    DATA(l_grouping) = i_loop-grouping.
    DATA(l_before) = me->rows_loop->before.
    DATA(l_leave) = `nil`.
    IF l_grouping-leave <> 0.
      me->write_leave(
        EXPORTING
          i_ir   = i_ir
          i_loop = i_loop
        CHANGING
          c_state = c_state
      ).
      l_leave = |{ l_name }Leave|.
    ENDIF.
    IF l_grouping-members = abap_true AND l_grouping-outer = 0.
      l_before->add(
        |{ l_name }Loop := { i_loop-place }.StartGroups(&session.Session, { l_leave })|
      ).
    ELSE.
      " the loop around the members of another group has the table locked
      l_before->add( |{ l_name }Loop := session.StartGroups({ l_leave })| ).
    ENDIF.
    IF l_grouping-target <> 0.
      zabap2g_group_loop_go=>block(
        EXPORTING
          i_ir   = i_ir
          i_list = l_grouping-start
          i_code = l_before
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    IF i_loop-is_iteration = abap_false.
      l_before->add( `session.Sy.Subrc = 0` ).
    ENDIF.
  ENDMETHOD.

  METHOD write_leave.
    c_state-group_targets = abap_true.
    DATA(l_before) = me->rows_loop->before.
    l_before->open( |{ i_loop-name }Leave := func()| ).
    zabap2g_group_loop_go=>block(
      EXPORTING
        i_ir   = i_ir
        i_list = i_loop-grouping-leave
        i_code = l_before
      CHANGING
        c_state = c_state
    ).
    l_before->close( ).
  ENDMETHOD.

  METHOD write_pass.
    IF i_loop-grouping-shared = abap_true.
      me->rows_loop->start->add( |{ i_loop-name }Members = { i_loop-name }.Members()| ).
    ENDIF.
    IF i_loop-grouping-target = 0.
      me->write_first_member(
        EXPORTING
          i_ir   = i_ir
          i_loop = i_loop
        CHANGING
          c_state = c_state
      ).
    ELSE.
      me->write_index( i_loop = i_loop i_index = |{ i_loop-name }.Pass()| ).
      me->write_key(
        EXPORTING
          i_ir   = i_ir
          i_loop = i_loop
        CHANGING
          c_state = c_state
      ).
    ENDIF.
  ENDMETHOD.

  METHOD write_first_member.
    DATA(l_number) = i_loop-statement-index.
    DATA(l_lock) = zabap2g_grouping_go=>lock( i_ir = i_ir i_number = l_number ).
    DATA(l_owner) = zabap2g_grouping_go=>owner( i_ir = i_ir i_number = l_number ).
    DATA(l_row) = VALUE zabap2g_rows_loop_go=>t_row(
      place = i_loop-place
      at    = |{ i_loop-name }.First()|
      lock  = l_lock
      owner = l_owner
    ).
    " a hashed table has no line numbers
    DATA(l_index) = COND string( WHEN i_loop-is_hashed = abap_true THEN `0` ELSE l_row-at ).
    me->write_index( i_loop = i_loop i_index = l_index ).
    me->rows_loop->write_row(
      EXPORTING
        i_ir        = i_ir
        i_statement = i_loop-rows
        i_row       = l_row
      CHANGING
        c_state = c_state
    ).
  ENDMETHOD.

  METHOD write_key.
    DATA(l_start) = me->rows_loop->start.
    DATA(l_target) = i_ir-sources[ i_loop-grouping-target ].
    IF i_loop-grouping-assigning = abap_true.
      DATA(l_reference) = |abap.RefOf[{ i_loop-type }]\{P: { i_loop-name }.Key(), |
        && |Row: { i_loop-name }Loop, Lock: abap.Constant\}|.
      DATA(l_pointed) = zabap2g_emit=>pointer_target( ir = i_ir target = l_target ).
      DATA(l_pointed_type) = zabap2g_emit=>go_type( l_pointed ).
      IF l_pointed_type <> i_loop-type.
        l_reference = |abap.Retype[{ l_pointed_type }]({ l_reference })|.
      ENDIF.
      l_start->add(
        |{ zabap2g_emit=>pointer_name( l_target ) } = { l_reference }|
      ).
      RETURN.
    ENDIF.
    DATA(l_key) = zabap2g_emit=>go_name( i_ir-sources[ i_loop-grouping-key ] ).
    l_start->add( |{ l_key } = *{ i_loop-name }.Key()| ).
    DATA l_moves TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>statement_conversions(
      EXPORTING
        ir   = i_ir
        list = i_loop-grouping-moves
      CHANGING
        state = c_state
        lines = l_moves
    ).
    l_start->add_lines( l_moves ).
  ENDMETHOD.

  METHOD write_index.
    IF i_loop-is_iteration = abap_false.
      me->rows_loop->start->add( |session.Sy.Tabix = { i_index }| ).
    ELSEIF i_loop-index IS NOT INITIAL.
      me->rows_loop->start->add( |{ i_loop-index } = { i_index }| ).
    ENDIF.
  ENDMETHOD.

  METHOD write_behind.
    DATA(l_name) = i_loop-name.
    DATA(l_after) = me->rows_loop->after.
    l_after->add( |{ l_name }Loop.End()| ).
    IF i_loop-is_iteration = abap_false.
      l_after->add( |session.Sy.Tabix = { l_name }Tabix| ).
      l_after->add( |session.Sy.Subrc = { l_name }.Subrc()| ).
      me->rows_loop->write_unassign( i_ir = i_ir i_statement = i_loop-rows i_loop = l_name ).
    ELSEIF i_loop-grouping-members = abap_true.
      l_after->open( |if { l_name }.Subrc() == 0| ).
      l_after->add( `session.Sy.Subrc = 0` ).
      l_after->close( ).
    ENDIF.
  ENDMETHOD.

  METHOD block.
    DATA l_lines TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>block(
      EXPORTING
        ir   = i_ir
        list = i_list
      CHANGING
        state = c_state
        lines = l_lines
    ).
    i_code->add_lines( l_lines ).
  ENDMETHOD.
ENDCLASS.
