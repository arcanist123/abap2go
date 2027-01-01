"! What the lowering of a root knows, and the findings: why the root is not compiled.
CLASS zabap2g_context DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! Adds a finding at the position of a node.
  CLASS-METHODS not_compiled
    IMPORTING
      i_dump    TYPE zabap2g_dump=>ty_dump
      i_node    TYPE i
      i_message TYPE string
    CHANGING
      c_self TYPE zabap2g_lower=>ty_context.
  "! Adds a finding at the position of a statement, which begins with the statement itself.
  CLASS-METHODS statement_not_compiled
    IMPORTING
      i_dump   TYPE zabap2g_dump=>ty_dump
      i_node   TYPE i
      i_reason TYPE string
    CHANGING
      c_self TYPE zabap2g_lower=>ty_context.
  "! Adds a finding on one line, each only once.
  CLASS-METHODS add_finding
    IMPORTING
      i_finding TYPE string
    CHANGING
      c_self TYPE zabap2g_lower=>ty_context.
  "! Sets the list for the operands that call a method, 0 for none.
  CLASS-METHODS set_ahead
    IMPORTING
      i_list TYPE i
    CHANGING
      c_self TYPE zabap2g_lower=>ty_context.
  "! Sets what the next operand is taken as.
  CLASS-METHODS set_place
    IMPORTING
      i_place TYPE string
    CHANGING
      c_self TYPE zabap2g_lower=>ty_context.
ENDCLASS.

CLASS zabap2g_context IMPLEMENTATION.
  METHOD not_compiled.
    DATA(l_position) = zabap2g_cst=>where( dump = i_dump node = i_node ).
    zabap2g_context=>add_finding(
      EXPORTING
        i_finding = |{ l_position }: { i_message }|
      CHANGING
        c_self = c_self
    ).
  ENDMETHOD.

  METHOD statement_not_compiled.
    DATA(l_statement) = zabap2g_tree=>text( i_dump = i_dump i_node = i_node ).
    zabap2g_context=>not_compiled(
      EXPORTING
        i_dump    = i_dump
        i_node    = i_node
        i_message = |{ l_statement }: { i_reason }|
      CHANGING
        c_self = c_self
    ).
  ENDMETHOD.

  METHOD add_finding.
    DATA(l_finding) = i_finding.
    IF find( val = i_finding sub = |\n| ) >= 0.
      SPLIT i_finding AT |\n| INTO TABLE DATA(l_lines).
      LOOP AT l_lines INTO DATA(l_line).
        l_lines[ sy-tabix ] = zabap2g_lower=>trim( l_line ).
      ENDLOOP.
      l_finding = concat_lines_of( table = l_lines sep = ` ` ).
    ENDIF.
    IF NOT line_exists( c_self-findings[ table_line = l_finding ] ).
      APPEND l_finding TO c_self-findings.
    ENDIF.
  ENDMETHOD.

  METHOD set_ahead.
    c_self-ahead = i_list.
  ENDMETHOD.

  METHOD set_place.
    c_self-place = i_place.
  ENDMETHOD.
ENDCLASS.
