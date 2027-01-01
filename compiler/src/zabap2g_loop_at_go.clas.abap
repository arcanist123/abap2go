"! Writes the Go of LOOP AT, and of FOR over a table, which is the same statement with the option
"! iteration: it changes no system field.
CLASS zabap2g_loop_at_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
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
    TYPES table_type   TYPE i.
    TYPES table        TYPE zabap2g_ir=>ty_table.
    TYPES is_iteration TYPE abap_bool.
    "! It reads the rows of a loop over groups.
    TYPES is_grouping  TYPE abap_bool.
    TYPES is_assigning TYPE abap_bool.
    "! The variable of the abap.TabLoop, which the names of all others begin with.
    TYPES name TYPE string.
    "! The table.
    TYPES place TYPE string.
    "! Two arguments each: the value, and whether there is one.
    TYPES from TYPE string.
    TYPES to   TYPE string.
    TYPES step TYPE string.
    "! The operand of TO, a source, 0 for none.
    TYPES to_source TYPE i.
    "! The condition of WHERE as a function.
    TYPES match TYPE string.
    "! The variable of INDEX INTO.
    TYPES index TYPE string.
    "! Where WHERE gives a key: the variable that points at the row with its values, and the
    "! components.
    TYPES key        TYPE string.
    TYPES components TYPE zabap2g_code=>t_lines.
  TYPES END OF t_loop.
  DATA rows_loop TYPE REF TO zabap2g_rows_loop_go.
  CLASS-METHODS parse
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_state     TYPE zabap2g_emit=>ty_state
    RETURNING
      VALUE(r_result) TYPE zabap2g_loop_at_go=>t_loop.
  METHODS write_table
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_loop  TYPE zabap2g_loop_at_go=>t_loop
      c_state TYPE zabap2g_emit=>ty_state.
  "! Whether what leads to the table can lead elsewhere, or to nothing, in the next pass.
  CLASS-METHODS can_change
    IMPORTING
      i_table TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  METHODS write_operand
    IMPORTING
      i_ir       TYPE zabap2g_ir=>ty_ir
      i_argument TYPE zabap2g_ir=>ty_argument
    CHANGING
      c_loop  TYPE zabap2g_loop_at_go=>t_loop
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_start
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_loop  TYPE zabap2g_loop_at_go=>t_loop
      c_state TYPE zabap2g_emit=>ty_state.
  "! TO is read before every pass: a data object as it is, and a calculation or a conversion in a
  "! function. FOR reads it once.
  METHODS write_end
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_loop  TYPE zabap2g_loop_at_go=>t_loop
      c_state TYPE zabap2g_emit=>ty_state.
  "! The call that goes to the next row, which says whether there is one.
  CLASS-METHODS next_call
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_loop_at_go=>t_loop
    RETURNING
      VALUE(r_result) TYPE string.
  METHODS write_pass
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_loop_at_go=>t_loop
    EXPORTING
      e_reload TYPE zabap2g_code=>t_lines
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! The row of a pass. What a pointer to it needs is taken once, as the body can point what leads
  "! to the table elsewhere.
  METHODS write_kept
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_loop_at_go=>t_loop
    EXPORTING
      e_row TYPE zabap2g_rows_loop_go=>t_row.
  METHODS write_behind
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_loop_at_go=>t_loop.
ENDCLASS.

