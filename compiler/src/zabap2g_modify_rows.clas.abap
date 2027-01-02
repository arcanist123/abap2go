"! The statement MODIFY for rows of an internal table: its parts as they are written, and its
"! lowering.
CLASS zabap2g_modify_rows DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The parts of the statement. Those of type i are nodes of the syntax tree, 0 for what is not
  "! written.
  TYPES BEGIN OF t_self.
    TYPES table TYPE i.
    TYPES key   TYPE i.
    "! MODIFY TABLE: the row is the one with the key of the work area.
    TYPES is_table_key TYPE abap_bool.
    TYPES work_area    TYPE i.
    TYPES index        TYPE i.
    TYPES transported  TYPE zabap2g_row_search=>t_names.
    TYPES condition    TYPE i.
    "! What points at the changed row afterwards.
    TYPES field_symbol TYPE i.
    TYPES reference    TYPE i.
    TYPES unassigns    TYPE abap_bool.
    "! The keyword that says what the next operands are.
    TYPES addition TYPE string.
    "! There is something that is none of the other parts.
    TYPES has_unknown TYPE abap_bool.
    "! The statement in the syntax tree, the list that it is appended to, and what is appended.
    TYPES node      TYPE i.
    TYPES list      TYPE i.
    TYPES statement TYPE zabap2g_ir=>ty_statement.
  TYPES END OF t_self.
  "! Takes the statement at a node apart, which is to be appended to a list.
  CLASS-METHODS parse
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_list TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_modify_rows=>t_self.
  "! Appends the statement to its list, or adds the findings why it is not compiled.
  CLASS-METHODS lower
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  CLASS-METHODS add_word
    IMPORTING
      i_word TYPE string
    CHANGING
      c_self TYPE zabap2g_modify_rows=>t_self.
  CLASS-METHODS add_expression
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_modify_rows=>t_self.
  CLASS-METHODS add_target
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_modify_rows=>t_self.
  CLASS-METHODS add_source
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_modify_rows=>t_self.
  "! Whether all parts are known and belong together.
  CLASS-METHODS is_compiled
    IMPORTING
      i_self TYPE zabap2g_modify_rows=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS has_result
    IMPORTING
      i_self TYPE zabap2g_modify_rows=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS lower_table
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_parts
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! How the rows are found: by an index, a key or a condition, or as the current row of a loop.
  CLASS-METHODS lower_search
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_work_area
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! A whole row that is found by its line number. The work area can have another type then, and is
  "! converted.
  CLASS-METHODS lower_whole_row
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_transported
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The operands of WHERE that are not from the row are evaluated once, ahead of the search.
  CLASS-METHODS lower_condition
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_result
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_modify_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS table_type
    IMPORTING
      i_self TYPE zabap2g_modify_rows=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS has_invalid
    IMPORTING
      i_self TYPE zabap2g_modify_rows=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_modify_rows IMPLEMENTATION.
  METHOD parse.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    r_result-node = i_node.
    r_result-list = i_list.
    " behind MODIFY
    LOOP AT l_children INTO DATA(l_child) FROM 2.
      IF i_dump-nodes[ l_child ]-level = `token`.
        DATA(l_word) = zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
        zabap2g_modify_rows=>add_word(
          EXPORTING
            i_word = l_word
          CHANGING
            c_self = r_result
        ).
      ELSE.
        zabap2g_modify_rows=>add_expression(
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
    WHEN `FROM` OR `INDEX` OR `TRANSPORTING` OR `WHERE` OR `USING` OR `ASSIGNING` OR `REFERENCE`.
      c_self-addition = i_word.
    WHEN `TABLE`.
      c_self-is_table_key = abap_true.
    WHEN `KEY`.
      IF c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `INTO`.
      IF c_self-addition <> `REFERENCE`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `UNASSIGN`.
      c_self-unassigns = abap_true.
    WHEN `ELSE` OR `.`.
      RETURN.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_expression.
    CASE i_dump-nodes[ i_node ]-kind.
    WHEN `Target`.
      zabap2g_modify_rows=>add_target(
        EXPORTING
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `Source`.
      zabap2g_modify_rows=>add_source(
        EXPORTING
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `FSTarget`.
      c_self-field_symbol = i_node.
      IF c_self-addition <> `ASSIGNING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `SimpleName`.
      c_self-key = i_node.
      IF c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `ComponentChainSimple`.
      DATA(l_name) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
      APPEND l_name TO c_self-transported.
      IF c_self-addition <> `TRANSPORTING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `ComponentCond`.
      c_self-condition = i_node.
      IF c_self-addition <> `WHERE`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN OTHERS.
      " a dynamic condition, key or component
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_target.
    IF c_self-table = 0 AND c_self-addition IS INITIAL.
      c_self-table = i_node.
    ELSEIF c_self-reference = 0 AND c_self-addition = `REFERENCE`.
      c_self-reference = i_node.
    ELSE.
      c_self-has_unknown = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD add_source.
    CASE c_self-addition.
    WHEN `FROM`.
      c_self-work_area = i_node.
    WHEN `INDEX`.
      c_self-index = i_node.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD is_compiled.
    IF i_self-has_unknown = abap_true OR i_self-table = 0 OR i_self-work_area = 0.
      RETURN.
    ENDIF.
    IF i_self-is_table_key = abap_true.
      r_result = xsdbool( i_self-index = 0 AND i_self-condition = 0 ).
    ELSEIF i_self-condition <> 0.
      " several rows, so that there is no single one to point at
      r_result = xsdbool(
        i_self-index = 0
        AND i_self-transported IS NOT INITIAL
        AND zabap2g_modify_rows=>has_result( i_self ) = abap_false
      ).
    ELSE.
      r_result = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD has_result.
    r_result = xsdbool( i_self-field_symbol <> 0 OR i_self-reference <> 0 ).
  ENDMETHOD.

  METHOD lower.
    IF zabap2g_modify_rows=>is_compiled( c_self ) = abap_false.
      DATA(l_reason) = |only MODIFY itab FROM wa [INDEX idx], |
        && |MODIFY TABLE itab FROM wa, |
        && |each with ASSIGNING or REFERENCE INTO, |
        && |and MODIFY itab FROM wa TRANSPORTING ... WHERE ... are compiled yet|.
      zabap2g_context=>statement_not_compiled(
        EXPORTING
          i_dump   = i_dump
          i_node   = c_self-node
          i_reason = l_reason
        CHANGING
          c_self = c_context
      ).
      RETURN.
    ENDIF.
    zabap2g_modify_rows=>lower_table(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_modify_rows=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      " without the type of the rows nothing else can be checked
      RETURN.
    ENDIF.
    zabap2g_modify_rows=>lower_parts(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_modify_rows=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_false.
      zabap2g_ir=>append_statement(
        EXPORTING
          list      = c_self-list
          statement = c_self-statement
        CHANGING
          ir = c_ir
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_table.
    DATA(l_table) = zabap2g_lower=>table_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-table
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF l_table <> 0 AND c_self-key <> 0.
      l_table = zabap2g_lower=>by_key(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          id        = l_table
          node      = c_self-key
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_table ).
    c_self-statement = VALUE #( kind = `modify` variable = l_table ).
  ENDMETHOD.

  METHOD lower_parts.
    zabap2g_modify_rows=>lower_search(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    zabap2g_modify_rows=>lower_work_area(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF c_self-transported IS NOT INITIAL.
      zabap2g_modify_rows=>lower_transported(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF c_self-condition <> 0.
      zabap2g_modify_rows=>lower_condition(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF zabap2g_modify_rows=>has_result( c_self ) = abap_true.
      zabap2g_modify_rows=>lower_result(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_search.
    IF c_self-is_table_key = abap_true.
      c_self-statement-options = ` table`.
    ELSEIF c_self-condition <> 0.
      c_self-statement-options = ` where`.
    ELSEIF c_self-index = 0.
      c_self-statement-options = ` index current`.
    ELSE.
      c_self-statement-options = ` index`.
      c_self-statement-index = zabap2g_lower=>position_operand(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          node      = c_self-index
          list      = c_self-list
        CHANGING
          ir          = c_ir
          context     = c_context
          conversions = c_self-statement-otherwise
      ).
      zabap2g_ir=>take_missing_as_invalid(
        CHANGING
          c_self   = c_ir
          c_source = c_self-statement-index
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_work_area.
    IF c_self-is_table_key = abap_false AND c_self-condition = 0 AND c_self-transported IS INITIAL.
      zabap2g_modify_rows=>lower_whole_row(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      RETURN.
    ENDIF.
    DATA(l_table_type) = zabap2g_modify_rows=>table_type( i_self = c_self i_ir = c_ir ).
    c_self-statement-value = zabap2g_lower=>row_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-work_area
        table     = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
  ENDMETHOD.

  METHOD lower_whole_row.
    zabap2g_context=>set_place(
      EXPORTING
        i_place = `operand`
      CHANGING
        c_self = c_context
    ).
    DATA(l_table_type) = zabap2g_modify_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_is_compiled) = zabap2g_lower=>row_value(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-work_area
        table     = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
        row     = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_transported.
    c_self-statement-options = |{ c_self-statement-options } transporting|.
    DATA(l_table_type) = zabap2g_modify_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_work_area) = c_self-statement-value.
    DATA(l_is_compiled) = zabap2g_lower=>component_arguments(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        names     = c_self-transported
        kind      = `transport`
        table     = l_table_type
        source    = l_work_area
      CHANGING
        ir      = c_ir
        context = c_context
        row     = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_condition.
    DATA(l_table_type) = zabap2g_modify_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_is_compiled) = zabap2g_lower=>where_condition(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-condition
        table     = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
        row     = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
      RETURN.
    ENDIF.
    DATA(l_moves) = c_self-statement-body.
    zabap2g_lower=>freeze_condition(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        id        = c_self-statement-condition
        row       = c_self-statement-label
        list      = c_self-list
      CHANGING
        ir    = c_ir
        moves = l_moves
    ).
    zabap2g_lower=>where_key(
      EXPORTING
        table = l_table_type
        list  = c_self-list
      CHANGING
        ir        = c_ir
        statement = c_self-statement
        moves     = l_moves
    ).
    c_self-statement-body = l_moves.
  ENDMETHOD.

  METHOD lower_result.
    DATA(l_table_type) = zabap2g_modify_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_is_compiled) = zabap2g_lower=>result_argument(
      EXPORTING
        dump           = i_dump
        node           = c_self-node
        list           = c_self-list
        symbol_node    = c_self-field_symbol
        reference_node = c_self-reference
        else_unassign  = c_self-unassigns
        table          = l_table_type
      CHANGING
        ir        = c_ir
        context   = c_context
        statement = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
    ENDIF.
  ENDMETHOD.

  METHOD table_type.
    r_result = i_ir-sources[ i_self-statement-variable ]-table.
  ENDMETHOD.

  METHOD has_invalid.
    DATA(l_statement) = i_self-statement.
    r_result = xsdbool(
      zabap2g_ir=>is_invalid( i_self = i_ir i_source = l_statement-variable ) = abap_true
      OR zabap2g_ir=>is_invalid( i_self = i_ir i_source = l_statement-index ) = abap_true
      OR zabap2g_ir=>is_invalid( i_self = i_ir i_source = l_statement-value ) = abap_true
    ).
  ENDMETHOD.
ENDCLASS.
