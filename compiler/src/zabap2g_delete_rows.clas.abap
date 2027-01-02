"! The statement DELETE for rows of an internal table: its parts as they are written, and its
"! lowering.
CLASS zabap2g_delete_rows DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The parts of the statement. Those of type i are nodes of the syntax tree, 0 for what is not
  "! written.
  TYPES BEGIN OF t_self.
    TYPES table TYPE i.
    TYPES key   TYPE i.
    "! DELETE TABLE: the row is given by a work area behind FROM, or by its table key.
    TYPES is_table_key TYPE abap_bool.
    TYPES key_names    TYPE zabap2g_row_search=>t_names.
    TYPES key_values   TYPE zabap2g_ir=>ty_ids.
    TYPES index        TYPE i.
    "! The work area of DELETE TABLE, or the first line.
    TYPES from      TYPE i.
    TYPES to        TYPE i.
    TYPES step      TYPE i.
    TYPES condition TYPE i.
    "! DELETE ADJACENT DUPLICATES, and the components behind COMPARING.
    TYPES is_duplicates TYPE abap_bool.
    TYPES compared      TYPE zabap2g_row_search=>t_names.
    TYPES compares_all  TYPE abap_bool.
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
      VALUE(r_result) TYPE zabap2g_delete_rows=>t_self.
  "! Appends the statement to its list, or adds the findings why it is not compiled.
  CLASS-METHODS lower
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  CLASS-METHODS add_word
    IMPORTING
      i_word TYPE string
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  CLASS-METHODS add_expression
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  CLASS-METHODS add_table
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  CLASS-METHODS add_source
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  CLASS-METHODS add_key_component
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  CLASS-METHODS add_subfield
    IMPORTING
      i_text TYPE string
    CHANGING
      c_self TYPE zabap2g_delete_rows=>t_self.
  "! Whether all parts are known and belong together.
  CLASS-METHODS is_compiled
    IMPORTING
      i_self TYPE zabap2g_delete_rows=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Whether a part is written that only the form for several rows has: TO, STEP or WHERE.
  CLASS-METHODS has_interval
    IMPORTING
      i_self TYPE zabap2g_delete_rows=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Whether it is the short form, for the current row of a loop.
  CLASS-METHODS is_current_row
    IMPORTING
      i_self TYPE zabap2g_delete_rows=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS lower_table
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Puts the table into slots if a single row is deleted in a loop over a table of its type. Where
  "! rows lie next to each other, every such DELETE moves all rows behind it.
  CLASS-METHODS avoid_moving_rows
    IMPORTING
      i_self    TYPE zabap2g_delete_rows=>t_self
      i_context TYPE zabap2g_lower=>ty_context
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS lower_rows
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_duplicates
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_work_area
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! A variable of the row type takes the operands of the key, also for an empty table.
  CLASS-METHODS lower_key
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_key_component
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_name TYPE string
      i_move TYPE zabap2g_row_search=>t_move
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Adds the source for a component of a row, 0 if it is not compiled as one of the key.
  CLASS-METHODS add_key_source
    IMPORTING
      i_row        TYPE i
      i_table_type TYPE i
      i_name       TYPE string
    EXPORTING
      e_source TYPE i
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS lower_index
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The rows from a line to a line, with or without a condition.
  CLASS-METHODS lower_interval
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! FROM, TO or STEP, as an argument of that kind. Nothing is added for the node 0.
  CLASS-METHODS lower_bound
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
      i_kind TYPE string
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The operands of WHERE that are not from the row are evaluated once, ahead of the search.
  CLASS-METHODS lower_condition
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_delete_rows=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS table_type
    IMPORTING
      i_self TYPE zabap2g_delete_rows=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS has_invalid
    IMPORTING
      i_self TYPE zabap2g_delete_rows=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_delete_rows IMPLEMENTATION.
  METHOD parse.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    r_result-node = i_node.
    r_result-list = i_list.
    " behind DELETE
    LOOP AT l_children INTO DATA(l_child) FROM 2.
      IF i_dump-nodes[ l_child ]-level = `token`.
        DATA(l_word) = zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
        zabap2g_delete_rows=>add_word(
          EXPORTING
            i_word = l_word
          CHANGING
            c_self = r_result
        ).
      ELSE.
        zabap2g_delete_rows=>add_expression(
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
    WHEN `FROM` OR `TO` OR `STEP` OR `INDEX` OR `WHERE` OR `WITH` OR `USING` OR `COMPARING`.
      c_self-addition = i_word.
    WHEN `TABLE`.
      " behind the table it is the one of WITH TABLE KEY
      IF c_self-table = 0.
        c_self-is_table_key = abap_true.
      ENDIF.
    WHEN `ADJACENT` OR `DUPLICATES`.
      c_self-is_duplicates = abap_true.
    WHEN `KEY`.
      IF c_self-addition <> `WITH` AND c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `COMPONENTS`.
      IF c_self-addition <> `WITH`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `ALL` OR `FIELDS`.
      IF c_self-addition = `COMPARING`.
        c_self-compares_all = abap_true.
      ELSE.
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
    WHEN `Target`.
      zabap2g_delete_rows=>add_table(
        EXPORTING
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `Source`.
      zabap2g_delete_rows=>add_source(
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
      IF c_self-addition <> `WITH` AND c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `ComponentCompare`.
      zabap2g_delete_rows=>add_key_component(
        EXPORTING
          i_dump = i_dump
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `SimpleFieldChain2`.
      DATA(l_name) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
      APPEND l_name TO c_self-compared.
      IF c_self-addition <> `COMPARING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `FieldOffset` OR `FieldLength`.
      DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
      zabap2g_delete_rows=>add_subfield(
        EXPORTING
          i_text = l_text
        CHANGING
          c_self = c_self
      ).
    WHEN OTHERS.
      " a dynamic condition, key or component
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_table.
    IF c_self-table <> 0.
      c_self-has_unknown = abap_true.
      RETURN.
    ENDIF.
    c_self-table = i_node.
    " the FROM of ADJACENT DUPLICATES FROM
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
    WHEN `INDEX`.
      c_self-index = i_node.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_key_component.
    IF c_self-addition <> `WITH`.
      c_self-has_unknown = abap_true.
    ENDIF.
    DATA(l_parts) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    LOOP AT l_parts INTO DATA(l_part).
      DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = l_part ).
      CASE i_dump-nodes[ l_part ]-kind.
      WHEN `ComponentChainSimple`.
        APPEND l_text TO c_self-key_names.
      WHEN `Source`.
        APPEND l_part TO c_self-key_values.
      WHEN OTHERS.
        IF l_text <> `=`.
          c_self-has_unknown = abap_true.
        ENDIF.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_subfield.
    " an offset or a length belongs to the component in front of it
    DATA(l_last) = lines( c_self-compared ).
    IF c_self-addition <> `COMPARING` OR l_last = 0.
      c_self-has_unknown = abap_true.
      RETURN.
    ENDIF.
    c_self-compared[ l_last ] = c_self-compared[ l_last ] && i_text.
  ENDMETHOD.

  METHOD is_compiled.
    IF i_self-has_unknown = abap_true
        OR i_self-table = 0
        OR lines( i_self-key_names ) <> lines( i_self-key_values ).
      RETURN.
    ENDIF.
    DATA(l_has_key) = xsdbool( i_self-key_values IS NOT INITIAL ).
    DATA(l_has_from) = xsdbool( i_self-from <> 0 ).
    DATA(l_has_index) = xsdbool( i_self-index <> 0 ).
    DATA(l_has_interval) = zabap2g_delete_rows=>has_interval( i_self ).
    IF i_self-is_table_key = abap_true.
      r_result = xsdbool(
        i_self-is_duplicates = abap_false
        AND l_has_from <> l_has_key
        AND l_has_index = abap_false
        AND l_has_interval = abap_false
      ).
    ELSEIF l_has_key = abap_true.
      r_result = abap_false.
    ELSEIF i_self-is_duplicates = abap_true.
      r_result = xsdbool(
        l_has_from = abap_false
        AND l_has_index = abap_false
        AND l_has_interval = abap_false
      ).
    ELSEIF l_has_index = abap_true.
      r_result = xsdbool( l_has_from = abap_false AND l_has_interval = abap_false ).
    ELSE.
      " without a key, the short form could also be the DELETE for a database table
      r_result = xsdbool( l_has_from = abap_true OR l_has_interval = abap_true OR i_self-key <> 0 ).
    ENDIF.
  ENDMETHOD.

  METHOD has_interval.
    r_result = xsdbool( i_self-to <> 0 OR i_self-step <> 0 OR i_self-condition <> 0 ).
  ENDMETHOD.

  METHOD is_current_row.
    r_result = xsdbool(
      i_self-is_duplicates = abap_false
      AND i_self-is_table_key = abap_false
      AND i_self-index = 0
      AND i_self-from = 0
      AND zabap2g_delete_rows=>has_interval( i_self ) = abap_false
    ).
  ENDMETHOD.

  METHOD lower.
    IF zabap2g_delete_rows=>is_compiled( c_self ) = abap_false.
      DATA(l_reason) = |only DELETE itab INDEX idx, |
        && |DELETE TABLE itab FROM wa or WITH TABLE KEY, |
        && |DELETE itab with FROM, TO, STEP or WHERE |
        && |and DELETE ADJACENT DUPLICATES are compiled yet|.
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
    zabap2g_delete_rows=>lower_table(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_delete_rows=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      " without the type of the rows nothing else can be checked
      RETURN.
    ENDIF.
    zabap2g_delete_rows=>avoid_moving_rows(
      EXPORTING
        i_self    = c_self
        i_context = c_context
      CHANGING
        c_ir = c_ir
    ).
    zabap2g_delete_rows=>lower_rows(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_delete_rows=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_false.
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
    c_self-statement = VALUE #( kind = `delete` variable = l_table ).
  ENDMETHOD.

  METHOD avoid_moving_rows.
    IF i_self-index = 0
        AND i_self-is_table_key = abap_false
        AND zabap2g_delete_rows=>is_current_row( i_self ) = abap_false.
      RETURN.
    ENDIF.
    DATA(l_table_type) = zabap2g_delete_rows=>table_type( i_self = i_self i_ir = c_ir ).
    LOOP AT i_context-looped INTO DATA(l_looped).
      DATA(l_is_looped) = zabap2g_lower=>compatible_tables(
        ir = c_ir
        a  = l_looped
        b  = l_table_type
      ).
      IF l_is_looped = abap_true.
        zabap2g_ir=>set_slots(
          EXPORTING
            i_table = l_table_type
          CHANGING
            c_self = c_ir
        ).
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD lower_rows.
    IF c_self-is_duplicates = abap_true.
      zabap2g_delete_rows=>lower_duplicates(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-key_values IS NOT INITIAL.
      zabap2g_delete_rows=>lower_key(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-is_table_key = abap_true.
      zabap2g_delete_rows=>lower_work_area(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-index <> 0.
      zabap2g_delete_rows=>lower_index(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF zabap2g_delete_rows=>is_current_row( c_self ) = abap_true.
      c_self-statement-options = ` index current`.
    ELSE.
      zabap2g_delete_rows=>lower_interval(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_duplicates.
    c_self-statement-options = COND #(
      WHEN c_self-compares_all = abap_true THEN ` adjacent compare_all`
      ELSE ` adjacent`
    ).
    DATA(l_table_type) = zabap2g_delete_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_table) = c_self-statement-variable.
    DATA(l_is_compiled) = zabap2g_lower=>component_arguments(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        names     = c_self-compared
        kind      = `compare`
        table     = l_table_type
        source    = l_table
      CHANGING
        ir      = c_ir
        context = c_context
        row     = c_self-statement
    ).
    IF l_is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_work_area.
    c_self-statement-options = ` table from`.
    DATA(l_table_type) = zabap2g_delete_rows=>table_type( i_self = c_self i_ir = c_ir ).
    c_self-statement-value = zabap2g_lower=>row_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-from
        table     = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
  ENDMETHOD.

  METHOD lower_key.
    c_self-statement-options = ` table key`.
    DATA(l_table_type) = zabap2g_delete_rows=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_table) = c_ir-tables[ l_table_type ].
    DATA(l_variable) = zabap2g_ir=>row_variable( i_table = l_table i_name = `%key` ).
    zabap2g_ir=>declare(
      EXPORTING
        i_list   = c_self-list
        i_source = l_variable
      IMPORTING
        e_source = DATA(l_row)
      CHANGING
        c_self = c_ir
    ).
    c_self-statement-value = l_row.
    DATA(l_names) = c_self-key_names.
    LOOP AT l_names INTO DATA(l_name).
      DATA(l_move) = VALUE zabap2g_row_search=>t_move( value = c_self-key_values[ sy-tabix ] ).
      zabap2g_delete_rows=>add_key_source(
        EXPORTING
          i_row        = l_row
          i_table_type = l_table_type
          i_name       = l_name
        IMPORTING
          e_source = l_move-target
        CHANGING
          c_ir = c_ir
      ).
      zabap2g_delete_rows=>lower_key_component(
        EXPORTING
          i_dump = i_dump
          i_name = l_name
          i_move = l_move
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD lower_key_component.
    IF i_move-target = 0.
      zabap2g_context=>statement_not_compiled(
        EXPORTING
          i_dump   = i_dump
          i_node   = c_self-node
          i_reason = |the key component { i_name } is not compiled yet|
        CHANGING
          c_self = c_context
      ).
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
      RETURN.
    ENDIF.
    DATA(l_move) = i_move.
    " a calculation runs in front of the statement, and any other operand is converted by it
    IF zabap2g_lower=>is_arithmetic( dump = i_dump node = l_move-value ) = abap_true.
      l_move-list = c_self-list.
    ELSE.
      IF c_self-statement-otherwise = 0.
        c_self-statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
      ENDIF.
      l_move-list = c_self-statement-otherwise.
    ENDIF.
    zabap2g_context=>set_place(
      EXPORTING
        i_place = `operand`
      CHANGING
        c_self = c_context
    ).
    zabap2g_row_search=>move(
      EXPORTING
        i_dump = i_dump
        i_node = c_self-node
      CHANGING
        c_move    = l_move
        c_ir      = c_ir
        c_context = c_context
    ).
    IF l_move-is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
    ENDIF.
  ENDMETHOD.

  METHOD add_key_source.
    e_source = 0.
    DATA l_part TYPE zabap2g_row_search=>t_component.
    zabap2g_lower=>split_component(
      EXPORTING
        text = i_name
      CHANGING
        path   = l_part-path
        offset = l_part-offset
        length = l_part-length
    ).
    DATA(l_component) = zabap2g_ir=>key_component(
      ir    = c_ir
      table = i_table_type
      path  = l_part-path
    ).
    DATA(l_holds_tables) = xsdbool( l_component-type = `table` ).
    IF l_component-type = `structure`.
      l_holds_tables = zabap2g_ir=>has_tables( ir = c_ir structure = l_component-nested ).
    ENDIF.
    IF l_component-structure = 0
        OR l_holds_tables = abap_true
        OR l_part-offset IS NOT INITIAL
        OR l_part-length IS NOT INITIAL.
      RETURN.
    ENDIF.
    e_source = zabap2g_lower=>path_source(
      EXPORTING
        base   = i_row
        path   = l_part-path
        offset = ``
        length = ``
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_index.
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
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = c_self-statement-index ).
  ENDMETHOD.

  METHOD lower_interval.
    c_self-statement-options = ` lines`.
    DATA(l_from) = c_self-from.
    zabap2g_delete_rows=>lower_bound(
      EXPORTING
        i_dump = i_dump
        i_node = l_from
        i_kind = `from`
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    DATA(l_to) = c_self-to.
    zabap2g_delete_rows=>lower_bound(
      EXPORTING
        i_dump = i_dump
        i_node = l_to
        i_kind = `to`
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    DATA(l_step) = c_self-step.
    zabap2g_delete_rows=>lower_bound(
      EXPORTING
        i_dump = i_dump
        i_node = l_step
        i_kind = `step`
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF c_self-condition <> 0.
      zabap2g_delete_rows=>lower_condition(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_bound.
    IF i_node = 0.
      RETURN.
    ENDIF.
    DATA(l_position) = zabap2g_lower=>position_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = i_node
        list      = c_self-list
      CHANGING
        ir          = c_ir
        context     = c_context
        conversions = c_self-statement-otherwise
    ).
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

  METHOD lower_condition.
    c_self-statement-options = |{ c_self-statement-options } where|.
    DATA(l_table_type) = zabap2g_delete_rows=>table_type( i_self = c_self i_ir = c_ir ).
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

  METHOD table_type.
    r_result = i_ir-sources[ i_self-statement-variable ]-table.
  ENDMETHOD.

  METHOD has_invalid.
    DATA(l_operands) = VALUE zabap2g_ir=>ty_ids(
      ( i_self-statement-variable )
      ( i_self-statement-index )
      ( i_self-statement-value )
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
