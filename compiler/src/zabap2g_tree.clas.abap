"! The syntax tree of the dump. A node is the number of its row in the nodes of the dump, 0 for
"! none.
CLASS zabap2g_tree DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The children of a node, in the order of the source.
  CLASS-METHODS children
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE zabap2g_ir=>ty_ids.
  "! The first child of a node with that level and kind, 0 for none.
  CLASS-METHODS child_of_kind
    IMPORTING
      i_dump  TYPE zabap2g_dump=>ty_dump
      i_node  TYPE i
      i_level TYPE string
      i_kind  TYPE string
    RETURNING
      VALUE(r_result) TYPE i.
  "! The source of a node on one line: two tokens with something between them have one blank there.
  CLASS-METHODS text
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  "! The text of a node in upper case, to recognize a keyword. The comma that ends a statement of a
  "! chain is given as the full stop that ends any other statement.
  CLASS-METHODS word
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  "! The words among the children of a node, with _ for every other child: APPEND _ TO _ . for
  "! APPEND w TO t.
  CLASS-METHODS pattern
    IMPORTING
      i_dump TYPE zabap2g_dump=>ty_dump
      i_node TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
ENDCLASS.

CLASS zabap2g_tree IMPLEMENTATION.
  METHOD children.
    DATA(l_child) = i_dump-nodes[ i_node ]-first_child.
    WHILE l_child <> 0.
      APPEND l_child TO r_result.
      l_child = i_dump-nodes[ l_child ]-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD child_of_kind.
    DATA(l_child) = i_dump-nodes[ i_node ]-first_child.
    WHILE l_child <> 0.
      DATA(l_row) = i_dump-nodes[ l_child ].
      IF l_row-level = i_level AND l_row-kind = i_kind.
        r_result = l_child.
        RETURN.
      ENDIF.
      l_child = l_row-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD text.
    DATA(l_node) = i_dump-nodes[ i_node ].
    DATA l_end_row TYPE i.
    DATA l_end_col TYPE i.
    LOOP AT i_dump-tokens INTO DATA(l_token) FROM l_node-first TO l_node-last.
      IF l_end_row = 0 OR ( l_token-row = l_end_row AND l_token-col = l_end_col ).
        r_result = r_result && l_token-text.
      ELSE.
        r_result = |{ r_result } { l_token-text }|.
      ENDIF.
      l_end_row = l_token-row.
      l_end_col = l_token-col + strlen( l_token-text ).
    ENDLOOP.
  ENDMETHOD.

  METHOD word.
    r_result = to_upper( zabap2g_tree=>text( i_dump = i_dump i_node = i_node ) ).
    IF r_result = `,`.
      r_result = `.`.
    ENDIF.
  ENDMETHOD.

  METHOD pattern.
    DATA(l_children) = zabap2g_tree=>children( i_dump = i_dump i_node = i_node ).
    LOOP AT l_children INTO DATA(l_child).
      DATA(l_word) = `_`.
      IF i_dump-nodes[ l_child ]-level = `token`.
        l_word = zabap2g_tree=>word( i_dump = i_dump i_node = l_child ).
      ENDIF.
      IF r_result IS INITIAL.
        r_result = l_word.
      ELSE.
        r_result = |{ r_result } { l_word }|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
