"! The statement READ TABLE, as it is written.
CLASS zabap2g_read_table DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  TYPES t_names TYPE STANDARD TABLE OF string WITH EMPTY KEY.
  "! The parts of the statement. Those of type i are nodes of the syntax tree, 0 for what is not
  "! written.
  TYPES BEGIN OF t_self.
    TYPES table              TYPE i.
    TYPES index              TYPE i.
    TYPES from               TYPE i.
    TYPES condition          TYPE i.
    TYPES key                TYPE i.
    TYPES key_names          TYPE zabap2g_read_table=>t_names.
    TYPES key_values         TYPE zabap2g_ir=>ty_ids.
    TYPES is_table_key       TYPE abap_bool.
    TYPES is_binary_search   TYPE abap_bool.
    TYPES compared           TYPE zabap2g_read_table=>t_names.
    TYPES compares_all       TYPE abap_bool.
    TYPES transported        TYPE zabap2g_read_table=>t_names.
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
  TYPES END OF t_self.
  "! Takes the statement at a node apart.
  CLASS-METHODS parse
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_read_table=>t_self.
  "! Whether all parts are known, and say which row is read and where it goes.
  CLASS-METHODS is_compiled
    IMPORTING
      i_self TYPE zabap2g_read_table=>t_self
    RETURNING
      VALUE(r_result) TYPE abap_bool.
PRIVATE SECTION.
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
ENDCLASS.

CLASS zabap2g_read_table IMPLEMENTATION.
  METHOD parse.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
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
      i_self-index <> 0
      OR i_self-from <> 0
      OR i_self-condition <> 0
      OR i_self-key_values IS NOT INITIAL
    ).
    DATA(l_has_target) = xsdbool(
      i_self-work_area <> 0
      OR i_self-field_symbol <> 0
      OR i_self-reference <> 0
      OR i_self-transports_nothing = abap_true
    ).
    DATA(l_has_key_values) = xsdbool( lines( i_self-key_names ) = lines( i_self-key_values ) ).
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
      c_self-is_table_key = abap_true.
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
      c_self-is_binary_search = abap_true.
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
      c_self-index = i_node.
    WHEN `FROM`.
      c_self-from = i_node.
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
        APPEND l_name TO c_self-key_names.
      WHEN `Source`.
        APPEND l_part TO c_self-key_values.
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
ENDCLASS.
