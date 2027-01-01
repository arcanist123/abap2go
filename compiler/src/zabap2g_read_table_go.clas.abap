"! Writes the Go of READ TABLE, and of the search of a table expression, which is the same statement
"! with an option function.
CLASS zabap2g_read_table_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  METHODS constructor IMPORTING i_code TYPE REF TO zabap2g_code.
  "! Writes the statement as a block, which is the body of a function for a table expression.
  METHODS write
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
PRIVATE SECTION.
  DATA code       TYPE REF TO zabap2g_code.
  DATA row_search TYPE REF TO zabap2g_row_search_go.
  "! A table expression returns what it has found, and sets system fields only behind ASSIGN.
  METHODS write_function
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search.
  "! Behind ASSIGN: a reference to the row, an initial one where it is missing.
  METHODS write_assign_function
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search.
  METHODS write_index_function IMPORTING i_search TYPE zabap2g_row_search_go=>t_search.
  METHODS write_statement
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_pointer
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search.
  METHODS write_work_area
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_comparison
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search.
  "! The row is moved into a work area of another type.
  METHODS write_conversion
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_transported
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  "! The assignment of a component of the row to the one of the work area.
  CLASS-METHODS component_assignment
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_search    TYPE zabap2g_row_search_go=>t_search
      i_path      TYPE string
      i_work_area TYPE string
    RETURNING
      VALUE(r_result) TYPE string.
  "! The same for a part of a character-like component, as its path, offset and length.
  CLASS-METHODS subfield_assignment
    IMPORTING
      i_parts     TYPE zabap2g_code=>t_lines
      i_work_area TYPE string
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS compared
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    RETURNING
      VALUE(r_result) TYPE zabap2g_code=>t_lines.
ENDCLASS.

