"! Lowers the statements for the control levels of LOOP AT: AT … ENDAT and SUM. A level is found by
"! its number in the intermediate representation, and two AT with the same key have the same one.
CLASS zabap2g_control_level DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! AT FIRST, AT LAST, AT NEW comp and AT END OF comp, with the statements up to ENDAT.
  CLASS-METHODS lower_at
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_list TYPE i
    CHANGING
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! SUM, also outside a loop, where the program ends.
  CLASS-METHODS lower_sum
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_list TYPE i
    CHANGING
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Sets the level that the innermost loop is in for the statements that follow, 0 for one that is
  "! not known.
  CLASS-METHODS set
    IMPORTING
      i_level TYPE i
    CHANGING
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  "! AT as it is written.
  TYPES BEGIN OF t_at.
    TYPES head TYPE i.
    "! Which AT it is, as the option of the statement.
    TYPES option TYPE string.
    "! The component with its subfield.
    TYPES component TYPE string.
    "! It has a part that is not known here, such as a component in parentheses.
    TYPES has_unknown TYPE abap_bool.
  TYPES END OF t_at.
  "! The innermost loop, initial outside a loop.
  CLASS-METHODS innermost
    IMPORTING
      i_context TYPE zabap2g_lower=>ty_context
    RETURNING
      VALUE(r_result) TYPE zabap2g_lower=>ty_loop_key.
  CLASS-METHODS parse
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_control_level=>t_at.
  CLASS-METHODS parse_component
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_at TYPE zabap2g_control_level=>t_at.
  "! Gives the level, or the reason why it is not compiled.
  CLASS-METHODS find_level
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_at   TYPE zabap2g_control_level=>t_at
      i_loop TYPE zabap2g_lower=>ty_loop_key
    EXPORTING
      e_level  TYPE zabap2g_ir=>ty_level
      e_reason TYPE string.
  "! The number of a level, which is added if no other AT of the loop has it.
  CLASS-METHODS add_level
    IMPORTING
      i_level TYPE zabap2g_ir=>ty_level
    EXPORTING
      e_number TYPE i
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
ENDCLASS.

