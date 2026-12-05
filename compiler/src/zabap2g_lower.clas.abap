"! The lowering of a root from the dump to the IR (src/lower*.ts in the TypeScript compiler). What is not compiled
"! yet is a finding: every statement is lowered, also after one that is not compiled, and the root is refused with
"! all the findings together, as the TypeScript compiler does.
CLASS zabap2g_lower DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! Lowers an executable program, the object at that row of objects.tsv. Only START-OF-SELECTION is compiled,
    "! explicit or implicit, in one or more blocks.
    CLASS-METHODS report
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                object    TYPE i
      RETURNING VALUE(ir) TYPE zabap2g_ir=>ty_ir.

  PRIVATE SECTION.
    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    "! The statements and structures of nodes, in order, appended to a list.
    CLASS-METHODS nodes
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                nodes    TYPE zabap2g_ir=>ty_ids
                list     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    CLASS-METHODS structure
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
                list     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    "! Lowers every Body below a node, however deep, for its findings.
    CLASS-METHODS blocks_inside
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    CLASS-METHODS statement
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
                list     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    "! REPORT: LINE-SIZE if given; NO STANDARD PAGE HEADING changes nothing until TOP-OF-PAGE is compiled.
    CLASS-METHODS report_statement
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    "! WRITE [/] of a text literal: the list is plain output of strings.
    CLASS-METHODS write
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
                list     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir
                findings TYPE ty_strings.

    "! A text literal '…' or `…` as an operand, 0 for another constant, which adds its finding at the statement
    "! when it is not compiled.
    CLASS-METHODS text_literal
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                constant  TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                findings  TYPE ty_strings
      RETURNING VALUE(id) TYPE i.

    "! Adds a finding at the position of a node, each once.
    CLASS-METHODS not_compiled
      IMPORTING dump     TYPE zabap2g_dump=>ty_dump
                node     TYPE i
                message  TYPE string
      CHANGING  findings TYPE ty_strings.

    "! Adds a finding without a position, each once.
    CLASS-METHODS add_finding
      IMPORTING finding  TYPE string
      CHANGING  findings TYPE ty_strings.

    "! Raises zabap2g_cx_compiler with the findings, if there are any.
    CLASS-METHODS refuse
      IMPORTING findings TYPE ty_strings.

    "! The word at an index, "" beyond the last.
    CLASS-METHODS word_at
      IMPORTING words       TYPE ty_strings
                index       TYPE i
      RETURNING VALUE(word) TYPE string.

    CLASS-METHODS is_digits
      IMPORTING text           TYPE string
      RETURNING VALUE(digits) TYPE abap_bool.
ENDCLASS.

