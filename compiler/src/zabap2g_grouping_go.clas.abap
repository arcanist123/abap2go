"! The Go variables of a loop over groups that other statements use, too. A loop over the members of
"! a group has those of the outermost loop, whose table has the rows.
CLASS zabap2g_grouping_go DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! The variable of the table.
  CLASS-METHODS table
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  "! The lock of the rows. It is a variable where only the start of the loop tells it, as the body
  "! can point what leads to the table elsewhere.
  CLASS-METHODS lock
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  "! What row_owner gives for the table, a variable in the same case.
  CLASS-METHODS owner
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
  "! The lock of the rows as the loop starts.
  CLASS-METHODS table_lock
    IMPORTING
      i_ir       TYPE zabap2g_ir=>ty_ir
      i_grouping TYPE zabap2g_ir=>ty_grouping
    RETURNING
      VALUE(r_result) TYPE string.
  "! Whether a lock, or an owner, is found through a pointer, and so kept in a variable.
  CLASS-METHODS is_kept
    IMPORTING
      i_go TYPE string
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Declares the variables of a grouping that the functions of its expressions use, too: its table
  "! and the members of the current group.
  CLASS-METHODS declare
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
      i_code   TYPE REF TO zabap2g_code.
PRIVATE SECTION.
  CLASS-METHODS outermost
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS declare_table
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_number TYPE i
      i_code   TYPE REF TO zabap2g_code.
  CLASS-METHODS table_type
    IMPORTING
      i_ir    TYPE zabap2g_ir=>ty_ir
      i_table TYPE i
    RETURNING
      VALUE(r_result) TYPE string.
ENDCLASS.

CLASS zabap2g_grouping_go IMPLEMENTATION.
  METHOD table.
    r_result = |g{ zabap2g_grouping_go=>outermost( i_ir = i_ir i_number = i_number ) }Table|.
  ENDMETHOD.

  METHOD lock.
    DATA(l_number) = zabap2g_grouping_go=>outermost( i_ir = i_ir i_number = i_number ).
    DATA(l_grouping) = i_ir-groupings[ l_number ].
    r_result = zabap2g_grouping_go=>table_lock( i_ir = i_ir i_grouping = l_grouping ).
    IF zabap2g_grouping_go=>is_kept( r_result ) = abap_true.
      r_result = |g{ l_number }Lock|.
    ENDIF.
  ENDMETHOD.

  METHOD owner.
    DATA(l_number) = zabap2g_grouping_go=>outermost( i_ir = i_ir i_number = i_number ).
    DATA(l_table) = i_ir-groupings[ l_number ]-table.
    r_result = zabap2g_emit=>row_owner( ir = i_ir table = l_table ).
    IF zabap2g_grouping_go=>is_kept( r_result ) = abap_true.
      r_result = |g{ l_number }Owner|.
    ENDIF.
  ENDMETHOD.

  METHOD table_lock.
    DATA(l_type) = i_ir-sources[ i_grouping-table ]-table.
    DATA(l_lock) = zabap2g_emit=>lock_name( ir = i_ir table = l_type ).
    r_result = zabap2g_emit=>row_lock( ir = i_ir table = i_grouping-table lock = l_lock ).
  ENDMETHOD.

  METHOD is_kept.
    " RowLock( for a lock, Row for an owner
    r_result = xsdbool( find( val = i_go sub = `.Row` ) >= 0 ).
  ENDMETHOD.

  METHOD outermost.
    r_result = i_number.
    WHILE i_ir-groupings[ r_result ]-outer <> 0.
      r_result = i_ir-groupings[ r_result ]-outer.
    ENDWHILE.
  ENDMETHOD.

  METHOD declare.
    IF i_ir-groupings[ i_number ]-outer = 0.
      zabap2g_grouping_go=>declare_table( i_ir = i_ir i_number = i_number i_code = i_code ).
    ENDIF.
    i_code->add( |var g{ i_number }Members *abap.Members| ).
    i_code->add( |_ = g{ i_number }Members| ).
  ENDMETHOD.

  METHOD declare_table.
    DATA(l_grouping) = i_ir-groupings[ i_number ].
    DATA(l_type) = zabap2g_grouping_go=>table_type( i_ir = i_ir i_table = l_grouping-table ).
    i_code->add( |var g{ i_number }Table { l_type }| ).
    i_code->add( |_ = g{ i_number }Table| ).
    DATA(l_owner) = zabap2g_emit=>row_owner( ir = i_ir table = l_grouping-table ).
    IF zabap2g_grouping_go=>is_kept( l_owner ) = abap_true.
      i_code->add( |var g{ i_number }Owner interface\{ In() bool \}| ).
      i_code->add( |_ = g{ i_number }Owner| ).
    ENDIF.
    DATA(l_lock) = zabap2g_grouping_go=>table_lock( i_ir = i_ir i_grouping = l_grouping ).
    IF zabap2g_grouping_go=>is_kept( l_lock ) = abap_true.
      i_code->add( |var g{ i_number }Lock *abap.Lock| ).
      i_code->add( |_ = g{ i_number }Lock| ).
    ENDIF.
  ENDMETHOD.

  METHOD table_type.
    DATA(l_source) = i_ir-sources[ i_table ].
    DATA(l_table) = i_ir-tables[ l_source-table ].
    IF l_table-base = 0.
      r_result = zabap2g_emit=>go_type( l_source ).
      RETURN.
    ENDIF.
    " by a secondary key
    DATA(l_row) = VALUE zabap2g_ir=>ty_source(
      type      = l_table-row_type
      structure = l_table-row_structure
      table     = l_table-row_table
    ).
    r_result = |*abap.KeyOf[{ zabap2g_emit=>go_type( l_row ) }]|.
  ENDMETHOD.
ENDCLASS.
