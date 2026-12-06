"! The concrete syntax tree of the dump (nodes.tsv and tokens.tsv as zabap2g_dump reads them), walked by node id:
"! what src/dump/model.ts gives the TypeScript compiler.
CLASS zabap2g_cst DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

    "! The children of a node in their order.
    CLASS-METHODS children
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
      RETURNING VALUE(ids) TYPE zabap2g_ir=>ty_ids.

    "! The first direct child of a node with that level and kind, 0 for none.
    CLASS-METHODS direct_child
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                level     TYPE string
                kind      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! The first expression of that kind below a node, however deep, in the order of the source; 0 for none.
    CLASS-METHODS first_expression
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                kind      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! The tokens of a node joined as abaplint's concatTokens does: a blank between two tokens unless the second
    "! starts on the row and at the column where the first ends.
    CLASS-METHODS concat_tokens
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The text of the first token of a node.
    CLASS-METHODS first_text
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The position of a node, as a finding starts: file:row:col of its first token.
    CLASS-METHODS where
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The token node of a token: the node of the file's tree whose only token it is, 0 for none.
    CLASS-METHODS token_node
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                token     TYPE i
      RETURNING VALUE(id) TYPE i.

  PRIVATE SECTION.
ENDCLASS.

CLASS zabap2g_cst IMPLEMENTATION.
  METHOD children.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA child TYPE i.

    READ TABLE dump-nodes INTO row INDEX node.
    child = row-first_child.
    WHILE child <> 0.
      APPEND child TO ids.
      READ TABLE dump-nodes INTO row INDEX child.
      child = row-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD direct_child.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA child TYPE i.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    child = row-first_child.
    WHILE child <> 0.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = level AND row-kind = kind.
        id = child.
        RETURN.
      ENDIF.
      child = row-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD first_expression.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA child TYPE i.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    child = row-first_child.
    WHILE child <> 0.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = kind.
        id = child.
        RETURN.
      ENDIF.
      id = first_expression( dump = dump node = child kind = kind ).
      IF id <> 0.
        RETURN.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      child = row-next_sibling.
    ENDWHILE.
  ENDMETHOD.

  METHOD concat_tokens.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA previous TYPE zabap2g_dump=>ty_token.
    DATA index TYPE i.
    DATA end TYPE i.

    READ TABLE dump-nodes INTO row INDEX node.
    index = row-first.
    WHILE NOT index > row-last.
      READ TABLE dump-tokens INTO token INDEX index.
      IF index = row-first.
        text = token-text.
      ELSE.
        end = strlen( previous-text ).
        end = previous-col + end.
        IF previous-row = token-row AND end = token-col.
          text = text && token-text.
        ELSE.
          text = |{ text } { token-text }|.
        ENDIF.
      ENDIF.
      previous = token.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD first_text.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.

    READ TABLE dump-nodes INTO row INDEX node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    text = token-text.
  ENDMETHOD.

  METHOD where.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA source TYPE zabap2g_dump=>ty_source.

    READ TABLE dump-nodes INTO row INDEX node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    READ TABLE dump-sources INTO source INDEX token-file.
    text = |{ source-name }:{ token-row }:{ token-col }|.
  ENDMETHOD.
  METHOD token_node.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA node TYPE zabap2g_dump=>ty_node.
    DATA child TYPE i.
    DATA found TYPE abap_bool.

    id = 0.
    READ TABLE dump-tokens INTO row INDEX token.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    READ TABLE dump-sources INTO source INDEX row-file.
    IF source-root = 0.
      RETURN.
    ENDIF.
    " down from the root of the file, always into the child whose tokens hold the token
    id = source-root.
    READ TABLE dump-nodes INTO node INDEX id.
    WHILE node-level <> `token`.
      child = node-first_child.
      found = abap_false.
      WHILE child <> 0 AND found = abap_false.
        READ TABLE dump-nodes INTO node INDEX child.
        IF node-first <= token AND node-last >= token.
          found = abap_true.
        ELSE.
          child = node-next_sibling.
        ENDIF.
      ENDWHILE.
      IF found = abap_false.
        id = 0.
        RETURN.
      ENDIF.
      id = child.
    ENDWHILE.
  ENDMETHOD.
ENDCLASS.
