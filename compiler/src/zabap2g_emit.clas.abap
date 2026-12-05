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

    "! What the emitting of one root keeps: the text literals by text and in the order of their first use.
    TYPES BEGIN OF ty_state.
      TYPES literals TYPE ty_literals.
      TYPES order TYPE ty_strings.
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

    "! An operand as a Go expression of its Go type.
    CLASS-METHODS operand
      IMPORTING source    TYPE zabap2g_ir=>ty_source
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

    CASE statement-kind.
      WHEN `list_write`.
        value = list_text( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        new_line = go_bool( statement-new_line ).
        line = |{ indent }list.Write({ value }, { new_line })|.
        APPEND line TO lines.
      WHEN `move`.
        READ TABLE ir-sources INTO target INDEX statement-variable.
        READ TABLE ir-sources INTO source INDEX statement-value.
        name = go_name( target ).
        value = operand( EXPORTING source = source CHANGING state = state ).
        IF same_type( a = source b = target ) = abap_true.
          line = |{ indent }{ name } = { value }|.
        ELSE.
          " the value an exception leaves in the target is stored before it is raised
          from = go_type_value( source ).
          to = go_type_value( target ).
          line = |{ indent }abap.Move(&{ name }, { from }, { value }, { to })|.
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
      go = operand( EXPORTING source = source CHANGING state = state ).
    ENDIF.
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
