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

    TYPES BEGIN OF ty_name.
      TYPES name TYPE string.
    TYPES END OF ty_name.
    TYPES ty_names TYPE SORTED TABLE OF ty_name WITH UNIQUE KEY name.

    "! What the lowering of one root keeps. file: the source file being lowered, its row in files.tsv. builtin: the
    "! variables declared with a built-in type, lower case (Variables.declare in src/lower_common.ts). findings: what
    "! is not compiled, each once, in the order found.
    TYPES BEGIN OF ty_context.
      TYPES file TYPE i.
      TYPES builtin TYPE ty_names.
      TYPES findings TYPE ty_strings.
    TYPES END OF ty_context.

    "! The statements and structures of nodes, in order, appended to a list.
    CLASS-METHODS nodes
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                nodes   TYPE zabap2g_ir=>ty_ids
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    CLASS-METHODS structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Lowers every Body below a node, however deep, for its findings.
    CLASS-METHODS blocks_inside
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    CLASS-METHODS statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! REPORT: LINE-SIZE if given; NO STANDARD PAGE HEADING changes nothing until TOP-OF-PAGE is compiled.
    CLASS-METHODS report_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! WRITE [/] of a text literal or a variable of the built-in type string: the list is plain output of strings.
    CLASS-METHODS write
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! DATA name TYPE elementary [VALUE literal | VALUE IS INITIAL].
    CLASS-METHODS data
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! target = source. with a variable as target and a literal, a variable or sy-index as source (lowerMove in
    "! src/lower_common.ts). Arithmetic and the assignment operators += -= *= /= are not compiled yet.
    CLASS-METHODS move
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! A Target that is a variable or a subfield of one (lowerTarget in src/lower_common.ts); 0 with a finding at
    "! the statement for any other.
    CLASS-METHODS target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A Source that is a literal, a variable, a subfield of a variable or sy-index, perhaps in parentheses
    "! (lowerSource in src/lower_common.ts); 0 with a finding at the statement for any other. what: how the finding
    "! names the use, such as "WRITE of".
    CLASS-METHODS source
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                what      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A FieldChain that is sy-index, a variable or a subfield of a variable (lowerFieldChain in
    "! src/lower_common.ts); 0 with a finding at the statement when its variable is not compiled, -1 for any other
    "! chain (components, other system fields, references, ...).
    CLASS-METHODS field_chain
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                chain     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The FieldOffset and FieldLength nodes among the children of a node from the second on, in bounds; false if
    "! another node is among them.
    CLASS-METHODS collect_bounds
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                children    TYPE zabap2g_ir=>ty_ids
      CHANGING  bounds      TYPE zabap2g_ir=>ty_ids
      RETURNING VALUE(only) TYPE abap_bool.

    "! The subfield of the variable base given by its FieldOffset and FieldLength nodes, or base itself for a
    "! whole-field form: an offset of 0 or none with no length, * or the length of the field (lowerSubstring in
    "! src/lower_common.ts, docs/spec/substring.md, "The whole field"). 0 with a finding at the statement when an
    "! offset or a length is neither an integer nor a variable, or the base has no subfields compiled.
    CLASS-METHODS subfield
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                base      TYPE i
                bounds    TYPE zabap2g_ir=>ty_ids
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The children of a FieldOffset or FieldLength that are not +, ( or ): its value.
    CLASS-METHODS bound_values
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
      RETURNING VALUE(ids) TYPE zabap2g_ir=>ty_ids.

    "! The text of the value of a FieldOffset or FieldLength, "" for no node.
    CLASS-METHODS bound_text
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The offset or length of a subfield: an i literal or a variable; 0 for no node and for * as length, -1 with a
    "! finding at the statement for any other. text: the subfield as written, for the finding.
    CLASS-METHODS bound
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                text      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The length in characters or bytes of a field of fixed length, -1 for a string or xstring (fieldLength in
    "! src/lower_common.ts).
    CLASS-METHODS field_length
      IMPORTING source        TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(length) TYPE i.

    "! The length in characters or bytes of a flat type with subfields (c, n, x, d, t), -1 for any other.
    CLASS-METHODS flat_length
      IMPORTING source        TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(length) TYPE i.

    "! The digits without their leading zeros, 0 for zeros only.
    CLASS-METHODS without_zeros
      IMPORTING digits      TYPE string
      RETURNING VALUE(rest) TYPE string.

    "! A Constant: a text field literal, a string literal (no &amp; chains) or a number literal (i, or p beyond i);
    "! 0 with a finding at the statement for any other.
    CLASS-METHODS constant
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                constant  TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The Source without the parentheses around a single data object, which change nothing: ( c ) is the data
    "! object c, not an arithmetic expression. Any other Source as it is (unparenthesized in src/lower_arith.ts).
    CLASS-METHODS unparenthesized
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
      RETURNING VALUE(id) TYPE i.

    "! A Source that is an arithmetic expression: it has an operator, a sign, a built-in function or parentheses
    "! around one of these (isArithmetic in src/lower_arith.ts).
    CLASS-METHODS is_arithmetic
      IMPORTING dump              TYPE zabap2g_dump=>ty_dump
                node              TYPE i
      RETURNING VALUE(arithmetic) TYPE abap_bool.

    "! The built-in function (abs, sqrt, ipow, strlen) a node calls and nothing else, lower case; "" for none
    "! (functionName in src/lower_arith.ts).
    CLASS-METHODS function_name
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(name) TYPE string.

    "! An integer literal: type i within its range, else p of length 8 for up to 15 digits and of length 16 for up
    "! to 31, leading zeros and the sign not counted. The digits are compared as text, as the subset has no wider
    "! integer than i.
    CLASS-METHODS integer_literal
      IMPORTING digits        TYPE string
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! The variable a token names (Variables.find in src/lower_common.ts); 0 with a finding at the statement when it
    "! is not a variable of the root or its type is not elementary.
    CLASS-METHODS variable
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                token     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Records from its DATA statement whether a variable is declared with a built-in type: with TYPE of a
    "! built-in type or without TYPE, and without LIKE. A name is declared once in a program, so it is only added.
    CLASS-METHODS declare
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                name    TYPE string
      CHANGING  context TYPE ty_context.

    CLASS-METHODS is_builtin_type
      IMPORTING name           TYPE string
                context        TYPE ty_context
      RETURNING VALUE(builtin) TYPE abap_bool.

    "! Adds a finding at the position of a node.
    CLASS-METHODS not_compiled
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                message TYPE string
      CHANGING  context TYPE ty_context.

    "! Adds a finding, each once. A finding of several lines, as of a type, is joined into one.
    CLASS-METHODS add_finding
      IMPORTING finding TYPE string
      CHANGING  context TYPE ty_context.

    "! Raises zabap2g_cx_compiler with the findings, if there are any.
    CLASS-METHODS refuse
      IMPORTING context TYPE ty_context.

    "! The word at an index, "" beyond the last.
    CLASS-METHODS word_at
      IMPORTING words       TYPE ty_strings
                index       TYPE i
      RETURNING VALUE(word) TYPE string.

    CLASS-METHODS is_digits
      IMPORTING text          TYPE string
      RETURNING VALUE(digits) TYPE abap_bool.

    "! A name of letters, digits and underscores, not starting with a digit.
    CLASS-METHODS is_simple_name
      IMPORTING text          TYPE string
      RETURNING VALUE(simple) TYPE abap_bool.

    "! The text without the blanks, tabs and carriage returns at its start and end.
    CLASS-METHODS trim
      IMPORTING text           TYPE string
      RETURNING VALUE(trimmed) TYPE string.
ENDCLASS.

CLASS zabap2g_lower IMPLEMENTATION.
  METHOD report.
    DATA context TYPE ty_context.
    DATA entry TYPE zabap2g_dump=>ty_object.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA subc TYPE string.
    DATA count TYPE i.
    DATA index TYPE i.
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
      add_finding( EXPORTING finding = message CHANGING context = context ).
      refuse( context ).
    ENDIF.
    LOOP AT dump-sources INTO source.
      index = index + 1.
      IF source-object = object.
        count = count + 1.
        root = source-root.
        context-file = index.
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
        nodes( EXPORTING dump = dump nodes = part list = list CHANGING ir = ir context = context ).
        CLEAR part.
        list = zabap2g_ir=>new_list( CHANGING ir = ir ).
        APPEND list TO ir-blocks.
      ELSE.
        APPEND child TO part.
      ENDIF.
    ENDLOOP.
    nodes( EXPORTING dump = dump nodes = part list = list CHANGING ir = ir context = context ).
    refuse( context ).
  ENDMETHOD.

  METHOD nodes.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    LOOP AT nodes INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      IF row-level = `statement`.
        statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      ELSEIF row-level = `structure`.
        structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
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
        nodes( EXPORTING dump = dump nodes = children list = list CHANGING ir = ir context = context ).
      WHEN OTHERS.
        " a structure that is not compiled is reported, and then what the blocks inside it lack
        message = |{ row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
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
        nodes( EXPORTING dump = dump nodes = inner list = list CHANGING ir = ir context = context ).
      ELSEIF row-level = `structure`.
        blocks_inside( EXPORTING dump = dump node = child CHANGING ir = ir context = context ).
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
      WHEN `Data`.
        data( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Move`.
        move( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Report`.
        report_statement( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      WHEN `Write`.
        write( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN OTHERS.
        message = |statement { row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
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
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD write.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA position TYPE i.
    DATA node_source TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA what TYPE string VALUE `WRITE of`.
    DATA accepted TYPE abap_bool.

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
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      statement-new_line = abap_true.
      index = index + 1.
    ENDIF.

    " WRITE ( x ) is not taken as WRITE x: it is not compiled
    CLEAR row.
    READ TABLE children INTO node_source INDEX index.
    IF sy-subrc = 0.
      READ TABLE dump-nodes INTO row INDEX node_source.
    ENDIF.
    message = `only WRITE [/] <text literal or string variable>. is compiled, no additions`.
    IF row-level <> `expression` OR row-kind <> `Source` OR index + 1 <> count
        OR zabap2g_cst=>first_text( dump = dump node = node_source ) = `(`.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    statement-value = source( EXPORTING dump = dump statement = node node = node_source what = what
                              CHANGING ir = ir context = context ).
    IF statement-value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX statement-value.
    accepted = abap_false.
    IF value-kind = `literal` AND ( value-type = `c` OR value-type = `string` ).
      accepted = abap_true.
    ELSEIF value-kind = `variable` AND value-type = `string`.
      accepted = is_builtin_type( name = value-name context = context ).
    ENDIF.
    IF accepted = abap_false.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node_source ).
      message = |WRITE of { text }: WRITE takes strings only, a text literal or a variable of type string|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD data.
    DATA name_node TYPE i.
    DATA value_node TYPE i.
    DATA constant_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    name_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `DefinitionName` ).
    IF name_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: not compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
    READ TABLE dump-nodes INTO row INDEX name_node.
    statement-kind = `data`.
    statement-variable = variable( EXPORTING dump = dump statement = node token = row-first
                                   CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    declare( EXPORTING dump = dump node = node name = name CHANGING context = context ).
    statement-value = 0.
    value_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `Value` ).
    IF value_node <> 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
      text = to_upper( text ).
      IF text <> `VALUE IS INITIAL`.
        constant_node = zabap2g_cst=>direct_child( dump = dump node = value_node level = `expression` kind = `Constant` ).
        IF constant_node = 0.
          text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
          message = |{ text }: only a literal is compiled as VALUE yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        statement-value = constant( EXPORTING dump = dump statement = node constant = constant_node
                                    CHANGING ir = ir context = context ).
        IF statement-value = 0.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD move.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA targets TYPE i.
    DATA sources TYPE i.
    DATA target_node TYPE i.
    DATA source_node TYPE i.
    DATA operator TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA what TYPE string VALUE `assignment of`.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).
    LOOP AT children INTO child.
      index = index + 1.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `Target`.
        targets = targets + 1.
        target_node = child.
      ELSEIF row-level = `expression` AND row-kind = `Source`.
        sources = sources + 1.
        source_node = child.
      ENDIF.
      " the operator: what stands between the first child and the last two
      IF index > 1 AND index < count - 1.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        operator = operator && text.
      ENDIF.
    ENDLOOP.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |{ text }: only variable = literal, variable or arithmetic expression is compiled yet|.
    IF targets <> 1 OR sources <> 1.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF zabap2g_cst=>direct_child( dump = dump node = target_node level = `expression` kind = `InlineData` ) <> 0.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    CASE operator.
      WHEN `=` OR `+=` OR `-=` OR `*=` OR `/=`.
      WHEN OTHERS.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.

    " the target and the source are both lowered, so that the findings of both are reported
    statement-kind = `move`.
    statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                 CHANGING ir = ir context = context ).
    IF operator <> `=` OR is_arithmetic( dump = dump node = source_node ) = abap_true.
      message = |{ text }: arithmetic is not compiled by the ABAP compiler yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    statement-value = source( EXPORTING dump = dump statement = node node = source_node what = what
                              CHANGING ir = ir context = context ).
    IF statement-variable = 0 OR statement-value = 0.
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD target.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA field TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA bounds TYPE zabap2g_ir=>ty_ids.
    DATA only TYPE abap_bool.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO field INDEX 1.
    READ TABLE dump-nodes INTO row INDEX field.
    name = zabap2g_cst=>concat_tokens( dump = dump node = field ).
    only = collect_bounds( EXPORTING dump = dump children = children CHANGING bounds = bounds ).
    IF row-level <> `expression` OR row-kind <> `TargetField` OR is_simple_name( name ) = abap_false
        OR only = abap_false.
      message = |{ text }: only a variable or a subfield is compiled as target yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    id = variable( EXPORTING dump = dump statement = statement token = row-first CHANGING ir = ir context = context ).
    IF id <> 0 AND lines( bounds ) > 0.
      id = subfield( EXPORTING dump = dump statement = statement base = id bounds = bounds
                     CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD source.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA constant_node TYPE i.
    DATA chain TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA upper TYPE string.
    DATA message TYPE string.
    DATA field TYPE zabap2g_ir=>ty_source.

    id = 0.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    IF lines( children ) = 1.
      constant_node = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `Constant` ).
      IF constant_node <> 0.
        id = constant( EXPORTING dump = dump statement = statement constant = constant_node
                       CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF is_simple_name( text ) = abap_true.
      READ TABLE dump-nodes INTO row INDEX inner.
      id = variable( EXPORTING dump = dump statement = statement token = row-first CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    chain = 0.
    IF lines( children ) = 1.
      chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
    ENDIF.
    IF chain <> 0.
      id = field_chain( EXPORTING dump = dump statement = statement chain = chain CHANGING ir = ir context = context ).
      IF id <> -1.
        RETURN.
      ENDIF.
      id = 0.
    ENDIF.
    message = |{ what } { text }: only a literal, a variable or a subfield is compiled yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD field_chain.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA field TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA name TYPE string.
    DATA bounds TYPE zabap2g_ir=>ty_ids.
    DATA only TYPE abap_bool.
    DATA system_field TYPE zabap2g_ir=>ty_source.

    id = -1.
    text = zabap2g_cst=>concat_tokens( dump = dump node = chain ).
    text = to_upper( text ).
    IF text = `SY-INDEX`.
      system_field-kind = `system_field`.
      system_field-type = `i`.
      system_field-name = `index`.
      id = zabap2g_ir=>add_source( EXPORTING source = system_field CHANGING ir = ir ).
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = chain ).
    READ TABLE children INTO field INDEX 1.
    READ TABLE dump-nodes INTO row INDEX field.
    name = zabap2g_cst=>concat_tokens( dump = dump node = field ).
    only = collect_bounds( EXPORTING dump = dump children = children CHANGING bounds = bounds ).
    IF row-level <> `expression` OR row-kind <> `SourceField` OR is_simple_name( name ) = abap_false
        OR only = abap_false.
      RETURN.
    ENDIF.
    id = variable( EXPORTING dump = dump statement = statement token = row-first CHANGING ir = ir context = context ).
    IF id <> 0 AND lines( bounds ) > 0.
      id = subfield( EXPORTING dump = dump statement = statement base = id bounds = bounds
                     CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD collect_bounds.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    only = abap_true.
    LOOP AT children INTO child FROM 2.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND ( row-kind = `FieldOffset` OR row-kind = `FieldLength` ).
        APPEND child TO bounds.
      ELSE.
        only = abap_false.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD subfield.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA offset_node TYPE i.
    DATA length_node TYPE i.
    DATA text TYPE string.
    DATA part TYPE string.
    DATA offset_text TYPE string.
    DATA length_text TYPE string.
    DATA size TYPE i.
    DATA whole TYPE abap_bool.
    DATA flat TYPE abap_bool.
    DATA message TYPE string.
    DATA offset TYPE i.
    DATA length TYPE i.
    DATA bound_source TYPE zabap2g_ir=>ty_source.
    DATA static_offset TYPE i.
    DATA offset_known TYPE abap_bool.
    DATA static_length TYPE i.
    DATA length_known TYPE abap_bool.
    DATA sub_length TYPE i.
    DATA result TYPE zabap2g_ir=>ty_source.

    id = 0.
    READ TABLE ir-sources INTO base_source INDEX base.
    text = base_source-name.
    LOOP AT bounds INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      IF row-kind = `FieldOffset` AND offset_node = 0.
        offset_node = node.
      ELSEIF row-kind = `FieldLength` AND length_node = 0.
        length_node = node.
      ENDIF.
      part = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      text = text && part.
    ENDLOOP.
    offset_text = bound_text( dump = dump node = offset_node ).
    length_text = bound_text( dump = dump node = length_node ).
    size = flat_length( base_source ).

    " the whole field: an offset of 0 or none, and no length, * or the length of the field
    whole = abap_false.
    IF offset_node = 0 OR ( offset_text IS NOT INITIAL AND is_digits( offset_text ) = abap_true
        AND without_zeros( offset_text ) = `0` ).
      IF length_node = 0 OR length_text = `*`.
        whole = abap_true.
      ELSEIF length_text IS NOT INITIAL AND is_digits( length_text ) = abap_true AND field_length( base_source ) <> -1
          AND without_zeros( length_text ) = |{ field_length( base_source ) }|.
        whole = abap_true.
      ENDIF.
    ENDIF.
    IF whole = abap_true.
      id = base.
      RETURN.
    ENDIF.
    flat = abap_true.
    IF base_source-type = `string` OR base_source-type = `xstring`.
      flat = abap_false.
    ENDIF.
    IF flat = abap_true AND size = -1.
      message = |{ text }: offset/length access to a field of type { base_source-type } is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the offset or length: an integer or a variable; * as length is the rest, as without a length. Both are
    " lowered, so that the findings of both are reported
    offset = bound( EXPORTING dump = dump statement = statement node = offset_node text = text
                    CHANGING ir = ir context = context ).
    length = bound( EXPORTING dump = dump statement = statement node = length_node text = text
                    CHANGING ir = ir context = context ).
    IF offset = -1 OR length = -1.
      RETURN.
    ENDIF.

    " the static values are only needed for a flat field, whose bounds abaplint and layer 2 keep within it
    offset_known = abap_false.
    IF offset = 0.
      offset_known = abap_true.
      static_offset = 0.
    ELSE.
      READ TABLE ir-sources INTO bound_source INDEX offset.
      IF bound_source-kind = `literal` AND flat = abap_true.
        offset_known = abap_true.
        static_offset = bound_source-value.
      ENDIF.
    ENDIF.
    length_known = abap_false.
    IF length <> 0.
      READ TABLE ir-sources INTO bound_source INDEX length.
      IF bound_source-kind = `literal` AND flat = abap_true.
        length_known = abap_true.
        static_length = bound_source-value.
      ENDIF.
    ENDIF.

    " only the rest of a field from a static offset has a length of its own that is known here
    IF length_known = abap_true.
      sub_length = static_length.
    ELSEIF size <> -1 AND length = 0 AND offset_known = abap_true.
      sub_length = size - static_offset.
    ELSE.
      sub_length = size.
    ENDIF.
    IF sub_length = -1.
      sub_length = 0.
    ENDIF.
    result = base_source.
    CASE base_source-type.
      WHEN `c`.
        result-length = sub_length.
      WHEN `n` OR `d` OR `t`.
        result-type = `n`.
        result-length = sub_length.
      WHEN `x`.
        result-length = sub_length.
    ENDCASE.
    result-kind = `substring`.
    result-name = ``.
    result-base = base.
    result-offset = offset.
    result-sub_length = length.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bound_values.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA text TYPE string.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      IF text <> `+` AND text <> `(` AND text <> `)`.
        APPEND child TO ids.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD bound_text.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA value TYPE i.
    DATA part TYPE string.

    text = ``.
    IF node = 0.
      RETURN.
    ENDIF.
    values = bound_values( dump = dump node = node ).
    LOOP AT values INTO value.
      part = zabap2g_cst=>concat_tokens( dump = dump node = value ).
      text = text && part.
    ENDLOOP.
  ENDMETHOD.

  METHOD bound.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA value TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA value_text TYPE string.
    DATA message TYPE string.
    DATA literal TYPE zabap2g_ir=>ty_source.

    id = 0.
    IF node = 0.
      RETURN.
    ENDIF.
    value_text = bound_text( dump = dump node = node ).
    IF value_text = `*`.
      RETURN.
    ENDIF.
    IF value_text IS NOT INITIAL AND is_digits( value_text ) = abap_true.
      literal-kind = `literal`.
      literal-type = `i`.
      literal-value = without_zeros( value_text ).
      id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
      RETURN.
    ENDIF.
    values = bound_values( dump = dump node = node ).
    IF lines( values ) = 1 AND is_simple_name( value_text ) = abap_true.
      READ TABLE values INTO value INDEX 1.
      READ TABLE dump-nodes INTO row INDEX value.
      IF row-level = `expression`.
        id = variable( EXPORTING dump = dump statement = statement token = row-first
                       CHANGING ir = ir context = context ).
        IF id = 0.
          id = -1.
        ENDIF.
        RETURN.
      ENDIF.
    ENDIF.
    id = -1.
    message = |{ text }: only an integer or a variable is compiled as offset or length yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD field_length.
    CASE source-type.
      WHEN `p`.
        length = source-length.
      WHEN `b`.
        length = 1.
      WHEN `s`.
        length = 2.
      WHEN `i`.
        length = 4.
      WHEN `int8` OR `f` OR `decfloat16` OR `utclong`.
        length = 8.
      WHEN `decfloat34`.
        length = 16.
      WHEN OTHERS.
        length = flat_length( source ).
    ENDCASE.
  ENDMETHOD.

  METHOD flat_length.
    CASE source-type.
      WHEN `c` OR `n` OR `x`.
        length = source-length.
      WHEN `d`.
        length = 8.
      WHEN `t`.
        length = 6.
      WHEN OTHERS.
        length = -1.
    ENDCASE.
  ENDMETHOD.

  METHOD without_zeros.
    rest = digits.
    WHILE strlen( rest ) > 1 AND rest(1) = `0`.
      rest = rest+1.
    ENDWHILE.
  ENDMETHOD.

  METHOD constant.
    DATA text_node TYPE i.
    DATA integer_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA raw TYPE string.
    DATA quote TYPE string.
    DATA length TYPE i.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    id = 0.
    text_node = zabap2g_cst=>direct_child( dump = dump node = constant level = `expression` kind = `ConstantString` ).
    IF text_node <> 0.
      children = zabap2g_cst=>children( dump = dump node = text_node ).
    ENDIF.
    IF text_node <> 0 AND lines( children ) = 1.
      raw = zabap2g_cst=>first_text( dump = dump node = text_node ).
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
          literal-empty = abap_true.
        ENDIF.
        literal-type = `c`.
        literal-length = strlen( literal-value ).
      ELSE.
        literal-value = replace( val = literal-value sub = |``| with = |`| occ = 0 ).
        literal-type = `string`.
      ENDIF.
      id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
      RETURN.
    ENDIF.
    integer_node = zabap2g_cst=>direct_child( dump = dump node = constant level = `expression` kind = `Integer` ).
    IF integer_node <> 0.
      raw = zabap2g_cst=>concat_tokens( dump = dump node = integer_node ).
      raw = replace( val = raw sub = ` ` with = `` occ = 0 ).
      literal = integer_literal( raw ).
      id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
      RETURN.
    ENDIF.
    raw = zabap2g_cst=>concat_tokens( dump = dump node = constant ).
    message = |{ raw }: this literal is not compiled yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD unparenthesized.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA open TYPE i.
    DATA inner TYPE i.
    DATA close TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA operand TYPE i.

    id = node.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) <> 3.
      RETURN.
    ENDIF.
    READ TABLE children INTO open INDEX 1.
    READ TABLE children INTO inner INDEX 2.
    READ TABLE children INTO close INDEX 3.
    READ TABLE dump-nodes INTO row INDEX inner.
    IF zabap2g_cst=>concat_tokens( dump = dump node = open ) <> `(`
        OR zabap2g_cst=>concat_tokens( dump = dump node = close ) <> `)`
        OR row-level <> `expression` OR row-kind <> `Source`.
      RETURN.
    ENDIF.
    operand = unparenthesized( dump = dump node = inner ).
    IF is_arithmetic( dump = dump node = operand ) = abap_false.
      id = operand.
    ENDIF.
  ENDMETHOD.

  METHOD is_arithmetic.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA first TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.

    arithmetic = abap_false.
    IF unparenthesized( dump = dump node = node ) <> node.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) > 1.
      READ TABLE children INTO first INDEX 1.
      READ TABLE dump-nodes INTO row INDEX first.
      text = zabap2g_cst=>concat_tokens( dump = dump node = first ).
      IF zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `ArithOperator` ) <> 0.
        arithmetic = abap_true.
      ELSEIF row-level <> `expression` AND ( text = `-` OR text = `+` ).
        arithmetic = abap_true.
      ELSEIF text = `(`.
        arithmetic = abap_true.
      ENDIF.
      RETURN.
    ENDIF.
    IF function_name( dump = dump node = node ) IS NOT INITIAL.
      arithmetic = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD function_name.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA chain TYPE i.
    DATA call TYPE i.
    DATA method_name TYPE i.
    DATA calls TYPE zabap2g_ir=>ty_ids.
    DATA children TYPE zabap2g_ir=>ty_ids.

    name = ``.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level = `expression` AND row-kind = `MethodCallChain`.
      chain = node.
    ELSE.
      chain = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `MethodCallChain` ).
    ENDIF.
    IF chain = 0.
      RETURN.
    ENDIF.
    IF node <> chain.
      children = zabap2g_cst=>children( dump = dump node = node ).
      IF lines( children ) <> 1.
        RETURN.
      ENDIF.
    ENDIF.
    calls = zabap2g_cst=>children( dump = dump node = chain ).
    IF lines( calls ) <> 1.
      RETURN.
    ENDIF.
    READ TABLE calls INTO call INDEX 1.
    READ TABLE dump-nodes INTO row INDEX call.
    IF row-level <> `expression` OR row-kind <> `MethodCall`.
      RETURN.
    ENDIF.
    method_name = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodName` ).
    IF method_name = 0.
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = method_name ).
    name = to_lower( name ).
    CASE name.
      WHEN `abs` OR `sqrt` OR `ipow` OR `strlen`.
      WHEN OTHERS.
        name = ``.
    ENDCASE.
  ENDMETHOD.

  METHOD integer_literal.
    DATA sign TYPE string.
    DATA rest TYPE string.
    DATA count TYPE i.
    DATA limit TYPE string.
    DATA fits TYPE abap_bool.

    rest = digits.
    IF rest IS NOT INITIAL AND rest(1) = `-`.
      sign = `-`.
      rest = rest+1.
    ELSEIF rest IS NOT INITIAL AND rest(1) = `+`.
      rest = rest+1.
    ENDIF.
    WHILE strlen( rest ) > 1 AND rest(1) = `0`.
      rest = rest+1.
    ENDWHILE.
    IF rest = `0`.
      sign = ``.
    ENDIF.
    source-kind = `literal`.
    source-value = sign && rest.
    count = strlen( rest ).
    IF sign = `-`.
      limit = `2147483648`.
    ELSE.
      limit = `2147483647`.
    ENDIF.
    fits = abap_false.
    IF count < 10.
      fits = abap_true.
    ELSEIF count = 10 AND NOT rest > limit.
      fits = abap_true.
    ENDIF.
    IF fits = abap_true.
      source-type = `i`.
    ELSE.
      source-type = `p`.
      source-decimals = 0.
      IF count <= 15.
        source-length = 8.
      ELSE.
        source-length = 16.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD variable.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA declared TYPE zabap2g_dump=>ty_token.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA metas TYPE ty_strings.
    DATA meta TYPE string.
    DATA read_only TYPE abap_bool.
    DATA message TYPE string.
    DATA where TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.

    id = 0.
    READ TABLE dump-tokens INTO row INDEX token.
    IF row-definition = 0.
      where = zabap2g_cst=>where( dump = dump node = statement ).
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |internal error in abap2go: { where }: { row-text }: variable not found|.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX row-definition.
    SPLIT definition-meta AT `,` INTO TABLE metas.
    read_only = abap_false.
    LOOP AT metas INTO meta.
      IF meta = `read_only`.
        read_only = abap_true.
      ENDIF.
    ENDLOOP.
    CLEAR declared.
    IF definition-token <> 0.
      READ TABLE dump-tokens INTO declared INDEX definition-token.
    ENDIF.
    " built-in data objects (abap_true, space, sy) and constants are not variables of the root
    IF definition-token = 0 OR declared-file <> context-file OR read_only = abap_true.
      message = |{ row-text }: only variables declared with DATA in the root are compiled yet, not constants or built-in data objects|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE dump-types INTO type INDEX definition-type.
    IF type-kind = `other`.
      message = |{ row-text }: type { type-text } is not compiled yet, only elementary types|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    source-kind = `variable`.
    source-name = to_lower( row-text ).
    source-type = type-kind.
    source-length = type-length.
    source-decimals = type-decimals.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD declare.
    DATA text TYPE string.
    DATA words TYPE ty_strings.
    DATA word TYPE string.
    DATA type_name TYPE string.
    DATA after_type TYPE abap_bool.
    DATA like TYPE abap_bool.
    DATA position TYPE i.
    DATA entry TYPE ty_name.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = to_upper( text ).
    SPLIT text AT ` ` INTO TABLE words.
    after_type = abap_false.
    like = abap_false.
    LOOP AT words INTO word.
      IF after_type = abap_true AND type_name IS INITIAL.
        position = find( val = word sub = `.` ).
        IF position = -1.
          type_name = word.
        ELSE.
          type_name = word(position).
        ENDIF.
      ENDIF.
      IF word = `TYPE` AND after_type = abap_false.
        after_type = abap_true.
      ENDIF.
      IF word = `LIKE` OR word = `LIKE.`.
        like = abap_true.
      ENDIF.
    ENDLOOP.
    IF like = abap_true.
      RETURN.
    ENDIF.
    IF after_type = abap_true.
      CASE type_name.
        WHEN `C` OR `N` OR `X` OR `P` OR `D` OR `T` OR `I` OR `INT8` OR `F` OR `DECFLOAT16` OR `DECFLOAT34`
            OR `STRING` OR `XSTRING` OR `UTCLONG`.
          like = abap_false.
        WHEN OTHERS.
          RETURN.
      ENDCASE.
    ENDIF.
    entry-name = to_lower( name ).
    INSERT entry INTO TABLE context-builtin.
  ENDMETHOD.

  METHOD is_builtin_type.
    READ TABLE context-builtin WITH TABLE KEY name = name TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      builtin = abap_true.
    ELSE.
      builtin = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD not_compiled.
    DATA where TYPE string.
    DATA finding TYPE string.

    where = zabap2g_cst=>where( dump = dump node = node ).
    finding = |{ where }: { message }|.
    add_finding( EXPORTING finding = finding CHANGING context = context ).
  ENDMETHOD.

  METHOD add_finding.
    DATA known TYPE string.
    DATA parts TYPE ty_strings.
    DATA part TYPE string.
    DATA joined TYPE string.
    DATA first TYPE abap_bool VALUE abap_true.

    joined = finding.
    IF find( val = joined sub = |\n| ) <> -1.
      SPLIT finding AT |\n| INTO TABLE parts.
      joined = ``.
      LOOP AT parts INTO part.
        part = trim( part ).
        IF first = abap_true.
          joined = part.
        ELSE.
          joined = |{ joined } { part }|.
        ENDIF.
        first = abap_false.
      ENDLOOP.
    ENDIF.
    LOOP AT context-findings INTO known.
      IF known = joined.
        RETURN.
      ENDIF.
    ENDLOOP.
    APPEND joined TO context-findings.
  ENDMETHOD.

  METHOD refuse.
    DATA text TYPE string.

    IF lines( context-findings ) = 0.
      RETURN.
    ENDIF.
    text = concat_lines_of( table = context-findings sep = |\n| ).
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

  METHOD is_simple_name.
    DATA index TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.
    DATA letter TYPE abap_bool.

    simple = abap_false.
    length = strlen( text ).
    IF length = 0.
      RETURN.
    ENDIF.
    WHILE index < length.
      char = text+index(1).
      letter = abap_false.
      IF NOT char < `a` AND NOT char > `z`.
        letter = abap_true.
      ELSEIF NOT char < `A` AND NOT char > `Z`.
        letter = abap_true.
      ELSEIF char = `_`.
        letter = abap_true.
      ELSEIF index > 0 AND NOT char < `0` AND NOT char > `9`.
        letter = abap_true.
      ENDIF.
      IF letter = abap_false.
        RETURN.
      ENDIF.
      index = index + 1.
    ENDWHILE.
    simple = abap_true.
  ENDMETHOD.

  METHOD trim.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.

    trimmed = ``.
    length = strlen( text ).
    first = 0.
    last = length - 1.
    WHILE first < length.
      char = text+first(1).
      IF char <> ` ` AND char <> |\t| AND char <> |\r|.
        EXIT.
      ENDIF.
      first = first + 1.
    ENDWHILE.
    WHILE last > first.
      char = text+last(1).
      IF char <> ` ` AND char <> |\t| AND char <> |\r|.
        EXIT.
      ENDIF.
      last = last - 1.
    ENDWHILE.
    IF first < length.
      length = last - first.
      length = length + 1.
      trimmed = text+first(length).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
