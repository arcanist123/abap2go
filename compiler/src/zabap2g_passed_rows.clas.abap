"! Finds the rows of table expressions that are passed to a procedure and may be gone or moved while
"! it runs. Only the table types of these need rows that never move: for the others the parameter is
"! a plain Go pointer.
CLASS zabap2g_passed_rows DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  "! Marks these table types as pointed.
  CLASS-METHODS mark
    IMPORTING
      i_context TYPE zabap2g_lower=>ty_context
    CHANGING
      c_ir TYPE zabap2g_ir=>ty_ir.
  "! Whether a statement changes only a data object of the running call of its procedure.
  "! No parameter of this call can be a row of it.
  CLASS-METHODS changes_own_data
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
    RETURNING
      VALUE(r_result) TYPE abap_bool.
PRIVATE SECTION.
  "! A row that is passed: call is the source, parameter the one of the procedure that gets it.
  TYPES BEGIN OF t_passed_row.
    TYPES table     TYPE i.
    TYPES unit      TYPE i.
    TYPES procedure TYPE i.
    TYPES parameter TYPE i.
  TYPES END OF t_passed_row.
  TYPES t_passed_rows TYPE SORTED TABLE OF zabap2g_passed_rows=>t_passed_row
    WITH UNIQUE KEY table unit procedure parameter.
  TYPES BEGIN OF t_call.
    TYPES caller    TYPE i.
    TYPES unit      TYPE i.
    TYPES procedure TYPE i.
    TYPES source    TYPE i.
  TYPES END OF t_call.
  TYPES t_calls TYPE SORTED TABLE OF zabap2g_passed_rows=>t_call
    WITH UNIQUE KEY caller unit procedure source.
  "! A procedure changes the rows of a table type.
  TYPES BEGIN OF t_change.
    TYPES procedure TYPE i.
    TYPES table     TYPE i.
  TYPES END OF t_change.
  TYPES t_changes TYPE SORTED TABLE OF zabap2g_passed_rows=>t_change
    WITH UNIQUE KEY procedure table.
  TYPES t_procedures TYPE STANDARD TABLE OF i WITH EMPTY KEY.
  TYPES BEGIN OF t_self.
    TYPES rows    TYPE zabap2g_passed_rows=>t_passed_rows.
    TYPES calls   TYPE zabap2g_passed_rows=>t_calls.
    TYPES changes TYPE zabap2g_passed_rows=>t_changes.
  TYPES END OF t_self.
  "! Stands for a table type that is not known.
  CONSTANTS any_table TYPE i VALUE -1.
  "! Whether a source is a data object of the running call, or a part of one. Not for the source 0.
  CLASS-METHODS is_own
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_source TYPE i
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Whether a source is a table that is not one of the running call.
  CLASS-METHODS is_foreign_table
    IMPORTING
      i_ir     TYPE zabap2g_ir=>ty_ir
      i_source TYPE i
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS collect_calls
    IMPORTING
      i_ir      TYPE zabap2g_ir=>ty_ir
      i_context TYPE zabap2g_lower=>ty_context
    CHANGING
      c_self TYPE zabap2g_passed_rows=>t_self.
  CLASS-METHODS collect_rows
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_call TYPE zabap2g_passed_rows=>t_call
    CHANGING
      c_self TYPE zabap2g_passed_rows=>t_self.
  CLASS-METHODS collect_changes
    IMPORTING
      i_ir      TYPE zabap2g_ir=>ty_ir
      i_context TYPE zabap2g_lower=>ty_context
    CHANGING
      c_self TYPE zabap2g_passed_rows=>t_self.
  CLASS-METHODS add_changes
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_statement TYPE zabap2g_ir=>ty_statement
      i_procedure TYPE i
    CHANGING
      c_self TYPE zabap2g_passed_rows=>t_self.
  CLASS-METHODS add_written_source
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_source    TYPE i
      i_procedure TYPE i
    CHANGING
      c_self TYPE zabap2g_passed_rows=>t_self.
  CLASS-METHODS is_changed
    IMPORTING
      i_self       TYPE zabap2g_passed_rows=>t_self
      i_ir         TYPE zabap2g_ir=>ty_ir
      i_passed_row TYPE zabap2g_passed_rows=>t_passed_row
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Whether a reference or a field symbol is pointed at the parameter, or at a part of it, there or
  "! in a procedure that gets it from there.
  CLASS-METHODS is_kept
    IMPORTING
      i_self       TYPE zabap2g_passed_rows=>t_self
      i_ir         TYPE zabap2g_ir=>ty_ir
      i_context    TYPE zabap2g_lower=>ty_context
      i_passed_row TYPE zabap2g_passed_rows=>t_passed_row
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  CLASS-METHODS points_at_parameter
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_context   TYPE zabap2g_lower=>ty_context
      i_procedure TYPE i
      i_name      TYPE string
    RETURNING
      VALUE(r_result) TYPE abap_bool.
  "! Adds the parameters that a call gets the parameter of its caller in.
  CLASS-METHODS add_passed_on
    IMPORTING
      i_ir   TYPE zabap2g_ir=>ty_ir
      i_call TYPE zabap2g_passed_rows=>t_call
      i_name TYPE string
    CHANGING
      c_formals TYPE zabap2g_lower=>ty_formals.
  "! Adds a procedure and all that a call of it may run instead, which are its redefinitions.
  CLASS-METHODS add_procedure
    IMPORTING
      i_ir        TYPE zabap2g_ir=>ty_ir
      i_procedure TYPE i
    CHANGING
      c_procedures TYPE zabap2g_passed_rows=>t_procedures.
