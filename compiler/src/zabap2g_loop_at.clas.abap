"! The statements LOOP AT and LOOP AT GROUP: their parts as they are written, and their lowering
"! with that of their body. The groups of GROUP BY are lowered by zabap2g_lower.
CLASS zabap2g_loop_at DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The parts of the statement. Those of type i are nodes of the syntax tree, 0 for what is not
  "! written.
  TYPES BEGIN OF t_self.
    "! The table, or the group of LOOP AT GROUP.
    TYPES table     TYPE i.
    TYPES is_group  TYPE abap_bool.
    TYPES key       TYPE i.
    TYPES target    TYPE zabap2g_row_target=>t_self.
    TYPES from      TYPE i.
    TYPES to        TYPE i.
    TYPES step      TYPE i.
    TYPES condition TYPE i.
    TYPES group_by  TYPE i.
    "! The keyword that says what the next operand is.
    TYPES addition TYPE string.
    "! There is something that is none of the other parts.
    TYPES has_unknown TYPE abap_bool.
    "! The loop with its body, and its first statement, in the syntax tree.
    TYPES node TYPE i.
    TYPES head TYPE i.
    "! The list that the statement is appended to, and what is appended.
    TYPES list      TYPE i.
    TYPES statement TYPE zabap2g_ir=>ty_statement.
    "! The field symbol that points at the rows, as far as it may be a plain pointer. Its symbol
    "! is 0 where there is none.
    TYPES pointer TYPE zabap2g_lower=>ty_loop_pointer.
  TYPES END OF t_self.
  "! Takes the loop at a node apart, which is to be appended to a list.
  CLASS-METHODS parse
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_list TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_loop_at=>t_self.
  "! Appends the loop to its list, or adds the findings why it is not compiled. The statements of
  "! its body are lowered either way, for their findings.
  CLASS-METHODS lower
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  CLASS-METHODS add_word
    IMPORTING
      i_word TYPE string
    CHANGING
      c_self TYPE zabap2g_loop_at=>t_self.
  CLASS-METHODS add_expression
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_loop_at=>t_self.
  CLASS-METHODS add_source
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_loop_at=>t_self.
  "! The operand that gives the table, 0 where its form is not compiled.
  CLASS-METHODS table_operand
    IMPORTING
      i_self    TYPE zabap2g_loop_at=>t_self
      i_dump    TYPE zabap2g_dump=>ty_dump
      i_context TYPE zabap2g_lower=>ty_context
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS lower_parts
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_table
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! LOOP AT GROUP: the group is the one of the innermost loop around it that has the name.
  CLASS-METHODS lower_group
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_field_symbol
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_reference
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_work_area
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! FROM and STEP are evaluated once, as the loop starts.
  CLASS-METHODS lower_start
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_kind TYPE string
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! TO is read before every pass where it is a data object, and otherwise evaluated once.
  CLASS-METHODS lower_end
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Puts the conversion of TO, the only statement of a list, behind those that run as the loop
  "! starts.
  CLASS-METHODS convert_end_once
    IMPORTING
      i_conversions TYPE i
    CHANGING
      c_self TYPE zabap2g_loop_at=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  "! The operands of WHERE that are not from the row are evaluated once, behind FROM and STEP.
  CLASS-METHODS lower_condition
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The loop over the groups that GROUP BY makes of the rows.
  CLASS-METHODS lower_groups
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_body
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Adds a finding, and makes the target invalid, so that the statement is left out.
  CLASS-METHODS refuse
    IMPORTING
      i_dump   TYPE zabap2g_dump=>ty_dump
      i_reason TYPE string
    CHANGING
      c_self    TYPE zabap2g_loop_at=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS table_type
    IMPORTING
      i_self TYPE zabap2g_loop_at=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS has_invalid
    IMPORTING
      i_self TYPE zabap2g_loop_at=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_loop_at IMPLEMENTATION.
  METHOD parse.
    r_result-node = i_node.
    r_result-list = i_list.
    r_result-head = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_node
      i_level = `statement`
      i_kind  = `Loop`
    ).
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = r_result-head ).
    " behind LOOP and AT
    LOOP AT l_children INTO DATA(l_child) FROM 3.
      IF i_dump-nodes[ l_child ]-level = `token`.
        DATA(l_word) = zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
        zabap2g_loop_at=>add_word(
          EXPORTING
            i_word = l_word
          CHANGING
            c_self = r_result
        ).
      ELSE.
        zabap2g_loop_at=>add_expression(
          EXPORTING
            i_dump = i_dump
            i_node = l_child
          CHANGING
            c_self = r_result
        ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_word.
    CASE i_word.
    WHEN `FROM` OR `TO` OR `STEP` OR `WHERE` OR `USING`.
      c_self-addition = i_word.
    WHEN `GROUP`.
      IF c_self-table = 0.
        c_self-is_group = abap_true.
      ELSE.
        c_self-addition = i_word.
      ENDIF.
    WHEN `KEY`.
      IF c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `BY`.
      IF c_self-addition <> `GROUP`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `.`.
      RETURN.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_expression.
    CASE i_dump-nodes[ i_node ]-kind.
    WHEN `LoopSource`.
      c_self-table = i_node.
      RETURN.
    WHEN `LoopTarget`.
      c_self-target = zabap2g_row_target=>parse( i_dump = i_dump i_node = i_node ).
      RETURN.
    WHEN `Source`.
      zabap2g_loop_at=>add_source(
        EXPORTING
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `ComponentCond`.
      c_self-condition = i_node.
      IF c_self-addition <> `WHERE`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `SimpleName`.
      c_self-key = i_node.
      IF c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `LoopGroupBy`.
      c_self-group_by = i_node.
    WHEN OTHERS.
      " a dynamic condition
      c_self-has_unknown = abap_true.
    ENDCASE.
    c_self-addition = ``.
  ENDMETHOD.

  METHOD add_source.
    CASE c_self-addition.
    WHEN `FROM`.
      c_self-from = i_node.
    WHEN `TO`.
      c_self-to = i_node.
    WHEN `STEP`.
      c_self-step = i_node.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD table_operand.
    IF i_self-table = 0.
      RETURN.
    ENDIF.
    DATA(l_source) = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_self-table
      i_level = `expression`
      i_kind  = `Source`
    ).
    DATA(l_is_built) = abap_false.
    IF l_source <> 0.
      DATA(l_chain) = zabap2g_lower=>call_chain(
        dump    = i_dump
        node    = l_source
        context = i_context
      ).
      l_is_built = xsdbool(
        l_chain <> 0
        OR zabap2g_lower=>is_value( dump = i_dump node = l_source ) = abap_true
        OR zabap2g_lower=>is_cast( dump = i_dump node = l_source ) = abap_true
      ).
    ENDIF.
    IF l_is_built = abap_true.
      r_result = l_source.
      RETURN.
    ENDIF.
    r_result = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_self-table
      i_level = `expression`
      i_kind  = `SimpleSource2`
    ).
  ENDMETHOD.

  METHOD lower.
    c_self-table = zabap2g_loop_at=>table_operand(
      i_self    = c_self
      i_dump    = i_dump
      i_context = c_context
    ).
    IF c_self-has_unknown = abap_true
        OR c_self-target-is_unknown = abap_true
        OR c_self-table = 0
        OR zabap2g_row_target=>is_written( c_self-target ) = abap_false.
      DATA(l_reason) = |only LOOP AT itab INTO wa, ASSIGNING <fs> [ELSE UNASSIGN], |
        && |REFERENCE INTO dref or TRANSPORTING NO FIELDS, |
        && |with FROM, TO, STEP, WHERE and GROUP BY, is compiled yet|.
      zabap2g_loop_at=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_reason
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_loop_at=>lower_parts(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF zabap2g_loop_at=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      zabap2g_lower=>blocks_inside(
        EXPORTING
          dump = i_dump
          node = c_self-node
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ELSEIF c_self-group_by <> 0.
      zabap2g_loop_at=>lower_groups(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_loop_at=>lower_body(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_parts.
    " what the loop adds, its operands and its body, tells whether its field symbol can be a pointer
    c_self-pointer-first_statement = lines( c_ir-statements ) + 1.
    c_self-pointer-first_source = lines( c_ir-sources ) + 1.
    IF c_self-is_group = abap_true.
      zabap2g_loop_at=>lower_group(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_loop_at=>lower_table(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF zabap2g_loop_at=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      " without the type of the rows nothing else can be checked
      RETURN.
    ENDIF.
    IF c_self-target-field_symbol <> 0.
      zabap2g_loop_at=>lower_field_symbol(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-target-reference <> 0.
      zabap2g_loop_at=>lower_reference(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-target-work_area <> 0.
      zabap2g_loop_at=>lower_work_area(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    DATA(l_from) = c_self-from.
    zabap2g_loop_at=>lower_start(
      EXPORTING
        i_dump = i_dump
        i_node = l_from
        i_kind = `from`
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    DATA(l_step) = c_self-step.
    zabap2g_loop_at=>lower_start(
      EXPORTING
        i_dump = i_dump
        i_node = l_step
        i_kind = `step`
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    zabap2g_loop_at=>lower_end(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    zabap2g_loop_at=>lower_condition(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
  ENDMETHOD.

  METHOD lower_table.
    DATA(l_table) = zabap2g_lower=>built_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-table
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF l_table <> 0 AND c_self-key <> 0.
      l_table = zabap2g_lower=>by_key(
        EXPORTING
          dump      = i_dump
          statement = c_self-head
          id        = l_table
          node      = c_self-key
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_table ).
    c_self-statement = VALUE #( kind = `loop` variable = l_table ).
  ENDMETHOD.

  METHOD lower_group.
    c_self-statement-kind = `members`.
    DATA(l_name) = zabap2g_lower=>object_text(
      dump    = i_dump
      ir      = c_ir
      context = c_context
      node    = c_self-table
    ).
    DATA(l_length) = strlen( l_name ) - 3.
    IF l_length > 0 AND find( val = l_name sub = `->*` ) = l_length.
      l_name = substring( val = l_name len = l_length ).
    ENDIF.
    LOOP AT c_context-loop_keys INTO DATA(l_loop).
      IF l_loop-grouping <> 0 AND l_loop-group = l_name.
        c_self-statement-index = l_loop-grouping.
      ENDIF.
    ENDLOOP.
    IF c_self-statement-index = 0.
      DATA(l_reason) = |no loop over groups around it that is compiled has the group { l_name }|.
      zabap2g_loop_at=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_reason
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      RETURN.
    ENDIF.
    DATA(l_table) = c_ir-groupings[ c_self-statement-index ]-table.
    IF c_self-key <> 0.
      l_table = zabap2g_lower=>by_key(
        EXPORTING
          dump      = i_dump
          statement = c_self-head
          id        = l_table
          node      = c_self-key
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_table ).
    c_self-statement-variable = l_table.
  ENDMETHOD.

  METHOD lower_field_symbol.
    DATA(l_symbol) = zabap2g_lower=>symbol_definition(
      dump = i_dump
      node = c_self-target-field_symbol
    ).
    IF line_exists( c_context-assigning[ table_line = l_symbol ] ).
      " behind this loop it points at the rows of this loop, in the body of the one around it
      APPEND l_symbol TO c_context-escaped.
    ENDIF.
    " while it is the target here, its name is no use of it outside the loop
    APPEND l_symbol TO c_context-assigning.
    DATA(l_target) = zabap2g_lower=>field_symbol_target(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-target-field_symbol
        list      = c_self-list
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    DELETE c_context-assigning INDEX lines( c_context-assigning ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_target ).
    c_self-statement-target = l_target.
    c_self-statement-options = ` assigning`.
    IF c_self-target-unassigns = abap_true AND c_self-is_group = abap_false.
      " a group has at least one member, so LOOP AT GROUP never unassigns
      c_self-statement-options = ` assigning unassign`.
    ENDIF.
    DATA(l_table_type) = zabap2g_loop_at=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_table) = c_ir-tables[ l_table_type ].
    IF c_self-is_group = abap_true OR c_self-group_by <> 0.
      l_table-pointed = abap_true.
    ELSE.
      " the uses of the field symbol decide whether it is a plain pointer
      l_table-written = abap_true.
      c_self-pointer-symbol = l_symbol.
    ENDIF.
    MODIFY c_ir-tables FROM l_table INDEX l_table_type.
  ENDMETHOD.

  METHOD lower_reference.
    DATA(l_target) = zabap2g_lower=>reference_target(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-target-reference
        list      = c_self-list
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_target ).
    c_self-statement-target = l_target.
    c_self-statement-options = ` assigning`.
    DATA(l_table_type) = zabap2g_loop_at=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_table) = c_ir-tables[ l_table_type ].
    l_table-pointed = abap_true.
    MODIFY c_ir-tables FROM l_table INDEX l_table_type.
  ENDMETHOD.

  METHOD lower_work_area.
    DATA(l_target) = zabap2g_lower=>work_target(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-target-work_area
        list      = c_self-list
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_target ).
    c_self-statement-target = l_target.
    IF zabap2g_ir=>is_invalid( i_self = c_ir i_source = l_target ) = abap_true.
      RETURN.
    ENDIF.
    DATA(l_work_area) = c_ir-sources[ l_target ].
    DATA(l_table_type) = zabap2g_loop_at=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_table) = c_ir-tables[ l_table_type ].
    IF zabap2g_row_target=>has_row_type(
      i_ir        = c_ir
      i_table     = l_table
      i_work_area = l_work_area
    ) = abap_true.
      RETURN.
    ENDIF.
    zabap2g_row_target=>convert(
      EXPORTING
        i_table     = l_table
        i_work_area = l_target
        i_name      = `%row`
      IMPORTING
        e_conversion = DATA(l_conversion)
      CHANGING
        c_ir = c_ir
    ).
    c_self-statement-value = l_conversion-row.
    c_self-statement-expression = l_conversion-moves.
    IF l_conversion-reason IS NOT INITIAL.
      zabap2g_loop_at=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_conversion-reason
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_start.
    IF i_node = 0.
      RETURN.
    ENDIF.
    DATA(l_position) = zabap2g_lower=>position_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = i_node
        list      = c_self-list
      CHANGING
        ir          = c_ir
        context     = c_context
        conversions = c_self-statement-otherwise
    ).
    IF l_position <> 0
        AND c_self-to <> 0
        AND zabap2g_lower=>calls_method(
          dump    = i_dump
          node    = c_self-to
          context = c_context
        ) = abap_true.
      CASE c_ir-sources[ l_position ]-kind.
      WHEN `calculation` OR `call` OR `string_function`.
        " computed before the call behind TO
        l_position = zabap2g_lower=>taken_once(
          EXPORTING
            dump      = i_dump
            statement = c_self-head
            id        = l_position
            list      = c_self-list
          CHANGING
            ir      = c_ir
            context = c_context
        ).
      ENDCASE.
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_position ).
    zabap2g_ir=>add_argument(
      EXPORTING
        i_source = l_position
        i_kind   = i_kind
      CHANGING
        c_self      = c_ir
        c_statement = c_self-statement
    ).
  ENDMETHOD.

  METHOD lower_end.
    IF c_self-to = 0.
      RETURN.
    ENDIF.
    DATA(l_conversions) = 0.
    DATA(l_position) = zabap2g_lower=>position_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-to
        list      = c_self-list
      CHANGING
        ir          = c_ir
        context     = c_context
        conversions = l_conversions
    ).
    IF l_position <> 0.
      IF zabap2g_lower=>read_again(
        ir          = c_ir
        dump        = i_dump
        node        = c_self-to
        id          = l_position
        conversions = l_conversions
      ) = abap_true.
        c_self-statement-pass = l_conversions.
      ELSEIF l_conversions <> 0.
        zabap2g_loop_at=>convert_end_once(
          EXPORTING
            i_conversions = l_conversions
          CHANGING
            c_self = c_self
            c_ir   = c_ir
        ).
      ELSE.
        l_position = zabap2g_lower=>taken_once(
          EXPORTING
            dump      = i_dump
            statement = c_self-head
            id        = l_position
            list      = c_self-list
          CHANGING
            ir      = c_ir
            context = c_context
        ).
      ENDIF.
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_position ).
    CASE c_ir-sources[ l_position ]-kind.
    WHEN `literal` OR `variable` OR `component` OR `system_field` OR `calculation` OR `invalid`.
      zabap2g_ir=>add_argument(
        EXPORTING
          i_source = l_position
          i_kind   = `to`
        CHANGING
          c_self      = c_ir
          c_statement = c_self-statement
      ).
    WHEN OTHERS.
      zabap2g_loop_at=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = `TO with this operand of type i is not compiled yet`
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDCASE.
  ENDMETHOD.

  METHOD convert_end_once.
    DATA(l_first) = c_ir-lists[ i_conversions ]-first.
    DATA(l_conversion) = c_ir-statements[ l_first ].
    l_conversion-next = 0.
    IF c_self-statement-otherwise = 0.
      c_self-statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    ENDIF.
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-statement-otherwise
        statement = l_conversion
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_condition.
    IF c_self-condition = 0.
      RETURN.
    ENDIF.
    DATA(l_table_type) = zabap2g_loop_at=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_is_compiled) = zabap2g_lower=>where_condition(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        node      = c_self-condition
        table     = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
        row     = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-target ).
      RETURN.
    ENDIF.
    DATA(l_moves) = c_self-statement-otherwise.
    zabap2g_lower=>freeze_condition(
      EXPORTING
        dump      = i_dump
        statement = c_self-head
        id        = c_self-statement-condition
        row       = c_self-statement-label
        list      = c_self-list
      CHANGING
        ir    = c_ir
        moves = l_moves
    ).
    IF c_self-is_group = abap_false.
      zabap2g_lower=>where_key(
        EXPORTING
          table = l_table_type
          list  = c_self-list
        CHANGING
          ir        = c_ir
          statement = c_self-statement
          moves     = l_moves
      ).
    ENDIF.
    c_self-statement-otherwise = l_moves.
  ENDMETHOD.

  METHOD lower_groups.
    IF c_self-is_group = abap_false.
      c_ir-loops = c_ir-loops + 1.
      c_self-statement-index = c_ir-loops.
    ENDIF.
    DATA(l_table_type) = zabap2g_loop_at=>table_type( i_self = c_self i_ir = c_ir ).
    APPEND l_table_type TO c_context-looped.
    DATA(l_parts) = zabap2g_tree=>children( i_dump = i_dump i_node = c_self-group_by ).
    DATA(l_body) = 0.
    DATA(l_is_compiled) = zabap2g_lower=>group_by(
      EXPORTING
        dump      = i_dump
        node      = c_self-node
        loop_node = c_self-head
        parts     = l_parts
        group     = 0
        list      = c_self-list
        rows      = c_self-statement
      CHANGING
        ir      = c_ir
        context = c_context
        body    = l_body
    ).
    DELETE c_context-looped INDEX lines( c_context-looped ).
    IF l_is_compiled = abap_false.
      zabap2g_lower=>blocks_inside(
        EXPORTING
          dump = i_dump
          node = c_self-node
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_body.
    DATA(l_table) = c_ir-sources[ c_self-statement-variable ].
    DATA(l_is_converted) = xsdbool( c_self-statement-expression <> 0 ).
    DATA(l_loop) = VALUE zabap2g_lower=>ty_loop_key(
      name      = l_table-name
      table     = l_table-table
      converted = l_is_converted
      grouped   = c_self-is_group
    ).
    IF c_self-is_group = abap_true.
      l_loop-number = -1.
    ELSE.
      c_ir-loops = c_ir-loops + 1.
      c_self-statement-index = c_ir-loops.
      l_loop-number = c_ir-loops.
    ENDIF.
    APPEND l_table-table TO c_context-looped.
    APPEND l_loop TO c_context-loop_keys.
    IF c_self-pointer-symbol <> 0.
      APPEND c_self-pointer-symbol TO c_context-assigning.
    ENDIF.
    c_self-statement-body = zabap2g_lower=>loop_body(
      EXPORTING
        dump = i_dump
        node = c_self-node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF c_self-pointer-symbol <> 0.
      DELETE c_context-assigning INDEX lines( c_context-assigning ).
      c_self-pointer-name = c_ir-sources[ c_self-statement-target ]-name.
      c_self-pointer-table = l_table-table.
      c_self-pointer-last_statement = lines( c_ir-statements ).
      c_self-pointer-last_source = lines( c_ir-sources ).
      APPEND c_self-pointer TO c_context-loop_pointers.
    ENDIF.
    DELETE c_context-looped INDEX lines( c_context-looped ).
    DELETE c_context-loop_keys INDEX lines( c_context-loop_keys ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-list
        statement = c_self-statement
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD refuse.
    zabap2g_context=>statement_not_compiled(
      EXPORTING
        i_dump   = i_dump
        i_node   = c_self-head
        i_reason = i_reason
      CHANGING
        c_self = c_context
    ).
    zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-target ).
  ENDMETHOD.

  METHOD table_type.
    r_result = i_ir-sources[ i_self-statement-variable ]-table.
  ENDMETHOD.

  METHOD has_invalid.
    DATA(l_operands) = VALUE zabap2g_ir=>ty_ids(
      ( i_self-statement-variable )
      ( i_self-statement-target )
    ).
    DATA(l_next) = i_self-statement-arguments.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      APPEND l_argument-source TO l_operands.
      l_next = l_argument-next.
    ENDWHILE.
    LOOP AT l_operands INTO DATA(l_operand).
      IF zabap2g_ir=>is_invalid( i_self = i_ir i_source = l_operand ) = abap_true.
        r_result = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
