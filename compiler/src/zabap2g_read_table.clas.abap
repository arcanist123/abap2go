"! The statement READ TABLE: its parts as they are written, and its lowering.
CLASS zabap2g_read_table DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The parts of the statement. Those of type i are nodes of the syntax tree, 0 for what is not
  "! written.
  TYPES BEGIN OF t_self.
    TYPES table              TYPE i.
    TYPES row                TYPE zabap2g_row_search=>t_row.
    TYPES condition          TYPE i.
    TYPES key                TYPE i.
    TYPES compared           TYPE zabap2g_row_search=>t_names.
    TYPES compares_all       TYPE abap_bool.
    TYPES transported        TYPE zabap2g_row_search=>t_names.
    TYPES transports_all     TYPE abap_bool.
    TYPES transports_nothing TYPE abap_bool.
    TYPES result             TYPE i.
    TYPES work_area          TYPE i.
    TYPES field_symbol       TYPE i.
    TYPES reference          TYPE i.
    TYPES unassigns          TYPE abap_bool.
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
      VALUE(r_result) TYPE zabap2g_read_table=>t_self.
  "! Appends the statement to its list, or adds the findings why it is not compiled.
  CLASS-METHODS lower
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
PRIVATE SECTION.
  "! A component behind COMPARING or TRANSPORTING: compare or transport, and how it is written.
  TYPES BEGIN OF t_field.
    TYPES kind TYPE string.
    TYPES name TYPE string.
  TYPES END OF t_field.
  TYPES t_fields TYPE STANDARD TABLE OF zabap2g_read_table=>t_field WITH EMPTY KEY.
  "! Whether all parts are known, and say which row is read and where it goes.
  CLASS-METHODS is_compiled
    IMPORTING
      i_self TYPE zabap2g_read_table=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS add_word
    IMPORTING
      i_word TYPE string
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_expression
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_source
    IMPORTING
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_result
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_key_component
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_transported
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_field
    IMPORTING
      i_name TYPE string
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS add_subfield
    IMPORTING
      i_text TYPE string
    CHANGING
      c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS take_all_or_no_fields CHANGING c_self TYPE zabap2g_read_table=>t_self.
  CLASS-METHODS lower_table
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The first row that WHERE selects. Its operands are evaluated once, ahead of the search.
  CLASS-METHODS lower_condition
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_row
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! ASSIGNING and REFERENCE INTO: the target points at the row.
  CLASS-METHODS lower_pointer
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_work_area
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The row is moved into a work area of another type, by way of a variable of its own type.
  CLASS-METHODS lower_conversion
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_fields
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  CLASS-METHODS lower_field
    IMPORTING
      i_dump  TYPE zabap2g_dump=>ty_dump
      i_field TYPE zabap2g_read_table=>t_field
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! Adds a finding, and makes the target invalid, so that the statement is left out.
  CLASS-METHODS refuse_target
    IMPORTING
      i_dump   TYPE zabap2g_dump=>ty_dump
      i_reason TYPE string
    CHANGING
      c_self    TYPE zabap2g_read_table=>t_self
      c_ir      TYPE zabap2g_ir=>ty_ir
      c_context TYPE zabap2g_lower=>ty_context.
  "! The components behind COMPARING, then those behind TRANSPORTING.
  CLASS-METHODS fields
    IMPORTING
      i_self TYPE zabap2g_read_table=>t_self
    RETURNING
      VALUE(r_result) TYPE zabap2g_read_table=>t_fields.
  CLASS-METHODS table_type
    IMPORTING
      i_self TYPE zabap2g_read_table=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE i.
  "! Whether a work area takes the rows of a table as they are.
  CLASS-METHODS has_row_type
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_table     TYPE zabap2g_ir=>ty_table
      i_work_area TYPE zabap2g_ir=>ty_source
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS has_invalid
    IMPORTING
      i_self TYPE zabap2g_read_table=>t_self
      i_ir   TYPE zabap2g_ir=>ty_ir
    RETURNING
      VALUE(r_result) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_read_table IMPLEMENTATION.
  METHOD parse.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    r_result-node = i_node.
    r_result-list = i_list.
    " behind READ and TABLE
    r_result-table = l_children[ 3 ].
    LOOP AT l_children INTO DATA(l_child) FROM 4.
      IF i_dump-nodes[ l_child ]-level = `token`.
        DATA(l_word) = zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
        zabap2g_read_table=>add_word(
          EXPORTING
            i_word = l_word
          CHANGING
            c_self = r_result
        ).
      ELSE.
        zabap2g_read_table=>add_expression(
          EXPORTING
            i_dump = i_dump
            i_node = l_child
          CHANGING
            c_self = r_result
        ).
      ENDIF.
    ENDLOOP.
    zabap2g_read_table=>take_all_or_no_fields( CHANGING c_self = r_result ).
  ENDMETHOD.

  METHOD is_compiled.
    DATA(l_has_row) = xsdbool(
      i_self-row-index <> 0
      OR i_self-row-from <> 0
      OR i_self-condition <> 0
      OR i_self-row-key_values IS NOT INITIAL
    ).
    DATA(l_has_target) = xsdbool(
      i_self-work_area <> 0
      OR i_self-field_symbol <> 0
      OR i_self-reference <> 0
      OR i_self-transports_nothing = abap_true
    ).
    DATA(l_has_key_values) = xsdbool(
      lines( i_self-row-key_names ) = lines( i_self-row-key_values )
    ).
    r_result = xsdbool(
      i_self-has_unknown = abap_false
      AND i_self-result <> 0
      AND l_has_row = abap_true
      AND l_has_target = abap_true
      AND l_has_key_values = abap_true
    ).
  ENDMETHOD.

  METHOD add_word.
    CASE i_word.
    WHEN `INDEX` OR `FROM` OR `WITH` OR `USING` OR `WHERE` OR `COMPARING` OR `TRANSPORTING`.
      c_self-addition = i_word.
    WHEN `TABLE`.
      c_self-row-is_table_key = abap_true.
    WHEN `KEY`.
      IF c_self-addition = `WITH`.
        c_self-addition = i_word.
      ELSEIF c_self-addition <> `USING`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `COMPONENTS`.
      IF c_self-addition <> `KEY`.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `BINARY` OR `SEARCH`.
      c_self-row-is_binary_search = abap_true.
    WHEN `ALL`.
      IF c_self-addition = `TRANSPORTING`.
        c_self-transports_all = abap_true.
      ELSE.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `NO`.
      IF c_self-addition = `TRANSPORTING`.
        c_self-transports_nothing = abap_true.
      ELSE.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `FIELDS` OR `.`.
      " FIELDS only follows ALL and NO
      RETURN.
    WHEN OTHERS.
      " such as CASTING, and the = of WITH KEY = dobj
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_expression.
    CASE i_dump-nodes[ i_node ]-kind.
    WHEN `ReadTableTarget`.
      zabap2g_read_table=>add_result(
        EXPORTING
          i_dump = i_dump
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `ComponentCond`.
      c_self-condition = i_node.
    WHEN `Field` OR `SimpleName`.
      IF c_self-addition = `KEY` OR c_self-addition = `USING`.
        c_self-key = i_node.
      ELSE.
        c_self-has_unknown = abap_true.
      ENDIF.
    WHEN `Source`.
      zabap2g_read_table=>add_source(
        EXPORTING
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `ComponentCompareSimple`.
      zabap2g_read_table=>add_key_component(
        EXPORTING
          i_dump = i_dump
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN `FieldSub`.
      DATA(l_name) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
      zabap2g_read_table=>add_field(
        EXPORTING
          i_name = l_name
        CHANGING
          c_self = c_self
      ).
    WHEN `FieldOffset` OR `FieldLength`.
      DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
      zabap2g_read_table=>add_subfield(
        EXPORTING
          i_text = l_text
        CHANGING
          c_self = c_self
      ).
    WHEN `TransportingFields`.
      zabap2g_read_table=>add_transported(
        EXPORTING
          i_dump = i_dump
          i_node = i_node
        CHANGING
          c_self = c_self
      ).
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_source.
    CASE c_self-addition.
    WHEN `INDEX`.
      c_self-row-index = i_node.
    WHEN `FROM`.
      c_self-row-from = i_node.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_result.
    c_self-result = i_node.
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
      c_self-work_area = l_target.
    WHEN `ASSIGNING _`.
      c_self-field_symbol = l_symbol.
    WHEN `ASSIGNING _ ELSE UNASSIGN`.
      c_self-field_symbol = l_symbol.
      c_self-unassigns = abap_true.
    WHEN `REFERENCE INTO _`.
      c_self-reference = l_target.
    WHEN `TRANSPORTING NO FIELDS`.
      c_self-transports_nothing = abap_true.
    WHEN OTHERS.
      c_self-has_unknown = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD add_key_component.
    " pairs of a name and an operand, one behind the other, with = between them
    DATA(l_parts) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    LOOP AT l_parts INTO DATA(l_part).
      DATA(l_row) = i_dump-nodes[ l_part ].
      IF l_row-level <> `expression`.
        CONTINUE.
      ENDIF.
      CASE l_row-kind.
      WHEN `ComponentChainSimple`.
        DATA(l_name) = zabap2g_tree=>text( i_dump = i_dump i_node = l_part ).
        APPEND l_name TO c_self-row-key_names.
      WHEN `Source`.
        APPEND l_part TO c_self-row-key_values.
      WHEN OTHERS.
        c_self-has_unknown = abap_true.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_transported.
    DATA(l_fields) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    LOOP AT l_fields INTO DATA(l_field).
      DATA(l_text) = zabap2g_tree=>text( i_dump = i_dump i_node = l_field ).
      CASE i_dump-nodes[ l_field ]-kind.
      WHEN `FieldSub`.
        zabap2g_read_table=>add_field(
          EXPORTING
            i_name = l_text
          CHANGING
            c_self = c_self
        ).
      WHEN `FieldOffset` OR `FieldLength`.
        zabap2g_read_table=>add_subfield(
          EXPORTING
            i_text = l_text
          CHANGING
            c_self = c_self
        ).
      WHEN OTHERS.
        c_self-has_unknown = abap_true.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_field.
    IF c_self-addition <> `COMPARING`.
      APPEND i_name TO c_self-transported.
    ELSEIF to_upper( i_name ) = `TRANSPORTING`.
      " in COMPARING c1 TRANSPORTING c2 the tree has all three as fields of COMPARING
      c_self-addition = `TRANSPORTING`.
    ELSE.
      APPEND i_name TO c_self-compared.
    ENDIF.
  ENDMETHOD.

  METHOD add_subfield.
    " an offset or a length belongs to the field in front of it
    IF c_self-addition = `COMPARING` AND c_self-compared IS NOT INITIAL.
      DATA(l_compared) = lines( c_self-compared ).
      c_self-compared[ l_compared ] = c_self-compared[ l_compared ] && i_text.
    ELSEIF c_self-addition = `TRANSPORTING` AND c_self-transported IS NOT INITIAL.
      DATA(l_transported) = lines( c_self-transported ).
      c_self-transported[ l_transported ] = c_self-transported[ l_transported ] && i_text.
    ELSE.
      c_self-has_unknown = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD take_all_or_no_fields.
    " in COMPARING ALL FIELDS and COMPARING NO FIELDS the tree has the words as two fields
    IF lines( c_self-compared ) <> 2.
      RETURN.
    ENDIF.
    CASE to_upper( |{ c_self-compared[ 1 ] } { c_self-compared[ 2 ] }| ).
    WHEN `ALL FIELDS`.
      CLEAR c_self-compared.
      c_self-compares_all = abap_true.
    WHEN `NO FIELDS`.
      CLEAR c_self-compared.
    ENDCASE.
  ENDMETHOD.

  METHOD lower.
    IF zabap2g_read_table=>is_compiled( c_self ) = abap_false.
      DATA(l_reason) = |only READ TABLE itab INTO wa, ASSIGNING <fs>, REFERENCE INTO dref or |
        && |TRANSPORTING NO FIELDS with INDEX, FROM, |
        && |WITH TABLE KEY, WITH KEY or WHERE is compiled yet|.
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
    zabap2g_read_table=>lower_table(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = c_self
        c_ir      = c_ir
        c_context = c_context
    ).
    IF zabap2g_read_table=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      " without the type of the rows nothing else can be checked
      RETURN.
    ENDIF.
    IF c_self-condition <> 0.
      zabap2g_read_table=>lower_condition(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_read_table=>lower_row(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF c_self-field_symbol <> 0 OR c_self-reference <> 0.
      zabap2g_read_table=>lower_pointer(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSEIF c_self-transports_nothing = abap_false.
      zabap2g_read_table=>lower_work_area(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
    IF zabap2g_read_table=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_false.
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
    DATA(l_options) = COND string(
      WHEN c_self-compares_all = abap_true THEN ` compare_all`
      ELSE ``
    ).
    DATA(l_table) = zabap2g_lower=>built_operand(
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
    c_self-statement = VALUE #( kind = `read` variable = l_table options = l_options ).
  ENDMETHOD.

  METHOD lower_condition.
    c_self-statement-options = |{ c_self-statement-options } where|.
    DATA(l_table_type) = zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir ).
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
    " the variable that stands for the row is value, as label is the one of the conversion into the
    " work area
    c_self-statement-value = c_self-statement-label.
    c_self-statement-label = 0.
    DATA(l_moves) = c_self-statement-body.
    zabap2g_lower=>freeze_condition(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        id        = c_self-statement-condition
        row       = c_self-statement-value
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

  METHOD lower_row.
    DATA(l_table_type) = zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_search) = VALUE zabap2g_row_search=>t_self(
      node         = c_self-node
      table_type   = l_table_type
      row          = c_self-row
      list         = c_self-list
      declarations = c_self-list
      statement    = c_self-statement
    ).
    zabap2g_row_search=>lower(
      EXPORTING
        i_dump = i_dump
      CHANGING
        c_self    = l_search
        c_ir      = c_ir
        c_context = c_context
    ).
    c_self-statement = l_search-statement.
  ENDMETHOD.

  METHOD lower_pointer.
    IF zabap2g_read_table=>fields( c_self ) IS NOT INITIAL.
      zabap2g_read_table=>refuse_target(
        EXPORTING
          i_dump   = i_dump
          i_reason = `COMPARING and TRANSPORTING with ASSIGNING and REFERENCE INTO are not compiled`
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      RETURN.
    ENDIF.
    IF c_self-field_symbol <> 0.
      c_self-statement-target = zabap2g_lower=>field_symbol_target(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          node      = c_self-field_symbol
          list      = c_self-list
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ELSE.
      c_self-statement-target = zabap2g_lower=>reference_target(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          node      = c_self-reference
          list      = c_self-list
        CHANGING
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
    zabap2g_ir=>take_missing_as_invalid(
      CHANGING
        c_self   = c_ir
        c_source = c_self-statement-target
    ).
    IF zabap2g_read_table=>has_invalid( i_self = c_self i_ir = c_ir ) = abap_true.
      RETURN.
    ENDIF.
    DATA(l_unassign) = COND string( WHEN c_self-unassigns = abap_true THEN ` unassign` ELSE `` ).
    c_self-statement-options = |{ c_self-statement-options } assigning{ l_unassign }|.
    DATA(l_table_type) = zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir ).
    zabap2g_lower=>flow_pointer(
      EXPORTING
        dump   = i_dump
        target = c_self-statement-target
        table  = l_table_type
      CHANGING
        ir      = c_ir
        context = c_context
    ).
  ENDMETHOD.

  METHOD lower_work_area.
    DATA(l_target) = zabap2g_lower=>work_target(
      EXPORTING
        dump      = i_dump
        statement = c_self-node
        node      = c_self-work_area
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
    DATA(l_table) = c_ir-tables[
      zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir )
    ].
    IF zabap2g_read_table=>has_row_type(
      i_ir        = c_ir
      i_table     = l_table
      i_work_area = l_work_area
    ) = abap_false.
      zabap2g_read_table=>lower_conversion(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ELSE.
      zabap2g_read_table=>lower_fields(
        EXPORTING
          i_dump = i_dump
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
    ENDIF.
  ENDMETHOD.

  METHOD lower_conversion.
    DATA(l_target) = c_self-statement-target.
    DATA(l_work_area) = c_ir-sources[ l_target ].
    DATA(l_table) = c_ir-tables[
      zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir )
    ].
    DATA(l_work_area_is_table) = xsdbool( l_work_area-type = `table` ).
    DATA(l_row_is_table) = xsdbool( l_table-row_type = `table` ).
    IF l_work_area_is_table <> l_row_is_table
        OR c_self-compares_all = abap_true
        OR zabap2g_read_table=>fields( c_self ) IS NOT INITIAL.
      DATA(l_mixed) = |a work area of another type than the row type of the table is not |
        && |compiled yet|.
      zabap2g_read_table=>refuse_target(
        EXPORTING
          i_dump   = i_dump
          i_reason = l_mixed
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      RETURN.
    ENDIF.
    DATA(l_variable) = zabap2g_ir=>row_variable( i_table = l_table i_name = `%found` ).
    zabap2g_ir=>add_variable(
      EXPORTING
        i_source = l_variable
      IMPORTING
        e_source = DATA(l_found)
      CHANGING
        c_self = c_ir
    ).
    c_self-statement-label = l_found.
    DATA(l_reason) = ``.
    IF l_table-row_type = `structure` OR l_work_area-type = `structure`.
      DATA(l_row) = c_ir-sources[ l_found ].
      l_reason = zabap2g_lower=>structure_move( ir = c_ir target = l_work_area value = l_row ).
    ENDIF.
    IF l_reason IS INITIAL.
      c_self-statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = c_ir ).
      IF l_work_area_is_table = abap_true.
        l_reason = zabap2g_lower=>table_move(
          EXPORTING
            target = l_target
            value  = l_found
            list   = c_self-statement-otherwise
            exact  = abap_false
          CHANGING
            ir = c_ir
        ).
      ELSE.
        DATA(l_move) = VALUE zabap2g_ir=>ty_statement(
          kind     = `move`
          variable = l_target
          value    = l_found
        ).
        zabap2g_ir=>append_statement(
          EXPORTING
            list      = c_self-statement-otherwise
            statement = l_move
          CHANGING
            ir = c_ir
        ).
      ENDIF.
    ENDIF.
    IF l_reason IS NOT INITIAL.
      zabap2g_read_table=>refuse_target(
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

  METHOD lower_fields.
    DATA(l_fields) = zabap2g_read_table=>fields( c_self ).
    IF line_exists( l_fields[ kind = `transport` ] ).
      c_self-statement-options = |{ c_self-statement-options } transporting|.
    ENDIF.
    LOOP AT l_fields INTO DATA(l_field).
      zabap2g_read_table=>lower_field(
        EXPORTING
          i_dump  = i_dump
          i_field = l_field
        CHANGING
          c_self    = c_self
          c_ir      = c_ir
          c_context = c_context
      ).
      IF zabap2g_ir=>is_invalid( i_self = c_ir i_source = c_self-statement-target ) = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD lower_field.
    DATA(l_table_type) = zabap2g_read_table=>table_type( i_self = c_self i_ir = c_ir ).
    DATA(l_target) = c_self-statement-target.
    DATA l_part TYPE zabap2g_row_search=>t_component.
    zabap2g_lower=>split_component(
      EXPORTING
        text = i_field-name
      CHANGING
        path   = l_part-path
        offset = l_part-offset
        length = l_part-length
    ).
    IF l_part-offset IS NOT INITIAL OR l_part-length IS NOT INITIAL.
      DATA(l_names) = VALUE zabap2g_row_search=>t_names( ( i_field-name ) ).
      DATA(l_is_compiled) = zabap2g_lower=>component_arguments(
        EXPORTING
          dump      = i_dump
          statement = c_self-node
          names     = l_names
          kind      = i_field-kind
          table     = l_table_type
          source    = l_target
        CHANGING
          ir      = c_ir
          context = c_context
          row     = c_self-statement
      ).
      IF l_is_compiled = abap_false.
        zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-target ).
      ENDIF.
      RETURN.
    ENDIF.
    IF i_field-kind = `compare`.
      DATA(l_table) = c_ir-tables[ l_table_type ].
      zabap2g_lower=>object_path(
        EXPORTING
          dump      = i_dump
          type      = l_table-row_type
          structure = l_table-row_structure
          table     = l_table-row_table
        CHANGING
          path    = l_part-path
          ir      = c_ir
          context = c_context
      ).
    ENDIF.
    IF zabap2g_ir=>key_component( ir = c_ir table = l_table_type path = l_part-path )-structure = 0.
      DATA(l_reason) = |the component { i_field-name } of COMPARING or TRANSPORTING is not |
        && |compiled yet|.
      zabap2g_read_table=>refuse_target(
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
    zabap2g_ir=>add_argument(
      EXPORTING
        i_source = l_target
        i_kind   = |{ i_field-kind } { l_part-path }|
      CHANGING
        c_self      = c_ir
        c_statement = c_self-statement
    ).
  ENDMETHOD.

  METHOD refuse_target.
    zabap2g_context=>statement_not_compiled(
      EXPORTING
        i_dump   = i_dump
        i_node   = c_self-node
        i_reason = i_reason
      CHANGING
        c_self = c_context
    ).
    zabap2g_ir=>set_invalid( CHANGING c_self = c_ir c_source = c_self-statement-target ).
  ENDMETHOD.

  METHOD fields.
    LOOP AT i_self-compared INTO DATA(l_name).
      APPEND VALUE #( kind = `compare` name = l_name ) TO r_result.
    ENDLOOP.
    IF i_self-transports_all = abap_true.
      RETURN.
    ENDIF.
    LOOP AT i_self-transported INTO l_name.
      APPEND VALUE #( kind = `transport` name = l_name ) TO r_result.
    ENDLOOP.
  ENDMETHOD.

  METHOD table_type.
    r_result = i_ir-sources[ i_self-statement-variable ]-table.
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

  METHOD has_invalid.
    DATA(l_statement) = i_self-statement.
    DATA(l_operands) = VALUE zabap2g_ir=>ty_ids(
      ( l_statement-variable )
      ( l_statement-index )
      ( l_statement-value )
      ( l_statement-target )
    ).
    LOOP AT l_operands INTO DATA(l_operand).
      IF zabap2g_ir=>is_invalid( i_self = i_ir i_source = l_operand ) = abap_true.
        r_result = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
