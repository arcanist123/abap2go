"! Writes the Go that searches the row of READ TABLE and of a table expression.
CLASS zabap2g_row_search_go DEFINITION PUBLIC FINAL CREATE PUBLIC.
PUBLIC SECTION.
  "! What is searched, and the Go for it. place is the table, type the type of a row, match the
  "! condition of WHERE as a function, and call the search, which gives the row, rc and tabix.
  "! The components are paths, or paths with offset and length:
  "! <ul><li>free: of a free key, those in a key row of their own with its Go variable in front</li>
  "! <li>condition_key: of the key that the condition of WHERE gives</li>
  "! <li>compared and transported: behind COMPARING and TRANSPORTING</li></ul>
  TYPES BEGIN OF t_search.
    TYPES statement     TYPE zabap2g_ir=>ty_statement.
    TYPES table_type    TYPE i.
    TYPES table         TYPE zabap2g_ir=>ty_table.
    TYPES place         TYPE string.
    TYPES type          TYPE string.
    TYPES match         TYPE string.
    TYPES call          TYPE string.
    TYPES free          TYPE zabap2g_code=>t_lines.
    TYPES condition_key TYPE zabap2g_code=>t_lines.
    TYPES compared      TYPE zabap2g_code=>t_lines.
    TYPES transported   TYPE zabap2g_code=>t_lines.
  TYPES END OF t_search.
  METHODS constructor IMPORTING i_code TYPE REF TO zabap2g_code.
  "! Writes what the search needs in front of it. The caller writes the search itself.
  METHODS write
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    EXPORTING
      e_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
PRIVATE SECTION.
  DATA code TYPE REF TO zabap2g_code.
  "! A table that a table expression gives is searched only once.
  METHODS write_front
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_search TYPE zabap2g_row_search_go=>t_search.
  "! Ends the search of a chain where the row in front is missing.
  METHODS write_missing_front
    IMPORTING
      i_name TYPE string
    CHANGING
      c_search TYPE zabap2g_row_search_go=>t_search.
  METHODS write_operands
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_search TYPE zabap2g_row_search_go=>t_search
      c_state  TYPE zabap2g_emit=>ty_state.
  "! The Go variable key points at the work area of FROM or at the key row.
  METHODS write_key
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    CHANGING
      c_state TYPE zabap2g_emit=>ty_state.
  METHODS write_components
    IMPORTING
      i_ir TYPE zabap2g_ir=>ty_ir
    CHANGING
      c_search TYPE zabap2g_row_search_go=>t_search
      c_state  TYPE zabap2g_emit=>ty_state.
  CLASS-METHODS condition_call
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS free_key_call
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_search TYPE zabap2g_row_search_go=>t_search
    RETURNING
      VALUE(r_result) TYPE string.
  CLASS-METHODS linear_call
    IMPORTING
      i_search TYPE zabap2g_row_search_go=>t_search
      i_match  TYPE string
    RETURNING
      VALUE(r_result) TYPE string.
  "! The components of the primary key from its first one on that the free key names as a whole.
  CLASS-METHODS initial_key
    IMPORTING
      i_search TYPE zabap2g_row_search_go=>t_search
    RETURNING
      VALUE(r_result) TYPE zabap2g_code=>t_lines.
  "! The Go function that says whether a row has the components of the key.
  CLASS-METHODS match_by_components
    IMPORTING
      i_ir         TYPE zabap2g_ir=>ty_ir
      i_search     TYPE zabap2g_row_search_go=>t_search
      i_components TYPE zabap2g_code=>t_lines
    RETURNING
      VALUE(r_result) TYPE string.
  "! The Go function that says where a row is relative to the components of the key.
  CLASS-METHODS order_by_components
    IMPORTING
      i_ir         TYPE zabap2g_ir=>ty_ir
      i_search     TYPE zabap2g_row_search_go=>t_search
      i_components TYPE zabap2g_code=>t_lines
    RETURNING
      VALUE(r_result) TYPE string.
ENDCLASS.