CLASS zabap2g_loop_at_go IMPLEMENTATION.
  METHOD constructor.
    me->rows_loop = NEW zabap2g_rows_loop_go( i_code ).
  ENDMETHOD.

  METHOD write.
    DATA(l_loop) = zabap2g_loop_at_go=>parse(
      i_ir        = i_ir
      i_statement = i_statement
      i_state     = c_state
    ).
    me->write_table(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_loop  = l_loop
        c_state = c_state
    ).
    DATA(l_next) = i_statement-arguments.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      me->write_operand(
        EXPORTING
          i_ir       = i_ir
          i_argument = l_argument
        CHANGING
          c_loop  = l_loop
          c_state = c_state
      ).
      l_next = l_argument-next.
    ENDWHILE.
    me->write_start(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_loop  = l_loop
        c_state = c_state
    ).
    me->write_end(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_loop  = l_loop
        c_state = c_state
    ).
    me->write_pass(
      EXPORTING
        i_ir   = i_ir
        i_loop = l_loop
      IMPORTING
        e_reload = DATA(l_reload)
      CHANGING
        c_state = c_state
    ).
    me->write_behind( i_ir = i_ir i_loop = l_loop ).
    c_state-entry = VALUE #(
      at       = i_statement-index
      name     = l_loop-name
      table    = l_loop-place
      table_id = l_loop-table_type
      reload   = l_reload
      ender    = |{ l_loop-place }.EndLoop({ l_loop-name })|
    ).
    IF l_reload IS NOT INITIAL.
      c_state-entry-target = i_statement-target.
    ENDIF.
    IF l_loop-is_iteration = abap_false.
      c_state-entry-restore = |session.Sy.Tabix = { l_loop-name }Tabix|.
    ENDIF.
    DATA(l_head) = zabap2g_loop_at_go=>next_call( i_ir = i_ir i_loop = l_loop ).
    me->rows_loop->write(
      EXPORTING
        i_ir   = i_ir
        i_head = l_head
        i_body = i_statement-body
      CHANGING
        c_state = c_state
    ).
  ENDMETHOD.

  METHOD parse.
    r_result-statement = i_statement.
    r_result-table_type = i_ir-sources[ i_statement-variable ]-table.
    r_result-table = i_ir-tables[ r_result-table_type ].
    r_result-is_iteration = zabap2g_ir=>has_option(
      i_statement = i_statement
      i_option    = `iteration`
    ).
    r_result-is_grouping = zabap2g_ir=>has_option(
      i_statement = i_statement
      i_option    = `grouping`
    ).
    r_result-is_assigning = zabap2g_ir=>has_option(
      i_statement = i_statement
      i_option    = `assigning`
    ).
    " the number of the label that the loop gets
    r_result-name = |l{ i_state-labels + 1 }|.
    r_result-from = `0, false`.
    r_result-to = `0, false`.
    r_result-step = `0, false`.
    r_result-match = `nil`.
  ENDMETHOD.

  METHOD write_table.
    IF c_loop-is_grouping = abap_true.
      c_loop-place = zabap2g_grouping_go=>table( i_ir = i_ir i_number = c_state-grouping ).
      RETURN.
    ENDIF.
    c_loop-place = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = c_loop-statement-variable
      CHANGING
        state = c_state
    ).
    DATA(l_table) = i_ir-sources[ c_loop-statement-variable ].
    IF zabap2g_loop_at_go=>can_change( l_table ) = abap_true.
      me->rows_loop->before->add( |{ c_loop-name }Table := { c_loop-place }| ).
      c_loop-place = |{ c_loop-name }Table|.
    ENDIF.
  ENDMETHOD.

  METHOD can_change.
    r_result = xsdbool(
      i_table-checked = abap_true
      OR find( val = i_table-name sub = `%line` ) = 0
      OR find( val = i_table-name sub = `%value` ) = 0
      OR find( val = i_table-name sub = `<` ) = 0
      OR find( val = i_table-name sub = `->` ) >= 0
    ).
  ENDMETHOD.

  METHOD write_operand.
    DATA(l_kind) = i_argument-kind.
    IF l_kind = `to`.
      c_loop-to_source = i_argument-source.
      RETURN.
    ENDIF.
    IF find( val = l_kind sub = `key ` ) = 0.
      APPEND substring( val = l_kind off = 4 ) TO c_loop-components.
      RETURN.
    ENDIF.
    IF l_kind <> `from`
        AND l_kind <> `step`
        AND l_kind <> `row -`
        AND ( l_kind <> `number` OR c_loop-is_grouping = abap_true ).
      " the rows of a FOR GROUPS are read without INDEX INTO
      RETURN.
    ENDIF.
    DATA(l_value) = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = i_argument-source
      CHANGING
        state = c_state
    ).
    CASE l_kind.
    WHEN `from`.
      c_loop-from = |{ l_value }, true|.
    WHEN `step`.
      c_loop-step = |{ l_value }, true|.
    WHEN `number`.
      c_loop-index = l_value.
    WHEN `row -`.
      " its operands are moved into it as the loop starts
      c_loop-key = |{ c_loop-name }Key|.
      me->rows_loop->before->add( |{ c_loop-key } := &{ l_value }| ).
    ENDCASE.
  ENDMETHOD.

  METHOD write_start.
    DATA(l_statement) = c_loop-statement.
    IF c_loop-is_iteration = abap_false.
      me->rows_loop->before->add( |{ c_loop-name }Tabix := session.Sy.Tabix| ).
    ENDIF.
    IF l_statement-otherwise <> 0.
      " FROM and STEP converted, and the operands of the condition taken
      DATA l_moves TYPE zabap2g_code=>t_lines.
      zabap2g_emit=>statement_conversions(
        EXPORTING
          ir   = i_ir
          list = l_statement-otherwise
        CHANGING
          state = c_state
          lines = l_moves
      ).
      me->rows_loop->before->add_lines( l_moves ).
    ENDIF.
    DATA(l_has_condition) = `false`.
    IF l_statement-condition <> 0.
      l_has_condition = `true`.
      c_loop-match = zabap2g_emit=>where_function(
        EXPORTING
          ir        = i_ir
          statement = l_statement
        CHANGING
          state = c_state
      ).
    ENDIF.
    DATA(l_arguments) = |&session.Session, { c_loop-from }, { c_loop-step }, { l_has_condition }|.
    me->rows_loop->before->add(
      |{ c_loop-name } := { c_loop-place }.StartLoop({ l_arguments })|
    ).
  ENDMETHOD.

  METHOD write_end.
    IF c_loop-to_source = 0.
      RETURN.
    ENDIF.
    DATA(l_pass) = c_loop-statement-pass.
    DATA(l_is_calculated) = xsdbool(
      l_pass = 0
      AND i_ir-sources[ c_loop-to_source ]-kind = `calculation`
    ).
    DATA l_lines TYPE zabap2g_code=>t_lines.
    IF c_loop-is_iteration = abap_true OR l_is_calculated = abap_true.
      DATA(l_operands) = VALUE zabap2g_ir=>ty_ids( ( c_loop-to_source ) ).
      zabap2g_emit=>hoist_with_calculations(
        EXPORTING
          ir  = i_ir
          ids = l_operands
        CHANGING
          state = c_state
          lines = l_lines
      ).
    ELSEIF l_pass <> 0.
      " converted into a variable of type i, its exceptions ending the program
      zabap2g_emit=>statement_conversions(
        EXPORTING
          ir   = i_ir
          list = l_pass
        CHANGING
          state = c_state
          lines = l_lines
      ).
    ENDIF.
    DATA(l_value) = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = c_loop-to_source
      CHANGING
        state = c_state
    ).
    DATA(l_before) = me->rows_loop->before.
    IF c_loop-is_iteration = abap_true.
      l_before->add_lines( l_lines ).
      l_before->add( |{ c_loop-name }To := int32({ l_value })| ).
      c_loop-to = |{ c_loop-name }To, true|.
    ELSEIF l_pass <> 0 OR l_is_calculated = abap_true.
      l_before->open( |{ c_loop-name }To := func() int32| ).
      l_before->add_lines( l_lines ).
      l_before->add( |return { l_value }| ).
      l_before->close( ).
      c_loop-to = |{ c_loop-name }To(), true|.
    ELSE.
      c_loop-to = |{ l_value }, true|.
    ENDIF.
  ENDMETHOD.

  METHOD next_call.
    DATA(l_name) = i_loop-name.
    DATA(l_place) = i_loop-place.
    IF i_loop-components IS INITIAL AND i_loop-statement-condition = 0.
      r_result = |{ l_name }.Next({ l_place }.Lines(), { i_loop-to })|.
    ELSEIF i_loop-components IS INITIAL.
      r_result = |{ l_place }.NextWhere({ l_name }, { i_loop-to }, { i_loop-match })|.
    ELSEIF i_loop-table-kind = `hashed`.
      r_result = |{ l_place }.NextHashed({ l_name }, { i_loop-key }, { i_loop-match })|.
    ELSE.
      DATA(l_comparisons) = zabap2g_emit=>row_comparisons(
        ir    = i_ir
        table = i_loop-table_type
        items = i_loop-components
        a     = `r`
        b     = i_loop-key
      ).
      DATA(l_order) = zabap2g_emit=>order_function(
        comparisons = l_comparisons
        type        = zabap2g_emit=>go_type( i_ir-sources[ i_loop-statement-label ] )
      ).
      r_result = |{ l_place }.NextSorted({ l_name }, { i_loop-to }, { l_order }, { i_loop-match })|.
    ENDIF.
  ENDMETHOD.

  METHOD write_pass.
    CLEAR e_reload.
    " a hashed table has no line numbers
    DATA(l_index) = COND string(
      WHEN i_loop-table-kind = `hashed` THEN `0`
      ELSE |{ i_loop-name }.Current|
    ).
    IF i_loop-is_iteration = abap_false.
      me->rows_loop->start->add( |session.Sy.Tabix = { l_index }| ).
    ENDIF.
    IF i_loop-index IS NOT INITIAL.
      me->rows_loop->start->add( |{ i_loop-index } = { l_index }| ).
    ENDIF.
    me->write_kept(
      EXPORTING
        i_ir   = i_ir
        i_loop = i_loop
      IMPORTING
        e_row = DATA(l_row)
    ).
    me->rows_loop->write_row(
      EXPORTING
        i_ir        = i_ir
        i_statement = i_loop-statement
        i_row       = l_row
      IMPORTING
        e_reload = e_reload
      CHANGING
        c_state = c_state
    ).
    IF i_loop-is_iteration = abap_true OR i_loop-is_assigning = abap_true.
      " the row that the field symbol or the reference points at; FOR holds its table with a work
      " area, too
      me->rows_loop->before->add( |{ i_loop-name }.HoldRow()| ).
    ENDIF.
  ENDMETHOD.

  METHOD write_kept.
    e_row = VALUE #( place = i_loop-place at = |{ i_loop-name }.Current| ).
    IF i_loop-is_assigning = abap_false.
      RETURN.
    ENDIF.
    DATA(l_table) = i_loop-statement-variable.
    DATA(l_lock) = zabap2g_emit=>lock_name( ir = i_ir table = i_loop-table_type ).
    e_row-lock = zabap2g_emit=>row_lock( ir = i_ir table = l_table lock = l_lock ).
    IF zabap2g_grouping_go=>is_kept( e_row-lock ) = abap_true.
      me->rows_loop->before->add( |{ i_loop-name }Lock := { e_row-lock }| ).
      e_row-lock = |{ i_loop-name }Lock|.
    ENDIF.
    e_row-owner = zabap2g_emit=>row_owner( ir = i_ir table = l_table ).
    IF zabap2g_grouping_go=>is_kept( e_row-owner ) = abap_true.
      me->rows_loop->before->add( |{ i_loop-name }Owner := { e_row-owner }| ).
      e_row-owner = |{ i_loop-name }Owner|.
    ENDIF.
  ENDMETHOD.

  METHOD write_behind.
    DATA(l_name) = i_loop-name.
    DATA(l_after) = me->rows_loop->after.
    l_after->add( |{ i_loop-place }.EndLoop({ l_name })| ).
    IF i_loop-is_iteration = abap_false.
      l_after->add( |session.Sy.Tabix = { l_name }Tabix| ).
      l_after->add( |session.Sy.Subrc = { l_name }.Subrc()| ).
      me->rows_loop->write_unassign( i_ir = i_ir i_statement = i_loop-statement i_loop = l_name ).
    ELSEIF i_loop-index IS NOT INITIAL AND i_loop-table-kind <> `hashed`.
      l_after->open( |if { l_name }.Subrc() == 0| ).
      l_after->add( |{ i_loop-index } = { l_name }.Behind()| ).
      l_after->close( ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
