"! The concrete syntax tree of the dump (nodes.tsv and tokens.tsv as zabap2g_dump reads them), walked by node id:
"! what src/dump/model.ts gives the TypeScript compiler.
CLASS zabap2g_cst DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The first expression of that kind below a node, however deep, in the order of the source; 0 for none.
    CLASS-METHODS first_expression
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                kind      TYPE string
      RETURNING VALUE(id) TYPE i.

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

    " the dump's reader keeps the node of each token, a walk down from the root of the file costs as much as the file
    id = 0.
    READ TABLE dump-tokens INTO row INDEX token.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    id = row-node.
  ENDMETHOD.
ENDCLASS.