ENDCLASS.

CLASS zabap2g_passed_rows IMPLEMENTATION.
  METHOD mark.
    DATA l_self TYPE zabap2g_passed_rows=>t_self.
    zabap2g_passed_rows=>collect_calls(
      EXPORTING
        i_ir      = c_ir
        i_context = i_context
      CHANGING
        c_self = l_self
    ).
    IF l_self-rows IS INITIAL.
      RETURN.
    ENDIF.
    zabap2g_passed_rows=>collect_changes(
      EXPORTING
        i_ir      = c_ir
        i_context = i_context
      CHANGING
        c_self = l_self
    ).
    LOOP AT l_self-rows INTO DATA(l_row).
      DATA(l_table) = c_ir-tables[ l_row-table ].
      IF l_table-pointed = abap_true.
        CONTINUE.
      ENDIF.
      IF zabap2g_passed_rows=>is_changed(
        i_self       = l_self
        i_ir         = c_ir
        i_passed_row = l_row
      ) = abap_true
          OR zabap2g_passed_rows=>is_kept(
            i_self       = l_self
            i_ir         = c_ir
            i_context    = i_context
            i_passed_row = l_row
          ) = abap_true.
        l_table-pointed = abap_true.
        MODIFY c_ir-tables FROM l_table INDEX l_row-table.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD changes_own_data.
    DATA(l_changed) = i_statement-variable.
    CASE i_statement-kind.
    WHEN `read` OR `loop` OR `members`.
      l_changed = i_statement-target.
    WHEN `split` OR `find` OR `replace` OR `describe`.
      " they write their arguments, too
      DATA(l_next) = i_statement-arguments.
      WHILE l_next <> 0.
        DATA(l_argument) = i_ir-arguments[ l_next ].
        l_next = l_argument-next.
        IF zabap2g_passed_rows=>is_foreign_table(
          i_ir     = i_ir
          i_source = l_argument-source
        ) = abap_true.
          RETURN.
        ENDIF.
      ENDWHILE.
    ENDCASE.
    r_result = zabap2g_passed_rows=>is_own( i_ir = i_ir i_source = l_changed ).
  ENDMETHOD.

  METHOD is_own.
    IF i_source = 0.
      RETURN.
    ENDIF.
    zabap2g_lower=>data_owner(
      EXPORTING
        ir = i_ir
        id = i_source
      IMPORTING
        owner = DATA(l_owner)
    ).
    r_result = xsdbool( l_owner = `own` ).
  ENDMETHOD.

  METHOD is_foreign_table.
    IF i_source = 0 OR zabap2g_passed_rows=>is_own( i_ir = i_ir i_source = i_source ) = abap_true.
      RETURN.
    ENDIF.
    r_result = xsdbool( i_ir-sources[ i_source ]-type = `table` ).
  ENDMETHOD.

  METHOD collect_calls.
    DATA(l_first) = 1.
    LOOP AT i_context-units INTO DATA(l_unit).
      DATA(l_unit_number) = sy-tabix.
      LOOP AT i_ir-sources INTO DATA(l_source) FROM l_first TO l_unit-sources.
        DATA(l_source_number) = sy-tabix.
        IF l_source-kind <> `call`.
          CONTINUE.
        ENDIF.
        DATA(l_call) = VALUE zabap2g_passed_rows=>t_call(
          caller    = l_unit-procedure
          unit      = l_unit_number
          procedure = l_source-method
          source    = l_source_number
        ).
        INSERT l_call INTO TABLE c_self-calls.
        zabap2g_passed_rows=>collect_rows(
          EXPORTING
            i_ir   = i_ir
            i_call = l_call
          CHANGING
            c_self = c_self
        ).
      ENDLOOP.
      l_first = l_unit-sources + 1.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_rows.
    IF i_call-procedure = 0.
      RETURN.
    ENDIF.
    DATA(l_next) = i_ir-sources[ i_call-source ]-arguments.
    DATA(l_parameter) = i_ir-methods[ i_call-procedure ]-parameters.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      DATA(l_formal) = i_ir-arguments[ l_parameter ].
      DATA(l_id) = l_argument-source.
      " a parameter passed directly is a copy made by the call
      WHILE l_id <> 0 AND l_formal-direct = abap_false.
        DATA(l_source) = i_ir-sources[ l_id ].
        l_id = l_source-base.
        IF l_id <> 0
            AND zabap2g_lower=>is_table_line( name = l_source-name whole = abap_true ) = abap_true.
          DATA(l_row) = VALUE zabap2g_passed_rows=>t_passed_row(
            table     = i_ir-sources[ l_id ]-table
            unit      = i_call-unit
            procedure = i_call-procedure
            parameter = l_parameter
          ).
          INSERT l_row INTO TABLE c_self-rows.
        ENDIF.
      ENDWHILE.
      l_next = l_argument-next.
      l_parameter = l_formal-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD collect_changes.
    DATA(l_first) = 1.
    LOOP AT i_context-units INTO DATA(l_unit).
      LOOP AT i_ir-statements INTO DATA(l_statement) FROM l_first TO l_unit-statements.
        zabap2g_passed_rows=>add_changes(
          EXPORTING
            i_ir        = i_ir
            i_statement = l_statement
            i_procedure = l_unit-procedure
          CHANGING
            c_self = c_self
        ).
      ENDLOOP.
      l_first = l_unit-statements + 1.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_changes.
    CASE i_statement-kind.
    WHEN `call` OR `raise`.
      " what is called is a source, and behind RAISE the parameters are gone or the tables unchanged
      RETURN.
    WHEN `split` OR `find` OR `replace` OR `describe`.
      DATA(l_next) = i_statement-arguments.
      WHILE l_next <> 0.
        DATA(l_argument) = i_ir-arguments[ l_next ].
        l_next = l_argument-next.
        zabap2g_passed_rows=>add_written_source(
          EXPORTING
            i_ir        = i_ir
            i_source    = l_argument-source
            i_procedure = i_procedure
          CHANGING
            c_self = c_self
        ).
      ENDWHILE.
    ENDCASE.
    DATA(l_table) = zabap2g_lower=>row_move( ir = i_ir statement = i_statement ).
    IF l_table <> 0
        AND zabap2g_passed_rows=>changes_own_data(
          i_ir        = i_ir
          i_statement = i_statement
        ) = abap_false.
      DATA(l_change) = VALUE zabap2g_passed_rows=>t_change(
        procedure = i_procedure
        table     = l_table
      ).
      INSERT l_change INTO TABLE c_self-changes.
    ENDIF.
  ENDMETHOD.

  METHOD add_written_source.
    IF zabap2g_passed_rows=>is_foreign_table( i_ir = i_ir i_source = i_source ) = abap_false.
      RETURN.
    ENDIF.
    DATA(l_change) = VALUE zabap2g_passed_rows=>t_change(
      procedure = i_procedure
      table     = i_ir-sources[ i_source ]-table
    ).
    INSERT l_change INTO TABLE c_self-changes.
  ENDMETHOD.

  METHOD is_changed.
    DATA l_procedures TYPE zabap2g_passed_rows=>t_procedures.
    " other calls of the statement may run between the search for the row and the call with it
    LOOP AT i_self-calls INTO DATA(l_other) WHERE unit = i_passed_row-unit.
      zabap2g_passed_rows=>add_procedure(
        EXPORTING
          i_ir        = i_ir
          i_procedure = l_other-procedure
        CHANGING
          c_procedures = l_procedures
      ).
    ENDLOOP.
    " the table grows while it is read
    LOOP AT l_procedures INTO DATA(l_procedure).
      IF l_procedure = 0.
        r_result = abap_true.
        RETURN.
      ENDIF.
      DATA(l_method) = i_ir-methods[ l_procedure ].
      IF l_method-constructed = abap_true OR l_method-event <> 0.
        " a class constructor or the handlers of an event can change any table
        r_result = abap_true.
        RETURN.
      ENDIF.
      LOOP AT i_self-changes INTO DATA(l_change) WHERE procedure = l_procedure.
        IF l_change-table = zabap2g_passed_rows=>any_table.
          r_result = abap_true.
          RETURN.
        ENDIF.
        r_result = zabap2g_lower=>row_ends(
          ir      = i_ir
          pointed = i_passed_row-table
          moved   = l_change-table
        ).
        IF r_result = abap_true.
          RETURN.
        ENDIF.
      ENDLOOP.
      LOOP AT i_self-calls INTO DATA(l_call) WHERE caller = l_procedure.
        zabap2g_passed_rows=>add_procedure(
          EXPORTING
            i_ir        = i_ir
            i_procedure = l_call-procedure
          CHANGING
            c_procedures = l_procedures
        ).
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_kept.
    DATA(l_formals) = zabap2g_lower=>same_parameters(
      ir        = i_ir
      procedure = i_passed_row-procedure
      parameter = i_passed_row-parameter
    ).
    " the table grows while it is read
    LOOP AT l_formals INTO DATA(l_formal).
      DATA(l_argument) = i_ir-arguments[ l_formal-parameter ].
      IF l_argument-by_value = abap_true.
        CONTINUE.
      ENDIF.
      DATA(l_name) = i_ir-sources[ l_argument-source ]-name.
      r_result = zabap2g_passed_rows=>points_at_parameter(
        i_ir        = i_ir
        i_context   = i_context
        i_procedure = l_formal-procedure
        i_name      = l_name
      ).
      IF r_result = abap_true.
        RETURN.
      ENDIF.
      LOOP AT i_self-calls INTO DATA(l_call) WHERE caller = l_formal-procedure.
        zabap2g_passed_rows=>add_passed_on(
          EXPORTING
            i_ir   = i_ir
            i_call = l_call
            i_name = l_name
          CHANGING
            c_formals = l_formals
        ).
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD points_at_parameter.
    DATA(l_first) = 1.
    LOOP AT i_context-units INTO DATA(l_unit).
      DATA(l_from) = l_first.
      l_first = l_unit-statements + 1.
      IF l_unit-procedure <> i_procedure.
        CONTINUE.
      ENDIF.
      LOOP AT i_ir-statements INTO DATA(l_statement) FROM l_from TO l_unit-statements.
        IF l_statement-kind <> `assign` OR l_statement-value = 0.
          CONTINUE.
        ENDIF.
        zabap2g_lower=>data_owner(
          EXPORTING
            ir = i_ir
            id = l_statement-value
          IMPORTING
            owner = DATA(l_owner)
            name  = DATA(l_name)
        ).
        IF l_owner = `parameter` AND l_name = i_name.
          r_result = abap_true.
          RETURN.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_passed_on.
    IF i_call-procedure = 0.
      RETURN.
    ENDIF.
    DATA(l_next) = i_ir-sources[ i_call-source ]-arguments.
    DATA(l_parameter) = i_ir-methods[ i_call-procedure ]-parameters.
    DATA l_found TYPE zabap2g_lower=>ty_formals.
    WHILE l_next <> 0.
      DATA(l_argument) = i_ir-arguments[ l_next ].
      zabap2g_lower=>data_owner(
        EXPORTING
          ir = i_ir
          id = l_argument-source
        IMPORTING
          owner = DATA(l_owner)
          name  = DATA(l_name)
      ).
      IF l_owner = `parameter` AND l_name = i_name.
        DATA(l_same) = zabap2g_lower=>same_parameters(
          ir        = i_ir
          procedure = i_call-procedure
          parameter = l_parameter
        ).
        APPEND LINES OF l_same TO l_found.
      ENDIF.
      l_next = l_argument-next.
      l_parameter = i_ir-arguments[ l_parameter ]-next.
    ENDWHILE.
    LOOP AT l_found INTO DATA(l_formal).
      IF NOT line_exists( c_formals[ parameter = l_formal-parameter ] ).
        APPEND l_formal TO c_formals.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_procedure.
    IF line_exists( c_procedures[ table_line = i_procedure ] ).
      RETURN.
    ENDIF.
    APPEND i_procedure TO c_procedures.
    IF i_procedure = 0.
      RETURN.
    ENDIF.
    DATA(l_method) = i_ir-methods[ i_procedure ].
    LOOP AT i_ir-methods INTO DATA(l_other) WHERE name = l_method-name AND class <> l_method-class.
      DATA(l_other_number) = sy-tabix.
      IF zabap2g_lower=>same_method( a = l_method b = l_other ) = abap_true
          AND NOT line_exists( c_procedures[ table_line = l_other_number ] ).
        APPEND l_other_number TO c_procedures.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
