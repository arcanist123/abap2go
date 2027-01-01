"! Writes the Go of the statements for the control levels of LOOP AT: AT … ENDAT and SUM.
CLASS zabap2g_control_level_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  "! The elementary components of a row: those in the key of a level, the last of which can be there
  "! with a subfield only, and those behind it. An elementary row is the component table_line.
  TYPES BEGIN OF t_components.
    TYPES key    TYPE zabap2g_ir=>ty_leaves.
    TYPES behind TYPE zabap2g_ir=>ty_leaves.
  TYPES END OF t_components.
  "! Takes the components of a row apart at the end of the key.
  CLASS-METHODS components
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_level TYPE zabap2g_ir=>ty_level
    RETURNING
      VALUE(r_result) TYPE zabap2g_control_level_go=>t_components.
  METHODS constructor IMPORTING i_code TYPE REF TO zabap2g_code.
  "! Writes AT: where the level starts or ends with the row, the work area is masked and the block
  "! runs. Behind it the work area has the row again.
  METHODS write_at
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! Writes SUM: the level it is in, or a choice between those of the loop.
  METHODS write_sum
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_state     TYPE zabap2g_emit=>ty_state.
PRIVATE SECTION.
  DATA code TYPE REF TO zabap2g_code.
  "! The innermost LOOP AT.
  CLASS-METHODS innermost
    IMPORTING
      i_state TYPE zabap2g_emit=>ty_state
    RETURNING
      VALUE(r_result) TYPE zabap2g_emit=>ty_loop.
  CLASS-METHODS row_type
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_table TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS at_condition
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_loop      TYPE zabap2g_emit=>ty_loop
    RETURNING
      VALUE(r_result) TYPE string.
  "! The condition that the rows at two pointers have the same key.
  CLASS-METHODS same_key
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_level TYPE zabap2g_ir=>ty_level
      i_left  TYPE string
      i_right TYPE string
    RETURNING
      VALUE(r_result) TYPE string.
  "! Writes asterisks or initial values into the components of the work area behind the key.
  METHODS write_mask
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_level  TYPE zabap2g_ir=>ty_level
      i_target TYPE i
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  CLASS-METHODS mask
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_table     TYPE i
      i_component TYPE zabap2g_ir=>ty_leaf
    EXPORTING
      e_line TYPE string
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  CLASS-METHODS initial_value
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_table     TYPE i
      i_component TYPE zabap2g_ir=>ty_leaf
    RETURNING
      VALUE(r_result) TYPE string.
  "! What follows a change of the work area if it is a row of a table with secondary keys.
  METHODS write_changed IMPORTING i_ir TYPE zabap2g_ir=>ty_ir i_target TYPE i.
  "! SUM where the level is only known at run time: each level of the loop, and none.
  METHODS write_every_sum
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_loop TYPE zabap2g_emit=>ty_loop.
  "! SUM in the level of a number, 0 for none: the numeric components behind the key are added over
  "! the rows of the level, or all rows.
  METHODS write_level_sum
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_loop   TYPE zabap2g_emit=>ty_loop
      i_number TYPE i.
  METHODS write_added_rows
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_loop  TYPE zabap2g_emit=>ty_loop
      i_level TYPE zabap2g_ir=>ty_level
      i_adds  TYPE zabap2g_code=>t_lines
      i_zeros TYPE zabap2g_code=>t_lines.
ENDCLASS.

