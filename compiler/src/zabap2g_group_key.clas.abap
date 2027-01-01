"! The key of GROUP BY: one operand, or a structure built in place from several. It is a variable of
"! its own, which every row read sets before it is put into its group.
CLASS zabap2g_group_key DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! A component of a key built in place, or the whole key where there is only one operand.
  TYPES BEGIN OF t_part.
    TYPES component TYPE zabap2g_ir=>ty_component.
    "! Moves the operand into the key. It is initial for GROUP SIZE and GROUP INDEX.
    TYPES move TYPE zabap2g_ir=>ty_statement.
  TYPES END OF t_part.
  TYPES t_parts TYPE STANDARD TABLE OF zabap2g_group_key=>t_part WITH EMPTY KEY.
  TYPES BEGIN OF t_self.
    TYPES is_built TYPE abap_bool.
    "! The groups are sorted by the key.
    TYPES is_ordered TYPE abap_bool.
    TYPES parts      TYPE zabap2g_group_key=>t_parts.
    "! The components for GROUP SIZE and GROUP INDEX, empty where they are not written.
    TYPES size  TYPE string.
    TYPES index TYPE string.
    "! The variable and its number among the sources, which is that of an invalid operand where the
    "! key is not compiled.
    TYPES variable TYPE zabap2g_ir=>ty_source.
    TYPES source   TYPE i.
    "! The table type whose keys are the components that make up a group.
    TYPES table TYPE i.
  TYPES END OF t_self.
  "! Lowers an operand of the key, or a component with its operand.
  CLASS-METHODS add_part
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_head TYPE i
      i_node TYPE i
    CHANGING
      c_self    TYPE zabap2g_group_key=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Declares the variable in a list. i_target has the type of the target of the group, if there is
  "! one.
  CLASS-METHODS declare
    IMPORTING
      i_list   TYPE i
      i_name   TYPE string
      i_target TYPE zabap2g_ir=>ty_source
    CHANGING
      c_self TYPE zabap2g_group_key=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  "! Appends the moves of the operands into the key to a list.
  CLASS-METHODS fill
    IMPORTING
      i_self TYPE zabap2g_group_key=>t_self
      i_list TYPE i
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  "! Appends the moves of the key into the target of the group to a list. e_reason says why they are
  "! not compiled.
  CLASS-METHODS move_to
    IMPORTING
      i_self   TYPE zabap2g_group_key=>t_self
      i_target TYPE i
      i_list   TYPE i
    EXPORTING
      e_reason TYPE string
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
PRIVATE SECTION.
  "! An operand: value has the type that DATA( ) would give it, move is the statement that moves it
  "! into a variable of that type, without the variable.
  TYPES BEGIN OF t_operand.
    TYPES node  TYPE i.
    TYPES head  TYPE i.
    TYPES value TYPE zabap2g_ir=>ty_source.
    TYPES move  TYPE zabap2g_ir=>ty_statement.
    "! It is a single call of a numeric function.
    TYPES is_function TYPE abap_bool.
    TYPES is_invalid  TYPE abap_bool.
  TYPES END OF t_operand.
  CLASS-METHODS add_count
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_group_key=>t_self.
  CLASS-METHODS add_operand
    IMPORTING
      i_operand TYPE zabap2g_group_key=>t_operand
      i_name    TYPE string
    CHANGING
      c_self TYPE zabap2g_group_key=>t_self.
  CLASS-METHODS lower_operand
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_operand TYPE zabap2g_group_key=>t_operand
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_bits
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_operand TYPE zabap2g_group_key=>t_operand
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_calculation
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_operand TYPE zabap2g_group_key=>t_operand
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_value
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_operand TYPE zabap2g_group_key=>t_operand
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The type that DATA( ) takes from a calculation, whose expressions are those from i_first on.
  CLASS-METHODS calculation_type
    IMPORTING
      i_ir         TYPE zabap2g_ir=>ty_ir
      i_expression TYPE i
      i_first      TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_ir=>ty_source.
  "! Whether a part of a calculation makes decfloat34 of a result of type decfloat.
  CLASS-METHODS is_decfloat34
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_part TYPE zabap2g_ir=>ty_expression
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Why an operand of this type is not compiled, empty where it is.
  CLASS-METHODS operand_reason
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_value TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS has_static_length
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_value TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS add_structure
    IMPORTING
      i_target TYPE zabap2g_ir=>ty_source
    CHANGING
      c_self TYPE zabap2g_group_key=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS add_table
    CHANGING
      c_self TYPE zabap2g_group_key=>t_self
      c_ir   TYPE zabap2g_ir=>ty_ir.
  CLASS-METHODS move_components
    IMPORTING
      i_self   TYPE zabap2g_group_key=>t_self
      i_target TYPE i
      i_list   TYPE i
    EXPORTING
      e_reason TYPE string
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  "! Why a key, or a component of it, is not moved into a target, empty where it is.
  CLASS-METHODS move_reason
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_key    TYPE zabap2g_ir=>ty_source
      i_target TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE string.
  "! Whether two structures have components of the same names in the same order.
  CLASS-METHODS has_same_names
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_left  TYPE i
      i_right TYPE i
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_group_key IMPLEMENTATION.
  METHOD add_part.
    DATA(l_operand) = VALUE zabap2g_group_key=>t_operand( node = i_node head = i_head ).
    DATA(l_name) = ``.
    IF c_self-is_built = abap_true.
      DATA(l_comparison) = zabap2g_tree=>child_of_kind(
        i_dump  = i_dump
        i_node  = i_node
        i_level = `expression`
        i_kind  = `ComponentCompareSingle`
      ).
      IF l_comparison = 0.
        zabap2g_group_key=>add_count(
          EXPORTING
            i_dump = i_dump
            i_node = i_node
          CHANGING
            c_self = c_self
        ).
        RETURN.
      ENDIF.
      l_operand-node = zabap2g_tree=>child_of_kind(
        i_dump  = i_dump
        i_node  = l_comparison
        i_level = `expression`
        i_kind  = `Source`
      ).
      DATA(l_component) = zabap2g_tree=>child_of_kind(
        i_dump  = i_dump
        i_node  = l_comparison
        i_level = `expression`
        i_kind  = `ComponentChainSimple`
      ).
      l_name = to_lower( zabap2g_tree=>text( i_dump = i_dump i_node = l_component ) ).
    ENDIF.
    zabap2g_group_key=>lower_operand(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_operand = l_operand
        c_ir      = c_ir
        c_context = c_context
    ).
    IF l_operand-is_invalid = abap_false
        AND l_operand-value-type = `dref`
        AND c_self-is_ordered = abap_true.
      zabap2g_context=>statement_not_compiled(
        EXPORTING
          i_dump   = i_dump
          i_node   = i_head
          i_reason = `an order by references is not compiled yet`
        CHANGING
          c_self = c_context
      ).
      l_operand-is_invalid = abap_true.
    ENDIF.
    IF l_operand-is_invalid = abap_true.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-source ).
      RETURN.
    ENDIF.
    zabap2g_group_key=>add_operand(
      EXPORTING
        i_operand = l_operand
        i_name    = l_name
      CHANGING
        c_self = c_self
    ).
  ENDMETHOD.

  METHOD add_count.
    DATA(l_component) = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_node
      i_level = `expression`
      i_kind  = `ComponentName`
    ).
    DATA(l_name) = to_lower( zabap2g_tree=>text( i_dump = i_dump i_node = l_component ) ).
    DATA(l_part) = VALUE zabap2g_group_key=>t_part( ).
    l_part-component-name = l_name.
    l_part-component-type = `i`.
    APPEND l_part TO c_self-parts.
    DATA(l_text) = zabap2g_tree=>word( i_dump = i_dump i_node = i_node ).
    IF find( val = l_text sub = ` GROUP SIZE` ) > 0.
      c_self-size = l_name.
    ELSE.
      c_self-index = l_name.
    ENDIF.
  ENDMETHOD.

  METHOD add_operand.
    DATA(l_component) = VALUE zabap2g_ir=>ty_component(
      name     = i_name
      type     = i_operand-value-type
      length   = i_operand-value-length
      decimals = i_operand-value-decimals
      table    = i_operand-value-table
      nested   = i_operand-value-structure
    ).
    DATA(l_part) = VALUE zabap2g_group_key=>t_part( component = l_component move = i_operand-move ).
    APPEND l_part TO c_self-parts.
  ENDMETHOD.

  METHOD lower_operand.
    DATA(l_is_data_object) = zabap2g_lower=>is_data_object_function(
      dump = i_dump
      node = c_operand-node
    ).
    IF zabap2g_lower=>is_bit_expression( dump = i_dump node = c_operand-node ) = abap_true.
      zabap2g_group_key=>lower_bits(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_operand = c_operand
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF l_is_data_object = abap_false
        AND zabap2g_lower=>is_arithmetic( dump = i_dump node = c_operand-node ) = abap_true.
      zabap2g_group_key=>lower_calculation(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_operand = c_operand
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_group_key=>lower_value(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_operand = c_operand
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF c_operand-is_invalid = abap_true.
      RETURN.
    ENDIF.
    IF c_operand-is_function = abap_true AND c_operand-value-type = `p`.
      " as DATA( ) = abs( pk ) declares it: p LENGTH 8 DECIMALS 0 whatever the argument, the
      " result rounded into it
      c_operand-value-length = 8.
      c_operand-value-decimals = 0.
    ENDIF.
    DATA(l_reason) = zabap2g_group_key=>operand_reason( i_ir = c_ir i_value = c_operand-value ).
    IF l_reason IS INITIAL.
      RETURN.
    ENDIF.
    DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = c_operand-node ).
    zabap2g_context=>not_compiled(
      EXPORTING
        i_dump    = i_dump
        i_node    = c_operand-head
        i_message = |{ l_text }: { l_reason }|
      CHANGING
        c_self = c_context
    ).
    c_operand-is_invalid = abap_true.
  ENDMETHOD.

  METHOD lower_bits.
    DATA(l_value) = zabap2g_lower=>bit_expression(
      EXPORTING
        dump      = i_dump
        statement = c_operand-head
        node      = c_operand-node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF l_value = 0.
      c_operand-is_invalid = abap_true.
      RETURN.
    ENDIF.
    c_operand-value = c_ir-sources[ l_value ].
    c_operand-move = VALUE #( kind = `move` value = l_value ).
  ENDMETHOD.

  METHOD lower_calculation.
    DATA(l_first) = lines( c_ir-expressions ) + 1.
    DATA(l_expression) = zabap2g_lower=>arithmetic(
      EXPORTING
        dump      = i_dump
        statement = c_operand-head
        node      = c_operand-node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF l_expression = 0.
      c_operand-is_invalid = abap_true.
      RETURN.
    ENDIF.
    c_operand-value = zabap2g_group_key=>calculation_type(
      i_ir         = c_ir
      i_expression = l_expression
      i_first      = l_first
    ).
    c_operand-move = VALUE #( kind = `calculate` expression = l_expression ).
    DATA(l_function) = zabap2g_lower=>function_name( dump = i_dump node = c_operand-node ).
    c_operand-is_function = xsdbool( l_function IS NOT INITIAL ).
  ENDMETHOD.

  METHOD lower_value.
    DATA(l_value) = zabap2g_lower=>whole_comparand(
      EXPORTING
        dump      = i_dump
        statement = c_operand-head
        node      = c_operand-node
      CHANGING
        ir      = c_ir
        context = c_context
    ).
    IF l_value = 0.
      c_operand-is_invalid = abap_true.
      RETURN.
    ENDIF.
    c_operand-value = c_ir-sources[ l_value ].
    IF c_operand-value-kind = `function`.
      " calculated, its result has the type of the function
      c_operand-is_function = abap_true.
      c_operand-move = VALUE #( kind = `calculate` expression = c_operand-value-expression ).
      RETURN.
    ENDIF.
    DATA(l_options) = zabap2g_lower=>row_options( ir = c_ir value = l_value ).
    c_operand-move = VALUE #( kind = `move` value = l_value options = l_options ).
  ENDMETHOD.

  METHOD calculation_type.
    DATA(l_rank) = 1.
    DATA(l_is_static) = abap_true.
    zabap2g_ir=>calculation_rank(
      EXPORTING
        ir = i_ir
        id = i_expression
      CHANGING
        rank   = l_rank
        static = l_is_static
    ).
    CASE l_rank.
    WHEN 1.
      r_result-type = `i`.
    WHEN 2.
      r_result-type = `int8`.
    WHEN 3.
      r_result-type = `p`.
      r_result-length = 8.
    WHEN 4.
      r_result-type = `f`.
    WHEN OTHERS.
      r_result-type = `decfloat16`.
      LOOP AT i_ir-expressions INTO DATA(l_expression) FROM i_first.
        IF zabap2g_group_key=>is_decfloat34( i_ir = i_ir i_part = l_expression ) = abap_true.
          r_result-type = `decfloat34`.
        ENDIF.
      ENDLOOP.
    ENDCASE.
  ENDMETHOD.

  METHOD is_decfloat34.
    CASE i_part-kind.
    WHEN `round` OR `rescale`.
      r_result = abap_true.
    WHEN `operand`.
      r_result = xsdbool( i_ir-sources[ i_part-source ]-type = `decfloat34` ).
    ENDCASE.
  ENDMETHOD.

  METHOD operand_reason.
    CASE i_value-type.
    WHEN `table`.
      r_result = `a table is no key of a group`.
    WHEN `ref`.
      r_result = `an object reference is not compiled as the key of a group yet`.
    WHEN `structure`.
      DATA(l_structure) = i_value-structure.
      IF zabap2g_ir=>has_tables( ir = i_ir structure = l_structure ) = abap_true.
        r_result = `a structure that holds a table is no key of a group`.
      ENDIF.
    WHEN OTHERS.
      IF zabap2g_group_key=>has_static_length( i_ir = i_ir i_value = i_value ) = abap_false.
        r_result = `a subfield whose length is not static is no key of a group`.
      ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD has_static_length.
    r_result = abap_true.
    IF i_value-kind <> `substring` OR i_value-type = `string` OR i_value-type = `xstring`.
      RETURN.
    ENDIF.
    " a length that is static fixes it whatever the offset
    DATA(l_bound) = i_value-sub_length.
    IF l_bound = 0.
      l_bound = i_value-offset.
    ENDIF.
    IF l_bound <> 0.
      r_result = xsdbool( i_ir-sources[ l_bound ]-kind = `literal` ).
    ENDIF.
  ENDMETHOD.

  METHOD declare.
    IF c_self-is_built = abap_true.
      zabap2g_group_key=>add_structure(
        EXPORTING
          i_target = i_target
        CHANGING
          c_self = c_self
          c_ir   = c_ir
      ).
    ELSE.
      DATA(l_component) = c_self-parts[ 1 ]-component.
      c_self-variable = VALUE #(
        type      = l_component-type
        length    = l_component-length
        decimals  = l_component-decimals
        table     = l_component-table
        structure = l_component-nested
      ).
    ENDIF.
    c_self-variable-kind = `variable`.
    c_self-variable-name = i_name.
    c_self-source = zabap2g_ir=>add_source(
      EXPORTING
        source = c_self-variable
      CHANGING
        ir = c_ir
    ).
    DATA(l_declaration) = VALUE zabap2g_ir=>ty_statement( kind = `data` variable = c_self-source ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = i_list
        statement = l_declaration
      CHANGING
        ir = c_ir
    ).
    zabap2g_group_key=>add_table( CHANGING c_self = c_self c_ir = c_ir ).
  ENDMETHOD.

  METHOD add_structure.
    c_ir-structures = c_ir-structures + 1.
    DATA(l_structure) = c_ir-structures.
    LOOP AT c_self-parts INTO DATA(l_part).
      l_part-component-structure = l_structure.
      APPEND l_part-component TO c_ir-components.
    ENDLOOP.
    c_self-variable = VALUE #( type = `structure` structure = l_structure ).
    IF i_target-type <> `structure`.
      RETURN.
    ENDIF.
    DATA(l_has_same_names) = zabap2g_group_key=>has_same_names(
      i_ir    = c_ir
      i_left  = l_structure
      i_right = i_target-structure
    ).
    DATA(l_is_compatible) = zabap2g_lower=>compatible(
      ir = c_ir
      a  = l_structure
      b  = i_target-structure
    ).
    IF l_has_same_names = abap_true AND l_is_compatible = abap_true.
      " one Go type for both, so that the key is moved as a whole
      c_self-variable-structure = i_target-structure.
    ENDIF.
  ENDMETHOD.

  METHOD add_table.
    DATA(l_keys) = `table_line`.
    IF c_self-is_built = abap_true.
      l_keys = ``.
      LOOP AT c_self-parts INTO DATA(l_part) WHERE move-kind IS NOT INITIAL.
        IF l_keys IS NOT INITIAL.
          l_keys = |{ l_keys } |.
        ENDIF.
        l_keys = l_keys && l_part-component-name.
      ENDLOOP.
    ENDIF.
    DATA(l_table) = VALUE zabap2g_ir=>ty_table(
      kind          = `group_key`
      keys          = l_keys
      row_type      = c_self-variable-type
      row_length    = c_self-variable-length
      row_decimals  = c_self-variable-decimals
      row_structure = c_self-variable-structure
      row_table     = c_self-variable-table
    ).
    APPEND l_table TO c_ir-tables.
    c_self-table = lines( c_ir-tables ).
  ENDMETHOD.

  METHOD fill.
    DATA(l_position) = 0.
    LOOP AT i_self-parts INTO DATA(l_part).
      l_position = l_position + 1.
      IF l_part-move-kind IS INITIAL.
        CONTINUE.
      ENDIF.
      l_part-move-variable = i_self-source.
      IF i_self-is_built = abap_true.
        DATA(l_component) = zabap2g_lower=>component_at(
          ir        = c_ir
          structure = i_self-variable-structure
          position  = l_position
        ).
        l_part-move-variable = zabap2g_lower=>component_source(
          EXPORTING
            base      = i_self-source
            component = l_component
            position  = l_position
          CHANGING
            ir = c_ir
        ).
      ENDIF.
      zabap2g_ir=>append_statement(
        EXPORTING
          list      = i_list
          statement = l_part-move
        CHANGING
          ir = c_ir
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD move_to.
    CLEAR e_reason.
    DATA(l_target) = c_ir-sources[ i_target ].
    DATA(l_is_same) = zabap2g_lower=>same_type( ir = c_ir a = i_self-variable b = l_target ).
    IF l_is_same = abap_false AND i_self-is_built = abap_true AND l_target-type = `structure`.
      zabap2g_group_key=>move_components(
        EXPORTING
          i_self   = i_self
          i_target = i_target
          i_list   = i_list
        IMPORTING
          e_reason = e_reason
        CHANGING
          c_ir = c_ir
      ).
      RETURN.
    ENDIF.
    IF l_is_same = abap_false.
      e_reason = zabap2g_group_key=>move_reason(
        i_ir     = c_ir
        i_key    = i_self-variable
        i_target = l_target
      ).
    ENDIF.
    DATA(l_move) = VALUE zabap2g_ir=>ty_statement(
      kind     = `move`
      variable = i_target
      value    = i_self-source
    ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = i_list
        statement = l_move
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.

  METHOD move_components.
    CLEAR e_reason.
    DATA(l_target) = c_ir-sources[ i_target ].
    DATA(l_has_same_names) = zabap2g_group_key=>has_same_names(
      i_ir    = c_ir
      i_left  = i_self-variable-structure
      i_right = l_target-structure
    ).
    IF l_has_same_names = abap_false.
      e_reason = `a target with other components than the key is not compiled`.
      RETURN.
    ENDIF.
    DATA(l_position) = 0.
    DATA(l_move) = VALUE zabap2g_ir=>ty_statement( kind = `move` ).
    LOOP AT i_self-parts INTO DATA(l_part).
      l_position = l_position + 1.
      l_move-value = zabap2g_lower=>component_source(
        EXPORTING
          base      = i_self-source
          component = l_part-component
          position  = l_position
        CHANGING
          ir = c_ir
      ).
      DATA(l_component) = zabap2g_lower=>component_at(
        ir        = c_ir
        structure = l_target-structure
        position  = l_position
      ).
      l_move-variable = zabap2g_lower=>component_source(
        EXPORTING
          base      = i_target
          component = l_component
          position  = l_position
        CHANGING
          ir = c_ir
      ).
      c_ir-sources[ l_move-variable ]-write = l_target-write.
      DATA(l_from) = c_ir-sources[ l_move-value ].
      DATA(l_to) = c_ir-sources[ l_move-variable ].
      IF zabap2g_lower=>same_type( ir = c_ir a = l_from b = l_to ) = abap_false.
        e_reason = zabap2g_group_key=>move_reason( i_ir = c_ir i_key = l_from i_target = l_to ).
      ENDIF.
      IF e_reason IS NOT INITIAL.
        RETURN.
      ENDIF.
      zabap2g_ir=>append_statement(
        EXPORTING
          list      = i_list
          statement = l_move
        CHANGING
          ir = c_ir
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD move_reason.
    IF i_key-type = `structure` OR i_target-type = `structure`.
      r_result = zabap2g_lower=>structure_move( ir = i_ir target = i_target value = i_key ).
    ELSEIF i_target-type = `table` OR i_key-type = `dref` OR i_target-type = `dref`.
      r_result = `a target of this type is not compiled as that of a group`.
    ENDIF.
  ENDMETHOD.

  METHOD has_same_names.
    DATA(l_left) = ``.
    DATA(l_right) = ``.
    LOOP AT i_ir-components INTO DATA(l_component).
      IF l_component-structure = i_left.
        l_left = |{ l_left } { l_component-name }|.
      ENDIF.
      IF l_component-structure = i_right.
        l_right = |{ l_right } { l_component-name }|.
      ENDIF.
    ENDLOOP.
    r_result = xsdbool( l_left = l_right ).
  ENDMETHOD.
ENDCLASS.