CLASS zabap2g_control_level IMPLEMENTATION.
  METHOD lower_at.
    DATA(l_loop) = zabap2g_control_level=>innermost( c_context ).
    IF c_context-loop_keys IS NOT INITIAL AND l_loop-number = 0.
      " the loop is not compiled, which is reported: the block is lowered for its findings
      zabap2g_lower=>blocks_inside(
        EXPORTING
          dump = i_dump
          node = i_node
        CHANGING
          ir      = c_ir
          context = c_context
      ).
      RETURN.
    ENDIF.
    DATA(l_at) = zabap2g_control_level=>parse( i_dump = i_dump i_node = i_node ).
    zabap2g_control_level=>find_level(
      EXPORTING
        i_ir   = c_ir
        i_at   = l_at
        i_loop = l_loop
      IMPORTING
        e_level  = DATA(l_level)
        e_reason = DATA(l_reason)
    ).
    IF l_reason IS NOT INITIAL.
      zabap2g_context=>statement_not_compiled(
        EXPORTING
          i_dump   = i_dump
          i_node   = l_at-head
          i_reason = l_reason
        CHANGING
          c_self = c_context
      ).
      zabap2g_lower=>blocks_inside(
        EXPORTING
          dump = i_dump
          node = i_node
        CHANGING
          ir      = c_ir
          context = c_context
      ).
      RETURN.
    ENDIF.
    DATA(l_statement) = VALUE zabap2g_ir=>ty_statement( kind = `at` options = l_at-option ).
    zabap2g_control_level=>add_level(
      EXPORTING
        i_level = l_level
      IMPORTING
        e_number = l_statement-index
      CHANGING
        c_ir = c_ir
    ).
    zabap2g_control_level=>set(
      EXPORTING
        i_level = l_statement-index
      CHANGING
        c_context = c_context
    ).
    l_statement-body = zabap2g_lower=>body(
      EXPORTING
        dump = i_dump
        node = i_node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    " behind ENDAT the loop is in no level if the block ran, and otherwise in the one it was in
    zabap2g_control_level=>set(
      EXPORTING
        i_level = 0
      CHANGING
        c_context = c_context
    ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = i_list
        statement = l_statement
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_sum.
    DATA(l_loop) = zabap2g_control_level=>innermost( c_context ).
    DATA(l_statement) = VALUE zabap2g_ir=>ty_statement( kind = `sum` ).
    IF c_context-loop_keys IS INITIAL.
      l_statement-options = ` outside`.
    ELSEIF l_loop-number = 0.
      " the loop is not compiled, which is reported
      RETURN.
    ELSEIF l_loop-grouped = abap_true.
      l_statement-options = ` grouped`.
    ELSEIF l_loop-converted = abap_true.
      zabap2g_context=>not_compiled(
        EXPORTING
          i_dump    = i_dump
          i_node    = i_node
          i_message = `SUM: a work area of another type than the row type is not compiled`
        CHANGING
          c_self = c_context
      ).
      RETURN.
    ELSE.
      l_statement-index = l_loop-level.
    ENDIF.
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = i_list
        statement = l_statement
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD set.
    DATA(l_count) = lines( c_context-loop_keys ).
    IF l_count > 0.
      c_context-loop_keys[ l_count ]-level = i_level.
    ENDIF.
  ENDMETHOD.

  METHOD innermost.
    DATA(l_count) = lines( i_context-loop_keys ).
    IF l_count > 0.
      r_result = i_context-loop_keys[ l_count ].
    ENDIF.
  ENDMETHOD.

  METHOD parse.
    DATA(l_kind) = i_dump-nodes[ i_node ]-kind.
    r_result-head = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_node
      i_level = `statement`
      i_kind  = l_kind
    ).
    CASE l_kind.
    WHEN `AtFirst`.
      r_result-option = ` first`.
    WHEN `AtLast`.
      r_result-option = ` last`.
    WHEN OTHERS.
      zabap2g_control_level=>parse_component(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_at = r_result
      ).
    ENDCASE.
  ENDMETHOD.

  METHOD parse_component.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = c_at-head ).
    LOOP AT l_children INTO DATA(l_child).
      DATA(l_node) = i_dump-nodes[ l_child ].
      IF l_node-level = `token`.
        CASE zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
        WHEN `NEW`.
          c_at-option = ` new`.
        WHEN `END`.
          c_at-option = ` end`.
        ENDCASE.
      ELSEIF l_node-kind = `FieldSub` OR l_node-kind = `FieldOffset` OR l_node-kind = `FieldLength`.
        DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = l_child ).
        c_at-component = |{ c_at-component }{ l_text }|.
      ELSE.
        c_at-has_unknown = abap_true.
      ENDIF.
    ENDLOOP.
    IF c_at-component IS INITIAL.
      c_at-has_unknown = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD find_level.
    CLEAR e_reason.
    e_level = VALUE #( loop = i_loop-number table = i_loop-table ).
    IF i_loop-number = 0 OR i_at-option IS INITIAL OR i_at-has_unknown = abap_true.
      e_reason = |only AT FIRST, AT LAST, AT NEW comp and AT END OF comp in a LOOP AT itab are |
        && |compiled yet|.
      RETURN.
    ENDIF.
    IF i_loop-converted = abap_true.
      e_reason = |a control level with a work area of another type than the row type is not |
        && |compiled|.
      RETURN.
    ENDIF.
    IF i_at-component IS INITIAL.
      RETURN.
    ENDIF.
    DATA l_offset TYPE string.
    DATA l_length TYPE string.
    zabap2g_lower=>split_component(
      EXPORTING
        text = i_at-component
      CHANGING
        path   = e_level-path
        offset = l_offset
        length = l_length
    ).
    DATA(l_component) = zabap2g_ir=>key_component(
      ir    = i_ir
      table = i_loop-table
      path  = e_level-path
    ).
    IF l_component-structure = 0 OR l_component-type = `ref`.
      e_reason = |the component { i_at-component } is not compiled yet|.
      RETURN.
    ENDIF.
    IF l_length IS INITIAL OR l_length = `*`.
      " the key goes to the end of the component
      RETURN.
    ENDIF.
    CASE l_component-type.
    WHEN `c` OR `n` OR `d` OR `t` OR `x`.
      " the key ends behind the last character of the subfield
      e_level-length = CONV i( l_offset ) + CONV i( l_length ).
    WHEN OTHERS.
      e_reason = |the subfield { i_at-component } is not compiled yet|.
    ENDCASE.
  ENDMETHOD.

  METHOD add_level.
    e_number = line_index(
      c_ir-levels[
        loop   = i_level-loop
        path   = i_level-path
        length = i_level-length
      ]
    ).
    IF e_number = 0.
      APPEND i_level TO c_ir-levels.
      e_number = lines( c_ir-levels ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
