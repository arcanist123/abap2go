"! GROUP BY of LOOP AT, and FOR GROUPS: the loop over the groups, and how the rows get into them.
"! The statement that reads the rows is given, a loop or members without a body.
CLASS zabap2g_group_by DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  TYPES BEGIN OF t_self.
    "! The operands of the key, nodes of the syntax tree.
    TYPES operands TYPE zabap2g_ir=>ty_ids.
    TYPES key      TYPE zabap2g_group_key=>t_self.
    "! Where the group is put, for LOOP AT only, and whether that is declared in place.
    TYPES target    TYPE zabap2g_row_target=>t_self.
    TYPES is_inline TYPE abap_bool.
    "! There is something that is none of the other parts.
    TYPES has_unknown TYPE abap_bool.
    "! The statement with the GROUP BY in the syntax tree.
    TYPES head TYPE i.
    "! Reads the rows.
    TYPES rows TYPE zabap2g_ir=>ty_statement.
    "! The list that the loop over the groups is appended to, and that loop.
    TYPES list      TYPE i.
    TYPES statement TYPE zabap2g_ir=>ty_statement.
    TYPES grouping  TYPE zabap2g_ir=>ty_grouping.
    "! What the statements in the body see of the loop.
    TYPES loop TYPE zabap2g_lower=>ty_loop_key.
  TYPES END OF t_self.
  "! Takes what stands behind GROUP BY apart. i_list is for the loop.
  CLASS-METHODS parse
    IMPORTING
      i_dump  TYPE zabap2g_dump=>ty_dump
      i_head  TYPE i
      i_parts TYPE zabap2g_ir=>ty_ids
      i_list  TYPE i
      i_rows  TYPE zabap2g_ir=>ty_statement
    RETURNING
      VALUE(r_result) TYPE zabap2g_group_by=>t_self.
  "! Appends the loop over the groups with its body, that of the node, or adds the findings why it
  "! is not compiled. The statements of the body are lowered either way, for their findings.
  CLASS-METHODS lower_loop
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Appends the loop of a FOR GROUPS. i_group is the variable of the group, 0 for none. The list
  "! e_body runs for each group; it is 0, with a finding, where the loop is not compiled. The loop
  "! stays in the context until the whole expression is lowered.
  CLASS-METHODS lower_iteration
    IMPORTING
      i_dump  TYPE zabap2g_dump=>ty_dump
      i_group TYPE i
    EXPORTING
      e_body TYPE i
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  CLASS-METHODS add_word
    IMPORTING
      i_word TYPE string
    CHANGING
      c_self TYPE zabap2g_group_by=>t_self.
  CLASS-METHODS add_expression
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_group_by=>t_self.
  "! Everything but the body.
  CLASS-METHODS lower
    IMPORTING
      i_dump  TYPE zabap2g_dump=>ty_dump
      i_group TYPE i
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_target
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Sets the name that the group has in the body.
  CLASS-METHODS bind_target
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_key
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The type of the target, or of what it points at; initial where there is no target.
  CLASS-METHODS target_type
    IMPORTING
      i_self TYPE zabap2g_group_by=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE zabap2g_ir=>ty_source.
  "! The loop, which starts with the statement that reads the rows and puts each into its group.
  CLASS-METHODS lower_rows
    CHANGING
      c_self TYPE zabap2g_group_by=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  "! Appends a statement that makes the target of a loop, 0 for none, initial: a variable is
  "! cleared, a field symbol that the loop assigns is unassigned.
  CLASS-METHODS release_target
    IMPORTING
      i_target      TYPE i
      i_is_assigned TYPE abap_bool
      i_list        TYPE i
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS refuse
    IMPORTING
      i_dump   TYPE zabap2g_dump=>ty_dump
      i_reason TYPE string
    CHANGING
      c_self    TYPE zabap2g_group_by=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS has_invalid
    IMPORTING
      i_self TYPE zabap2g_group_by=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_group_by IMPLEMENTATION.
  METHOD parse.
    r_result-head = i_head.
    r_result-list = i_list.
    r_result-rows = i_rows.
    r_result-grouping-members = abap_true.
    LOOP AT i_parts INTO DATA(l_part).
      IF i_dump-nodes[ l_part ]-level = `token`.
        DATA(l_word) = zabap2g_tree=>word( i_dump = i_dump i_node = l_part ).
        zabap2g_group_by=>add_word(
          EXPORTING
            i_word = l_word
          CHANGING
            c_self = r_result
        ).
      ELSE.
        zabap2g_group_by=>add_expression(
          EXPORTING
            i_dump = i_dump
            i_node = l_part
          CHANGING
            c_self = r_result
        ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_word.
    CASE i_word.
    WHEN `(`.
      c_self-key-is_built = abap_true.
    WHEN `ASCENDING` OR `DESCENDING`.
      c_self-key-is_ordered = abap_true.
      c_self-grouping-order = to_lower( i_word ).
    WHEN `WITHOUT`.
      c_self-grouping-members = abap_false.
    WHEN `TEXT`.
      c_self-grouping-text = abap_true.
    WHEN OTHERS.
      IF i_word <> `)` AND i_word <> `MEMBERS` AND i_word <> `AS`.
        c_self-has_unknown = abap_true.
      ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD add_expression.
    CASE i_dump-nodes[ i_node ]-kind.
    WHEN `Source` OR `LoopGroupByComponent`.
      APPEND i_node TO c_self-operands.
    WHEN `LoopGroupByTarget`.
      c_self-target = zabap2g_row_target=>parse( i_dump = i_dump i_node = i_node ).
      IF c_self-target-is_unknown = abap_true.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD lower_loop.
    zabap2g_group_by=>lower(
      EXPORTING
        i_dump  = i_dump
        i_group = 0
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_group_by=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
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
    IF c_self-grouping-target <> 0.
      DATA(l_leave) = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
      zabap2g_group_by=>release_target(
        EXPORTING
          i_target      = c_self-grouping-target
          i_is_assigned = c_self-grouping-assigning
          i_list        = l_leave
        CHANGING
          c_ir = c_ir
      ).
      c_ir-groupings[ c_self-statement-index ]-leave = l_leave.
    ENDIF.
    APPEND c_self-loop TO c_context-loop_keys.
    c_self-statement-body = zabap2g_lower=>loop_body(
      EXPORTING
        dump = i_dump
        node = i_node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    DELETE c_context-loop_keys INDEX lines( c_context-loop_keys ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-list
        statement = c_self-statement
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_iteration.
    e_body = 0.
    zabap2g_group_by=>lower(
      EXPORTING
        i_dump  = i_dump
        i_group = i_group
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_group_by=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      RETURN.
    ENDIF.
    APPEND c_self-loop TO c_context-loop_keys.
    e_body = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    c_self-statement-body = e_body.
    c_self-statement-options = ` iteration`.
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-list
        statement = c_self-statement
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower.
    IF c_self-has_unknown = abap_true.
      zabap2g_group_by=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = `this GROUP BY is not compiled yet`
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      RETURN.
    ENDIF.
    " an operand of the key can have groupings of its own, which come behind this one
    APPEND c_self-grouping TO c_ir-groupings.
    c_self-statement = VALUE #( kind = `group_loop` index = lines( c_ir-groupings ) ).
    c_self-grouping-table = c_self-rows-variable.
    IF c_self-rows-kind = `members`.
      c_self-grouping-outer = c_self-rows-index.
    ENDIF.
    LOOP AT c_self-operands INTO DATA(l_operand).
      zabap2g_group_key=>add_part(
        EXPORTING
          i_dump = i_dump
          i_head = c_self-head
          i_node = l_operand
        CHANGING
          c_self    = c_self-key
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDLOOP.
    c_self-grouping-target = i_group.
    zabap2g_group_by=>lower_target(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_group_by=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_false.
      zabap2g_group_by=>lower_key(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF zabap2g_group_by=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      RETURN.
    ENDIF.
    zabap2g_group_by=>lower_rows( CHANGING c_self = c_self c_ir = c_ir ).
    c_ir-groupings[ c_self-statement-index ] = c_self-grouping.
    DATA(l_table) = c_ir-sources[ c_self-rows-variable ].
    c_self-loop-name = l_table-name.
    c_self-loop-table = l_table-table.
    c_self-loop-number = -1.
    c_self-loop-grouped = abap_true.
    c_self-loop-grouping = c_self-statement-index.
  ENDMETHOD.

  METHOD lower_target.
    IF c_self-target-field_symbol <> 0.
      c_self-grouping-assigning = abap_true.
      c_self-grouping-target = zabap2g_lower=>field_symbol_target(
        EXPORTING
          dump      = i_dump
          statement = c_self-head
          node      = c_self-target-field_symbol
          list      = c_self-list
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ELSEIF c_self-target-reference <> 0.
      c_self-grouping-assigning = abap_true.
      c_self-grouping-target = zabap2g_lower=>reference_target(
        EXPORTING
          dump      = i_dump
          statement = c_self-head
          node      = c_self-target-reference
          list      = c_self-list
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ELSEIF c_self-target-work_area <> 0.
      DATA(l_declaration) = zabap2g_tree=>child_of_kind(
        i_dump  = i_dump
        i_node  = c_self-target-work_area
        i_level = `expression`
        i_kind  = `InlineData`
      ).
      c_self-is_inline = xsdbool( l_declaration <> 0 ).
      c_self-grouping-target = zabap2g_lower=>work_target(
        EXPORTING
          dump      = i_dump
          statement = c_self-head
          node      = c_self-target-work_area
          list      = c_self-list
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ELSEIF c_self-grouping-target <> 0.
      " the variable of a FOR GROUPS
      DATA(l_name) = c_ir-sources[ c_self-grouping-target ]-name.
      c_self-is_inline = abap_true.
      c_self-grouping-assigning = zabap2g_lower=>is_field_symbol( l_name ).
    ENDIF.
    IF zabap2g_row_target=>is_written( c_self-target ) = abap_true.
      zabap2g_ir=>take_missing_as_invalid(
        CHANGING
          c_self   = c_ir
          c_source = c_self-grouping-target
      ).
    ENDIF.
    IF zabap2g_ir=>is_invalid( i_self = c_ir i_source = c_self-grouping-target ) = abap_false.
      zabap2g_group_by=>bind_target(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD bind_target.
    IF c_self-grouping-target = 0.
      " the target of the rows has the first row of the group
      IF c_self-rows-target <> 0.
        c_self-loop-group = c_ir-sources[ c_self-rows-target ]-name.
      ENDIF.
      RETURN.
    ENDIF.
    c_self-loop-group = c_ir-sources[ c_self-grouping-target ]-name.
    c_self-loop-bound = c_self-grouping-assigning.
    IF c_self-grouping-assigning = abap_true
        AND zabap2g_lower=>plain_name( c_self-loop-group ) <> c_self-loop-group.
      DATA(l_reason) = |a group assigned to a field symbol or a reference that another |
        && |procedure uses too is not compiled yet|.
      zabap2g_group_by=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_reason
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_key.
    DATA(l_target) = zabap2g_group_by=>target_type( i_self = c_self i_ir = c_ir ).
    zabap2g_group_key=>declare(
      EXPORTING
        i_list   = c_context-declare
        i_name   = |%key{ c_self-statement-index }|
        i_target = l_target
      CHANGING
        c_self = c_self-key
        c_ir   = c_ir
    ).
    c_self-grouping-key = c_self-key-source.
    c_self-grouping-keys = c_self-key-table.
    c_self-grouping-size = c_self-key-size.
    c_self-grouping-index = c_self-key-index.
    IF c_self-grouping-target = 0.
      RETURN.
    ENDIF.
    DATA(l_is_same) = zabap2g_lower=>same_type( ir = c_ir a = c_self-key-variable b = l_target ).
    DATA(l_reason) = ``.
    IF c_self-grouping-assigning = abap_true.
      IF l_is_same = abap_false.
        l_reason = `a target that points at another type than that of the key is not compiled yet`.
      ENDIF.
    ELSEIF l_is_same = abap_false AND c_self-is_inline = abap_true.
      l_reason = `the type the inline declaration has is not that of the key`.
    ELSE.
      c_self-grouping-moves = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
      zabap2g_group_key=>move_to(
        EXPORTING
          i_self   = c_self-key
          i_target = c_self-grouping-target
          i_list   = c_self-grouping-moves
        IMPORTING
          e_reason = l_reason
        CHANGING
          c_ir = c_ir
      ).
    ENDIF.
    IF l_reason IS NOT INITIAL.
      zabap2g_group_by=>refuse(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_reason
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD target_type.
    IF i_self-grouping-target = 0.
      RETURN.
    ENDIF.
    r_result = i_ir-sources[ i_self-grouping-target ].
    IF i_self-target-reference <> 0.
      DATA(l_reference) = i_ir-references[ r_result-table ].
      r_result-type = l_reference-type.
      r_result-length = l_reference-length.
      r_result-decimals = l_reference-decimals.
      r_result-structure = l_reference-structure.
      r_result-table = l_reference-table.
    ENDIF.
  ENDMETHOD.

  METHOD lower_rows.
    DATA(l_rows) = c_self-rows.
    l_rows-options = |{ l_rows-options } grouping|.
    l_rows-body = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    zabap2g_group_key=>fill(
      EXPORTING
        i_self = c_self-key
        i_list = l_rows-body
      CHANGING
        c_ir = c_ir
    ).
    DATA(l_add) = VALUE zabap2g_ir=>ty_statement(
      kind  = `group_add`
      index = c_self-statement-index
    ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = l_rows-body
        statement = l_add
      CHANGING
        ir = c_ir
    ).
    c_self-statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    c_self-grouping-rows = zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-statement-otherwise
        statement = l_rows
      CHANGING
        ir = c_ir
    ).
    IF c_self-grouping-target = 0.
      RETURN.
    ENDIF.
    " the target of the rows is initial in the first pass already
    c_self-grouping-start = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    DATA(l_is_assigned) = zabap2g_ir=>has_option( i_statement = l_rows i_option = `assigning` ).
    zabap2g_group_by=>release_target(
      EXPORTING
        i_target      = l_rows-target
        i_is_assigned = l_is_assigned
        i_list        = c_self-grouping-start
      CHANGING
        c_ir = c_ir
    ).
  ENDMETHOD.

  METHOD release_target.
    IF i_target = 0.
      RETURN.
    ENDIF.
    DATA(l_statement) = VALUE zabap2g_ir=>ty_statement( kind = `clear` variable = i_target ).
    DATA(l_target) = c_ir-sources[ i_target ].
    DATA(l_is_symbol) = xsdbool(
      zabap2g_lower=>is_field_symbol( l_target-name ) = abap_true
      AND l_target-kind = `variable`
    ).
    " a field symbol is unassigned, also one that points at a data reference; REFERENCE INTO clears
    " the reference, which it writes through a field symbol
    IF i_is_assigned = abap_true
        AND l_target-write = abap_false
        AND ( l_target-type <> `dref` OR l_is_symbol = abap_true ).
      l_statement-kind = `assign`.
    ENDIF.
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = i_list
        statement = l_statement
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
    zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-key-source ).
  ENDMETHOD.

  METHOD has_invalid.
    r_result = xsdbool(
      zabap2g_ir=>is_invalid( i_self = i_ir i_source = i_self-key-source ) = abap_true
      OR zabap2g_ir=>is_invalid( i_self = i_ir i_source = i_self-grouping-target ) = abap_true
    ).
  ENDMETHOD.
ENDCLASS.
