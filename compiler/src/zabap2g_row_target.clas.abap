"! Where READ TABLE and LOOP AT put the row: a work area, a field symbol, a reference or nothing.
CLASS zabap2g_row_target DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The target as it is written. The parts of type i are nodes of the syntax tree, 0 for what is
  "! not written.
  TYPES BEGIN OF t_self.
    TYPES work_area          TYPE i.
    TYPES field_symbol       TYPE i.
    TYPES reference          TYPE i.
    TYPES unassigns          TYPE abap_bool.
    TYPES transports_nothing TYPE abap_bool.
    "! It is something else, such as a field symbol with CASTING.
    TYPES is_unknown TYPE abap_bool.
  TYPES END OF t_self.
  "! How a row gets into a work area of another type: it is put into the variable row, and the
  "! statements of the list moves move it on. reason says why this is not compiled.
  TYPES BEGIN OF t_conversion.
    TYPES row    TYPE i.
    TYPES moves  TYPE i.
    TYPES reason TYPE string.
  TYPES END OF t_conversion.
  "! Takes the target out of a statement, or out of the part of one that holds it.
  CLASS-METHODS parse
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_row_target=>t_self.
  "! Whether any target is written.
  CLASS-METHODS is_written
    IMPORTING
      i_self TYPE zabap2g_row_target=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Whether a work area takes the rows of a table as they are.
  CLASS-METHODS has_row_type
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_table     TYPE zabap2g_ir=>ty_table
      i_work_area TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Builds the conversion for a work area, a source. The name of the variable begins with i_name.
  CLASS-METHODS convert
    IMPORTING
      i_table     TYPE zabap2g_ir=>ty_table
      i_work_area TYPE i
      i_name      TYPE string
    EXPORTING
      e_conversion TYPE zabap2g_row_target=>t_conversion
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
PRIVATE SECTION.
  CLASS-METHODS add_moves
    IMPORTING
      i_work_area TYPE i
    CHANGING
      c_conversion TYPE zabap2g_row_target=>t_conversion
      c_ir         TYPE zabap2g_ir=>ty_ir.
ENDCLASS.

CLASS zabap2g_row_target IMPLEMENTATION.
  METHOD parse.
    DATA(l_target) = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_node
      i_level = `expression`
      i_kind  = `Target`
    ).
    DATA(l_symbol) = zabap2g_tree=>child_of_kind(
      i_dump  = i_dump
      i_node  = i_node
      i_level = `expression`
      i_kind  = `FSTarget`
    ).
    CASE zabap2g_tree=>pattern( i_dump = i_dump i_node = i_node ).
    WHEN `INTO _`.
      r_result-work_area = l_target.
    WHEN `ASSIGNING _`.
      r_result-field_symbol = l_symbol.
    WHEN `ASSIGNING _ ELSE UNASSIGN`.
      r_result-field_symbol = l_symbol.
      r_result-unassigns = abap_true.
    WHEN `REFERENCE INTO _`.
      r_result-reference = l_target.
    WHEN `TRANSPORTING NO FIELDS`.
      r_result-transports_nothing = abap_true.
    WHEN OTHERS.
      r_result-is_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD is_written.
    r_result = xsdbool(
      i_self-work_area <> 0
      OR i_self-field_symbol <> 0
      OR i_self-reference <> 0
      OR i_self-transports_nothing = abap_true
    ).
  ENDMETHOD.

  METHOD has_row_type.
    IF i_work_area-kind = `substring` OR i_work_area-type <> i_table-row_type.
      RETURN.
    ENDIF.
    IF i_table-row_type = `structure`.
      r_result = zabap2g_lower=>compatible(
        ir = i_ir
        a  = i_table-row_structure
        b  = i_work_area-structure
      ).
    ELSE.
      r_result = xsdbool(
        i_work_area-length = i_table-row_length
        AND i_work_area-decimals = i_table-row_decimals
        AND i_work_area-table = i_table-row_table
      ).
    ENDIF.
  ENDMETHOD.

  METHOD convert.
    CLEAR e_conversion.
    DATA(l_work_area) = c_ir-sources[ i_work_area ].
    DATA(l_work_area_is_table) = xsdbool( l_work_area-type = `table` ).
    DATA(l_row_is_table) = xsdbool( i_table-row_type = `table` ).
    IF l_work_area_is_table <> l_row_is_table.
      e_conversion-reason = |a work area of another type than the row type of the table is not |
        && |compiled yet|.
      RETURN.
    ENDIF.
    DATA(l_variable) = zabap2g_ir=>row_variable( i_table = i_table i_name = i_name ).
    zabap2g_ir=>add_variable(
      EXPORTING
        i_source = l_variable
      IMPORTING
        e_source = e_conversion-row
      CHANGING
        c_self = c_ir
    ).
    IF i_table-row_type = `structure` OR l_work_area-type = `structure`.
      DATA(l_row) = c_ir-sources[ e_conversion-row ].
      e_conversion-reason = zabap2g_lower=>structure_move(
        ir     = c_ir
        target = l_work_area
        value  = l_row
      ).
    ENDIF.
    IF e_conversion-reason IS INITIAL.
      zabap2g_row_target=>add_moves(
        EXPORTING
          i_work_area = i_work_area
        CHANGING
          c_conversion = e_conversion
          c_ir         = c_ir
      ).
    ENDIF.
  ENDMETHOD.

  METHOD add_moves.
    c_conversion-moves = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
    IF c_ir-sources[ i_work_area ]-type = `table`.
      c_conversion-reason = zabap2g_lower=>table_move(
        EXPORTING
          target = i_work_area
          value  = c_conversion-row
          list   = c_conversion-moves
          exact  = abap_false
        CHANGING
          ir = c_ir
      ).
      RETURN.
    ENDIF.
    DATA(l_move) = VALUE zabap2g_ir=>ty_statement(
      kind     = `move`
      variable = i_work_area
      value    = c_conversion-row
    ).
    zabap2g_ir=>append_statement(
      EXPORTING
        list      = c_conversion-moves
        statement = l_move
      CHANGING
        ir = c_ir
    ).
  ENDMETHOD.
ENDCLASS.
