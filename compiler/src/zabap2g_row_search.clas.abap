"! The row that READ TABLE or the brackets of a table expression look for.
CLASS zabap2g_row_search DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  TYPES t_names TYPE STANDARD TABLE OF string WITH EMPTY KEY.
  "! A component of the key: as it is written, the node of its operand, and the parts of its name.
  "! key_row is the number of the key row that has it, and target the place of it there.
  TYPES BEGIN OF t_component.
    TYPES name    TYPE string.
    TYPES value   TYPE i.
    TYPES path    TYPE string.
    TYPES offset  TYPE string.
    TYPES length  TYPE string.
    TYPES key_row TYPE i.
    TYPES target  TYPE i.
  TYPES END OF t_component.
  "! A variable that holds operands of the key: the components it has, and the references among them
  "! that point at an object of their own.
  TYPES BEGIN OF t_key_row.
    TYPES source     TYPE i.
    TYPES references TYPE zabap2g_row_search=>t_names.
    TYPES components TYPE zabap2g_row_search=>t_names.
  TYPES END OF t_key_row.
  TYPES t_key_rows TYPE STANDARD TABLE OF zabap2g_row_search=>t_key_row WITH EMPTY KEY.
  "! Which row it is, as it is written: INDEX, FROM or the key. INDEX, FROM and the operands of the
  "! key are nodes of the syntax tree, 0 for what is not written.
  TYPES BEGIN OF t_row.
    TYPES index            TYPE i.
    TYPES from             TYPE i.
    TYPES key_names        TYPE zabap2g_row_search=>t_names.
    TYPES key_values       TYPE zabap2g_ir=>ty_ids.
    TYPES is_table_key     TYPE abap_bool.
    TYPES is_binary_search TYPE abap_bool.
  TYPES END OF t_row.
  "! node is the statement in the syntax tree, table_type a row of the tables of the intermediate
  "! representation, and statement the one that searches. The lists take what runs in front of it
  "! also for an empty table, the declarations, and the operands that call a method, 0 for none.
  TYPES BEGIN OF t_self.
    TYPES node         TYPE i.
    TYPES table_type   TYPE i.
    TYPES row          TYPE zabap2g_row_search=>t_row.
    TYPES list         TYPE i.
    TYPES declarations TYPE i.
    TYPES ahead        TYPE i.
    TYPES statement    TYPE zabap2g_ir=>ty_statement.
    TYPES key_rows     TYPE zabap2g_row_search=>t_key_rows.
    "! The component being lowered.
    TYPES component TYPE zabap2g_row_search=>t_component.
  TYPES END OF t_self.
  "! An operand, a node, that is moved into a source by a statement of a list.
  TYPES BEGIN OF t_move.
    TYPES value       TYPE i.
    TYPES target      TYPE i.
    TYPES list        TYPE i.
    TYPES is_compiled TYPE abap_bool.
  TYPES END OF t_move.
  "! Sets the row in the statement. What needs rows in the table is in the body of the statement.
  CLASS-METHODS lower
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Whether the row in the statement is compiled.
  CLASS-METHODS is_compiled
    IMPORTING
      i_self TYPE zabap2g_row_search=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Moves an operand, a node, into a variable or a component.
  CLASS-METHODS move
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_move    TYPE zabap2g_row_search=>t_move
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  CLASS-METHODS lower_index
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! An index that calls a method is taken ahead of the search.
  CLASS-METHODS lower_called_index
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_read_index
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_from
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_key
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The components of a key that are in the row itself, not behind a reference.
  CLASS-METHODS row_components
    IMPORTING
      i_names TYPE zabap2g_row_search=>t_names
    RETURNING
      VALUE(r_result) TYPE zabap2g_row_search=>t_names.
  CLASS-METHODS lower_component
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Why the component is not compiled, empty if it is.
  CLASS-METHODS component_reason
    IMPORTING
      i_self TYPE zabap2g_row_search=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS add_component
    CHANGING
      c_self TYPE zabap2g_row_search=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS add_argument
    CHANGING
      c_self TYPE zabap2g_row_search=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS lower_value
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_row_search=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS add_key_row
    CHANGING
      c_self TYPE zabap2g_row_search=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  "! Finds the key row for the component and adds the component to it.
  CLASS-METHODS place_component
    CHANGING
      c_self TYPE zabap2g_row_search=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  "! The number of the first key row that the path fits, 0 for none.
  CLASS-METHODS fitting_key_row
    IMPORTING
      i_self TYPE zabap2g_row_search=>t_self
      i_path TYPE string
    RETURNING
      VALUE(r_result) TYPE i.
  "! Whether a path has a place next to the components of a key row. A reference has none where the
  "! key row has an object for an attribute behind it, and the other way round, as it has one value.
  CLASS-METHODS fits
    IMPORTING
      i_key_row TYPE zabap2g_row_search=>t_key_row
      i_path    TYPE string
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Adds a component behind references. Each of them points at an object of its own, which holds
  "! the operand and nothing else.
  CLASS-METHODS add_objects
    IMPORTING
      i_path TYPE string
      i_list TYPE i
    CHANGING
      c_key_row TYPE zabap2g_row_search=>t_key_row
      c_ir      TYPE zabap2g_ir=>ty_ir.
  "! The references on a path, from the outer to the inner one.
  CLASS-METHODS references
    IMPORTING
      i_path TYPE string
    RETURNING
      VALUE(r_result) TYPE zabap2g_row_search=>t_names.
  "! Whether what a path names is the reference or has it in it.
  CLASS-METHODS has_reference
    IMPORTING
      i_path      TYPE string
      i_reference TYPE string
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_row_search IMPLEMENTATION.
  METHOD lower.
    " for the operands of this row only: a table expression in them has a list of its own
    c_self-ahead = c_context-ahead.
    zabap2g_context=>set_ahead(
      EXPORTING
        i_list = 0
      CHANGING
        c_self = c_context
    ).
    IF c_self-row-index <> 0.
      zabap2g_row_search=>lower_index(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-row-from <> 0.
      zabap2g_row_search=>lower_from(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_row_search=>lower_key(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    zabap2g_context=>set_ahead(
      EXPORTING
        i_list = c_self-ahead
      CHANGING
        c_self = c_context
    ).
  ENDMETHOD.

  METHOD is_compiled.
    DATA(l_index_is_invalid) = zabap2g_ir=>is_invalid(
      i_self   = i_ir
      i_source = i_self-statement-index
    ).
    DATA(l_value_is_invalid) = zabap2g_ir=>is_invalid(
      i_self   = i_ir
      i_source = i_self-statement-value
    ).
    r_result = xsdbool( l_index_is_invalid = abap_false AND l_value_is_invalid = abap_false ).
  ENDMETHOD.

  METHOD lower_index.
    c_self-statement-options = |{ c_self-statement-options } index|.
    DATA(l_is_called) = zabap2g_lower=>calls_method(
      dump    = i_dump
      node    = c_self-row-index
      context = c_context
    ).
    IF c_self-ahead <> 0 AND l_is_called = abap_true.
      zabap2g_row_search=>lower_called_index(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF zabap2g_lower=>is_arithmetic( dump = i_dump node = c_self-row-index ) = abap_true.
      c_self-statement-index = zabap2g_lower=>int_calculation(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          node      = c_self-row-index
        CHANGING
          ir      = c_ir
          context = c_context
      ).
      zabap2g_ir=>take_missing_as_invalid(
        CHANGING
          c_self   = c_ir
          c_source = c_self-statement-index
      ).
    ELSE.
      zabap2g_row_search=>lower_read_index(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_called_index.
    DATA(l_type) = VALUE zabap2g_ir=>ty_source( type = `i` ).
    c_self-statement-index = zabap2g_lower=>argument_variable(
      EXPORTING
        type = l_type
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    DATA(l_move) = VALUE zabap2g_row_search=>t_move(
      value  = c_self-row-index
      target = c_self-statement-index
      list   = c_self-ahead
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
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-index ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_read_index.
    DATA(l_first) = lines( c_ir-sources ) + 1.
    DATA(l_index) = zabap2g_lower=>source(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-row-index
        what      = `index`
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = l_index ).
    c_self-statement-index = l_index.
    DATA(l_source) = c_ir-sources[ l_index ].
    IF l_source-kind = `invalid` OR l_source-type = `i`.
      RETURN.
    ENDIF.
    " converted to i only where the table has rows
    DATA(l_variable) = VALUE zabap2g_ir=>ty_source( kind = `variable` type = `i` name = `%index` ).
    zabap2g_ir=>declare(
      EXPORTING
        i_list   = c_self-declarations
        i_source = l_variable
      IMPORTING
        e_source = c_self-statement-index
      CHANGING
        c_self = c_ir
    ).
    c_self-statement-body = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    DATA(l_move) = VALUE zabap2g_ir=>ty_statement(
      kind     = `move`
      variable = c_self-statement-index
      value    = l_index
    ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_self-statement-body
        statement = l_move
      CHANGING
        ir = c_ir
    ).
    zabap2g_lower=>line_checks(
      EXPORTING
        list = c_self-list
        from = l_first
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_from.
    c_self-statement-options = |{ c_self-statement-options } from|.
    c_self-statement-value = zabap2g_lower=>row_operand(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-row-from
        table     = c_self-table_type
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    zabap2g_ir=>take_missing_as_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
  ENDMETHOD.

  METHOD lower_key.
    DATA(l_kind) = COND string(
      WHEN c_self-row-is_table_key = abap_true THEN ` key`
      ELSE ` free`
    ).
    DATA(l_search) = COND string(
      WHEN c_self-row-is_binary_search = abap_true THEN ` binary`
      ELSE ``
    ).
    c_self-statement-options = |{ c_self-statement-options }{ l_kind }{ l_search }|.
    zabap2g_row_search=>add_key_row( CHANGING c_self = c_self c_ir = c_ir ).
    c_self-statement-value = c_self-key_rows[ 1 ]-source.
    " the first key row has all components of the row itself. An attribute behind a reference is in
    " a further one where it does not fit
    c_self-key_rows[ 1 ]-components = zabap2g_row_search=>row_components( c_self-row-key_names ).
    DATA(l_names) = c_self-row-key_names.
    LOOP AT l_names INTO DATA(l_name).
      DATA(l_value) = c_self-row-key_values[ sy-tabix ].
      c_self-component = VALUE #( name = l_name value = l_value ).
      zabap2g_row_search=>lower_component(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD row_components.
    LOOP AT i_names INTO DATA(l_name).
      DATA l_part TYPE zabap2g_row_search=>t_component.
      zabap2g_lower=>split_component(
        EXPORTING
          text = l_name
        CHANGING
          path   = l_part-path
          offset = l_part-offset
          length = l_part-length
      ).
      IF find( val = l_part-path sub = `->` ) < 0.
        APPEND l_part-path TO r_result.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD lower_component.
    zabap2g_lower=>split_component(
      EXPORTING
        text = c_self-component-name
      CHANGING
        path   = c_self-component-path
        offset = c_self-component-offset
        length = c_self-component-length
    ).
    DATA(l_table) = c_ir-tables[ c_self-table_type ].
    zabap2g_lower=>object_path(
      EXPORTING
        dump      = i_dump
        type      = l_table-row_type
        structure = l_table-row_structure
        table     = l_table-row_table
      CHANGING
        path    = c_self-component-path
        ir      = c_ir
        context = c_context
    ).
    DATA(l_reason) = zabap2g_row_search=>component_reason( i_self = c_self i_ir = c_ir ).
    IF l_reason IS INITIAL.
      zabap2g_row_search=>add_component( CHANGING c_self = c_self c_ir = c_ir ).
      IF c_self-component-target = 0.
        l_reason = |the key component { c_self-component-name } is not compiled yet|.
      ENDIF.
    ENDIF.
    IF l_reason IS NOT INITIAL.
      zabap2g_context=>statement_not_compiled(
        EXPORTING
          i_dump   = i_dump
          i_node   = c_self-node
          i_reason = l_reason
        CHANGING
          c_self = c_context
      ).
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
      RETURN.
    ENDIF.
    zabap2g_row_search=>lower_value(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
  ENDMETHOD.

  METHOD component_reason.
    DATA(l_name) = i_self-component-name.
    DATA(l_component) = zabap2g_ir=>key_component(
      ir    = i_ir
      table = i_self-table_type
      path  = i_self-component-path
    ).
    DATA(l_holds_tables) = xsdbool(
      l_component-type = `table`
      AND i_self-row-is_table_key = abap_true
    ).
    IF l_component-type = `structure`.
      l_holds_tables = zabap2g_ir=>has_tables( ir = i_ir structure = l_component-nested ).
    ENDIF.
    IF l_component-structure = 0 OR l_holds_tables = abap_true.
      r_result = |the key component { l_name } is not compiled yet|.
      RETURN.
    ENDIF.
    DATA(l_holds_references) = zabap2g_ir=>holds_reference(
      ir        = i_ir
      type      = l_component-type
      structure = l_component-nested
      table     = l_component-table
    ).
    IF i_self-row-is_binary_search = abap_true AND l_holds_references = abap_true.
      r_result = |BINARY SEARCH by { l_name }: { zabap2g_lower=>no_order }|.
    ENDIF.
  ENDMETHOD.

  METHOD add_component.
    zabap2g_row_search=>place_component( CHANGING c_self = c_self c_ir = c_ir ).
    DATA(l_component) = c_self-component.
    DATA(l_key_row) = c_self-key_rows[ l_component-key_row ].
    c_self-component-target = zabap2g_lower=>path_source(
      EXPORTING
        base   = l_key_row-source
        path   = l_component-path
        offset = l_component-offset
        length = l_component-length
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD lower_value.
    DATA(l_component) = c_self-component.
    DATA(l_is_called) = zabap2g_lower=>calls_method(
      dump    = i_dump
      node    = l_component-value
      context = c_context
    ).
    DATA(l_is_calculated) = zabap2g_lower=>is_arithmetic( dump = i_dump node = l_component-value ).
    DATA(l_runs_always) = xsdbool( l_is_called = abap_true OR l_is_calculated = abap_true ).
    IF l_runs_always = abap_false AND c_self-statement-body = 0.
      c_self-statement-body = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    ENDIF.
    " a calculation or a method runs also for an empty table, and any other operand is converted
    " only where the table has rows
    DATA(l_list) = COND i(
      WHEN c_self-ahead <> 0 AND l_is_called = abap_true THEN c_self-ahead
      WHEN l_runs_always = abap_true THEN c_self-list
      ELSE c_self-statement-body
    ).
    DATA(l_first) = lines( c_ir-sources ) + 1.
    zabap2g_context=>set_place(
      EXPORTING
        i_place = `key`
      CHANGING
        c_self = c_context
    ).
    DATA(l_move) = VALUE zabap2g_row_search=>t_move(
      value  = l_component-value
      target = l_component-target
      list   = l_list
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
    zabap2g_context=>set_place(
      EXPORTING
        i_place = ``
      CHANGING
        c_self = c_context
    ).
    IF l_move-is_compiled = abap_false.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-value ).
      RETURN.
    ENDIF.
    IF l_is_called = abap_true.
      IF c_self-statement-body = 0.
        c_self-statement-body = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
      ENDIF.
      zabap2g_lower=>convert_later(
        EXPORTING
          key     = l_component-target
          list    = l_list
          later   = c_self-statement-body
          declare = c_self-declarations
        CHANGING
          ir = c_ir
      ).
    ENDIF.
    IF l_runs_always = abap_false.
      zabap2g_lower=>line_checks(
        EXPORTING
          list = c_self-list
          from = l_first
        CHANGING
          ir = c_ir
      ).
    ENDIF.
    zabap2g_row_search=>add_argument( CHANGING c_self = c_self c_ir = c_ir ).
  ENDMETHOD.

  METHOD add_argument.
    DATA(l_component) = c_self-component.
    DATA(l_place) = l_component-path.
    IF l_component-offset IS NOT INITIAL OR l_component-length IS NOT INITIAL.
      DATA(l_offset) = COND string(
        WHEN l_component-offset IS INITIAL THEN `0`
        ELSE l_component-offset
      ).
      DATA(l_length) = COND string(
        WHEN l_component-length IS INITIAL THEN `0`
        ELSE l_component-length
      ).
      l_place = |{ l_place } { l_offset } { l_length }|.
    ENDIF.
    DATA(l_kind) = |free { l_place }|.
    IF l_component-key_row > 1.
      DATA(l_key_row) = c_self-key_rows[ l_component-key_row ].
      l_kind = |object { l_key_row-source } { l_place }|.
    ENDIF.
    zabap2g_ir=>add_argument(
      EXPORTING
        i_source = l_component-target
        i_kind   = l_kind
      CHANGING
        c_self      = c_ir
        c_statement = c_self-statement
    ).
  ENDMETHOD.

  METHOD move.
    DATA(l_findings) = lines( c_context-findings ).
    zabap2g_lower=>assign(
      EXPORTING
        dump        = i_dump
        node        = i_node
        target_node = 0
        target_id   = c_move-target
        source_node = c_move-value
        inline_node = 0
        operator    = `=`
        exact       = abap_false
        calculation = abap_false
        list        = c_move-list
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    c_move-is_compiled = xsdbool( lines( c_context-findings ) = l_findings ).
  ENDMETHOD.

  METHOD add_key_row.
    DATA(l_table) = c_ir-tables[ c_self-table_type ].
    DATA(l_variable) = zabap2g_ir=>row_variable( i_table = l_table i_name = `%key` ).
    zabap2g_ir=>declare(
      EXPORTING
        i_list   = c_self-declarations
        i_source = l_variable
      IMPORTING
        e_source = DATA(l_source)
      CHANGING
        c_self = c_ir
    ).
    DATA(l_key_row) = VALUE zabap2g_row_search=>t_key_row( source = l_source ).
    APPEND l_key_row TO c_self-key_rows.
  ENDMETHOD.

  METHOD place_component.
    DATA(l_component) = c_self-component.
    c_self-component-key_row = 1.
    IF zabap2g_row_search=>references( l_component-path ) IS INITIAL.
      RETURN.
    ENDIF.
    DATA(l_number) = zabap2g_row_search=>fitting_key_row(
      i_self = c_self
      i_path = l_component-path
    ).
    IF l_number = 0.
      zabap2g_row_search=>add_key_row( CHANGING c_self = c_self c_ir = c_ir ).
      l_number = lines( c_self-key_rows ).
    ENDIF.
    DATA(l_key_row) = c_self-key_rows[ l_number ].
    DATA(l_is_known) = xsdbool(
      line_exists( l_key_row-components[ table_line = l_component-path ] )
    ).
    zabap2g_row_search=>add_objects(
      EXPORTING
        i_path = l_component-path
        i_list = c_self-declarations
      CHANGING
        c_key_row = l_key_row
        c_ir      = c_ir
    ).
    IF l_is_known = abap_false
        AND ( l_component-offset IS NOT INITIAL OR l_component-length IS NOT INITIAL ).
      " the object has no start values, and a subfield is written into the characters there are
      DATA(l_whole) = zabap2g_lower=>path_source(
        EXPORTING
          base   = l_key_row-source
          path   = l_component-path
          offset = ``
          length = ``
        CHANGING
          ir = c_ir
      ).
      DATA(l_clear) = VALUE zabap2g_ir=>ty_statement( kind = `clear` variable = l_whole ).
      zabap2g_ir=>append_statement(
        EXPORTING
          list      = c_self-declarations
          statement = l_clear
        CHANGING
          ir = c_ir
      ).
    ENDIF.
    c_self-key_rows[ l_number ] = l_key_row.
    c_self-component-key_row = l_number.
  ENDMETHOD.

  METHOD fitting_key_row.
    LOOP AT i_self-key_rows INTO DATA(l_key_row).
      DATA(l_number) = sy-tabix.
      IF zabap2g_row_search=>fits( i_key_row = l_key_row i_path = i_path ) = abap_true.
        r_result = l_number.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD fits.
    LOOP AT zabap2g_row_search=>references( i_path ) INTO DATA(l_reference).
      LOOP AT i_key_row-components INTO DATA(l_component).
        IF zabap2g_row_search=>has_reference(
          i_path      = l_component
          i_reference = l_reference
        ) = abap_true.
          RETURN.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
    LOOP AT i_key_row-references INTO l_reference.
      IF zabap2g_row_search=>has_reference( i_path = i_path i_reference = l_reference ) = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
    r_result = abap_true.
  ENDMETHOD.

  METHOD add_objects.
    DATA(l_references) = zabap2g_row_search=>references( i_path ).
    LOOP AT l_references INTO DATA(l_reference).
      IF line_exists( c_key_row-references[ table_line = l_reference ] ).
        CONTINUE.
      ENDIF.
      APPEND l_reference TO c_key_row-references.
      DATA(l_target) = zabap2g_lower=>path_source(
        EXPORTING
          base   = c_key_row-source
          path   = l_reference
          offset = ``
          length = ``
        CHANGING
          ir = c_ir
      ).
      DATA(l_type) = c_ir-sources[ l_target ]-table.
      DATA(l_holder) = VALUE zabap2g_ir=>ty_source( kind = `holder` type = `dref` table = l_type ).
      DATA(l_object) = zabap2g_ir=>add_source(
        EXPORTING
          source = l_holder
        CHANGING
          ir = c_ir
      ).
      DATA(l_move) = VALUE zabap2g_ir=>ty_statement(
        kind     = `move`
        variable = l_target
        value    = l_object
      ).
      zabap2g_ir=>append_statement(
        EXPORTING
          list      = i_list
          statement = l_move
        CHANGING
          ir = c_ir
      ).
    ENDLOOP.
    APPEND i_path TO c_key_row-components.
  ENDMETHOD.

  METHOD references.
    DATA(l_position) = find( val = i_path sub = `->*` ).
    WHILE l_position > 0.
      DATA(l_reference) = substring( val = i_path len = l_position ).
      APPEND l_reference TO r_result.
      l_position = find( val = i_path sub = `->*` off = l_position + 3 ).
    ENDWHILE.
  ENDMETHOD.

  METHOD has_reference.
    DATA(l_position) = find( val = i_reference sub = |{ i_path }-| ).
    r_result = xsdbool( i_path = i_reference OR i_path = `table_line` OR l_position = 0 ).
  ENDMETHOD.
ENDCLASS.
