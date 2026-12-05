"! The emitter from the IR to the Go source of package main (src/emit_go.ts in the TypeScript compiler), which it
"! writes line for line alike. The runtime is imported as abap2go/abap.
CLASS zabap2g_emit DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The Go source of one root. cells: for the runner of the rule table cells (test/cells), not compiled yet.
    CLASS-METHODS go
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                cells       TYPE abap_bool
      RETURNING VALUE(text) TYPE string.

  PRIVATE SECTION.
    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    "! A text literal of the program and the name of its package-level variable.
    TYPES BEGIN OF ty_literal.
      TYPES text TYPE string.
      TYPES name TYPE string.
    TYPES END OF ty_literal.
    TYPES ty_literals TYPE SORTED TABLE OF ty_literal WITH UNIQUE KEY text.

    "! The Go temporary of an operand, by its id in the sources of the IR.
    TYPES BEGIN OF ty_temporary.
      TYPES source TYPE i.
      TYPES name TYPE string.
    TYPES END OF ty_temporary.
    TYPES ty_temporaries TYPE SORTED TABLE OF ty_temporary WITH UNIQUE KEY source.

    "! What the emitting of one root keeps: the text literals by text and in the order of their first use, and the
    "! temporaries of the subfields, numbered in the order they are computed over the whole root.
    TYPES BEGIN OF ty_state.
      TYPES literals TYPE ty_literals.
      TYPES order TYPE ty_strings.
      TYPES temporaries TYPE ty_temporaries.
      TYPES count TYPE i.
    TYPES END OF ty_state.

    "! main of a program: the processing blocks of a report write the basic list.
    CLASS-METHODS program
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The processing blocks of the root, run one after the other by a function literal, so that return ends all of
    "! them and what follows the call (the end of the list) still runs.
    CLASS-METHODS processing
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                indent TYPE string
      CHANGING  state  TYPE ty_state
                lines  TYPE ty_strings.

    "! The statements of a list.
    CLASS-METHODS block
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                list   TYPE i
                indent TYPE string
      CHANGING  state  TYPE ty_state
                lines  TYPE ty_strings.

    CLASS-METHODS statement
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
                indent    TYPE string
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The DATA statements of a list, which processing puts first: every variable exists from the start, with its
    "! start value.
    CLASS-METHODS declarations
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                list   TYPE i
                indent TYPE string
      CHANGING  state  TYPE ty_state
                lines  TYPE ty_strings.

    "! The text WRITE outputs: a text literal or a string, as it is.
    CLASS-METHODS list_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The start value of a variable declared with VALUE literal, of the variable's Go type: abap.MustStart
    "! (docs/spec/conversion.md, "The literal of VALUE").
    CLASS-METHODS start
      IMPORTING literal   TYPE zabap2g_ir=>ty_source
                to        TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! An operand as a Go expression of its Go type; not a subfield.
    CLASS-METHODS operand
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The operand with that id as a Go expression of its Go type: a subfield by its temporary.
    CLASS-METHODS operand_at
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The abap.Type of an operand: that of a subfield comes from its temporary.
    CLASS-METHODS type_value
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! An operand converted to type i by the runtime's conversion rules; a plain copy when it is of type i already.
    CLASS-METHODS to_i
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Adds the lines that compute the type and the value of a subfield (abap.Substring) to lines, if the operand is
    "! one and they are not computed yet: since the type can depend on what is known only at run time, a subfield is
    "! computed before the statement that uses it.
    CLASS-METHODS hoist
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                id     TYPE i
                indent TYPE string
      CHANGING  state  TYPE ty_state
                lines  TYPE ty_strings.

    "! The temporary of a subfield.
    CLASS-METHODS temporary
      IMPORTING id          TYPE i
                state       TYPE ty_state
      RETURNING VALUE(name) TYPE string.

    "! Assigns value, a Go expression of the target's type, to a variable or a subfield of one; a subfield is
    "! overwritten in its base (abap.Overwrite).
    CLASS-METHODS assign
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                target    TYPE i
                value     TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Both operands have the same ABAP type.
    CLASS-METHODS same_type
      IMPORTING a           TYPE zabap2g_ir=>ty_source
                b           TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(same) TYPE abap_bool.

    "! A variable's Go name: a prefix, so no ABAP name collides with a Go keyword or the generated names, and every
    "! character other than a to z, 0 to 9 and _ as _.
    CLASS-METHODS go_name
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The Go type that holds a value of the operand's ABAP type.
    CLASS-METHODS go_type
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The abap.Type value of the operand's ABAP type.
    CLASS-METHODS go_type_value
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The variable holding a text literal as ABAP text, numbered in the order of first use.
    CLASS-METHODS go_text
      IMPORTING text        TYPE string
      CHANGING  state       TYPE ty_state
      RETURNING VALUE(name) TYPE string.

    "! The declarations of the text literals, converted from UTF-8 once at start-up
    "! (docs/bootstrap_subset.md, "Text literals in the Go source").
    CLASS-METHODS literal_variables
      IMPORTING state TYPE ty_state
      CHANGING  lines TYPE ty_strings.

    "! A Go string literal of text in UTF-8: only backslash, double quote, line feed, carriage return and tab are
    "! escaped.
    CLASS-METHODS go_utf8
      IMPORTING text      TYPE string
      RETURNING VALUE(go) TYPE string.

    CLASS-METHODS go_bool
      IMPORTING flag      TYPE abap_bool
      RETURNING VALUE(go) TYPE string.