CLASS zabap2g_control_level_go IMPLEMENTATION.
  METHOD components.
    DATA(l_table) = i_ir-tables[ i_level-table ].
    DATA(l_row) = VALUE zabap2g_ir=>ty_leaf(
      name     = `table_line`
      type     = l_table-row_type
      length   = l_table-row_length
      decimals = l_table-row_decimals
      table    = l_table-row_table
    ).
    DATA(l_all) = VALUE zabap2g_ir=>ty_leaves( ( l_row ) ).
    IF l_table-row_type = `structure`.
      l_all = zabap2g_ir=>leaves( ir = i_ir structure = l_table-row_structure ).
    ENDIF.
    DATA(l_last) = 0.
    IF i_level-path = `table_line`.
      l_last = lines( l_all ).
    ELSEIF i_level-path IS NOT INITIAL.
      LOOP AT l_all INTO DATA(l_component).
        DATA(l_position) = sy-tabix.
        IF l_component-name = i_level-path
            OR find( val = l_component-name sub = |{ i_level-path }-| ) = 0.
          l_last = l_position.
        ENDIF.
      ENDLOOP.
    ENDIF.
    LOOP AT l_all INTO l_component.
      IF sy-tabix <= l_last.
        APPEND l_component TO r_result-key.
      ELSE.
        APPEND l_component TO r_result-behind.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD constructor.
    me->code = i_code.
  ENDMETHOD.

  METHOD write_at.
    DATA(l_loop) = zabap2g_control_level_go=>innermost( c_state ).
    DATA(l_condition) = zabap2g_control_level_go=>at_condition(
      i_ir        = i_ir
      i_statement = i_statement
      i_loop      = l_loop
    ).
    me->code->open( |if { l_condition }| ).
    me->code->add( |{ l_loop-name }.Level = { i_statement-index }| ).
    IF l_loop-target <> 0.
      me->write_mask(
        EXPORTING
          i_ir     = i_ir
          i_level  = i_ir-levels[ i_statement-index ]
          i_target = l_loop-target
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    DATA l_body TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>block(
      EXPORTING
        ir   = i_ir
        list = i_statement-body
      CHANGING
        state = c_state
        lines = l_body
    ).
    me->code->add_lines( l_body ).
    " ENDAT
    me->code->add( |{ l_loop-name }.Level = 0| ).
    IF l_loop-reload IS NOT INITIAL.
      me->code->open( |if { l_loop-name }.OnRow({ l_loop-table }.Lines())| ).
      me->code->add_lines( l_loop-reload ).
      me->code->close( ).
    ENDIF.
    me->code->close( ).
  ENDMETHOD.

  METHOD write_sum.
    CASE i_statement-options.
    WHEN ` outside`.
      me->code->add( `abap.SumOutsideLoop()` ).
      RETURN.
    WHEN ` grouped`.
      me->code->add( `abap.SumInGroups()` ).
      RETURN.
    ENDCASE.
    DATA(l_loop) = zabap2g_control_level_go=>innermost( i_state ).
    IF l_loop-target = 0.
      " without a work area there is nothing to change
      RETURN.
    ENDIF.
    IF i_statement-index = 0.
      me->write_every_sum( i_ir = i_ir i_loop = l_loop ).
    ELSE.
      me->write_level_sum( i_ir = i_ir i_loop = l_loop i_number = i_statement-index ).
    ENDIF.
    me->write_changed( i_ir = i_ir i_target = l_loop-target ).
  ENDMETHOD.

  METHOD innermost.
    LOOP AT i_state-loops INTO DATA(l_loop) WHERE at <> 0.
      r_result = l_loop.
    ENDLOOP.
    ASSERT r_result-at <> 0.
  ENDMETHOD.

  METHOD row_type.
    DATA(l_row) = zabap2g_ir=>row_variable( i_table = i_ir-tables[ i_table ] i_name = `` ).
    r_result = zabap2g_emit=>go_type( l_row ).
  ENDMETHOD.

  METHOD at_condition.
    CASE i_statement-options.
    WHEN ` first`.
      r_result = |{ i_loop-name }.First()|.
    WHEN ` last`.
      r_result = |{ i_loop-name }.Last({ i_loop-table }.Lines())|.
    WHEN OTHERS.
      DATA(l_level) = i_ir-levels[ i_statement-index ].
      DATA(l_same) = zabap2g_control_level_go=>same_key(
        i_ir    = i_ir
        i_level = l_level
        i_left  = `a`
        i_right = `b`
      ).
      DATA(l_type) = zabap2g_control_level_go=>row_type( i_ir = i_ir i_table = l_level-table ).
      DATA(l_method) = COND string(
        WHEN i_statement-options = ` end` THEN `AtEndOf`
        ELSE `AtNew`
      ).
      r_result = |{ i_loop-table }.{ l_method }({ i_loop-name }, |
        && |func(a, b *{ l_type }) bool \{ return { l_same } \})|.
    ENDCASE.
  ENDMETHOD.

  METHOD same_key.
    DATA(l_components) = zabap2g_control_level_go=>components( i_ir = i_ir i_level = i_level ).
    DATA l_names TYPE zabap2g_code=>t_lines.
    LOOP AT l_components-key INTO DATA(l_component).
      APPEND l_component-name TO l_names.
    ENDLOOP.
    IF i_level-length <> 0.
      " the last one is compared by its subfield
      DELETE l_names INDEX lines( l_names ).
    ENDIF.
    DATA(l_comparisons) = zabap2g_emit=>row_comparisons(
      ir    = i_ir
      table = i_level-table
      items = l_names
      a     = i_left
      b     = i_right
    ).
    DATA l_conditions TYPE zabap2g_code=>t_lines.
    LOOP AT l_comparisons INTO DATA(l_comparison).
      APPEND |{ l_comparison } == 0| TO l_conditions.
    ENDLOOP.
    IF i_level-length <> 0.
      " a character has two bytes
      DATA(l_end) = COND i(
        WHEN l_component-type = `x` THEN i_level-length
        ELSE 2 * i_level-length
      ).
      DATA(l_left) = zabap2g_emit=>key_access( row = i_left path = l_component-name ).
      DATA(l_right) = zabap2g_emit=>key_access( row = i_right path = l_component-name ).
      APPEND |{ l_left }[:{ l_end }] == { l_right }[:{ l_end }]| TO l_conditions.
    ENDIF.
    r_result = concat_lines_of( table = l_conditions sep = ` && ` ).
  ENDMETHOD.

  METHOD write_mask.
    DATA(l_components) = zabap2g_control_level_go=>components( i_ir = i_ir i_level = i_level ).
    DATA l_lines TYPE zabap2g_code=>t_lines.
    IF i_level-length <> 0.
      DATA(l_last) = l_components-key[ lines( l_components-key ) ].
      DATA(l_place) = zabap2g_emit=>key_access( row = `wa` path = l_last-name ).
      DATA(l_source) = zabap2g_emit=>leaf_source(
        ir    = i_ir
        table = i_level-table
        path  = l_last-name
      ).
      DATA(l_type) = zabap2g_emit=>go_type_value( l_source ).
      APPEND |{ l_place } = abap.LevelText({ l_place }, { i_level-length }, { l_type })| TO l_lines.
    ENDIF.
    LOOP AT l_components-behind INTO DATA(l_component).
      zabap2g_control_level_go=>mask(
        EXPORTING
          i_ir        = i_ir
          i_table     = i_level-table
          i_component = l_component
        IMPORTING
          e_line = DATA(l_line)
        CHANGING
          c_state = c_state
      ).
      APPEND l_line TO l_lines.
    ENDLOOP.
    IF l_lines IS INITIAL.
      RETURN.
    ENDIF.
    DATA(l_pointer) = zabap2g_emit=>work_pointer(
      ir     = i_ir
      table  = i_level-table
      target = i_target
    ).
    me->code->open( ).
    me->code->add( |wa := { l_pointer }| ).
    me->code->add_lines( l_lines ).
    me->code->close( ).
    me->write_changed( i_ir = i_ir i_target = i_target ).
  ENDMETHOD.

  METHOD mask.
    DATA(l_place) = zabap2g_emit=>key_access( row = `wa` path = i_component-name ).
    CASE i_component-type.
    WHEN `c` OR `n` OR `d` OR `t`.
      DATA(l_length) = SWITCH i(
        i_component-type
        WHEN `d` THEN 8
        WHEN `t` THEN 6
        ELSE i_component-length
      ).
      DATA(l_asterisks) = zabap2g_emit=>go_text(
        EXPORTING
          text = repeat( val = `*` occ = l_length )
        CHANGING
          state = c_state
      ).
      e_line = |{ l_place } = { l_asterisks }|.
    WHEN `table`.
      e_line = |{ l_place }.Clear()|.
    WHEN `ref`.
      e_line = |{ l_place } = nil|.
    WHEN OTHERS.
      DATA(l_initial) = zabap2g_control_level_go=>initial_value(
        i_ir        = i_ir
        i_table     = i_table
        i_component = i_component
      ).
      e_line = |{ l_place } = { l_initial }|.
    ENDCASE.
  ENDMETHOD.

  METHOD initial_value.
    CASE i_component-type.
    WHEN `i` OR `int8` OR `b` OR `s` OR `f` OR `utclong`.
      r_result = `0`.
    WHEN OTHERS.
      DATA(l_source) = zabap2g_emit=>leaf_source(
        ir    = i_ir
        table = i_table
        path  = i_component-name
      ).
      r_result = zabap2g_emit=>go_initial( l_source ).
    ENDCASE.
  ENDMETHOD.

  METHOD write_changed.
    IF i_ir-sources[ i_target ]-write = abap_false.
      RETURN.
    ENDIF.
    DATA l_lines TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>written_line(
      EXPORTING
        ir     = i_ir
        source = i_target
      CHANGING
        lines = l_lines
    ).
    me->code->add_lines( l_lines ).
  ENDMETHOD.

  METHOD write_every_sum.
    IF NOT line_exists( i_ir-levels[ loop = i_loop-at ] ).
      me->write_level_sum( i_ir = i_ir i_loop = i_loop i_number = 0 ).
      RETURN.
    ENDIF.
    me->code->open( |switch { i_loop-name }.Level| ).
    LOOP AT i_ir-levels INTO DATA(l_level).
      DATA(l_number) = sy-tabix.
      IF l_level-loop = i_loop-at.
        me->code->add_case( |case { l_number }| ).
        me->write_level_sum( i_ir = i_ir i_loop = i_loop i_number = l_number ).
      ENDIF.
    ENDLOOP.
    me->code->add_case( `default` ).
    me->write_level_sum( i_ir = i_ir i_loop = i_loop i_number = 0 ).
    me->code->close( ).
  ENDMETHOD.

  METHOD write_level_sum.
    DATA(l_level) = VALUE zabap2g_ir=>ty_level( table = i_loop-table_id ).
    IF i_number <> 0.
      l_level = i_ir-levels[ i_number ].
    ELSEIF i_ir-tables[ i_loop-table_id ]-row_type <> `structure`.
      " in no level an elementary work area keeps its value
      RETURN.
    ENDIF.
    DATA(l_components) = zabap2g_control_level_go=>components( i_ir = i_ir i_level = l_level ).
    IF line_exists( l_components-behind[ type = `table` ] ).
      me->code->add( `abap.SumNotNumeric()` ).
      RETURN.
    ENDIF.
    DATA l_zeros TYPE zabap2g_code=>t_lines.
    DATA l_adds  TYPE zabap2g_code=>t_lines.
    LOOP AT l_components-behind INTO DATA(l_component).
      DATA(l_sum) = zabap2g_emit=>key_access( row = `wa` path = l_component-name ).
      DATA(l_value) = zabap2g_emit=>key_access( row = `r` path = l_component-name ).
      DATA(l_add) = zabap2g_emit=>collect_call( leaf = l_component a = l_sum b = l_value ).
      IF l_add IS INITIAL.
        CONTINUE.
      ENDIF.
      APPEND l_add TO l_adds.
      DATA(l_zero) = zabap2g_control_level_go=>initial_value(
        i_ir        = i_ir
        i_table     = l_level-table
        i_component = l_component
      ).
      APPEND |{ l_sum } = { l_zero }| TO l_zeros.
    ENDLOOP.
    IF l_adds IS INITIAL AND l_level-path IS INITIAL.
      RETURN.
    ENDIF.
    DATA(l_pointer) = zabap2g_emit=>work_pointer(
      ir     = i_ir
      table  = l_level-table
      target = i_loop-target
    ).
    me->code->open( ).
    me->code->add( |wa := { l_pointer }| ).
    me->write_added_rows(
      i_ir    = i_ir
      i_loop  = i_loop
      i_level = l_level
      i_adds  = l_adds
      i_zeros = l_zeros
    ).
    me->code->close( ).
  ENDMETHOD.

  METHOD write_added_rows.
    DATA(l_type) = zabap2g_control_level_go=>row_type( i_ir = i_ir i_table = i_level-table ).
    DATA(l_rows) = |int32(0), { i_loop-table }.Lines()|.
    IF i_level-path IS NOT INITIAL.
      DATA(l_same) = zabap2g_control_level_go=>same_key(
        i_ir    = i_ir
        i_level = i_level
        i_left  = `r`
        i_right = `wa`
      ).
      l_rows = |{ i_loop-table }.LevelSpan({ i_loop-name }, |
        && |func(r *{ l_type }) bool \{ return { l_same } \})|.
    ENDIF.
    IF i_adds IS INITIAL.
      " the rows are searched even with nothing to add: without a current row the program ends
      me->code->add( l_rows ).
      RETURN.
    ENDIF.
    me->code->add( |from, to := { l_rows }| ).
    me->code->add_lines( i_zeros ).
    me->code->open( |{ i_loop-table }.EachRow(from, to, func(r *{ l_type })| ).
    me->code->add_lines( i_adds ).
    me->code->close( `)` ).
  ENDMETHOD.
ENDCLASS.