CLASS zabap2g_row_search_go IMPLEMENTATION.
  METHOD constructor.
    me->code = i_code.
  ENDMETHOD.

  METHOD write.
    DATA(l_table_type) = i_ir-sources[ i_statement-variable ]-table.
    DATA(l_table) = i_ir-tables[ l_table_type ].
    DATA(l_place) = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = i_statement-variable
      CHANGING
        state = c_state
    ).
    DATA(l_row) = zabap2g_ir=>row_variable( i_table = l_table i_name = `` ).
    DATA(l_type) = zabap2g_emit=>go_type( l_row ).
    e_search = VALUE #(
      statement  = i_statement
      table_type = l_table_type
      table      = l_table
      place      = l_place
      type       = l_type
    ).
    me->write_front(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_search = e_search
    ).
    me->write_operands(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_search = e_search
        c_state  = c_state
    ).
    me->write_key(
      EXPORTING
        i_ir     = i_ir
        i_search = e_search
      CHANGING
        c_state = c_state
    ).
    me->write_components(
      EXPORTING
        i_ir = i_ir
      CHANGING
        c_search = e_search
        c_state  = c_state
    ).
    IF zabap2g_ir=>has_option( i_statement = i_statement i_option = `index` ) = abap_true.
      DATA(l_index) = zabap2g_emit=>operand_at(
        EXPORTING
          ir = i_ir
          id = i_statement-index
        CHANGING
          state = c_state
      ).
      e_search-call = |abap.ReadIndex({ e_search-place }, { l_index })|.
    ELSEIF i_statement-condition <> 0.
      e_search-call = zabap2g_row_search_go=>condition_call( i_ir = i_ir i_search = e_search ).
    ELSEIF zabap2g_ir=>has_option( i_statement = i_statement i_option = `free` ) = abap_true.
      e_search-call = zabap2g_row_search_go=>free_key_call( i_ir = i_ir i_search = e_search ).
    ELSE.
      e_search-call = zabap2g_emit=>primary_search(
        ir    = i_ir
        table = l_table_type
        go    = e_search-place
      ).
    ENDIF.
  ENDMETHOD.

  METHOD write_front.
    DATA(l_source) = i_ir-sources[ c_search-statement-variable ]-name.
    IF find( val = l_source sub = `%line` ) <> 0 AND find( val = l_source sub = `%value` ) <> 0.
      RETURN.
    ENDIF.
    DATA(l_name) = zabap2g_emit=>line_name( l_source ).
    me->write_missing_front(
      EXPORTING
        i_name = l_name
      CHANGING
        c_search = c_search
    ).
    me->code->add( |from := { c_search-place }| ).
    c_search-place = `from`.
  ENDMETHOD.

  METHOD write_missing_front.
    DATA(l_statement) = c_search-statement.
    DATA(l_row) = `before`.
    DATA(l_missing) = ``.
    IF zabap2g_ir=>has_option(
      i_statement = l_statement
      i_option    = `function optional`
    ) = abap_true.
      l_missing = `nil`.
    ELSEIF zabap2g_ir=>has_option(
      i_statement = l_statement
      i_option    = `function exists`
    ) = abap_true.
      l_missing = `false`.
    ELSEIF zabap2g_ir=>has_option(
      i_statement = l_statement
      i_option    = `function tabix`
    ) = abap_true.
      l_missing = `0`.
    ELSEIF zabap2g_ir=>has_option(
      i_statement = l_statement
      i_option    = `function assign`
    ) = abap_true.
      l_row = `before.P`.
      l_missing = |abap.RefOf[{ c_search-type }]\{\}|.
    ELSE.
      RETURN.
    ENDIF.
    me->code->add( |before := { i_name }()| ).
    me->code->open( |if { l_row } == nil| ).
    me->code->add( |return { l_missing }| ).
    me->code->close( ).
    c_search-place = replace( val = c_search-place sub = |{ i_name }()| with = l_row ).
  ENDMETHOD.

  METHOD write_operands.
    DATA(l_statement) = c_search-statement.
    IF l_statement-body <> 0.
      DATA l_conversions TYPE zabap2g_code=>t_lines.
      zabap2g_emit=>statement_conversions(
        EXPORTING
          ir   = i_ir
          list = l_statement-body
        CHANGING
          state = c_state
          lines = l_conversions
      ).
      IF l_statement-condition <> 0.
        " the operands of WHERE are evaluated for an empty table, too
        me->code->add_lines( l_conversions ).
      ELSE.
        me->code->open( |if { c_search-place }.Lines() > 0| ).
        me->code->add_lines( l_conversions ).
        me->code->close( ).
      ENDIF.
    ENDIF.
    IF l_statement-condition <> 0.
      " where_function takes the variable that stands for the row from label
      l_statement-label = l_statement-value.
      c_search-match = zabap2g_emit=>where_function(
        EXPORTING
          ir        = i_ir
          statement = l_statement
        CHANGING
          state = c_state
      ).
    ENDIF.
  ENDMETHOD.

  METHOD write_key.
    DATA(l_value) = i_search-statement-value.
    IF l_value = 0 OR i_search-statement-condition <> 0.
      RETURN.
    ENDIF.
    DATA(l_source) = i_ir-sources[ l_value ].
    DATA(l_key) = zabap2g_emit=>operand_at(
      EXPORTING
        ir = i_ir
        id = l_value
      CHANGING
        state = c_state
    ).
    IF l_source-kind <> `variable` AND l_source-kind <> `component`.
      me->code->add( |keyValue := { l_key }| ).
      l_key = `keyValue`.
    ENDIF.
    DATA(l_structure) = i_search-table-row_structure.
    IF l_source-type = `structure` AND l_source-structure <> l_structure.
      " a work area of another, compatible structure type
      me->code->add( |key := abap.Cast[s{ l_structure }](&{ l_key })| ).
    ELSE.
      me->code->add( |key := &{ l_key }| ).
    ENDIF.
    me->code->add( `_ = key` ).
  ENDMETHOD.

  METHOD write_components.
    DATA l_key_rows TYPE zabap2g_code=>t_lines.
    DATA(l_next) = c_search-statement-arguments.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      l_next = l_argument-next.
      SPLIT l_argument-kind AT ` ` INTO DATA(l_kind) DATA(l_component).
      CASE l_kind.
      WHEN `free`.
        APPEND l_component TO c_search-free.
      WHEN `object`.
        " in a key row of its own, whose source is in front of the path
        SPLIT l_component AT ` ` INTO DATA(l_key_row) DATA(l_path).
        APPEND |@key{ l_key_row } { l_path }| TO c_search-free.
        IF NOT line_exists( l_key_rows[ table_line = l_key_row ] ).
          APPEND l_key_row TO l_key_rows.
          DATA(l_place) = zabap2g_emit=>operand_at(
            EXPORTING
              ir = i_ir
              id = CONV i( l_key_row )
            CHANGING
              state = c_state
          ).
          me->code->add( |key{ l_key_row } := &{ l_place }| ).
        ENDIF.
      WHEN `row`.
        DATA(l_row) = zabap2g_emit=>operand_at(
          EXPORTING
            ir = i_ir
            id = l_argument-source
          CHANGING
            state = c_state
        ).
        me->code->add( |key := &{ l_row }| ).
      WHEN `key`.
        APPEND l_component TO c_search-condition_key.
      WHEN `compare`.
        APPEND l_component TO c_search-compared.
      WHEN `transport`.
        APPEND l_component TO c_search-transported.
      WHEN OTHERS.
        ASSERT |unknown kind of component { l_kind }| = ||.
      ENDCASE.
    ENDWHILE.
  ENDMETHOD.

  METHOD condition_call.
    DATA(l_place) = i_search-place.
    IF i_search-condition_key IS INITIAL.
      r_result = zabap2g_row_search_go=>linear_call( i_search = i_search i_match = i_search-match ).
    ELSEIF i_search-table-kind = `hashed`.
      r_result = |abap.ReadHashed({ l_place }, key, { i_search-match })|.
    ELSE.
      DATA(l_order) = zabap2g_row_search_go=>order_by_components(
        i_ir         = i_ir
        i_search     = i_search
        i_components = i_search-condition_key
      ).
      r_result = |abap.ReadSortedWhere({ l_place }, { l_order }, { i_search-match })|.
    ENDIF.
  ENDMETHOD.

  METHOD free_key_call.
    DATA(l_place) = i_search-place.
    DATA(l_kind) = i_search-table-kind.
    DATA(l_is_binary) = zabap2g_ir=>has_option(
      i_statement = i_search-statement
      i_option    = `binary`
    ).
    IF l_is_binary = abap_true AND l_kind = `standard`.
      " BINARY SEARCH compares in the order that is written
      DATA(l_written_order) = zabap2g_row_search_go=>order_by_components(
        i_ir         = i_ir
        i_search     = i_search
        i_components = i_search-free
      ).
      r_result = |abap.ReadBinary({ l_place }, { l_written_order })|.
      RETURN.
    ENDIF.
    DATA(l_initial_key) = zabap2g_row_search_go=>initial_key( i_search ).
    SPLIT i_search-table-keys AT ` ` INTO TABLE DATA(l_keys).
    DATA(l_has_whole_key) = xsdbool(
      l_initial_key IS NOT INITIAL
      AND lines( l_initial_key ) = lines( l_keys )
    ).
    DATA(l_components) = zabap2g_emit=>attributes_last( i_search-free ).
    IF l_initial_key IS INITIAL
        OR l_kind = `standard`
        OR ( l_kind = `hashed` AND l_has_whole_key = abap_false ).
      DATA(l_match_all) = zabap2g_row_search_go=>match_by_components(
        i_ir         = i_ir
        i_search     = i_search
        i_components = l_components
      ).
      r_result = zabap2g_row_search_go=>linear_call( i_search = i_search i_match = l_match_all ).
      RETURN.
    ENDIF.
    DATA l_others TYPE zabap2g_code=>t_lines.
    LOOP AT l_components INTO DATA(l_component).
      IF NOT line_exists( l_initial_key[ table_line = l_component ] ).
        APPEND l_component TO l_others.
      ENDIF.
    ENDLOOP.
    DATA(l_match) = zabap2g_row_search_go=>match_by_components(
      i_ir         = i_ir
      i_search     = i_search
      i_components = l_others
    ).
    IF l_kind = `hashed`.
      r_result = |abap.ReadHashed({ l_place }, key, { l_match })|.
    ELSE.
      DATA(l_order) = zabap2g_row_search_go=>order_by_components(
        i_ir         = i_ir
        i_search     = i_search
        i_components = l_initial_key
      ).
      DATA(l_is_whole) = COND string( WHEN l_has_whole_key = abap_true THEN `true` ELSE `false` ).
      r_result = |abap.ReadSorted({ l_place }, { l_order }, { l_match }, { l_is_whole })|.
    ENDIF.
  ENDMETHOD.

  METHOD linear_call.
    DATA(l_is_hashed) = COND string( WHEN i_search-table-kind = `hashed` THEN `true` ELSE `false` ).
    r_result = |abap.ReadLinear({ i_search-place }, { i_match }, { l_is_hashed })|.
  ENDMETHOD.

  METHOD initial_key.
    SPLIT i_search-table-keys AT ` ` INTO TABLE DATA(l_keys).
    LOOP AT l_keys INTO DATA(l_key).
      IF NOT line_exists( i_search-free[ table_line = l_key ] ).
        RETURN.
      ENDIF.
      APPEND l_key TO r_result.
    ENDLOOP.
  ENDMETHOD.

  METHOD match_by_components.
    DATA(l_comparisons) = zabap2g_emit=>row_comparisons(
      ir    = i_ir
      table = i_search-table_type
      items = i_components
      a     = `r`
      b     = `key`
    ).
    r_result = zabap2g_emit=>match_function( comparisons = l_comparisons type = i_search-type ).
  ENDMETHOD.

  METHOD order_by_components.
    DATA(l_comparisons) = zabap2g_emit=>row_comparisons(
      ir    = i_ir
      table = i_search-table_type
      items = i_components
      a     = `r`
      b     = `key`
    ).
    r_result = zabap2g_emit=>order_function( comparisons = l_comparisons type = i_search-type ).
  ENDMETHOD.
ENDCLASS.