CLASS zabap2g_read_table_go IMPLEMENTATION.
  METHOD constructor.
    me->code = i_code.
    me->row_search = NEW zabap2g_row_search_go( i_code ).
  ENDMETHOD.

  METHOD write.
    me->code->open( ).
    me->row_search->write(
      EXPORTING
        i_ir        = i_ir
        i_statement = i_statement
      IMPORTING
        e_search = DATA(l_search)
      CHANGING
        c_state = c_state
    ).
    IF zabap2g_ir=>has_option( i_statement = i_statement i_option = `function` ) = abap_true.
      me->write_function( i_ir = i_ir i_search = l_search ).
    ELSE.
      me->write_statement(
        EXPORTING
          i_ir     = i_ir
          i_search = l_search
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    me->code->close( ).
  ENDMETHOD.

  METHOD write_function.
    DATA(l_statement) = i_search-statement.
    IF zabap2g_ir=>has_option( i_statement = l_statement i_option = `line` ) = abap_true.
      me->code->add( |row, _, _ := { i_search-call }| ).
      me->code->add( `return abap.ExistingRow(row)` ).
    ELSEIF zabap2g_ir=>has_option( i_statement = l_statement i_option = `optional` ) = abap_true.
      me->code->add( |row, _, _ := { i_search-call }| ).
      me->code->add( `return row` ).
    ELSEIF zabap2g_ir=>has_option( i_statement = l_statement i_option = `assign` ) = abap_true.
      me->write_assign_function( i_ir = i_ir i_search = i_search ).
    ELSEIF zabap2g_ir=>has_option( i_statement = l_statement i_option = `exists` ) = abap_true.
      me->code->add( |_, rc, _ := { i_search-call }| ).
      me->code->add( `return rc == 0` ).
    ELSE.
      me->write_index_function( i_search ).
    ENDIF.
  ENDMETHOD.

  METHOD write_assign_function.
    me->code->add( |row, rc, tabix := { i_search-call }| ).
    me->code->add( `session.Sy.Subrc = rc` ).
    me->code->add( `session.Sy.Tabix = tabix` ).
    me->code->open( `if row == nil` ).
    me->code->add( |return abap.RefOf[{ i_search-type }]\{\}| ).
    me->code->close( ).
    DATA(l_table) = i_search-table.
    DATA(l_lock) = `nil`.
    IF l_table-pointed = abap_true
        OR l_table-written = abap_true
        OR l_table-base <> 0
        OR l_table-secondary IS NOT INITIAL.
      l_lock = zabap2g_emit=>lock_name( ir = i_ir table = i_search-table_type ).
    ENDIF.
    DATA(l_source) = i_search-statement-variable.
    l_lock = zabap2g_emit=>row_lock( ir = i_ir table = l_source lock = l_lock ).
    DATA(l_reference) = |abap.RefFound({ i_search-place }, row, { l_lock })|.
    DATA(l_owner) = zabap2g_emit=>row_owner( ir = i_ir table = l_source ).
    IF l_owner IS NOT INITIAL.
      l_reference = |{ l_reference }.Of({ l_owner })|.
    ENDIF.
    me->code->add( |return { l_reference }| ).
  ENDMETHOD.

  METHOD write_index_function.
    DATA(l_is_hashed) = xsdbool( i_search-table-kind = `hashed` ).
    DATA(l_tabix) = COND string( WHEN l_is_hashed = abap_true THEN `_` ELSE `tabix` ).
    DATA(l_index) = COND string( WHEN l_is_hashed = abap_true THEN `-1` ELSE `tabix` ).
    me->code->add( |_, rc, { l_tabix } := { i_search-call }| ).
    me->code->open( `if rc != 0` ).
    me->code->add( `return 0` ).
    me->code->close( ).
    me->code->add( |return { l_index }| ).
  ENDMETHOD.

  METHOD write_statement.
    DATA(l_row) = zabap2g_ir=>row_variable( i_table = i_search-table i_name = `` ).
    DATA(l_length) = zabap2g_emit=>row_length( ir = i_ir table = i_search-table row = l_row ).
    me->code->add( |row, rc, tabix := { i_search-call }| ).
    me->code->add( `session.Sy.Subrc = rc` ).
    me->code->add( `session.Sy.Tabix = tabix` ).
    me->code->add( |session.Sy.Tfill = { i_search-place }.Lines()| ).
    me->code->add( |session.Sy.Tleng = { l_length }| ).
    IF i_search-statement-target = 0.
      me->code->add( `_ = row` ).
      RETURN.
    ENDIF.
    me->code->open( `if row != nil` ).
    IF zabap2g_ir=>has_option(
      i_statement = i_search-statement
      i_option    = `assigning`
    ) = abap_true.
      me->write_pointer( i_ir = i_ir i_search = i_search ).
    ELSE.
      me->write_work_area(
        EXPORTING
          i_ir     = i_ir
          i_search = i_search
        CHANGING
          c_state = c_state
      ).
    ENDIF.
    me->code->close( ).
  ENDMETHOD.

  METHOD write_pointer.
    DATA(l_source) = i_search-statement-variable.
    DATA(l_target) = i_ir-sources[ i_search-statement-target ].
    DATA(l_name) = zabap2g_emit=>pointer_name( l_target ).
    DATA(l_table_lock) = zabap2g_emit=>lock_name( ir = i_ir table = i_search-table_type ).
    DATA(l_lock) = zabap2g_emit=>row_lock( ir = i_ir table = l_source lock = l_table_lock ).
    DATA(l_owner) = zabap2g_emit=>row_owner( ir = i_ir table = l_source ).
    DATA(l_reference) = zabap2g_emit=>row_reference(
      ir     = i_ir
      table  = l_source
      place  = i_search-place
      target = i_search-statement-target
      fn     = `RefFound`
      at     = `row`
      lock   = l_lock
      owner  = l_owner
    ).
    me->code->add( |{ l_name } = { l_reference }| ).
    IF zabap2g_ir=>has_option( i_statement = i_search-statement i_option = `unassign` ) = abap_true.
      me->code->otherwise( ).
      me->code->add(
        |{ l_name } = abap.RefOf[{ zabap2g_emit=>go_type( l_target ) }]\{\}|
      ).
    ENDIF.
  ENDMETHOD.

  METHOD write_work_area.
    DATA(l_statement) = i_search-statement.
    DATA(l_compares_all) = zabap2g_ir=>has_option(
      i_statement = l_statement
      i_option    = `compare_all`
    ).
    IF l_compares_all = abap_true OR i_search-compared IS NOT INITIAL.
      me->write_comparison( i_ir = i_ir i_search = i_search ).
    ENDIF.
    IF l_statement-label <> 0.
      me->write_conversion(
        EXPORTING
          i_ir     = i_ir
          i_search = i_search
        CHANGING
          c_state = c_state
      ).
    ELSEIF i_search-transported IS NOT INITIAL.
      me->write_transported(
        EXPORTING
          i_ir     = i_ir
          i_search = i_search
        CHANGING
          c_state = c_state
      ).
    ELSE.
      DATA(l_assignment) = zabap2g_emit=>row_assignment(
        EXPORTING
          ir     = i_ir
          table  = i_search-table_type
          target = l_statement-target
          row    = `*row`
        CHANGING
          state = c_state
      ).
      me->code->add( l_assignment ).
    ENDIF.
  ENDMETHOD.

  METHOD write_comparison.
    DATA(l_work_area) = zabap2g_emit=>go_name( i_ir-sources[ i_search-statement-target ] ).
    DATA(l_components) = zabap2g_read_table_go=>compared( i_ir = i_ir i_search = i_search ).
    DATA(l_comparisons) = zabap2g_emit=>row_comparisons(
      ir    = i_ir
      table = i_search-table_type
      items = l_components
      a     = `row`
      b     = `wa`
    ).
    DATA(l_differs) = concat_lines_of( table = l_comparisons sep = ` != 0 || ` ).
    me->code->add( |wa := &{ l_work_area }| ).
    me->code->open( |if { l_differs } != 0| ).
    me->code->add( `session.Sy.Subrc = 2` ).
    me->code->close( ).
  ENDMETHOD.

  METHOD write_conversion.
    " the exceptions of a conversion end the program
    DATA(l_name) = zabap2g_emit=>go_name( i_ir-sources[ i_search-statement-label ] ).
    DATA l_moves TYPE zabap2g_code=>t_lines.
    zabap2g_emit=>statement_conversions(
      EXPORTING
        ir   = i_ir
        list = i_search-statement-otherwise
      CHANGING
        state = c_state
        lines = l_moves
    ).
    me->code->add( |{ l_name } := *row| ).
    me->code->add_lines( l_moves ).
  ENDMETHOD.

  METHOD write_transported.
    DATA(l_target) = i_search-statement-target.
    DATA(l_work_area) = i_ir-sources[ l_target ].
    DATA(l_place) = zabap2g_emit=>go_name( l_work_area ).
    IF l_work_area-type = `structure` AND l_work_area-structure <> i_search-table-row_structure.
      " another, compatible structure type
      DATA(l_pointer) = zabap2g_emit=>work_pointer(
        ir     = i_ir
        table  = i_search-table_type
        target = l_target
      ).
      l_place = |({ l_pointer })|.
    ENDIF.
    LOOP AT i_search-transported INTO DATA(l_component).
      DATA l_parts TYPE zabap2g_code=>t_lines.
      SPLIT l_component AT ` ` INTO TABLE l_parts.
      DATA(l_assignment) = ``.
      IF l_component = `table_line`.
        l_assignment = zabap2g_emit=>row_assignment(
          EXPORTING
            ir     = i_ir
            table  = i_search-table_type
            target = l_target
            row    = `*row`
          CHANGING
            state = c_state
        ).
      ELSEIF lines( l_parts ) = 3.
        l_assignment = zabap2g_read_table_go=>subfield_assignment(
          i_parts     = l_parts
          i_work_area = l_place
        ).
      ELSE.
        l_assignment = zabap2g_read_table_go=>component_assignment(
          i_ir        = i_ir
          i_search    = i_search
          i_path      = l_component
          i_work_area = l_place
        ).
      ENDIF.
      me->code->add( l_assignment ).
    ENDLOOP.
  ENDMETHOD.

  METHOD component_assignment.
    DATA(l_value) = zabap2g_emit=>key_access( row = `row` path = i_path ).
    DATA(l_target) = zabap2g_emit=>key_access( row = i_work_area path = i_path ).
    DATA(l_component) = zabap2g_emit=>leaf_source(
      ir    = i_ir
      table = i_search-table_type
      path  = i_path
    ).
    r_result = |{ l_target } = { l_value }|.
    " the work area keeps its tables and takes copies of the rows
    IF l_component-type = `table`.
      DATA(l_move) = zabap2g_emit=>table_function(
        ir    = i_ir
        table = l_component-table
        name  = `Move`
      ).
      r_result = |{ l_move }({ l_target }, { l_value })|.
    ELSEIF l_component-type = `structure`.
      DATA(l_structure) = l_component-structure.
      IF zabap2g_ir=>has_tables( ir = i_ir structure = l_structure ) = abap_true.
        r_result = |moveS{ l_structure }(&{ l_target }, { l_value })|.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD subfield_assignment.
    " a character has two bytes
    DATA(l_first) = CONV i( i_parts[ 2 ] ) * 2.
    DATA(l_last) = l_first + CONV i( i_parts[ 3 ] ) * 2.
    DATA(l_path) = i_parts[ 1 ].
    DATA(l_value) = zabap2g_emit=>key_access( row = `row` path = l_path ).
    DATA(l_target) = zabap2g_emit=>key_access( row = i_work_area path = l_path ).
    r_result = |{ l_target } = { l_target }[:{ l_first }] + { l_value }[{ l_first }:{ l_last }] + |
      && |{ l_target }[{ l_last }:]|.
  ENDMETHOD.

  METHOD compared.
    r_result = i_search-compared.
    IF r_result IS INITIAL AND i_search-table-row_type = `structure`.
      DATA(l_leaves) = zabap2g_ir=>leaves( ir = i_ir structure = i_search-table-row_structure ).
      LOOP AT l_leaves INTO DATA(l_leaf).
        APPEND l_leaf-name TO r_result.
      ENDLOOP.
    ELSEIF r_result IS INITIAL.
      APPEND `table_line` TO r_result.
    ENDIF.
    r_result = zabap2g_emit=>attributes_last( r_result ).
  ENDMETHOD.
ENDCLASS.