ENDCLASS.

CLASS zabap2g_emit IMPLEMENTATION.
  METHOD go.
    DATA state TYPE ty_state.
    DATA body TYPE ty_strings.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.

    IF cells = abap_true.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { ir-name }: the ABAP compiler does not compile cells yet|.
    ENDIF.
    program( EXPORTING ir = ir CHANGING state = state lines = body ).
    line = |// Code generated by abap2go from { ir-name }. DO NOT EDIT.|.
    APPEND line TO lines.
    line = ``.
    APPEND line TO lines.
    line = `package main`.
    APPEND line TO lines.
    line = ``.
    APPEND line TO lines.
    line = `import "abap2go/abap"`.
    APPEND line TO lines.
    line = ``.
    APPEND line TO lines.
    literal_variables( EXPORTING state = state CHANGING lines = lines ).
    LOOP AT body INTO line.
      APPEND line TO lines.
    ENDLOOP.
    line = ``.
    APPEND line TO lines.
    text = concat_lines_of( table = lines sep = |\n| ).
  ENDMETHOD.

  METHOD program.
    DATA line TYPE string.

    line = `func main() {`.
    APPEND line TO lines.
    line = |\tabap.Run(func(session *abap.Session) \{|.
    APPEND line TO lines.
    line = |\t\t_ = session|.
    APPEND line TO lines.
    line = |\t\tlist := abap.NewList({ ir-line_size })|.
    APPEND line TO lines.
    processing( EXPORTING ir = ir indent = |\t\t| CHANGING state = state lines = lines ).
    line = |\t\tlist.End()|.
    APPEND line TO lines.
    line = |\t\})|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD processing.
    DATA list TYPE i.
    DATA inner TYPE string.
    DATA first TYPE abap_bool VALUE abap_true.
    DATA line TYPE string.

    inner = |{ indent }\t|.
    " DATA is not executable: every variable exists from the start, with its start value
    LOOP AT ir-blocks INTO list.
      declarations( EXPORTING ir = ir list = list indent = indent CHANGING state = state lines = lines ).
    ENDLOOP.
    line = |{ indent }func() \{|.
    APPEND line TO lines.
    LOOP AT ir-blocks INTO list.
      " only a report has several blocks
      IF first = abap_false.
        line = |{ inner }list.NewBlock()|.
        APPEND line TO lines.
      ENDIF.
      first = abap_false.
      block( EXPORTING ir = ir list = list indent = inner CHANGING state = state lines = lines ).
    ENDLOOP.
    line = |{ indent }\}()|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD block.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA next TYPE i.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      IF row-kind <> `data`.
        statement( EXPORTING ir = ir statement = row indent = indent CHANGING state = state lines = lines ).
      ENDIF.
      next = row-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD declarations.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA next TYPE i.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA init TYPE string.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA line TYPE string.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      IF row-kind = `data`.
        READ TABLE ir-sources INTO variable INDEX row-variable.
        name = go_name( variable ).
        IF row-value = 0.
          type_value = go_type_value( variable ).
          type = go_type( variable ).
          init = |abap.Initial({ type_value }).({ type })|.
        ELSE.
          READ TABLE ir-sources INTO value INDEX row-value.
          init = start( EXPORTING literal = value to = variable CHANGING state = state ).
        ENDIF.
        line = |{ indent }{ name } := { init }|.
        APPEND line TO lines.
        line = |{ indent }_ = { name }|.
        APPEND line TO lines.
      ENDIF.
      next = row-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD statement.
    DATA value TYPE string.
    DATA new_line TYPE string.
    DATA line TYPE string.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA from TYPE string.
    DATA to TYPE string.
    DATA set TYPE string.

    CASE statement-kind.
      WHEN `list_write`.
        value = list_text( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        new_line = go_bool( statement-new_line ).
        line = |{ indent }list.Write({ value }, { new_line })|.
        APPEND line TO lines.
      WHEN `move`.
        " the subfields first, the target's before the source's
        hoist( EXPORTING ir = ir id = statement-variable indent = indent CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-value indent = indent CHANGING state = state lines = lines ).
        READ TABLE ir-sources INTO target INDEX statement-variable.
        READ TABLE ir-sources INTO source INDEX statement-value.
        value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        IF target-kind = `variable` AND source-kind <> `substring` AND same_type( a = source b = target ) = abap_true.
          name = go_name( target ).
          line = |{ indent }{ name } = { value }|.
        ELSE.
          " the value an exception leaves in the target is stored before it is raised
          from = type_value( EXPORTING ir = ir id = statement-value CHANGING state = state ).
          IF target-kind = `variable`.
            name = go_name( target ).
            to = go_type_value( target ).
            line = |{ indent }abap.Move(&{ name }, { from }, { value }, { to })|.
          ELSE.
            set = assign( EXPORTING ir = ir target = statement-variable value = `r` CHANGING state = state ).
            to = type_value( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
            line = |{ indent }abap.MoveTo(func(r string) \{ { set } \}, { from }, { value }, { to })|.
          ENDIF.
        ENDIF.
        APPEND line TO lines.
      WHEN OTHERS.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |internal error in abap2go: statement { statement-kind } is not emitted|.
    ENDCASE.
  ENDMETHOD.

  METHOD list_text.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `literal`.
      go = go_text( EXPORTING text = source-value CHANGING state = state ).
    ELSE.
      go = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    ENDIF.
  ENDMETHOD.

  METHOD operand_at.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `substring`.
      go = temporary( id = id state = state ).
    ELSE.
      go = operand( EXPORTING source = source CHANGING state = state ).
    ENDIF.
  ENDMETHOD.

  METHOD type_value.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `substring`.
      name = temporary( id = id state = state ).
      go = |{ name }T|.
    ELSE.
      go = go_type_value( source ).
    ENDIF.
  ENDMETHOD.

  METHOD to_i.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA value TYPE string.
    DATA from TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-type = `i`.
      go = value.
      RETURN.
    ENDIF.
    from = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
    go = |abap.MustConvert[int32]({ from }, { value }, abap.TypeI)|.
  ENDMETHOD.

  METHOD hoist.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA off TYPE string.
    DATA len TYPE string.
    DATA type_value TYPE string.
    DATA base_name TYPE string.
    DATA has_length TYPE string.
    DATA name TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind <> `substring`.
      RETURN.
    ENDIF.
    READ TABLE state-temporaries WITH TABLE KEY source = id TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    state-count = state-count + 1.
    name = |sub{ state-count }|.
    entry-source = id.
    entry-name = name.
    INSERT entry INTO TABLE state-temporaries.
    off = `0`.
    IF source-offset <> 0.
      off = to_i( EXPORTING ir = ir id = source-offset CHANGING state = state ).
    ENDIF.
    len = `0`.
    IF source-sub_length <> 0.
      len = to_i( EXPORTING ir = ir id = source-sub_length CHANGING state = state ).
    ENDIF.
    READ TABLE ir-sources INTO base INDEX source-base.
    type_value = go_type_value( base ).
    base_name = go_name( base ).
    has_length = `false`.
    IF source-sub_length <> 0.
      has_length = `true`.
    ENDIF.
    line = |abap.Substring({ type_value }, { base_name }, { off }, { len }, { has_length })|.
    line = |{ indent }{ name }T, { name } := { line }|.
    APPEND line TO lines.
    line = |{ indent }_, _ = { name }T, { name }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD temporary.
    DATA entry TYPE ty_temporary.

    READ TABLE state-temporaries INTO entry WITH TABLE KEY source = id.
    IF sy-subrc <> 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = `internal error in abap2go: subfield or function not computed before its use`.
    ENDIF.
    name = entry-name.
  ENDMETHOD.

  METHOD assign.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA off TYPE string.
    DATA type_value TYPE string.

    READ TABLE ir-sources INTO target_source INDEX target.
    IF target_source-kind = `variable`.
      name = go_name( target_source ).
      go = |{ name } = { value }|.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO base INDEX target_source-base.
    name = go_name( base ).
    type_value = go_type_value( base ).
    off = `0`.
    IF target_source-offset <> 0.
      off = to_i( EXPORTING ir = ir id = target_source-offset CHANGING state = state ).
    ENDIF.
    go = |{ name } = abap.Overwrite({ type_value }, { name }, { off }, { value })|.
  ENDMETHOD.

  METHOD start.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA from TYPE string.
    DATA value TYPE string.

    " '' starts a t with zeros, not a blank and five zeros
    IF literal-empty = abap_true AND to-type = `t`.
      type_value = go_type_value( to ).
      type = go_type( to ).
      go = |abap.Initial({ type_value }).({ type })|.
      RETURN.
    ENDIF.
    IF same_type( a = literal b = to ) = abap_true.
      go = operand( EXPORTING source = literal CHANGING state = state ).
      RETURN.
    ENDIF.
    type = go_type( to ).
    from = go_type_value( literal ).
    value = operand( EXPORTING source = literal CHANGING state = state ).
    type_value = go_type_value( to ).
    go = |abap.MustStart[{ type }]({ from }, { value }, { type_value })|.
  ENDMETHOD.

  METHOD operand.
    DATA text TYPE string.
    DATA type_value TYPE string.

    CASE source-kind.
      WHEN `variable`.
        go = go_name( source ).
      WHEN `system_field`.
        go = `session.Sy.Index`.
      WHEN OTHERS.
        IF source-type = `i`.
          go = |int32({ source-value })|.
        ELSEIF source-type = `p`.
          text = go_text( EXPORTING text = source-value CHANGING state = state ).
          type_value = go_type_value( source ).
          go = |abap.MustConvert[abap.Packed](abap.TypeString, { text }, { type_value })|.
        ELSE.
          go = go_text( EXPORTING text = source-value CHANGING state = state ).
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD same_type.
    same = abap_false.
    IF a-type = b-type AND a-length = b-length AND a-decimals = b-decimals.
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD go_name.
    DATA index TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.

    go = `v_`.
    length = strlen( source-name ).
    WHILE index < length.
      char = source-name+index(1).
      IF ( char < `a` OR char > `z` ) AND ( char < `0` OR char > `9` ) AND char <> `_`.
        char = `_`.
      ENDIF.
      go = go && char.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD go_type.
    CASE source-type.
      WHEN `c` OR `n` OR `d` OR `t` OR `string` OR `x` OR `xstring`.
        go = `string`.
      WHEN `i`.
        go = `int32`.
      WHEN `int8`.
        go = `int64`.
      WHEN `b`.
        go = `uint8`.
      WHEN `s`.
        go = `int16`.
      WHEN `p`.
        go = `abap.Packed`.
      WHEN `f`.
        go = `float64`.
      WHEN `decfloat16` OR `decfloat34`.
        go = `abap.Decfloat`.
      WHEN `utclong`.
        go = `abap.Utclong`.
      WHEN OTHERS.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |internal error in abap2go: type { source-type } has no Go type|.
    ENDCASE.
  ENDMETHOD.

  METHOD go_type_value.
    CASE source-type.
      WHEN `c`.
        go = |abap.TypeC({ source-length })|.
      WHEN `n`.
        go = |abap.TypeN({ source-length })|.
      WHEN `x`.
        go = |abap.TypeX({ source-length })|.
      WHEN `p`.
        go = |abap.TypeP({ source-length }, { source-decimals })|.
      WHEN `d`.
        go = `abap.TypeD`.
      WHEN `t`.
        go = `abap.TypeT`.
      WHEN `string`.
        go = `abap.TypeString`.
      WHEN `xstring`.
        go = `abap.TypeXString`.
      WHEN `i`.
        go = `abap.TypeI`.
      WHEN `int8`.
        go = `abap.TypeInt8`.
      WHEN `b`.
        go = `abap.TypeB`.
      WHEN `s`.
        go = `abap.TypeS`.
      WHEN `f`.
        go = `abap.TypeF`.
      WHEN `decfloat16`.
        go = `abap.TypeDecfloat16`.
      WHEN `decfloat34`.
        go = `abap.TypeDecfloat34`.
      WHEN `utclong`.
        go = `abap.TypeUtclong`.
      WHEN OTHERS.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |internal error in abap2go: type { source-type } has no abap.Type|.
    ENDCASE.
  ENDMETHOD.

  METHOD go_text.
    DATA literal TYPE ty_literal.
    DATA count TYPE i.

    READ TABLE state-literals INTO literal WITH TABLE KEY text = text.
    IF sy-subrc = 0.
      name = literal-name.
      RETURN.
    ENDIF.
    count = lines( state-order ).
    count = count + 1.
    name = |lit{ count }|.
    literal-text = text.
    literal-name = name.
    INSERT literal INTO TABLE state-literals.
    APPEND text TO state-order.
  ENDMETHOD.

  METHOD literal_variables.
    DATA text TYPE string.
    DATA literal TYPE ty_literal.
    DATA go TYPE string.
    DATA line TYPE string.

    IF lines( state-order ) = 0.
      RETURN.
    ENDIF.
    line = `var (`.
    APPEND line TO lines.
    LOOP AT state-order INTO text.
      READ TABLE state-literals INTO literal WITH TABLE KEY text = text.
      go = go_utf8( text ).
      line = |\t{ literal-name } = abap.FromUTF8({ go })|.
      APPEND line TO lines.
    ENDLOOP.
    line = `)`.
    APPEND line TO lines.
    line = ``.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD go_utf8.
    go = replace( val = text sub = `\` with = `\\` occ = 0 ).
    go = replace( val = go sub = `"` with = `\"` occ = 0 ).
    go = replace( val = go sub = |\n| with = `\n` occ = 0 ).
    go = replace( val = go sub = |\r| with = `\r` occ = 0 ).
    go = replace( val = go sub = |\t| with = `\t` occ = 0 ).
    go = |"{ go }"|.
  ENDMETHOD.

  METHOD go_bool.
    IF flag = abap_true.
      go = `true`.
    ELSE.
      go = `false`.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