CLASS zabap2g_lower IMPLEMENTATION.
  METHOD report.
    DATA findings TYPE ty_strings.
    DATA entry TYPE zabap2g_dump=>ty_object.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA subc TYPE string.
    DATA count TYPE i.
    DATA root TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part TYPE zabap2g_ir=>ty_ids.
    DATA list TYPE i.
    DATA message TYPE string.

    READ TABLE dump-objects INTO entry INDEX object.
    LOOP AT dump-attributes INTO attribute.
      IF attribute-object = object AND attribute-key = `SUBC` AND subc IS INITIAL.
        subc = attribute-value.
      ENDIF.
    ENDLOOP.
    IF subc <> `1`.
      IF subc IS INITIAL.
        subc = `unknown`.
      ENDIF.
      message = |root { entry-name }: only executable programs (SUBC 1) are compiled as roots yet, this one has SUBC { subc }|.
      add_finding( EXPORTING finding = message CHANGING findings = findings ).
      refuse( findings ).
    ENDIF.
    LOOP AT dump-sources INTO source.
      count = count + 1.
      IF source-object = object.
        root = source-root.
      ELSE.
        count = count - 1.
      ENDIF.
    ENDLOOP.
    IF count <> 1.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { entry-name }: expected one source file, found { count }|.
    ENDIF.
    IF root = 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |internal error in abap2go: root { entry-name }: the program does not parse|.
    ENDIF.

    ir-kind = `report`.
    ir-name = entry-name.
    " each START-OF-SELECTION starts a block; the statements before the first one are a block of their own
    list = zabap2g_ir=>new_list( CHANGING ir = ir ).
    APPEND list TO ir-blocks.
    children = zabap2g_cst=>children( dump = dump node = root ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `statement` AND row-kind = `StartOfSelection`.
        nodes( EXPORTING dump = dump nodes = part list = list CHANGING ir = ir findings = findings ).
        CLEAR part.
        list = zabap2g_ir=>new_list( CHANGING ir = ir ).
        APPEND list TO ir-blocks.
      ELSE.
        APPEND child TO part.
      ENDIF.
    ENDLOOP.
    nodes( EXPORTING dump = dump nodes = part list = list CHANGING ir = ir findings = findings ).
    refuse( findings ).
  ENDMETHOD.

  METHOD nodes.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    LOOP AT nodes INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      IF row-level = `statement`.
        statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir findings = findings ).
      ELSEIF row-level = `structure`.
        structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir findings = findings ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD structure.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA message TYPE string.

    READ TABLE dump-nodes INTO row INDEX node.
    CASE row-kind.
      WHEN `Any` OR `Normal` OR `Body`.
        children = zabap2g_cst=>children( dump = dump node = node ).
        nodes( EXPORTING dump = dump nodes = children list = list CHANGING ir = ir findings = findings ).
      WHEN OTHERS.
        " a structure that is not compiled is reported, and then what the blocks inside it lack
        message = |{ row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message
                      CHANGING findings = findings ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir findings = findings ).
    ENDCASE.
  ENDMETHOD.

  METHOD blocks_inside.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA list TYPE i.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND row-kind = `Body`.
        " lowered for its findings only, into a list no block runs
        list = zabap2g_ir=>new_list( CHANGING ir = ir ).
        inner = zabap2g_cst=>children( dump = dump node = child ).
        nodes( EXPORTING dump = dump nodes = inner list = list CHANGING ir = ir findings = findings ).
      ELSEIF row-level = `structure`.
        blocks_inside( EXPORTING dump = dump node = child CHANGING ir = ir findings = findings ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD statement.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA message TYPE string.

    READ TABLE dump-nodes INTO row INDEX node.
    CASE row-kind.
      WHEN `Comment` OR `Empty`.
        RETURN.
      WHEN `Report`.
        report_statement( EXPORTING dump = dump node = node CHANGING ir = ir findings = findings ).
      WHEN `Write`.
        write( EXPORTING dump = dump node = node list = list CHANGING ir = ir findings = findings ).
      WHEN OTHERS.
        message = |statement { row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message
                      CHANGING findings = findings ).
    ENDCASE.
  ENDMETHOD.

  METHOD report_statement.
    DATA text TYPE string.
    DATA words TYPE ty_strings.
    DATA word TYPE string.
    DATA next TYPE string.
    DATA phrase TYPE string.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA at TYPE i.
    DATA length TYPE i.
    DATA message TYPE string.

    " the additions after REPORT <name>; abaplint splits LINE-SIZE into three tokens, so they are read from the
    " joined text
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = to_upper( text ).
    SPLIT text AT ` ` INTO TABLE words.
    DELETE words INDEX 1.
    DELETE words INDEX 1.
    count = lines( words ).
    IF count > 0.
      READ TABLE words INTO word INDEX count.
      length = strlen( word ).
      length = length - 1.
      IF word+length(1) = `.`.
        word = word(length).
        IF word IS INITIAL.
          DELETE words INDEX count.
        ELSE.
          MODIFY words FROM word INDEX count.
        ENDIF.
      ENDIF.
    ENDIF.
    index = 1.
    WHILE index <= lines( words ).
      word = word_at( words = words index = index ).
      at = index + 1.
      next = word_at( words = words index = at ).
      phrase = |{ word } { next }|.
      at = at + 1.
      text = word_at( words = words index = at ).
      phrase = |{ phrase } { text }|.
      at = at + 1.
      text = word_at( words = words index = at ).
      phrase = |{ phrase } { text }|.
      IF phrase = `NO STANDARD PAGE HEADING`.
        index = index + 4.
      ELSEIF word = `LINE-SIZE` AND next IS NOT INITIAL AND is_digits( next ) = abap_true.
        ir-line_size = next.
        index = index + 2.
      ELSE.
        message = |REPORT addition { word } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message
                      CHANGING findings = findings ).
        RETURN.
      ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD write.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA position TYPE i.
    DATA source TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA constant TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA text TYPE string.
    DATA message TYPE string.

    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).
    index = 2. " after WRITE
    statement-kind = `list_write`.
    statement-new_line = abap_false.

    position = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `WriteOffsetLength` ).
    IF position <> 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = position ).
      IF text <> `/`.
        message = |WRITE position { text } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message
                      CHANGING findings = findings ).
        RETURN.
      ENDIF.
      statement-new_line = abap_true.
      index = index + 1.
    ENDIF.

    " WRITE ( x ) is not taken as WRITE x: it is not compiled
    CLEAR row.
    READ TABLE children INTO source INDEX index.
    IF sy-subrc = 0.
      READ TABLE dump-nodes INTO row INDEX source.
    ENDIF.
    message = `only WRITE [/] <text literal or string variable>. is compiled, no additions`.
    IF row-level <> `expression` OR row-kind <> `Source` OR index + 1 <> count
        OR zabap2g_cst=>first_text( dump = dump node = source ) = `(`.
      not_compiled( EXPORTING dump = dump node = node message = message
                    CHANGING findings = findings ).
      RETURN.
    ENDIF.

    text = zabap2g_cst=>concat_tokens( dump = dump node = source ).
    children = zabap2g_cst=>children( dump = dump node = source ).
    constant = 0.
    IF lines( children ) = 1.
      constant = zabap2g_cst=>direct_child( dump = dump node = source level = `expression` kind = `Constant` ).
    ENDIF.
    IF constant = 0.
      message = |WRITE of { text }: only WRITE of a text literal is compiled by the ABAP compiler yet|.
      not_compiled( EXPORTING dump = dump node = node
                              message = message
                    CHANGING findings = findings ).
      RETURN.
    ENDIF.
    statement-value = text_literal( EXPORTING dump = dump statement = node constant = constant CHANGING ir = ir findings = findings ).
    IF statement-value = 0.
      IF zabap2g_cst=>direct_child( dump = dump node = constant level = `expression` kind = `Integer` ) <> 0.
        message = |WRITE of { text }: WRITE takes strings only, a text literal or a variable of type string|.
        not_compiled( EXPORTING dump = dump node = node
                                message = message
                      CHANGING findings = findings ).
      ENDIF.
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD text_literal.
    DATA text TYPE i.
    DATA raw TYPE string.
    DATA quote TYPE string.
    DATA length TYPE i.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA message TYPE string.

    id = 0.
    message = zabap2g_cst=>concat_tokens( dump = dump node = constant ).
    message = |{ message }: this literal is not compiled yet|.
    text = zabap2g_cst=>direct_child( dump = dump node = constant level = `expression` kind = `ConstantString` ).
    IF text = 0.
      IF zabap2g_cst=>direct_child( dump = dump node = constant level = `expression` kind = `Integer` ) = 0.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING findings = findings ).
      ENDIF.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = text ).
    IF lines( children ) <> 1.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING findings = findings ).
      RETURN.
    ENDIF.
    raw = zabap2g_cst=>first_text( dump = dump node = text ).
    quote = raw(1).
    length = strlen( raw ).
    length = length - 2.
    literal-kind = `literal`.
    literal-value = raw+1(length).
    IF quote = `'`.
      literal-value = replace( val = literal-value sub = `''` with = `'` occ = 0 ).
      " the text field literal '' holds one blank
      IF literal-value IS INITIAL.
        literal-value = ` `.
      ENDIF.
      literal-type = `c`.
      literal-length = strlen( literal-value ).
    ELSE.
      literal-value = replace( val = literal-value sub = |``| with = |`| occ = 0 ).
      literal-type = `string`.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
  ENDMETHOD.

  METHOD not_compiled.
    DATA where TYPE string.

    where = zabap2g_cst=>where( dump = dump node = node ).
    add_finding( EXPORTING finding = |{ where }: { message }| CHANGING findings = findings ).
  ENDMETHOD.

  METHOD add_finding.
    DATA known TYPE string.

    LOOP AT findings INTO known.
      IF known = finding.
        RETURN.
      ENDIF.
    ENDLOOP.
    APPEND finding TO findings.
  ENDMETHOD.

  METHOD refuse.
    DATA text TYPE string.

    IF lines( findings ) = 0.
      RETURN.
    ENDIF.
    text = concat_lines_of( table = findings sep = |\n| ).
    RAISE EXCEPTION TYPE zabap2g_cx_compiler
      EXPORTING text = |the root uses ABAP that abap2go does not compile yet:\n{ text }|.
  ENDMETHOD.

  METHOD word_at.
    READ TABLE words INTO word INDEX index.
    IF sy-subrc <> 0.
      word = ``.
    ENDIF.
  ENDMETHOD.

  METHOD is_digits.
    DATA index TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.

    digits = abap_true.
    length = strlen( text ).
    WHILE index < length.
      char = text+index(1).
      IF char < `0` OR char > `9`.
        digits = abap_false.
        RETURN.
      ENDIF.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.
ENDCLASS.
