"! The lowering of a root from the dump to the IR (src/lower*.ts in the TypeScript compiler). What is not compiled
"! yet is a finding: every statement is lowered, also after one that is not compiled, and the root is refused with
"! all the findings together, as the TypeScript compiler does.
CLASS zabap2g_lower DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

    "! Lowers an executable program, the object at that row of objects.tsv. Only START-OF-SELECTION is compiled,
    "! explicit or implicit, in one or more blocks.
    CLASS-METHODS report
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                object    TYPE i
      RETURNING VALUE(ir) TYPE zabap2g_ir=>ty_ir.

    "! Lowers a class implementing IF_OO_ADT_CLASSRUN, the object at that row of objects.tsv: what runs is creating
    "! an instance and calling IF_OO_ADT_CLASSRUN~MAIN with the console as OUT (src/lower_classrun.ts).
    CLASS-METHODS classrun
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                object    TYPE i
      RETURNING VALUE(ir) TYPE zabap2g_ir=>ty_ir.

  PRIVATE SECTION.
    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    TYPES BEGIN OF ty_name.
      TYPES name TYPE string.
    TYPES END OF ty_name.
    TYPES ty_names TYPE SORTED TABLE OF ty_name WITH UNIQUE KEY name.

    "! The structure Method of each method implemented below a root, by the method's name in upper case.
    TYPES BEGIN OF ty_method_node.
      TYPES root TYPE i.
      TYPES name TYPE string.
      TYPES node TYPE i.
    TYPES END OF ty_method_node.
    TYPES ty_method_nodes TYPE SORTED TABLE OF ty_method_node WITH UNIQUE KEY root name.

    "! A structured type of the dump (its row of the types) and its number in the IR.
    TYPES BEGIN OF ty_structure.
      TYPES type TYPE i.
      TYPES structure TYPE i.
    TYPES END OF ty_structure.
    TYPES ty_structures TYPE SORTED TABLE OF ty_structure WITH UNIQUE KEY type.

    "! A table type of the dump (its row of the types) and its row of the tables of the IR.
    TYPES BEGIN OF ty_known_table.
      TYPES type TYPE i.
      TYPES table TYPE i.
    TYPES END OF ty_known_table.
    TYPES ty_known_tables TYPE SORTED TABLE OF ty_known_table WITH UNIQUE KEY type.

    "! A LOOP AT around a statement: the name of its table, a source, and the row of the tables it runs over, that of a
    "! secondary key (zabap2g_ir=>ty_table) or the table type itself. For its control levels: number, that of the loop
    "! in the IR, 0 for a loop that is not compiled, whose blocks are lowered for their findings only; converted, its
    "! work area is not compatible with the row type; level, the level the statement being lowered is in, a row of the
    "! levels, where no other is possible, otherwise 0. grouped: a loop over groups or over the members of one, which
    "! has no control levels, number is -1. For a loop over groups grouping is its row of the groupings, group the name
    "! the group has in the loop, that of the target bound to it, and bound is set where that is a field symbol or a
    "! reference variable that points at the key and which the body must not change.
    TYPES BEGIN OF ty_loop_key.
      TYPES name TYPE string.
      TYPES table TYPE i.
      TYPES number TYPE i.
      TYPES converted TYPE abap_bool.
      TYPES level TYPE i.
      TYPES grouped TYPE abap_bool.
      TYPES grouping TYPE i.
      TYPES group TYPE string.
      TYPES bound TYPE abap_bool.
    TYPES END OF ty_loop_key.
    TYPES ty_loop_keys TYPE STANDARD TABLE OF ty_loop_key WITH EMPTY KEY.

    "! A helper field of LET: its name, lower case, and its variable as first declared. Every LET of a procedure that
    "! declares the name again means the same field, whose type stays.
    TYPES BEGIN OF ty_helper.
      TYPES name TYPE string.
      TYPES source TYPE zabap2g_ir=>ty_source.
    TYPES END OF ty_helper.
    TYPES ty_helpers TYPE SORTED TABLE OF ty_helper WITH UNIQUE KEY name.

    "! A component that a MAPPING or an EXCEPT of CORRESPONDING names.
    "! level: the number of the MAPPING or EXCEPT it stands in, from 1. target: the component of the result, * for EXCEPT
    "! *, lower case. except: it takes nothing. Otherwise source is the component it takes, empty for none, and value the
    "! variable that holds its DEFAULT, 0 for none. nested: it stands in parentheses or has DISCARDING DUPLICATES
    "! (discard); below is the level of its own MAPPING or EXCEPT, 0 for none.
    TYPES BEGIN OF ty_rule.
      TYPES level TYPE i.
      TYPES target TYPE string.
      TYPES except TYPE abap_bool.
      TYPES source TYPE string.
      TYPES value TYPE i.
      TYPES nested TYPE abap_bool.
      TYPES below TYPE i.
      TYPES discard TYPE abap_bool.
    TYPES END OF ty_rule.
    TYPES ty_rules TYPE STANDARD TABLE OF ty_rule WITH EMPTY KEY.

    "! A comparison of the condition of FILTER. path: the component of the table whose key is used, lower case; operator
    "! from its point of view: eq, ne, lt, le, gt or ge. left is that component and right what it is compared with, sources.
    TYPES BEGIN OF ty_comparison.
      TYPES path TYPE string.
      TYPES operator TYPE string.
      TYPES left TYPE i.
      TYPES right TYPE i.
    TYPES END OF ty_comparison.
    TYPES ty_comparisons TYPE STANDARD TABLE OF ty_comparison WITH EMPTY KEY.

    "! An element of USING in the lookup form of CORRESPONDING: the component key of the lookup table's key and the
    "! component row of the table changed that it is compared with, lower case.
    TYPES BEGIN OF ty_lookup_pair.
      TYPES key TYPE string.
      TYPES row TYPE string.
    TYPES END OF ty_lookup_pair.
    TYPES ty_lookup_pairs TYPE STANDARD TABLE OF ty_lookup_pair WITH EMPTY KEY.

    "! How the components of two structures or rows are assigned. deep: nested tables row by row, by EXPANDING NESTED
    "! TABLES or DEEP; keeping: the nested tables of a structure keep their rows; discard: DISCARDING DUPLICATES; level:
    "! the level of the rules that hold, 0 where everything is assigned by name.
    TYPES BEGIN OF ty_manner.
      TYPES deep TYPE abap_bool.
      TYPES keeping TYPE abap_bool.
      TYPES discard TYPE abap_bool.
      TYPES level TYPE i.
    TYPES END OF ty_manner.

    "! A LOOP AT … ASSIGNING <fs> whose field symbol may need no slots for the table (pointer_slots): symbol, the
    "! definition of the field symbol, a row of definitions.tsv, and name, its name; table, the table type it points
    "! into, a row of the tables of the IR; first_statement and last_statement, first_source and last_source, the rows
    "! of the statements and of the sources the lowering of the loop added, its body and its operands.
    TYPES BEGIN OF ty_loop_pointer.
      TYPES symbol TYPE i.
      TYPES name TYPE string.
      TYPES table TYPE i.
      TYPES first_statement TYPE i.
      TYPES last_statement TYPE i.
      TYPES first_source TYPE i.
      TYPES last_source TYPE i.
    TYPES END OF ty_loop_pointer.
    TYPES ty_loop_pointers TYPE STANDARD TABLE OF ty_loop_pointer WITH EMPTY KEY.

    "! A unit of the flow that pointer_slots reads positions in: what the lowering added for one statement, or up to the
    "! start or the end of a loop. statements and sources: the rows of the statements and of the sources of the IR
    "! when the unit ended; procedure: the procedure it belongs to, 0 for the root, a method its row of the methods.
    TYPES BEGIN OF ty_unit.
      TYPES statements TYPE i.
      TYPES sources TYPE i.
      TYPES procedure TYPE i.
    TYPES END OF ty_unit.
    TYPES ty_units TYPE STANDARD TABLE OF ty_unit WITH EMPTY KEY.

    "! A loop of the flow, the units from first to last: LOOP AT, DO, WHILE, and a TRY that RETRY runs again.
    TYPES BEGIN OF ty_flow_loop.
      TYPES first TYPE i.
      TYPES last TYPE i.
    TYPES END OF ty_flow_loop.
    TYPES ty_flow_loops TYPE STANDARD TABLE OF ty_flow_loop WITH EMPTY KEY.

    "! A use of a field symbol or a data reference variable: symbol, its definition, a row of definitions.tsv; unit,
    "! the unit it is in.
    TYPES BEGIN OF ty_flow_use.
      TYPES symbol TYPE i.
      TYPES unit TYPE i.
    TYPES END OF ty_flow_use.
    TYPES ty_flow_uses TYPE STANDARD TABLE OF ty_flow_use WITH EMPTY KEY.

    "! A pointer into the rows of a table that READ TABLE … ASSIGNING | REFERENCE INTO or ASSIGN itab[ … ] gives a field
    "! symbol or a data reference variable (pointer_slots): symbol, its definition; name, its name; table, the table
    "! type, a row of the tables of the IR; unit, the unit of the statement; reference, whether it is a data reference.
    TYPES BEGIN OF ty_flow_pointer.
      TYPES symbol TYPE i.
      TYPES name TYPE string.
      TYPES table TYPE i.
      TYPES unit TYPE i.
      TYPES reference TYPE abap_bool.
    TYPES END OF ty_flow_pointer.
    TYPES ty_flow_pointers TYPE STANDARD TABLE OF ty_flow_pointer WITH EMPTY KEY.

    "! A subroutine of the report: name, upper case; node, its structure Form; first and last, its tokens; reached,
    "! whether the root calls it, directly or through other subroutines.
    TYPES BEGIN OF ty_form.
      TYPES name TYPE string.
      TYPES node TYPE i.
      TYPES first TYPE i.
      TYPES last TYPE i.
      TYPES reached TYPE abap_bool.
    TYPES END OF ty_form.
    TYPES ty_forms TYPE STANDARD TABLE OF ty_form WITH EMPTY KEY.

    "! Rows of definitions.tsv.
    TYPES ty_definition_ids TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.

    "! What the lowering of one root keeps. file: the source file being lowered, its row in files.tsv. findings: what
    "! is not compiled, each once, in the order found. loops: the number of loops around the statement being lowered.
    "! methods: the methods of the class being lowered, lower case; a method hides a built-in function. structures:
    "! the structured types of the dump already in the IR. tables: the same of the table types. class: the global
    "! class whose source is being lowered, upper case, "" in a report; m( ) calls a static method of it. instance: in
    "! the instance constructor of an exception class, the class's row of the classes of the IR, the type of me; 0
    "! elsewhere. where_row: while the condition of a WHERE of MODIFY or DELETE is lowered, the variable that stands
    "! for the row it is applied to (where_condition); 0 elsewhere. declare: the list the statement being lowered goes
    "! into, which takes the declarations of the variables an expression needs, so that they exist once from the start
    "! of the procedure (the key row of a table function); 0 outside a list. looped: the table types, rows of the tables
    "! of the IR, of the LOOP ATs around the statement being lowered, the innermost last. loop_keys: the same LOOP ATs
    "! for the key name loop_key, each the name of its table and that table by the key it runs by. assigning: the
    "! field symbols, rows of definitions.tsv, of the LOOP AT … ASSIGNING around the statement being lowered whose
    "! body it is in, or whose target it is; escaped: the field symbols used anywhere else, where a pointer of such a
    "! loop could be read after the loop; loop_pointers: those loops (pointer_slots). procedure: the procedure being
    "! lowered, as in ty_unit; units, flow_loops, flow_uses and flow_pointers: the flow of the root and its methods so
    "! far, for pointer_slots; flow_last: the definition of the field symbol or data reference variable named last.
    "! forms: the subroutines of the report. shared: the definitions of the program's data objects that a subroutine
    "! the root reaches names; statics: those declared with STATICS in the procedure being lowered. Both live in
    "! the session, not in the procedure (variable_of).
    TYPES BEGIN OF ty_context.
      TYPES file TYPE i.
      TYPES class TYPE string.
      TYPES instance TYPE i.
      TYPES structures TYPE ty_structures.
      TYPES tables TYPE ty_known_tables.
      TYPES methods TYPE ty_names.
      TYPES findings TYPE ty_strings.
      TYPES loops TYPE i.
      TYPES where_row TYPE i.
      TYPES declare TYPE i.
      "! what the next operand is taken as: assign for the source of ASSIGN, reference for that of REF, optional and
      "! optional_reference for that of VALUE and REF with OPTIONAL or DEFAULT, exists for the table of line_exists( ) and
      "! line_index( ) behind other table expressions, "" for its value; key for an operand of
      "! assign in the brackets of a table expression, where VALUE is evaluated by a function of its own; operand for
      "! the work area or the key value of a statement, whose template takes nothing from the field it is moved to, as
      "! that of a key
      TYPES place TYPE string.
      TYPES looped TYPE zabap2g_ir=>ty_ids.
      TYPES loop_keys TYPE ty_loop_keys.
      "! the target a constructor expression is built in, a source, and its text in the program, lower case: BASE and the
      "! operand of CORRESPONDING know it by its name
      TYPES written TYPE i.
      TYPES written_text TYPE string.
      "! the tables VALUE gives the statement being lowered, cleared behind it
      TYPES built TYPE zabap2g_ir=>ty_ids.
      "! the helper fields of LET and the variables of FOR and INIT declared so far in the procedure
      TYPES helpers TYPE ty_helpers.
      TYPES assigning TYPE zabap2g_ir=>ty_ids.
      TYPES escaped TYPE zabap2g_ir=>ty_ids.
      TYPES loop_pointers TYPE ty_loop_pointers.
      TYPES procedure TYPE i.
      TYPES units TYPE ty_units.
      TYPES flow_loops TYPE ty_flow_loops.
      TYPES flow_uses TYPE ty_flow_uses.
      TYPES flow_pointers TYPE ty_flow_pointers.
      TYPES flow_last TYPE i.
      TYPES forms TYPE ty_forms.
      TYPES shared TYPE ty_definition_ids.
      TYPES statics TYPE ty_definition_ids.
    TYPES END OF ty_context.

    "! A global class of the world and its superclass, upper case; super is "" for none.
    TYPES BEGIN OF ty_class.
      TYPES name TYPE string.
      TYPES super TYPE string.
    TYPES END OF ty_class.
    TYPES ty_classes TYPE SORTED TABLE OF ty_class WITH UNIQUE KEY name.

    "! An actual parameter of a call: the formal parameter it is passed to (name, upper case, "" for the one unnamed
    "! actual parameter), its node (a Source, or a Target for CHANGING) and kind, importing or changing.
    TYPES BEGIN OF ty_actual.
      TYPES name TYPE string.
      TYPES node TYPE i.
      TYPES kind TYPE string.
    TYPES END OF ty_actual.
    TYPES ty_actuals TYPE STANDARD TABLE OF ty_actual WITH EMPTY KEY.

    "! An item of a flattened arithmetic expression: an operand (an expression), an operator (op) or a sign (negate
    "! for a minus).
    TYPES BEGIN OF ty_item.
      TYPES kind TYPE string.
      TYPES expression TYPE i.
      TYPES op TYPE string.
      TYPES negate TYPE abap_bool.
    TYPES END OF ty_item.
    TYPES ty_items TYPE STANDARD TABLE OF ty_item WITH EMPTY KEY.

    "! The structure Method of the implementation of that method, upper case, below node however deep; 0 for none.
    CLASS-METHODS find_method
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                name      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! Adds the structure Method of every method implemented below node, however deep, to methods under root: one
    "! walk of the tree for all methods of a source, where find_method walks it for each. The first of a name wins,
    "! as in find_method.
    CLASS-METHODS add_method_nodes
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                root    TYPE i
                node    TYPE i
      CHANGING  methods TYPE ty_method_nodes.

    "! out->write( x ). or out->write( data = x [name = y] ). with literals and variables, in a class root.
    CLASS-METHODS out_write
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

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

    "! A new list with the statements of the Body directly below a node, or none: an empty list.
    CLASS-METHODS body
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! body of a loop, in which EXIT, CONTINUE and CHECK refer to it.
    CLASS-METHODS loop_body
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! IF cond. ... [ELSEIF cond. ...]* [ELSE. ...] ENDIF.
    CLASS-METHODS if_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! CASE operand. WHEN a [OR b ...]. ... [WHEN OTHERS. ...] ENDCASE. In a program outside classes, statements may
    "! stand before the first WHEN, and there may be no WHEN at all.
    CLASS-METHODS case_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The operand id of a CASE or SWITCH, which is evaluated once and compared with every WHEN: what is not computed
    "! ahead of the statement anyway, a call, a function, a template, a row of a table expression or a COND, is moved by
    "! list into a variable of its own; any other operand, and 0, stays as it is.
    CLASS-METHODS operand_once
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                statement     TYPE i
                id            TYPE i
                list          TYPE i
                context       TYPE ty_context
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(new_id) TYPE i.

    "! The operand of CASE: a data object, a structure as a whole too, or a built-in function of one, as in a
    "! comparison, or an arithmetic expression, calculated on its own before the comparisons as a source of kind
    "! result (caseOperand in src/lower_cond.ts); 0 with a finding at the statement when it is not compiled.
    CLASS-METHODS case_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An operand of a comparison of data objects: a literal, a variable, a subfield, sy-index or abs( ), sqrt( ),
    "! strlen( ), numofchar( ), charlen( ) or xstrlen( ) of one (comparand in src/lower_cond.ts); 0 with a finding at
    "! the statement for any other.
    CLASS-METHODS comparand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! CONVERT TEXT text INTO SORTABLE CODE hex (kind convert_text): value the
    "! operand text, of type c or string, variable hex, of type x or xstring, also declared inline.
    CLASS-METHODS convert_text_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! SET COUNTRY with a character-like operand.
    CLASS-METHODS set_country_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! TRANSLATE target TO UPPER CASE or TO LOWER CASE of a variable, a component or a subfield of type c, n, d, t or
    "! string, and TRANSLATE ... USING as
    "! characters_statement.
    CLASS-METHODS translate_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! CONDENSE, SHIFT, OVERLAY and TRANSLATE ... USING:
    "! the data object a variable, a component or a subfield of type c, n, d, t or string, for SHIFT ... IN BYTE MODE of
    "! type x or xstring; the other operands character-like, byte-like in byte mode, the number of places of SHIFT ...
    "! BY elementary or a calculation of type i. The operands are lowered in the order written.
    CLASS-METHODS characters_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! SET BIT pos OF byte_string [TO val] and GET BIT pos OF byte_string INTO val:
    "! byte_string a variable, a component or a subfield of type x or xstring; pos and the val of SET BIT a literal, a
    "! constant, a data object or a subfield of an elementary type, a calculation of type i or a function; the val of
    "! GET BIT a variable, a component or a subfield of an elementary type, or DATA( ), of type i. Other operands are not
    "! compiled yet.
    CLASS-METHODS bit_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! DESCRIBE FIELD dobj with TYPE, COMPONENTS, LENGTH ... IN BYTE MODE or IN CHARACTER MODE and DECIMALS:
    "! dobj a literal, a constant, a data object or a subfield of an elementary type, a
    "! structure, a group, a table or a data reference, which IN CHARACTER MODE takes only where it is a flat
    "! character-like structure; the targets variables, components, subfields or inline declarations of an elementary
    "! type. The other additions and DESCRIBE TABLE, DISTANCE and LIST are not compiled yet.
    CLASS-METHODS describe_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! DESCRIBE TABLE itab [KIND k] [LINES l] [OCCURS o]: KIND and OCCURS
    "! as moves of their literals, known at build time, LINES as lines( itab ), then a statement describe_table of the
    "! table, which sets sy-tfill and sy-tleng.
    CLASS-METHODS describe_table_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The INITIAL SIZE of the table the token declares, which the dump does not carry (docs/dump_format.md): read
    "! from its declaration, DATA or TYPES, up to its period, and where that names a type, from the TYPES declaration
    "! of that name in the same file, and so on; 0 where none is given.
    CLASS-METHODS initial_size
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                token       TYPE i
      RETURNING VALUE(size) TYPE i.

    "! The data object node of DESCRIBE FIELD where it is sy-tabix, sy-datum, sy-uzeit, sy-langu or sy-mandt, which are
    "! not compiled as operands: a source of kind system_field with the field's type, which
    "! DESCRIBE FIELD needs alone, its value never read. Of any other node a source of no kind.
    CLASS-METHODS described_system_field
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                node         TYPE i
      RETURNING VALUE(field) TYPE zabap2g_ir=>ty_source.

    "! CONCATENATE dobj1 dobj2 ... INTO result and SPLIT dobj AT sep INTO result1 result2 ...,
    "! in character and in byte mode: the operands, the separator and the results character-like,
    "! c, n, d, t or string, in byte mode x or xstring; each result a variable, a component, a subfield or DATA( ), of
    "! type string, in byte mode xstring. The operands are lowered in the order written. CONCATENATE LINES OF itab has
    "! two arguments instead of the operands: the table and the row the emitter binds to each of its rows (text_row).
    CLASS-METHODS joining_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! FIND [FIRST OCCURRENCE|ALL OCCURRENCES OF] [SUBSTRING] sub IN [SECTION [OFFSET off] [LENGTH len] OF] dobj with
    "! MATCH COUNT, MATCH OFFSET and MATCH LENGTH, REPLACE likewise ... WITH new with REPLACEMENT COUNT, OFFSET and LENGTH,
    "! and REPLACE SECTION [OFFSET off] [LENGTH len] OF dobj WITH new, in
    "! character and in byte mode, with IGNORING CASE: statements of kind find, replace and replace_section. sub, new and
    "! dobj are character-like, c, n, d, t or string, in byte mode x or xstring; the dobj of REPLACE is a variable, a
    "! component or a subfield; off, len and the results are elementary, off and len also a calculation, of type i, the
    "! results also DATA( ), of type i. The operands are lowered in the order written.
    "! FIND and REPLACE … IN TABLE itab [FROM lin1 [OFFSET off1]] [TO lin2 [OFFSET off2]],
    "! option table: the table, a standard table without secondary keys, and its
    "! row as text_row gives it (argument row); lin1, off1, lin2 and off2 (from, from_off, to, to_off) as off and len,
    "! MATCH LINE and REPLACEMENT LINE (line) as the other results. RESULTS, in a table or a data object (results): a
    "! structure gives the components line, offset, length and, of FIND, submatches as arguments res_line, res_offset,
    "! res_length, res_sub, a table a new variable of its row (res_row) and the same components of it (row_line,
    "! row_offset, row_length).
    "! REGEX, PCRE, SUBMATCHES and the obsolete forms are not compiled.
    CLASS-METHODS search_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The arguments RESULTS id gives the statement whose arguments start at first (search_statement): of a structure
    "! its components line, offset, length and submatches, of a table a new variable of its row and the components
    "! line, offset and length of that. False where id is neither, or its components are not those of MATCH_RESULT, of
    "! REPL_RESULT with replace (line, offset and length, no submatches).
    CLASS-METHODS results_arguments
      IMPORTING id        TYPE i
                first     TYPE i
                replace   TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The dataset statements of the subset: OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8
    "! WITH UNIX LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name, with
    "! name and s of type string and s of READ DATASET a variable.
    CLASS-METHODS dataset_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! SPLIT dobj AT sep INTO TABLE itab [IN {CHARACTER|BYTE} MODE]: a
    "! statement split with the option table, dobj its value and sep its target as with SPLIT into fields, itab its
    "! variable, a table or DATA( ) or FINAL( ), and the row of itab (text_row) its argument; SPLIT into fields as
    "! joining_statement.
    CLASS-METHODS split_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! target = concat_lines_of( [table =] itab [sep = sep] ), the source at node:
    "! a statement concat_lines into target where it is a variable of type string, else into a new variable of
    "! type string followed by a move of it into target; its arguments itab, the row of itab (text_row) and sep where
    "! given, a character-like operand. False where the source is no call of concat_lines_of( ); true where it is,
    "! also when it is refused with a finding.
    CLASS-METHODS concat_lines
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                statement     TYPE i
                node          TYPE i
                target        TYPE i
                list          TYPE i
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
                context       TYPE ty_context
      RETURNING VALUE(called) TYPE abap_bool.

    "! An operand of type string of a Source node; 0 with a finding at the statement for any other.
    CLASS-METHODS string_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A StringTemplate node as a source of type string: its literal parts decoded and its embedded expressions as
    "! parts, those with format options as sources of kind embedded. 0 with a finding at the
    "! statement where a part is not compiled.
    CLASS-METHODS template
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An arithmetic expression or a numeric function as an embedded expression, |{ a + 1 }|: a source of kind
    "! embedded without options, its expression calculated in the calculation type of its operands.
    "! 0 with the findings at the statement when a part is not
    "! compiled.
    CLASS-METHODS calculated_part
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The embedded expression of the StringTemplateFormatting node formatting with the operand part, a row of the
    "! sources: a source of kind embedded with the options in the order in which they are written. 0 with a finding
    "! at the statement where a value is not compiled.
    CLASS-METHODS formatted
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                formatting TYPE i
                part       TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! The number a keyword of a format option stands for, as the constants of CL_ABAP_FORMAT number them;
    "! empty for a keyword the option does not take. option in lower case, keyword upper.
    CLASS-METHODS keyword_number
      IMPORTING option        TYPE string
                keyword       TYPE string
      RETURNING VALUE(number) TYPE string.

    "! Whether the Source node is a string template of one embedded data object and nothing else: no literal part, no
    "! second expression, the expression a field, a literal, a constant, a system field or a component. Its result
    "! takes the length of the c, d or t field it is assigned to (ALPHA).
    CLASS-METHODS is_single_data_object
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
      RETURNING VALUE(yes) TYPE abap_bool.

    "! Gives the lowered template value of a Source node the length of the c, d or t field it is converted to, where it
    "! is one data object and nothing else (ALPHA). An n field does not count: the move into it keeps the last digits
    "! of the text.
    CLASS-METHODS take_target_length
      IMPORTING dump   TYPE zabap2g_dump=>ty_dump
                node   TYPE i
                value  TYPE i
                type   TYPE string
                length TYPE i
      CHANGING  ir     TYPE zabap2g_ir=>ty_ir.

    "! The && of a Source node that joins an operand to the rest of a chain, 0 when it is no chain: abaplint gives
    "! the Source three children, the operand, && and the Source of the rest, or, for boolc( ) and xsdbool( ), six:
    "! the name, the parenthesis, the condition, the closing parenthesis, && and the Source of the rest.
    CLASS-METHODS chain_operator
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                node            TYPE i
      RETURNING VALUE(operator) TYPE i.

    "! A Source node of operands joined by &&, a && b && ..., as a source of type string; abaplint nests the chain to
    "! the right, each Source holding an operand, && and the Source of the rest (chain_operator). 0 with a finding at
    "! the statement where an operand is not compiled.
    CLASS-METHODS string_chain
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The source of target &&= source, the template target && source, of the row target of the sources and the
    "! Source node source_node; 0 with a finding at the statement where an operand is not compiled. target_node: the
    "! Target node, for the findings.
    CLASS-METHODS append_text
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                target_node TYPE i
                target      TYPE i
                source_node TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context
      RETURNING VALUE(id)   TYPE i.

    "! An operand of && before the operator, a Constant, a FieldChain, a StringTemplate or a MethodCallChain node, the
    "! last a string function or a call of a static method; 0 with a finding at the statement for any other.
    CLASS-METHODS chain_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Whether the row part of the sources may be a part of a template: an elementary literal, variable, component,
    "! attribute, system field, subfield, string function or call of a method with an elementary RETURNING value, or a
    "! template; with a finding at the statement where it is not. node: the operand, for the finding.
    CLASS-METHODS is_template_part
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                node        TYPE i
                part        TYPE i
                ir          TYPE zabap2g_ir=>ty_ir
      CHANGING  context     TYPE ty_context
      RETURNING VALUE(fits) TYPE abap_bool.

    "! Adds the row part of the sources to a template being built: parts, the parts so far, and pending, the text of
    "! the literal parts after them. A text literal adds its text to pending, a c literal without its trailing
    "! blanks, and a template its parts; any other part comes after pending, which becomes a literal part of its own
    "! first.
    CLASS-METHODS add_part
      IMPORTING part    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                parts   TYPE zabap2g_ir=>ty_ids
                pending TYPE string.

    "! The source of a template built by add_part: a literal of type string where every part is literal, the part
    "! itself where it is the only one and of type string, a source of kind template otherwise.
    CLASS-METHODS finish_template
      IMPORTING parts     TYPE zabap2g_ir=>ty_ids
                pending   TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The characters a literal part of a template stands for: the text of its token without the delimiters at both
    "! ends (| or } before it, | or { after it), with \|, \{, \}, \\, \n, \r and \t decoded. The syntax check has
    "! refused any other backslash.
    CLASS-METHODS template_text
      IMPORTING raw         TYPE string
      RETURNING VALUE(text) TYPE string.

    "! The row of the table of CONCATENATE LINES OF, SPLIT ... INTO TABLE or concat_lines_of( ), table a source of type
    "! table: a new variable %rows<n> of the row type, which the emitter binds
    "! to each row, as the operand the statement takes, a flat character-like structure as its character_view. The row
    "! is c, n, d, t, string or a flat character-like structure, in byte mode x or xstring; SPLIT (split) takes a
    "! standard table without secondary keys, the others an index table. 0 with a finding at the statement otherwise.
    CLASS-METHODS text_row
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                table     TYPE i
                byte      TYPE abap_bool
                split     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The table id, a row of the sources, by the key that node names (USING KEY, WITH [TABLE] KEY, KEY): id itself for
    "! primary_key, else a row of its own whose table type is that of the key (zabap2g_ir=>ty_table); 0 with a finding
    "! at the statement for a key that is named dynamically or not found.
    CLASS-METHODS by_key
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                statement     TYPE i
                id            TYPE i
                node          TYPE i
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
                context       TYPE ty_context
      RETURNING VALUE(result) TYPE i.

    "! The components of a key of the table type type, separated by blanks, name "" for the primary key or the name of a
    "! secondary one; table the row of the table type in the IR. Not ok for a key that is not compiled: a component
    "! that is a table, a reference or a structure with a table, or a hashed key of type f.
    CLASS-METHODS key_paths
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                ir        TYPE zabap2g_ir=>ty_ir
                type      TYPE i
                name      TYPE string
                table     TYPE i
                access    TYPE string
      CHANGING  keys      TYPE string
      RETURNING VALUE(ok) TYPE abap_bool.

    "! In a program with secondary keys a write through a field symbol or a data reference tells the indexes of the
    "! table: a statement written behind the one whose sources start at from, per place
    "! it wrote into.
    CLASS-METHODS written_statements
      IMPORTING list TYPE i
                from TYPE i
      CHANGING  ir   TYPE zabap2g_ir=>ty_ir.

    "! LOOP AT itab { INTO wa | TRANSPORTING NO FIELDS } [FROM idx1] [TO idx2] [STEP n] [WHERE cond]. ... ENDLOOP.,
    "! the additions in any order. FROM and STEP are evaluated once as the
    "! loop starts, TO before every pass, converted to i each time where it has another type; the operands of the
    "! condition that are not components of the row are evaluated once as the loop starts, after FROM and STEP, into
    "! variables of their types.
    CLASS-METHODS loop_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The loop over groups node, whose statement is loop_node with the GROUP BY group_node:
    "! rows is the statement that reads its rows, a loop or members, without a body; parts is what
    "! stands behind GROUP BY. With node 0 it is a FOR GROUPS in the statement loop_node: group is the variable of the group,
    "! 0 for none, body is given the list that runs for each group, and the loop stays in context as in iterations. ok is
    "! not set, with a finding, where it is not compiled.
    CLASS-METHODS group_by
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
                loop_node  TYPE i
                parts      TYPE zabap2g_ir=>ty_ids
                group      TYPE i
                list       TYPE i
                rows       TYPE zabap2g_ir=>ty_statement
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
                body       TYPE i
      RETURNING VALUE(ok)  TYPE abap_bool.

    "! An operand of the key of GROUP BY: value has its type, which is the one DATA( ) gives it, and moving is the
    "! statement that moves it into a variable of that type, without the variable. ok is not set, with a finding,
    "! where it is not compiled.
    CLASS-METHODS group_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                value     TYPE zabap2g_ir=>ty_source
                moving    TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The type that DATA( ) takes from the calculation expression, whose expressions are those from row first on.
    CLASS-METHODS calculation_type
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                expression   TYPE i
                first        TYPE i
      RETURNING VALUE(value) TYPE zabap2g_ir=>ty_source.

    "! Appends the moves of the key of a group into its target to the list moves; message says why they are not
    "! compiled, otherwise it is empty. built: the key is a structure built in place; inline: the target is declared
    "! in place, with the type of the key.
    CLASS-METHODS group_moves
      IMPORTING key            TYPE i
                target         TYPE i
                built          TYPE abap_bool
                inline         TYPE abap_bool
                moves          TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! Why the move of a key, or of a component of one, into a target of another type is not compiled, "" where it is.
    CLASS-METHODS group_move
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                key            TYPE zabap2g_ir=>ty_source
                target         TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(message) TYPE string.

    "! Whether the sources a and b have the same type, structures compatible ones.
    CLASS-METHODS same_type
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE zabap2g_ir=>ty_source
                b           TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(same) TYPE abap_bool.

    "! Whether the structures a and b have components of the same names in the same order.
    CLASS-METHODS same_names
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      RETURNING VALUE(same) TYPE abap_bool.

    "! Appends a statement that makes the target of a loop, 0 for none, initial to the list: a variable cleared, a field
    "! symbol that is assigned by the loop unassigned.
    CLASS-METHODS release_target
      IMPORTING target   TYPE i
                assigned TYPE abap_bool
                list     TYPE i
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir.

    "! Whether a loop over groups around the statement being lowered binds the source, a field symbol or a reference
    "! variable, to the key of its group.
    CLASS-METHODS bound_to_group
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                source       TYPE i
                context      TYPE ty_context
      RETURNING VALUE(bound) TYPE abap_bool.

    "! Behind a statement that changes the source: the end of the program where a loop around it binds the source to
    "! the key of its group. options: those of the statement group_changed.
    CLASS-METHODS group_change
      IMPORTING source  TYPE i
                options TYPE string
                list    TYPE i
                context TYPE ty_context
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir.

    "! AT FIRST, AT LAST, AT NEW comp or AT END OF comp. ... ENDAT. in a LOOP AT.
    CLASS-METHODS at_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! SUM.
    CLASS-METHODS sum_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Sets the control level of the innermost LOOP AT around the statement being lowered, 0 for one that is not known.
    CLASS-METHODS set_level
      IMPORTING level   TYPE i
      CHANGING  context TYPE ty_context.

    "! The condition id of WHERE, whose operands that do not depend on the row (the variable row) each take
    "! a new variable of its type, declared in list, moved into it by a move in the list moves (created where it is
    "! 0) and named by the condition from then on. MODIFY and DELETE keep the operands that do not change while they
    "! run (operand_origin). A subfield and an arithmetic expression keep their place in the condition: a statement
    "! take in moves computes them once. The order: the
    "! subfields of data objects first, then everything else from left to right.
    CLASS-METHODS freeze_condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                id        TYPE i
                row       TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                moves     TYPE i.

    "! One pass of freeze_condition over the condition id: subfields, the subfields of data objects; values, the other
    "! operands.
    CLASS-METHODS freeze_operands
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                id        TYPE i
                row       TYPE i
                list      TYPE i
                pass      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                moves     TYPE i.

    "! freeze_operands for the arithmetic expression id, an operand of the comparison condition, or 0 for a part of one:
    "! an operand that does not depend on the row is taken as a whole, behind the operands in it that could raise an
    "! exception on their own (the pass once).
    CLASS-METHODS freeze_expression
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                id        TYPE i
                condition TYPE i
                row       TYPE i
                list      TYPE i
                pass      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                moves     TYPE i.

    "! freeze_operands for one operand: the operand itself where it is a literal, a subfield, depends on the row or is
    "! not of this pass, otherwise the new variable. In the pass once the value is used right behind, so that only a
    "! table expression and a computed operand take a variable.
    CLASS-METHODS freeze_source
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                statement     TYPE i
                id            TYPE i
                row           TYPE i
                list          TYPE i
                pass          TYPE string
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
                moves         TYPE i
      RETURNING VALUE(new_id) TYPE i.

    "! Where the operand id of WHERE has its value from: fixed, a literal, a system field or a variable of its own, or
    "! a part of one, which MODIFY and DELETE do not change; pointed, what a field symbol, a reference or a parameter
    "! passed by reference names, which may be a row they change; searched, the row of a table expression; computed,
    "! anything else.
    CLASS-METHODS operand_origin
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                id            TYPE i
      RETURNING VALUE(origin) TYPE string.

    "! Whether the source id is the variable row or is built from it: a component, a subfield, a function, a call or
    "! a calculation of it, at any depth.
    CLASS-METHODS row_dependent
      IMPORTING ir               TYPE zabap2g_ir=>ty_ir
                id               TYPE i
                row              TYPE i
      RETURNING VALUE(dependent) TYPE abap_bool.

    "! row_dependent for an arithmetic expression.
    CLASS-METHODS expression_dependent
      IMPORTING ir               TYPE zabap2g_ir=>ty_ir
                id               TYPE i
                row              TYPE i
      RETURNING VALUE(dependent) TYPE abap_bool.

    "! row_dependent for a condition.
    CLASS-METHODS condition_dependent
      IMPORTING ir               TYPE zabap2g_ir=>ty_ir
                id               TYPE i
                row              TYPE i
      RETURNING VALUE(dependent) TYPE abap_bool.

    "! READ TABLE itab result { INDEX idx | FROM wa | WITH TABLE KEY ... | WITH KEY ... [BINARY SEARCH] }, result INTO
    "! wa [COMPARING ...] [TRANSPORTING ...] or TRANSPORTING NO FIELDS (kind read). The operands of a key are moved into the components of a key row, a variable of the row type:
    "! an arithmetic expression or a function before the statement, any other operand in the body, which runs only
    "! where the table has rows.
    CLASS-METHODS read_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! line_exists( itab[ ... ] ) or line_index( itab[ ... ] ), the MethodCallChain node calling the function name:
    "! a source of kind table_function, value the name, of type
    "! bool for line_exists( ) and i for line_index( ). target is a list of its own that runs each time the function
    "! is evaluated: the arithmetic operands of the key, calculated also for an empty table, and a statement read with
    "! the option function, which searches the row as READ TABLE ... TRANSPORTING NO FIELDS does, by a line number
    "! (INDEX) or a free key (also with KEY primary_key and TABLE KEY primary_key, which inside these functions name
    "! the key of a free key), and sets no system field. In a chain the read is that of the last row; those in front of
    "! it are rows of table_line in the mode optional. The key row and a line
    "! number of another type than i are declared in context-declare, once for the procedure. 0 with the findings at
    "! the statement when it is not compiled.
    CLASS-METHODS table_function
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                name      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row that the brackets of a table expression specify, node the TableExpression, set in read, a read of the
    "! table at row table of the tables, by read_row: a line number, or a free key, also with KEY primary_key and TABLE
    "! KEY primary_key. what: the beginning of its findings at statement. False when it is not compiled.
    CLASS-METHODS bracket_row
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                what      TYPE string
                list      TYPE i
                declare   TYPE i
                table     TYPE i
      CHANGING  read      TYPE zabap2g_ir=>ty_statement
                ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The row of a table expression that is read, base the source of the table and
    "! node the TableExpression behind it: a variable named %line<n> of the row type, whose target is the list that
    "! searches it. A component of it, a dereference and a further table expression go on from it as from any variable.
    "! mode: line; assign for a row of the chain behind ASSIGN, whose search sets sy-subrc and sy-tabix and raises
    "! nothing; optional for one of VALUE or REF with OPTIONAL or DEFAULT, or in front of the last one of line_exists( )
    "! or line_index( ), whose search gives the row or none.
    CLASS-METHODS table_line
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                base      TYPE i
                node      TYPE i
                mode      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row line, a source of table_line in the mode optional, where it exists: the variable %hit<n>, which points
    "! at it in the list body of line_value.
    CLASS-METHODS line_found
      IMPORTING line      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The last source, from the source from on, that is the row of line_value: %hit<n> or <%line<n>>; 0 without one.
    CLASS-METHODS found_row
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                from      TYPE i
      RETURNING VALUE(id) TYPE i.

    "! Whether node is a constructor expression alone whose value statements build (is_built).
    CLASS-METHODS is_value
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                node         TYPE i
      RETURNING VALUE(value) TYPE abap_bool.

    "! Whether the constructor expression that the children of a Source hold from index on (is_constructor) is built by
    "! statements: VALUE, CORRESPONDING, COND, SWITCH, REDUCE, FILTER, and CONV and EXACT with LET or of a structure or
    "! a table.
    CLASS-METHODS is_built
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                children     TYPE zabap2g_ir=>ty_ids
                index        TYPE i
      RETURNING VALUE(built) TYPE abap_bool.

    "! The operand of CONV #( ... ), the Source node alone, without LET; 0 for any other.
    CLASS-METHODS converted_operand
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                node           TYPE i
      RETURNING VALUE(operand) TYPE i.

    "! The node in the parentheses of VALUE type( ... ), whose keyword is the child index; 0 for VALUE type( ).
    CLASS-METHODS value_body
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                children    TYPE zabap2g_ir=>ty_ids
                index       TYPE i
      RETURNING VALUE(body) TYPE i.

    "! Whether body, what stands in the parentheses of VALUE, gives components, rows or nothing,
    "! not a table expression (value_into). The bodies of COND, SWITCH and CONV with LET
    "! do too.
    CLASS-METHODS is_construction
      IMPORTING dump                TYPE zabap2g_dump=>ty_dump
                body                TYPE i
      RETURNING VALUE(construction) TYPE abap_bool.

    "! The type in the dump of the data object or the type that the first token of node names, 0 for none.
    CLASS-METHODS declared_type
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(type) TYPE i.

    "! The type in the dump, which tells types by their names, of a Target that is a whole data object: a variable, a
    "! field symbol, a dereference or the row of a table expression. 0 for a component and any other target.
    CLASS-METHODS target_type
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(type) TYPE i.

    "! VALUE type( ... ) of components and rows, the Source node, assigned to the source target, whose Target is
    "! target_node, 0 for none, or which the statement declares (inline): built in the target or aside.
    CLASS-METHODS value_assignment
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                node        TYPE i
                target      TYPE i
                target_node TYPE i
                inline      TYPE abap_bool
                list        TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context.

    "! The check of a target written through a field symbol, a reference or a table expression, before anything is
    "! evaluated.
    CLASS-METHODS target_place
      IMPORTING target TYPE i
                list   TYPE i
      CHANGING  ir     TYPE zabap2g_ir=>ty_ir.

    "! The search of the row of a target itab[ ... ], before anything is evaluated; the check of its key comes with the
    "! write, behind the conditions of COND and the helper fields of LET.
    CLASS-METHODS target_row
      IMPORTING target TYPE i
                list   TYPE i
      CHANGING  ir     TYPE zabap2g_ir=>ty_ir.

    "! The helper fields of LET, the Let node, declared and assigned in list; the same for
    "! the variables of INIT, the ReduceBody node, and the variable of a FOR with a condition, the For node.
    CLASS-METHODS helper_fields
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The variable that LET, FOR or INIT declares by the name at name_node, with the type of its first declaration in the
    "! procedure; 0 with a finding.
    CLASS-METHODS helper_variable
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                name_node TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The field symbol variable pointed at the row or the component of the table expression node, whose row has to exist.
    CLASS-METHODS point_symbol
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                variable  TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The iterations FOR, the For nodes, put into list, each into the body of the one
    "! before it: id is the list that runs once for each pass of the last one, 0 with a finding. The loops stay in context
    "! (looped, loop_keys) for what the caller puts into this list, which restores them.
    CLASS-METHODS iterations
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                nodes     TYPE zabap2g_ir=>ty_ids
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! FOR i = start [THEN expr] UNTIL | WHILE cond: its statement iterate in list; id is the body.
    CLASS-METHODS iteration_while
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! FOR ... IN itab, IN GROUP g and FOR GROUPS: a loop, members or group_loop with the option iteration in list; id is
    "! the body.
    CLASS-METHODS iteration_over
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The table behind IN of a FOR, evaluated once by list: a data object, or a variable for a constructor expression or a
    "! method call.
    CLASS-METHODS iterated_table
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The table and the members of the grouping, and of those around it, made variables of the procedure (ty_grouping,
    "! shared).
    CLASS-METHODS share_group
      IMPORTING grouping TYPE i
                context  TYPE ty_context
      CHANGING  ir       TYPE zabap2g_ir=>ty_ir.

    "! What stands in the parentheses of REDUCE: the variables of INIT, the iterations with the assignments of NEXT, and the
    "! first variable moved to the source target behind them.
    CLASS-METHODS reduce
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The assignments behind NEXT, the ReduceNext node, put into list.
    CLASS-METHODS reduce_next
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! What stands in the parentheses of COND, SWITCH, CONV or EXACT with LET, assigned to the source target: the helper
    "! fields, then an if or a case whose branches assign their results to the target, or clear it without one.
    "! type and whole as in construct.
    CLASS-METHODS choose
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                type      TYPE i
                whole     TYPE abap_bool
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! A result of COND or SWITCH, the Source node, assigned to the source target as by target = result.
    CLASS-METHODS chosen_result
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                target    TYPE i
                type      TYPE i
                whole     TYPE abap_bool
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The comparisons of the source operand with the values of one WHEN, Source nodes, of CASE or SWITCH: the first of
    "! their chain, 0 for none.
    CLASS-METHODS when_condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                operand   TYPE i
                values    TYPE zabap2g_ir=>ty_ids
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A variable %new<n> of the type of the VALUE node, built by statements in list; 0 with the findings. like has the
    "! type # stands for where the dump has none for the position, no type elsewhere.
    CLASS-METHODS new_value
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                like      TYPE zabap2g_ir=>ty_source
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Appends to list the move of the source value into the source target, as by =. Why it is not compiled, empty when
    "! it is.
    CLASS-METHODS value_move
      IMPORTING target         TYPE i
                value          TYPE i
                list           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! Builds the value of body, what stands in the parentheses of VALUE, in the source target: the helper fields, the
    "! start value, then the components or the rows; by choose for COND and SWITCH. type is the type of the value in
    "! the dump; whole: the target is a whole data object of that type, so that a VALUE of it as a result of COND is
    "! built there too.
    CLASS-METHODS construct
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                type      TYPE i
                whole     TYPE abap_bool
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! A FieldAssignment of VALUE, comp = value, into the component of the structure target.
    CLASS-METHODS construct_component
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The rows of VALUE of a table, among the children nodes of its body, inserted into the table target.
    CLASS-METHODS construct_rows
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                nodes     TYPE zabap2g_ir=>ty_ids
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! ( LINES OF itab ... ) of VALUE of a table, the ValueBodyLines node, inserted into the table target.
    CLASS-METHODS construct_lines
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! table_operand of a statement, which takes the operand once: VALUE is built ahead of the statement and cleared
    "! behind it (context-built), COND and SWITCH not cleared, as a field symbol may still point into what they gave.
    CLASS-METHODS built_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The type of VALUE type( ... ), as the dump gives it at the token of the type, as a variable without a name;
    "! without a kind where it is not compiled. type_node is the TypeNameOrInfer.
    CLASS-METHODS value_type
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                type_node     TYPE i
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
                context       TYPE ty_context
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! Whether VALUE type( ... ) has the type of the source target, so that it is assigned to it directly.
    CLASS-METHODS is_value_of
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
                target      TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context
      RETURNING VALUE(same) TYPE abap_bool.

    "! VALUE type( itab[ ... ] [OPTIONAL|DEFAULT def] ) assigned to target, a source of its type;
    "! body is what stands in the parentheses.
    CLASS-METHODS value_into
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! VALUE type( itab[ ... ] ... ) as an operand, from the children of a Source from index on: a variable named
    "! %value<n>, whose target is the list that evaluates it each time it is read, and whose component is the first of
    "! the sources of that list. whole for a position that takes a structure or a table. 0 with the findings.
    CLASS-METHODS value_source
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                children  TYPE zabap2g_ir=>ty_ids
                index     TYPE i
                whole     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! value_source of a node for which is_value holds, in a position that takes a structure or a table.
    CLASS-METHODS whole_value
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row line, a source of table_line, as a target: the field symbol <%line<n>>, which the statement points at
    "! the row before it evaluates its source.
    CLASS-METHODS line_target
      IMPORTING line      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The source value of ASSIGN and REF: where it is the row of a table expression or a component of it (a source of
    "! line_target), the table type is marked as pointed. Behind a dereference it lies outside the table.
    CLASS-METHODS line_pointed
      IMPORTING value TYPE i
      CHANGING  ir    TYPE zabap2g_ir=>ty_ir.

    "! A method called by the source of a statement may move the rows that its target, a table expression, points into:
    "! their table types are marked as pointed. from is the first source of the statement.
    CLASS-METHODS line_target_slots
      IMPORTING from TYPE i
      CHANGING  ir   TYPE zabap2g_ir=>ty_ir.

    "! Whether the source name is the row of a table expression or a part of it, with whole only the row itself.
    CLASS-METHODS is_table_line
      IMPORTING name        TYPE string
                whole       TYPE abap_bool
      RETURNING VALUE(line) TYPE abap_bool.

    "! The row of READ TABLE and of the table functions, set in statement, a read of the table at row table of the
    "! tables: INDEX index_node (option index), FROM from_node (option from) or the key of key_names and key_nodes, the
    "! components as written and their operands (option key for table_key, free otherwise, binary for binary). The
    "! declarations go to declare, the calculations that run also for an empty table to list, the conversions that run
    "! only where the table has rows to the list body. False with the findings at node when it is not compiled.
    CLASS-METHODS read_row
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
                list       TYPE i
                declare    TYPE i
                table      TYPE i
                index_node TYPE i
                from_node  TYPE i
                key_names  TYPE ty_strings
                key_nodes  TYPE zabap2g_ir=>ty_ids
                table_key  TYPE abap_bool
                binary     TYPE abap_bool
      CHANGING  statement  TYPE zabap2g_ir=>ty_statement
                ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(ok)  TYPE abap_bool.

    "! The operands of a row are converted only where the table has rows, but a table expression among them raises
    "! CX_SY_ITAB_LINE_NOT_FOUND for an empty table too: a statement line_check in list for each row of a table
    "! expression among the sources from row from on.
    CLASS-METHODS line_checks
      IMPORTING list TYPE i
                from TYPE i
      CHANGING  ir   TYPE zabap2g_ir=>ty_ir.

    "! The part of the variable base, a row of the sources of a structured or elementary type, that the component path
    "! of READ TABLE names (table_line the whole of it, a component, a-b one of a nested structure), with the subfield
    "! +off(len) where offset or length is not empty, as a row of the sources; 0 where the path names nothing.
    CLASS-METHODS path_source
      IMPORTING base      TYPE i
                path      TYPE string
                offset    TYPE string
                length    TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! A component of READ TABLE as written, comp, a-b, table_line or comp+off(len), split into its path, lower case,
    "! and the offset and length of its subfield, empty where not given.
    CLASS-METHODS split_component
      IMPORTING text   TYPE string
      CHANGING  path   TYPE string
                offset TYPE string
                length TYPE string.

    "! MODIFY itab (kind modify): FROM wa INDEX idx [TRANSPORTING ...], TABLE
    "! itab FROM wa [TRANSPORTING ...] and FROM wa TRANSPORTING ... WHERE cond, and the short form FROM wa
    "! [TRANSPORTING ...], which works on the current row of the innermost LOOP over the table (option current).
    CLASS-METHODS modify_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! DELETE (kind delete): itab INDEX idx, TABLE itab FROM wa or WITH TABLE
    "! KEY ..., itab [FROM idx1] [TO idx2] [STEP n] [WHERE cond] and ADJACENT DUPLICATES FROM itab [COMPARING ...]. The
    "! short form DELETE itab, which belongs to a LOOP, is not compiled yet.
    CLASS-METHODS delete_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! SORT itab [STABLE] [ASCENDING|DESCENDING] [AS TEXT] [BY comp [ASCENDING|DESCENDING] [AS TEXT] ...] (kind sort): option descending for DESCENDING behind the
    "! table, option text for AS TEXT behind it, an argument per component of BY, of kind "ascending path" or
    "! "descending path", "... path offset length" for a subfield, the direction ascending_text or descending_text where
    "! AS TEXT applies to the component; without BY the table is sorted by its primary key. The dynamic forms are not
    "! compiled.
    CLASS-METHODS sort_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! FIELD-SYMBOLS <fs> TYPE type: the field symbol, unassigned, declared as a variable of the procedure by a data
    "! statement appended to list.
    CLASS-METHODS field_symbol_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! ASSIGN dobj TO <fs> in its static form, <fs> also FIELD-SYMBOL(<fs>), ASSIGN dref->* TO <fs> [ELSE UNASSIGN],
    "! and UNASSIGN <fs>: an assign statement appended to list. CASTING, RANGE and the other dynamic forms are not
    "! compiled.
    CLASS-METHODS assign_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! GET REFERENCE OF dobj INTO dref: an assign statement appended to list.
    CLASS-METHODS get_reference_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! variable = source of the data reference variable, the move of statement: source REF #( dobj ), an assign
    "! statement, or another data reference, a move, appended to list.
    CLASS-METHODS reference_move
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                variable  TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The field symbol of an FSTarget or a TargetFieldSymbol node; FIELD-SYMBOL(<fs>) declared by a data statement
    "! appended to list. 0 with a finding at the statement where it is not compiled.
    CLASS-METHODS field_symbol_target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The children of a FieldChain node: of dref->*, which abaplint parses as a FieldChain followed by a Dereference,
    "! with the Dereference.
    CLASS-METHODS chain_parts
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                chain           TYPE i
      RETURNING VALUE(children) TYPE zabap2g_ir=>ty_ids.

    "! The children of an operand node, a Source: dref->*, which abaplint parses as a FieldChain followed by a
    "! Dereference, as the FieldChain alone (field_chain takes the Dereference with it).
    CLASS-METHODS operand_children
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                node            TYPE i
      RETURNING VALUE(children) TYPE zabap2g_ir=>ty_ids.

    "! Whether the token names a data reference, a data object of type dref.
    CLASS-METHODS is_data_reference
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                token         TYPE i
      RETURNING VALUE(is)     TYPE abap_bool.

    "! Whether name is that of a field symbol, <name>.
    CLASS-METHODS is_field_symbol
      IMPORTING name          TYPE string
      RETURNING VALUE(symbol) TYPE abap_bool.

    "! A line number of MODIFY or DELETE, a Source node, converted to i before anything else, in an empty table too: an
    "! arithmetic expression as a calculation of type i, a data object of type i as it is, any other moved into a new
    "! variable of type i, declared in list, by a move in the list conversions (created where it is 0), which the
    "! statement runs first and whose exceptions end the program. 0 with the findings at the statement when it is not
    "! compiled.
    CLASS-METHODS position_operand
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                node        TYPE i
                list        TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context
                conversions TYPE i
      RETURNING VALUE(id)   TYPE i.

    "! The condition of WHERE, a ComponentCond node, on the rows of the table type table (a row of the tables), set in
    "! the statement row: label a new variable of the row type that stands for the row the condition is applied to,
    "! condition the condition, whose components name the components of label.
    "! False with the findings at the statement when it is not compiled.
    CLASS-METHODS where_condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                table     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                row       TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The component of the row of a WHERE condition that a ComponentChainSimple node names, a row of the sources:
    "! the part of the variable context-where_row it names; 0 with a finding at the statement for one that is not
    "! compiled.
    CLASS-METHODS where_component
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The key by which READ TABLE, LOOP AT, MODIFY and DELETE with WHERE search a sorted or hashed table (a row of the
    "! tables), where the condition of statement gives it: the components of an initial part of a sorted key, or of the
    "! whole hashed key, compared by = with operands that do not depend on the row, joined by AND. Sets in statement the
    "! argument of kind "row -", the key row, a new variable declared in list, and one of kind "key path" per component,
    "! whose operands the list moves (created where it is 0) moves into the key row. The rows the search leaves out are
    "! those a search row by row checks without finding them, so nothing in front of these comparisons may raise an
    "! exception (safe_comparisons), and an operand is taken only where every row it equals has the key it gives
    "! (compares_as_key). Without such a key nothing is set.
    CLASS-METHODS where_key
      IMPORTING table     TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
                moves     TYPE i.

    "! Adds the comparisons that the condition id joins by AND to found, from left to right, up to the first that may
    "! raise an exception for a row or that is no comparison of two elementary data objects: there open is cleared.
    CLASS-METHODS safe_comparisons
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  found TYPE zabap2g_ir=>ty_ids
                open  TYPE abap_bool.

    "! Whether every component part of a key that = finds equal to the elementary operand value is also equal to value
    "! moved into part, a move that raises nothing: the same type, or texts of type c and string. The other way round it
    "! may not hold (a text that is cut or loses trailing blanks), so the rows of the key are still checked by the whole
    "! condition. Not for f and decfloat, whose equal values may differ in their representation.
    CLASS-METHODS compares_as_key
      IMPORTING part      TYPE zabap2g_ir=>ty_source
                value     TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The components names of TRANSPORTING or COMPARING, each as written (comp, a-b, table_line or comp+off(len)), as
    "! arguments of the statement row of kind "kind path" or "kind path offset length", their source the work area
    "! source. A component that is a table or holds tables, other than for the kinds ascending and descending of
    "! SORT, and a subfield of a component that is not of type c, n, d or t, are not compiled yet. False with a
    "! finding at the statement for those.
    CLASS-METHODS component_arguments
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                names     TYPE ty_strings
                kind      TYPE string
                table     TYPE i
                source    TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                row       TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The data reference REFERENCE INTO of READ TABLE and LOOP AT, a Target node, as work_target gives it; 0 with a
    "! finding where it is not a typed data reference.
    CLASS-METHODS reference_target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The work area INTO of READ TABLE and LOOP AT, a Target node: the variable DATA(x) declares, of the row type the
    "! dump gives it, with its DATA statement appended to list, or else the target.
    CLASS-METHODS work_target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The work area a Target node names for a row of the table type table (a row of the tables): a variable or a
    "! component of exactly the row type, or a structure of a compatible type; 0 with a finding at the statement for
    "! any other.
    CLASS-METHODS row_target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                table     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! DO [n TIMES]. ... ENDDO.
    CLASS-METHODS do_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! WHILE cond. ... ENDWHILE.
    CLASS-METHODS while_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! TRY. ... [CATCH cx ... . ...]* [CLEANUP. ...] ENDTRY.
    CLASS-METHODS try_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! CATCH cx ... . and its block, appended to the branches that start at first.
    CLASS-METHODS catch_clause
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context
                first   TYPE i.

    "! The global classes a CATCH of name catches: the class and all its subclasses in the world, upper case
    "! (catchClasses in src/lower_block.ts). A finding at the statement when name is not a global class.
    CLASS-METHODS catch_classes
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                name      TYPE string
      CHANGING  context   TYPE ty_context
                classes   TYPE ty_names.

    "! RETURN, EXIT, CONTINUE and CHECK. In a loop, the last three refer to the innermost one. Outside a loop, EXIT
    "! and CHECK leave the processing block, as RETURN does everywhere.
    CLASS-METHODS leave_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! ASSERT condition. without ID, SUBKEY, FIELDS or CONDITION.
    CLASS-METHODS assert_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The condition of a statement, its direct Cond.
    CLASS-METHODS statement_condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A Cond: relational expressions joined by AND, OR and EQUIV, each perhaps with NOT, and parenthesized
    "! conditions (lowerCondition in src/lower_cond.ts). abaplint gives them as one flat list; they bind NOT first,
    "! then AND, OR, EQUIV, each from left to right. 0 when a part is not compiled.
    CLASS-METHODS condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                cond      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A relational expression, perhaps with any number of NOT before it: a comparison with = <> < > <= >=, [NOT]
    "! BETWEEN, a string, byte or bit operator, [NOT] IN a ranges table, IS [NOT] INITIAL, ASSIGNED or BOUND, or a
    "! predicate function.
    CLASS-METHODS compare_expression
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! left IN right, right a ranges table: a condition of kind in. The operand is
    "! taken as the operand of CASE, an arithmetic expression calculated on its own; a variable of the row type of the
    "! table stands for the row its comparisons are made with, its four components taken by their position. 0 with a
    "! finding at the statement when it is not compiled.
    CLASS-METHODS in_condition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! a op b for a row of a ranges table, a the operand of IN and b its low or high, both rows of the sources: a
    "! comparison as with =, or a condition of kind in_fail where a structure and an elementary data object do not
    "! compare (UC_OBJECTS_NOT_COMPARABLE). 0 with a finding at the statement when it is not compiled.
    CLASS-METHODS in_comparison
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                op        TYPE string
                a         TYPE i
                b         TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Whether the sources a and b compare as an operand of IN and a low or high: not where one is a structure and the
    "! other an elementary data object, unless the structure is flat and character-like, or its first fragment is
    "! character-like and the other a c field no longer than it (abap.In, runtime/go/abap/ranges.go).
    CLASS-METHODS in_comparable
      IMPORTING ir                TYPE zabap2g_ir=>ty_ir
                a                 TYPE zabap2g_ir=>ty_source
                b                 TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(comparable) TYPE abap_bool.

    "! left op right: two data objects or functions of data objects, or with an arithmetic expression on either side,
    "! a calculation (lowerComparison in src/lower_cond.ts).
    CLASS-METHODS comparison
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                op        TYPE string
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An operand of a comparison that may be a structure as a whole: a variable or a component, or else what
    "! comparand lowers.
    CLASS-METHODS whole_comparand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The kind of the condition that compares the sources a and b: compare
    "! when neither is a structure; compare_structure for compatible structures, compare_fragments for flat structures
    "! of other types, compare_field for a flat structure and an elementary data object; empty, with a finding at the
    "! statement, for what is not compiled yet: tables, and structures with table components.
    CLASS-METHODS structure_comparison
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      CHANGING  context     TYPE ty_context
      RETURNING VALUE(kind) TYPE string.

    "! left op right with a string, byte or bit operator (CO … NP, BYTE-CO … BYTE-NS, O, Z, M) between two data objects
    "! or functions of data objects; the string and byte operators set sy-fdpos.
    CLASS-METHODS operation
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                op        TYPE string
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! boolc( cond ) or xsdbool( cond ) at node, a Source of the name (BOOLC or XSDBOOL), the parenthesis and the
    "! condition, as a source of kind truth; 0 with a finding when the condition is not compiled.
    CLASS-METHODS truth
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                name      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! bit-set( n ) or boolx( bool = cond bit = n ) at node, a Source of the name's tokens, the parenthesis and the
    "! arguments, as a source of kind string_function of type xstring, name bit_set
    "! or boolx: its arguments in the order written, bit a data object of an elementary type, bool a source of kind
    "! truth. 0 with a finding when an argument is not compiled.
    CLASS-METHODS bit_function
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! bit_function of the children of a Source that stand for the call: the name's tokens, the parenthesis and the
    "! arguments, up to the closing parenthesis; text is the call, for the findings.
    CLASS-METHODS bit_function_of
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                children  TYPE zabap2g_ir=>ty_ids
                text      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Whether the Source at node is a bit expression: one with BIT-AND, BIT-OR or BIT-XOR, or BIT-NOT before its
    "! first operand, also inside parentheses.
    CLASS-METHODS is_bit_expression
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
      RETURNING VALUE(bit) TYPE abap_bool.

    "! The bit expression at node as a source of kind bit_expression and
    "! type xstring, its expression a tree of the operators BIT-NOT, BIT-AND, BIT-XOR and BIT-OR by their priorities;
    "! 0 with the findings at the statement when a part is not compiled. abaplint parses it as an arithmetic Source,
    "! right-recursively: BIT-NOT* operand [operator Source], an operand ( Source ) or bit-set( ) and boolx( ) as tokens
    "! of the Source; the chain is flattened and grouped again, as arithmetic does.
    CLASS-METHODS bit_expression
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The chain of the bit expression at node, flattened into items: not for each BIT-NOT, operand with the
    "! expression of an operand (a group in parentheses as its tree), operator with BIT-AND, BIT-OR or BIT-XOR. false
    "! with a finding when a part is not compiled.
    CLASS-METHODS bit_items
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                items     TYPE ty_items
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The items from position on grouped by the priorities of the bit operators, as rows of the expressions: level 1
    "! BIT-OR, 2 BIT-XOR, 3 BIT-AND, 4 BIT-NOT and the operands. Binary operators group from left to right; position
    "! ends after the items taken.
    CLASS-METHODS bit_tree
      IMPORTING items     TYPE ty_items
                level     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                position  TYPE i
      RETURNING VALUE(id) TYPE i.

    "! The number of NOT in front of a relational expression or a parenthesized condition.
    CLASS-METHODS leading_nots
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                node         TYPE i
      RETURNING VALUE(count) TYPE i.

    "! NOT around a condition an odd number of times; an even number of NOT cancels out.
    CLASS-METHODS negate
      IMPORTING condition TYPE i
                nots      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! A condition joining two others.
    CLASS-METHODS join
      IMPORTING kind      TYPE string
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! A side of a comparison with an arithmetic expression: the expression, or a single operand (calcOperand in
    "! src/lower_cond.ts); 0 with a finding at the statement when it is not compiled.
    CLASS-METHODS calc_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An operand that makes its comparison a calculation: an arithmetic expression, which a lone function of a data
    "! object is not (isCalculation in src/lower_cond.ts).
    CLASS-METHODS is_calculation
      IMPORTING dump               TYPE zabap2g_dump=>ty_dump
                node               TYPE i
      RETURNING VALUE(calculation) TYPE abap_bool.

    "! A Source that is one call of abs( ), sqrt( ) or a length function on a single data object
    "! (isDataObjectFunction in src/lower_arith.ts). As an operand of a comparison it is a value of the type of its
    "! result, not an arithmetic expression.
    CLASS-METHODS is_data_object_function
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                node            TYPE i
      RETURNING VALUE(function) TYPE abap_bool.

    "! abs( ), sqrt( ) or a length function of a data object as a source of kind function, with the type of its result
    "! (dataObjectFunction in src/lower_cond.ts); 0 with a finding at the statement when it is not compiled.
    CLASS-METHODS data_object_function
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An arithmetic expression (or a single numeric operand) as a row of the expressions (lowerArithmetic in
    "! src/lower_arith.ts); 0 with the findings at the statement when a part is not compiled. abaplint parses an
    "! arithmetic Source right-recursively: sign* operand [operator Source], where an operand may be ( Source ). The
    "! chain is flattened into signs, operands and operators and grouped again by ABAP's priorities.
    CLASS-METHODS arithmetic
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A calculation in a numeric expression position of type i (the places of SHIFT, pos and val of SET BIT, pos of
    "! GET BIT): the arithmetic expression at node as a source of kind calculation and type i, calculated with the i the
    "! value is converted to; 0 with the findings at the statement when a part is not compiled.
    CLASS-METHODS int_calculation
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The signs, operands and operators of a Source, appended to items; false with the findings when a part is
    "! not compiled. What follows an operator that is not compiled is not looked at: it need not be arithmetic.
    CLASS-METHODS flatten
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                items     TYPE ty_items
      RETURNING VALUE(ok) TYPE abap_bool.

    "! A variable or its subfield, a literal or abs( ), sqrt( ), ipow( ), strlen( ) as items (lowerOperand in
    "! src/lower_arith.ts). A number literal is negative when its minus touches the digits (-7); a minus separated by
    "! a blank (- 7) is a sign before 7.
    CLASS-METHODS operand_items
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                items     TYPE ty_items
      RETURNING VALUE(ok) TYPE abap_bool.

    "! Whether the children of a Source hold a constructor expression CONV, EXACT or VALUE from index on: the operator,
    "! the type, (, the argument and ).
    CLASS-METHODS is_constructor
      IMPORTING dump               TYPE zabap2g_dump=>ty_dump
                children           TYPE zabap2g_ir=>ty_ids
                index              TYPE i
      RETURNING VALUE(constructor) TYPE abap_bool.

    "! CONV type( x ) or EXACT type( x ) of an elementary type, from the children of a Source from index on, as a
    "! source of kind conversion; 0 with the findings at the statement when it is not compiled. Its type is the one
    "! the dump gives the token of the type, # included; x is a data object or an arithmetic expression.
    CLASS-METHODS constructor
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                children  TYPE zabap2g_ir=>ty_ids
                index     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The source of MOVE EXACT node TO target, as EXACT #( node ) with the type of target: a source of kind
    "! conversion; 0 with the findings at the statement when it is not compiled. node is a data object. With
    "! calculation set, the source of COMPUTE EXACT target = node, which is the lossless calculation EXACT #( node ),
    "! node an arithmetic expression or a single operand of one (the keyword documentation, "COMPUTE").
    CLASS-METHODS exact_move
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                node        TYPE i
                target      TYPE i
                calculation TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! An operand of an arithmetic expression as an item.
    CLASS-METHODS add_operand
      IMPORTING expression TYPE i
      CHANGING  items      TYPE ty_items.

    "! A source as an expression of kind operand.
    CLASS-METHODS operand_expression
      IMPORTING source    TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! abs( ), sqrt( ), ipow( ), strlen( ), numofchar( ), charlen( ) or xstrlen( ) as an expression (lowerFunction in
    "! src/lower_arith.ts); 0 with a finding at the statement for a method call or an argument that is not compiled.
    "! The argument of a length function is in a character-like expression position, byte-like for xstrlen( ): it is
    "! not calculated, and one of another type is not compiled.
    CLASS-METHODS function_call
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! round( val = x dec = n mode = m ) and rescale( ), dec or prec, mode optional: an expression of kind round or
    "! rescale with op dec or prec, left the value and right an argument for n, whose next is one for mode if given.
    CLASS-METHODS rounding
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                node       TYPE i
                name       TYPE string
                param      TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! nmax( val1 = a val2 = b … ) and nmin( ): an expression of kind nmax or nmin, left the first of its arguments
    "! in the order in which they are written.
    CLASS-METHODS extremum
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                node       TYPE i
                name       TYPE string
                param      TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! An expression of kind argument: left the expression, right the next argument, 0 for the last.
    CLASS-METHODS argument_expression
      IMPORTING expression TYPE i
                next       TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id)  TYPE i.

    "! The Source of the argument of that name, lower case, in a MethodCallParam: the single Source is val; 0 for
    "! none. abaplint reports missing, unknown and repeated arguments.
    CLASS-METHODS function_argument
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                param     TYPE i
                name      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! Groups the items by their priorities, from the strongest binding: ** (from the
    "! right), the sign, * / DIV MOD, + -. So a sign applies to a power, not to its base, also right of **: - a ** b
    "! is -( a ** b ) and b ** - c ** b is b ** -( c ** b ).
    CLASS-METHODS group
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                items     TYPE ty_items
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The operands joined by + and - from position on, or by * / DIV MOD with products true, folded from the left.
    CLASS-METHODS group_level
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                items     TYPE ty_items
                products  TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                position  TYPE i
      RETURNING VALUE(id) TYPE i.

    "! A power with any number of signs before it.
    CLASS-METHODS group_signed
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                items     TYPE ty_items
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                position  TYPE i
      RETURNING VALUE(id) TYPE i.

    "! An operand, perhaps to the power of a signed operand.
    CLASS-METHODS group_power
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                items     TYPE ty_items
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                position  TYPE i
      RETURNING VALUE(id) TYPE i.

    "! The operator of the item at position if it is one of ops, separated by blanks; "" for any other item.
    CLASS-METHODS operator_at
      IMPORTING items     TYPE ty_items
                position  TYPE i
                ops       TYPE string
      RETURNING VALUE(op) TYPE string.

    "! An expression of kind binary.
    CLASS-METHODS binary
      IMPORTING op        TYPE string
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The text of a node in upper case. A comma, which ends a statement of a chain in front of the next one, is
    "! given as the full stop that ends any other statement.
    CLASS-METHODS upper_text
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! Raises zabap2g_cx_compiler as an internal error at a node.
    CLASS-METHODS internal_error
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                message TYPE string.

    "! REPORT: LINE-SIZE if given; NO STANDARD PAGE HEADING changes nothing until TOP-OF-PAGE is compiled.
    CLASS-METHODS report_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! WRITE [/] of a text literal, a data object that is a string without a conversion exit, a template, &&, a string
    "! function or a call returning a string: the list is plain output of strings.
    CLASS-METHODS write
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! DATA BEGIN OF name ... END OF name, as DATA name TYPE its structured type: components declared with DATA,
    "! nested DATA BEGIN OF and INCLUDE TYPE | STRUCTURE. The VALUE of a component is moved into it in the body of
    "! the declaration, which runs where the procedure starts, as the VALUE of DATA does (component_values). OCCURS,
    "! COMMON PART and other statements inside are not compiled yet. kind: Data, or Statics for STATICS BEGIN OF.
    CLASS-METHODS data_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
                kind    TYPE string
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Whether the statements of the DATA BEGIN OF structure node, and of the structures nested in it, are compiled;
    "! a finding at each that is not.
    CLASS-METHODS data_components
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                node            TYPE i
      CHANGING  context         TYPE ty_context
      RETURNING VALUE(compiled) TYPE abap_bool.

    "! CONSTANTS BEGIN OF name ... END OF name, as DATA BEGIN OF: the structure is a variable of its procedure that
    "! starts with the VALUE of each component, moved into it in the body of the declaration, and is never written
    "! to. Components declared with CONSTANTS and nested CONSTANTS BEGIN OF.
    CLASS-METHODS constant_structure
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The moves of the start values of the components of the structure node, DATA, STATICS or CONSTANTS BEGIN OF as
    "! kind says (Data, Statics or Constants), and of the structures nested in it, into the structure base, a row of the sources,
    "! appended to list, the body of its declaration; a finding at each statement inside that is not compiled.
    CLASS-METHODS component_values
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                kind    TYPE string
                base    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The component of the structure base, a row of the sources, that the DefinitionName of the statement names, as
    "! a row of the sources; 0 when the structure has none of that name.
    CLASS-METHODS named_component
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                base      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The start value of the Value node of a DATA or CONSTANTS statement other than VALUE IS INITIAL: a literal, or
    "! the literal or variable of the constant it names; 0 with a finding at the statement otherwise.
    CLASS-METHODS declared_value
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                value_node TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! DATA name TYPE type [VALUE literal | VALUE IS INITIAL], type elementary or a structure of elementary
    "! components.
    CLASS-METHODS data
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! target = source. with a variable as target and a literal, a variable, sy-index or an arithmetic expression as
    "! source, and target += -= *= /= source (lowerMove in src/lower_common.ts). The assignment operators are lowered
    "! to target = target op ( source ). A structure takes a structure of a compatible type only. COMPUTE target =
    "! source is target = source, COMPUTE EXACT target = source the lossless calculation target = EXACT #( source ),
    "! also of a single operand (the keyword documentation, "COMPUTE"). The multiple
    "! assignment target1 = target2 = ... = source is targetN = source, then each target = the target after it, from
    "! right to left (the keyword documentation, "destination1 = destination2 = ...").
    CLASS-METHODS move
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! One assignment of move: target_node op source_node, the target declared inline when inline_node is not 0, the
    "! source converted exactly when exact is set, as a lossless calculation when calculation is set too. With a
    "! target_node of 0 the target is target_id, a row of the sources (the row of a table statement).
    CLASS-METHODS assign
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
                target_node TYPE i
                target_id   TYPE i
                source_node TYPE i
                inline_node TYPE i
                operator    TYPE string
                exact       TYPE abap_bool
                calculation TYPE abap_bool
                list        TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context.

    "! The options of a move of the source value: row for a whole row of a table expression, which is taken over as a
    "! work area takes it from READ TABLE, so that an exception of its conversion ends the program.
    CLASS-METHODS row_options
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                value          TYPE i
      RETURNING VALUE(options) TYPE string.

    "! The assignments after the first of a multiple assignment: each target of targets but the last takes the
    "! target after it, from right to left. Elementary fields only.
    CLASS-METHODS chained_moves
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                targets TYPE zabap2g_ir=>ty_ids
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! ADD source TO target, SUBTRACT source FROM target, MULTIPLY target BY source and DIVIDE target BY source,
    "! which are target += source, -=, *= and /=.
    CLASS-METHODS calculation_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
                op      TYPE string
                words   TYPE string
                form    TYPE string
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! APPEND line_spec TO itab [SORTED BY comp] (kind append) and INSERT line_spec INTO TABLE itab or INTO itab
    "! INDEX n (kind insert), line_spec a work area or an expression, INITIAL LINE or LINES OF jtab [FROM a] [TO b]
    "! [STEP c].
    CLASS-METHODS row_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
                kind    TYPE string
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The result ASSIGNING <fs> [ELSE UNASSIGN] (symbol_node) or REFERENCE INTO dref (reference_node) of APPEND,
    "! INSERT, COLLECT or MODIFY into the rows of table, a row of the tables: the field symbol or the reference as an
    "! argument of kind result of statement, which points it at the row put in, added to or changed, and the options
    "! assigning and unassign.
    "! abap_false where it is not compiled.
    CLASS-METHODS result_argument
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                node           TYPE i
                list           TYPE i
                symbol_node    TYPE i
                reference_node TYPE i
                else_unassign  TYPE abap_bool
                table          TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                context        TYPE ty_context
                statement      TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok)      TYPE abap_bool.

    "! COLLECT wa INTO itab (kind collect), wa a work area or an expression.
    CLASS-METHODS collect_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! A line number of a table statement at node, a Source (INDEX n, FROM a, TO b, STEP c of LINES OF), as
    "! position_operand gives it, declared in list: an operand of another type than i converted to i by a move of the
    "! list otherwise of row, which the statement runs first, in an empty table too; appended to the arguments of row
    "! with kind as its kind; false with the findings at the statement when it is not compiled.
    CLASS-METHODS table_position
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                kind      TYPE string
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                row       TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The row the work area or expression at node, a Source or a SimpleSource, gives a table of the table type
    "! table (a row of the tables), set in the statement row: value the work area where it has the Go type of the row,
    "! a data object; otherwise target a new row and body the move of the work area into it, with the option convert
    "! for a move of a data object of another type, whose exceptions end the program. False with the findings at the
    "! statement when it is not compiled.
    CLASS-METHODS row_value
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                table     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                row       TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(ok) TYPE abap_bool.

    "! The shape of a statement: its children in order, a token as its text in upper case and any other node as _,
    "! separated by blanks, such as APPEND _ TO _ . for APPEND w TO t.
    CLASS-METHODS shape
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The parts of a designator without the [] behind its last part (TableBody), which names the table itself.
    CLASS-METHODS without_body
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                children      TYPE zabap2g_ir=>ty_ids
      RETURNING VALUE(result) TYPE zabap2g_ir=>ty_ids.

    "! The table a Target, a Source or a SimpleSource node names: a table variable or a table component, itab[] the
    "! table itab itself, which has no header line; 0 with a finding at the statement for any other.
    CLASS-METHODS table_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row a Source or a SimpleSource node gives to the table of the table type table (a row of the tables): a
    "! structure of a compatible type, or an elementary operand of exactly the row type; 0 with a finding at the
    "! statement for any other.
    CLASS-METHODS row_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                table     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! MOVE-CORRESPONDING source TO target [EXPANDING NESTED TABLES] [KEEPING TARGET LINES] of two structures or two
    "! tables, each a variable or a component: the structure form as the moves of the
    "! components of the same name, the table form as a statement corresponding.
    CLASS-METHODS corresponding_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Appends to list the structure form of MOVE-CORRESPONDING value TO target, a structure and a structure or, with
    "! table_line in the rules, a row that is none, rows of the sources: for each component of target in its order what
    "! the rules give it, or by name the one of value, two structures in turn, two tables by corresponding_tables, any
    "! other pair as a move. Why it is not compiled, empty when it is. Valid ABAP is assumed: a pair that is a syntax
    "! error, a table and a component of another kind, gives nothing.
    CLASS-METHODS corresponding_components
      IMPORTING target         TYPE i
                value          TYPE i
                manner         TYPE ty_manner
                rules          TYPE ty_rules
                list           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! Appends to list the assignment of value to the component target of the structure form. manner is that of what is
    "! below the two, deep whether they are assigned row by row as tables. Why it is not compiled, empty when it is.
    CLASS-METHODS corresponding_pair
      IMPORTING target         TYPE i
                value          TYPE i
                manner         TYPE ty_manner
                deep           TYPE abap_bool
                rules          TYPE ty_rules
                list           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! Appends to list the move of the table component value into the table component target in the structure form:
    "! with deep the table form, which leaves target as it is where value has no rows; with keeping the rows of
    "! value added to those of target, otherwise a move. Why it is not compiled, empty when it is.
    CLASS-METHODS corresponding_tables
      IMPORTING target         TYPE i
                value          TYPE i
                manner         TYPE ty_manner
                deep           TYPE abap_bool
                rules          TYPE ty_rules
                list           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! Appends to list the table form of MOVE-CORRESPONDING value TO target, two tables, rows of the sources: a
    "! statement corresponding whose body assigns a row of value to a new row of target. Where the row types have no
    "! component name in common and there are no rules nothing, or with the option build the statement without a body.
    "! options: nonempty where a table value without rows leaves target as it is, and those of CORRESPONDING (build,
    "! held, copied). Why it is not compiled, empty when it is.
    CLASS-METHODS corresponding_rows
      IMPORTING target         TYPE i
                value          TYPE i
                manner         TYPE ty_manner
                rules          TYPE ty_rules
                options        TYPE string
                list           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! What stands in the parentheses of CORRESPONDING, the CorrespondingBody node, built in the source target:
    "! the operands behind DEFAULT, the start value,
    "! the operand, then the components or the rows. type and whole as in construct.
    CLASS-METHODS correspond
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                type      TYPE i
                whole     TYPE abap_bool
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The lookup form of CORRESPONDING, itab FROM lookup_tab USING ... in the parentheses,
    "! as correspond: a statement lookup that changes the target itself where itab is the target, or
    "! else a variable that holds the rows of itab, which is moved to the target then.
    CLASS-METHODS lookup
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! Whether the lookup form may write a component of a key of the table changed, at row table of the tables, the
    "! primary or a secondary one: one that rules, those of level 1, or the same name give a component of the structure
    "! from.
    CLASS-METHODS lookup_writes_key
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                table         TYPE i
                from          TYPE i
                rules         TYPE ty_rules
      RETURNING VALUE(result) TYPE abap_bool.

    "! The rows FILTER takes, the FilterBody node, evaluated in list: a source of
    "! the type of the table they are in, read before that table changes. 0 with the findings.
    CLASS-METHODS filter
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The comparisons of the condition of FILTER, the ComponentCond node, that the statement filtering gets as its
    "! arguments. keyed is the variable for a row of the table whose key is used, at row table of the tables. other is
    "! that for a row of the other table (with_table), or the key row that the operands are assigned to in list.
    "! flipped: keyed is a row of the table behind IN.
    CLASS-METHODS filter_comparisons
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                node       TYPE i
                keyed      TYPE i
                other      TYPE i
                with_table TYPE abap_bool
                flipped    TYPE abap_bool
                table      TYPE i
                list       TYPE i
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
                filtering  TYPE zabap2g_ir=>ty_statement.

    "! The operator of a comparison as ty_comparison has it, empty for one that FILTER does not know.
    CLASS-METHODS filter_operator
      IMPORTING word            TYPE string
      RETURNING VALUE(operator) TYPE string.

    "! Adds a comparison of the sources left and right to the arguments of the statement filtering.
    CLASS-METHODS add_comparison
      IMPORTING kind      TYPE string
                left      TYPE i
                right     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                filtering TYPE zabap2g_ir=>ty_statement.

    "! Moves the rows that filter gives, value, into the table target in list. node is the FilterBody node.
    CLASS-METHODS filter_into
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                value     TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! A new variable for the result of FILTER, of the table type at row table of the tables.
    CLASS-METHODS filter_table
      IMPORTING table     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! FILTER as a new table, a variable of the type type; where that is no table type, # in a position without a type,
    "! of the type of the table the rows are in. 0 with the findings.
    CLASS-METHODS filter_value
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                type      TYPE zabap2g_ir=>ty_source
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! target = FILTER type( ... ) where the result has the type of the target: the rows are taken, then moved into the
    "! target, through a table of their own where they have to be converted, or where the target has secondary keys: a
    "! move of a table gives the rows of an equal secondary key another order than putting them in does.
    CLASS-METHODS filter_assignment
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                body      TYPE i
                target    TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context.

    "! The rules of one level of MAPPING and EXCEPT, from the nodes that stand in it, for the structure, a row of the
    "! structures, 0 for rows that are none. The operands behind DEFAULT are evaluated in list. levels: the number of
    "! levels so far.
    CLASS-METHODS mapping_rules
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                nodes     TYPE zabap2g_ir=>ty_ids
                structure TYPE i
                level     TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
                rules     TYPE ty_rules
                levels    TYPE i.

    "! The operand of CORRESPONDING, the Source node, evaluated once in list: a data object, the row of a table
    "! expression searched there, or a variable that holds what a constructor expression or a method gives. 0 with the
    "! findings.
    CLASS-METHODS corresponding_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The source value with the row of a table expression in it, the sources from the source from on, searched once in
    "! list, a statement line_once; value itself where it has none.
    CLASS-METHODS line_once
      IMPORTING value     TYPE i
                from      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Whether node is the target a constructor expression is built in, under the name the statement gives it.
    CLASS-METHODS names_target
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                node       TYPE i
                target     TYPE i
                ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(same) TYPE abap_bool.

    "! The start value behind BASE, the Source node base, assigned to the source target in list. kept: it is the target
    "! itself, which keeps its value and its rows. type and whole as in construct.
    CLASS-METHODS start_value
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                statement   TYPE i
                base        TYPE i
                target      TYPE i
                type        TYPE i
                whole       TYPE abap_bool
                list        TYPE i
      CHANGING  ir          TYPE zabap2g_ir=>ty_ir
                context     TYPE ty_context
      RETURNING VALUE(kept) TYPE abap_bool.

    "! Appends to list the move of the table value into the table target, rows of the sources:
    "! a move between compatible tables; move_rows, the rows copied, into a table of another kind or key
    "! with rows of the same type; otherwise convert_rows, whose body moves a row of value into a new row of target.
    "! exact: a lossless move, which checks each row of an elementary type. Why it is not compiled, empty when it is.
    CLASS-METHODS table_move
      IMPORTING target         TYPE i
                value          TYPE i
                list           TYPE i
                exact          TYPE abap_bool
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(message) TYPE string.

    "! The conversion of a row of the table type value_table into a new row of the table type target_table, rows of
    "! the tables, set in statement: target the new row and index the source row,
    "! variables named as no ABAP name can be, and the list body, which moves the source row into the new row,
    "! with exact losslessly. Why it is not compiled, empty when it is.
    CLASS-METHODS row_conversion
      IMPORTING target_table   TYPE i
                value_table    TYPE i
                exact          TYPE abap_bool
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                statement      TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(message) TYPE string.

    "! Whether the structured types a and b have the same shape: as many components, each pair of the same elementary
    "! type, of the same shape, or tables of compatible row types (of any kind and key), for a comparison of
    "! structures that are not compatible only by the kinds and keys of their tables.
    CLASS-METHODS same_shape
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      RETURNING VALUE(same) TYPE abap_bool.

    "! Whether the rows of the table types a and b, rows of the tables, have one Go type: the same elementary type,
    "! structured type or table type.
    CLASS-METHODS same_rows
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      RETURNING VALUE(same) TYPE abap_bool.

    "! The component at position of the structure base, a row of the sources, as a row of the sources. Of a group, the
    "! component of the structure it views.
    CLASS-METHODS component_source
      IMPORTING base      TYPE i
                component TYPE zabap2g_ir=>ty_component
                position  TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The group of the structure base, a row of the sources, as a row of the sources of kind group. Of a group, the
    "! group of the structure that one views.
    CLASS-METHODS group_source
      IMPORTING base      TYPE i
                group     TYPE zabap2g_ir=>ty_group
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! The component at position, from 1, of the structured type structure.
    CLASS-METHODS component_at
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                structure      TYPE i
                position       TYPE i
      RETURNING VALUE(component) TYPE zabap2g_ir=>ty_component.

    "! CLEAR or FREE target, a variable, a component or a subfield, and CLEAR target WITH val [IN CHARACTER|BYTE MODE].
    CLASS-METHODS clear_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! A Target that is a variable (a structure too), a component of one or a subfield of either (lowerTarget in
    "! src/lower_common.ts), or sy-subrc or sy-tabix; 0 with a finding at the statement for any other.
    CLASS-METHODS target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The variable an inline declaration DATA(x) or FINAL(x), the InlineData node, declares, with the type the dump
    "! gives it, and its DATA statement appended to list. FINAL(x) declares an immutable variable, which is written
    "! only where it is declared (keyword documentation, "FINAL, Inline Declaration for Immutable Variables"); as the
    "! source is valid code, it is compiled as DATA(x).
    CLASS-METHODS inline_variable
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The Target of a declaration position of a statement (keyword documentation, "Declaration Positions"): the
    "! variable DATA(x) or FINAL(x) declares, with the type the dump gives it and its DATA statement appended to list,
    "! or else the target. The variable belongs to the whole procedure, so a result the statement leaves unchanged keeps its value.
    CLASS-METHODS result_target
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                list      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The source of a move to a structure or a table, the target: a structure variable of a compatible type, or a
    "! table variable or component of a compatible type, after the operator =; 0 with a finding at the statement for
    "! any other. With convert, the source of a move into a flat structure may also be a structure variable of
    "! another type or an elementary variable, as structure_move allows.
    CLASS-METHODS whole_source
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                operator  TYPE string
                target    TYPE zabap2g_ir=>ty_source
                convert   TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Why a move between a structure and a data object of another type is not compiled, empty when it is: target
    "! and value are rows of the sources, a flat structure and a variable, a flat structure of another type or an
    "! elementary data object. Valid ABAP is assumed: what the fragment views
    "! make a syntax error is not checked.
    CLASS-METHODS structure_move
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                target         TYPE zabap2g_ir=>ty_source
                value          TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(message) TYPE string.

    "! Whether a Source names a structure, perhaps in parentheses: a structure variable, or a chain of component
    "! names from a structure variable whose last is a structured component or a group.
    CLASS-METHODS names_structure
      IMPORTING dump             TYPE zabap2g_dump=>ty_dump
                node             TYPE i
      RETURNING VALUE(structure) TYPE abap_bool.

    "! The dump's type of the data object a Source names, a name followed by components and rows itab[ ... ], without a
    "! subfield; initial for any other Source. With pointers also of a field symbol, a dereferenced data reference, an
    "! attribute of an object and, as the type of the whole field, a subfield; without, the first two only in a chain
    "! with a table expression.
    CLASS-METHODS named_type
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
                pointers    TYPE abap_bool
      RETURNING VALUE(type) TYPE zabap2g_dump=>ty_type.

    "! The structure a Source names (names_structure), as the source of a move into the elementary data object
    "! target; 0 with a finding at the statement when structure_move does not allow the move.
    CLASS-METHODS structure_source
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                target    TYPE zabap2g_ir=>ty_source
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

    "! A FieldChain that is sy-index, a variable, a component of a structure variable or a subfield of either
    "! (lowerFieldChain in src/lower_common.ts); 0 with a finding at the statement when its variable is not compiled,
    "! -1 for any other chain (other system fields, references, ...). With whole, a structure or a table as a whole
    "! too.
    CLASS-METHODS field_chain
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                chain     TYPE i
                whole     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The data object that the children of a Target or a FieldChain name: their first child, a field_kind node
    "! (TargetField or SourceField), names a variable, which may be followed by - and a ComponentName, and then by
    "! the FieldOffset and FieldLength of a subfield. A structure is taken as a whole only where whole is set. 0 with
    "! a finding at the statement when the variable is not compiled, -1 without a finding for any other children.
    CLASS-METHODS designator
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                children   TYPE zabap2g_ir=>ty_ids
                field_kind TYPE string
                whole      TYPE abap_bool
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! The FieldOffset and FieldLength nodes among the children of a node from the child at position from on, in
    "! bounds; false if another node is among them.
    CLASS-METHODS collect_bounds
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                children    TYPE zabap2g_ir=>ty_ids
                from        TYPE i
      CHANGING  bounds      TYPE zabap2g_ir=>ty_ids
      RETURNING VALUE(only) TYPE abap_bool.

    "! The subfield of the variable base given by its FieldOffset and FieldLength nodes, or base itself for a
    "! whole-field form: an offset of 0 or none with no length, * or the length of the field (lowerSubstring in
    "! src/lower_common.ts). 0 with a finding at the statement when an
    "! offset or a length is neither an integer nor a variable, or the base has no subfields compiled.
    CLASS-METHODS subfield
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                base      TYPE i
                bounds    TYPE zabap2g_ir=>ty_ids
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The subfield of the flat structure base, a variable or a component, given by its FieldOffset and FieldLength
    "! nodes: base itself for p+0, p(*), p+0(*) and, of a character-like
    "! structure, a length of all of it; any other a subfield, as subfield gives it, of a source of kind structure_text
    "! over the first fragment, a c field of its length, which is all of a character-like structure. 0 with a finding
    "! at the statement for a structure that is not flat or whose first fragment is not character-like.
    CLASS-METHODS structure_subfield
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

    "! The value of a FieldOffset or FieldLength known when the program is built, as digits without leading zeros:
    "! a number literal, or a constant whose VALUE is a literal of digits only, IS INITIAL (0) or another such
    "! constant. "" for any other, and for no node and *.
    CLASS-METHODS bound_static
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(text) TYPE string.

    "! The value of a constant as bound_static gives it, given the token of its name.
    CLASS-METHODS constant_digits
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                token       TYPE i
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

    "! A ConcatenatedConstant, literals joined with the literal operator &amp;: one literal of their kind, the parts
    "! with their trailing blanks; 0 with a finding at the statement for a text symbol.
    CLASS-METHODS concatenated_constant
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! A Constant: a text field literal, a string literal, literals joined with &amp; or a number literal (i, or p
    "! beyond i); 0 with a finding at the statement for any other.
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

    "! An operand of a statement on character strings or of strlen( ) or numofchar( ) that may be a structure as a
    "! whole, which character_view then takes as a c field: a variable or a component, or else what source lowers,
    "! what naming the operand in its findings.
    CLASS-METHODS whole_operand
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                what      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The operand id, or where it is a flat structure whose components are all c, n, d or t a new source of kind
    "! structure_text for it: the structure taken as a field of type c of its length, as the statements on character
    "! strings take it in character mode. 0 stays 0.
    CLASS-METHODS character_view
      IMPORTING id            TYPE i
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(result) TYPE i.

    "! The operand id lowered from the Source node of FIND, REPLACE or SPLIT, kept a template where node is one: |{ x }|
    "! is lowered to x where x is a string, but in these statements a template waits where a call or a data object does
    "! not, so it stays a template of that one part.
    CLASS-METHODS kept_template
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                node          TYPE i
                id            TYPE i
      CHANGING  ir            TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(result) TYPE i.

    "! A Source that is an arithmetic expression: it has an operator, a sign, a built-in function or parentheses
    "! around one of these (isArithmetic in src/lower_arith.ts).
    CLASS-METHODS is_arithmetic
      IMPORTING dump              TYPE zabap2g_dump=>ty_dump
                node              TYPE i
      RETURNING VALUE(arithmetic) TYPE abap_bool.

    "! A Source that a template calculates, as an embedded expression or the value of a format option: an arithmetic
    "! expression, or line_index( ), a numeric function that is no arithmetic expression elsewhere.
    CLASS-METHODS is_calculated
      IMPORTING dump              TYPE zabap2g_dump=>ty_dump
                node              TYPE i
      RETURNING VALUE(calculated) TYPE abap_bool.

    "! The built-in function (abs, sqrt, ipow, strlen, numofchar, charlen, xstrlen, lines) a node calls and nothing
    "! else, lower case; "" for none (functionName in src/lower_arith.ts).
    CLASS-METHODS function_name
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(name) TYPE string.

    "! Whether a built-in function, lower case, is a floating point function: sqrt, exp, log, log10, the trigonometric
    "! and the hyperbolic functions.
    CLASS-METHODS floating_point
      IMPORTING name          TYPE string
      RETURNING VALUE(result) TYPE abap_bool.

    "! Whether a built-in function, lower case, is one that string_function lowers.
    CLASS-METHODS is_string_function
      IMPORTING name          TYPE string
      RETURNING VALUE(result) TYPE abap_bool.

    "! The name of the function or method a node calls and nothing else, f( ... ) alone, lower case; "" for none.
    CLASS-METHODS call_name
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                node        TYPE i
      RETURNING VALUE(name) TYPE string.

    "! to_upper( ), to_lower( ), to_mixed( ), from_mixed( ), find( ), replace( ), cmax( ), cmin( ), distance( ),
    "! substring( ), substring_from( ), substring_after( ), substring_before( ), substring_to( ), repeat( ), reverse( ),
    "! insert( ), condense( ), shift_left( ), shift_right( ), translate( ), segment( ), find_end( ), find_any_of( ),
    "! find_any_not_of( ), count( ), count_any_of( ), count_any_not_of( ), escape( ), utclong_add( ), utclong_diff( ),
    "! utclong_current( ), or as the predicate of a condition
    "! contains( ), contains_any_of( ) or contains_any_not_of( ),
    "! the call of the built-in function name at
    "! node, as a source of kind string_function: its arguments in the order written, each with its parameter as its
    "! kind; of type i, string, utclong, decfloat34 for utclong_diff( ), or bool for a predicate function. The val of
    "! utclong_add( ) and high and low of utclong_diff( ) are a source of type utclong; days, hours, minutes and
    "! seconds an elementary source or a calculation, of type i, int8 for minutes and decfloat34 for seconds. val,
    "! sub, start, end, with, sep, space, del, from, to and val1 to val9 are of type c, n, d, t or string, case too, and
    "! val1 to val9 of cmax( ) and cmin( ) also a constructor expression of another elementary type; off, len, occ, min,
    "! max, places, circular, index and format are an
    "! elementary source or a calculation of type i. 0 with a finding at the statement for regular
    "! expressions, for replace( ) with sub and with off or len, and for operands that are not compiled.
    CLASS-METHODS string_function
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
                name      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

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

    "! The variable a token names, as variable does; where whole is set, also a structure whose components are of
    "! elementary types or of table types, and a table.
    CLASS-METHODS variable_of
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                token     TYPE i
                whole     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The number in the IR of the structured type at that row of the types of the dump, its components added to the
    "! IR when it is new; 0 when a component is not of an elementary type or of a table type that table_type takes.
    CLASS-METHODS structure_type
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                type      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row of the tables of the IR of the table type at that row of the types of the dump, added when it is new;
    "! 0 when it is not compiled yet: a row type that is a reference or not compiled, or a primary or secondary key
    "! that is not (key_paths). The rows of its secondary keys follow it.
    CLASS-METHODS table_type
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                type      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Marks the table type deleted, a row of the tables of the IR, for slots when a DELETE of one row of it stands in
    "! a LOOP AT over a table of a compatible type: each such delete moves the rows behind it, again and again, where
    "! rows lie next to each other. Table types that moves and parameters
    "! connect have one form; they are one row of the tables already, as the dump writes equal types once and moves
    "! between compatible types of two declarations are not compiled yet.
    CLASS-METHODS delete_in_loop
      IMPORTING deleted TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The row of the references of the data reference type type, a row of types.tsv of kind dref; 0 for a reference
    "! to a type that is not compiled.
    CLASS-METHODS reference_type
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                type      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The dereference base->* of the data reference base, a row of the sources.
    CLASS-METHODS dereference
      IMPORTING base      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Gives slots to the table types a field symbol points into (pointed) where a pointer into their rows may be used
    "! after the rows moved. As the analysis is made, that is wherever the
    "! root changes a table of a compatible type by a statement that may move its rows (any statement on a table but
    "! READ TABLE, LOOP AT, MODIFY and DESCRIBE TABLE), anywhere in the root or a method it calls, or calls a method
    "! at all, or writes a structure that holds a table as a whole: a type the analysis cannot tell about gets slots.
    "! A field symbol of LOOP AT … ASSIGNING points into the rows only where it is used outside the body of its loop,
    "! or the loop, with its operands, does one of these itself, raises an exception or takes a pointer from it
    "! (context-loop_pointers); otherwise it is used only while the rows stay where they are.
    CLASS-METHODS pointer_slots
      IMPORTING context TYPE ty_context
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir.

    "! Whether the loop of pointer may move the rows its field symbol points at, or leave a pointer from it behind:
    "! the statements and sources its lowering added change a table of a compatible type, write a structure that holds
    "! a table as a whole, call a method, raise an exception or ASSIGN or REF the field symbol or a part of it.
    CLASS-METHODS loop_moves_rows
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                pointer      TYPE ty_loop_pointer
      RETURNING VALUE(moves) TYPE abap_bool.

    "! The definition of the field symbol below node, a row of definitions.tsv.
    CLASS-METHODS symbol_definition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
      RETURNING VALUE(id) TYPE i.

    "! What statement may do to the rows of tables: 0 nothing, -1 what the analysis cannot tell (a call, RAISE, a write
    "! of a structure that holds a table as a whole), otherwise the table type, a row of the tables of the IR, that it
    "! changes by a statement that may move its rows (any statement on a table but READ TABLE, LOOP AT, MODIFY and
    "! DESCRIBE TABLE).
    CLASS-METHODS row_move
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                statement    TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(table) TYPE i.

    "! Ends the unit of the flow being lowered (ty_unit).
    CLASS-METHODS flow_close
      IMPORTING ir      TYPE zabap2g_ir=>ty_ir
      CHANGING  context TYPE ty_context.

    "! The pointer into the rows of table, a row of the tables of the IR, that the statement being lowered gives target,
    "! a row of the sources: where target is a field symbol or a data reference variable of the procedure, named last,
    "! pointer_slots decides by the positions of its uses (context-flow_pointers); otherwise the table type is pointed.
    CLASS-METHODS flow_pointer
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                target  TYPE i
                table   TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Marks as pointed the table types of the pointers of context-flow_pointers that may be used after a change of a
    "! table of a compatible type: a change at a unit the pointer's statement may reach, followed by a use the change
    "! may reach, where a unit reaches every unit behind it and, in a loop, every unit of the outermost loop around it;
    "! or that may be used elsewhere: in another procedure, or through a field symbol or a reference taken from it.
    CLASS-METHODS flow_pointed
      IMPORTING context TYPE ty_context
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir.

    "! Gives 8-byte slots to the structured types whose groups a pointer may point at:
    "! those with a group, the types of groups, and every type compatible with one of them, as a
    "! structure is taken as one of a compatible type in place.
    CLASS-METHODS slotted_structures
      CHANGING ir TYPE zabap2g_ir=>ty_ir.

    "! The table type, a row of the tables of the IR, of the table expression value, a field symbol <%line<n>> of a row
    "! or a part of it, that a pointer to value points into; 0 for another source.
    CLASS-METHODS line_table
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                value        TYPE i
      RETURNING VALUE(table) TYPE i.

    "! Gives rows in pages to the sorted table types without slots that the root, or a method it calls, inserts single
    "! rows into by the key, into a table of a compatible type: INSERT … INTO TABLE, a row of VALUE and COLLECT. Rows
    "! next to each other in one slice move every row behind each such insert;
    "! in pages an insert moves the rows of its page only.
    CLASS-METHODS paged_rows
      CHANGING ir TYPE zabap2g_ir=>ty_ir.

    "! Whether the table types a and b, rows of the tables of the IR, are compatible: the same kind of table with the
    "! same key, and compatible row types.
    CLASS-METHODS compatible_tables
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      RETURNING VALUE(same) TYPE abap_bool.

    "! The component that the ComponentName node names of the variable base, a row of the sources, as a source of kind
    "! component, or the group it names as one of kind group; 0 with a finding at the statement when base is no
    "! structure, or when the component is a table, a structure or a group and whole is not set.
    CLASS-METHODS component
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                base      TYPE i
                node      TYPE i
                whole     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! Whether the structured types a and b of the IR are compatible: as many components, of equal types one by one.
    "! The names of the components do not count.
    CLASS-METHODS compatible
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                a           TYPE i
                b           TYPE i
      RETURNING VALUE(same) TYPE abap_bool.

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

    "! A call of a static method, cls=>m( … ), or m( … ) of the class being lowered, of the MethodCallChain chain: a
    "! source of kind call, 0 when it is not compiled. value: abap_true where the RETURNING value is used.
    CLASS-METHODS method_call
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                chain     TYPE i
                value     TYPE abap_bool
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The node of a call of a static method that a Source or a Call statement consists of, or that node itself,
    "! 0 for none.
    CLASS-METHODS call_chain
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The subroutines of the report whose tree is root, those the root reaches, and the data objects of the program
    "! that these name.
    CLASS-METHODS subroutines
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                root    TYPE i
      CHANGING  context TYPE ty_context.

    "! What the name of a variable of this definition, a row of definitions.tsv, ends with: .global for a data object
    "! of the program that a subroutine names, .static for one of STATICS, "" for one that only its procedure knows. No
    "! name of ABAP holds a period.
    CLASS-METHODS session_part
      IMPORTING definition  TYPE i
                context     TYPE ty_context
      RETURNING VALUE(part) TYPE string.

    "! The name of a source, or of a component of it, as the program writes it: without what session_part adds.
    CLASS-METHODS plain_name
      IMPORTING name         TYPE string
      RETURNING VALUE(plain) TYPE string.

    "! Notes the variable that STATICS or STATICS BEGIN OF declares.
    CLASS-METHODS static_definition
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
      CHANGING  context TYPE ty_context.

    "! PERFORM of a subroutine of the program without parameters: the call of a method of the IR without a class.
    CLASS-METHODS perform_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! A call of a static method as a statement.
    CLASS-METHODS call_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                chain   TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The actual parameters of a call bound to the formal parameters of method, a row of the methods of the IR: one
    "! for each, in the order of the definition, appended to the chain that starts at arguments; abap_false, with a
    "! finding, when it is not compiled. text: the call, for the findings.
    CLASS-METHODS bind_arguments
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                statement      TYPE i
                method         TYPE i
                actuals        TYPE ty_actuals
                text           TYPE string
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                context        TYPE ty_context
                arguments      TYPE i
      RETURNING VALUE(success) TYPE abap_bool.

    "! The actual parameters of the MethodCallParam param; abap_false, with a finding, for a form not compiled yet.
    CLASS-METHODS actual_parameters
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                statement      TYPE i
                param          TYPE i
      CHANGING  actuals        TYPE ty_actuals
                context        TYPE ty_context
      RETURNING VALUE(success) TYPE abap_bool.

    "! The actual parameters of a ParameterListS or a ParameterListT, of that kind.
    CLASS-METHODS parameter_list
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                list    TYPE i
                kind    TYPE string
      CHANGING  actuals TYPE ty_actuals.

    "! The source of an IMPORTING actual parameter: a literal, a constant, a variable or a component; 0 when it is
    "! not compiled.
    CLASS-METHODS actual_source
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row of the static method of a global class (both upper case) in the methods of the IR, its signature
    "! lowered when it is new; 0 when it is not compiled. Its body is lowered later, by method_bodies. instance: for
    "! the instance constructor of an exception class, its row of the classes of the IR; 0 for a static method.
    CLASS-METHODS method_of
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                class     TYPE string
                name      TYPE string
                instance  TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The row of a global class in objects.tsv, 0 for none.
    CLASS-METHODS class_object
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                name      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! The row of the main source of an object in files.tsv, 0 for none.
    CLASS-METHODS main_file
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                object    TYPE i
      RETURNING VALUE(id) TYPE i.

    "! The statement MethodDef of that method, upper case, below node however deep; 0 for none.
    CLASS-METHODS find_definition
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                node      TYPE i
                name      TYPE string
      RETURNING VALUE(id) TYPE i.

    "! The parameters of a MethodDef into the method; abap_false, with a finding, when they are not compiled.
    CLASS-METHODS signature
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                definition     TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                context        TYPE ty_context
                method         TYPE zabap2g_ir=>ty_method
      RETURNING VALUE(success) TYPE abap_bool.

    "! The parameters below a MethodDefImporting or a MethodDefChanging, of that kind, appended to the method's.
    CLASS-METHODS parameters
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                definition     TYPE i
                node           TYPE i
                kind           TYPE string
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                context        TYPE ty_context
                method         TYPE zabap2g_ir=>ty_method
      RETURNING VALUE(success) TYPE abap_bool.

    "! Lowers the body of every method of the IR not lowered yet, also of those the bodies call.
    CLASS-METHODS method_bodies
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! The row of an exception class (upper case) in the classes of the IR, added with its instance attributes and
    "! those of its superclasses when it is new; 0, with a finding at the statement, when it is not compiled: a class
    "! that is not an exception class, or an attribute of other than an elementary type.
    CLASS-METHODS class_type
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                name      TYPE string
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! The instance attributes declared below node (DATA in the definition of a class), appended to the chain that
    "! starts at first; abap_false, with a finding at the statement, when one is not compiled.
    CLASS-METHODS class_attributes
      IMPORTING dump           TYPE zabap2g_dump=>ty_dump
                statement      TYPE i
                node           TYPE i
      CHANGING  ir             TYPE zabap2g_ir=>ty_ir
                context        TYPE ty_context
                first          TYPE i
      RETURNING VALUE(success) TYPE abap_bool.

    "! The superclass of a global class, upper case; "" for none.
    CLASS-METHODS superclass
      IMPORTING dump          TYPE zabap2g_dump=>ty_dump
                name          TYPE string
      RETURNING VALUE(parent) TYPE string.

    "! The class, upper case, that defines the instance constructor which creating an instance of class runs: the
    "! class itself or its nearest superclass with one; "" for none.
    CLASS-METHODS constructor_class
      IMPORTING dump         TYPE zabap2g_dump=>ty_dump
                class        TYPE string
      RETURNING VALUE(owner) TYPE string.

    "! Whether a data object is declared in the definition part of a class: an attribute, not a parameter or a data
    "! object of a method.
    CLASS-METHODS is_attribute
      IMPORTING dump             TYPE zabap2g_dump=>ty_dump
                definition       TYPE zabap2g_dump=>ty_definition
      RETURNING VALUE(attribute) TYPE abap_bool.

    "! The type of the data object a token names, its row of the types of the dump.
    CLASS-METHODS token_type
      IMPORTING dump        TYPE zabap2g_dump=>ty_dump
                token       TYPE i
      RETURNING VALUE(type) TYPE zabap2g_dump=>ty_type.

    "! The reference variable a token names, REF TO an exception class: a variable declared with DATA, or me in the
    "! instance constructor being lowered; 0 with a finding at the statement for anything else.
    CLASS-METHODS reference_variable
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                token     TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! ref->attr: the instance attribute that the AttributeName node names, of the object the reference variable at
    "! token points to, as a source of kind attribute; 0 with a finding at the statement when it is not compiled.
    CLASS-METHODS attribute
      IMPORTING dump      TYPE zabap2g_dump=>ty_dump
                statement TYPE i
                token     TYPE i
                node      TYPE i
      CHANGING  ir        TYPE zabap2g_ir=>ty_ir
                context   TYPE ty_context
      RETURNING VALUE(id) TYPE i.

    "! RAISE EXCEPTION TYPE cx [EXPORTING p = a ...].
    CLASS-METHODS raise_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

    "! Whether the Call statement is super->constructor( ). It compiles to nothing in the instance constructor of an
    "! exception class whose superclasses have no instance constructor; elsewhere it is a finding.
    CLASS-METHODS super_constructor
      IMPORTING dump            TYPE zabap2g_dump=>ty_dump
                node            TYPE i
      CHANGING  context         TYPE ty_context
      RETURNING VALUE(is_super) TYPE abap_bool.

    "! The literal of a constant, the definition of a CONSTANTS statement, where the constant is its literal: a
    "! literal of the constant's own type and length, or a string literal that fits a c constant. 0, without a
    "! finding, for any other constant (VALUE IS INITIAL, VALUE of a constant, a literal of another type), which is
    "! a variable with its start value instead.
    CLASS-METHODS constant_value
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                definition TYPE zabap2g_dump=>ty_definition
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! The literal after VALUE of the CONSTANTS statement that declares a constant, as it is written; for VALUE of
    "! another constant, that constant's. 0, without a finding, for VALUE IS INITIAL and what CONSTANTS does not
    "! declare.
    CLASS-METHODS constant_literal
      IMPORTING dump       TYPE zabap2g_dump=>ty_dump
                statement  TYPE i
                definition TYPE zabap2g_dump=>ty_definition
      CHANGING  ir         TYPE zabap2g_ir=>ty_ir
                context    TYPE ty_context
      RETURNING VALUE(id)  TYPE i.

    "! The CONSTANTS statement node of an elementary constant: a variable declared with its start value as DATA
    "! is, unless the constant is its literal where it is used (constant_value).
    CLASS-METHODS constant_statement
      IMPORTING dump    TYPE zabap2g_dump=>ty_dump
                node    TYPE i
                list    TYPE i
      CHANGING  ir      TYPE zabap2g_ir=>ty_ir
                context TYPE ty_context.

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
    subroutines( EXPORTING dump = dump root = root CHANGING context = context ).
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
    method_bodies( EXPORTING dump = dump CHANGING ir = ir context = context ).
    flow_close( EXPORTING ir = ir CHANGING context = context ).
    pointer_slots( EXPORTING context = context CHANGING ir = ir ).
    paged_rows( CHANGING ir = ir ).
    slotted_structures( CHANGING ir = ir ).
    refuse( context ).
  ENDMETHOD.

  METHOD classrun.
    DATA context TYPE ty_context.
    DATA entry TYPE zabap2g_dump=>ty_object.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA method TYPE ty_name.
    DATA interface TYPE abap_bool.
    DATA abstract TYPE abap_bool.
    DATA inherits TYPE abap_bool.
    DATA root TYPE i.
    DATA index TYPE i.
    DATA main TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA count TYPE i.
    DATA body TYPE zabap2g_ir=>ty_ids.
    DATA list TYPE i.
    DATA message TYPE string.

    READ TABLE dump-objects INTO entry INDEX object.
    interface = abap_false.
    abstract = abap_false.
    inherits = abap_false.
    LOOP AT dump-attributes INTO attribute.
      IF attribute-object <> object.
        CONTINUE.
      ENDIF.
      CASE attribute-key.
        WHEN `INTERFACE`.
          IF attribute-value = `IF_OO_ADT_CLASSRUN`.
            interface = abap_true.
          ENDIF.
        WHEN `ABSTRACT`.
          IF attribute-value = `X`.
            abstract = abap_true.
          ENDIF.
        WHEN `SUPER`.
          IF attribute-value IS NOT INITIAL.
            inherits = abap_true.
          ENDIF.
        WHEN `METHOD`.
          method-name = to_lower( attribute-value ).
          INSERT method INTO TABLE context-methods.
      ENDCASE.
    ENDLOOP.
    IF interface = abap_false.
      message = |root { entry-name }: a class root must implement IF_OO_ADT_CLASSRUN itself, other classes are not compiled as roots yet|.
      add_finding( EXPORTING finding = message CHANGING context = context ).
      refuse( context ).
    ENDIF.
    IF abstract = abap_true.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { entry-name }: an abstract class cannot be instantiated|.
    ENDIF.

    LOOP AT dump-sources INTO source.
      index = index + 1.
      IF source-object = object AND source-main = abap_true AND context-file = 0.
        root = source-root.
        context-file = index.
      ENDIF.
    ENDLOOP.
    IF root = 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { entry-name }: the class pool has no main source|.
    ENDIF.
    main = find_method( dump = dump node = root name = `IF_OO_ADT_CLASSRUN~MAIN` ).
    IF main = 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |root { entry-name }: METHOD if_oo_adt_classrun~main not found|.
    ENDIF.

    " creating the instance runs constructors; none are compiled yet
    IF inherits = abap_true.
      message = |root { entry-name }: INHERITING FROM is not compiled yet|.
      add_finding( EXPORTING finding = message CHANGING context = context ).
    ENDIF.
    LOOP AT dump-attributes INTO attribute.
      IF attribute-object = object AND attribute-key = `METHOD`
          AND ( attribute-value = `CONSTRUCTOR` OR attribute-value = `CLASS_CONSTRUCTOR` ).
        message = |root { entry-name }: { attribute-value } is not compiled yet|.
        add_finding( EXPORTING finding = message CHANGING context = context ).
      ENDIF.
    ENDLOOP.

    ir-kind = `classrun`.
    ir-name = entry-name.
    context-class = entry-name.
    list = zabap2g_ir=>new_list( CHANGING ir = ir ).
    APPEND list TO ir-blocks.
    " without METHOD and ENDMETHOD
    children = zabap2g_cst=>children( dump = dump node = main ).
    count = lines( children ).
    index = 0.
    LOOP AT children INTO child.
      index = index + 1.
      IF index > 1 AND index < count.
        APPEND child TO body.
      ENDIF.
    ENDLOOP.
    nodes( EXPORTING dump = dump nodes = body list = list CHANGING ir = ir context = context ).
    method_bodies( EXPORTING dump = dump CHANGING ir = ir context = context ).
    flow_close( EXPORTING ir = ir CHANGING context = context ).
    pointer_slots( EXPORTING context = context CHANGING ir = ir ).
    paged_rows( CHANGING ir = ir ).
    slotted_structures( CHANGING ir = ir ).
    refuse( context ).
  ENDMETHOD.

  METHOD find_method.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA implementation TYPE i.
    DATA method_name TYPE i.
    DATA text TYPE string.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level <> `structure`.
      RETURN.
    ENDIF.
    IF row-kind = `Method`.
      implementation = zabap2g_cst=>direct_child( dump = dump node = node level = `statement`
                                                  kind = `MethodImplementation` ).
      IF implementation <> 0.
        method_name = zabap2g_cst=>direct_child( dump = dump node = implementation level = `expression`
                                                 kind = `MethodName` ).
      ENDIF.
      IF method_name <> 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = method_name ).
        IF to_upper( text ) = name.
          id = node.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      id = find_method( dump = dump node = child name = name ).
      IF id <> 0.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_method_nodes.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA implementation TYPE i.
    DATA method_name TYPE i.
    DATA entry TYPE ty_method_node.

    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level <> `structure`.
      RETURN.
    ENDIF.
    IF row-kind = `Method`.
      implementation = zabap2g_cst=>direct_child( dump = dump node = node level = `statement`
                                                  kind = `MethodImplementation` ).
      IF implementation <> 0.
        method_name = zabap2g_cst=>direct_child( dump = dump node = implementation level = `expression`
                                                 kind = `MethodName` ).
      ENDIF.
      IF method_name <> 0.
        entry-root = root.
        entry-name = to_upper( zabap2g_cst=>concat_tokens( dump = dump node = method_name ) ).
        entry-node = node.
        " a name already there stays: the first in the walk wins
        INSERT entry INTO TABLE methods.
        RETURN.
      ENDIF.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      add_method_nodes( EXPORTING dump = dump root = root node = child CHANGING methods = methods ).
    ENDLOOP.
  ENDMETHOD.

  METHOD out_write.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA chain TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA part TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA call TYPE i.
    DATA method_name TYPE i.
    DATA param TYPE i.
    DATA parameter_list TYPE i.
    DATA parameters TYPE zabap2g_ir=>ty_ids.
    DATA parameter TYPE i.
    DATA parameter_name TYPE i.
    DATA parameter_source TYPE i.
    DATA data_node TYPE i.
    DATA name_node TYPE i.
    DATA text TYPE string.
    DATA accepted TYPE abap_bool.
    DATA message TYPE string.
    DATA what TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA value TYPE zabap2g_ir=>ty_source.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |{ text }: only out->write( ... ) is compiled yet|.

    accepted = abap_false.
    children = zabap2g_cst=>children( dump = dump node = node ).
    chain = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `MethodCallChain` ).
    IF chain <> 0 AND lines( children ) = 2.
      parts = chain_parts( dump = dump chain = chain ).
      IF lines( parts ) = 3.
        accepted = abap_true.
        READ TABLE parts INTO part INDEX 1.
        text = zabap2g_cst=>concat_tokens( dump = dump node = part ).
        IF to_lower( text ) <> `out`.
          accepted = abap_false.
        ENDIF.
        READ TABLE parts INTO part INDEX 2.
        IF zabap2g_cst=>concat_tokens( dump = dump node = part ) <> `->`.
          accepted = abap_false.
        ENDIF.
        READ TABLE parts INTO call INDEX 3.
        READ TABLE dump-nodes INTO row INDEX call.
        IF row-level <> `expression`.
          accepted = abap_false.
        ENDIF.
      ENDIF.
    ENDIF.
    IF accepted = abap_true.
      method_name = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodName` ).
      text = ``.
      IF method_name <> 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = method_name ).
      ENDIF.
      IF to_lower( text ) <> `write`.
        accepted = abap_false.
      ENDIF.
    ENDIF.
    IF accepted = abap_true.
      param = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodCallParam` ).
      IF param = 0.
        accepted = abap_false.
      ENDIF.
    ENDIF.
    IF accepted = abap_true.
      data_node = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `Source` ).
      parameter_list = zabap2g_cst=>direct_child( dump = dump node = param level = `expression`
                                                  kind = `ParameterListS` ).
      IF data_node = 0 AND parameter_list <> 0.
        parameters = zabap2g_cst=>children( dump = dump node = parameter_list ).
        LOOP AT parameters INTO parameter.
          READ TABLE dump-nodes INTO row INDEX parameter.
          IF row-level = `expression` AND row-kind = `ParameterS`.
            parameter_name = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression`
                                                        kind = `ParameterName` ).
            parameter_source = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression`
                                                          kind = `Source` ).
            text = ``.
            IF parameter_name <> 0.
              text = zabap2g_cst=>concat_tokens( dump = dump node = parameter_name ).
              text = to_lower( text ).
            ENDIF.
            IF text = `data`.
              data_node = parameter_source.
            ELSEIF text = `name`.
              name_node = parameter_source.
            ENDIF.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF data_node = 0.
        accepted = abap_false.
      ENDIF.
    ENDIF.
    IF accepted = abap_false.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " DATA is TYPE any and is converted to a string by the console; NAME is TYPE string, converted when passed
    statement-kind = `console_write`.
    what = `out->write of`.
    statement-value = source( EXPORTING dump = dump statement = node node = data_node what = what
                              CHANGING ir = ir context = context ).
    IF name_node <> 0.
      what = `out->write name`.
      statement-label = source( EXPORTING dump = dump statement = node node = name_node what = what
                                CHANGING ir = ir context = context ).
      IF statement-label = 0.
        RETURN.
      ENDIF.
    ENDIF.
    IF statement-value = 0.
      RETURN.
    ENDIF.
    " an f or a decimal floating point number can hold an infinity or a NaN, whose output is not specified
    READ TABLE ir-sources INTO value INDEX statement-value.
    IF value-type = `f` OR value-type = `decfloat16` OR value-type = `decfloat34`.
      message = |out->write of { value-type } is not compiled: it can hold an infinity or a NaN, whose output is not specified|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD nodes.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA saved TYPE i.
    DATA built TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA cleared TYPE zabap2g_ir=>ty_statement.

    saved = context-declare.
    built = context-built.
    LOOP AT nodes INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      context-declare = list.
      CLEAR context-built.
      IF row-level = `statement`.
        statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      ELSEIF row-level = `structure`.
        structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      ENDIF.
      " a table given by VALUE is gone behind the statement, and so are its rows for a field symbol or a reference
      LOOP AT context-built INTO id.
        cleared-kind = `clear`.
        cleared-variable = id.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = cleared CHANGING ir = ir ).
      ENDLOOP.
      flow_close( EXPORTING ir = ir CHANGING context = context ).
    ENDLOOP.
    context-declare = saved.
    context-built = built.
  ENDMETHOD.

  METHOD structure.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA message TYPE string.
    DATA flow_loop TYPE ty_flow_loop.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA before TYPE i.
    DATA repeated TYPE abap_bool.

    READ TABLE dump-nodes INTO row INDEX node.
    " a loop of the flow: from its operands to its end, for the positions of pointer_slots
    IF row-kind = `Do` OR row-kind = `Loop` OR row-kind = `While` OR row-kind = `Try`.
      flow_close( EXPORTING ir = ir CHANGING context = context ).
      flow_loop-first = lines( context-units ) + 1.
      before = lines( ir-statements ) + 1.
    ENDIF.
    CASE row-kind.
      WHEN `Any` OR `Normal` OR `Body`.
        children = zabap2g_cst=>children( dump = dump node = node ).
        nodes( EXPORTING dump = dump nodes = children list = list CHANGING ir = ir context = context ).
      WHEN `If`.
        if_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Case`.
        case_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Do`.
        do_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Loop`.
        loop_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `At` OR `AtFirst` OR `AtLast`.
        at_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `While`.
        while_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Try`.
        try_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Types`.
        " TYPES BEGIN OF ... END OF, as TYPES
        RETURN.
      WHEN `Form`.
        " compiled where a PERFORM calls it (method_bodies)
        RETURN.
      WHEN `Statics`.
        static_definition( EXPORTING dump = dump node = node CHANGING context = context ).
        data_structure( EXPORTING dump = dump node = node list = list kind = row-kind
                        CHANGING ir = ir context = context ).
      WHEN `Data`.
        data_structure( EXPORTING dump = dump node = node list = list kind = row-kind
                        CHANGING ir = ir context = context ).
      WHEN `Constants`.
        constant_structure( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN OTHERS.
        " a structure that is not compiled is reported, and then what the blocks inside it lack
        message = |{ row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    ENDCASE.
    IF flow_loop-first <> 0.
      flow_close( EXPORTING ir = ir CHANGING context = context ).
      flow_loop-last = lines( context-units ).
      " a TRY runs again only by RETRY
      repeated = abap_true.
      IF row-kind = `Try`.
        repeated = abap_false.
        LOOP AT ir-statements INTO statement FROM before.
          IF statement-kind = `retry`.
            repeated = abap_true.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF repeated = abap_true.
        APPEND flow_loop TO context-flow_loops.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD blocks_inside.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA list TYPE i.
    DATA loop_key TYPE ty_loop_key.
    DATA count TYPE i.

    " the control levels in a LOOP AT that is not compiled are its own, not those of a loop around it
    APPEND loop_key TO context-loop_keys.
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
    count = lines( context-loop_keys ).
    DELETE context-loop_keys INDEX count.
  ENDMETHOD.

  METHOD statement.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA chain TYPE i.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA from TYPE i.

    from = lines( ir-sources ) + 1.
    READ TABLE dump-nodes INTO row INDEX node.
    CASE row-kind.
      WHEN `Comment` OR `Empty`.
        RETURN.
      WHEN `Type`.
        " TYPES declares a type, which the data objects declared with it carry
        RETURN.
      WHEN `Constant`.
        constant_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Clear` OR `Free`.
        " FREE of an elementary field works as CLEAR
        clear_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        line_target_slots( EXPORTING from = from CHANGING ir = ir ).
      WHEN `Append`.
        row_statement( EXPORTING dump = dump node = node list = list kind = `append`
                       CHANGING ir = ir context = context ).
      WHEN `InsertInternal`.
        row_statement( EXPORTING dump = dump node = node list = list kind = `insert`
                       CHANGING ir = ir context = context ).
      WHEN `Sum`.
        sum_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Collect`.
        collect_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `ReadTable`.
        read_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Split`.
        split_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `SetCountry`.
        set_country_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `ConvertText`.
        convert_text_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Translate`.
        translate_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Condense` OR `Shift` OR `Overlay`.
        characters_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `SetBit` OR `GetBit`.
        bit_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        line_target_slots( EXPORTING from = from CHANGING ir = ir ).
      WHEN `Describe`.
        describe_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Concatenate`.
        joining_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Find` OR `Replace`.
        search_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `OpenDataset` OR `ReadDataset` OR `Transfer` OR `CloseDataset`.
        dataset_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `ModifyInternal`.
        modify_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `DeleteInternal`.
        delete_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Sort`.
        sort_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Data`.
        data( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Static`.
        static_definition( EXPORTING dump = dump node = node CHANGING context = context ).
        data( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Perform`.
        perform_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `FieldSymbol`.
        field_symbol_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Assign` OR `Unassign`.
        assign_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `GetReference`.
        get_reference_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Move` OR `Compute`.
        move( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        line_target_slots( EXPORTING from = from CHANGING ir = ir ).
      WHEN `MoveCorresponding`.
        corresponding_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Add`.
        calculation_statement( EXPORTING dump = dump node = node list = list op = `+` words = ` ADD TO`
                               form = `ADD source TO target`
                               CHANGING ir = ir context = context ).
      WHEN `Subtract`.
        calculation_statement( EXPORTING dump = dump node = node list = list op = `-` words = ` SUBTRACT FROM`
                               form = `SUBTRACT source FROM target`
                               CHANGING ir = ir context = context ).
      WHEN `Multiply`.
        calculation_statement( EXPORTING dump = dump node = node list = list op = `*` words = ` MULTIPLY BY`
                               form = `MULTIPLY target BY source`
                               CHANGING ir = ir context = context ).
      WHEN `Divide`.
        calculation_statement( EXPORTING dump = dump node = node list = list op = `/` words = ` DIVIDE BY`
                               form = `DIVIDE target BY source`
                               CHANGING ir = ir context = context ).
      WHEN `Assert`.
        assert_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Exit` OR `Continue` OR `Check` OR `Return`.
        leave_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Raise`.
        raise_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      WHEN `Retry`.
        statement-kind = `retry`.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      WHEN `Report` OR `Write` OR `Call`.
        " REPORT and WRITE are statements of a report, out->write( ) one of a class root
        chain = 0.
        IF row-kind = `Call`.
          IF super_constructor( EXPORTING dump = dump node = node CHANGING context = context ) = abap_true.
            RETURN.
          ENDIF.
          chain = call_chain( dump = dump node = node context = context ).
        ENDIF.
        IF chain <> 0.
          call_statement( EXPORTING dump = dump node = node chain = chain list = list CHANGING ir = ir context = context ).
        ELSEIF ir-kind = `report` AND row-kind = `Report`.
          report_statement( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        ELSEIF ir-kind = `report` AND row-kind = `Write`.
          write( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        ELSEIF ir-kind = `classrun` AND row-kind = `Call`.
          out_write( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        ELSE.
          message = |statement { row-kind } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        ENDIF.
      WHEN OTHERS.
        message = |statement { row-kind } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
    ENDCASE.
    written_statements( EXPORTING list = list from = from CHANGING ir = ir ).
  ENDMETHOD.

  METHOD body.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.

    id = zabap2g_ir=>new_list( CHANGING ir = ir ).
    inner = zabap2g_cst=>direct_child( dump = dump node = node level = `structure` kind = `Body` ).
    IF inner = 0.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = inner ).
    nodes( EXPORTING dump = dump nodes = children list = id CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD loop_body.
    context-loops = context-loops + 1.
    " a later pass can be in another control level than the first one
    set_level( EXPORTING level = 0 CHANGING context = context ).
    id = body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    context-loops = context-loops - 1.
  ENDMETHOD.

  METHOD if_structure.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA clause TYPE i.
    DATA otherwise TYPE i.
    DATA link TYPE i.

    statement-kind = `if`.
    clause = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `If` ).
    branch-condition = statement_condition( EXPORTING dump = dump statement = clause CHANGING ir = ir context = context ).
    branch-body = body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    link = statement-branches.
    zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = link ).
    statement-branches = link.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND row-kind = `ElseIf`.
        clause = zabap2g_cst=>direct_child( dump = dump node = child level = `statement` kind = `ElseIf` ).
        branch-condition = statement_condition( EXPORTING dump = dump statement = clause
                                                CHANGING ir = ir context = context ).
        branch-body = body( EXPORTING dump = dump node = child CHANGING ir = ir context = context ).
        link = statement-branches.
        zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = link ).
        statement-branches = link.
      ENDIF.
    ENDLOOP.
    otherwise = zabap2g_cst=>direct_child( dump = dump node = node level = `structure` kind = `Else` ).
    IF otherwise <> 0.
      statement-otherwise = body( EXPORTING dump = dump node = otherwise CHANGING ir = ir context = context ).
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD case_structure.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA case_node TYPE i.
    DATA source_node TYPE i.
    DATA when_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA normals TYPE zabap2g_ir=>ty_ids.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA part TYPE i.
    DATA value TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA link TYPE i.

    statement-kind = `case`.
    case_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `Case` ).
    source_node = zabap2g_cst=>direct_child( dump = dump node = case_node level = `expression` kind = `Source` ).
    statement-value = case_operand( EXPORTING dump = dump statement = case_node node = source_node
                                    CHANGING ir = ir context = context ).
    statement-value = operand_once( EXPORTING dump = dump statement = case_node id = statement-value list = list
                                              context = context
                                    CHANGING ir = ir ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND row-kind = `Normal`.
        APPEND child TO normals.
      ENDIF.
    ENDLOOP.
    statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    nodes( EXPORTING dump = dump nodes = normals list = statement-body CHANGING ir = ir context = context ).

    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `statement` AND row-kind <> `Comment` AND row-kind <> `Empty` AND row-kind <> `Case`
          AND row-kind <> `EndCase`.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |{ text }: not compiled in CASE yet|.
        not_compiled( EXPORTING dump = dump node = child message = message CHANGING context = context ).
      ELSEIF row-level = `structure` AND row-kind = `When`.
        when_node = zabap2g_cst=>direct_child( dump = dump node = child level = `statement` kind = `When` ).
        IF when_node = 0.
          " WHEN OTHERS
          statement-otherwise = body( EXPORTING dump = dump node = child CHANGING ir = ir context = context ).
        ELSE.
          " the values: the Source of WHEN and that of each OR
          CLEAR values.
          parts = zabap2g_cst=>children( dump = dump node = when_node ).
          LOOP AT parts INTO part.
            READ TABLE dump-nodes INTO inner INDEX part.
            IF inner-level = `expression` AND inner-kind = `Source`.
              APPEND part TO values.
            ELSEIF inner-level = `expression` AND inner-kind = `Or`.
              value = zabap2g_cst=>direct_child( dump = dump node = part level = `expression` kind = `Source` ).
              APPEND value TO values.
            ENDIF.
          ENDLOOP.
          CLEAR branch.
          branch-condition = when_condition( EXPORTING dump = dump statement = when_node operand = statement-value
                                                       values = values
                                             CHANGING ir = ir context = context ).
          branch-body = body( EXPORTING dump = dump node = child CHANGING ir = ir context = context ).
          link = statement-branches.
          zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = link ).
          statement-branches = link.
        ENDIF.
      ENDIF.
    ENDLOOP.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD when_condition.
    DATA node TYPE i.
    DATA value TYPE i.
    DATA next TYPE i.
    DATA last TYPE i.
    DATA kind TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA operand_source TYPE zabap2g_ir=>ty_source.
    DATA compared TYPE zabap2g_ir=>ty_source.
    DATA comparison TYPE zabap2g_ir=>ty_condition.
    DATA previous TYPE zabap2g_ir=>ty_condition.

    id = 0.
    LOOP AT values INTO node.
      value = whole_comparand( EXPORTING dump = dump statement = statement node = node
                               CHANGING ir = ir context = context ).
      IF operand = 0 OR value = 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO operand_source INDEX operand.
      READ TABLE ir-sources INTO compared INDEX value.
      kind = `compare`.
      IF operand_source-kind = `result` AND compared-type = `utclong`.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |WHEN { text }: a utclong against an arithmetic expression is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        CONTINUE.
      ENDIF.
      " a structure, a table or a data reference on either side compares as in IF operand = value
      IF operand_source-type = `structure` OR operand_source-type = `table` OR operand_source-type = `dref`
          OR compared-type = `structure` OR compared-type = `table` OR compared-type = `dref`.
        kind = structure_comparison( EXPORTING dump = dump statement = statement ir = ir a = operand b = value
                                     CHANGING context = context ).
        IF kind IS INITIAL.
          CONTINUE.
        ENDIF.
      ENDIF.
      CLEAR comparison.
      comparison-kind = kind.
      comparison-op = `=`.
      comparison-left = operand.
      comparison-right = value.
      next = zabap2g_ir=>add_condition( EXPORTING condition = comparison CHANGING ir = ir ).
      IF last = 0.
        id = next.
      ELSE.
        READ TABLE ir-conditions INTO previous INDEX last.
        previous-next = next.
        MODIFY ir-conditions FROM previous INDEX last.
      ENDIF.
      last = next.
    ENDLOOP.
  ENDMETHOD.

  METHOD operand_once.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA moves TYPE i.

    new_id = id.
    IF id = 0 OR context-declare = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    CASE value-kind.
      WHEN `substring` OR `function` OR `result` OR `conversion` OR `bit_expression`.
        " a temporary in front of the statement
        RETURN.
    ENDCASE.
    moves = list.
    new_id = freeze_source( EXPORTING dump = dump statement = statement id = id row = 0 list = context-declare
                                      pass = `once`
                            CHANGING ir = ir moves = moves ).
  ENDMETHOD.

  METHOD case_operand.
    DATA result TYPE zabap2g_ir=>ty_source.

    IF is_calculation( dump = dump node = node ) = abap_false.
      id = whole_comparand( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    id = 0.
    result-kind = `result`.
    result-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                    CHANGING ir = ir context = context ).
    IF result-expression = 0.
      RETURN.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD comparand.
    DATA what TYPE string VALUE `comparison of`.

    IF is_data_object_function( dump = dump node = node ) = abap_true.
      id = data_object_function( EXPORTING dump = dump statement = statement node = node
                                 CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    id = source( EXPORTING dump = dump statement = statement node = node what = what CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD do_structure.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA do_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA times TYPE i.
    DATA third TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA what TYPE string VALUE `DO`.

    statement-kind = `do`.
    do_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `Do` ).
    children = zabap2g_cst=>children( dump = dump node = do_node ).
    READ TABLE children INTO times INDEX 2.
    READ TABLE children INTO third INDEX 3.
    CLEAR row.
    IF times <> 0.
      READ TABLE dump-nodes INTO row INDEX times.
    ENDIF.
    IF lines( children ) = 4 AND upper_text( dump = dump node = third ) = `TIMES`
        AND row-level = `expression` AND row-kind = `Source`.
      IF is_arithmetic( dump = dump node = times ) = abap_true.
        " calculated as for an i result field
        statement-expression = arithmetic( EXPORTING dump = dump statement = do_node node = times
                                           CHANGING ir = ir context = context ).
      ELSE.
        statement-value = source( EXPORTING dump = dump statement = do_node node = times what = what
                                  CHANGING ir = ir context = context ).
      ENDIF.
    ELSEIF lines( children ) <> 2.
      text = zabap2g_cst=>concat_tokens( dump = dump node = do_node ).
      message = |{ text }: only DO and DO n TIMES are compiled yet, not VARYING|.
      not_compiled( EXPORTING dump = dump node = do_node message = message CHANGING context = context ).
    ENDIF.
    statement-body = loop_body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD while_structure.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA while_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA text TYPE string.
    DATA message TYPE string.

    statement-kind = `while`.
    while_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `While` ).
    children = zabap2g_cst=>children( dump = dump node = while_node ).
    IF lines( children ) <> 3.
      text = zabap2g_cst=>concat_tokens( dump = dump node = while_node ).
      message = |{ text }: VARY is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = while_node message = message CHANGING context = context ).
    ENDIF.
    statement-condition = statement_condition( EXPORTING dump = dump statement = while_node
                                               CHANGING ir = ir context = context ).
    statement-body = loop_body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD try_structure.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA cleanup TYPE i.
    DATA cleanup_node TYPE i.
    DATA message TYPE string.
    DATA link TYPE i.

    statement-kind = `try`.
    " RETRY runs the block again, also in another control level
    set_level( EXPORTING level = 0 CHANGING context = context ).
    statement-body = body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND row-kind = `Catch`.
        link = statement-branches.
        catch_clause( EXPORTING dump = dump node = child
                      CHANGING ir = ir context = context first = link ).
        statement-branches = link.
      ENDIF.
    ENDLOOP.
    cleanup = zabap2g_cst=>direct_child( dump = dump node = node level = `structure` kind = `Cleanup` ).
    IF cleanup <> 0.
      cleanup_node = zabap2g_cst=>direct_child( dump = dump node = cleanup level = `statement` kind = `Cleanup` ).
      IF zabap2g_cst=>direct_child( dump = dump node = cleanup_node level = `expression` kind = `Target` ) <> 0.
        message = `CLEANUP INTO is not compiled yet`.
        not_compiled( EXPORTING dump = dump node = cleanup_node message = message CHANGING context = context ).
      ENDIF.
      statement-otherwise = body( EXPORTING dump = dump node = cleanup CHANGING ir = ir context = context ).
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD catch_clause.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA catch_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA message TYPE string.
    DATA classes TYPE ty_names.
    DATA caught TYPE ty_name.
    DATA unwind TYPE abap_bool.
    DATA target_node TYPE i.
    DATA text TYPE string.
    DATA reference TYPE zabap2g_ir=>ty_source.
    DATA class TYPE zabap2g_ir=>ty_class.

    catch_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `Catch` ).
    children = zabap2g_cst=>children( dump = dump node = catch_node ).
    unwind = abap_false.
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token` AND upper_text( dump = dump node = child ) = `UNWIND`.
        unwind = abap_true.
      ENDIF.
    ENDLOOP.
    IF unwind = abap_true.
      message = `CATCH BEFORE UNWIND is not compiled yet`.
      not_compiled( EXPORTING dump = dump node = catch_node message = message CHANGING context = context ).
    ENDIF.
    target_node = zabap2g_cst=>direct_child( dump = dump node = catch_node level = `expression` kind = `Target` ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `ClassName`.
        name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        catch_classes( EXPORTING dump = dump statement = catch_node name = name
                       CHANGING context = context classes = classes ).
      ENDIF.
    ENDLOOP.
    IF target_node <> 0.
      " the reference is set only by the clause that catches, so it is of the one class caught: the object is that
      " class's instance
      text = zabap2g_cst=>concat_tokens( dump = dump node = target_node ).
      message = |CATCH ... INTO { text }: only a reference to the one class caught, which has no subclasses, is compiled yet|.
      READ TABLE dump-nodes INTO row INDEX target_node.
      IF is_simple_name( text ) = abap_false.
        message = |CATCH ... INTO { text }: only a reference variable is compiled as the target yet|.
        not_compiled( EXPORTING dump = dump node = catch_node message = message CHANGING context = context ).
      ELSE.
        branch-target = reference_variable( EXPORTING dump = dump statement = catch_node token = row-first
                                            CHANGING ir = ir context = context ).
      ENDIF.
      IF branch-target <> 0.
        READ TABLE ir-sources INTO reference INDEX branch-target.
        READ TABLE ir-classes INTO class INDEX reference-class.
        LOOP AT classes INTO caught.
          IF caught-name <> class-name.
            not_compiled( EXPORTING dump = dump node = catch_node message = message CHANGING context = context ).
            EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
    branch-body = body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    branch-classes = ``.
    LOOP AT classes INTO caught.
      IF branch-classes IS INITIAL.
        branch-classes = caught-name.
      ELSE.
        branch-classes = |{ branch-classes },{ caught-name }|.
      ENDIF.
    ENDLOOP.
    zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = first ).
  ENDMETHOD.

  METHOD catch_classes.
    DATA parents TYPE ty_classes.
    DATA parent TYPE ty_class.
    DATA ancestor TYPE ty_class.
    DATA entry TYPE zabap2g_dump=>ty_object.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA object TYPE i.
    DATA upper TYPE string.
    DATA current TYPE string.
    DATA seen TYPE ty_names.
    DATA visited TYPE ty_name.
    DATA caught TYPE ty_name.
    DATA message TYPE string.
    DATA found TYPE abap_bool.

    upper = to_upper( name ).
    object = 0.
    LOOP AT dump-objects INTO entry.
      object = object + 1.
      IF entry-type = `CLAS`.
        CLEAR parent.
        parent-name = entry-name.
        LOOP AT dump-attributes INTO attribute.
          IF attribute-object = object AND attribute-key = `SUPER` AND parent-super IS INITIAL.
            parent-super = attribute-value.
          ENDIF.
        ENDLOOP.
        INSERT parent INTO TABLE parents.
      ENDIF.
    ENDLOOP.
    READ TABLE parents WITH TABLE KEY name = upper TRANSPORTING NO FIELDS.
    IF sy-subrc <> 0.
      message = |CATCH { name }: only global exception classes are compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " a class is caught when the class named is among its ancestors, itself included
    LOOP AT parents INTO parent.
      CLEAR seen.
      found = abap_false.
      current = parent-name.
      WHILE current IS NOT INITIAL.
        READ TABLE seen WITH TABLE KEY name = current TRANSPORTING NO FIELDS.
        IF sy-subrc = 0.
          EXIT.
        ENDIF.
        visited-name = current.
        INSERT visited INTO TABLE seen.
        IF current = upper.
          found = abap_true.
          EXIT.
        ENDIF.
        READ TABLE parents INTO ancestor WITH TABLE KEY name = current.
        IF sy-subrc = 0.
          current = ancestor-super.
        ELSE.
          current = ``.
        ENDIF.
      ENDWHILE.
      IF found = abap_true.
        caught-name = parent-name.
        INSERT caught INTO TABLE classes.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD leave_statement.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA cond TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    READ TABLE dump-nodes INTO row INDEX node.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    IF row-kind = `Check`.
      cond = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Cond` ).
      IF cond = 0.
        message = |{ text }: only CHECK <condition>. is compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      statement-kind = `check`.
      statement-condition = condition( EXPORTING dump = dump statement = node cond = cond
                                       CHANGING ir = ir context = context ).
      IF context-loops = 0.
        statement-leaves = `block`.
      ELSE.
        statement-leaves = `pass`.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) <> 2.
      message = |{ text }: no additions are compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF row-kind = `Continue`.
      " outside a loop, a syntax error of abaplint
      statement-kind = `continue`.
    ELSEIF row-kind = `Exit` AND context-loops > 0.
      statement-kind = `exit`.
    ELSE.
      statement-kind = `return`.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD assert_statement.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA second TYPE i.
    DATA cond TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    cond = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Cond` ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO second INDEX 2.
    IF cond = 0 OR lines( children ) <> 3 OR second <> cond.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only ASSERT <condition>. is compiled yet, no additions|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    statement-kind = `assert`.
    statement-condition = condition( EXPORTING dump = dump statement = node cond = cond
                                     CHANGING ir = ir context = context ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD statement_condition.
    DATA cond TYPE i.

    cond = zabap2g_cst=>direct_child( dump = dump node = statement level = `expression` kind = `Cond` ).
    id = condition( EXPORTING dump = dump statement = statement cond = cond CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD condition.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA joiners TYPE ty_strings.
    DATA items TYPE zabap2g_ir=>ty_ids.
    DATA next_items TYPE zabap2g_ir=>ty_ids.
    DATA next_joiners TYPE ty_strings.
    DATA levels TYPE ty_strings.
    DATA level TYPE string.
    DATA joiner TYPE string.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA part TYPE i.
    DATA inner TYPE i.
    DATA item TYPE i.
    DATA last TYPE i.
    DATA index TYPE i.
    DATA nots TYPE i.
    DATA failed TYPE abap_bool.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = cond ).
    children = zabap2g_cst=>children( dump = dump node = cond ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND ( row-kind = `Compare` OR row-kind = `CondSub` OR row-kind = `ComponentCompare`
          OR row-kind = `ComponentCondSub` ).
        APPEND child TO parts.
      ELSE.
        word = upper_text( dump = dump node = child ).
        IF word <> `AND` AND word <> `OR` AND word <> `EQUIV`.
          word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          internal_error( dump = dump node = statement message = |{ text }: unexpected { word }| ).
        ENDIF.
        word = to_lower( word ).
        APPEND word TO joiners.
      ENDIF.
    ENDLOOP.
    index = lines( joiners ) + 1.
    IF lines( parts ) <> index.
      internal_error( dump = dump node = statement message = |{ text }: malformed logical expression| ).
    ENDIF.

    " every part is lowered, also after one that is not compiled
    failed = abap_false.
    LOOP AT parts INTO part.
      READ TABLE dump-nodes INTO row INDEX part.
      IF row-kind = `Compare` OR row-kind = `ComponentCompare`.
        item = compare_expression( EXPORTING dump = dump statement = statement node = part
                                   CHANGING ir = ir context = context ).
      ELSE.
        IF row-kind = `ComponentCondSub`.
          inner = zabap2g_cst=>direct_child( dump = dump node = part level = `expression` kind = `ComponentCond` ).
        ELSE.
          inner = zabap2g_cst=>direct_child( dump = dump node = part level = `expression` kind = `Cond` ).
        ENDIF.
        IF inner = 0.
          text = zabap2g_cst=>concat_tokens( dump = dump node = part ).
          internal_error( dump = dump node = statement message = |{ text }: malformed parenthesized condition| ).
        ENDIF.
        item = condition( EXPORTING dump = dump statement = statement cond = inner CHANGING ir = ir context = context ).
        nots = leading_nots( dump = dump node = part ).
        item = negate( EXPORTING condition = item nots = nots CHANGING ir = ir ).
      ENDIF.
      IF item = 0.
        failed = abap_true.
      ENDIF.
      APPEND item TO items.
    ENDLOOP.
    IF failed = abap_true.
      RETURN.
    ENDIF.

    " one level of priority at a time: the operands joined by it are folded from the left
    APPEND `and` TO levels.
    APPEND `or` TO levels.
    APPEND `equiv` TO levels.
    LOOP AT levels INTO level.
      CLEAR next_items.
      CLEAR next_joiners.
      READ TABLE items INTO item INDEX 1.
      APPEND item TO next_items.
      index = 1.
      LOOP AT joiners INTO joiner.
        index = index + 1.
        READ TABLE items INTO item INDEX index.
        IF joiner = level.
          last = lines( next_items ).
          READ TABLE next_items INTO part INDEX last.
          part = join( EXPORTING kind = level left = part right = item CHANGING ir = ir ).
          MODIFY next_items FROM part INDEX last.
        ELSE.
          APPEND joiner TO next_joiners.
          APPEND item TO next_items.
        ENDIF.
      ENDLOOP.
      items = next_items.
      joiners = next_joiners.
    ENDLOOP.
    READ TABLE items INTO id INDEX 1.
  ENDMETHOD.

  METHOD compare_expression.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA rest TYPE zabap2g_ir=>ty_ids.
    DATA sources TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA operator TYPE i.
    DATA left TYPE i.
    DATA middle TYPE i.
    DATA right TYPE i.
    DATA low TYPE i.
    DATA high TYPE i.
    DATA nots TYPE i.
    DATA first TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA operator_row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA word TYPE string.
    DATA op TYPE string.
    DATA message TYPE string.
    DATA between TYPE abap_bool.
    DATA ranges TYPE abap_bool.
    DATA negated TYPE abap_bool.
    DATA initial TYPE abap_bool.
    DATA operates TYPE abap_bool.
    DATA assigned TYPE abap_bool.
    DATA bound TYPE abap_bool.
    DATA symbol TYPE i.
    DATA symbol_children TYPE zabap2g_ir=>ty_ids.
    DATA symbol_parts TYPE i.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA source_row TYPE zabap2g_ir=>ty_source.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    nots = leading_nots( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    between = abap_false.
    negated = abap_false.
    first = nots + 1.
    LOOP AT children INTO child FROM first.
      APPEND child TO rest.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND ( row-kind = `Source` OR row-kind = `ComponentChainSimple` ).
        APPEND child TO sources.
      ELSEIF row-level = `expression` AND row-kind = `SourceFieldSymbolChain`.
        symbol = child.
        symbol_children = zabap2g_cst=>children( dump = dump node = child ).
        symbol_parts = lines( symbol_children ).
      ELSEIF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        IF word = `BETWEEN`.
          between = abap_true.
        ELSEIF word = `IN`.
          ranges = abap_true.
        ELSEIF word = `INITIAL`.
          initial = abap_true.
        ELSEIF word = `ASSIGNED`.
          assigned = abap_true.
        ELSEIF word = `BOUND`.
          bound = abap_true.
        ELSEIF word = `NOT`.
          negated = abap_true.
        ENDIF.
      ENDIF.
    ENDLOOP.
    READ TABLE rest INTO operator INDEX 2.
    CLEAR operator_row.
    IF operator <> 0.
      READ TABLE dump-nodes INTO operator_row INDEX operator.
    ENDIF.

    IF lines( rest ) = 3 AND lines( sources ) = 2 AND operator_row-level = `expression`
        AND operator_row-kind = `CompareOperator`.
      word = upper_text( dump = dump node = operator ).
      CASE word.
        WHEN `=` OR `EQ`.
          op = `=`.
        WHEN `<>` OR `NE` OR `><`.
          op = `<>`.
        WHEN `<` OR `LT`.
          op = `<`.
        WHEN `>` OR `GT`.
          op = `>`.
        WHEN `<=` OR `LE` OR `=<`.
          op = `<=`.
        WHEN `>=` OR `GE` OR `=>`.
          op = `>=`.
        WHEN `CO` OR `CN` OR `CA` OR `NA` OR `CS` OR `NS` OR `CP` OR `NP` OR `BYTE-CO` OR `BYTE-CN` OR `BYTE-CA`
            OR `BYTE-NA` OR `BYTE-CS` OR `BYTE-NS` OR `O` OR `Z` OR `M`.
          op = word.
          operates = abap_true.
        WHEN OTHERS.
          word = zabap2g_cst=>concat_tokens( dump = dump node = operator ).
          message = |{ text }: the operator { word } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
      READ TABLE sources INTO left INDEX 1.
      READ TABLE sources INTO right INDEX 2.
      IF operates = abap_true.
        id = operation( EXPORTING dump = dump statement = statement op = op left = left right = right
                        CHANGING ir = ir context = context ).
      ELSE.
        id = comparison( EXPORTING dump = dump statement = statement op = op left = left right = right
                         CHANGING ir = ir context = context ).
      ENDIF.
    ELSEIF lines( sources ) = 3 AND between = abap_true.
      READ TABLE sources INTO middle INDEX 1.
      READ TABLE sources INTO low INDEX 2.
      READ TABLE sources INTO high INDEX 3.
      IF is_calculation( dump = dump node = middle ) = abap_true OR is_calculation( dump = dump node = low ) = abap_true
          OR is_calculation( dump = dump node = high ) = abap_true.
        " the three share one calculation type
        condition-kind = `between_calc`.
        condition-left = calc_operand( EXPORTING dump = dump statement = statement node = middle
                                       CHANGING ir = ir context = context ).
        condition-right = calc_operand( EXPORTING dump = dump statement = statement node = low
                                        CHANGING ir = ir context = context ).
        condition-high = calc_operand( EXPORTING dump = dump statement = statement node = high
                                       CHANGING ir = ir context = context ).
        IF condition-left = 0 OR condition-right = 0 OR condition-high = 0.
          RETURN.
        ENDIF.
        id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
      ELSE.
        " operand >= low AND operand <= high: high is not evaluated when operand is less than low
        left = comparison( EXPORTING dump = dump statement = statement op = `>=` left = middle right = low
                           CHANGING ir = ir context = context ).
        right = comparison( EXPORTING dump = dump statement = statement op = `<=` left = middle right = high
                            CHANGING ir = ir context = context ).
        IF left = 0 OR right = 0.
          RETURN.
        ENDIF.
        id = join( EXPORTING kind = `and` left = left right = right CHANGING ir = ir ).
      ENDIF.
      IF negated = abap_true.
        id = negate( EXPORTING condition = id nots = 1 CHANGING ir = ir ).
      ENDIF.
    ELSEIF lines( sources ) = 2 AND ranges = abap_true.
      READ TABLE sources INTO left INDEX 1.
      READ TABLE sources INTO right INDEX 2.
      id = in_condition( EXPORTING dump = dump statement = statement left = left right = right
                         CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
      IF negated = abap_true.
        id = negate( EXPORTING condition = id nots = 1 CHANGING ir = ir ).
      ENDIF.
    ELSEIF lines( sources ) = 1 AND initial = abap_true.
      READ TABLE sources INTO left INDEX 1.
      condition-kind = `initial`.
      condition-left = whole_comparand( EXPORTING dump = dump statement = statement node = left
                                        CHANGING ir = ir context = context ).
      IF condition-left = 0.
        RETURN.
      ENDIF.
      id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
      IF negated = abap_true.
        id = negate( EXPORTING condition = id nots = 1 CHANGING ir = ir ).
      ENDIF.
    ELSEIF lines( sources ) = 1 AND bound = abap_true.
      " dref IS BOUND
      READ TABLE sources INTO left INDEX 1.
      condition-kind = `bound`.
      condition-left = whole_comparand( EXPORTING dump = dump statement = statement node = left
                                        CHANGING ir = ir context = context ).
      IF condition-left = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO source_row INDEX condition-left.
      IF source_row-type <> `dref`.
        message = |{ text }: IS BOUND is compiled only of a data reference yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
      IF negated = abap_true.
        id = negate( EXPORTING condition = id nots = 1 CHANGING ir = ir ).
      ENDIF.
    ELSEIF symbol <> 0 AND assigned = abap_true AND symbol_parts = 1.
      " <fs> IS ASSIGNED
      READ TABLE dump-nodes INTO row INDEX symbol.
      condition-kind = `assigned`.
      condition-left = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                                    CHANGING ir = ir context = context ).
      IF condition-left = 0.
        RETURN.
      ENDIF.
      id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
      IF negated = abap_true.
        id = negate( EXPORTING condition = id nots = 1 CHANGING ir = ir ).
      ENDIF.
    ELSEIF lines( rest ) = 1 AND lines( sources ) = 0.
      " a predicate function; a predicative method call is not compiled yet
      READ TABLE rest INTO child INDEX 1.
      READ TABLE dump-nodes INTO row INDEX child.
      CLEAR word.
      IF row-level = `expression` AND row-kind = `MethodCallChain`.
        word = call_name( dump = dump node = child ).
      ENDIF.
      IF word <> `contains` AND word <> `contains_any_of` AND word <> `contains_any_not_of`
          AND word <> `line_exists`.
        message = |{ text }: a predicative method call is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      condition-kind = `predicate`.
      IF word = `line_exists`.
        condition-left = table_function( EXPORTING dump = dump statement = statement node = child name = word
                                         CHANGING ir = ir context = context ).
      ELSE.
        condition-left = string_function( EXPORTING dump = dump statement = statement node = child name = word
                                          CHANGING ir = ir context = context ).
      ENDIF.
      IF condition-left = 0.
        RETURN.
      ENDIF.
      id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
    ELSE.
      message = |{ text }: this predicate is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    id = negate( EXPORTING condition = id nots = nots CHANGING ir = ir ).
  ENDMETHOD.

  METHOD comparison.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA a TYPE i.
    DATA b TYPE i.

    id = 0.
    IF is_calculation( dump = dump node = left ) = abap_true OR is_calculation( dump = dump node = right ) = abap_true.
      a = calc_operand( EXPORTING dump = dump statement = statement node = left CHANGING ir = ir context = context ).
      b = calc_operand( EXPORTING dump = dump statement = statement node = right CHANGING ir = ir context = context ).
      condition-kind = `compare_calc`.
    ELSE.
      a = whole_comparand( EXPORTING dump = dump statement = statement node = left
                           CHANGING ir = ir context = context ).
      b = whole_comparand( EXPORTING dump = dump statement = statement node = right
                           CHANGING ir = ir context = context ).
      IF a <> 0 AND b <> 0.
        condition-kind = structure_comparison( EXPORTING dump = dump statement = statement ir = ir a = a b = b
                                               CHANGING context = context ).
      ENDIF.
    ENDIF.
    IF a = 0 OR b = 0 OR condition-kind IS INITIAL.
      RETURN.
    ENDIF.
    IF condition-kind = `compare_ref` AND op <> `=` AND op <> `<>`.
      not_compiled( EXPORTING dump = dump node = statement message = |data references are compared only with = and <> yet|
                    CHANGING context = context ).
      RETURN.
    ENDIF.
    condition-op = op.
    condition-left = a.
    condition-right = b.
    id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
  ENDMETHOD.

  METHOD in_condition.
    DATA a TYPE i.
    DATA r TYPE i.
    DATA row TYPE i.
    DATA sign TYPE i.
    DATA option TYPE i.
    DATA low TYPE i.
    DATA high TYPE i.
    DATA part TYPE i.
    DATA last TYPE i.
    DATA first TYPE i.
    DATA index TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA previous TYPE zabap2g_ir=>ty_condition.
    DATA fails TYPE abap_bool.

    id = 0.
    " the operand is evaluated once, also for a table without rows
    IF is_calculation( dump = dump node = left ) = abap_true.
      a = case_operand( EXPORTING dump = dump statement = statement node = left CHANGING ir = ir context = context ).
    ELSE.
      a = whole_comparand( EXPORTING dump = dump statement = statement node = left CHANGING ir = ir context = context ).
    ENDIF.
    r = whole_comparand( EXPORTING dump = dump statement = statement node = right CHANGING ir = ir context = context ).
    IF a = 0 OR r = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX r.
    IF table_source-type = `table`.
      READ TABLE ir-tables INTO table_row INDEX table_source-table.
      LOOP AT ir-components INTO component WHERE structure = table_row-row_structure.
        APPEND component-name TO names.
      ENDLOOP.
    ENDIF.
    IF table_source-type <> `table` OR table_row-row_type <> `structure` OR lines( names ) <> 4.
      text = zabap2g_cst=>concat_tokens( dump = dump node = right ).
      message = |IN { text }: a ranges table is a table of rows of four components|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " the variable that stands for the row compared, as the row of WHERE does
    row_source-kind = `variable`.
    row_source-type = `structure`.
    row_source-structure = table_row-row_structure.
    row_source-name = |%range{ lines( ir-sources ) }|.
    row = zabap2g_ir=>add_source( EXPORTING source = row_source CHANGING ir = ir ).
    LOOP AT names INTO name.
      part = path_source( EXPORTING base = row path = name offset = `` length = `` CHANGING ir = ir ).
      APPEND part TO parts.
    ENDLOOP.
    READ TABLE parts INTO sign INDEX 1.
    READ TABLE parts INTO option INDEX 2.
    READ TABLE parts INTO low INDEX 3.
    READ TABLE parts INTO high INDEX 4.
    " the sign and the option, then the comparisons by EQ, GT, LT, BT and CP (abap.InTable)
    condition-kind = `in_parts`.
    condition-left = sign.
    condition-right = option.
    first = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
    CLEAR parts.
    APPEND first TO parts.
    part = in_comparison( EXPORTING dump = dump statement = statement op = `=` a = a b = low
                          CHANGING ir = ir context = context ).
    APPEND part TO parts.
    part = in_comparison( EXPORTING dump = dump statement = statement op = `>` a = a b = low
                          CHANGING ir = ir context = context ).
    APPEND part TO parts.
    part = in_comparison( EXPORTING dump = dump statement = statement op = `<` a = a b = low
                          CHANGING ir = ir context = context ).
    APPEND part TO parts.
    " a BETWEEN low AND high: high is not compared where a is below low
    last = in_comparison( EXPORTING dump = dump statement = statement op = `>=` a = a b = low
                          CHANGING ir = ir context = context ).
    part = in_comparison( EXPORTING dump = dump statement = statement op = `<=` a = a b = high
                          CHANGING ir = ir context = context ).
    IF last <> 0 AND part <> 0.
      part = join( EXPORTING kind = `and` left = last right = part CHANGING ir = ir ).
    ELSE.
      part = 0.
    ENDIF.
    APPEND part TO parts.
    " CP: a flat character-like structure as a c field of its length, any other structure not character-like
    CLEAR condition.
    condition-kind = `in_pattern`.
    condition-left = character_view( EXPORTING id = a CHANGING ir = ir ).
    condition-right = character_view( EXPORTING id = low CHANGING ir = ir ).
    condition-high = character_view( EXPORTING id = high CHANGING ir = ir ).
    fails = abap_false.
    READ TABLE ir-sources INTO view INDEX condition-left.
    IF view-type = `structure` OR view-type = `table` OR view-type = `dref` OR view-type = `ref`.
      fails = abap_true.
    ENDIF.
    READ TABLE ir-sources INTO view INDEX condition-right.
    IF view-type = `structure` OR view-type = `table` OR view-type = `dref` OR view-type = `ref`.
      fails = abap_true.
    ENDIF.
    IF fails = abap_true.
      CLEAR condition.
      condition-kind = `in_fail`.
      condition-op = `UC_OBJECTS_NOT_CHARLIKE`.
    ENDIF.
    part = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
    APPEND part TO parts.
    LOOP AT parts INTO part.
      IF part = 0.
        RETURN.
      ENDIF.
    ENDLOOP.
    " the six chained by next
    LOOP AT parts INTO part.
      index = sy-tabix.
      IF index > 1.
        READ TABLE ir-conditions INTO previous INDEX last.
        previous-next = part.
        MODIFY ir-conditions FROM previous INDEX last.
      ENDIF.
      last = part.
    ENDLOOP.
    CLEAR condition.
    condition-kind = `in`.
    condition-left = a.
    condition-right = r.
    condition-high = row.
    condition-next = first.
    id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
  ENDMETHOD.

  METHOD in_comparison.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA sa TYPE zabap2g_ir=>ty_source.
    DATA sb TYPE zabap2g_ir=>ty_source.

    id = 0.
    READ TABLE ir-sources INTO sa INDEX a.
    READ TABLE ir-sources INTO sb INDEX b.
    IF in_comparable( ir = ir a = sa b = sb ) = abap_false.
      " the syntax check lets it pass; the program ends where such a row is compared
      condition-kind = `in_fail`.
      condition-op = `UC_OBJECTS_NOT_COMPARABLE`.
      id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
      RETURN.
    ENDIF.
    condition-kind = `compare`.
    IF sa-type = `structure` OR sa-type = `table` OR sa-type = `dref`
        OR sb-type = `structure` OR sb-type = `table` OR sb-type = `dref`.
      condition-kind = structure_comparison( EXPORTING dump = dump statement = statement ir = ir a = a b = b
                                             CHANGING context = context ).
      IF condition-kind IS INITIAL.
        RETURN.
      ENDIF.
    ENDIF.
    condition-op = op.
    condition-left = a.
    condition-right = b.
    id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
  ENDMETHOD.

  METHOD in_comparable.
    DATA structure TYPE zabap2g_ir=>ty_source.
    DATA field TYPE zabap2g_ir=>ty_source.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.

    comparable = abap_true.
    IF a-type = `structure` AND b-type = `structure` OR a-type <> `structure` AND b-type <> `structure`.
      RETURN.
    ENDIF.
    IF a-type = `structure`.
      structure = a.
      field = b.
    ELSE.
      structure = b.
      field = a.
    ENDIF.
    comparable = abap_false.
    IF field-type = `table` OR field-type = `dref` OR field-type = `ref`
        OR zabap2g_ir=>is_flat( ir = ir structure = structure-structure ) = abap_false.
      RETURN.
    ENDIF.
    leaves = zabap2g_ir=>leaves( ir = ir structure = structure-structure ).
    comparable = abap_true.
    LOOP AT leaves INTO leaf.
      IF leaf-class <> `char`.
        comparable = abap_false.
      ENDIF.
    ENDLOOP.
    IF comparable = abap_true.
      RETURN.
    ENDIF.
    READ TABLE leaves INTO leaf INDEX 1.
    IF leaf-class = `char` AND field-type = `c`
        AND field-length <= zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
      comparable = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD whole_comparand.
    DATA inner TYPE i.
    DATA chain TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.

    IF is_value( dump = dump node = node ) = abap_true.
      id = whole_value( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF is_data_object_function( dump = dump node = node ) = abap_false.
      inner = unparenthesized( dump = dump node = node ).
      children = operand_children( dump = dump node = inner ).
      IF lines( children ) = 1.
        chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      ENDIF.
      IF chain <> 0.
        id = field_chain( EXPORTING dump = dump statement = statement chain = chain whole = abap_true
                          CHANGING ir = ir context = context ).
        IF id <> -1.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    id = comparand( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD structure_comparison.
    DATA sa TYPE zabap2g_ir=>ty_source.
    DATA sb TYPE zabap2g_ir=>ty_source.
    DATA structure TYPE zabap2g_ir=>ty_source.
    DATA field TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    kind = `compare`.
    READ TABLE ir-sources INTO sa INDEX a.
    READ TABLE ir-sources INTO sb INDEX b.
    " two data references: the same data object
    IF sa-type = `dref` AND sb-type = `dref`.
      kind = `compare_ref`.
      RETURN.
    ENDIF.
    IF sa-type = `dref` OR sb-type = `dref`.
      kind = ``.
      message = |{ sa-name } and { sb-name }: a data reference is compared only with a data reference yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " two tables whose rows compare; valid ABAP is assumed
    IF sa-type = `table` AND sb-type = `table`.
      kind = `compare_table`.
      RETURN.
    ENDIF.
    IF sa-type = `table` OR sb-type = `table`.
      kind = ``.
      message = |{ sa-name } and { sb-name }: a table is compared only with a table|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF sa-type <> `structure` AND sb-type <> `structure`.
      RETURN.
    ENDIF.
    IF sa-type = `structure` AND sb-type = `structure`.
      " compatible structures, or deep ones whose table components differ in kind or key only: component by component
      IF compatible( ir = ir a = sa-structure b = sb-structure ) = abap_true
          OR same_shape( ir = ir a = sa-structure b = sb-structure ) = abap_true.
        kind = `compare_structure`.
      ELSEIF zabap2g_ir=>is_flat( ir = ir structure = sa-structure ) = abap_true
          AND zabap2g_ir=>is_flat( ir = ir structure = sb-structure ) = abap_true.
        kind = `compare_fragments`.
      ELSE.
        kind = ``.
        message = |{ sa-name } and { sb-name }: structures of other types are compared only when they are flat|.
      ENDIF.
    ELSE.
      " a flat structure and an elementary data object (valid ABAP is assumed: the fragment view is not checked)
      IF sa-type = `structure`.
        structure = sa.
        field = sb.
      ELSE.
        structure = sb.
        field = sa.
      ENDIF.
      kind = `compare_field`.
      IF zabap2g_ir=>is_flat( ir = ir structure = structure-structure ) = abap_false.
        kind = ``.
        message = |{ structure-name }: a structure that is not flat is compared only with a compatible one|.
      ELSEIF field-type = `ref`.
        kind = ``.
        message = |{ field-name }: a reference is not compared with a structure|.
      ENDIF.
    ENDIF.
    IF kind IS INITIAL.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD operation.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA a TYPE i.
    DATA b TYPE i.

    id = 0.
    IF op = `CO` OR op = `CN` OR op = `CA` OR op = `NA` OR op = `CS` OR op = `NS` OR op = `CP` OR op = `NP`.
      " a flat character-like structure on either side is a c field of its length
      a = whole_comparand( EXPORTING dump = dump statement = statement node = left CHANGING ir = ir context = context ).
      b = whole_comparand( EXPORTING dump = dump statement = statement node = right CHANGING ir = ir context = context ).
      a = character_view( EXPORTING id = a CHANGING ir = ir ).
      b = character_view( EXPORTING id = b CHANGING ir = ir ).
    ELSE.
      a = comparand( EXPORTING dump = dump statement = statement node = left CHANGING ir = ir context = context ).
      b = comparand( EXPORTING dump = dump statement = statement node = right CHANGING ir = ir context = context ).
    ENDIF.
    IF a = 0 OR b = 0.
      RETURN.
    ENDIF.
    condition-kind = `operate`.
    condition-op = op.
    condition-left = a.
    condition-right = b.
    id = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
  ENDMETHOD.

  METHOD truth.
    DATA cond TYPE i.
    DATA text TYPE string.
    DATA result TYPE zabap2g_ir=>ty_source.

    id = 0.
    cond = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Cond` ).
    IF cond = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      internal_error( dump = dump node = statement message = |{ text }: no condition| ).
    ENDIF.
    result-condition = condition( EXPORTING dump = dump statement = statement cond = cond
                                  CHANGING ir = ir context = context ).
    IF result-condition = 0.
      RETURN.
    ENDIF.
    result-kind = `truth`.
    result-value = to_lower( name ).
    IF name = `BOOLC`.
      result-type = `string`.
    ELSE.
      result-type = `c`.
      result-length = 1.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bit_function.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA text TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    id = bit_function_of( EXPORTING dump = dump statement = statement children = children text = text
                          CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD bit_function_of.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA parameter_name TYPE string.
    DATA message TYPE string.
    DATA value TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA truth_source TYPE zabap2g_ir=>ty_source.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_argument.

    id = 0.
    READ TABLE children INTO child INDEX 1.
    IF upper_text( dump = dump node = child ) = `BIT`.
      result-name = `bit_set`.
      parameter_name = `bit`.
    ELSE.
      result-name = `boolx`.
    ENDIF.
    " the arguments in the order written: the name before = is the parameter of boolx( )
    LOOP AT children INTO child FROM 2.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        IF word <> `=` AND word <> `(` AND word <> `)` AND word <> `-` AND result-name = `boolx`.
          parameter_name = to_lower( word ).
        ENDIF.
        CONTINUE.
      ENDIF.
      IF row-kind = `Cond`.
        CLEAR truth_source.
        truth_source-condition = condition( EXPORTING dump = dump statement = statement cond = child
                                            CHANGING ir = ir context = context ).
        IF truth_source-condition = 0.
          RETURN.
        ENDIF.
        truth_source-kind = `truth`.
        truth_source-value = `boolx`.
        truth_source-type = `c`.
        truth_source-length = 1.
        value = zabap2g_ir=>add_source( EXPORTING source = truth_source CHANGING ir = ir ).
      ELSE.
        value = source( EXPORTING dump = dump statement = statement node = child what = `operand`
                        CHANGING ir = ir context = context ).
        IF value = 0.
          RETURN.
        ENDIF.
        " bit is a data object of an elementary type
        READ TABLE ir-sources INTO operand INDEX value.
        CASE operand-kind.
          WHEN `literal` OR `variable` OR `component` OR `attribute` OR `system_field` OR `substring`.
          WHEN OTHERS.
            message = |{ text }: an argument that is not a data object is not compiled yet|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
        CASE operand-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            message = |{ text }: an argument that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
      ENDIF.
      zabap2g_ir=>append_argument( EXPORTING source = value CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = parameter_name.
      MODIFY ir-arguments FROM entry INDEX last.
    ENDLOOP.
    result-kind = `string_function`.
    result-type = `xstring`.
    result-arguments = link.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD is_bit_expression.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA inner TYPE i.
    DATA third TYPE i.
    DATA count TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner_row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.

    bit = abap_false.
    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).
    IF count = 3.
      " ( Source )
      READ TABLE children INTO child INDEX 1.
      READ TABLE children INTO inner INDEX 2.
      READ TABLE dump-nodes INTO inner_row INDEX inner.
      IF zabap2g_cst=>concat_tokens( dump = dump node = child ) = `(` AND inner_row-level = `expression`
          AND inner_row-kind = `Source`.
        bit = is_bit_expression( dump = dump node = inner ).
        RETURN.
      ENDIF.
    ENDIF.
    IF count >= 4.
      " BIT-NOT before the first operand: the tokens BIT, - and NOT
      READ TABLE children INTO child INDEX 1.
      READ TABLE children INTO third INDEX 3.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token` AND upper_text( dump = dump node = child ) = `BIT`
          AND upper_text( dump = dump node = third ) = `NOT`.
        bit = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `ArithOperator`.
        text = upper_text( dump = dump node = child ).
        IF text = `BIT-AND` OR text = `BIT-OR` OR text = `BIT-XOR`.
          bit = abap_true.
        ENDIF.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD bit_expression.
    DATA items TYPE ty_items.
    DATA position TYPE i.
    DATA result TYPE zabap2g_ir=>ty_source.

    id = 0.
    IF bit_items( EXPORTING dump = dump statement = statement node = node
                  CHANGING ir = ir context = context items = items ) = abap_false.
      RETURN.
    ENDIF.
    position = 1.
    result-expression = bit_tree( EXPORTING items = items level = 1 CHANGING ir = ir position = position ).
    result-kind = `bit_expression`.
    result-type = `xstring`.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bit_items.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA call TYPE zabap2g_ir=>ty_ids.
    DATA group TYPE ty_items.
    DATA child TYPE i.
    DATA third TYPE i.
    DATA inner TYPE i.
    DATA close TYPE i.
    DATA rest TYPE i.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA position TYPE i.
    DATA source_id TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA rest_row TYPE zabap2g_dump=>ty_node.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA item TYPE ty_item.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA nots TYPE abap_bool.
    DATA operand_ok TYPE abap_bool.
    DATA rest_ok TYPE abap_bool.

    ok = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).

    " BIT-NOT before the operand, any number of times: the tokens BIT, - and NOT
    index = 1.
    nots = abap_true.
    WHILE nots = abap_true AND index + 2 <= count.
      READ TABLE children INTO child INDEX index.
      next = index + 2.
      READ TABLE children INTO third INDEX next.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token` AND upper_text( dump = dump node = child ) = `BIT`
          AND upper_text( dump = dump node = third ) = `NOT`.
        CLEAR item.
        item-kind = `not`.
        APPEND item TO items.
        index = index + 3.
      ELSE.
        nots = abap_false.
      ENDIF.
    ENDWHILE.
    IF index > count.
      internal_error( dump = dump node = statement message = |{ text }: a bit expression without an operand| ).
    ENDIF.

    " the operand: ( Source ), bit-set( ) or boolx( ), or a data object; lowered first, so that its findings come
    " before those of what follows it
    operand_ok = abap_false.
    READ TABLE children INTO child INDEX index.
    READ TABLE dump-nodes INTO row INDEX child.
    word = upper_text( dump = dump node = child ).
    IF row-level = `token` AND word = `(`.
      next = index + 1.
      READ TABLE children INTO inner INDEX next.
      next = index + 2.
      close = 0.
      READ TABLE children INTO close INDEX next.
      IF close = 0 OR zabap2g_cst=>concat_tokens( dump = dump node = close ) <> `)`.
        internal_error( dump = dump node = statement message = |{ text }: unexpected parentheses| ).
      ENDIF.
      index = index + 3.
      CLEAR group.
      IF bit_items( EXPORTING dump = dump statement = statement node = inner
                    CHANGING ir = ir context = context items = group ) = abap_true.
        position = 1.
        CLEAR item.
        item-kind = `operand`.
        item-expression = bit_tree( EXPORTING items = group level = 1 CHANGING ir = ir position = position ).
        APPEND item TO items.
        operand_ok = abap_true.
      ENDIF.
    ELSEIF row-level = `token` AND ( word = `BIT` OR word = `BOOLX` ).
      " bit-set( n ) or boolx( ... ): the children up to the closing parenthesis of the call
      CLEAR call.
      close = 0.
      WHILE index <= count AND close = 0.
        READ TABLE children INTO child INDEX index.
        APPEND child TO call.
        word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        READ TABLE dump-nodes INTO row INDEX child.
        IF row-level = `token` AND word = `)`.
          close = child.
        ENDIF.
        index = index + 1.
      ENDWHILE.
      source_id = bit_function_of( EXPORTING dump = dump statement = statement children = call text = text
                                   CHANGING ir = ir context = context ).
      IF source_id <> 0.
        CLEAR item.
        item-kind = `operand`.
        item-expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
        APPEND item TO items.
        operand_ok = abap_true.
      ENDIF.
    ELSEIF row-level = `expression` AND row-kind = `FieldChain`.
      index = index + 1.
      word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      source_id = field_chain( EXPORTING dump = dump statement = statement chain = child whole = abap_false
                               CHANGING ir = ir context = context ).
      IF source_id = -1.
        message = |{ word }: only variables, components and their subfields are compiled as operands yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      ELSEIF source_id <> 0.
        READ TABLE ir-sources INTO operand INDEX source_id.
        IF operand-type = `x` OR operand-type = `xstring`.
          CLEAR item.
          item-kind = `operand`.
          item-expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
          APPEND item TO items.
          operand_ok = abap_true.
        ELSE.
          " a syntax error, which abaplint does not report everywhere
          message = |{ word }: only operands of type x or xstring are compiled in a bit expression|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        ENDIF.
      ENDIF.
    ELSE.
      word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      message = |{ word }: not compiled as an operand of a bit expression yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    IF index > count.
      ok = operand_ok.
      RETURN.
    ENDIF.
    " the operator and the rest of the chain
    READ TABLE children INTO child INDEX index.
    READ TABLE dump-nodes INTO row INDEX child.
    word = upper_text( dump = dump node = child ).
    next = index + 1.
    rest = 0.
    CLEAR rest_row.
    IF next <= count.
      READ TABLE children INTO rest INDEX next.
      READ TABLE dump-nodes INTO rest_row INDEX rest.
    ENDIF.
    IF row-level <> `expression` OR row-kind <> `ArithOperator`
        OR ( word <> `BIT-AND` AND word <> `BIT-OR` AND word <> `BIT-XOR` )
        OR rest_row-level <> `expression` OR rest_row-kind <> `Source` OR next <> count.
      " a bit operator next to an arithmetic one is a syntax error
      message = |{ text }: only BIT-AND, BIT-OR, BIT-XOR and BIT-NOT are compiled in a bit expression|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    CLEAR item.
    item-kind = `operator`.
    item-op = word.
    APPEND item TO items.
    rest_ok = bit_items( EXPORTING dump = dump statement = statement node = rest
                         CHANGING ir = ir context = context items = items ).
    IF operand_ok = abap_true AND rest_ok = abap_true.
      ok = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD bit_tree.
    DATA item TYPE ty_item.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA op TYPE string.
    DATA next_level TYPE i.
    DATA right TYPE i.
    DATA more TYPE abap_bool.

    IF level = 4.
      READ TABLE items INTO item INDEX position.
      position = position + 1.
      IF item-kind = `not`.
        " BIT-NOT from right to left: it takes what stands to its right
        CLEAR row.
        row-kind = `bit_not`.
        row-left = bit_tree( EXPORTING items = items level = 4 CHANGING ir = ir position = position ).
        id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
      ELSE.
        id = item-expression.
      ENDIF.
      RETURN.
    ENDIF.
    CASE level.
      WHEN 1.
        op = `BIT-OR`.
      WHEN 2.
        op = `BIT-XOR`.
      WHEN OTHERS.
        op = `BIT-AND`.
    ENDCASE.
    next_level = level + 1.
    id = bit_tree( EXPORTING items = items level = next_level CHANGING ir = ir position = position ).
    more = abap_true.
    WHILE more = abap_true AND position <= lines( items ).
      READ TABLE items INTO item INDEX position.
      IF item-kind <> `operator` OR item-op <> op.
        more = abap_false.
      ELSE.
        position = position + 1.
        right = bit_tree( EXPORTING items = items level = next_level CHANGING ir = ir position = position ).
        CLEAR row.
        row-kind = `bit`.
        row-op = op.
        row-left = id.
        row-right = right.
        id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
      ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD leading_nots.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    count = 0.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `token` OR upper_text( dump = dump node = child ) <> `NOT`.
        RETURN.
      ENDIF.
      count = count + 1.
    ENDLOOP.
  ENDMETHOD.

  METHOD negate.
    DATA row TYPE zabap2g_ir=>ty_condition.
    DATA odd TYPE i.

    id = condition.
    odd = nots MOD 2.
    IF condition = 0 OR odd = 0.
      RETURN.
    ENDIF.
    row-kind = `not`.
    row-left = condition.
    id = zabap2g_ir=>add_condition( EXPORTING condition = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD join.
    DATA row TYPE zabap2g_ir=>ty_condition.

    row-kind = kind.
    row-left = left.
    row-right = right.
    id = zabap2g_ir=>add_condition( EXPORTING condition = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD calc_operand.
    DATA what TYPE string VALUE `comparison of`.
    DATA source_id TYPE i.

    " a lone function is arithmetic here as well: with an arithmetic expression on the other side, it is calculated
    " with it
    IF is_arithmetic( dump = dump node = node ) = abap_true.
      id = arithmetic( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    id = 0.
    source_id = source( EXPORTING dump = dump statement = statement node = node what = what
                        CHANGING ir = ir context = context ).
    IF source_id <> 0.
      id = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD is_calculation.
    calculation = abap_false.
    IF is_arithmetic( dump = dump node = node ) = abap_true
        AND is_data_object_function( dump = dump node = node ) = abap_false.
      calculation = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD is_data_object_function.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA name TYPE string.
    DATA param TYPE i.
    DATA list TYPE i.
    DATA first TYPE i.
    DATA arg TYPE i.

    function = abap_false.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) <> 1.
      RETURN.
    ENDIF.
    " ipow( ), round( ), rescale( ), nmax( ) and nmin( ) are arithmetic expressions even of single data objects
    name = function_name( dump = dump node = node ).
    CASE name.
      WHEN `` OR `ipow` OR `round` OR `rescale` OR `nmax` OR `nmin`.
        RETURN.
    ENDCASE.
    param = zabap2g_cst=>first_expression( dump = dump node = node kind = `MethodCallParam` ).
    IF param = 0.
      RETURN.
    ENDIF.
    arg = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `Source` ).
    IF arg = 0.
      list = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `ParameterListS` ).
      IF list <> 0.
        first = zabap2g_cst=>direct_child( dump = dump node = list level = `expression` kind = `ParameterS` ).
      ENDIF.
      IF first <> 0.
        arg = zabap2g_cst=>direct_child( dump = dump node = first level = `expression` kind = `Source` ).
      ENDIF.
    ENDIF.
    IF arg <> 0 AND is_arithmetic( dump = dump node = arg ) = abap_false.
      function = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD data_object_function.
    DATA call TYPE zabap2g_ir=>ty_expression.
    DATA inner TYPE zabap2g_ir=>ty_expression.
    DATA argument TYPE zabap2g_ir=>ty_source.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.

    id = 0.
    result-kind = `function`.
    result-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                    CHANGING ir = ir context = context ).
    IF result-expression = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-expressions INTO call INDEX result-expression.
    IF call-kind = `strlen` OR call-kind = `numofchar` OR call-kind = `charlen` OR call-kind = `xstrlen`
        OR call-kind = `lines`.
      result-type = `i`.
    ELSE.
      CLEAR inner.
      IF call-kind = `unary` AND call-op <> `-`.
        READ TABLE ir-expressions INTO inner INDEX call-left.
      ENDIF.
      IF inner-kind <> `operand`.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        internal_error( dump = dump node = statement message = |{ text }: not a function of a data object| ).
      ENDIF.
      READ TABLE ir-sources INTO argument INDEX inner-source.
      " abs( ), sign( ), ceil( ), floor( ), trunc( ) and frac( ) have the type of their argument: i for i, b, s, d, t, x
      " and xstring, p for p and for text. sqrt( ), exp( ), log( ) and log10( ) are an f, a decfloat34 for a decimal
      " floating point argument; the trigonometric and hyperbolic functions are an f, as they have no decimal floating
      " point form. The p of a text gets its decimals at run time
      IF floating_point( call-op ) = abap_true.
        IF ( argument-type = `decfloat16` OR argument-type = `decfloat34` )
            AND ( call-op = `sqrt` OR call-op = `exp` OR call-op = `log` OR call-op = `log10` ).
          result-type = `decfloat34`.
        ELSE.
          result-type = `f`.
        ENDIF.
      ELSE.
        CASE argument-type.
          WHEN `int8` OR `p` OR `f` OR `decfloat16` OR `decfloat34`.
            result-type = argument-type.
            result-length = argument-length.
            result-decimals = argument-decimals.
          WHEN `c` OR `n` OR `string`.
            result-type = `p`.
            result-length = 16.
            result-decimals = 0.
          WHEN OTHERS.
            result-type = `i`.
        ENDCASE.
      ENDIF.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD arithmetic.
    DATA items TYPE ty_items.

    id = 0.
    IF flatten( EXPORTING dump = dump statement = statement node = node
                CHANGING ir = ir context = context items = items ) = abap_false.
      RETURN.
    ENDIF.
    id = group( EXPORTING dump = dump statement = statement items = items CHANGING ir = ir ).
  ENDMETHOD.

  METHOD flatten.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA first TYPE i.
    DATA inner TYPE i.
    DATA close TYPE i.
    DATA op TYPE i.
    DATA rest TYPE i.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA op_row TYPE zabap2g_dump=>ty_node.
    DATA rest_row TYPE zabap2g_dump=>ty_node.
    DATA item TYPE ty_item.
    DATA text TYPE string.
    DATA op_text TYPE string.
    DATA message TYPE string.
    DATA parenthesized TYPE abap_bool.
    DATA operand_ok TYPE abap_bool.
    DATA rest_ok TYPE abap_bool.
    DATA expression TYPE i.
    DATA constructor_index TYPE i.
    DATA source_id TYPE i.

    ok = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |{ text }: not compiled in an arithmetic expression yet|.
    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).

    " the signs before the operand
    index = 1.
    WHILE index <= count.
      READ TABLE children INTO child INDEX index.
      READ TABLE dump-nodes INTO row INDEX child.
      text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      IF row-level = `expression` OR ( text <> `-` AND text <> `+` ).
        EXIT.
      ENDIF.
      CLEAR item.
      item-kind = `sign`.
      IF text = `-`.
        item-negate = abap_true.
      ENDIF.
      APPEND item TO items.
      index = index + 1.
    ENDWHILE.

    " the operand: ( Source ) or an expression
    CLEAR row.
    first = 0.
    IF index <= count.
      READ TABLE children INTO first INDEX index.
      READ TABLE dump-nodes INTO row INDEX first.
    ENDIF.
    parenthesized = abap_false.
    IF first <> 0 AND row-level <> `expression` AND zabap2g_cst=>concat_tokens( dump = dump node = first ) = `(`.
      inner = 0.
      close = 0.
      next = index + 1.
      READ TABLE children INTO inner INDEX next.
      next = index + 2.
      READ TABLE children INTO close INDEX next.
      CLEAR row.
      IF inner <> 0.
        READ TABLE dump-nodes INTO row INDEX inner.
      ENDIF.
      IF row-level <> `expression` OR close = 0 OR zabap2g_cst=>concat_tokens( dump = dump node = close ) <> `)`.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        internal_error( dump = dump node = statement message = |{ text }: unexpected parentheses| ).
      ENDIF.
      parenthesized = abap_true.
      index = index + 3.
    ELSEIF first <> 0 AND is_constructor( dump = dump children = children index = index ) = abap_true.
      constructor_index = index.
      index = index + 5.
      IF value_body( dump = dump children = children index = constructor_index ) = 0.
        index = index - 1.
      ENDIF.
    ELSEIF first <> 0 AND row-level = `expression`.
      index = index + 1.
      " dref->*: field_chain takes the Dereference that follows the FieldChain
      IF row-kind = `FieldChain` AND index <= count.
        READ TABLE children INTO next INDEX index.
        READ TABLE dump-nodes INTO op_row INDEX next.
        IF op_row-level = `expression` AND op_row-kind = `Dereference`.
          index = index + 1.
        ENDIF.
        CLEAR op_row.
      ENDIF.
    ELSE.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the operand is lowered first, so that its findings come before those of what follows it
    IF parenthesized = abap_true.
      expression = arithmetic( EXPORTING dump = dump statement = statement node = inner
                               CHANGING ir = ir context = context ).
      operand_ok = abap_false.
      IF expression <> 0.
        add_operand( EXPORTING expression = expression CHANGING items = items ).
        operand_ok = abap_true.
      ENDIF.
    ELSEIF constructor_index <> 0.
      source_id = constructor( EXPORTING dump = dump statement = statement children = children
                                         index = constructor_index
                               CHANGING ir = ir context = context ).
      operand_ok = abap_false.
      IF source_id <> 0.
        expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
        add_operand( EXPORTING expression = expression CHANGING items = items ).
        operand_ok = abap_true.
      ENDIF.
    ELSE.
      operand_ok = operand_items( EXPORTING dump = dump statement = statement node = first
                                  CHANGING ir = ir context = context items = items ).
    ENDIF.

    IF index > count.
      ok = operand_ok.
      RETURN.
    ENDIF.
    READ TABLE children INTO op INDEX index.
    READ TABLE dump-nodes INTO op_row INDEX op.
    op_text = zabap2g_cst=>concat_tokens( dump = dump node = op ).
    op_text = to_upper( op_text ).
    rest = 0.
    CLEAR rest_row.
    next = index + 1.
    IF index < count.
      READ TABLE children INTO rest INDEX next.
      READ TABLE dump-nodes INTO rest_row INDEX rest.
    ENDIF.
    IF op_row-level <> `expression` OR op_row-kind <> `ArithOperator`
        OR ( op_text <> `+` AND op_text <> `-` AND op_text <> `*` AND op_text <> `/` AND op_text <> `DIV`
             AND op_text <> `MOD` AND op_text <> `**` )
        OR rest_row-level <> `expression` OR rest_row-kind <> `Source` OR next <> count.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    CLEAR item.
    item-kind = `operator`.
    item-op = op_text.
    APPEND item TO items.
    rest_ok = flatten( EXPORTING dump = dump statement = statement node = rest
                       CHANGING ir = ir context = context items = items ).
    IF operand_ok = abap_true AND rest_ok = abap_true.
      ok = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD operand_items.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA integer_node TYPE i.
    DATA integer_row TYPE zabap2g_dump=>ty_node.
    DATA first TYPE zabap2g_dump=>ty_token.
    DATA digits TYPE zabap2g_dump=>ty_token.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA item TYPE ty_item.
    DATA source_id TYPE i.
    DATA expression TYPE i.
    DATA end TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    ok = abap_false.
    READ TABLE dump-nodes INTO row INDEX node.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    IF row-level = `expression` AND row-kind = `Constant`.
      integer_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Integer` ).
      IF integer_node <> 0.
        READ TABLE dump-nodes INTO integer_row INDEX integer_node.
        READ TABLE dump-tokens INTO first INDEX integer_row-first.
        READ TABLE dump-tokens INTO digits INDEX integer_row-last.
        end = strlen( first-text ).
        end = first-col + end.
        IF integer_row-first <> integer_row-last AND first-text = `-`
            AND NOT ( first-row = digits-row AND end = digits-col ).
          CLEAR item.
          item-kind = `sign`.
          item-negate = abap_true.
          APPEND item TO items.
          literal = integer_literal( digits-text ).
          source_id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
          expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
          add_operand( EXPORTING expression = expression CHANGING items = items ).
          ok = abap_true.
          RETURN.
        ENDIF.
      ENDIF.
      source_id = constant( EXPORTING dump = dump statement = statement constant = node
                            CHANGING ir = ir context = context ).
    ELSEIF row-level = `expression` AND row-kind = `FieldChain`.
      source_id = field_chain( EXPORTING dump = dump statement = statement chain = node whole = abap_false
                               CHANGING ir = ir context = context ).
      IF source_id = -1.
        message = |{ text }: only variables, components and their subfields are compiled as operands yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ELSEIF row-level = `expression` AND row-kind = `MethodCallChain`.
      expression = function_call( EXPORTING dump = dump statement = statement node = node
                                  CHANGING ir = ir context = context ).
      IF expression <> 0.
        add_operand( EXPORTING expression = expression CHANGING items = items ).
        ok = abap_true.
      ENDIF.
      RETURN.
    ELSE.
      message = |{ text }: not compiled as an operand yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF source_id = 0.
      RETURN.
    ENDIF.
    expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
    add_operand( EXPORTING expression = expression CHANGING items = items ).
    ok = abap_true.
  ENDMETHOD.

  METHOD is_constructor.
    DATA keyword TYPE i.
    DATA type_node TYPE i.
    DATA close TYPE i.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.

    constructor = abap_false.
    position = index + 3.
    IF position > lines( children ).
      RETURN.
    ENDIF.
    READ TABLE children INTO keyword INDEX index.
    READ TABLE dump-nodes INTO row INDEX keyword.
    text = zabap2g_cst=>concat_tokens( dump = dump node = keyword ).
    text = to_upper( text ).
    IF row-level <> `token` OR ( text <> `CONV` AND text <> `EXACT` AND text <> `VALUE` AND text <> `COND`
        AND text <> `SWITCH` AND text <> `REDUCE` AND text <> `CORRESPONDING` AND text <> `FILTER` ).
      RETURN.
    ENDIF.
    position = index + 1.
    READ TABLE children INTO type_node INDEX position.
    READ TABLE dump-nodes INTO row INDEX type_node.
    IF row-level <> `expression` OR row-kind <> `TypeNameOrInfer`.
      RETURN.
    ENDIF.
    " VALUE type( ) has no body; EXACT type( LET ... IN value ) has none either, the value follows the LET
    position = index + 3.
    IF text <> `VALUE` OR value_body( dump = dump children = children index = index ) <> 0.
      position = index + 4.
    ENDIF.
    IF text = `EXACT`.
      type_node = value_body( dump = dump children = children index = index ).
      READ TABLE dump-nodes INTO row INDEX type_node.
      IF type_node <> 0 AND row-kind = `Let`.
        position = index + 5.
      ENDIF.
    ENDIF.
    close = 0.
    READ TABLE children INTO close INDEX position.
    IF close = 0.
      RETURN.
    ENDIF.
    IF zabap2g_cst=>concat_tokens( dump = dump node = close ) <> `)`.
      RETURN.
    ENDIF.
    constructor = abap_true.
  ENDMETHOD.

  METHOD is_built.
    DATA keyword TYPE i.
    DATA body TYPE i.
    DATA word TYPE string.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA type_node TYPE i.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA position TYPE i.

    built = abap_false.
    READ TABLE children INTO keyword INDEX index.
    word = upper_text( dump = dump node = keyword ).
    CASE word.
      WHEN `VALUE` OR `COND` OR `SWITCH` OR `REDUCE` OR `CORRESPONDING` OR `FILTER`.
        built = abap_true.
      WHEN `CONV`.
        body = value_body( dump = dump children = children index = index ).
        IF body <> 0.
          IF zabap2g_cst=>direct_child( dump = dump node = body level = `expression` kind = `Let` ) <> 0.
            built = abap_true.
          ENDIF.
        ENDIF.
      WHEN `EXACT`.
        " EXACT type( LET ... IN value ) has no body: the LET stands where the body of CONV does
        body = value_body( dump = dump children = children index = index ).
        IF body <> 0.
          READ TABLE dump-nodes INTO row INDEX body.
          IF row-kind = `Let`.
            built = abap_true.
          ENDIF.
        ENDIF.
    ENDCASE.
    IF word = `CONV` OR word = `EXACT`.
      " of a structure or a table: a value of its own that the operand is moved into
      position = index + 1.
      READ TABLE children INTO type_node INDEX position.
      position = declared_type( dump = dump node = type_node ).
      IF position <> 0.
        READ TABLE dump-types INTO type INDEX position.
        IF type-kind = `structure` OR type-kind = `table`.
          built = abap_true.
        ENDIF.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD value_body.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    position = index + 3.
    body = 0.
    READ TABLE children INTO body INDEX position.
    IF body <> 0.
      READ TABLE dump-nodes INTO row INDEX body.
      IF row-level <> `expression`.
        body = 0.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD is_construction.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    construction = abap_true.
    IF body = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX body.
    IF row-kind <> `ValueBody`.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = body ).
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level = `expression` AND row-kind = `Source`.
      construction = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD declared_type.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.

    type = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    IF token-definition <> 0.
      READ TABLE dump-definitions INTO definition INDEX token-definition.
      type = definition-type.
    ENDIF.
  ENDMETHOD.

  METHOD target_type.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA entry TYPE zabap2g_dump=>ty_type.
    DATA component TYPE zabap2g_dump=>ty_component.
    DATA name TYPE string.
    DATA whole TYPE abap_bool.
    DATA found TYPE i.

    type = 0.
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level <> `expression` OR ( row-kind <> `TargetField` AND row-kind <> `TargetFieldSymbol` ).
      RETURN.
    ENDIF.
    type = declared_type( dump = dump node = child ).
    whole = abap_true.
    LOOP AT children INTO child FROM 2.
      IF type = 0.
        RETURN.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        CONTINUE.
      ENDIF.
      READ TABLE dump-types INTO entry INDEX type.
      CASE row-kind.
        WHEN `TableExpression` OR `Dereference`.
          type = entry-row.
          whole = abap_true.
        WHEN `ComponentName` OR `AttributeName`.
          " dref->comp is a component of what the reference points at
          IF row-kind = `AttributeName`.
            type = entry-row.
          ENDIF.
          whole = abap_false.
          name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          name = to_lower( name ).
          found = 0.
          LOOP AT dump-components INTO component.
            IF component-structure = type AND component-name = name.
              found = component-type.
              EXIT.
            ENDIF.
          ENDLOOP.
          type = found.
        WHEN OTHERS.
          type = 0.
      ENDCASE.
    ENDLOOP.
    IF whole = abap_false.
      type = 0.
    ENDIF.
  ENDMETHOD.

  METHOD value_assignment.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA type TYPE i.
    DATA own TYPE abap_bool.
    DATA whole TYPE abap_bool.
    DATA late TYPE abap_bool.
    DATA keyword_node TYPE i.
    DATA keyword TYPE string.
    DATA none TYPE zabap2g_ir=>ty_source.
    DATA built TYPE i.
    DATA message TYPE string.
    DATA text TYPE string.
    DATA written TYPE i.
    DATA written_text TYPE string.
    DATA target_source TYPE zabap2g_ir=>ty_source.

    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO type_node INDEX 2.
    body = value_body( dump = dump children = children index = 1 ).
    type = declared_type( dump = dump node = type_node ).
    READ TABLE children INTO keyword_node INDEX 1.
    keyword = upper_text( dump = dump node = keyword_node ).
    " the target's own named type only where it is a whole data object, and by its name: a compatible type is another
    whole = inline.
    IF inline = abap_false AND target_node <> 0 AND type <> 0.
      IF target_type( dump = dump node = target_node ) = type.
        whole = abap_true.
      ENDIF.
    ENDIF.
    own = whole.
    IF zabap2g_cst=>concat_tokens( dump = dump node = type_node ) = `#`.
      own = abap_true.
    ENDIF.
    " CONV and EXACT convert before the assignment; the rows of a table go into a target of their type, which keeps
    " those in front of one that raises an exception
    IF keyword = `CONV` OR keyword = `EXACT`.
      READ TABLE ir-sources INTO target_source INDEX target.
      IF target_source-type <> `table`.
        own = abap_false.
      ENDIF.
      whole = abap_false.
    ENDIF.
    IF own = abap_true.
      written = context-written.
      written_text = context-written_text.
      IF target_node <> 0.
        context-written = target.
        text = zabap2g_cst=>concat_tokens( dump = dump node = target_node ).
        context-written_text = to_lower( text ).
      ENDIF.
      construct( EXPORTING dump = dump statement = statement body = body target = target type = type whole = whole
                           list = list
                 CHANGING ir = ir context = context ).
      context-written = written.
      context-written_text = written_text.
      RETURN.
    ENDIF.
    " aside, then moved into the target, whose place is checked before anything is evaluated. The conditions of COND
    " and SWITCH and the helper fields of LET come in front of that check, behind the search of a row itab[ ... ]
    late = abap_false.
    IF keyword <> `VALUE` AND keyword <> `CORRESPONDING` AND keyword <> `FILTER`.
      late = abap_true.
    ELSEIF body <> 0.
      IF zabap2g_cst=>direct_child( dump = dump node = body level = `expression` kind = `Let` ) <> 0.
        late = abap_true.
      ENDIF.
    ENDIF.
    IF late = abap_true.
      target_row( EXPORTING target = target list = list CHANGING ir = ir ).
    ELSE.
      target_place( EXPORTING target = target list = list CHANGING ir = ir ).
    ENDIF.
    built = new_value( EXPORTING dump = dump statement = statement node = node like = none list = list
                       CHANGING ir = ir context = context ).
    IF built = 0.
      RETURN.
    ENDIF.
    message = value_move( EXPORTING target = target value = built list = list CHANGING ir = ir ).
    IF message IS NOT INITIAL.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD target_place.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA place TYPE zabap2g_ir=>ty_statement.

    READ TABLE ir-sources INTO source INDEX target.
    IF source-write = abap_false.
      RETURN.
    ENDIF.
    place-kind = `place`.
    place-variable = target.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = place CHANGING ir = ir ).
  ENDMETHOD.

  METHOD target_row.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA place TYPE zabap2g_ir=>ty_statement.
    DATA base TYPE i.

    READ TABLE ir-sources INTO source INDEX target.
    IF source-kind = `substring`.
      base = source-base.
      READ TABLE ir-sources INTO source INDEX base.
    ENDIF.
    IF find( val = source-name sub = `<%line` ) <> 0.
      RETURN.
    ENDIF.
    place-kind = `place`.
    place-options = ` row`.
    place-variable = target.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = place CHANGING ir = ir ).
  ENDMETHOD.

  METHOD helper_fields.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name_node TYPE i.
    DATA value_node TYPE i.
    DATA id TYPE i.
    DATA initial TYPE zabap2g_ir=>ty_statement.
    DATA text TYPE string.
    DATA message TYPE string.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      " ReduceInitDefinition: a variable behind INIT of REDUCE
      IF row-kind <> `InlineFieldDefinition` AND row-kind <> `ReduceInitDefinition`.
        CONTINUE.
      ENDIF.
      name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Field` ).
      IF name_node = 0.
        name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `FieldSymbol` ).
      ENDIF.
      value_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
      IF name_node = 0 OR context-declare = 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |{ text }: not compiled here yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      id = helper_variable( EXPORTING dump = dump statement = statement name_node = name_node
                            CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX name_node.
      IF value_node = 0.
        " INIT x TYPE t
        CLEAR initial.
        initial-kind = `clear`.
        IF row-kind = `FieldSymbol`.
          initial-kind = `assign`.
        ENDIF.
        initial-variable = id.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = initial CHANGING ir = ir ).
      ELSEIF row-kind = `FieldSymbol`.
        point_symbol( EXPORTING dump = dump statement = statement variable = id node = value_node list = list
                      CHANGING ir = ir context = context ).
      ELSE.
        assign( EXPORTING dump = dump node = statement target_node = 0 target_id = id source_node = value_node
                          inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
                CHANGING ir = ir context = context ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD helper_variable.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA helper TYPE ty_helper.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    READ TABLE dump-nodes INTO row INDEX name_node.
    id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                      CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    helper-name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
    helper-name = to_lower( helper-name ).
    READ TABLE context-helpers WITH TABLE KEY name = helper-name TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO helper-source INDEX id.
    INSERT helper INTO TABLE context-helpers.
    declaration-kind = `data`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD point_symbol.
    DATA pointing TYPE zabap2g_ir=>ty_statement.

    pointing-kind = `assign`.
    pointing-variable = variable.
    context-place = `reference`.
    pointing-value = whole_comparand( EXPORTING dump = dump statement = statement node = node
                                      CHANGING ir = ir context = context ).
    CLEAR context-place.
    IF pointing-value = 0.
      RETURN.
    ENDIF.
    line_pointed( EXPORTING value = pointing-value CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = pointing CHANGING ir = ir ).
  ENDMETHOD.

  METHOD iterations.
    DATA node TYPE i.
    DATA let TYPE i.
    DATA outer TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    id = list.
    LOOP AT nodes INTO node.
      IF context-declare = 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |{ text }: not compiled here yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        id = 0.
        RETURN.
      ENDIF.
      outer = id.
      IF zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `InlineFieldDefinition` ) <> 0.
        id = iteration_while( EXPORTING dump = dump statement = statement node = node list = outer
                              CHANGING ir = ir context = context ).
      ELSE.
        id = iteration_over( EXPORTING dump = dump statement = statement node = node list = outer
                             CHANGING ir = ir context = context ).
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
      let = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Let` ).
      IF let <> 0.
        helper_fields( EXPORTING dump = dump statement = statement node = let list = id
                       CHANGING ir = ir context = context ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD iteration_while.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA then_node TYPE i.
    DATA cond_node TYPE i.
    DATA name_node TYPE i.
    DATA own_node TYPE i.
    DATA type_node TYPE i.
    DATA variable TYPE i.
    DATA left TYPE i.
    DATA right TYPE i.
    DATA one TYPE zabap2g_ir=>ty_source.
    DATA next TYPE zabap2g_ir=>ty_statement.
    DATA iteration TYPE zabap2g_ir=>ty_statement.

    id = 0.
    iteration-kind = `iterate`.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        IF word = `UNTIL`.
          iteration-options = ` until`.
        ELSEIF word = `WHILE`.
          iteration-options = ` while`.
        ENDIF.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `InlineFieldDefinition`.
          name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Field` ).
        WHEN `Source`.
          then_node = child.
        WHEN `Cond`.
          cond_node = child.
      ENDCASE.
    ENDLOOP.
    " i = start, as a helper field of LET
    helper_fields( EXPORTING dump = dump statement = statement node = node list = list
                   CHANGING ir = ir context = context ).
    IF name_node = 0.
      RETURN.
    ENDIF.
    variable = helper_variable( EXPORTING dump = dump statement = statement name_node = name_node
                                CHANGING ir = ir context = context ).
    IF variable = 0.
      RETURN.
    ENDIF.
    iteration-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
    IF then_node <> 0.
      IF is_value( dump = dump node = then_node ) = abap_true.
        " a constructor that names the type of the variable is built in it
        child = unparenthesized( dump = dump node = then_node ).
        children = zabap2g_cst=>children( dump = dump node = child ).
        READ TABLE children INTO type_node INDEX 2.
        IF declared_type( dump = dump node = type_node ) = declared_type( dump = dump node = name_node ).
          own_node = name_node.
        ENDIF.
      ENDIF.
      assign( EXPORTING dump = dump node = statement target_node = 0 target_id = variable source_node = then_node
                        inline_node = own_node operator = `=` exact = abap_false calculation = abap_false
                        list = iteration-otherwise
              CHANGING ir = ir context = context ).
    ELSE.
      " i = i + 1
      one = integer_literal( `1` ).
      right = zabap2g_ir=>add_source( EXPORTING source = one CHANGING ir = ir ).
      left = operand_expression( EXPORTING source = variable CHANGING ir = ir ).
      right = operand_expression( EXPORTING source = right CHANGING ir = ir ).
      next-kind = `calculate`.
      next-variable = variable.
      next-expression = binary( EXPORTING op = `+` left = left right = right CHANGING ir = ir ).
      zabap2g_ir=>append_statement( EXPORTING list = iteration-otherwise statement = next CHANGING ir = ir ).
    ENDIF.
    iteration-condition = condition( EXPORTING dump = dump statement = statement cond = cond_node
                                     CHANGING ir = ir context = context ).
    IF iteration-condition = 0.
      RETURN.
    ENDIF.
    id = zabap2g_ir=>new_list( CHANGING ir = ir ).
    iteration-body = id.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = iteration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD iteration_over.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA inner_child TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA keys TYPE zabap2g_ir=>ty_ids.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA mode TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA groups TYPE abap_bool.
    DATA of_group TYPE abap_bool.
    DATA by_group TYPE abap_bool.
    DATA row_node TYPE i.
    DATA group_node TYPE i.
    DATA index_node TYPE i.
    DATA source_node TYPE i.
    DATA key_node TYPE i.
    DATA where_node TYPE i.
    DATA bounds TYPE zabap2g_ir=>ty_arguments.
    DATA bound TYPE zabap2g_ir=>ty_argument.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA group_name TYPE string.
    DATA loop_key TYPE ty_loop_key.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA group TYPE i.
    DATA moves TYPE i.
    DATA first TYPE i.
    DATA number TYPE i.
    DATA work TYPE i.
    DATA declare TYPE i.
    DATA same TYPE abap_bool.
    DATA work_source TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA loop TYPE zabap2g_ir=>ty_statement.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-kind = `InlineLoopDefinition`.
        inner = zabap2g_cst=>children( dump = dump node = child ).
        LOOP AT inner INTO inner_child.
          APPEND inner_child TO parts.
        ENDLOOP.
      ELSE.
        APPEND child TO parts.
      ENDIF.
    ENDLOOP.
    " the additions in any order: a word sets the mode in which the expression behind it is read
    LOOP AT parts INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-kind = `Let`.
        CONTINUE.
      ENDIF.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        IF word = `BY`.
          by_group = abap_true.
          CONTINUE.
        ENDIF.
        IF by_group = abap_true.
          APPEND child TO keys.
          CONTINUE.
        ENDIF.
        CASE word.
          WHEN `GROUPS`.
            groups = abap_true.
            mode = word.
          WHEN `GROUP`.
            " IN GROUP g, also behind FOR GROUPS; the GROUP of GROUP BY stands behind the table
            IF previous = `IN`.
              of_group = abap_true.
            ENDIF.
          WHEN `OF` OR `IN` OR `INDEX` OR `KEY` OR `FROM` OR `TO` OR `STEP` OR `WHERE`.
            mode = word.
        ENDCASE.
        previous = word.
        CONTINUE.
      ENDIF.
      previous = ``.
      IF by_group = abap_true.
        APPEND child TO keys.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `TargetField` OR `TargetFieldSymbol`.
          CASE mode.
            WHEN `GROUPS`.
              group_node = child.
            WHEN `INDEX`.
              index_node = child.
            WHEN OTHERS.
              row_node = child.
          ENDCASE.
        WHEN `Source`.
          IF mode = `IN`.
            source_node = child.
          ELSE.
            CLEAR bound.
            bound-kind = to_lower( mode ).
            bound-source = child.
            APPEND bound TO bounds.
          ENDIF.
        WHEN `SimpleName`.
          key_node = child.
        WHEN `ComponentCond`.
          where_node = child.
        WHEN OTHERS.
          message = text.
      ENDCASE.
    ENDLOOP.
    IF message IS NOT INITIAL OR row_node = 0 OR source_node = 0.
      message = |{ text }: this FOR is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    loop-kind = `loop`.
    loop-options = ` iteration`.
    IF of_group = abap_true.
      " the group of the innermost FOR GROUPS or LOOP over groups around it that has the name
      loop-kind = `members`.
      group_name = zabap2g_cst=>concat_tokens( dump = dump node = source_node ).
      group_name = to_lower( group_name ).
      LOOP AT context-loop_keys INTO loop_key.
        IF loop_key-grouping <> 0 AND plain_name( loop_key-group ) = group_name.
          loop-index = loop_key-grouping.
        ENDIF.
      ENDLOOP.
      CLEAR loop_key.
      IF loop-index = 0.
        message = |{ text }: no loop over groups around it that is compiled has the group { group_name }|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      share_group( EXPORTING grouping = loop-index context = context CHANGING ir = ir ).
      READ TABLE ir-groupings INTO grouping INDEX loop-index.
      loop-variable = grouping-table.
    ELSE.
      loop-variable = iterated_table( EXPORTING dump = dump statement = statement node = source_node list = list
                                      CHANGING ir = ir context = context ).
    ENDIF.
    IF loop-variable <> 0 AND key_node <> 0.
      loop-variable = by_key( EXPORTING dump = dump statement = statement id = loop-variable node = key_node
                              CHANGING ir = ir context = context ).
    ENDIF.
    IF loop-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX loop-variable.

    " FROM, TO and STEP, evaluated once, converted to i ahead
    moves = list.
    declare = context-declare.
    LOOP AT bounds INTO bound.
      number = position_operand( EXPORTING dump = dump statement = statement node = bound-source
                                           list = declare
                                 CHANGING ir = ir context = context conversions = moves ).
      IF number = 0.
        RETURN.
      ENDIF.
      first = loop-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = number CHANGING ir = ir first = first ).
      loop-arguments = first.
      number = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX number.
      argument-kind = bound-kind.
      MODIFY ir-arguments FROM argument INDEX number.
    ENDLOOP.

    " the variables: the row, INDEX INTO and the group
    work = helper_variable( EXPORTING dump = dump statement = statement name_node = row_node
                            CHANGING ir = ir context = context ).
    IF work = 0.
      RETURN.
    ENDIF.
    IF index_node <> 0.
      number = helper_variable( EXPORTING dump = dump statement = statement name_node = index_node
                                CHANGING ir = ir context = context ).
      IF number = 0.
        RETURN.
      ENDIF.
      first = loop-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = number CHANGING ir = ir first = first ).
      loop-arguments = first.
      number = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX number.
      argument-kind = `number`.
      MODIFY ir-arguments FROM argument INDEX number.
    ENDIF.
    IF group_node <> 0.
      group = helper_variable( EXPORTING dump = dump statement = statement name_node = group_node
                               CHANGING ir = ir context = context ).
      IF group = 0.
        RETURN.
      ENDIF.
    ENDIF.

    READ TABLE ir-tables INTO table INDEX table_source-table.
    READ TABLE ir-sources INTO work_source INDEX work.
    loop-target = work.
    same = abap_true.
    IF is_field_symbol( work_source-name ) = abap_true.
      loop-options = loop-options && ` assigning`.
      table-pointed = abap_true.
      MODIFY ir-tables FROM table INDEX table_source-table.
    ELSE.
      new_row-kind = `variable`.
      new_row-type = table-row_type.
      new_row-length = table-row_length.
      new_row-decimals = table-row_decimals.
      new_row-structure = table-row_structure.
      new_row-table = table-row_table.
      IF work_source-type = `table` AND new_row-type = `table`.
        same = compatible_tables( ir = ir a = work_source-table b = new_row-table ).
      ELSE.
        same = same_type( ir = ir a = work_source b = new_row ).
      ENDIF.
    ENDIF.
    IF same = abap_false.
      " a name that an earlier expression declared with another type: the row is moved into it
      IF groups = abap_true.
        message = |{ text }: a variable used with another type before is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      number = lines( ir-sources ).
      new_row-name = |%row{ number }|.
      loop-target = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
      declaration-kind = `data`.
      declaration-variable = loop-target.
      zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
    ENDIF.

    " WHERE: its operands evaluated once, behind the additions
    IF where_node <> 0.
      IF where_condition( EXPORTING dump = dump statement = statement node = where_node table = table_source-table
                          CHANGING ir = ir context = context row = loop ) = abap_false.
        RETURN.
      ENDIF.
      moves = loop-otherwise.
      freeze_condition( EXPORTING dump = dump statement = node id = loop-condition row = loop-label
                                  list = context-declare
                        CHANGING ir = ir moves = moves ).
      loop-otherwise = moves.
    ENDIF.
    IF of_group = abap_false.
      ir-loops = ir-loops + 1.
      loop-index = ir-loops.
    ENDIF.
    APPEND table_source-table TO context-looped.
    IF groups = abap_true.
      IF group_by( EXPORTING dump = dump node = 0 loop_node = statement parts = keys group = group list = list
                             rows = loop
                   CHANGING ir = ir context = context body = id ) = abap_false.
        id = 0.
      ENDIF.
      RETURN.
    ENDIF.
    loop_key-name = table_source-name.
    loop_key-table = table_source-table.
    loop_key-number = -1.
    APPEND loop_key TO context-loop_keys.
    id = zabap2g_ir=>new_list( CHANGING ir = ir ).
    loop-body = id.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = loop CHANGING ir = ir ).
    IF same = abap_false.
      message = value_move( EXPORTING target = work value = loop-target list = id CHANGING ir = ir ).
      IF message IS NOT INITIAL.
        message = |{ text }: { message }|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD iterated_table.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA keyword TYPE string.
    DATA type_node TYPE i.
    DATA value TYPE i.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA none TYPE zabap2g_ir=>ty_source.
    DATA given TYPE zabap2g_ir=>ty_source.
    DATA number TYPE i.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA moved TYPE zabap2g_ir=>ty_statement.

    id = 0.
    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level <> `expression`.
      keyword = upper_text( dump = dump node = child ).
    ENDIF.
    IF is_value( dump = dump node = inner ) = abap_true.
      id = new_value( EXPORTING dump = dump statement = statement node = inner like = none list = list
                      CHANGING ir = ir context = context ).
      " cleared behind the statement, as in built_operand
      IF id <> 0 AND keyword <> `COND` AND keyword <> `SWITCH`.
        APPEND id TO context-built.
      ENDIF.
      RETURN.
    ENDIF.
    number = lines( ir-sources ).
    IF keyword = `CONV` AND is_constructor( dump = dump children = children index = 1 ) = abap_true.
      READ TABLE children INTO type_node INDEX 2.
      child = value_body( dump = dump children = children index = 1 ).
      child = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
      result = value_type( EXPORTING dump = dump type_node = type_node CHANGING ir = ir context = context ).
      IF ( result-type = `table` OR result-type = `structure` ) AND child <> 0.
        result-name = |%new{ number }|.
        id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
        assign( EXPORTING dump = dump node = statement target_node = 0 target_id = id source_node = child
                          inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
                CHANGING ir = ir context = context ).
      ENDIF.
    ELSEIF row-kind = `MethodCallChain`.
      value = whole_comparand( EXPORTING dump = dump statement = statement node = inner
                               CHANGING ir = ir context = context ).
      IF value = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO given INDEX value.
      IF given-type = `table` OR given-type = `structure`.
        result-kind = `variable`.
        result-type = given-type.
        result-table = given-table.
        result-structure = given-structure.
        result-name = |%new{ number }|.
        id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
        moved-kind = `move`.
        moved-variable = id.
        moved-value = value.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = moved CHANGING ir = ir ).
      ENDIF.
    ENDIF.
    IF id <> 0.
      declaration-kind = `data`.
      declaration-variable = id.
      zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
      IF result-type = `table`.
        APPEND id TO context-built.
      ENDIF.
      RETURN.
    ENDIF.
    id = table_operand( EXPORTING dump = dump statement = statement node = inner
                        CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD share_group.
    DATA number TYPE i.
    DATA row TYPE zabap2g_ir=>ty_grouping.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    number = grouping.
    WHILE number <> 0.
      READ TABLE ir-groupings INTO row INDEX number.
      IF row-shared = abap_false.
        row-shared = abap_true.
        MODIFY ir-groupings FROM row INDEX number.
        declaration-kind = `data`.
        declaration-options = ` group`.
        declaration-index = number.
        zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
      ENDIF.
      number = row-outer.
    ENDWHILE.
  ENDMETHOD.

  METHOD reduce.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA let TYPE i.
    DATA next_node TYPE i.
    DATA name_node TYPE i.
    DATA iterated TYPE zabap2g_ir=>ty_ids.
    DATA passes TYPE i.
    DATA value TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.
    DATA looped TYPE zabap2g_ir=>ty_ids.
    DATA loop_keys TYPE ty_loop_keys.
    DATA moved TYPE zabap2g_ir=>ty_source.
    DATA move TYPE zabap2g_ir=>ty_statement.
    DATA text TYPE string.
    DATA message TYPE string.

    " the expressions inside are operands of their own, not of the position of this one
    place = context-place.
    where_row = context-where_row.
    looped = context-looped.
    loop_keys = context-loop_keys.
    CLEAR context-place.
    CLEAR context-where_row.
    children = zabap2g_cst=>children( dump = dump node = body ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      CASE row-kind.
        WHEN `Let`.
          let = child.
        WHEN `InlineFieldDefinition` OR `ReduceInitDefinition`.
          IF name_node = 0.
            name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Field` ).
          ENDIF.
          IF name_node = 0.
            name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression`
                                                   kind = `FieldSymbol` ).
          ENDIF.
        WHEN `For`.
          APPEND child TO iterated.
        WHEN `ReduceNext`.
          next_node = child.
      ENDCASE.
    ENDLOOP.
    target_row( EXPORTING target = target list = list CHANGING ir = ir ).
    IF let <> 0.
      helper_fields( EXPORTING dump = dump statement = statement node = let list = list
                     CHANGING ir = ir context = context ).
    ENDIF.
    helper_fields( EXPORTING dump = dump statement = statement node = body list = list
                   CHANGING ir = ir context = context ).
    passes = iterations( EXPORTING dump = dump statement = statement nodes = iterated list = list
                         CHANGING ir = ir context = context ).
    IF passes <> 0.
      reduce_next( EXPORTING dump = dump statement = statement node = next_node list = passes
                   CHANGING ir = ir context = context ).
    ENDIF.
    context-place = place.
    context-where_row = where_row.
    context-looped = looped.
    context-loop_keys = loop_keys.
    IF passes = 0.
      RETURN.
    ENDIF.
    " the result, moved to the target once
    value = helper_variable( EXPORTING dump = dump statement = statement name_node = name_node
                             CHANGING ir = ir context = context ).
    IF value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO moved INDEX value.
    IF moved-type = `dref`.
      move-kind = `move`.
      move-variable = target.
      move-value = value.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = move CHANGING ir = ir ).
      RETURN.
    ENDIF.
    message = value_move( EXPORTING target = target value = value list = list CHANGING ir = ir ).
    IF message IS NOT INITIAL.
      text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
      message = |REDUCE ... ( { text } ): { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD reduce_next.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA name TYPE string.
    DATA operator TYPE string.
    DATA target_node TYPE i.
    DATA variable TYPE i.
    DATA count TYPE i.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        operator = operator && word.
        CONTINUE.
      ENDIF.
      IF row-kind = `SimpleTarget`.
        target_node = child.
        CLEAR operator.
        CONTINUE.
      ENDIF.
      IF row-kind <> `Source`.
        CONTINUE.
      ENDIF.
      name = zabap2g_cst=>concat_tokens( dump = dump node = target_node ).
      count = strlen( name ) - 1.
      IF is_field_symbol( name ) = abap_true AND find( val = name sub = `>` ) = count AND operator = `=`.
        " the field symbol itself points elsewhere
        variable = target( EXPORTING dump = dump statement = statement node = target_node
                           CHANGING ir = ir context = context ).
        IF variable <> 0.
          point_symbol( EXPORTING dump = dump statement = statement variable = variable node = child list = list
                        CHANGING ir = ir context = context ).
        ENDIF.
        CONTINUE.
      ENDIF.
      assign( EXPORTING dump = dump node = statement target_node = target_node target_id = 0 source_node = child
                        inline_node = 0 operator = operator exact = abap_false calculation = abap_false list = list
              CHANGING ir = ir context = context ).
    ENDLOOP.
  ENDMETHOD.

  METHOD choose.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA body_row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA choice TYPE zabap2g_ir=>ty_statement.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA cleared TYPE zabap2g_ir=>ty_statement.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA link TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.
    DATA branch_list TYPE i.
    DATA source_node TYPE i.
    DATA calculation TYPE abap_bool.

    " the expressions inside are operands of their own, not of the position of this one
    place = context-place.
    where_row = context-where_row.
    CLEAR context-place.
    CLEAR context-where_row.
    READ TABLE dump-nodes INTO body_row INDEX body.
    IF body_row-kind = `Let` OR body_row-kind = `Source`.
      " EXACT type( value ) and EXACT type( LET ... IN value ), which have no body of their own: the helper fields, then
      " the value, assigned losslessly, an arithmetic expression as the lossless calculation
      source_node = body.
      IF body_row-kind = `Let`.
        target_row( EXPORTING target = target list = list CHANGING ir = ir ).
        helper_fields( EXPORTING dump = dump statement = statement node = body list = list
                       CHANGING ir = ir context = context ).
        source_node = body_row-next_sibling.
      ENDIF.
      calculation = is_arithmetic( dump = dump node = source_node ).
      assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = source_node
                        inline_node = 0 operator = `=` exact = abap_true calculation = calculation list = list
              CHANGING ir = ir context = context ).
      context-place = place.
      context-where_row = where_row.
      RETURN.
    ENDIF.
    choice-kind = `if`.
    IF body_row-kind = `SwitchBody`.
      choice-kind = `case`.
    ENDIF.
    choice-variable = target.
    children = zabap2g_cst=>children( dump = dump node = body ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        IF word = `WHEN`.
          CLEAR branch.
          CLEAR values.
        ENDIF.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Let`.
          target_row( EXPORTING target = target list = list CHANGING ir = ir ).
          IF word = `THEN` OR word = `ELSE`.
            " the helper fields of a branch, assigned only when the branch is taken
            branch_list = zabap2g_ir=>new_list( CHANGING ir = ir ).
            helper_fields( EXPORTING dump = dump statement = statement node = child list = branch_list
                           CHANGING ir = ir context = context ).
          ELSE.
            helper_fields( EXPORTING dump = dump statement = statement node = child list = list
                           CHANGING ir = ir context = context ).
          ENDIF.
        WHEN `Cond`.
          branch-condition = condition( EXPORTING dump = dump statement = statement cond = child
                                        CHANGING ir = ir context = context ).
        WHEN `Source`.
          CASE word.
            WHEN `WHEN` OR `OR`.
              APPEND child TO values.
            WHEN `THEN`.
              IF choice-kind = `case`.
                branch-condition = when_condition( EXPORTING dump = dump statement = statement operand = choice-value
                                                             values = values
                                                   CHANGING ir = ir context = context ).
              ENDIF.
              branch-body = branch_list.
              CLEAR branch_list.
              IF branch-body = 0.
                branch-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
              ENDIF.
              chosen_result( EXPORTING dump = dump statement = statement node = child target = target type = type
                                       whole = whole list = branch-body
                             CHANGING ir = ir context = context ).
              link = choice-branches.
              zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = link ).
              choice-branches = link.
            WHEN `ELSE`.
              choice-otherwise = branch_list.
              CLEAR branch_list.
              IF choice-otherwise = 0.
                choice-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
              ENDIF.
              chosen_result( EXPORTING dump = dump statement = statement node = child target = target type = type
                                       whole = whole list = choice-otherwise
                             CHANGING ir = ir context = context ).
            WHEN OTHERS.
              IF choice-kind = `if`.
                " CONV type( LET ... IN value )
                chosen_result( EXPORTING dump = dump statement = statement node = child target = target type = type
                                         whole = whole list = list
                               CHANGING ir = ir context = context ).
              ELSEIF is_calculation( dump = dump node = child ) = abap_true.
                choice-value = case_operand( EXPORTING dump = dump statement = statement node = child
                                             CHANGING ir = ir context = context ).
              ELSE.
                choice-value = whole_comparand( EXPORTING dump = dump statement = statement node = child
                                                CHANGING ir = ir context = context ).
              ENDIF.
              IF choice-kind = `case` AND choice-value <> 0.
                target_row( EXPORTING target = target list = list CHANGING ir = ir ).
                choice-value = operand_once( EXPORTING dump = dump statement = statement id = choice-value list = list
                                                       context = context
                                             CHANGING ir = ir ).
              ENDIF.
          ENDCASE.
        WHEN OTHERS.
          text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          message = |{ text }: not compiled in COND and SWITCH yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      ENDCASE.
    ENDLOOP.
    context-place = place.
    context-where_row = where_row.
    IF body_row-kind = `ConvBody`.
      RETURN.
    ENDIF.
    IF choice-otherwise = 0.
      choice-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
      cleared-kind = `clear`.
      cleared-variable = target.
      zabap2g_ir=>append_statement( EXPORTING list = choice-otherwise statement = cleared CHANGING ir = ir ).
    ENDIF.
    IF choice-kind = `case`.
      " the list in front of the first WHEN of a CASE
      choice-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = choice CHANGING ir = ir ).
  ENDMETHOD.

  METHOD chosen_result.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA keyword TYPE i.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA named TYPE i.
    DATA text TYPE string.
    DATA target_source TYPE zabap2g_ir=>ty_source.

    " the target itself keeps its value and its rows
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    text = to_lower( text ).
    READ TABLE ir-sources INTO target_source INDEX target.
    IF text = plain_name( target_source-name ) AND target_source-kind <> `substring`.
      RETURN.
    ENDIF.
    IF whole = abap_true AND type <> 0 AND is_value( dump = dump node = inner ) = abap_true.
      children = zabap2g_cst=>children( dump = dump node = inner ).
      READ TABLE children INTO keyword INDEX 1.
      READ TABLE children INTO type_node INDEX 2.
      body = value_body( dump = dump children = children index = 1 ).
      named = declared_type( dump = dump node = type_node ).
      IF named = type AND upper_text( dump = dump node = keyword ) <> `CONV`
          AND is_construction( dump = dump body = body ) = abap_true.
        construct( EXPORTING dump = dump statement = statement body = body target = target type = type whole = whole
                             list = list
                   CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = node
                      inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
            CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD new_value.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA type TYPE i.
    DATA count TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA findings TYPE i.
    DATA keyword TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO type_node INDEX 2.
    body = value_body( dump = dump children = children index = 1 ).
    result = value_type( EXPORTING dump = dump type_node = type_node CHANGING ir = ir context = context ).
    IF body <> 0.
      READ TABLE dump-nodes INTO row INDEX body.
    ENDIF.
    IF row-kind = `FilterBody`.
      id = filter_value( EXPORTING dump = dump statement = statement body = body type = result list = list
                         CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " # in a position that the dump has no type for
    IF result-kind IS INITIAL AND like-type IS NOT INITIAL
        AND zabap2g_cst=>concat_tokens( dump = dump node = type_node ) = `#`.
      result-kind = `variable`.
      result-type = like-type.
      result-length = like-length.
      result-decimals = like-decimals.
      result-structure = like-structure.
      result-table = like-table.
    ENDIF.
    IF result-kind IS INITIAL OR context-declare = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
      READ TABLE children INTO count INDEX 1.
      keyword = upper_text( dump = dump node = count ).
      message = |{ text }: { keyword } of this type is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    count = lines( ir-sources ).
    result-name = |%new{ count }|.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
    findings = lines( context-findings ).
    IF is_construction( dump = dump body = body ) = abap_true.
      type = declared_type( dump = dump node = type_node ).
      construct( EXPORTING dump = dump statement = statement body = body target = id type = type whole = abap_true
                           list = list
                 CHANGING ir = ir context = context ).
    ELSE.
      value_into( EXPORTING dump = dump statement = statement body = body target = id list = list
                  CHANGING ir = ir context = context ).
    ENDIF.
    IF lines( context-findings ) > findings.
      id = 0.
    ENDIF.
  ENDMETHOD.

  METHOD value_move.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA same TYPE abap_bool.

    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    IF target_source-type = `table` AND value_source-type = `table`.
      message = table_move( EXPORTING target = target value = value list = list exact = abap_false CHANGING ir = ir ).
      RETURN.
    ENDIF.
    IF target_source-type = `structure` OR value_source-type = `structure`.
      same = abap_false.
      IF target_source-type = value_source-type.
        same = compatible( ir = ir a = target_source-structure b = value_source-structure ).
      ENDIF.
      IF same = abap_false.
        message = structure_move( ir = ir target = target_source value = value_source ).
        IF message IS NOT INITIAL.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    statement-kind = `move`.
    statement-variable = target.
    statement-value = value.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD construct.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA base TYPE i.
    DATA let TYPE i.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA start TYPE zabap2g_ir=>ty_statement.
    DATA rows TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA findings TYPE i.
    DATA iterated TYPE zabap2g_ir=>ty_ids.
    DATA passes TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.
    DATA looped TYPE zabap2g_ir=>ty_ids.
    DATA loop_keys TYPE ty_loop_keys.

    READ TABLE ir-sources INTO target_source INDEX target.
    IF body <> 0.
      READ TABLE dump-nodes INTO row INDEX body.
      IF row-kind = `ReduceBody`.
        reduce( EXPORTING dump = dump statement = statement body = body target = target list = list
                CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      IF row-kind = `FilterBody`.
        filter_assignment( EXPORTING dump = dump statement = statement body = body target = target list = list
                           CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      IF row-kind = `CorrespondingBody`.
        correspond( EXPORTING dump = dump statement = statement body = body target = target type = type whole = whole
                              list = list
                    CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      IF row-kind <> `ValueBody`.
        choose( EXPORTING dump = dump statement = statement body = body target = target type = type whole = whole
                          list = list
                CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      children = zabap2g_cst=>children( dump = dump node = body ).
    ENDIF.
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      CASE row-kind.
        WHEN `ValueBase`.
          base = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
        WHEN `Let`.
          let = child.
        WHEN `For`.
          APPEND child TO iterated.
        WHEN `FieldAssignment` OR `ValueBodyLine`.
        WHEN OTHERS.
          text = to_upper( row-kind ).
          message = |VALUE with { text } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
    ENDLOOP.
    start-variable = target.
    rows = list.
    findings = lines( context-findings ).
    IF let <> 0.
      " before the target changes, but behind the search of a row itab[ ... ]
      target_row( EXPORTING target = target list = list CHANGING ir = ir ).
      helper_fields( EXPORTING dump = dump statement = statement node = let list = list
                     CHANGING ir = ir context = context ).
    ENDIF.
    IF base = 0.
      IF target_source-type = `table` AND children IS NOT INITIAL.
        start-kind = `construct`.
        start-options = ` clear`.
        rows = zabap2g_ir=>new_list( CHANGING ir = ir ).
      ELSE.
        start-kind = `clear`.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = start CHANGING ir = ir ).
      ENDIF.
    ELSE.
      IF start_value( EXPORTING dump = dump statement = statement base = base target = target type = type
                                whole = whole list = list
                      CHANGING ir = ir context = context ) = abap_false.
        IF target_source-type = `table`.
          start-kind = `construct`.
          rows = zabap2g_ir=>new_list( CHANGING ir = ir ).
        ENDIF.
      ENDIF.
    ENDIF.
    IF target_source-type = `table` AND iterated IS NOT INITIAL.
      " FOR: the rows behind it are put in for each pass
      place = context-place.
      where_row = context-where_row.
      looped = context-looped.
      loop_keys = context-loop_keys.
      CLEAR context-place.
      CLEAR context-where_row.
      passes = iterations( EXPORTING dump = dump statement = statement nodes = iterated list = rows
                           CHANGING ir = ir context = context ).
      IF passes <> 0.
        construct_rows( EXPORTING dump = dump statement = statement nodes = children target = target list = passes
                        CHANGING ir = ir context = context ).
      ENDIF.
      context-place = place.
      context-where_row = where_row.
      context-looped = looped.
      context-loop_keys = loop_keys.
    ELSEIF target_source-type = `table`.
      construct_rows( EXPORTING dump = dump statement = statement nodes = children target = target list = rows
                      CHANGING ir = ir context = context ).
    ELSE.
      LOOP AT children INTO child.
        READ TABLE dump-nodes INTO row INDEX child.
        IF row-kind = `FieldAssignment`.
          construct_component( EXPORTING dump = dump statement = statement node = child target = target list = list
                               CHANGING ir = ir context = context ).
        ENDIF.
      ENDLOOP.
    ENDIF.
    IF lines( context-findings ) = findings AND start-kind = `construct`.
      start-body = rows.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = start CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD names_target.
    DATA inner TYPE i.
    DATA text TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.

    same = abap_false.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    text = to_lower( text ).
    READ TABLE ir-sources INTO source INDEX target.
    IF text = plain_name( source-name ) OR ( target = context-written AND text = context-written_text ).
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD start_value.
    DATA base_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA named TYPE i.
    DATA own TYPE abap_bool.

    " the target itself keeps its value and its rows
    kept = names_target( dump = dump node = base target = target ir = ir context = context ).
    IF kept = abap_true.
      RETURN.
    ENDIF.
    " another start value: built where the new value is for a constructor expression of the same type, assigned otherwise
    own = abap_false.
    base_node = unparenthesized( dump = dump node = base ).
    IF is_value( dump = dump node = base_node ) = abap_true.
      children = zabap2g_cst=>children( dump = dump node = base_node ).
      READ TABLE children INTO type_node INDEX 2.
      body = value_body( dump = dump children = children index = 1 ).
      IF is_construction( dump = dump body = body ) = abap_true.
        named = declared_type( dump = dump node = type_node ).
        IF named <> 0 AND named = type.
          own = abap_true.
        ENDIF.
        IF zabap2g_cst=>concat_tokens( dump = dump node = type_node ) = `#`.
          own = abap_true.
        ENDIF.
      ENDIF.
    ENDIF.
    IF own = abap_true.
      construct( EXPORTING dump = dump statement = statement body = body target = target type = type
                           whole = whole list = list
                 CHANGING ir = ir context = context ).
    ELSE.
      target_place( EXPORTING target = target list = list CHANGING ir = ir ).
      assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = base
                        inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
              CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD correspond.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA base TYPE i.
    DATA operand TYPE i.
    DATA rest TYPE zabap2g_ir=>ty_ids.
    DATA manner TYPE ty_manner.
    DATA rules TYPE ty_rules.
    DATA levels TYPE i.
    DATA structure TYPE i.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA copied TYPE zabap2g_ir=>ty_source.
    DATA number TYPE i.
    DATA value TYPE i.
    DATA copy TYPE i.
    DATA kept TYPE abap_bool.
    DATA self TYPE abap_bool.
    DATA options TYPE string.
    DATA statement_row TYPE zabap2g_ir=>ty_statement.
    DATA findings TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
    children = zabap2g_cst=>children( dump = dump node = body ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression`.
        CASE row-kind.
          WHEN `CorrespondingBodyBase`.
            base = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
            word = upper_text( dump = dump node = child ).
            IF find( val = word sub = `APPENDING` ) = 0.
              manner-keeping = abap_true.
            ENDIF.
          WHEN `Source`.
            IF operand = 0.
              operand = child.
            ENDIF.
          WHEN OTHERS.
            APPEND child TO rest.
        ENDCASE.
        CONTINUE.
      ENDIF.
      word = upper_text( dump = dump node = child ).
      CASE word.
        WHEN `DEEP`.
          manner-deep = abap_true.
        WHEN `DISCARDING`.
          manner-discard = abap_true.
        WHEN `DUPLICATES`.
        WHEN `EXCEPT` OR `*`.
          APPEND child TO rest.
        WHEN `FROM`.
          lookup( EXPORTING dump = dump statement = statement body = body target = target list = list
                  CHANGING ir = ir context = context ).
          RETURN.
        WHEN OTHERS.
          message = |CORRESPONDING ... ( { text } ): { word } is not compiled|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
    ENDLOOP.

    " the expressions inside are operands of their own, not of the position of this one
    place = context-place.
    where_row = context-where_row.
    CLEAR context-place.
    CLEAR context-where_row.
    findings = lines( context-findings ).
    READ TABLE ir-sources INTO target_source INDEX target.
    target_row( EXPORTING target = target list = list CHANGING ir = ir ).
    IF rest IS NOT INITIAL.
      levels = 1.
      manner-level = 1.
      structure = target_source-structure.
      IF target_source-type = `table`.
        READ TABLE ir-tables INTO table INDEX target_source-table.
        structure = table-row_structure.
      ENDIF.
      mapping_rules( EXPORTING dump = dump statement = statement nodes = rest structure = structure level = 1
                               list = list
                     CHANGING ir = ir context = context rules = rules levels = levels ).
    ENDIF.
    IF base <> 0.
      kept = start_value( EXPORTING dump = dump statement = statement base = base target = target type = type
                                    whole = whole list = list
                          CHANGING ir = ir context = context ).
    ENDIF.
    " the target as its own operand: nothing is assigned, or with a mapping the components of a copy
    self = names_target( dump = dump node = operand target = target ir = ir context = context ).
    IF self = abap_false OR manner-level <> 0.
      value = corresponding_operand( EXPORTING dump = dump statement = statement node = operand list = list
                                     CHANGING ir = ir context = context ).
    ENDIF.
    context-place = place.
    context-where_row = where_row.
    IF value = 0 OR lines( context-findings ) > findings.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value_source INDEX value.
    message = ``.
    IF self = abap_true.
      copied-kind = `variable`.
      copied-type = value_source-type.
      copied-structure = value_source-structure.
      copied-table = value_source-table.
      number = lines( ir-sources ).
      copied-name = |%new{ number }|.
      copy = zabap2g_ir=>add_source( EXPORTING source = copied CHANGING ir = ir ).
      statement_row-kind = `data`.
      statement_row-variable = copy.
      zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = statement_row CHANGING ir = ir ).
      message = value_move( EXPORTING target = copy value = value list = list CHANGING ir = ir ).
      value = copy.
      options = ` copied`.
    ENDIF.
    IF message IS INITIAL AND target_source-type = `table` AND value_source-type = `table`.
      options = options && ` build`.
      IF base <> 0.
        options = options && ` keeping`.
        IF kept = abap_false.
          options = options && ` held`.
        ENDIF.
      ENDIF.
      message = corresponding_rows( EXPORTING target = target value = value manner = manner rules = rules
                                              options = options list = list
                                    CHANGING ir = ir ).
    ELSEIF message IS INITIAL AND target_source-type = `structure` AND value_source-type = `structure`.
      IF base = 0.
        CLEAR statement_row.
        statement_row-kind = `clear`.
        statement_row-variable = target.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement_row CHANGING ir = ir ).
      ENDIF.
      " under another name the operand can be the target only behind a field symbol, a reference or a row
      IF manner-level <> 0 AND self = abap_false
          AND ( target_source-name CA `<>%` OR value_source-name CA `<>%` )
          AND compatible( ir = ir a = target_source-structure b = value_source-structure ) = abap_true.
        CLEAR statement_row.
        statement_row-kind = `corresponding_self`.
        statement_row-variable = target.
        statement_row-value = value.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement_row CHANGING ir = ir ).
      ENDIF.
      " DISCARDING DUPLICATES is for a table and the tables in its rows only
      manner-discard = abap_false.
      message = corresponding_components( EXPORTING target = target value = value manner = manner rules = rules
                                                    list = list
                                          CHANGING ir = ir ).
    ELSEIF message IS INITIAL.
      message = `only two structures or two tables are compiled yet`.
    ENDIF.
    IF message IS NOT INITIAL.
      message = |CORRESPONDING ... ( { text } ): { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD lookup.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA operand TYPE i.
    DATA by_node TYPE i.
    DATA key_node TYPE i.
    DATA rest TYPE zabap2g_ir=>ty_ids.
    DATA mapped TYPE abap_bool.
    DATA pair TYPE ty_lookup_pair.
    DATA pairs TYPE ty_lookup_pairs.
    DATA rule TYPE ty_rule.
    DATA rules TYPE ty_rules.
    DATA manner TYPE ty_manner.
    DATA levels TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.
    DATA findings TYPE i.
    DATA self TYPE abap_bool.
    DATA statement_row TYPE zabap2g_ir=>ty_statement.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA by_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA by_table TYPE zabap2g_ir=>ty_table.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA number TYPE i.
    DATA value TYPE i.
    DATA changed TYPE i.
    DATA by TYPE i.
    DATA copy TYPE i.
    DATA left TYPE i.
    DATA right TYPE i.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA found TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
    children = zabap2g_cst=>children( dump = dump node = body ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      word = upper_text( dump = dump node = child ).
      IF row-kind = `CorrespondingBodyMapping` OR word = `EXCEPT`.
        mapped = abap_true.
      ENDIF.
      IF mapped = abap_true.
        APPEND child TO rest.
        CONTINUE.
      ENDIF.
      IF row-level <> `expression`.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Source`.
          IF operand = 0.
            operand = child.
          ELSE.
            by_node = child.
          ENDIF.
        WHEN `SimpleName`.
          key_node = child.
        WHEN `ComponentName`.
          pair-key = to_lower( word ).
        WHEN `ComponentChain`.
          pair-row = to_lower( word ).
          APPEND pair TO pairs.
      ENDCASE.
    ENDLOOP.
    IF context-declare = 0 OR operand = 0 OR by_node = 0 OR pairs IS INITIAL.
      message = |CORRESPONDING ... ( { text } ): not compiled here yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the expressions inside are operands of their own, not of the position of this one; both tables are evaluated
    " before anything changes
    place = context-place.
    where_row = context-where_row.
    CLEAR context-place.
    CLEAR context-where_row.
    findings = lines( context-findings ).
    self = names_target( dump = dump node = operand target = target ir = ir context = context ).
    IF self = abap_true.
      target_row( EXPORTING target = target list = list CHANGING ir = ir ).
      value = target.
    ELSE.
      value = corresponding_operand( EXPORTING dump = dump statement = statement node = operand list = list
                                     CHANGING ir = ir context = context ).
    ENDIF.
    IF value <> 0.
      by = corresponding_operand( EXPORTING dump = dump statement = statement node = by_node list = list
                                  CHANGING ir = ir context = context ).
    ENDIF.
    IF by <> 0 AND self = abap_true
        AND names_target( dump = dump node = by_node target = target ir = ir context = context ) = abap_true.
      " the table itself is searched as it was
      READ TABLE ir-sources INTO by_source INDEX by.
      copy = filter_table( EXPORTING table = by_source-table CHANGING ir = ir context = context ).
      message = table_move( EXPORTING target = copy value = by list = list exact = abap_false CHANGING ir = ir ).
      by = copy.
    ENDIF.
    IF by <> 0 AND key_node <> 0.
      by = by_key( EXPORTING dump = dump statement = statement id = by node = key_node
                   CHANGING ir = ir context = context ).
    ENDIF.
    context-place = place.
    context-where_row = where_row.
    IF value = 0 OR by = 0 OR lines( context-findings ) > findings.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    READ TABLE ir-sources INTO by_source INDEX by.
    READ TABLE ir-tables INTO table INDEX value_source-table.
    READ TABLE ir-tables INTO by_table INDEX by_source-table.

    " the table changed: the target itself; a table of this statement, which nothing else reads; or a copy of itab
    changed = value.
    IF self = abap_false.
      READ TABLE context-built TRANSPORTING NO FIELDS WITH KEY table_line = value.
      IF sy-subrc <> 0.
        IF find( val = target_source-name sub = `%` ) = 0 AND target_source-table = value_source-table.
          " the target is such a table itself
          changed = target.
        ELSE.
          changed = filter_table( EXPORTING table = value_source-table CHANGING ir = ir context = context ).
        ENDIF.
        message = table_move( EXPORTING target = changed value = value list = list exact = abap_false
                              CHANGING ir = ir ).
      ENDIF.
    ENDIF.

    " what a row takes: as the mapping says, and by name but for the components behind USING
    levels = 1.
    manner-level = 1.
    IF rest IS NOT INITIAL.
      mapping_rules( EXPORTING dump = dump statement = statement nodes = rest structure = table-row_structure
                               level = 1 list = list
                     CHANGING ir = ir context = context rules = rules levels = levels ).
    ENDIF.
    rule-level = 1.
    rule-except = abap_true.
    LOOP AT pairs INTO pair.
      " the first rule for a component holds, so that a mapping goes first
      rule-target = pair-key.
      APPEND rule TO rules.
      rule-target = pair-row.
      APPEND rule TO rules.
    ENDLOOP.

    statement_row-kind = `lookup`.
    statement_row-variable = changed.
    statement_row-value = changed.
    statement_row-index = by.
    IF by_table-kind = `hashed`.
      statement_row-options = ` hashed`.
    ENDIF.
    IF lookup_writes_key( ir = ir table = value_source-table from = by_table-row_structure rules = rules ) = abap_true.
      statement_row-options = statement_row-options && ` rekey`.
    ENDIF.
    " the row changed and the row found, named as no ABAP name can be
    number = lines( ir-sources ).
    variable-kind = `variable`.
    variable-type = `structure`.
    variable-structure = by_table-row_structure.
    variable-name = |%source{ number }|.
    statement_row-label = zabap2g_ir=>add_source( EXPORTING source = variable CHANGING ir = ir ).
    variable-structure = table-row_structure.
    variable-name = |%row{ number }|.
    statement_row-target = zabap2g_ir=>add_source( EXPORTING source = variable CHANGING ir = ir ).
    " the whole key in its order, whatever the order behind USING
    SPLIT by_table-keys AT ` ` INTO TABLE keys.
    LOOP AT keys INTO key.
      found = abap_false.
      LOOP AT pairs INTO pair.
        IF pair-key = key.
          found = abap_true.
          EXIT.
        ENDIF.
      ENDLOOP.
      left = 0.
      right = 0.
      IF found = abap_true.
        left = path_source( EXPORTING base = statement_row-label path = pair-key offset = `` length = ``
                            CHANGING ir = ir ).
        right = path_source( EXPORTING base = statement_row-target path = pair-row offset = `` length = ``
                             CHANGING ir = ir ).
      ENDIF.
      IF left = 0 OR right = 0.
        message = |the component { key } of the key is not compiled yet|.
        EXIT.
      ENDIF.
      add_comparison( EXPORTING kind = `part eq` left = left right = right
                      CHANGING ir = ir filtering = statement_row ).
    ENDLOOP.
    IF message IS INITIAL.
      statement_row-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
      message = corresponding_components( EXPORTING target = statement_row-target value = statement_row-label
                                                    manner = manner rules = rules list = statement_row-body
                                          CHANGING ir = ir ).
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement_row CHANGING ir = ir ).
    ENDIF.
    IF message IS INITIAL AND changed <> target.
      message = table_move( EXPORTING target = target value = changed list = list exact = abap_false
                            CHANGING ir = ir ).
    ENDIF.
    IF message IS NOT INITIAL.
      message = |CORRESPONDING ... ( { text } ): { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD lookup_writes_key.
    DATA row TYPE zabap2g_ir=>ty_table.
    DATA number TYPE i.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA name TYPE string.
    DATA other TYPE string.
    DATA rule TYPE ty_rule.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA known TYPE abap_bool.
    DATA none_by_name TYPE abap_bool.

    result = abap_false.
    LOOP AT rules INTO rule.
      IF rule-level = 1 AND rule-target = `*`.
        none_by_name = abap_true.
      ENDIF.
    ENDLOOP.
    LOOP AT ir-tables INTO row.
      number = number + 1.
      IF row-base <> table AND ( number <> table OR row-kind = `standard` ).
        CONTINUE.
      ENDIF.
      SPLIT row-keys AT ` ` INTO TABLE keys.
      LOOP AT keys INTO key.
        IF key = `table_line`.
          result = abap_true.
          RETURN.
        ENDIF.
        " a component of a structure is written with it
        SPLIT key AT `-` INTO name other.
        known = abap_false.
        LOOP AT rules INTO rule.
          IF rule-level = 1 AND rule-target = name.
            known = abap_true.
            EXIT.
          ENDIF.
        ENDLOOP.
        IF known = abap_true.
          IF rule-except = abap_false.
            result = abap_true.
          ENDIF.
          CONTINUE.
        ENDIF.
        IF none_by_name = abap_true.
          CONTINUE.
        ENDIF.
        LOOP AT ir-components INTO component.
          IF component-structure = from AND component-name = name.
            result = abap_true.
          ENDIF.
        ENDLOOP.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD filter.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA table_node TYPE i.
    DATA by_node TYPE i.
    DATA key_node TYPE i.
    DATA by_key_node TYPE i.
    DATA where_node TYPE i.
    DATA place TYPE string.
    DATA where_row TYPE i.
    DATA findings TYPE i.
    DATA filtering TYPE zabap2g_ir=>ty_statement.
    DATA flipped TYPE abap_bool.
    DATA with_table TYPE abap_bool.
    DATA keyed_table TYPE i.
    DATA other_table TYPE i.
    DATA keyed TYPE i.
    DATA other TYPE i.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA selected TYPE zabap2g_ir=>ty_source.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA number TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    children = zabap2g_cst=>children( dump = dump node = body ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        IF word = `EXCEPT`.
          filtering-options = ` except`.
        ENDIF.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Source`.
          IF table_node = 0.
            table_node = child.
          ELSE.
            by_node = child.
          ENDIF.
        WHEN `SimpleName`.
          IF by_node = 0.
            key_node = child.
          ELSE.
            by_key_node = child.
          ENDIF.
        WHEN `ComponentCond`.
          where_node = child.
      ENDCASE.
    ENDLOOP.
    IF context-declare = 0 OR table_node = 0 OR where_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
      message = |FILTER ... ( { text } ): not compiled here yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the expressions inside are operands of their own, not of the position of this one
    place = context-place.
    where_row = context-where_row.
    CLEAR context-place.
    CLEAR context-where_row.
    findings = lines( context-findings ).
    filtering-kind = `filter`.
    filtering-value = corresponding_operand( EXPORTING dump = dump statement = statement node = table_node list = list
                                             CHANGING ir = ir context = context ).
    IF by_node <> 0 AND filtering-value <> 0.
      filtering-index = corresponding_operand( EXPORTING dump = dump statement = statement node = by_node list = list
                                               CHANGING ir = ir context = context ).
    ENDIF.
    IF key_node <> 0 AND filtering-value <> 0.
      filtering-value = by_key( EXPORTING dump = dump statement = statement id = filtering-value node = key_node
                                CHANGING ir = ir context = context ).
    ENDIF.
    IF by_key_node <> 0 AND filtering-index <> 0.
      filtering-index = by_key( EXPORTING dump = dump statement = statement id = filtering-index node = by_key_node
                                CHANGING ir = ir context = context ).
    ENDIF.
    IF filtering-value <> 0 AND ( filtering-index <> 0 OR by_node = 0 ) AND lines( context-findings ) = findings.
      READ TABLE ir-sources INTO source INDEX filtering-value.
      keyed_table = source-table.
      other_table = source-table.
      READ TABLE ir-tables INTO table INDEX source-table.
      selected-kind = `variable`.
      selected-type = `table`.
      selected-table = source-table.
      IF table-base <> 0.
        selected-table = table-base.
      ENDIF.
      IF by_node <> 0.
        with_table = abap_true.
        READ TABLE ir-sources INTO source INDEX filtering-index.
        IF key_node = 0.
          flipped = abap_true.
          keyed_table = source-table.
          filtering-options = filtering-options && ` in by`.
        ELSE.
          other_table = source-table.
          filtering-options = filtering-options && ` in`.
        ENDIF.
      ENDIF.
      READ TABLE ir-tables INTO table INDEX keyed_table.
      IF table-kind = `hashed`.
        filtering-options = filtering-options && ` hashed`.
      ENDIF.
      number = lines( ir-sources ).
      variable-kind = `variable`.
      variable-type = table-row_type.
      variable-length = table-row_length.
      variable-decimals = table-row_decimals.
      variable-structure = table-row_structure.
      variable-table = table-row_table.
      variable-name = |%where{ number }|.
      keyed = zabap2g_ir=>add_source( EXPORTING source = variable CHANGING ir = ir ).
      filtering-label = keyed.
      READ TABLE ir-tables INTO table INDEX other_table.
      variable-type = table-row_type.
      variable-length = table-row_length.
      variable-decimals = table-row_decimals.
      variable-structure = table-row_structure.
      variable-table = table-row_table.
      variable-name = |%key{ number }|.
      other = zabap2g_ir=>add_source( EXPORTING source = variable CHANGING ir = ir ).
      filtering-target = other.
      IF with_table = abap_false.
        declaration-kind = `data`.
        declaration-variable = filtering-target.
        zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
      ENDIF.
      filter_comparisons( EXPORTING dump = dump statement = statement node = where_node keyed = keyed
                                    other = other with_table = with_table flipped = flipped
                                    table = keyed_table list = list
                          CHANGING ir = ir context = context filtering = filtering ).
    ENDIF.
    context-place = place.
    context-where_row = where_row.
    IF filtering-arguments = 0 OR lines( context-findings ) > findings.
      RETURN.
    ENDIF.
    selected-name = |%filter{ number }|.
    id = zabap2g_ir=>add_source( EXPORTING source = selected CHANGING ir = ir ).
    filtering-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = filtering CHANGING ir = ir ).
  ENDMETHOD.

  METHOD filter_comparisons.
    DATA compares TYPE zabap2g_ir=>ty_ids.
    DATA compare TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA comparison TYPE ty_comparison.
    DATA comparisons TYPE ty_comparisons.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA found TYPE i.
    DATA position TYPE i.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA path TYPE string.
    DATA key_path TYPE string.
    DATA value_node TYPE i.
    DATA initial TYPE abap_bool.
    DATA negated TYPE abap_bool.
    DATA cleared TYPE zabap2g_ir=>ty_statement.
    DATA findings TYPE i.

    findings = lines( context-findings ).
    compares = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT compares INTO compare.
      READ TABLE dump-nodes INTO row INDEX compare.
      text = zabap2g_cst=>concat_tokens( dump = dump node = compare ).
      IF row-level <> `expression`.
        word = to_upper( text ).
        IF word <> `AND`.
          message = |FILTER ... WHERE ... { text }: this condition is not compiled|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        CONTINUE.
      ENDIF.
      CLEAR comparison.
      CLEAR path.
      CLEAR value_node.
      CLEAR message.
      initial = abap_false.
      negated = abap_false.
      children = zabap2g_cst=>children( dump = dump node = compare ).
      LOOP AT children INTO child.
        READ TABLE dump-nodes INTO row INDEX child.
        word = upper_text( dump = dump node = child ).
        IF row-level <> `expression`.
          CASE word.
            WHEN `IS`.
            WHEN `NOT`.
              negated = abap_true.
            WHEN `INITIAL`.
              initial = abap_true.
            WHEN OTHERS.
              message = `this condition`.
          ENDCASE.
          CONTINUE.
        ENDIF.
        CASE row-kind.
          WHEN `ComponentChainSimple`.
            path = to_lower( word ).
          WHEN `CompareOperator`.
            comparison-operator = filter_operator( word ).
          WHEN `Source`.
            value_node = child.
          WHEN OTHERS.
            message = `this condition`.
        ENDCASE.
      ENDLOOP.
      IF path CA `+(`.
        message = `a subfield of a component`.
      ELSEIF initial = abap_true AND with_table = abap_false.
        comparison-operator = `eq`.
        IF negated = abap_true.
          comparison-operator = `ne`.
        ENDIF.
      ELSEIF path IS INITIAL OR value_node = 0 OR comparison-operator IS INITIAL.
        message = `this condition`.
      ENDIF.
      IF message IS NOT INITIAL.
        message = |FILTER ... WHERE { text }: { message } is not compiled|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      " the component of the table whose key is used, and the other operand
      key_path = path.
      IF with_table = abap_true.
        word = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
        word = to_lower( word ).
        IF flipped = abap_true.
          key_path = word.
          CASE comparison-operator.
            WHEN `lt`.
              comparison-operator = `gt`.
            WHEN `le`.
              comparison-operator = `ge`.
            WHEN `gt`.
              comparison-operator = `lt`.
            WHEN `ge`.
              comparison-operator = `le`.
          ENDCASE.
        ELSE.
          path = word.
        ENDIF.
      ENDIF.
      comparison-path = key_path.
      comparison-left = path_source( EXPORTING base = keyed path = key_path offset = `` length = `` CHANGING ir = ir ).
      comparison-right = path_source( EXPORTING base = other path = path offset = `` length = `` CHANGING ir = ir ).
      IF comparison-left = 0 OR comparison-right = 0.
        message = |FILTER ... WHERE { text }: this component is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF initial = abap_true.
        CLEAR cleared.
        cleared-kind = `clear`.
        cleared-variable = comparison-right.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = cleared CHANGING ir = ir ).
      ELSEIF with_table = abap_false.
        " converted to the type of the component, which a calculation is done in
        assign( EXPORTING dump = dump node = statement target_node = 0 target_id = comparison-right
                          source_node = value_node inline_node = 0 operator = `=` exact = abap_false
                          calculation = abap_false list = list
                CHANGING ir = ir context = context ).
        IF lines( context-findings ) > findings.
          RETURN.
        ENDIF.
      ENDIF.
      APPEND comparison TO comparisons.
    ENDLOOP.

    " the initial part of the key: components compared with =, and one behind them with an order
    READ TABLE ir-tables INTO table_row INDEX table.
    SPLIT table_row-keys AT ` ` INTO TABLE keys.
    LOOP AT keys INTO key.
      found = 0.
      position = 0.
      LOOP AT comparisons INTO comparison.
        position = position + 1.
        IF comparison-path = key AND comparison-operator <> `ne`.
          found = position.
        ENDIF.
      ENDLOOP.
      IF found = 0.
        EXIT.
      ENDIF.
      READ TABLE comparisons INTO comparison INDEX found.
      DELETE comparisons INDEX found.
      text = |part { comparison-operator }|.
      add_comparison( EXPORTING kind = text left = comparison-left right = comparison-right
                      CHANGING ir = ir filtering = filtering ).
      IF comparison-operator <> `eq`.
        EXIT.
      ENDIF.
    ENDLOOP.
    LOOP AT comparisons INTO comparison.
      text = |meets { comparison-operator }|.
      add_comparison( EXPORTING kind = text left = comparison-left right = comparison-right
                      CHANGING ir = ir filtering = filtering ).
    ENDLOOP.
  ENDMETHOD.

  METHOD filter_operator.
    CASE word.
      WHEN `=` OR `EQ`.
        operator = `eq`.
      WHEN `<>` OR `NE` OR `><`.
        operator = `ne`.
      WHEN `<` OR `LT`.
        operator = `lt`.
      WHEN `<=` OR `LE` OR `=<`.
        operator = `le`.
      WHEN `>` OR `GT`.
        operator = `gt`.
      WHEN `>=` OR `GE` OR `=>`.
        operator = `ge`.
    ENDCASE.
  ENDMETHOD.

  METHOD add_comparison.
    DATA first TYPE i.
    DATA number TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.

    first = filtering-arguments.
    zabap2g_ir=>append_argument( EXPORTING source = left CHANGING ir = ir first = first ).
    number = lines( ir-arguments ).
    READ TABLE ir-arguments INTO argument INDEX number.
    argument-kind = kind.
    MODIFY ir-arguments FROM argument INDEX number.
    zabap2g_ir=>append_argument( EXPORTING source = right CHANGING ir = ir first = first ).
    filtering-arguments = first.
  ENDMETHOD.

  METHOD filter_into.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA moved TYPE zabap2g_ir=>ty_statement.
    DATA cleared TYPE zabap2g_ir=>ty_statement.
    DATA text TYPE string.
    DATA message TYPE string.

    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    moved-variable = target.
    moved-value = value.
    IF same_rows( ir = ir a = target_source-table b = value_source-table ) = abap_true.
      moved-kind = `move_rows`.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = moved CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " an exception of a conversion ends the program, as with LINES OF
    moved-kind = `insert`.
    moved-options = ` build lines convert`.
    message = row_conversion( EXPORTING target_table = target_source-table value_table = value_source-table
                                        exact = abap_false
                              CHANGING ir = ir statement = moved ).
    IF message IS NOT INITIAL.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |FILTER ... ( { text } ): { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    cleared-kind = `clear`.
    cleared-variable = target.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = cleared CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = moved CHANGING ir = ir ).
  ENDMETHOD.

  METHOD filter_value.
    DATA value TYPE i.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA findings TYPE i.

    id = 0.
    findings = lines( context-findings ).
    value = filter( EXPORTING dump = dump statement = statement body = body list = list
                    CHANGING ir = ir context = context ).
    IF value = 0.
      RETURN.
    ENDIF.
    source = type.
    IF source-type <> `table`.
      READ TABLE ir-sources INTO source INDEX value.
    ENDIF.
    id = filter_table( EXPORTING table = source-table CHANGING ir = ir context = context ).
    filter_into( EXPORTING dump = dump statement = statement node = body value = value target = id list = list
                 CHANGING ir = ir context = context ).
    IF lines( context-findings ) > findings.
      id = 0.
    ENDIF.
  ENDMETHOD.

  METHOD filter_table.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA number TYPE i.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    number = lines( ir-sources ).
    result-kind = `variable`.
    result-type = `table`.
    result-table = table.
    result-name = |%new{ number }|.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD filter_assignment.
    DATA value TYPE i.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA built TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    target_place( EXPORTING target = target list = list CHANGING ir = ir ).
    value = filter( EXPORTING dump = dump statement = statement body = body list = list
                    CHANGING ir = ir context = context ).
    IF value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    READ TABLE ir-tables INTO table INDEX target_source-table.
    IF table-secondary IS INITIAL
        AND same_rows( ir = ir a = target_source-table b = value_source-table ) = abap_true.
      filter_into( EXPORTING dump = dump statement = statement node = body value = value target = target list = list
                   CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    built = filter_table( EXPORTING table = target_source-table CHANGING ir = ir context = context ).
    filter_into( EXPORTING dump = dump statement = statement node = body value = value target = built list = list
                 CHANGING ir = ir context = context ).
    message = value_move( EXPORTING target = target value = built list = list CHANGING ir = ir ).
    IF message IS NOT INITIAL.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: { message }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD mapping_rules.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA name TYPE string.
    DATA rule TYPE ty_rule.
    DATA none TYPE ty_rule.
    DATA inside TYPE abap_bool.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA found TYPE zabap2g_ir=>ty_component.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA given TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA number TYPE i.
    DATA message TYPE string.

    LOOP AT nodes INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = node ).
        CASE word.
          WHEN `(` OR `)` OR `EXCEPT`.
            " the end of the element in front
            IF rule-target IS NOT INITIAL AND ( inside = abap_false OR word = `)` ).
              APPEND rule TO rules.
              rule = none.
            ENDIF.
            IF word = `(`.
              inside = abap_true.
            ELSEIF word = `)`.
              inside = abap_false.
            ENDIF.
          WHEN `*`.
            none-target = `*`.
            none-except = abap_true.
            none-level = level.
            IF inside = abap_true.
              IF rule-below = 0.
                levels = levels + 1.
                rule-below = levels.
              ENDIF.
              none-level = rule-below.
            ENDIF.
            APPEND none TO rules.
            CLEAR none.
          WHEN `DISCARDING`.
            rule-nested = abap_true.
            rule-discard = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `ComponentName`.
          IF rule-target IS NOT INITIAL.
            APPEND rule TO rules.
            rule = none.
          ENDIF.
          name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
          rule-level = level.
          rule-target = to_lower( name ).
          rule-nested = inside.
          CLEAR found.
          LOOP AT ir-components INTO component.
            IF component-structure = structure AND component-name = rule-target.
              found = component.
            ENDIF.
          ENDLOOP.
        WHEN `ComponentChain`.
          name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
          rule-source = to_lower( name ).
        WHEN `Source`.
          " the operand behind DEFAULT, in a variable of the type of the component
          CLEAR given.
          given-kind = `variable`.
          given-type = found-type.
          given-length = found-length.
          given-decimals = found-decimals.
          given-structure = found-nested.
          given-table = found-table.
          number = lines( ir-sources ).
          given-name = |%new{ number }|.
          rule-value = zabap2g_ir=>add_source( EXPORTING source = given CHANGING ir = ir ).
          declaration-kind = `data`.
          declaration-variable = rule-value.
          zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
          " CONV #( ... ) is the conversion of this assignment; the dump has no type for # here
          number = converted_operand( dump = dump node = node ).
          IF number = 0.
            number = node.
          ENDIF.
          assign( EXPORTING dump = dump node = statement target_node = 0 target_id = rule-value source_node = number
                            inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
                  CHANGING ir = ir context = context ).
        WHEN `CorrespondingBodyMapping`.
          children = zabap2g_cst=>children( dump = dump node = node ).
          IF inside = abap_false.
            mapping_rules( EXPORTING dump = dump statement = statement nodes = children structure = structure
                                     level = level list = list
                           CHANGING ir = ir context = context rules = rules levels = levels ).
            CONTINUE.
          ENDIF.
          levels = levels + 1.
          rule-below = levels.
          number = found-nested.
          IF found-type = `table`.
            READ TABLE ir-tables INTO table INDEX found-table.
            number = table-row_structure.
          ENDIF.
          mapping_rules( EXPORTING dump = dump statement = statement nodes = children structure = number
                                   level = rule-below list = list
                         CHANGING ir = ir context = context rules = rules levels = levels ).
        WHEN `Field`.
          " behind EXCEPT
          name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
          none-target = to_lower( name ).
          none-except = abap_true.
          none-level = level.
          IF inside = abap_true.
            IF rule-below = 0.
              levels = levels + 1.
              rule-below = levels.
            ENDIF.
            none-level = rule-below.
          ENDIF.
          APPEND none TO rules.
          CLEAR none.
        WHEN OTHERS.
          message = zabap2g_cst=>concat_tokens( dump = dump node = node ).
          message = |{ message }: not compiled in a mapping yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
    ENDLOOP.
    IF rule-target IS NOT INITIAL.
      APPEND rule TO rules.
    ENDIF.
  ENDMETHOD.

  METHOD corresponding_operand.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA none TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA before TYPE i.

    inner = unparenthesized( dump = dump node = node ).
    IF is_value( dump = dump node = inner ) = abap_true.
      id = new_value( EXPORTING dump = dump statement = statement node = inner like = none list = list
                      CHANGING ir = ir context = context ).
      IF id <> 0.
        READ TABLE ir-sources INTO source INDEX id.
        IF source-type = `table`.
          APPEND id TO context-built.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level <> `expression` OR row-kind = `MethodCallChain`.
      id = iterated_table( EXPORTING dump = dump statement = statement node = inner list = list
                           CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    before = lines( ir-sources ) + 1.
    id = whole_comparand( EXPORTING dump = dump statement = statement node = inner
                          CHANGING ir = ir context = context ).
    IF id <> 0.
      id = line_once( EXPORTING value = id from = before list = list CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD line_once.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA path TYPE zabap2g_ir=>ty_ids.
    DATA step TYPE i.
    DATA hit TYPE i.
    DATA search TYPE zabap2g_ir=>ty_statement.

    id = value.
    next = value.
    READ TABLE ir-sources INTO source INDEX next.
    WHILE ( source-kind = `component` OR source-kind = `group` ) AND source-base >= from.
      APPEND next TO path.
      next = source-base.
      READ TABLE ir-sources INTO source INDEX next.
    ENDWHILE.
    IF source-kind <> `variable` OR is_table_line( name = source-name whole = abap_true ) = abap_false.
      RETURN.
    ENDIF.
    hit = line_found( EXPORTING line = next CHANGING ir = ir ).
    search-kind = `line_once`.
    search-value = hit.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = search CHANGING ir = ir ).
    IF path IS INITIAL.
      id = hit.
      RETURN.
    ENDIF.
    " the components of the row found
    LOOP AT path INTO step.
      READ TABLE ir-sources INTO source INDEX step.
      IF source-base = next.
        source-base = hit.
      ENDIF.
      source-name = |%hit{ source-name+5 }|.
      IF find( val = source-value sub = `%line` ) = 0.
        source-value = |%hit{ source-value+5 }|.
      ENDIF.
      MODIFY ir-sources FROM source INDEX step.
    ENDLOOP.
  ENDMETHOD.

  METHOD construct_component.
    DATA path_node TYPE i.
    DATA value_node TYPE i.
    DATA path TYPE string.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA id TYPE i.
    DATA next TYPE i.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA group TYPE zabap2g_ir=>ty_group.
    DATA position TYPE i.
    DATA message TYPE string.

    path_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `FieldSub` ).
    value_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Source` ).
    path = zabap2g_cst=>concat_tokens( dump = dump node = path_node ).
    path = to_lower( path ).
    SPLIT path AT `-` INTO TABLE names.
    id = target.
    LOOP AT names INTO name.
      READ TABLE ir-sources INTO base INDEX id.
      next = 0.
      position = 0.
      LOOP AT ir-components INTO row.
        IF row-structure = base-structure.
          position = position + 1.
          IF row-name = name.
            next = component_source( EXPORTING base = id component = row position = position CHANGING ir = ir ).
            EXIT.
          ENDIF.
        ENDIF.
      ENDLOOP.
      IF next = 0.
        LOOP AT ir-groups INTO group.
          IF group-structure = base-structure AND group-name = name.
            next = group_source( EXPORTING base = id group = group CHANGING ir = ir ).
            EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF next = 0.
        message = |VALUE: the component { path } is not found|.
        internal_error( dump = dump node = statement message = message ).
      ENDIF.
      id = next.
    ENDLOOP.
    " a write through a field symbol or a reference is checked at the component
    READ TABLE ir-sources INTO base INDEX id.
    IF is_field_symbol( base-name ) = abap_true OR find( val = base-name sub = `->*` ) > 0.
      base-write = abap_true.
      MODIFY ir-sources FROM base INDEX id.
    ENDIF.
    assign( EXPORTING dump = dump node = statement target_node = 0 target_id = id source_node = value_node
                      inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
            CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD construct_rows.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA outer TYPE i.
    DATA outer_row TYPE zabap2g_ir=>ty_source.
    DATA insertion TYPE zabap2g_ir=>ty_statement.
    DATA started TYPE zabap2g_ir=>ty_statement.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA new_id TYPE i.
    DATA number TYPE i.
    DATA value_node TYPE i.
    DATA lines_node TYPE i.

    READ TABLE ir-sources INTO table_source INDEX target.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    new_row-kind = `variable`.
    new_row-type = table-row_type.
    new_row-length = table-row_length.
    new_row-decimals = table-row_decimals.
    new_row-structure = table-row_structure.
    new_row-table = table-row_table.
    LOOP AT nodes INTO node.
      READ TABLE dump-nodes INTO row INDEX node.
      IF row-kind = `FieldAssignment`.
        " the short form: a row that holds the values given outside the parentheses, which the rows start from
        IF outer = 0.
          number = lines( ir-sources ).
          outer_row = new_row.
          outer_row-name = |%outer{ number }|.
          outer = zabap2g_ir=>add_source( EXPORTING source = outer_row CHANGING ir = ir ).
          CLEAR started.
          started-kind = `data`.
          started-variable = outer.
          zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = started CHANGING ir = ir ).
          started-kind = `clear`.
          zabap2g_ir=>append_statement( EXPORTING list = list statement = started CHANGING ir = ir ).
        ENDIF.
        construct_component( EXPORTING dump = dump statement = statement node = node target = outer list = list
                             CHANGING ir = ir context = context ).
        CONTINUE.
      ENDIF.
      IF row-kind <> `ValueBodyLine`.
        CONTINUE.
      ENDIF.
      CLEAR insertion.
      insertion-kind = `insert`.
      insertion-variable = target.
      value_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Source` ).
      lines_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `ValueBodyLines` ).
      IF lines_node <> 0.
        construct_lines( EXPORTING dump = dump statement = statement node = lines_node target = target list = list
                         CHANGING ir = ir context = context ).
        CONTINUE.
      ENDIF.
      children = zabap2g_cst=>children( dump = dump node = node ).
      IF value_node <> 0.
        IF row_value( EXPORTING dump = dump statement = statement node = value_node table = table_source-table
                      CHANGING ir = ir context = context row = insertion ) = abap_false.
          CONTINUE.
        ENDIF.
        " the exceptions of its conversion can be caught, unlike those of the work area of INSERT
        insertion-options = ` build`.
      ELSEIF lines( children ) = 2 AND outer = 0.
        insertion-options = ` build initial`.
      ELSE.
        insertion-options = ` build`.
        number = lines( ir-sources ).
        new_row-name = |%row{ number }|.
        new_id = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
        insertion-target = new_id.
        insertion-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
        IF outer <> 0.
          CLEAR started.
          started-kind = `move`.
          started-variable = new_id.
          started-value = outer.
          zabap2g_ir=>append_statement( EXPORTING list = insertion-body statement = started CHANGING ir = ir ).
        ENDIF.
        LOOP AT children INTO child.
          READ TABLE dump-nodes INTO row INDEX child.
          IF row-kind = `FieldAssignment`.
            construct_component( EXPORTING dump = dump statement = statement node = child target = new_id
                                           list = insertion-body
                                 CHANGING ir = ir context = context ).
          ENDIF.
        ENDLOOP.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = insertion CHANGING ir = ir ).
    ENDLOOP.
  ENDMETHOD.

  METHOD construct_lines.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA kind TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA lines_node TYPE i.
    DATA key_node TYPE i.
    DATA insertion TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA lines_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA by_line TYPE abap_bool.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA position TYPE i.
    DATA moves TYPE i.
    DATA first TYPE i.
    DATA number TYPE i.

    insertion-kind = `insert`.
    insertion-variable = target.
    insertion-options = ` build lines`.
    READ TABLE ir-sources INTO table_source INDEX target.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        word = upper_text( dump = dump node = child ).
        CONTINUE.
      ENDIF.
      CASE word.
        WHEN `OF`.
          lines_node = child.
        WHEN `KEY`.
          key_node = child.
        WHEN `FROM` OR `TO` OR `STEP`.
          kind = to_lower( word ).
          IF word <> `STEP`.
            by_line = abap_true.
          ENDIF.
          " a line number of another type than i is converted ahead
          moves = list.
          position = position_operand( EXPORTING dump = dump statement = statement node = child list = list
                                       CHANGING ir = ir context = context conversions = moves ).
          IF position = 0.
            RETURN.
          ENDIF.
          first = insertion-arguments.
          zabap2g_ir=>append_argument( EXPORTING source = position CHANGING ir = ir first = first ).
          insertion-arguments = first.
          number = lines( ir-arguments ).
          READ TABLE ir-arguments INTO argument INDEX number.
          argument-kind = kind.
          MODIFY ir-arguments FROM argument INDEX number.
      ENDCASE.
    ENDLOOP.
    IF is_value( dump = dump node = lines_node ) = abap_true.
      insertion-value = new_value( EXPORTING dump = dump statement = statement node = lines_node like = table_source
                                             list = list
                                   CHANGING ir = ir context = context ).
    ELSE.
      insertion-value = table_operand( EXPORTING dump = dump statement = statement node = lines_node
                                       CHANGING ir = ir context = context ).
    ENDIF.
    IF insertion-value <> 0 AND key_node <> 0.
      insertion-value = by_key( EXPORTING dump = dump statement = statement id = insertion-value node = key_node
                                CHANGING ir = ir context = context ).
    ENDIF.
    IF insertion-value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO lines_source INDEX insertion-value.
    READ TABLE ir-tables INTO table INDEX lines_source-table.
    " a hashed key has no line numbers
    IF by_line = abap_true AND table-kind = `hashed`.
      insertion-options = insertion-options && ` unnumbered`.
    ENDIF.
    IF same_rows( ir = ir a = table_source-table b = lines_source-table ) = abap_false.
      message = row_conversion( EXPORTING target_table = table_source-table value_table = lines_source-table
                                          exact = abap_false
                                CHANGING ir = ir statement = insertion ).
      IF message IS NOT INITIAL.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |{ text }: { message }|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      insertion-options = insertion-options && ` convert`.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = insertion CHANGING ir = ir ).
  ENDMETHOD.

  METHOD built_operand.
    DATA list TYPE i.
    DATA none TYPE zabap2g_ir=>ty_source.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA keyword TYPE string.

    IF is_value( dump = dump node = node ) = abap_false.
      id = table_operand( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    list = context-declare.
    id = new_value( EXPORTING dump = dump statement = statement node = node like = none list = list
                    CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    " behind LOOP AT COND #( ... ) ASSIGNING <fs>, <fs> still points at the last row of the copy
    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO inner INDEX 1.
    keyword = upper_text( dump = dump node = inner ).
    IF keyword <> `COND` AND keyword <> `SWITCH`.
      APPEND id TO context-built.
    ENDIF.
  ENDMETHOD.

  METHOD constructor.
    DATA keyword TYPE i.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA argument TYPE i.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA body_children TYPE zabap2g_ir=>ty_ids.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA source_id TYPE i.
    DATA type_text TYPE string.
    DATA body_text TYPE string.
    DATA text TYPE string.
    DATA what TYPE string.
    DATA message TYPE string.

    id = 0.
    READ TABLE children INTO keyword INDEX index.
    IF is_built( dump = dump children = children index = index ) = abap_true.
      id = value_source( EXPORTING dump = dump statement = statement children = children index = index
                                   whole = abap_false
                         CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    position = index + 1.
    READ TABLE children INTO type_node INDEX position.
    position = index + 3.
    READ TABLE children INTO body INDEX position.
    result-kind = `conversion`.
    result-value = zabap2g_cst=>concat_tokens( dump = dump node = keyword ).
    result-value = to_upper( result-value ).
    " the text of the expression, for the findings
    type_text = zabap2g_cst=>concat_tokens( dump = dump node = type_node ).
    body_text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
    text = |{ result-value } { type_text }( { body_text } )|.
    message = |{ text }: only { result-value } of a data object or an arithmetic expression into an elementary type is compiled yet|.

    " the argument: of CONV in its body, without LET
    READ TABLE dump-nodes INTO row INDEX body.
    argument = 0.
    IF row-level = `expression` AND row-kind = `Source`.
      argument = body.
    ELSEIF row-level = `expression` AND row-kind = `ConvBody`.
      body_children = zabap2g_cst=>children( dump = dump node = body ).
      IF lines( body_children ) = 1.
        argument = zabap2g_cst=>direct_child( dump = dump node = body level = `expression` kind = `Source` ).
      ENDIF.
    ENDIF.
    IF argument = 0.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the type, as the dump gives it at the token of the type
    READ TABLE dump-nodes INTO row INDEX type_node.
    type = token_type( dump = dump token = row-first ).
    CASE type-kind.
      WHEN `c` OR `n` OR `x` OR `p` OR `d` OR `t` OR `i` OR `int8` OR `b` OR `s` OR `f` OR `decfloat16`
          OR `decfloat34` OR `string` OR `xstring` OR `utclong`.
      WHEN OTHERS.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    result-type = type-kind.
    result-length = type-length.
    result-decimals = type-decimals.

    IF is_arithmetic( dump = dump node = argument ) = abap_true.
      result-expression = arithmetic( EXPORTING dump = dump statement = statement node = argument
                                      CHANGING ir = ir context = context ).
      IF result-value = `EXACT`.
        " the lossless calculation, also of a single operand with a sign (EXACT #( + a )), which is calculated
        result-value = `EXACT_CALCULATION`.
      ENDIF.
    ELSE.
      what = |{ result-value } of|.
      source_id = source( EXPORTING dump = dump statement = statement node = argument what = what
                          CHANGING ir = ir context = context ).
      IF source_id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value INDEX source_id.
      IF value-type = `structure` OR value-type = `table` OR value-type = `ref`.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF result-value = `CONV`.
        " unlike EXACT, whose operand keeps its own length
        take_target_length( EXPORTING dump = dump node = argument value = source_id type = result-type
                                      length = result-length
                            CHANGING ir = ir ).
      ENDIF.
      result-expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
    ENDIF.
    IF result-expression = 0.
      RETURN.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD is_value.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA inner TYPE i.
    DATA keyword TYPE i.

    value = abap_false.
    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    " six for EXACT type( LET ... IN value ), whose LET and value are no body of their own
    IF lines( children ) <> 4 AND lines( children ) <> 5 AND lines( children ) <> 6.
      RETURN.
    ENDIF.
    READ TABLE children INTO keyword INDEX 1.
    IF lines( children ) = 6 AND upper_text( dump = dump node = keyword ) <> `EXACT`.
      RETURN.
    ENDIF.
    IF is_built( dump = dump children = children index = 1 ) = abap_true.
      value = is_constructor( dump = dump children = children index = 1 ).
    ENDIF.
  ENDMETHOD.

  METHOD value_type.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA type TYPE zabap2g_dump=>ty_type.

    CLEAR source.
    READ TABLE dump-nodes INTO row INDEX type_node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    IF token-definition = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX token-definition.
    READ TABLE dump-types INTO type INDEX definition-type.
    CASE type-kind.
      WHEN `structure`.
        source-structure = structure_type( EXPORTING dump = dump type = definition-type
                                           CHANGING ir = ir context = context ).
        IF source-structure = 0.
          RETURN.
        ENDIF.
      WHEN `table`.
        source-table = table_type( EXPORTING dump = dump type = definition-type CHANGING ir = ir context = context ).
        IF source-table = 0.
          RETURN.
        ENDIF.
      WHEN `c` OR `n` OR `x` OR `p` OR `d` OR `t` OR `i` OR `int8` OR `b` OR `s` OR `f` OR `decfloat16`
          OR `decfloat34` OR `string` OR `xstring` OR `utclong`.
      WHEN `dref`.
        source-table = reference_type( EXPORTING dump = dump type = definition-type
                                       CHANGING ir = ir context = context ).
        IF source-table = 0.
          RETURN.
        ENDIF.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    source-kind = `variable`.
    source-type = type-kind.
    source-length = type-length.
    source-decimals = type-decimals.
  ENDMETHOD.

  METHOD is_value_of.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA inner TYPE i.
    DATA type_node TYPE i.
    DATA type TYPE zabap2g_ir=>ty_source.
    DATA target_source TYPE zabap2g_ir=>ty_source.

    same = abap_false.
    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    READ TABLE children INTO type_node INDEX 2.
    " # is the type of the target
    IF zabap2g_cst=>concat_tokens( dump = dump node = type_node ) = `#`.
      same = abap_true.
      RETURN.
    ENDIF.
    type = value_type( EXPORTING dump = dump type_node = type_node CHANGING ir = ir context = context ).
    READ TABLE ir-sources INTO target_source INDEX target.
    IF type-kind IS INITIAL OR target_source-kind = `substring` OR type-type <> target_source-type.
      RETURN.
    ENDIF.
    CASE type-type.
      WHEN `structure`.
        same = compatible( ir = ir a = type-structure b = target_source-structure ).
      WHEN `table`.
        same = compatible_tables( ir = ir a = type-table b = target_source-table ).
      WHEN OTHERS.
        IF type-length = target_source-length AND type-decimals = target_source-decimals.
          same = abap_true.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD value_into.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA part TYPE i.
    DATA count TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA line_node TYPE i.
    DATA word_node TYPE i.
    DATA default_node TYPE i.
    DATA chain TYPE i.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA fits TYPE abap_bool.
    DATA before TYPE i.
    DATA value TYPE zabap2g_ir=>ty_statement.
    DATA cleared TYPE zabap2g_ir=>ty_statement.

    READ TABLE dump-nodes INTO row INDEX body.
    fits = abap_false.
    IF row-level = `expression` AND row-kind = `ValueBody`.
      children = zabap2g_cst=>children( dump = dump node = body ).
      count = lines( children ).
    ENDIF.
    IF count > 0.
      READ TABLE children INTO line_node INDEX 1.
      READ TABLE dump-nodes INTO row INDEX line_node.
      IF row-level = `expression` AND row-kind = `Source`.
        parts = operand_children( dump = dump node = line_node ).
        IF lines( parts ) = 1.
          chain = zabap2g_cst=>direct_child( dump = dump node = line_node level = `expression` kind = `FieldChain` ).
        ENDIF.
      ENDIF.
      IF chain <> 0.
        parts = chain_parts( dump = dump chain = chain ).
        LOOP AT parts INTO part.
          READ TABLE dump-nodes INTO row INDEX part.
          IF row-level = `expression` AND row-kind = `TableExpression`.
            fits = abap_true.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
    IF count > 1.
      READ TABLE children INTO word_node INDEX 2.
      word = upper_text( dump = dump node = word_node ).
      IF count = 3 AND word = `DEFAULT`.
        READ TABLE children INTO default_node INDEX 3.
      ELSEIF count <> 2 OR word <> `OPTIONAL`.
        fits = abap_false.
      ENDIF.
    ENDIF.
    IF fits = abap_false.
      text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
      message = |VALUE ... ( { text } ): only VALUE of a table expression is compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF word IS INITIAL.
      assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = line_node
                        inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = list
              CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    value-kind = `line_value`.
    value-variable = target.
    value-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    before = lines( ir-sources ) + 1.
    context-place = `optional`.
    assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = line_node
                      inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = value-body
            CHANGING ir = ir context = context ).
    CLEAR context-place.
    value-value = found_row( ir = ir from = before ).
    value-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
    IF default_node = 0.
      cleared-kind = `clear`.
      cleared-variable = target.
      zabap2g_ir=>append_statement( EXPORTING list = value-otherwise statement = cleared CHANGING ir = ir ).
    ELSE.
      assign( EXPORTING dump = dump node = statement target_node = 0 target_id = target source_node = default_node
                        inline_node = 0 operator = `=` exact = abap_false calculation = abap_false
                        list = value-otherwise
              CHANGING ir = ir context = context ).
    ENDIF.
    IF value-value = 0.
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = value CHANGING ir = ir ).
  ENDMETHOD.

  METHOD value_source.
    DATA type_node TYPE i.
    DATA body TYPE i.
    DATA position TYPE i.
    DATA keyword TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA given TYPE zabap2g_ir=>ty_statement.
    DATA count TYPE i.
    DATA variable TYPE i.
    DATA list TYPE i.
    DATA type TYPE i.
    DATA findings TYPE i.

    id = 0.
    READ TABLE children INTO position INDEX index.
    keyword = upper_text( dump = dump node = position ).
    position = index + 1.
    READ TABLE children INTO type_node INDEX position.
    body = value_body( dump = dump children = children index = index ).
    IF body <> 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = body ).
    ENDIF.
    result = value_type( EXPORTING dump = dump type_node = type_node CHANGING ir = ir context = context ).
    IF result-kind IS INITIAL OR context-declare = 0
        OR ( whole = abap_false AND ( result-type = `structure` OR result-type = `table` ) ).
      message = |{ keyword } ... ( { text } ): { keyword } of this type is not compiled as this operand yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " what the function gives is a variable of the procedure, so that a call allocates nothing
    count = lines( ir-sources ).
    result-name = |%result{ count }|.
    variable = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = variable.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
    list = zabap2g_ir=>new_list( CHANGING ir = ir ).
    findings = lines( context-findings ).
    IF is_construction( dump = dump body = body ) = abap_true.
      type = declared_type( dump = dump node = type_node ).
      construct( EXPORTING dump = dump statement = statement body = body target = variable type = type
                           whole = abap_true list = list
                 CHANGING ir = ir context = context ).
    ELSE.
      value_into( EXPORTING dump = dump statement = statement body = body target = variable list = list
                  CHANGING ir = ir context = context ).
    ENDIF.
    IF lines( context-findings ) > findings.
      RETURN.
    ENDIF.
    " it can be evaluated more often than it is written, which a method must not notice
    LOOP AT ir-sources INTO operand FROM variable.
      IF operand-kind = `call`.
        message = |{ keyword } ... ( { text } ): a method call inside is not compiled in this operand yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDLOOP.
    given-kind = `line_result`.
    given-variable = variable.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = given CHANGING ir = ir ).
    count = lines( ir-sources ).
    result-name = |%value{ count }|.
    result-target = list.
    result-component = variable.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
    " behind the functions of the table expressions in it
    declaration-kind = `line_function`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD whole_value.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA inner TYPE i.

    inner = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    id = value_source( EXPORTING dump = dump statement = statement children = children index = 1 whole = abap_true
                       CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD line_found.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA number TYPE string.

    READ TABLE ir-sources INTO source INDEX line.
    number = source-name+5.
    source-name = |%hit{ number }|.
    source-base = line.
    source-target = 0.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD found_row.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA index TYPE i.

    id = 0.
    index = from - 1.
    LOOP AT ir-sources INTO source FROM from.
      index = index + 1.
      IF source-kind = `variable` AND find( val = source-name sub = `->*` ) < 0
          AND ( find( val = source-name sub = `%hit` ) = 0 OR find( val = source-name sub = `<%line` ) = 0 ).
        id = index.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD exact_move.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA source_id TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA what TYPE string VALUE `MOVE EXACT of`.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
    message = |{ text }: only MOVE EXACT of a data object into an elementary type is compiled yet|.
    IF calculation = abap_true.
      what = `COMPUTE EXACT of`.
    ENDIF.
    IF target = 0 AND calculation = abap_true.
      " the target is not compiled: its findings are reported, the source is lowered for its own
      source_id = arithmetic( EXPORTING dump = dump statement = statement node = node
                              CHANGING ir = ir context = context ).
      RETURN.
    ELSEIF target = 0.
      " the target is not compiled: its findings are reported, the source is lowered for its own
      source_id = source( EXPORTING dump = dump statement = statement node = node what = what
                          CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX target.
    CASE target_source-type.
      WHEN `c` OR `n` OR `x` OR `p` OR `d` OR `t` OR `i` OR `int8` OR `b` OR `s` OR `f` OR `decfloat16`
          OR `decfloat34` OR `string` OR `xstring` OR `utclong`.
      WHEN OTHERS.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    result-kind = `conversion`.
    result-value = `EXACT`.
    result-type = target_source-type.
    result-length = target_source-length.
    result-decimals = target_source-decimals.
    IF calculation = abap_true.
      " a lossless calculation also of a single operand, as EXACT #( + node ): calculated in decfloat34, the result
      " moved into the target as EXACT of a decfloat34 data object
      result-value = `EXACT_CALCULATION`.
      result-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                      CHANGING ir = ir context = context ).
      IF result-expression <> 0.
        id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
      ENDIF.
      RETURN.
    ENDIF.
    IF is_arithmetic( dump = dump node = node ) = abap_true OR function_name( dump = dump node = node ) IS NOT INITIAL.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    source_id = source( EXPORTING dump = dump statement = statement node = node what = what
                        CHANGING ir = ir context = context ).
    IF source_id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX source_id.
    IF value-type = `structure` OR value-type = `table` OR value-type = `ref`.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    result-expression = operand_expression( EXPORTING source = source_id CHANGING ir = ir ).
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD add_operand.
    DATA item TYPE ty_item.

    item-kind = `operand`.
    item-expression = expression.
    APPEND item TO items.
  ENDMETHOD.

  METHOD operand_expression.
    DATA row TYPE zabap2g_ir=>ty_expression.

    row-kind = `operand`.
    row-source = source.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD function_call.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA param TYPE i.
    DATA argument TYPE i.
    DATA what TYPE string.
    DATA allowed TYPE string.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA operand TYPE zabap2g_ir=>ty_source.

    id = 0.
    name = function_name( dump = dump node = node ).
    IF name IS INITIAL.
      " a function that is no numeric function: an operand of the calculation, computed ahead as a source
      name = call_name( dump = dump node = node ).
      IF is_string_function( name ) = abap_true.
        param = string_function( EXPORTING dump = dump statement = statement node = node name = name
                                 CHANGING ir = ir context = context ).
        IF param <> 0.
          id = operand_expression( EXPORTING source = param CHANGING ir = ir ).
        ENDIF.
        RETURN.
      ENDIF.
      IF name = `line_index`.
        param = table_function( EXPORTING dump = dump statement = statement node = node name = name
                                CHANGING ir = ir context = context ).
        IF param <> 0.
          id = operand_expression( EXPORTING source = param CHANGING ir = ir ).
        ENDIF.
        RETURN.
      ENDIF.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: method calls are not compiled in arithmetic expressions yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE context-methods WITH TABLE KEY name = name TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      message = |{ name }( ): a method of the same name hides the built-in function; not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    param = zabap2g_cst=>first_expression( dump = dump node = node kind = `MethodCallParam` ).
    CASE name.
      WHEN `lines`.
        argument = function_argument( dump = dump param = param name = `val` ).
        row-kind = `lines`.
        row-source = table_operand( EXPORTING dump = dump statement = statement node = argument
                                    CHANGING ir = ir context = context ).
        IF row-source = 0.
          RETURN.
        ENDIF.
      WHEN `strlen` OR `numofchar` OR `charlen` OR `xstrlen`.
        argument = function_argument( dump = dump param = param name = `val` ).
        row-kind = name.
        what = |{ name }( ) of|.
        IF name = `strlen` OR name = `numofchar`.
          " a flat character-like structure is a c field of its length
          row-source = whole_operand( EXPORTING dump = dump statement = statement node = argument what = what
                                      CHANGING ir = ir context = context ).
          row-source = character_view( EXPORTING id = row-source CHANGING ir = ir ).
        ELSE.
          row-source = source( EXPORTING dump = dump statement = statement node = argument what = what
                               CHANGING ir = ir context = context ).
        ENDIF.
        IF row-source = 0.
          RETURN.
        ENDIF.
        " character-like, byte-like for xstrlen( )
        IF name = `xstrlen`.
          allowed = ` x xstring `.
        ELSE.
          allowed = ` c n d t string `.
        ENDIF.
        READ TABLE ir-sources INTO operand INDEX row-source.
        IF find( val = allowed sub = | { operand-type } | ) = -1.
          text = zabap2g_cst=>concat_tokens( dump = dump node = argument ).
          message = |{ what } { text }: an operand of type { operand-type } is not compiled|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      WHEN `ipow`.
        row-kind = `ipow`.
        argument = function_argument( dump = dump param = param name = `base` ).
        row-left = arithmetic( EXPORTING dump = dump statement = statement node = argument
                               CHANGING ir = ir context = context ).
        argument = function_argument( dump = dump param = param name = `exp` ).
        row-right = arithmetic( EXPORTING dump = dump statement = statement node = argument
                                CHANGING ir = ir context = context ).
        IF row-left = 0 OR row-right = 0.
          RETURN.
        ENDIF.
      WHEN `round` OR `rescale`.
        id = rounding( EXPORTING dump = dump statement = statement node = node name = name param = param
                       CHANGING ir = ir context = context ).
        RETURN.
      WHEN `nmax` OR `nmin`.
        id = extremum( EXPORTING dump = dump statement = statement node = node name = name param = param
                       CHANGING ir = ir context = context ).
        RETURN.
      WHEN OTHERS.
        row-kind = `unary`.
        row-op = name.
        argument = function_argument( dump = dump param = param name = `val` ).
        row-left = arithmetic( EXPORTING dump = dump statement = statement node = argument
                               CHANGING ir = ir context = context ).
        IF row-left = 0.
          RETURN.
        ENDIF.
    ENDCASE.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD rounding.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA argument TYPE i.
    DATA value TYPE i.
    DATA n TYPE i.
    DATA mode TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    row-kind = name.
    row-op = `dec`.
    argument = function_argument( dump = dump param = param name = `dec` ).
    IF argument = 0.
      row-op = `prec`.
      argument = function_argument( dump = dump param = param name = `prec` ).
    ENDIF.
    value = function_argument( dump = dump param = param name = `val` ).
    IF value = 0 OR argument = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only val with dec or prec is compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    row-left = arithmetic( EXPORTING dump = dump statement = statement node = value CHANGING ir = ir context = context ).
    n = arithmetic( EXPORTING dump = dump statement = statement node = argument CHANGING ir = ir context = context ).
    argument = function_argument( dump = dump param = param name = `mode` ).
    IF argument <> 0.
      mode = arithmetic( EXPORTING dump = dump statement = statement node = argument
                         CHANGING ir = ir context = context ).
      IF mode = 0.
        RETURN.
      ENDIF.
      mode = argument_expression( EXPORTING expression = mode next = 0 CHANGING ir = ir ).
    ENDIF.
    IF row-left = 0 OR n = 0.
      RETURN.
    ENDIF.
    row-right = argument_expression( EXPORTING expression = n next = mode CHANGING ir = ir ).
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD extremum.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA list TYPE i.
    DATA parameters TYPE zabap2g_ir=>ty_ids.
    DATA parameter TYPE i.
    DATA node_row TYPE zabap2g_dump=>ty_node.
    DATA argument TYPE i.
    DATA expressions TYPE zabap2g_ir=>ty_ids.
    DATA expression TYPE i.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA failed TYPE abap_bool.

    id = 0.
    " the arguments in the order in which they are written, whatever their names
    list = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `ParameterListS` ).
    parameters = zabap2g_cst=>children( dump = dump node = list ).
    LOOP AT parameters INTO parameter.
      READ TABLE dump-nodes INTO node_row INDEX parameter.
      IF node_row-level <> `expression` OR node_row-kind <> `ParameterS`.
        CONTINUE.
      ENDIF.
      argument = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression` kind = `Source` ).
      expression = arithmetic( EXPORTING dump = dump statement = statement node = argument
                               CHANGING ir = ir context = context ).
      IF expression = 0.
        failed = abap_true.
      ENDIF.
      APPEND expression TO expressions.
    ENDLOOP.
    IF failed = abap_true OR lines( expressions ) = 0.
      RETURN.
    ENDIF.
    index = lines( expressions ).
    WHILE index > 0.
      READ TABLE expressions INTO expression INDEX index.
      next = argument_expression( EXPORTING expression = expression next = next CHANGING ir = ir ).
      index = index - 1.
    ENDWHILE.
    row-kind = name.
    row-left = next.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD argument_expression.
    DATA row TYPE zabap2g_ir=>ty_expression.

    row-kind = `argument`.
    row-left = expression.
    row-right = next.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD function_argument.
    DATA list TYPE i.
    DATA parameters TYPE zabap2g_ir=>ty_ids.
    DATA parameter TYPE i.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA parameter_name TYPE string.

    id = 0.
    IF name = `val`.
      id = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `Source` ).
    ENDIF.
    list = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `ParameterListS` ).
    IF list = 0.
      RETURN.
    ENDIF.
    parameters = zabap2g_cst=>children( dump = dump node = list ).
    LOOP AT parameters INTO parameter.
      READ TABLE dump-nodes INTO row INDEX parameter.
      IF row-level <> `expression` OR row-kind <> `ParameterS`.
        CONTINUE.
      ENDIF.
      name_node = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression` kind = `ParameterName` ).
      IF name_node = 0.
        CONTINUE.
      ENDIF.
      parameter_name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
      parameter_name = to_lower( parameter_name ).
      IF parameter_name = name.
        id = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression` kind = `Source` ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD group.
    DATA position TYPE i VALUE 1.
    DATA after TYPE i.

    id = group_level( EXPORTING dump = dump statement = statement items = items products = abap_false
                      CHANGING ir = ir position = position ).
    after = lines( items ) + 1.
    IF position <> after.
      internal_error( dump = dump node = statement message = `malformed arithmetic expression` ).
    ENDIF.
  ENDMETHOD.

  METHOD group_level.
    DATA ops TYPE string.
    DATA op TYPE string.
    DATA right TYPE i.

    IF products = abap_true.
      ops = `* / DIV MOD`.
      id = group_signed( EXPORTING dump = dump statement = statement items = items
                         CHANGING ir = ir position = position ).
    ELSE.
      ops = `+ -`.
      id = group_level( EXPORTING dump = dump statement = statement items = items products = abap_true
                        CHANGING ir = ir position = position ).
    ENDIF.
    op = operator_at( items = items position = position ops = ops ).
    WHILE op IS NOT INITIAL.
      position = position + 1.
      IF products = abap_true.
        right = group_signed( EXPORTING dump = dump statement = statement items = items
                              CHANGING ir = ir position = position ).
      ELSE.
        right = group_level( EXPORTING dump = dump statement = statement items = items products = abap_true
                             CHANGING ir = ir position = position ).
      ENDIF.
      id = binary( EXPORTING op = op left = id right = right CHANGING ir = ir ).
      op = operator_at( items = items position = position ops = ops ).
    ENDWHILE.
  ENDMETHOD.

  METHOD group_signed.
    DATA item TYPE ty_item.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA operand TYPE i.

    CLEAR item.
    READ TABLE items INTO item INDEX position.
    IF item-kind <> `sign`.
      id = group_power( EXPORTING dump = dump statement = statement items = items
                        CHANGING ir = ir position = position ).
      RETURN.
    ENDIF.
    position = position + 1.
    operand = group_signed( EXPORTING dump = dump statement = statement items = items
                            CHANGING ir = ir position = position ).
    IF item-negate = abap_false.
      id = operand.
      RETURN.
    ENDIF.
    row-kind = `unary`.
    row-op = `-`.
    row-left = operand.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD group_power.
    DATA item TYPE ty_item.
    DATA right TYPE i.

    CLEAR item.
    READ TABLE items INTO item INDEX position.
    IF item-kind <> `operand`.
      internal_error( dump = dump node = statement message = `malformed arithmetic expression` ).
    ENDIF.
    position = position + 1.
    id = item-expression.
    IF operator_at( items = items position = position ops = `**` ) IS INITIAL.
      RETURN.
    ENDIF.
    position = position + 1.
    right = group_signed( EXPORTING dump = dump statement = statement items = items
                          CHANGING ir = ir position = position ).
    id = binary( EXPORTING op = `**` left = id right = right CHANGING ir = ir ).
  ENDMETHOD.

  METHOD operator_at.
    DATA item TYPE ty_item.
    DATA allowed TYPE ty_strings.
    DATA one TYPE string.

    op = ``.
    READ TABLE items INTO item INDEX position.
    IF sy-subrc <> 0 OR item-kind <> `operator`.
      RETURN.
    ENDIF.
    SPLIT ops AT ` ` INTO TABLE allowed.
    LOOP AT allowed INTO one.
      IF one = item-op.
        op = item-op.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD binary.
    DATA row TYPE zabap2g_ir=>ty_expression.

    row-kind = `binary`.
    row-op = op.
    row-left = left.
    row-right = right.
    id = zabap2g_ir=>add_expression( EXPORTING expression = row CHANGING ir = ir ).
  ENDMETHOD.

  METHOD upper_text.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = to_upper( text ).
    IF text = `,`.
      text = `.`.
    ENDIF.
  ENDMETHOD.

  METHOD internal_error.
    DATA where TYPE string.

    where = zabap2g_cst=>where( dump = dump node = node ).
    RAISE EXCEPTION TYPE zabap2g_cx_compiler
      EXPORTING text = |internal error in abap2go: { where }: { message }|.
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
    DATA type TYPE zabap2g_dump=>ty_type.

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
    text = zabap2g_cst=>concat_tokens( dump = dump node = node_source ).
    type = named_type( dump = dump node = node_source pointers = abap_true ).
    accepted = abap_false.
    IF type-kind = `string` AND type-text IS NOT INITIAL.
      " a string with a conversion exit, the text of its type, is refused
      accepted = abap_false.
    ELSEIF value-kind = `literal` AND ( value-type = `c` OR value-type = `string` ).
      accepted = abap_true.
    ELSEIF value-type = `string`.
      " a data object, a template or && (one part of it alone stands for it), a string function or a call
      CASE value-kind.
        WHEN `variable` OR `component` OR `attribute`.
          IF type-kind = `string`.
            accepted = abap_true.
          ENDIF.
        WHEN `template` OR `embedded` OR `string_function` OR `call`.
          accepted = abap_true.
      ENDCASE.
    ENDIF.
    IF accepted = abap_false.
      message = |WRITE of { text }: WRITE takes strings only, a text literal, a template or a string|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD data.
    DATA name_node TYPE i.
    DATA value_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA type TYPE zabap2g_dump=>ty_type.

    name_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `DefinitionName` ).
    IF name_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: not compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX name_node.
    statement-kind = `data`.
    type = token_type( dump = dump token = row-first ).
    IF type-kind = `ref`.
      statement-variable = reference_variable( EXPORTING dump = dump statement = node token = row-first
                                               CHANGING ir = ir context = context ).
    ELSE.
      statement-variable = variable_of( EXPORTING dump = dump statement = node token = row-first whole = abap_true
                                        CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    statement-value = 0.
    value_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `Value` ).
    IF value_node <> 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
      text = to_upper( text ).
      IF text <> `VALUE IS INITIAL`.
        statement-value = declared_value( EXPORTING dump = dump statement = node value_node = value_node
                                          CHANGING ir = ir context = context ).
        IF statement-value = 0.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD data_structure.
    DATA begin TYPE i.
    DATA begin_kind TYPE string.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    begin_kind = `DataBegin`.
    IF kind = `Statics`.
      begin_kind = `StaticBegin`.
    ENDIF.
    begin = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = begin_kind ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = begin ).
    text = to_upper( text ).
    name_node = zabap2g_cst=>first_expression( dump = dump node = begin kind = `DefinitionName` ).
    IF name_node = 0 OR find( val = text sub = ` COMMON PART` ) <> -1 OR find( val = text sub = ` OCCURS ` ) <> -1.
      text = zabap2g_cst=>concat_tokens( dump = dump node = begin ).
      message = |{ text }: only DATA BEGIN OF name without OCCURS is compiled yet|.
      not_compiled( EXPORTING dump = dump node = begin message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF data_components( EXPORTING dump = dump node = node CHANGING context = context ) = abap_false.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX name_node.
    statement-kind = `data`.
    statement-variable = variable_of( EXPORTING dump = dump statement = begin token = row-first whole = abap_true
                                      CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    " the start values are moves in the body of the declaration, which the emitter runs with the declarations of the
    " procedure: once where it starts, not each time a loop passes the statement
    statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    component_values( EXPORTING dump = dump node = node kind = kind base = statement-variable
                                list = statement-body
                      CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD data_components.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.

    compiled = abap_true.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND ( row-kind = `Data` OR row-kind = `Statics` ).
        IF data_components( EXPORTING dump = dump node = child CHANGING context = context ) = abap_false.
          compiled = abap_false.
        ENDIF.
        CONTINUE.
      ENDIF.
      IF row-level <> `statement`.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `DataBegin` OR `DataEnd` OR `IncludeType` OR `Comment` OR `Empty` OR `Data`
            OR `StaticBegin` OR `StaticEnd` OR `Static`.
          CONTINUE.
        WHEN OTHERS.
          text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          message = |{ text }: only components and INCLUDE TYPE \| STRUCTURE are compiled in DATA BEGIN OF yet|.
      ENDCASE.
      not_compiled( EXPORTING dump = dump node = child message = message CHANGING context = context ).
      compiled = abap_false.
    ENDLOOP.
  ENDMETHOD.

  METHOD constant_structure.
    DATA begin TYPE i.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    begin = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `ConstantBegin` ).
    name_node = zabap2g_cst=>first_expression( dump = dump node = begin kind = `DefinitionName` ).
    IF name_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = begin ).
      message = |{ text }: only CONSTANTS BEGIN OF name is compiled yet|.
      not_compiled( EXPORTING dump = dump node = begin message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX name_node.
    statement-kind = `data`.
    statement-variable = variable_of( EXPORTING dump = dump statement = begin token = row-first whole = abap_true
                                      CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    component_values( EXPORTING dump = dump node = node kind = `Constants` base = statement-variable
                                list = statement-body
                      CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD component_values.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA begin_kind TYPE string.
    DATA end_kind TYPE string.
    DATA component_kind TYPE string.
    DATA begin TYPE i.
    DATA inner TYPE i.
    DATA value_node TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    IF kind = `Data`.
      begin_kind = `DataBegin`.
      end_kind = `DataEnd`.
      component_kind = `Data`.
    ELSEIF kind = `Statics`.
      begin_kind = `StaticBegin`.
      end_kind = `StaticEnd`.
      component_kind = `Static`.
    ELSE.
      begin_kind = `ConstantBegin`.
      end_kind = `ConstantEnd`.
      component_kind = `Constant`.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `structure` AND row-kind = kind.
        begin = zabap2g_cst=>direct_child( dump = dump node = child level = `statement` kind = begin_kind ).
        inner = named_component( EXPORTING dump = dump statement = begin base = base CHANGING ir = ir ).
        IF inner = 0.
          text = zabap2g_cst=>concat_tokens( dump = dump node = begin ).
          message = |{ text }: not compiled yet|.
          not_compiled( EXPORTING dump = dump node = begin message = message CHANGING context = context ).
          CONTINUE.
        ENDIF.
        component_values( EXPORTING dump = dump node = child kind = kind base = inner list = list
                          CHANGING ir = ir context = context ).
        CONTINUE.
      ENDIF.
      IF row-level <> `statement`.
        CONTINUE.
      ENDIF.
      " the statements of DATA BEGIN OF other than components are checked by data_components already
      IF row-kind = begin_kind OR row-kind = end_kind OR row-kind = `Comment` OR row-kind = `Empty`
          OR ( kind <> `Constants` AND row-kind = `IncludeType` ).
        CONTINUE.
      ENDIF.
      IF row-kind <> component_kind.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |{ text }: only components are compiled in CONSTANTS BEGIN OF yet|.
        not_compiled( EXPORTING dump = dump node = child message = message CHANGING context = context ).
        CONTINUE.
      ENDIF.
      value_node = zabap2g_cst=>first_expression( dump = dump node = child kind = `Value` ).
      IF value_node = 0.
        CONTINUE.
      ENDIF.
      text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
      text = to_upper( text ).
      IF text = `VALUE IS INITIAL`.
        CONTINUE.
      ENDIF.
      CLEAR statement.
      statement-kind = `move`.
      statement-variable = named_component( EXPORTING dump = dump statement = child base = base CHANGING ir = ir ).
      IF statement-variable = 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |{ text }: not compiled yet|.
        not_compiled( EXPORTING dump = dump node = child message = message CHANGING context = context ).
        CONTINUE.
      ENDIF.
      statement-value = declared_value( EXPORTING dump = dump statement = child value_node = value_node
                                        CHANGING ir = ir context = context ).
      IF statement-value <> 0.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD named_component.
    DATA name_node TYPE i.
    DATA name TYPE string.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA position TYPE i.

    id = 0.
    name_node = zabap2g_cst=>first_expression( dump = dump node = statement kind = `DefinitionName` ).
    IF name_node = 0.
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
    name = to_lower( name ).
    READ TABLE ir-sources INTO base_source INDEX base.
    LOOP AT ir-components INTO row.
      IF row-structure = base_source-structure.
        position = position + 1.
        IF to_lower( row-name ) = name.
          id = component_source( EXPORTING base = base component = row position = position CHANGING ir = ir ).
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD declared_value.
    DATA constant_node TYPE i.
    DATA value_row TYPE zabap2g_dump=>ty_node.
    DATA value_token TYPE zabap2g_dump=>ty_token.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA value_definition TYPE zabap2g_dump=>ty_definition.
    DATA value_tokens TYPE i.
    DATA arrow TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    constant_node = zabap2g_cst=>direct_child( dump = dump node = value_node level = `expression` kind = `Constant` ).
    IF constant_node <> 0.
      id = constant( EXPORTING dump = dump statement = statement constant = constant_node
                     CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " VALUE name or VALUE class=>name of a constant (VALUE abap_true) works as the literal after VALUE of the
    " constant (the keyword documentation of DATA, "VALUE"); the constant's value where it has none (VALUE IS
    " INITIAL, a built-in constant)
    READ TABLE dump-nodes INTO value_row INDEX value_node.
    value_tokens = value_row-last - value_row-first.
    IF value_tokens = 3.
      arrow = value_row-last - 1.
      READ TABLE dump-tokens INTO value_token INDEX arrow.
      IF value_token-text = `=>`.
        value_tokens = 1.
      ENDIF.
    ENDIF.
    READ TABLE dump-tokens INTO value_token INDEX value_row-last.
    IF value_tokens = 1 AND value_token-definition <> 0.
      READ TABLE dump-definitions INTO value_definition INDEX value_token-definition.
      id = constant_value( EXPORTING dump = dump statement = statement definition = value_definition
                           CHANGING ir = ir context = context ).
      IF id = 0.
        id = constant_literal( EXPORTING dump = dump statement = statement definition = value_definition
                               CHANGING ir = ir context = context ).
      ENDIF.
      IF id = 0.
        id = variable( EXPORTING dump = dump statement = statement token = value_row-last
                       CHANGING ir = ir context = context ).
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value_source INDEX id.
    ENDIF.
    IF value_tokens <> 1 OR value_token-definition = 0
        OR ( value_source-kind <> `literal` AND value_source-kind <> `variable` ).
      text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
      message = |{ text }: only a literal or a constant is compiled as VALUE yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      id = 0.
    ENDIF.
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
    DATA inline_node TYPE i.
    DATA operator TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA keyword TYPE string.
    DATA words TYPE string.
    DATA keywords TYPE string.
    DATA exact TYPE abap_bool.
    DATA calculation TYPE abap_bool.
    DATA target_nodes TYPE zabap2g_ir=>ty_ids.

    children = zabap2g_cst=>children( dump = dump node = node ).
    count = lines( children ).
    LOOP AT children INTO child.
      index = index + 1.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `Target`.
        targets = targets + 1.
        target_node = child.
        APPEND child TO target_nodes.
      ELSEIF row-level = `expression` AND row-kind = `Source`.
        sources = sources + 1.
        source_node = child.
      ELSE.
        " the words of MOVE [EXACT] source TO target and COMPUTE [EXACT] target = source
        text = upper_text( dump = dump node = child ).
        " only a word in front of the target is the keyword: move = 1 assigns to a variable named move
        IF index = 1.
          keyword = text.
        ENDIF.
        IF text <> `.`.
          words = |{ words } { text }|.
        ENDIF.
        IF text <> `.` AND text <> `=`.
          keywords = |{ keywords } { text }|.
        ENDIF.
      ENDIF.
      " the operator: what stands between the first child and the last two
      IF index > 1 AND index < count - 1.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        operator = operator && text.
      ENDIF.
    ENDLOOP.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    " MOVE source TO target is target = source, MOVE EXACT source TO target is target = EXACT #( source )
    IF keyword = `MOVE`.
      CASE words.
        WHEN ` MOVE TO`.
          operator = `=`.
        WHEN ` MOVE EXACT TO`.
          operator = `=`.
          exact = abap_true.
        WHEN OTHERS.
          message = |{ text }: only MOVE [EXACT] source TO target is compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
    ENDIF.
    " COMPUTE target = source is target = source; COMPUTE EXACT target = source is target = EXACT #( source ) as a
    " lossless calculation, of a single operand too
    IF keyword = `COMPUTE`.
      CASE words.
        WHEN ` COMPUTE =`.
          operator = `=`.
        WHEN ` COMPUTE EXACT =`.
          operator = `=`.
          exact = abap_true.
          calculation = abap_true.
        WHEN OTHERS.
          " COMPUTE target1 = target2 = ... = source is the multiple assignment
          IF targets > 1 AND keywords = ` COMPUTE`.
            operator = `=`.
          ELSE.
            message = |{ text }: only COMPUTE [EXACT] target = source is compiled yet|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
          ENDIF.
      ENDCASE.
    ENDIF.
    message = |{ text }: only variable = literal, variable or arithmetic expression is compiled yet|.
    IF targets < 1 OR sources <> 1 OR ( targets > 1 AND keyword = `MOVE` ).
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF targets > 1.
      " target1 = target2 = ... = source: abaplint takes only = between the targets
      operator = `=`.
      LOOP AT target_nodes INTO child.
        IF zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `InlineData` ) <> 0.
          message = |{ text }: an inline declaration is not compiled as a target of a multiple assignment|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        IF zabap2g_cst=>first_expression( dump = dump node = child kind = `TableExpression` ) <> 0.
          message = |{ text }: a table expression is not compiled as a target of a multiple assignment|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ENDLOOP.
    ENDIF.
    inline_node = zabap2g_cst=>direct_child( dump = dump node = target_node level = `expression` kind = `InlineData` ).
    CASE operator.
      WHEN `=` OR `+=` OR `-=` OR `*=` OR `/=` OR `&&=`.
      WHEN OTHERS.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.

    assign( EXPORTING dump = dump node = node target_node = target_node target_id = 0 source_node = source_node
                      inline_node = inline_node operator = operator exact = exact calculation = calculation
                      list = list
            CHANGING ir = ir context = context ).
    IF targets > 1.
      chained_moves( EXPORTING dump = dump node = node targets = target_nodes list = list
                     CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD assign.
    DATA what TYPE string VALUE `assignment of`.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA left TYPE i.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA function TYPE string.
    DATA op TYPE string.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA inner TYPE i.
    DATA body TYPE i.
    DATA inline TYPE abap_bool.
    DATA key TYPE abap_bool.
    DATA own_length TYPE abap_bool.

    key = abap_false.
    own_length = abap_false.
    IF context-place = `key`.
      key = abap_true.
    ENDIF.
    IF context-place = `key` OR context-place = `operand`.
      own_length = abap_true.
      CLEAR context-place.
    ENDIF.
    " the target and the source are both lowered, so that the findings of both are reported
    statement-kind = `move`.
    IF target_node = 0.
      statement-variable = target_id.
    ELSEIF inline_node <> 0.
      statement-variable = inline_variable( EXPORTING dump = dump statement = node node = inline_node list = list
                                            CHANGING ir = ir context = context ).
    ELSE.
      statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    IF operator = `&&=`.
      " target &&= source is target = target && source
      statement-value = append_text( EXPORTING dump = dump statement = node target_node = target_node
                                               target = statement-variable source_node = source_node
                                     CHANGING ir = ir context = context ).
      IF statement-variable <> 0 AND statement-value <> 0.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      ENDIF.
      RETURN.
    ENDIF.
    IF operator = `=` AND concat_lines( EXPORTING dump = dump statement = node node = source_node
                                                  target = statement-variable list = list
                                        CHANGING ir = ir context = context ) = abap_true.
      RETURN.
    ENDIF.
    " VALUE of the type of the target, # above all, is assigned to it directly: a value that cannot be converted leaves
    " the target initial, as in a move
    " CONV #( ... ) without LET into a structure or a table is the conversion of the assignment
    IF operator = `=` AND exact = abap_false AND statement-variable <> 0
        AND converted_operand( dump = dump node = source_node ) = 0
        AND is_value( dump = dump node = source_node ) = abap_true.
      inner = unparenthesized( dump = dump node = source_node ).
      children = zabap2g_cst=>children( dump = dump node = inner ).
      body = value_body( dump = dump children = children index = 1 ).
      IF is_construction( dump = dump body = body ) = abap_true.
        " a structure or a table given by its components and rows, or an initial value
        inline = abap_false.
        IF inline_node <> 0.
          inline = abap_true.
        ENDIF.
        value_assignment( EXPORTING dump = dump statement = node node = source_node target = statement-variable
                                    target_node = target_node inline = inline list = list
                          CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF operator = `=` AND exact = abap_false AND key = abap_false AND statement-variable <> 0
        AND converted_operand( dump = dump node = source_node ) = 0
        AND is_value( dump = dump node = source_node ) = abap_true.
      IF is_value_of( EXPORTING dump = dump node = source_node target = statement-variable
                      CHANGING ir = ir context = context ) = abap_true.
        value_into( EXPORTING dump = dump statement = node body = body target = statement-variable list = list
                    CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF statement-variable <> 0.
      READ TABLE ir-sources INTO target_source INDEX statement-variable.
      " CONV #( ... ) into a structure or a table is the conversion of the assignment
      IF ( target_source-type = `structure` OR target_source-type = `table` ) AND operator = `=` AND exact = abap_false.
        inner = converted_operand( dump = dump node = source_node ).
        IF inner <> 0.
          assign( EXPORTING dump = dump node = node target_node = target_node target_id = statement-variable
                            source_node = inner inline_node = 0 operator = operator exact = exact
                            calculation = calculation list = list
                  CHANGING ir = ir context = context ).
          RETURN.
        ENDIF.
      ENDIF.
      " a data reference
      IF target_source-type = `dref` AND operator = `=` AND exact = abap_false.
        reference_move( EXPORTING dump = dump statement = node node = source_node variable = statement-variable
                                  list = list
                        CHANGING ir = ir context = context ).
        group_change( EXPORTING source = statement-variable options = ` reference` list = list context = context
                      CHANGING ir = ir ).
        RETURN.
      ENDIF.
      IF target_source-type = `structure` OR target_source-type = `table`.
        statement-value = whole_source( EXPORTING dump = dump statement = node node = source_node
                                                  operator = operator target = target_source convert = abap_true
                                        CHANGING ir = ir context = context ).
        IF statement-value <> 0 AND target_source-type = `table`.
          message = table_move( EXPORTING target = statement-variable value = statement-value exact = exact list = list
                                CHANGING ir = ir ).
          IF message IS NOT INITIAL.
            text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          ENDIF.
        ELSEIF statement-value <> 0.
          statement-options = row_options( ir = ir value = statement-value ).
          zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
        ENDIF.
        RETURN.
      ENDIF.
    ENDIF.
    " a structure into an elementary data object
    IF operator = `=` AND exact = abap_false AND statement-variable <> 0
        AND names_structure( dump = dump node = source_node ) = abap_true.
      statement-value = structure_source( EXPORTING dump = dump statement = node node = source_node
                                                    target = target_source
                                          CHANGING ir = ir context = context ).
      IF statement-value <> 0.
        statement-options = row_options( ir = ir value = statement-value ).
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      ENDIF.
      RETURN.
    ENDIF.
    IF exact = abap_true.
      statement-value = exact_move( EXPORTING dump = dump statement = node node = source_node
                                              target = statement-variable calculation = calculation
                                    CHANGING ir = ir context = context ).
      IF statement-variable = 0 OR statement-value = 0.
        RETURN.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " a bit expression: an xstring in the calculation length, moved as one
    IF operator = `=` AND is_bit_expression( dump = dump node = source_node ) = abap_true.
      statement-value = bit_expression( EXPORTING dump = dump statement = node node = source_node
                                        CHANGING ir = ir context = context ).
      IF statement-variable <> 0 AND statement-value <> 0.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      ENDIF.
      RETURN.
    ENDIF.
    function = function_name( dump = dump node = source_node ).
    IF operator <> `=` OR is_arithmetic( dump = dump node = source_node ) = abap_true OR function IS NOT INITIAL.
      statement-kind = `calculate`.
      statement-expression = arithmetic( EXPORTING dump = dump statement = node node = source_node
                                         CHANGING ir = ir context = context ).
      IF statement-variable = 0 OR statement-expression = 0.
        RETURN.
      ENDIF.
      IF operator <> `=`.
        " target op= source is target = target op ( source )
        left = operand_expression( EXPORTING source = statement-variable CHANGING ir = ir ).
        op = operator(1).
        statement-expression = binary( EXPORTING op = op left = left right = statement-expression
                                       CHANGING ir = ir ).
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    statement-value = source( EXPORTING dump = dump statement = node node = source_node what = what
                              CHANGING ir = ir context = context ).
    IF statement-variable = 0 OR statement-value = 0.
      RETURN.
    ENDIF.
    " the template of one data object takes the length of its target (ALPHA); a subfield of a c, d or t field is a c,
    " an n or the whole d or t, known at run time only
    IF own_length = abap_false.
      READ TABLE ir-sources INTO target_source INDEX statement-variable.
      IF target_source-kind <> `substring`.
        take_target_length( EXPORTING dump = dump node = source_node value = statement-value type = target_source-type
                                      length = target_source-length
                            CHANGING ir = ir ).
      ELSE.
        READ TABLE ir-sources INTO value_source INDEX statement-value.
        READ TABLE ir-sources INTO base_source INDEX target_source-base.
        IF value_source-kind = `embedded` AND is_single_data_object( dump = dump node = source_node ) = abap_true
            AND ( base_source-type = `c` OR base_source-type = `d` OR base_source-type = `t` ).
          value_source-target = statement-variable.
          MODIFY ir-sources FROM value_source INDEX statement-value.
        ENDIF.
      ENDIF.
    ENDIF.
    statement-options = row_options( ir = ir value = statement-value ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD converted_operand.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.

    operand = 0.
    child = unparenthesized( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = child ).
    IF lines( children ) <> 5.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 1.
    IF upper_text( dump = dump node = child ) <> `CONV`.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 2.
    IF zabap2g_cst=>concat_tokens( dump = dump node = child ) <> `#`.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 4.
    children = zabap2g_cst=>children( dump = dump node = child ).
    IF lines( children ) = 1.
      operand = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
    ENDIF.
  ENDMETHOD.

  METHOD row_options.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO source INDEX value.
    IF is_table_line( name = source-name whole = abap_true ) = abap_true
        OR ( source-kind = `variable` AND find( val = source-name sub = `%hit` ) = 0
             AND find( val = source-name sub = `->*` ) < 0 ).
      options = ` row`.
    ENDIF.
  ENDMETHOD.

  METHOD chained_moves.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA target_node TYPE i.
    DATA value_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.

    " the source is assigned to the last target by assign; each target before it takes the target after it, which
    " converts the value again when their types differ
    index = lines( targets ) - 1.
    WHILE index >= 1.
      next = index + 1.
      READ TABLE targets INTO target_node INDEX index.
      READ TABLE targets INTO value_node INDEX next.
      CLEAR statement.
      statement-kind = `move`.
      statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                   CHANGING ir = ir context = context ).
      " the target after it is read as a source: a target that is not compiled has its finding already
      children = zabap2g_cst=>children( dump = dump node = value_node ).
      statement-value = designator( EXPORTING dump = dump statement = node children = children
                                              field_kind = `TargetField` whole = abap_true
                                    CHANGING ir = ir context = context ).
      IF statement-value = -1.
        statement-value = 0.
      ENDIF.
      IF statement-variable <> 0 AND statement-value <> 0.
        READ TABLE ir-sources INTO target_source INDEX statement-variable.
        READ TABLE ir-sources INTO value_source INDEX statement-value.
        IF target_source-type = `structure` OR target_source-type = `table`
            OR value_source-type = `structure` OR value_source-type = `table`.
          target_node = statement-variable.
          value_node = statement-value.
          message = value_move( EXPORTING target = target_node value = value_node list = list CHANGING ir = ir ).
          IF message IS NOT INITIAL.
            text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
          ENDIF.
          index = index - 1.
          CONTINUE.
        ENDIF.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      ENDIF.
      index = index - 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD calculation_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA targets TYPE i.
    DATA sources TYPE i.
    DATA target_node TYPE i.
    DATA source_node TYPE i.
    DATA text TYPE string.
    DATA found TYPE string.
    DATA message TYPE string.
    DATA left TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `Target`.
        targets = targets + 1.
        target_node = child.
      ELSEIF row-level = `expression` AND ( row-kind = `Source` OR row-kind = `SimpleSource3` ).
        " the operand of ADD, SUBTRACT, MULTIPLY and DIVIDE is a SimpleSource3, no arithmetic expression
        sources = sources + 1.
        source_node = child.
      ELSE.
        text = upper_text( dump = dump node = child ).
        IF text <> `.`.
          found = |{ found } { text }|.
        ENDIF.
      ENDIF.
    ENDLOOP.
    IF targets <> 1 OR sources <> 1 OR found <> words.
      " the obsolete forms of ADD with THEN … UNTIL, GIVING and ACCORDING TO
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only { form } is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " target op= source is target = target op ( source ); both are lowered, so that the findings of both are reported
    statement-kind = `calculate`.
    statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                 CHANGING ir = ir context = context ).
    statement-expression = arithmetic( EXPORTING dump = dump statement = node node = source_node
                                       CHANGING ir = ir context = context ).
    IF statement-variable = 0 OR statement-expression = 0.
      RETURN.
    ENDIF.
    left = operand_expression( EXPORTING source = statement-variable CHANGING ir = ir ).
    statement-expression = binary( EXPORTING op = op left = left right = statement-expression CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD target.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA system_name TYPE string.
    DATA system_field TYPE zabap2g_ir=>ty_source.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    " sy-subrc and sy-tabix, which the statements on tables set, are written as variables of type i
    system_name = to_upper( text ).
    IF system_name = `SY-SUBRC` OR system_name = `SY-TABIX`.
      system_field-kind = `system_field`.
      system_field-type = `i`.
      system_field-name = to_lower( system_name+3 ).
      id = zabap2g_ir=>add_source( EXPORTING source = system_field CHANGING ir = ir ).
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `TargetField`
                               whole = abap_true
                     CHANGING ir = ir context = context ).
    IF id = -1.
      id = 0.
      message = |{ text }: only a variable, a component or a subfield is compiled as target yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD inline_variable.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA keyword TYPE zabap2g_dump=>ty_token.
    DATA field_node TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    READ TABLE dump-tokens INTO keyword INDEX row-first.
    text = to_upper( keyword-text ).
    field_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `TargetField` ).
    IF ( text <> `DATA` AND text <> `FINAL` ) OR field_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only DATA( ) and FINAL( ) are compiled as an inline declaration yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX field_node.
    id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                      CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    " the variable belongs to the whole procedure: the emitter declares it with the variables of DATA
    declaration-kind = `data`.
    declaration-variable = id.
    declaration-value = 0.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD reference_target.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.

    id = work_target( EXPORTING dump = dump statement = statement node = node list = list
                      CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX id.
    IF target_source-type <> `dref`.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: REFERENCE INTO is compiled only into a typed data reference yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      id = 0.
    ELSEIF bound_to_group( ir = ir source = id context = context ) = abap_true.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: REFERENCE INTO a reference to the key of a group is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      id = 0.
    ENDIF.
  ENDMETHOD.

  METHOD work_target.
    DATA inline_node TYPE i.

    inline_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `InlineData` ).
    IF inline_node <> 0.
      id = inline_variable( EXPORTING dump = dump statement = statement node = inline_node list = list
                            CHANGING ir = ir context = context ).
    ELSE.
      id = target( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD result_target.
    DATA inline_node TYPE i.

    inline_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `InlineData` ).
    IF inline_node <> 0.
      id = inline_variable( EXPORTING dump = dump statement = statement node = inline_node list = list
                            CHANGING ir = ir context = context ).
    ELSE.
      id = target( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD whole_source.
    DATA reason TYPE string.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA chain TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA value TYPE zabap2g_ir=>ty_source.

    id = 0.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    message = |{ text }: only a { target-type } of a compatible type is compiled as the source of a { target-type } yet|.
    IF operator <> `=`.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    chain = call_chain( dump = dump node = inner context = context ).
    IF is_value( dump = dump node = inner ) = abap_true.
      id = whole_value( EXPORTING dump = dump statement = statement node = inner
                        CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
    ELSEIF chain <> 0.
      id = method_call( EXPORTING dump = dump statement = statement chain = chain value = abap_true
                        CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
    ELSEIF is_simple_name( text ) = abap_true.
      READ TABLE dump-nodes INTO row INDEX inner.
      id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                        CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
    ELSEIF target-type = `structure` AND convert = abap_true
        AND zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `Constant` ) <> 0.
      " a literal, as an elementary data object
      id = source( EXPORTING dump = dump statement = statement node = inner what = `assignment of`
                   CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
    ELSE.
      " a component or a dereference, into a table or a structure
      children = operand_children( dump = dump node = inner ).
      chain = 0.
      IF lines( children ) = 1 AND ( target-type = `table` OR target-type = `structure` ).
        chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      ENDIF.
      IF chain <> 0.
        children = chain_parts( dump = dump chain = chain ).
        id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `SourceField`
                                   whole = abap_true
                         CHANGING ir = ir context = context ).
      ENDIF.
      IF id = -1 OR chain = 0.
        id = 0.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    IF convert = abap_true AND target-type = `structure` AND value-kind <> `substring`
        AND value-type <> `table` AND value-type <> `ref`
        AND ( value-type <> `structure` OR compatible( ir = ir a = target-structure b = value-structure ) = abap_false ).
      " a structure of another type or an elementary data object
      reason = structure_move( ir = ir target = target value = value ).
      IF reason IS NOT INITIAL.
        id = 0.
        message = |{ text }: { reason }|.
      ENDIF.
    ELSEIF value-type <> target-type OR value-kind = `substring`.
      id = 0.
    ELSEIF target-type = `structure` AND compatible( ir = ir a = target-structure b = value-structure ) = abap_false.
      id = 0.
    ELSEIF target-type = `table` AND convert = abap_false
        AND compatible_tables( ir = ir a = target-table b = value-table ) = abap_false.
      id = 0.
    ENDIF.
    IF id = 0.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD structure_move.
    DATA structure TYPE zabap2g_ir=>ty_source.
    DATA field TYPE zabap2g_ir=>ty_source.

    " valid ABAP is assumed (docs/aot_for_abap.md, "Valid input is assumed"): the fragment views are not checked
    message = ``.
    IF target-type = `structure` AND value-type = `structure`.
      IF value-kind <> `variable` AND value-kind <> `component` AND value-kind <> `group`.
        message = `only a variable or a component is compiled as the source of a structure of another type yet`.
        RETURN.
      ENDIF.
      IF zabap2g_ir=>is_flat( ir = ir structure = target-structure ) = abap_false
          OR zabap2g_ir=>is_flat( ir = ir structure = value-structure ) = abap_false.
        message = `a structure that is not flat is compiled only as a move between compatible types yet`.
      ENDIF.
      RETURN.
    ENDIF.

    " a flat structure and an elementary data object
    IF target-type = `structure`.
      structure = target.
      field = value.
    ELSE.
      structure = value.
      field = target.
    ENDIF.
    IF zabap2g_ir=>is_flat( ir = ir structure = structure-structure ) = abap_false.
      message = `a structure that is not flat is compiled only as a move between compatible types yet`.
      RETURN.
    ENDIF.
    CASE field-type.
      WHEN `structure` OR `table` OR `ref`.
        message = `only an elementary data object is compiled as moved from or to a structure of another type yet`.
    ENDCASE.
  ENDMETHOD.

  METHOD names_structure.
    DATA type TYPE zabap2g_dump=>ty_type.

    structure = abap_false.
    type = named_type( dump = dump node = node pointers = abap_false ).
    IF type-kind = `structure`.
      structure = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD named_type.
    DATA inner TYPE i.
    DATA text TYPE string.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA attribute_token TYPE zabap2g_dump=>ty_token.
    DATA start TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA chain TYPE i.
    DATA child TYPE i.
    DATA dash TYPE i.
    DATA name_node TYPE i.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA table_line TYPE abap_bool.
    DATA dash_text TYPE string.
    DATA from TYPE i.
    DATA next TYPE i.
    DATA type_id TYPE i.
    DATA component TYPE zabap2g_dump=>ty_component.
    DATA found TYPE abap_bool.

    CLEAR type.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    READ TABLE dump-nodes INTO row INDEX inner.
    start = row-first.
    IF is_simple_name( text ) = abap_false.
      " name-component-...: no subfield
      IF pointers = abap_true.
        " with the ->* at the end of a chain, which stands beside it
        children = operand_children( dump = dump node = inner ).
      ELSE.
        children = zabap2g_cst=>children( dump = dump node = inner ).
      ENDIF.
      IF lines( children ) <> 1.
        RETURN.
      ENDIF.
      chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      IF chain = 0.
        RETURN.
      ENDIF.
      children = chain_parts( dump = dump chain = chain ).
      READ TABLE children INTO child INDEX 1.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression` OR ( row-kind <> `SourceField` AND row-kind <> `SourceFieldSymbol` )
          OR ( lines( children ) < 2 AND pointers = abap_false ).
        RETURN.
      ENDIF.
      start = row-first.
      from = 2.
      WHILE from <= lines( children ).
        READ TABLE children INTO dash INDEX from.
        " [ stands for the row of a table expression, * for a dereference
        READ TABLE dump-nodes INTO name_row INDEX dash.
        IF pointers = abap_true AND name_row-level = `expression`
            AND ( name_row-kind = `FieldOffset` OR name_row-kind = `FieldLength` ).
          EXIT.
        ENDIF.
        IF name_row-level = `expression` AND name_row-kind = `TableExpression`.
          name = `[`.
          APPEND name TO names.
          table_line = abap_true.
          from = from + 1.
          CONTINUE.
        ENDIF.
        IF name_row-level = `expression` AND name_row-kind = `Dereference`.
          name = `*`.
          APPEND name TO names.
          from = from + 1.
          CONTINUE.
        ENDIF.
        IF from = lines( children ).
          RETURN.
        ENDIF.
        next = from + 1.
        READ TABLE children INTO name_node INDEX next.
        READ TABLE dump-nodes INTO name_row INDEX name_node.
        dash_text = zabap2g_cst=>concat_tokens( dump = dump node = dash ).
        IF dash_text = `->` AND name_row-level = `expression` AND name_row-kind = `AttributeName`.
          READ TABLE dump-tokens INTO attribute_token INDEX name_row-first.
          IF pointers = abap_true AND attribute_token-definition <> 0.
            " an attribute of an object has a definition of its own, a component behind a data reference has none
            start = name_row-first.
            CLEAR names.
            from = from + 2.
            CONTINUE.
          ENDIF.
          name = `*`.
          APPEND name TO names.
        ELSEIF dash_text <> `-` OR name_row-level <> `expression` OR name_row-kind <> `ComponentName`.
          RETURN.
        ENDIF.
        name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
        name = to_lower( name ).
        APPEND name TO names.
        from = from + 2.
      ENDWHILE.
      " a field symbol and a dereference only in a chain with a table expression
      IF table_line = abap_false AND pointers = abap_false.
        IF row-kind = `SourceFieldSymbol`.
          RETURN.
        ENDIF.
        LOOP AT names INTO name.
          IF name = `*`.
            RETURN.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
    READ TABLE dump-tokens INTO token INDEX start.
    IF token-definition = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX token-definition.
    type_id = definition-type.
    " each name a component or a group of the structure before it; a group has the type of the structure it views
    LOOP AT names INTO name.
      IF name = `[` OR name = `*`.
        READ TABLE dump-types INTO type INDEX type_id.
        IF type-row = 0.
          CLEAR type.
          RETURN.
        ENDIF.
        type_id = type-row.
        CONTINUE.
      ENDIF.
      found = abap_false.
      LOOP AT dump-components INTO component.
        IF component-structure = type_id AND component-name = name.
          found = abap_true.
          type_id = component-type.
          EXIT.
        ENDIF.
      ENDLOOP.
      IF found = abap_false.
        CLEAR type.
        RETURN.
      ENDIF.
    ENDLOOP.
    READ TABLE dump-types INTO type INDEX type_id.
  ENDMETHOD.

  METHOD structure_source.
    DATA inner TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA chain TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA reason TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.

    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    READ TABLE dump-nodes INTO row INDEX inner.
    IF is_simple_name( text ) = abap_true.
      id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                        CHANGING ir = ir context = context ).
    ELSE.
      " a structured component or a group (names_structure)
      chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      children = chain_parts( dump = dump chain = chain ).
      id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `SourceField`
                                 whole = abap_true
                       CHANGING ir = ir context = context ).
      IF id = -1.
        message = |{ text } names no structure|.
        internal_error( dump = dump node = statement message = message ).
      ENDIF.
    ENDIF.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    reason = structure_move( ir = ir target = target value = value ).
    IF reason IS NOT INITIAL.
      id = 0.
      message = |{ text }: { reason }|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD row_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA row_node TYPE i.
    DATA lines_node TYPE i.
    DATA table_node TYPE i.
    DATA index_node TYPE i.
    DATA from_node TYPE i.
    DATA to_node TYPE i.
    DATA step_node TYPE i.
    DATA sorted_node TYPE i.
    DATA key_node TYPE i.
    DATA symbol_node TYPE i.
    DATA reference_node TYPE i.
    DATA initial TYPE abap_bool.
    DATA into_table TYPE abap_bool.
    DATA failed TYPE abap_bool.
    DATA else_unassign TYPE abap_bool.
    DATA path TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA lines_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA size TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA first TYPE i.
    DATA last TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |{ text }: only APPEND and INSERT of a work area, INITIAL LINE or LINES OF, by the key, at an index or |
        && |SORTED BY, are compiled yet|.
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the operands by the word in front of them: APPEND w TO t, LINES OF j FROM a TO b STEP c, INTO TABLE t,
    " INTO t INDEX n, SORTED BY comp, ASSIGNING <fs> and REFERENCE INTO dref, and of INSERT ELSE UNASSIGN; any other
    " addition is not compiled
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `APPEND` OR `INSERT` OR `TO` OR `INTO` OR `OF` OR `FROM` OR `STEP` OR `INDEX` OR `BY` OR `LINE`
              OR `LINES` OR `SORTED` OR `USING` OR `.`.
          WHEN `KEY`.
            IF previous <> `USING`.
              failed = abap_true.
            ENDIF.
          WHEN `INITIAL`.
            initial = abap_true.
          WHEN `TABLE`.
            into_table = abap_true.
          WHEN `ASSIGNING` OR `REFERENCE`.
          WHEN `ELSE`.
            IF kind <> `insert`.
              failed = abap_true.
            ENDIF.
          WHEN `UNASSIGN`.
            else_unassign = abap_true.
          WHEN OTHERS.
            failed = abap_true.
        ENDCASE.
        IF word = `INTO` AND previous = `REFERENCE`.
          word = `REFERENCE INTO`.
        ENDIF.
        previous = word.
        CONTINUE.
      ENDIF.
      CASE previous.
        WHEN `ASSIGNING`.
          symbol_node = child.
        WHEN `REFERENCE INTO`.
          reference_node = child.
        WHEN `APPEND` OR `INSERT`.
          row_node = child.
        WHEN `OF`.
          lines_node = child.
        WHEN `FROM`.
          from_node = child.
        WHEN `TO`.
          IF row-kind = `Target`.
            table_node = child.
          ELSE.
            to_node = child.
          ENDIF.
        WHEN `INTO` OR `TABLE`.
          table_node = child.
        WHEN `STEP`.
          step_node = child.
        WHEN `INDEX`.
          index_node = child.
        WHEN `BY`.
          sorted_node = child.
        WHEN `KEY`.
          key_node = child.
        WHEN OTHERS.
          failed = abap_true.
      ENDCASE.
      previous = ``.
    ENDLOOP.
    IF table_node = 0.
      failed = abap_true.
    ENDIF.
    " the result additions with a single row only
    IF ( symbol_node <> 0 OR reference_node <> 0 ) AND lines_node <> 0.
      failed = abap_true.
    ENDIF.
    IF failed = abap_true.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    statement-kind = kind.
    statement-variable = table_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    " INSERT ... INTO itab without INDEX, the short form: in front of the current row of the innermost LOOP over the
    " table
    IF kind = `insert` AND into_table = abap_false AND index_node = 0.
      statement-options = statement-options && ` index current`.
    ENDIF.
    " the index first: INSERT checks the position before it takes the rows
    IF index_node <> 0.
      statement-options = statement-options && ` index`.
      IF table_position( EXPORTING dump = dump statement = node node = index_node kind = `index` list = list
                         CHANGING ir = ir context = context row = statement ) = abap_false.
        failed = abap_true.
      ENDIF.
    ENDIF.
    IF sorted_node <> 0.
      " SORTED BY comp, of a standard table: comp a component of the row, or the row itself; a structure or a table
      " ordered as structures and tables compare. A reference, also one in a structure, has no order in abap2go
      path = zabap2g_cst=>concat_tokens( dump = dump node = sorted_node ).
      path = to_lower( path ).
      component = zabap2g_ir=>key_component( ir = ir table = table_source-table path = path ).
      CLEAR message.
      IF component-structure = 0.
        message = |{ text }: SORTED BY this component is not compiled yet|.
      ELSEIF component-type = `ref` OR component-type = `dref`.
        message = |{ text }: SORTED BY a reference is not compiled|.
      ELSEIF component-type = `structure`.
        leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
        LOOP AT leaves INTO leaf.
          IF leaf-type = `ref` OR leaf-type = `dref`.
            message = |{ text }: SORTED BY a structure with a reference is not compiled|.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF message IS NOT INITIAL.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      statement-options = |{ statement-options } sorted_by:{ path }|.
      " the INITIAL SIZE, read from the declaration of the table, as an i literal of kind size
      READ TABLE dump-nodes INTO row INDEX table_node.
      READ TABLE dump-tokens INTO token INDEX row-first.
      READ TABLE dump-definitions INTO definition INDEX token-definition.
      size-type = `i`.
      size-kind = `literal`.
      size-value = `0`.
      IF definition-token <> 0.
        last = initial_size( dump = dump token = definition-token ).
        size-value = |{ last }|.
      ENDIF.
      last = zabap2g_ir=>add_source( EXPORTING source = size CHANGING ir = ir ).
      first = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = last CHANGING ir = ir first = first ).
      statement-arguments = first.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = `size`.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDIF.
    IF initial = abap_true.
      statement-options = statement-options && ` initial`.
    ELSEIF lines_node <> 0.
      " LINES OF jtab: the rows copied where they have the Go type of the rows of the table, converted otherwise
      statement-options = statement-options && ` lines`.
      statement-value = built_operand( EXPORTING dump = dump statement = node node = lines_node
                                       CHANGING ir = ir context = context ).
      IF statement-value <> 0 AND key_node <> 0.
        statement-value = by_key( EXPORTING dump = dump statement = node id = statement-value node = key_node
                                  CHANGING ir = ir context = context ).
      ENDIF.
      IF statement-value = 0.
        RETURN.
      ENDIF.
      IF from_node <> 0 AND table_position( EXPORTING dump = dump statement = node node = from_node kind = `from`
                                                      list = list
                                            CHANGING ir = ir context = context row = statement ) = abap_false.
        failed = abap_true.
      ENDIF.
      IF to_node <> 0 AND table_position( EXPORTING dump = dump statement = node node = to_node kind = `to`
                                                    list = list
                                          CHANGING ir = ir context = context row = statement ) = abap_false.
        failed = abap_true.
      ENDIF.
      IF step_node <> 0 AND table_position( EXPORTING dump = dump statement = node node = step_node kind = `step`
                                                      list = list
                                            CHANGING ir = ir context = context row = statement ) = abap_false.
        failed = abap_true.
      ENDIF.
      READ TABLE ir-sources INTO lines_source INDEX statement-value.
      IF same_rows( ir = ir a = table_source-table b = lines_source-table ) = abap_false.
        message = row_conversion( EXPORTING target_table = table_source-table value_table = lines_source-table
                                            exact = abap_false
                                  CHANGING ir = ir statement = statement ).
        IF message IS NOT INITIAL.
          message = |{ text }: { message }|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        statement-options = statement-options && ` convert`.
      ENDIF.
    ELSE.
      context-place = `operand`.
      IF row_value( EXPORTING dump = dump statement = node node = row_node table = table_source-table
                    CHANGING ir = ir context = context row = statement ) = abap_false.
        failed = abap_true.
      ENDIF.
    ENDIF.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    " ASSIGNING <fs> and REFERENCE INTO dref: the field symbol or the reference, an argument of kind result, points at
    " the row put in
    IF symbol_node <> 0 OR reference_node <> 0.
      IF result_argument( EXPORTING dump = dump node = node list = list symbol_node = symbol_node
                                    reference_node = reference_node else_unassign = else_unassign
                                    table = table_source-table
                          CHANGING ir = ir context = context statement = statement ) = abap_false.
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD result_argument.
    DATA pointer TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.

    ok = abap_false.
    IF symbol_node <> 0.
      pointer = field_symbol_target( EXPORTING dump = dump statement = node node = symbol_node list = list
                                     CHANGING ir = ir context = context ).
    ELSE.
      pointer = reference_target( EXPORTING dump = dump statement = node node = reference_node list = list
                                  CHANGING ir = ir context = context ).
    ENDIF.
    IF pointer = 0.
      RETURN.
    ENDIF.
    first = statement-arguments.
    zabap2g_ir=>append_argument( EXPORTING source = pointer CHANGING ir = ir first = first ).
    statement-arguments = first.
    last = lines( ir-arguments ).
    READ TABLE ir-arguments INTO argument INDEX last.
    argument-kind = `result`.
    MODIFY ir-arguments FROM argument INDEX last.
    statement-options = statement-options && ` assigning`.
    IF else_unassign = abap_true.
      statement-options = statement-options && ` unassign`.
    ENDIF.
    flow_pointer( EXPORTING dump = dump target = pointer table = table
                  CHANGING ir = ir context = context ).
    ok = abap_true.
  ENDMETHOD.

  METHOD collect_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA row_node TYPE i.
    DATA table_node TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA symbol_node TYPE i.
    DATA reference_node TYPE i.

    children = zabap2g_cst=>children( dump = dump node = node ).
    " ASSIGNING <fs> and REFERENCE INTO dref behind the table
    CASE shape( dump = dump node = node ).
      WHEN `COLLECT _ INTO _ .`.
      WHEN `COLLECT _ INTO _ ASSIGNING _ .`.
        READ TABLE children INTO symbol_node INDEX 6.
      WHEN `COLLECT _ INTO _ REFERENCE INTO _ .`.
        READ TABLE children INTO reference_node INDEX 7.
      WHEN OTHERS.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |{ text }: only COLLECT wa INTO itab, with ASSIGNING or REFERENCE INTO, is compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    READ TABLE children INTO row_node INDEX 2.
    READ TABLE children INTO table_node INDEX 4.
    statement-kind = `collect`.
    statement-variable = table_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    context-place = `operand`.
    IF row_value( EXPORTING dump = dump statement = node node = row_node table = table_source-table
                  CHANGING ir = ir context = context row = statement ) = abap_false.
      RETURN.
    ENDIF.
    " the field symbol or the reference points at the row added to or put in
    IF symbol_node <> 0 OR reference_node <> 0.
      IF result_argument( EXPORTING dump = dump node = node list = list symbol_node = symbol_node
                                    reference_node = reference_node else_unassign = abap_false
                                    table = table_source-table
                          CHANGING ir = ir context = context statement = statement ) = abap_false.
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD table_position.
    DATA id TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA moves TYPE i.

    ok = abap_false.
    moves = row-otherwise.
    id = position_operand( EXPORTING dump = dump statement = statement node = node list = list
                           CHANGING ir = ir context = context conversions = moves ).
    row-otherwise = moves.
    IF id = 0.
      RETURN.
    ENDIF.
    first = row-arguments.
    zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = first ).
    row-arguments = first.
    last = lines( ir-arguments ).
    READ TABLE ir-arguments INTO argument INDEX last.
    argument-kind = kind.
    MODIFY ir-arguments FROM argument INDEX last.
    ok = abap_true.
  ENDMETHOD.

  METHOD row_value.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA target_row TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA list_row TYPE zabap2g_ir=>ty_list.
    DATA only TYPE zabap2g_ir=>ty_statement.
    DATA number TYPE i.
    DATA findings TYPE i.

    ok = abap_false.
    READ TABLE ir-tables INTO table_row INDEX table.
    " the work area moved into a new row, a variable of the body named as no ABAP name can be
    number = lines( ir-sources ).
    target_row-kind = `variable`.
    target_row-type = table_row-row_type.
    target_row-length = table_row-row_length.
    target_row-decimals = table_row-row_decimals.
    target_row-structure = table_row-row_structure.
    target_row-table = table_row-row_table.
    target_row-name = |%row{ number }|.
    row-target = zabap2g_ir=>add_source( EXPORTING source = target_row CHANGING ir = ir ).
    row-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    findings = lines( context-findings ).
    assign( EXPORTING dump = dump node = statement target_node = 0 target_id = row-target source_node = node
                      inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = row-body
            CHANGING ir = ir context = context ).
    IF lines( context-findings ) > findings.
      RETURN.
    ENDIF.
    ok = abap_true.
    " a move of a data object: without the body where it has the Go type of the row, a conversion otherwise
    READ TABLE ir-lists INTO list_row INDEX row-body.
    IF list_row-first = 0 OR list_row-first <> list_row-last.
      RETURN.
    ENDIF.
    READ TABLE ir-statements INTO only INDEX list_row-first.
    IF only-kind <> `move`.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX only-value.
    IF value-type = target_row-type AND value-length = target_row-length AND value-decimals = target_row-decimals
        AND value-structure = target_row-structure AND value-table = target_row-table.
      CASE value-kind.
        WHEN `variable` OR `component` OR `attribute` OR `literal` OR `system_field`.
          row-value = only-value.
          row-body = 0.
          row-target = 0.
          RETURN.
      ENDCASE.
      IF value-kind = `substring` AND ( value-type = `string` OR value-type = `xstring` ).
        row-value = only-value.
        row-body = 0.
        row-target = 0.
      ENDIF.
      RETURN.
    ENDIF.
    row-options = row-options && ` convert`.
  ENDMETHOD.

  METHOD convert_text_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    statement-kind = `convert_text`.
    children = zabap2g_cst=>children( dump = dump node = node ).
    " text, then hex
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-kind = `Source`.
        statement-value = source( EXPORTING dump = dump statement = node node = child what = `CONVERT TEXT of`
                                  CHANGING ir = ir context = context ).
        IF statement-value = 0.
          RETURN.
        ENDIF.
        READ TABLE ir-sources INTO operand INDEX statement-value.
        IF operand-type <> `c` AND operand-type <> `string`.
          message = |{ text }: only an operand of type c or string is compiled|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ELSEIF row-kind = `Target`.
        statement-variable = result_target( EXPORTING dump = dump statement = node node = child list = list
                                            CHANGING ir = ir context = context ).
        IF statement-variable = 0.
          RETURN.
        ENDIF.
        READ TABLE ir-sources INTO operand INDEX statement-variable.
        IF operand-type <> `x` AND operand-type <> `xstring`.
          message = |{ text }: only a target of type x or xstring is compiled|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD set_country_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 3.
    statement-kind = `set_country`.
    statement-value = source( EXPORTING dump = dump statement = node node = child what = `SET COUNTRY of`
                              CHANGING ir = ir context = context ).
    IF statement-value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX statement-value.
    CASE value-type.
      WHEN `c` OR `n` OR `d` OR `t` OR `string`.
      WHEN OTHERS.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |SET COUNTRY of { text }: only a character-like operand is compiled|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD translate_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA form TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    form = shape( dump = dump node = node ).
    CASE form.
      WHEN `TRANSLATE _ TO UPPER CASE .`.
        statement-kind = `upper_case`.
      WHEN `TRANSLATE _ TO LOWER CASE .`.
        statement-kind = `lower_case`.
      WHEN `TRANSLATE _ USING _ .`.
        characters_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
        RETURN.
      WHEN OTHERS.
        message = |{ text }: only TRANSLATE ... TO UPPER CASE, TO LOWER CASE and USING are compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 2.
    statement-variable = target( EXPORTING dump = dump statement = node node = child
                                 CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    statement-variable = character_view( EXPORTING id = statement-variable CHANGING ir = ir ).
    READ TABLE ir-sources INTO target_source INDEX statement-variable.
    CASE target_source-type.
      WHEN `c` OR `n` OR `d` OR `t` OR `string`.
      WHEN OTHERS.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |TRANSLATE { text }: only a target of type c, n, d, t or string is compiled|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD characters_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA keyword TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA id TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA byte TYPE abap_bool.
    DATA kinds TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the words and the operands in the order written, so that the subfields are checked in that order
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `CONDENSE` OR `SHIFT` OR `OVERLAY` OR `TRANSLATE`.
            keyword = word.
          WHEN `GAPS`.
            statement-options = statement-options && ` no_gaps `.
          WHEN `RIGHT`.
            statement-options = statement-options && ` right `.
          WHEN `CIRCULAR`.
            statement-options = statement-options && ` circular `.
          WHEN `BYTE`.
            statement-options = statement-options && ` byte `.
            byte = abap_true.
          WHEN `BY`.
            statement-options = statement-options && ` by `.
          WHEN `UP`.
            statement-options = statement-options && ` up_to `.
          WHEN `DELETING`.
            statement-options = statement-options && ` deleting `.
        ENDCASE.
        previous = word.
        CONTINUE.
      ENDIF.
      IF statement-variable = 0.
        statement-variable = target( EXPORTING dump = dump statement = node node = child
                                     CHANGING ir = ir context = context ).
        id = statement-variable.
      ELSE.
        IF previous = `BY` AND is_arithmetic( dump = dump node = child ) = abap_true.
          " the places of SHIFT: a numeric expression position of type i
          id = int_calculation( EXPORTING dump = dump statement = node node = child CHANGING ir = ir context = context ).
        ELSE.
          id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand` CHANGING ir = ir context = context ).
        ENDIF.
        IF previous = `ONLY`.
          statement-target = id.
        ELSE.
          statement-value = id.
        ENDIF.
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
    ENDLOOP.
    CASE keyword.
      WHEN `CONDENSE`.
        statement-kind = `condense`.
      WHEN `TRANSLATE`.
        statement-kind = `translate_using`.
      WHEN `OVERLAY`.
        statement-kind = `overlay`.
      WHEN OTHERS.
        statement-kind = `shift`.
        IF find( val = statement-options sub = ` by ` ) = -1 AND find( val = statement-options sub = ` up_to ` ) = -1
            AND find( val = statement-options sub = ` deleting ` ) = -1.
          statement-options = statement-options && ` by `.
        ENDIF.
    ENDCASE.
    " the data object, then the other operands: character-like, byte-like in byte mode, the places elementary
    kinds = ` c n d t string `.
    IF byte = abap_true.
      kinds = ` x xstring `.
    ELSE.
      statement-variable = character_view( EXPORTING id = statement-variable CHANGING ir = ir ).
      " not the places of SHIFT, a numeric position
      IF statement-kind <> `shift` OR find( val = statement-options sub = ` by ` ) = -1.
        statement-value = character_view( EXPORTING id = statement-value CHANGING ir = ir ).
      ENDIF.
      statement-target = character_view( EXPORTING id = statement-target CHANGING ir = ir ).
    ENDIF.
    READ TABLE ir-sources INTO operand INDEX statement-variable.
    IF find( val = kinds sub = | { operand-type } | ) = -1.
      message = |{ text }: the data object of type { operand-type } is not compiled here|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF statement-value <> 0.
      READ TABLE ir-sources INTO operand INDEX statement-value.
      IF statement-kind = `shift` AND find( val = statement-options sub = ` by ` ) <> -1.
        CASE operand-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            message = |{ text }: a number of places that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
      ELSEIF find( val = kinds sub = | { operand-type } | ) = -1.
        message = |{ text }: an operand of type { operand-type } is not compiled here|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF statement-target <> 0.
      READ TABLE ir-sources INTO operand INDEX statement-target.
      IF find( val = kinds sub = | { operand-type } | ) = -1.
        message = |{ text }: an operand of type { operand-type } is not compiled here|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD joining_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA keyword TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA id TYPE i.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA link TYPE i.
    DATA after_into TYPE abap_bool.
    DATA kinds TYPE string.
    DATA views TYPE zabap2g_ir=>ty_ids.
    DATA lines_of TYPE abap_bool.
    DATA table TYPE i.
    DATA row_id TYPE i.
    DATA byte TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the words and the operands in the order written, so that the subfields are checked in that order
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `CONCATENATE` OR `SPLIT`.
            keyword = word.
          WHEN `INTO`.
            after_into = abap_true.
          WHEN `BYTE`.
            statement-options = statement-options && ` byte `.
          WHEN `BLANKS`.
            statement-options = statement-options && ` respecting `.
          WHEN `LINES`.
            lines_of = abap_true.
        ENDCASE.
        previous = word.
        CONTINUE.
      ENDIF.
      IF lines_of = abap_true AND after_into = abap_false AND previous = `OF`.
        " the table of CONCATENATE LINES OF
        table = table_operand( EXPORTING dump = dump statement = node node = child CHANGING ir = ir context = context ).
        id = table.
      ELSEIF keyword = `CONCATENATE` AND after_into = abap_true AND previous = `INTO`.
        statement-variable = result_target( EXPORTING dump = dump statement = node node = child list = list
                                            CHANGING ir = ir context = context ).
        id = statement-variable.
      ELSEIF keyword = `SPLIT` AND after_into = abap_true.
        id = result_target( EXPORTING dump = dump statement = node node = child list = list
                            CHANGING ir = ir context = context ).
        APPEND id TO ids.
      ELSE.
        id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand` CHANGING ir = ir context = context ).
        IF keyword = `SPLIT`.
          id = kept_template( EXPORTING dump = dump node = child id = id CHANGING ir = ir ).
        ENDIF.
        IF keyword = `SPLIT` AND previous = `AT`.
          statement-target = id.
        ELSEIF keyword = `SPLIT` OR previous = `BY`.
          statement-value = id.
        ELSE.
          APPEND id TO ids.
        ENDIF.
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
    ENDLOOP.
    IF keyword = `CONCATENATE`.
      statement-kind = `concatenate`.
    ELSE.
      statement-kind = `split`.
    ENDIF.
    IF find( val = statement-options sub = ` byte ` ) <> -1.
      byte = abap_true.
    ENDIF.
    " CONCATENATE LINES OF: the table and its row instead of the operands
    IF lines_of = abap_true.
      IF lines( ids ) > 0.
        message = |{ text }: operands beside LINES OF are not compiled|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      row_id = text_row( EXPORTING dump = dump statement = node table = table byte = byte split = abap_false
                         CHANGING ir = ir context = context ).
      IF row_id = 0.
        RETURN.
      ENDIF.
      zabap2g_ir=>append_argument( EXPORTING source = table CHANGING ir = ir first = link ).
      zabap2g_ir=>append_argument( EXPORTING source = row_id CHANGING ir = ir first = link ).
    ENDIF.
    " every operand character-like, byte-like in byte mode
    kinds = ` c n d t string `.
    IF byte = abap_true.
      kinds = ` x xstring `.
    ELSE.
      LOOP AT ids INTO id.
        id = character_view( EXPORTING id = id CHANGING ir = ir ).
        APPEND id TO views.
      ENDLOOP.
      ids = views.
      statement-variable = character_view( EXPORTING id = statement-variable CHANGING ir = ir ).
      statement-value = character_view( EXPORTING id = statement-value CHANGING ir = ir ).
      statement-target = character_view( EXPORTING id = statement-target CHANGING ir = ir ).
    ENDIF.
    LOOP AT ids INTO id.
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link ).
    ENDLOOP.
    APPEND statement-variable TO ids.
    APPEND statement-value TO ids.
    APPEND statement-target TO ids.
    LOOP AT ids INTO id.
      IF id = 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO operand INDEX id.
      IF find( val = kinds sub = | { operand-type } | ) = -1.
        message = |{ text }: an operand of type { operand-type } is not compiled here|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDLOOP.
    statement-arguments = link.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD whole_operand.
    DATA inner TYPE i.
    DATA chain TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.

    IF is_value( dump = dump node = node ) = abap_true.
      id = whole_value( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    id = -1.
    IF is_data_object_function( dump = dump node = node ) = abap_false.
      inner = unparenthesized( dump = dump node = node ).
      children = zabap2g_cst=>children( dump = dump node = inner ).
      IF lines( children ) = 1.
        chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      ENDIF.
      IF chain <> 0.
        id = field_chain( EXPORTING dump = dump statement = statement chain = chain whole = abap_true
                          CHANGING ir = ir context = context ).
      ENDIF.
    ENDIF.
    IF id = -1.
      id = source( EXPORTING dump = dump statement = statement node = node what = what
                   CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD character_view.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.

    result = id.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO operand INDEX id.
    IF operand-type <> `structure` OR zabap2g_ir=>is_flat( ir = ir structure = operand-structure ) = abap_false.
      RETURN.
    ENDIF.
    leaves = zabap2g_ir=>leaves( ir = ir structure = operand-structure ).
    LOOP AT leaves INTO leaf.
      IF leaf-class <> `char`.
        RETURN.
      ENDIF.
    ENDLOOP.
    view-kind = `structure_text`.
    view-type = `c`.
    view-length = zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
    view-base = id.
    result = zabap2g_ir=>add_source( EXPORTING source = view CHANGING ir = ir ).
  ENDMETHOD.

  METHOD kept_template.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA wrapper TYPE zabap2g_ir=>ty_source.
    DATA inner TYPE i.
    DATA link_part TYPE i.

    result = id.
    inner = unparenthesized( dump = dump node = node ).
    IF id <> 0 AND zabap2g_cst=>direct_child( dump = dump node = inner level = `expression`
                                              kind = `StringTemplate` ) <> 0.
      READ TABLE ir-sources INTO operand INDEX id.
      IF operand-kind <> `template` AND operand-kind <> `literal`.
        wrapper-kind = `template`.
        wrapper-type = `string`.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link_part ).
        wrapper-arguments = link_part.
        result = zabap2g_ir=>add_source( EXPORTING source = wrapper CHANGING ir = ir ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD search_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA before TYPE string.
    DATA keyword TYPE string.
    DATA role TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA id TYPE i.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_argument.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA calculation TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA section TYPE abap_bool.
    DATA has_sub TYPE abap_bool.
    DATA kinds TYPE string.
    DATA in_table TYPE abap_bool.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA row_id TYPE i.
    DATA results_id TYPE i.
    DATA replace TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the words and the operands in the order written, so that the operands are evaluated in that order
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `FIND` OR `REPLACE`.
            keyword = word.
          WHEN `ALL`.
            statement-options = statement-options && ` all `.
          WHEN `SECTION`.
            section = abap_true.
            statement-options = statement-options && ` section `.
          WHEN `BYTE`.
            statement-options = statement-options && ` byte `.
          WHEN `IGNORING`.
            statement-options = statement-options && ` ignoring `.
          WHEN `TABLE` OR `LINE` OR `RESULTS` OR `FROM` OR `TO`.
            IF word = `TABLE`.
              in_table = abap_true.
              statement-options = statement-options && ` table `.
            ENDIF.
          WHEN `INTO` OR `SUBMATCHES` OR `OCCURENCE` OR `OCCURENCES`.
            message = |{ text }: { keyword } with { word } is not compiled yet|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
        before = previous.
        previous = word.
        CONTINUE.
      ENDIF.
      IF row-level = `expression` AND row-kind = `FindType`.
        word = upper_text( dump = dump node = child ).
        IF word = `REGEX` OR word = `PCRE`.
          message = |{ text }: { keyword } with { word } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        CONTINUE.
      ENDIF.
      " the role of the operand, by the words before it
      CLEAR role.
      CASE previous.
        WHEN `FIND` OR `REPLACE` OR `OCCURRENCE` OR `OCCURRENCES`.
          role = `sub`.
        WHEN `OF`.
          IF section = abap_true.
            role = `object`.
          ELSE.
            role = `sub`.
          ENDIF.
        WHEN `IN` OR `TABLE`.
          role = `object`.
        WHEN `WITH`.
          role = `with`.
        WHEN `FROM`.
          role = `from`.
        WHEN `TO`.
          role = `to`.
        WHEN `RESULTS`.
          role = `results`.
        WHEN `COUNT` OR `OFFSET` OR `LENGTH` OR `LINE`.
          IF before = `MATCH` OR before = `REPLACEMENT`.
            role = to_lower( previous ).
          ELSEIF previous = `OFFSET` AND before = `FROM`.
            role = `from_off`.
          ELSEIF previous = `OFFSET` AND before = `TO`.
            role = `to_off`.
          ELSEIF section = abap_true AND previous = `OFFSET`.
            role = `off`.
          ELSEIF section = abap_true AND previous = `LENGTH`.
            role = `len`.
          ENDIF.
      ENDCASE.
      IF role IS INITIAL.
        message = |{ text }: { keyword } with { previous } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF role = `sub`.
        has_sub = abap_true.
      ENDIF.
      IF role = `count` OR role = `offset` OR role = `length` OR role = `line`.
        id = result_target( EXPORTING dump = dump statement = node node = child list = list
                            CHANGING ir = ir context = context ).
      ELSEIF role = `results`.
        " a structure or a table of the type the statement gives it, declared inline with the type of the dump
        id = work_target( EXPORTING dump = dump statement = node node = child list = list
                          CHANGING ir = ir context = context ).
        results_id = id.
      ELSEIF role = `object` AND in_table = abap_true.
        id = table_operand( EXPORTING dump = dump statement = node node = child CHANGING ir = ir context = context ).
      ELSEIF role = `object` AND keyword = `REPLACE`.
        id = target( EXPORTING dump = dump statement = node node = child CHANGING ir = ir context = context ).
      ELSEIF ( role = `off` OR role = `len` OR role = `from` OR role = `from_off` OR role = `to` OR role = `to_off` )
          AND is_arithmetic( dump = dump node = child ) = abap_true.
        " a numeric expression position: calculated with the i the value is converted to
        CLEAR calculation.
        calculation-expression = arithmetic( EXPORTING dump = dump statement = node node = child
                                             CHANGING ir = ir context = context ).
        id = 0.
        IF calculation-expression <> 0.
          calculation-kind = `calculation`.
          calculation-type = `i`.
          id = zabap2g_ir=>add_source( EXPORTING source = calculation CHANGING ir = ir ).
        ENDIF.
      ELSE.
        id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand` CHANGING ir = ir context = context ).
        id = kept_template( EXPORTING dump = dump node = child id = id CHANGING ir = ir ).
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
      IF role = `object`.
        statement-variable = id.
      ENDIF.
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = role.
      MODIFY ir-arguments FROM entry INDEX last.
    ENDLOOP.
    IF keyword = `FIND`.
      statement-kind = `find`.
    ELSEIF has_sub = abap_true.
      statement-kind = `replace`.
    ELSE.
      statement-kind = `replace_section`.
    ENDIF.
    IF statement-variable = 0 OR ( keyword = `FIND` AND has_sub = abap_false ).
      message = |{ text }: only FIND and REPLACE with a substring and REPLACE SECTION are compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " the texts character-like, byte-like in byte mode; the numbers and the results elementary
    kinds = ` c n d t string `.
    IF find( val = statement-options sub = ` byte ` ) <> -1.
      kinds = ` x xstring `.
    ENDIF.
    statement-arguments = link.
    WHILE link <> 0.
      READ TABLE ir-arguments INTO entry INDEX link.
      IF ( entry-kind = `sub` OR entry-kind = `with` OR ( entry-kind = `object` AND in_table = abap_false )
          OR entry-kind = `from` OR entry-kind = `from_off` OR entry-kind = `to` OR entry-kind = `to_off` )
          AND kinds = ` c n d t string `.
        id = character_view( EXPORTING id = entry-source CHANGING ir = ir ).
        IF id <> entry-source.
          IF entry-source = statement-variable.
            statement-variable = id.
          ENDIF.
          entry-source = id.
          MODIFY ir-arguments FROM entry INDEX link.
        ENDIF.
      ENDIF.
      READ TABLE ir-sources INTO operand INDEX entry-source.
      IF entry-kind = `results` OR ( entry-kind = `object` AND in_table = abap_true ).
        " the table and RESULTS are checked below
      ELSEIF entry-kind = `sub` OR entry-kind = `with` OR entry-kind = `object`.
        IF find( val = kinds sub = | { operand-type } | ) = -1.
          message = |{ text }: an operand of type { operand-type } is not compiled here|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ELSE.
        CASE operand-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            message = |{ text }: an operand that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
      ENDIF.
      link = entry-next.
    ENDWHILE.
    IF in_table = abap_true.
      " the row of the table, which the emitter binds to each row: a standard table without secondary keys
      READ TABLE ir-sources INTO table_source INDEX statement-variable.
      READ TABLE ir-tables INTO table_row INDEX table_source-table.
      IF table_row-kind <> `standard` OR table_row-secondary IS NOT INITIAL.
        message = |{ text }: { keyword } ... IN TABLE takes a standard table without secondary keys|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF kinds = ` x xstring `.
        row_id = text_row( EXPORTING dump = dump statement = node table = statement-variable byte = abap_true
                                     split = abap_false
                           CHANGING ir = ir context = context ).
      ELSE.
        row_id = text_row( EXPORTING dump = dump statement = node table = statement-variable byte = abap_false
                                     split = abap_false
                           CHANGING ir = ir context = context ).
      ENDIF.
      IF row_id = 0.
        RETURN.
      ENDIF.
      link = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = row_id CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = `row`.
      MODIFY ir-arguments FROM entry INDEX last.
    ENDIF.
    IF results_id <> 0.
      IF keyword = `REPLACE`.
        replace = abap_true.
      ENDIF.
      IF results_arguments( EXPORTING id = results_id first = statement-arguments replace = replace
                            CHANGING ir = ir ) = abap_false.
        message = |{ text }: RESULTS into other than a structure or a table of the type of MATCH_RESULT or REPL_RESULT |
          && |is not compiled|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD results_arguments.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA entry TYPE zabap2g_ir=>ty_argument.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA names TYPE STANDARD TABLE OF string WITH EMPTY KEY.
    DATA name TYPE string.
    DATA prefix TYPE string.
    DATA base TYPE i.
    DATA structure TYPE i.
    DATA position TYPE i.
    DATA comp_id TYPE i.
    DATA link TYPE i.
    DATA last TYPE i.

    ok = abap_false.
    READ TABLE ir-sources INTO target INDEX id.
    IF target-type = `structure`.
      base = id.
      structure = target-structure.
      prefix = `res_`.
    ELSEIF target-type = `table`.
      READ TABLE ir-tables INTO table_row INDEX target-table.
      IF table_row-row_type <> `structure`.
        RETURN.
      ENDIF.
      row_source-kind = `variable`.
      row_source-type = table_row-row_type.
      row_source-structure = table_row-row_structure.
      row_source-name = |%rows{ lines( ir-sources ) }|.
      base = zabap2g_ir=>add_source( EXPORTING source = row_source CHANGING ir = ir ).
      structure = table_row-row_structure.
      prefix = `row_`.
      link = first.
      zabap2g_ir=>append_argument( EXPORTING source = base CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = `res_row`.
      MODIFY ir-arguments FROM entry INDEX last.
    ELSE.
      RETURN.
    ENDIF.
    " LINE, OFFSET, LENGTH and SUBMATCHES, in this order (MATCH_RESULT); REPL_RESULT has no SUBMATCHES
    APPEND `line` TO names.
    APPEND `offset` TO names.
    APPEND `length` TO names.
    IF replace = abap_false.
      APPEND `sub` TO names.
    ENDIF.
    LOOP AT names INTO name.
      position = sy-tabix.
      component = component_at( ir = ir structure = structure position = position ).
      IF position < 4 AND component-type <> `i`.
        RETURN.
      ENDIF.
      IF position = 4 AND component-type <> `table`.
        RETURN.
      ENDIF.
      IF position = 4 AND prefix = `row_`.
        " a new row has no submatches
        CONTINUE.
      ENDIF.
      comp_id = component_source( EXPORTING base = base component = component position = position CHANGING ir = ir ).
      link = first.
      zabap2g_ir=>append_argument( EXPORTING source = comp_id CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = prefix && name.
      MODIFY ir-arguments FROM entry INDEX last.
    ENDLOOP.
    ok = abap_true.
  ENDMETHOD.

  METHOD bit_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA previous TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA id TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA byte_string TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-kind = `SetBit`.
      statement-kind = `set_bit`.
    ELSE.
      statement-kind = `get_bit`.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the operands in the order written: pos, then byte_string and val
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        previous = to_upper( word ).
        CONTINUE.
      ENDIF.
      IF row-kind = `Target`.
        id = result_target( EXPORTING dump = dump statement = node node = child list = list
                            CHANGING ir = ir context = context ).
      ELSEIF previous <> `OF` AND is_arithmetic( dump = dump node = child ) = abap_true.
        " pos and the val of SET BIT: numeric expression positions of type i
        id = int_calculation( EXPORTING dump = dump statement = node node = child CHANGING ir = ir context = context ).
      ELSE.
        id = source( EXPORTING dump = dump statement = node node = child what = `operand`
                     CHANGING ir = ir context = context ).
      ENDIF.
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO operand INDEX id.
      CASE previous.
        WHEN `BIT`.
          statement-value = id.
        WHEN `OF`.
          byte_string = id.
        WHEN OTHERS.
          statement-target = id.
      ENDCASE.
      " byte_string is byte-like, the others elementary; each a data object
      IF previous = `OF`.
        IF operand-type <> `x` AND operand-type <> `xstring`.
          message = |{ text }: a byte string of type { operand-type } is not compiled here|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ELSE.
        CASE operand-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            message = |{ text }: an operand that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
      ENDIF.
      CASE operand-kind.
        WHEN `literal` OR `variable` OR `component` OR `attribute` OR `system_field` OR `substring`
            OR `calculation` OR `string_function`.
        WHEN OTHERS.
          message = |{ text }: an operand that is not a data object, a calculation or a function is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
      ENDCASE.
    ENDLOOP.
    " variable: the data object the statement changes, byte_string of SET BIT or val of GET BIT
    IF statement-kind = `set_bit`.
      statement-variable = byte_string.
    ELSE.
      statement-variable = statement-target.
      statement-target = byte_string.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD describe_table_statement.
    DATA table_node TYPE i.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA size TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA names TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA addition TYPE string.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA expression TYPE zabap2g_ir=>ty_expression.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA describe TYPE zabap2g_ir=>ty_statement.
    DATA moves TYPE STANDARD TABLE OF zabap2g_ir=>ty_statement WITH EMPTY KEY.
    DATA failed TYPE abap_bool.

    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 3.
    table_node = child.
    describe-kind = `describe_table`.
    " the table is a FieldSub: a name, or names joined by dashes
    READ TABLE dump-nodes INTO row INDEX child.
    word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
    IF is_simple_name( word ) = abap_true.
      describe-variable = variable_of( EXPORTING dump = dump statement = node token = row-first whole = abap_true
                                       CHANGING ir = ir context = context ).
    ELSE.
      names = zabap2g_cst=>children( dump = dump node = child ).
      describe-variable = designator( EXPORTING dump = dump statement = node children = names
                                                field_kind = `SourceField` whole = abap_true
                                      CHANGING ir = ir context = context ).
      IF describe-variable = -1.
        describe-variable = 0.
        word = |{ word }: only a table variable is compiled as the table of DESCRIBE TABLE yet|.
        not_compiled( EXPORTING dump = dump node = node message = word CHANGING context = context ).
      ENDIF.
    ENDIF.
    IF describe-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX describe-variable.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    LOOP AT children INTO child FROM 4.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        addition = to_upper( word ).
        CONTINUE.
      ENDIF.
      CLEAR statement.
      statement-variable = target( EXPORTING dump = dump statement = node node = child
                                   CHANGING ir = ir context = context ).
      IF statement-variable = 0.
        failed = abap_true.
        CONTINUE.
      ENDIF.
      CLEAR literal.
      literal-kind = `literal`.
      CASE addition.
        WHEN `KIND`.
          statement-kind = `move`.
          literal-type = `c`.
          literal-length = 1.
          CASE table-kind.
            WHEN `sorted`.
              literal-value = `S`.
            WHEN `hashed`.
              literal-value = `H`.
            WHEN OTHERS.
              literal-value = `T`.
          ENDCASE.
          statement-value = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
        WHEN `OCCURS`.
          statement-kind = `move`.
          literal-type = `i`.
          READ TABLE dump-nodes INTO row INDEX table_node.
          READ TABLE dump-tokens INTO token INDEX row-first.
          READ TABLE dump-definitions INTO definition INDEX token-definition.
          size = 0.
          IF definition-token <> 0.
            size = initial_size( dump = dump token = definition-token ).
          ENDIF.
          literal-value = |{ size }|.
          statement-value = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
        WHEN OTHERS.
          statement-kind = `calculate`.
          CLEAR expression.
          expression-kind = `lines`.
          expression-source = describe-variable.
          statement-expression = zabap2g_ir=>add_expression( EXPORTING expression = expression CHANGING ir = ir ).
      ENDCASE.
      APPEND statement TO moves.
    ENDLOOP.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    LOOP AT moves INTO statement.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    ENDLOOP.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = describe CHANGING ir = ir ).
  ENDMETHOD.

  METHOD initial_size.
    DATA declaring TYPE zabap2g_dump=>ty_token.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA previous TYPE zabap2g_dump=>ty_token.
    DATA word TYPE string.
    DATA last TYPE string.
    DATA name TYPE string.
    DATA index TYPE i.
    DATA start TYPE i.
    DATA depth TYPE i.
    DATA found TYPE abap_bool.

    size = 0.
    start = token.
    WHILE depth < 10.
      depth = depth + 1.
      READ TABLE dump-tokens INTO declaring INDEX start.
      name = ``.
      last = ``.
      index = start.
      DO.
        index = index + 1.
        READ TABLE dump-tokens INTO row INDEX index.
        IF sy-subrc <> 0 OR row-file <> declaring-file OR row-text = `.` OR row-text = `,`.
          EXIT.
        ENDIF.
        word = to_upper( row-text ).
        IF last = `SIZE`.
          size = row-text.
          RETURN.
        ENDIF.
        IF last = `TYPE` AND word <> `STANDARD` AND word <> `SORTED` AND word <> `HASHED` AND word <> `TABLE`
            AND word <> `REF` AND word <> `LINE` AND word <> `RANGE`.
          name = word.
        ENDIF.
        last = word.
      ENDDO.
      IF name IS INITIAL.
        RETURN.
      ENDIF.
      " the TYPES declaration of the type named: its name right behind TYPES, TYPES: or a comma of a chain
      found = abap_false.
      index = 0.
      LOOP AT dump-tokens INTO row.
        index = index + 1.
        IF row-file = declaring-file AND index > 1.
          word = to_upper( row-text ).
          IF word = name.
            start = index - 1.
            READ TABLE dump-tokens INTO previous INDEX start.
            last = to_upper( previous-text ).
            IF last = `TYPES` OR last = `TYPES:` OR last = `:` OR last = `,`.
              found = abap_true.
              EXIT.
            ENDIF.
          ENDIF.
        ENDIF.
      ENDLOOP.
      IF found = abap_false.
        RETURN.
      ENDIF.
      start = index.
    ENDWHILE.
  ENDMETHOD.

  METHOD describe_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA addition TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA id TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_argument.
    DATA whole TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    statement-kind = `describe`.
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 2.
    word = upper_text( dump = dump node = child ).
    IF word = `TABLE`.
      describe_table_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " the words of the statement: DESCRIBE FIELD, then the additions, each with its target
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `DESCRIBE` OR `IN` OR `MODE` OR `.`.
          WHEN `FIELD`.
            addition = `field`.
          WHEN `TYPE`.
            addition = `type`.
          WHEN `COMPONENTS`.
            addition = `components`.
          WHEN `LENGTH`.
            addition = `length`.
          WHEN `DECIMALS`.
            addition = `decimals`.
          WHEN `BYTE`.
            statement-options = ` byte `.
          WHEN `CHARACTER`.
            statement-options = ` character `.
          WHEN OTHERS.
            message = |{ text }: only DESCRIBE FIELD with TYPE, COMPONENTS, LENGTH and DECIMALS is compiled yet|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
        CONTINUE.
      ENDIF.
      IF addition = `field`.
        operand = described_system_field( dump = dump node = child ).
        IF operand-kind IS NOT INITIAL.
          id = zabap2g_ir=>add_source( EXPORTING source = operand CHANGING ir = ir ).
        ELSE.
          id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand`
                              CHANGING ir = ir context = context ).
        ENDIF.
        IF id = 0.
          RETURN.
        ENDIF.
        statement-value = id.
        READ TABLE ir-sources INTO operand INDEX id.
        CASE operand-kind.
          WHEN `literal` OR `variable` OR `component` OR `attribute` OR `system_field` OR `substring` OR `group`.
          WHEN `structure_text`.
            " a subfield of a structure that is all of its first fragment, a c of its length
          WHEN OTHERS.
            message = |{ text }: an operand that is not a data object is not compiled yet|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
        " a structure, a table and a data reference are described as a whole,
        " their results fixed when the program is built
        IF operand-type = `structure` OR operand-type = `table` OR operand-type = `dref`.
          whole = abap_true.
        ENDIF.
      ELSE.
        id = result_target( EXPORTING dump = dump statement = node node = child list = list
                            CHANGING ir = ir context = context ).
        IF id = 0.
          RETURN.
        ENDIF.
        READ TABLE ir-sources INTO operand INDEX id.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link ).
        last = lines( ir-arguments ).
        READ TABLE ir-arguments INTO entry INDEX last.
        entry-kind = addition.
        MODIFY ir-arguments FROM entry INDEX last.
      ENDIF.
      " every target elementary
      IF addition <> `field` OR whole = abap_false.
        CASE operand-type.
          WHEN `structure` OR `table` OR `dref` OR `ref` OR ``.
            message = |{ text }: an operand that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
      ENDIF.
    ENDLOOP.
    " only a flat character-like structure has a length in characters;
    " of any other structure, a table or a reference IN CHARACTER MODE is a syntax error
    IF whole = abap_true AND statement-options = ` character `.
      id = character_view( EXPORTING id = statement-value CHANGING ir = ir ).
      IF id = statement-value.
        message = |{ text }: IN CHARACTER MODE of a data object that is not flat and character-like is a syntax error|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    statement-arguments = link.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD described_system_field.
    DATA text TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = to_upper( text ).
    CASE text.
      WHEN `SY-TABIX`.
        field-type = `i`.
      WHEN `SY-DATUM`.
        field-type = `d`.
      WHEN `SY-UZEIT`.
        field-type = `t`.
      WHEN `SY-LANGU`.
        field-type = `c`.
        field-length = 1.
      WHEN `SY-MANDT`.
        field-type = `c`.
        field-length = 3.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    field-kind = `system_field`.
    field-name = to_lower( text+3 ).
  ENDMETHOD.

  METHOD dataset_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA form TYPE string.
    DATA name TYPE i.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    form = shape( dump = dump node = node ).
    " the position of the name among the children, and that of the text or the target
    CASE form.
      WHEN `OPEN DATASET _ FOR INPUT IN TEXT MODE ENCODING UTF - 8 WITH UNIX LINEFEED .`.
        statement-kind = `open_dataset`.
        name = 3.
      WHEN `OPEN DATASET _ FOR OUTPUT IN TEXT MODE ENCODING UTF - 8 WITH UNIX LINEFEED .`.
        statement-kind = `open_dataset`.
        statement-new_line = abap_true.
        name = 3.
      WHEN `READ DATASET _ INTO _ .`.
        statement-kind = `read_dataset`.
        name = 3.
      WHEN `TRANSFER _ TO _ .`.
        statement-kind = `transfer`.
        statement-new_line = abap_true.
        name = 4.
      WHEN `TRANSFER _ TO _ NO END OF LINE .`.
        statement-kind = `transfer`.
        name = 4.
      WHEN `CLOSE DATASET _ .`.
        statement-kind = `close_dataset`.
        name = 3.
      WHEN OTHERS.
        message = |{ text }: only OPEN DATASET name FOR INPUT or FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX |
          && |LINEFEED, READ DATASET name INTO s, TRANSFER s TO name [NO END OF LINE] and CLOSE DATASET name are |
          && |compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    READ TABLE children INTO child INDEX name.
    statement-value = string_operand( EXPORTING dump = dump statement = node node = child
                                      CHANGING ir = ir context = context ).
    IF statement-kind = `transfer`.
      READ TABLE children INTO child INDEX 2.
      statement-target = string_operand( EXPORTING dump = dump statement = node node = child
                                         CHANGING ir = ir context = context ).
      IF statement-target = 0.
        RETURN.
      ENDIF.
    ELSEIF statement-kind = `read_dataset`.
      READ TABLE children INTO child INDEX 5.
      statement-variable = target( EXPORTING dump = dump statement = node node = child
                                   CHANGING ir = ir context = context ).
      IF statement-variable = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value INDEX statement-variable.
      IF value-kind <> `variable` OR value-type <> `string`.
        statement-variable = 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        message = |{ text }: only a variable of type string is compiled as the target of READ DATASET yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF statement-value = 0.
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD split_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA form TYPE string.
    DATA inline_node TYPE i.
    DATA row_id TYPE i.
    DATA id TYPE i.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA kinds TYPE string VALUE ` c n d t string `.
    DATA byte TYPE abap_bool.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA link TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    form = shape( dump = dump node = node ).
    IF find( val = form sub = ` INTO TABLE ` ) = -1.
      joining_statement( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    CASE form.
      WHEN `SPLIT _ AT _ INTO TABLE _ .` OR `SPLIT _ AT _ INTO TABLE _ IN CHARACTER MODE .`.
      WHEN `SPLIT _ AT _ INTO TABLE _ IN BYTE MODE .`.
        byte = abap_true.
        kinds = ` x xstring `.
      WHEN OTHERS.
        message = |{ text }: only SPLIT dobj AT sep INTO TABLE itab, in character or in byte mode, is compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    statement-kind = `split`.
    statement-options = ` table `.
    IF byte = abap_true.
      statement-options = ` table byte `.
    ENDIF.
    " the text and the separator in the order written, then the table
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 2.
    id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand`
                        CHANGING ir = ir context = context ).
    statement-value = kept_template( EXPORTING dump = dump node = child id = id CHANGING ir = ir ).
    READ TABLE children INTO child INDEX 4.
    id = whole_operand( EXPORTING dump = dump statement = node node = child what = `operand`
                        CHANGING ir = ir context = context ).
    statement-target = kept_template( EXPORTING dump = dump node = child id = id CHANGING ir = ir ).
    READ TABLE children INTO child INDEX 7.
    inline_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `InlineData` ).
    IF inline_node <> 0.
      statement-variable = inline_variable( EXPORTING dump = dump statement = node node = inline_node list = list
                                            CHANGING ir = ir context = context ).
      READ TABLE ir-sources INTO operand INDEX statement-variable.
      IF statement-variable <> 0 AND operand-type <> `table`.
        statement-variable = 0.
        message = |{ text }: the inline declaration is not a table|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      ENDIF.
    ELSE.
      statement-variable = table_operand( EXPORTING dump = dump statement = node node = child
                                          CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-value = 0 OR statement-target = 0 OR statement-variable = 0.
      RETURN.
    ENDIF.
    row_id = text_row( EXPORTING dump = dump statement = node table = statement-variable byte = byte split = abap_true
                       CHANGING ir = ir context = context ).
    IF row_id = 0.
      RETURN.
    ENDIF.
    IF byte = abap_false.
      statement-value = character_view( EXPORTING id = statement-value CHANGING ir = ir ).
      statement-target = character_view( EXPORTING id = statement-target CHANGING ir = ir ).
    ENDIF.
    APPEND statement-value TO ids.
    APPEND statement-target TO ids.
    LOOP AT ids INTO id.
      READ TABLE ir-sources INTO operand INDEX id.
      IF find( val = kinds sub = | { operand-type } | ) = -1.
        message = |{ text }: an operand of type { operand-type } is not compiled here|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDLOOP.
    zabap2g_ir=>append_argument( EXPORTING source = row_id CHANGING ir = ir first = link ).
    statement-arguments = link.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD concat_lines.
    DATA chain TYPE i.
    DATA calls TYPE zabap2g_ir=>ty_ids.
    DATA call TYPE i.
    DATA name_node TYPE i.
    DATA param TYPE i.
    DATA argument TYPE i.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA table TYPE i.
    DATA row_id TYPE i.
    DATA separator TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA joined TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA concat TYPE zabap2g_ir=>ty_statement.
    DATA move TYPE zabap2g_ir=>ty_statement.
    DATA link TYPE i.

    called = abap_false.
    chain = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `MethodCallChain` ).
    IF chain = 0.
      RETURN.
    ENDIF.
    calls = chain_parts( dump = dump chain = chain ).
    IF lines( calls ) <> 1.
      RETURN.
    ENDIF.
    READ TABLE calls INTO call INDEX 1.
    name_node = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodName` ).
    IF name_node = 0.
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
    name = to_lower( name ).
    IF name <> `concat_lines_of`.
      RETURN.
    ENDIF.
    READ TABLE context-methods WITH TABLE KEY name = name TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    called = abap_true.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    param = zabap2g_cst=>first_expression( dump = dump node = call kind = `MethodCallParam` ).
    " the table by name or as the one argument
    argument = function_argument( dump = dump param = param name = `table` ).
    IF argument = 0.
      argument = function_argument( dump = dump param = param name = `val` ).
    ENDIF.
    IF argument = 0.
      message = |{ text }: concat_lines_of( ) without a table|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    table = table_operand( EXPORTING dump = dump statement = statement node = argument
                           CHANGING ir = ir context = context ).
    argument = function_argument( dump = dump param = param name = `sep` ).
    IF argument <> 0.
      separator = source( EXPORTING dump = dump statement = statement node = argument what = `operand`
                          CHANGING ir = ir context = context ).
      IF separator = 0.
        RETURN.
      ENDIF.
      separator = character_view( EXPORTING id = separator CHANGING ir = ir ).
      READ TABLE ir-sources INTO operand INDEX separator.
      IF find( val = ` c n d t string ` sub = | { operand-type } | ) = -1.
        message = |{ text }: a separator of type { operand-type } is not compiled here|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF table = 0 OR target = 0.
      RETURN.
    ENDIF.
    row_id = text_row( EXPORTING dump = dump statement = statement table = table byte = abap_false split = abap_false
                       CHANGING ir = ir context = context ).
    IF row_id = 0.
      RETURN.
    ENDIF.
    " the rows joined into the target where it is a string, else into a string of its own, which is then moved into
    " the target: the table and sep are read before either is assigned
    READ TABLE ir-sources INTO operand INDEX target.
    IF operand-type = `string`
        AND ( operand-kind = `variable` OR operand-kind = `component` OR operand-kind = `attribute` ).
      concat-variable = target.
    ELSE.
      joined-kind = `variable`.
      joined-type = `string`.
      joined-name = |%joined{ lines( ir-sources ) }|.
      concat-variable = zabap2g_ir=>add_source( EXPORTING source = joined CHANGING ir = ir ).
      declaration-kind = `data`.
      declaration-variable = concat-variable.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
    ENDIF.
    concat-kind = `concat_lines`.
    zabap2g_ir=>append_argument( EXPORTING source = table CHANGING ir = ir first = link ).
    zabap2g_ir=>append_argument( EXPORTING source = row_id CHANGING ir = ir first = link ).
    IF separator <> 0.
      zabap2g_ir=>append_argument( EXPORTING source = separator CHANGING ir = ir first = link ).
    ENDIF.
    concat-arguments = link.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = concat CHANGING ir = ir ).
    IF concat-variable <> target.
      move-kind = `move`.
      move-variable = target.
      move-value = concat-variable.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = move CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD string_operand.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    id = source( EXPORTING dump = dump statement = statement node = node what = `operand`
                 CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    IF value-type <> `string`.
      id = 0.
      message = |{ text }: an operand of another type than string is not compiled here yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD template.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA embedded TYPE i.
    DATA formatting TYPE i.
    DATA calculation TYPE i.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA with_options TYPE zabap2g_ir=>ty_source.
    DATA part TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA pending TYPE string.
    DATA raw TYPE string.
    DATA text TYPE string.
    DATA failed TYPE abap_bool.

    id = 0.
    failed = abap_false.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `expression` AND row-kind = `StringTemplateSource`.
        inner = zabap2g_cst=>children( dump = dump node = child ).
        READ TABLE inner INTO embedded INDEX 1.
        IF is_calculated( dump = dump node = embedded ) = abap_true.
          part = calculated_part( EXPORTING dump = dump statement = statement node = embedded
                                  CHANGING ir = ir context = context ).
          IF part = 0.
            failed = abap_true.
            CONTINUE.
          ENDIF.
        ELSE.
          part = source( EXPORTING dump = dump statement = statement node = embedded what = `embedded expression`
                         CHANGING ir = ir context = context ).
          IF part = 0.
            failed = abap_true.
            CONTINUE.
          ENDIF.
          IF is_template_part( EXPORTING dump = dump statement = statement node = embedded part = part ir = ir
                               CHANGING context = context ) = abap_false.
            failed = abap_true.
            CONTINUE.
          ENDIF.
        ENDIF.
        formatting = zabap2g_cst=>direct_child( dump = dump node = child level = `expression`
                                                kind = `StringTemplateFormatting` ).
        IF formatting <> 0.
          calculation = 0.
          IF is_calculated( dump = dump node = embedded ) = abap_true.
            calculation = part.
          ENDIF.
          part = formatted( EXPORTING dump = dump statement = statement formatting = formatting part = part
                            CHANGING ir = ir context = context ).
          IF part = 0.
            failed = abap_true.
            CONTINUE.
          ENDIF.
          IF calculation <> 0.
            " the calculation itself takes the options, not the text of its value
            READ TABLE ir-sources INTO value INDEX calculation.
            READ TABLE ir-sources INTO with_options INDEX part.
            with_options-base = 0.
            with_options-expression = value-expression.
            MODIFY ir-sources FROM with_options INDEX part.
          ENDIF.
        ENDIF.
        add_part( EXPORTING part = part CHANGING ir = ir parts = parts pending = pending ).
      ELSE.
        raw = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        text = template_text( raw ).
        pending = pending && text.
      ENDIF.
    ENDLOOP.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    id = finish_template( EXPORTING parts = parts pending = pending CHANGING ir = ir ).
  ENDMETHOD.

  METHOD calculated_part.
    DATA embedded TYPE zabap2g_ir=>ty_source.

    id = 0.
    embedded-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                      CHANGING ir = ir context = context ).
    IF embedded-expression = 0.
      RETURN.
    ENDIF.
    embedded-kind = `embedded`.
    embedded-type = `string`.
    id = zabap2g_ir=>add_source( EXPORTING source = embedded CHANGING ir = ir ).
  ENDMETHOD.

  METHOD formatted.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA child TYPE i.
    DATA value_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA option TYPE string.
    DATA upper TYPE string.
    DATA keyword TYPE string.
    DATA number TYPE string.
    DATA value TYPE i.
    DATA setting TYPE zabap2g_ir=>ty_source.
    DATA embedded TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA what TYPE string.
    DATA failed TYPE abap_bool.

    id = 0.
    failed = abap_false.
    children = zabap2g_cst=>children( dump = dump node = formatting ).
    count = lines( children ).
    " option = value, one after the other
    index = 1.
    WHILE index + 2 <= count.
      READ TABLE children INTO child INDEX index.
      option = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      option = to_lower( option ).
      upper = to_upper( option ).
      index = index + 2.
      READ TABLE children INTO value_node INDEX index.
      index = index + 1.
      READ TABLE dump-nodes INTO row INDEX value_node.
      text = zabap2g_cst=>concat_tokens( dump = dump node = value_node ).
      what = |value of { upper }|.
      value = 0.
      IF row-level = `token`.
        keyword = to_upper( text ).
        number = keyword_number( option = option keyword = keyword ).
        IF number IS INITIAL.
          message = |{ upper } = { keyword }: the keyword is not compiled|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          failed = abap_true.
          CONTINUE.
        ENDIF.
        CLEAR setting.
        setting-kind = `literal`.
        setting-type = `i`.
        setting-value = number.
        value = zabap2g_ir=>add_source( EXPORTING source = setting CHANGING ir = ir ).
      ELSEIF row-level = `expression` AND row-kind = `Dynamic`.
        " ( dobj ): the data object between the parentheses
        inner = zabap2g_cst=>children( dump = dump node = value_node ).
        READ TABLE inner INTO child INDEX 2.
        READ TABLE dump-nodes INTO row INDEX child.
        IF lines( inner ) = 3.
          value = chain_operand( EXPORTING dump = dump statement = statement node = child
                                 CHANGING ir = ir context = context ).
        ELSEIF lines( inner ) = 4 AND row-kind = `Dash`.
          " (-n): a negative integer literal
          READ TABLE inner INTO child INDEX 3.
          number = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          number = `-` && number.
          setting = integer_literal( number ).
          value = zabap2g_ir=>add_source( EXPORTING source = setting CHANGING ir = ir ).
        ELSE.
          message = |{ what } { text }: only a data object in parentheses is compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        ENDIF.
      ELSEIF ( option = `width` OR option = `decimals` OR option = `exponent` )
          AND is_calculated( dump = dump node = value_node ) = abap_true.
        " a numeric expression position: calculated with the i the value is converted to
        CLEAR setting.
        setting-expression = arithmetic( EXPORTING dump = dump statement = statement node = value_node
                                         CHANGING ir = ir context = context ).
        IF setting-expression <> 0.
          setting-kind = `calculation`.
          setting-type = `i`.
          value = zabap2g_ir=>add_source( EXPORTING source = setting CHANGING ir = ir ).
        ENDIF.
      ELSE.
        value = source( EXPORTING dump = dump statement = statement node = value_node what = what
                        CHANGING ir = ir context = context ).
      ENDIF.
      IF value = 0.
        failed = abap_true.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO setting INDEX value.
      CASE setting-kind.
        WHEN `literal` OR `variable` OR `component` OR `attribute` OR `system_field` OR `calculation`
            OR `substring` OR `call` OR `conversion`.
        WHEN OTHERS.
          message = |{ what } { text }: only a keyword, a literal, a data object, a call, CONV or EXACT is compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          failed = abap_true.
          CONTINUE.
      ENDCASE.
      zabap2g_ir=>append_argument( EXPORTING source = value CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = option.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDWHILE.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    embedded-kind = `embedded`.
    embedded-type = `string`.
    embedded-base = part.
    embedded-arguments = link.
    id = zabap2g_ir=>add_source( EXPORTING source = embedded CHANGING ir = ir ).
  ENDMETHOD.

  METHOD keyword_number.
    number = ``.
    CASE option.
      WHEN `align`.
        CASE keyword.
          WHEN `LEFT`.
            number = `1`.
          WHEN `RIGHT`.
            number = `2`.
          WHEN `CENTER`.
            number = `3`.
        ENDCASE.
      WHEN `case`.
        CASE keyword.
          WHEN `RAW`.
            number = `0`.
          WHEN `UPPER`.
            number = `1`.
          WHEN `LOWER`.
            number = `2`.
        ENDCASE.
      WHEN `sign`.
        CASE keyword.
          WHEN `LEFT`.
            number = `1`.
          WHEN `LEFTPLUS`.
            number = `2`.
          WHEN `LEFTSPACE`.
            number = `3`.
          WHEN `RIGHT`.
            number = `4`.
          WHEN `RIGHTPLUS`.
            number = `5`.
          WHEN `RIGHTSPACE`.
            number = `6`.
        ENDCASE.
      WHEN `zero` OR `xsd`.
        CASE keyword.
          WHEN `YES`.
            IF option = `zero`.
              number = `0`.
            ELSE.
              number = `1`.
            ENDIF.
          WHEN `NO`.
            IF option = `zero`.
              number = `1`.
            ELSE.
              number = `0`.
            ENDIF.
        ENDCASE.
      WHEN `style`.
        CASE keyword.
          WHEN `SIMPLE`.
            number = `0`.
          WHEN `SIGN_AS_POSTFIX`.
            number = `1`.
          WHEN `SCALE_PRESERVING`.
            number = `2`.
          WHEN `SCIENTIFIC`.
            number = `3`.
          WHEN `SCIENTIFIC_WITH_LEADING_ZERO`.
            number = `4`.
          WHEN `SCALE_PRESERVING_SCIENTIFIC`.
            number = `5`.
          WHEN `ENGINEERING`.
            number = `6`.
        ENDCASE.
      WHEN `alpha`.
        CASE keyword.
          WHEN `RAW`.
            number = `0`.
          WHEN `OUT`.
            number = `1`.
          WHEN `IN`.
            number = `2`.
        ENDCASE.
      WHEN `number`.
        CASE keyword.
          WHEN `RAW`.
            number = `0`.
          WHEN `USER`.
            number = `1`.
          WHEN `ENVIRONMENT`.
            number = `2`.
        ENDCASE.
      WHEN `date`.
        CASE keyword.
          WHEN `RAW`.
            number = `0`.
          WHEN `USER`.
            number = `1`.
          WHEN `ISO`.
            number = `2`.
          WHEN `ENVIRONMENT`.
            number = `3`.
        ENDCASE.
      WHEN `time`.
        CASE keyword.
          WHEN `RAW`.
            number = `0`.
          WHEN `ISO`.
            number = `1`.
          WHEN `USER`.
            number = `2`.
          WHEN `ENVIRONMENT`.
            number = `3`.
        ENDCASE.
      WHEN `timestamp`.
        CASE keyword.
          WHEN `SPACE`.
            number = `1`.
          WHEN `USER`.
            number = `2`.
          WHEN `ISO`.
            number = `3`.
          WHEN `ENVIRONMENT`.
            number = `4`.
        ENDCASE.
    ENDCASE.
  ENDMETHOD.

  METHOD take_target_length.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO source INDEX value.
    IF source-kind <> `embedded` OR is_single_data_object( dump = dump node = node ) = abap_false.
      RETURN.
    ENDIF.
    CASE type.
      WHEN `c`.
        source-length = length.
      WHEN `d`.
        source-length = 8.
      WHEN `t`.
        source-length = 6.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    MODIFY ir-sources FROM source INDEX value.
  ENDMETHOD.

  METHOD is_single_data_object.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE i.
    DATA text TYPE string.

    yes = abap_false.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) <> 1.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level <> `expression` OR row-kind <> `StringTemplate`.
      RETURN.
    ENDIF.
    " |{ x }|: the begin and end tokens without text, one expression between them
    children = zabap2g_cst=>children( dump = dump node = child ).
    IF lines( children ) <> 3.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 1.
    text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
    IF text <> `|{`.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 3.
    text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
    IF text <> `}|`.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 2.
    inner = zabap2g_cst=>first_expression( dump = dump node = child kind = `Source` ).
    children = zabap2g_cst=>children( dump = dump node = inner ).
    IF lines( children ) <> 1.
      RETURN.
    ENDIF.
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level = `expression` AND ( row-kind = `FieldChain` OR row-kind = `Constant` ).
      yes = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD chain_operator.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA first TYPE i.
    DATA position TYPE i.
    DATA upper TYPE string.

    operator = 0.
    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) = 3.
      READ TABLE children INTO operator INDEX 2.
    ELSEIF lines( children ) = 6.
      READ TABLE children INTO first INDEX 1.
      upper = upper_text( dump = dump node = first ).
      IF upper = `BOOLC` OR upper = `XSDBOOL`.
        READ TABLE children INTO operator INDEX 5.
      ENDIF.
    ENDIF.
    " a constructor expression as the first operand
    IF operator = 0 AND lines( children ) > 5.
      IF is_constructor( dump = dump children = children index = 1 ) = abap_true.
        position = lines( children ) - 1.
        READ TABLE children INTO operator INDEX position.
      ENDIF.
    ENDIF.
    " & between templates concatenates them as && does
    IF operator <> 0.
      IF zabap2g_cst=>concat_tokens( dump = dump node = operator ) <> `&&`
          AND zabap2g_cst=>concat_tokens( dump = dump node = operator ) <> `&`.
        operator = 0.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD string_chain.
    DATA current TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA operator TYPE i.
    DATA operand TYPE i.
    DATA part TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA pending TYPE string.
    DATA failed TYPE abap_bool.
    DATA first TYPE i.
    DATA name TYPE string.
    DATA position TYPE i.

    id = 0.
    failed = abap_false.
    current = node.
    WHILE current <> 0.
      children = zabap2g_cst=>children( dump = dump node = current ).
      operator = chain_operator( dump = dump node = current ).
      IF operator = 0.
        " the last operand, a Source of its own
        operand = current.
        part = source( EXPORTING dump = dump statement = statement node = current what = `operand of &&`
                       CHANGING ir = ir context = context ).
        current = 0.
      ELSEIF is_constructor( dump = dump children = children index = 1 ) = abap_true.
        operand = current.
        part = constructor( EXPORTING dump = dump statement = statement children = children index = 1
                            CHANGING ir = ir context = context ).
        position = lines( children ).
        READ TABLE children INTO current INDEX position.
      ELSEIF lines( children ) = 6.
        " boolc( cond ) or xsdbool( cond ): the name, the parenthesis and the condition before &&
        operand = current.
        READ TABLE children INTO first INDEX 1.
        name = upper_text( dump = dump node = first ).
        part = truth( EXPORTING dump = dump statement = statement node = current name = name
                      CHANGING ir = ir context = context ).
        READ TABLE children INTO current INDEX 6.
      ELSE.
        READ TABLE children INTO operand INDEX 1.
        part = chain_operand( EXPORTING dump = dump statement = statement node = operand
                              CHANGING ir = ir context = context ).
        READ TABLE children INTO current INDEX 3.
      ENDIF.
      IF part = 0.
        failed = abap_true.
      ELSEIF is_template_part( EXPORTING dump = dump statement = statement node = operand part = part ir = ir
                               CHANGING context = context ) = abap_false.
        failed = abap_true.
      ELSE.
        add_part( EXPORTING part = part CHANGING ir = ir parts = parts pending = pending ).
      ENDIF.
    ENDWHILE.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    id = finish_template( EXPORTING parts = parts pending = pending CHANGING ir = ir ).
  ENDMETHOD.

  METHOD append_text.
    DATA value TYPE i.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA pending TYPE string.

    id = 0.
    value = source( EXPORTING dump = dump statement = statement node = source_node what = `operand of &&=`
                    CHANGING ir = ir context = context ).
    IF target = 0 OR value = 0.
      RETURN.
    ENDIF.
    IF is_template_part( EXPORTING dump = dump statement = statement node = target_node part = target ir = ir
                         CHANGING context = context ) = abap_false.
      RETURN.
    ENDIF.
    IF is_template_part( EXPORTING dump = dump statement = statement node = source_node part = value ir = ir
                         CHANGING context = context ) = abap_false.
      RETURN.
    ENDIF.
    add_part( EXPORTING part = target CHANGING ir = ir parts = parts pending = pending ).
    add_part( EXPORTING part = value CHANGING ir = ir parts = parts pending = pending ).
    id = finish_template( EXPORTING parts = parts pending = pending CHANGING ir = ir ).
  ENDMETHOD.

  METHOD chain_operand.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA chain TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level = `expression` AND row-kind = `Constant`.
      id = constant( EXPORTING dump = dump statement = statement constant = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF row-level = `expression` AND row-kind = `StringTemplate`.
      id = template( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF row-level = `expression` AND row-kind = `FieldChain`.
      id = field_chain( EXPORTING dump = dump statement = statement chain = node whole = abap_false
                        CHANGING ir = ir context = context ).
      IF id <> -1.
        RETURN.
      ENDIF.
      id = 0.
    ENDIF.
    IF row-level = `expression` AND row-kind = `MethodCallChain`.
      name = call_name( dump = dump node = node ).
      CASE name.
        WHEN `to_upper` OR `to_lower` OR `to_mixed` OR `from_mixed` OR `find` OR `replace` OR `cmax` OR `cmin`
            OR `distance` OR `substring` OR `substring_from` OR `substring_after` OR `substring_before`
            OR `substring_to` OR `repeat` OR `reverse` OR `insert` OR `condense` OR `shift_left`
            OR `shift_right` OR `translate` OR `segment` OR `find_end` OR `find_any_of` OR `find_any_not_of`
            OR `count` OR `count_any_of` OR `count_any_not_of` OR `escape`.
          id = string_function( EXPORTING dump = dump statement = statement node = node name = name
                                CHANGING ir = ir context = context ).
          RETURN.
      ENDCASE.
      chain = call_chain( dump = dump node = node context = context ).
      IF chain <> 0.
        id = method_call( EXPORTING dump = dump statement = statement chain = chain value = abap_true
                          CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |operand of && { text }: only a literal, a data object, a function, a call or a template is compiled yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD is_template_part.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.

    fits = abap_true.
    READ TABLE ir-sources INTO value INDEX part.
    CASE value-kind.
      WHEN `literal` OR `variable` OR `component` OR `attribute` OR `system_field` OR `template` OR `embedded`
          OR `substring` OR `string_function` OR `call` OR `truth` OR `conversion`.
      WHEN OTHERS.
        fits = abap_false.
    ENDCASE.
    CASE value-type.
      WHEN `structure` OR `table` OR `ref`.
        fits = abap_false.
    ENDCASE.
    IF fits = abap_false.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only a literal, an elementary data object, a function, a call, CONV, EXACT or a template is compiled as a part yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD add_part.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA length TYPE i.
    DATA last TYPE i.
    DATA id TYPE i.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.

    READ TABLE ir-sources INTO value INDEX part.
    IF value-kind = `literal` AND value-type = `string`.
      pending = pending && value-value.
      RETURN.
    ENDIF.
    IF value-kind = `template`.
      " a template inside a template: its parts in its place
      next = value-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        add_part( EXPORTING part = argument-source CHANGING ir = ir parts = parts pending = pending ).
        next = argument-next.
      ENDWHILE.
      RETURN.
    ENDIF.
    IF value-kind = `literal` AND value-type = `c`.
      " the text of a c is without its trailing blanks
      text = value-value.
      length = strlen( text ).
      WHILE length > 0.
        last = length - 1.
        IF text+last(1) <> ` `.
          EXIT.
        ENDIF.
        length = length - 1.
      ENDWHILE.
      IF length > 0.
        text = text(length).
        pending = pending && text.
      ENDIF.
      RETURN.
    ENDIF.
    IF pending IS NOT INITIAL.
      literal-kind = `literal`.
      literal-type = `string`.
      literal-value = pending.
      id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
      APPEND id TO parts.
      pending = ``.
    ENDIF.
    APPEND part TO parts.
  ENDMETHOD.

  METHOD finish_template.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA joined TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA all TYPE zabap2g_ir=>ty_ids.
    DATA part TYPE i.
    DATA link TYPE i.

    all = parts.
    IF pending IS NOT INITIAL OR lines( all ) = 0.
      literal-kind = `literal`.
      literal-type = `string`.
      literal-value = pending.
      part = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
      APPEND part TO all.
    ENDIF.
    IF lines( all ) = 1.
      READ TABLE all INTO part INDEX 1.
      READ TABLE ir-sources INTO value INDEX part.
      IF value-type = `string`.
        id = part.
        RETURN.
      ENDIF.
    ENDIF.
    joined-kind = `template`.
    joined-type = `string`.
    LOOP AT all INTO part.
      link = joined-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = part CHANGING ir = ir first = link ).
      joined-arguments = link.
    ENDLOOP.
    id = zabap2g_ir=>add_source( EXPORTING source = joined CHANGING ir = ir ).
  ENDMETHOD.

  METHOD template_text.
    DATA length TYPE i.
    DATA index TYPE i.
    DATA unit TYPE string.

    text = ``.
    length = strlen( raw ).
    length = length - 1.
    index = 1.
    WHILE index < length.
      unit = raw+index(1).
      IF unit = `\`.
        index = index + 1.
        unit = raw+index(1).
        CASE unit.
          WHEN `n`.
            unit = |\n|.
          WHEN `r`.
            unit = |\r|.
          WHEN `t`.
            unit = |\t|.
        ENDCASE.
      ENDIF.
      text = text && unit.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD text_row.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA kinds TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
    READ TABLE ir-sources INTO value INDEX table.
    READ TABLE ir-tables INTO table_row INDEX value-table.
    IF split = abap_true AND ( table_row-kind <> `standard` OR table_row-secondary IS NOT INITIAL ).
      message = |{ text }: SPLIT ... INTO TABLE takes a standard table without secondary keys|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF table_row-kind = `hashed`.
      message = |{ text }: CONCATENATE LINES OF and concat_lines_of( ) take an index table, not a hashed one|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    row_source-kind = `variable`.
    row_source-type = table_row-row_type.
    row_source-length = table_row-row_length.
    row_source-decimals = table_row-row_decimals.
    row_source-structure = table_row-row_structure.
    row_source-table = table_row-row_table.
    row_source-name = |%rows{ lines( ir-sources ) }|.
    id = zabap2g_ir=>add_source( EXPORTING source = row_source CHANGING ir = ir ).
    IF byte = abap_true.
      kinds = ` x xstring `.
    ELSE.
      kinds = ` c n d t string `.
      id = character_view( EXPORTING id = id CHANGING ir = ir ).
    ENDIF.
    READ TABLE ir-sources INTO row_source INDEX id.
    IF find( val = kinds sub = | { row_source-type } | ) = -1.
      id = 0.
      message = |{ text }: a row of type { row_source-type } is not compiled here|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD by_key.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA loop_key TYPE ty_loop_key.
    DATA name TYPE string.
    DATA message TYPE string.
    DATA number TYPE i.
    DATA found TYPE i.
    DATA own TYPE abap_bool.

    result = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    name = to_lower( name ).
    IF row-kind = `Dynamic`.
      message = |{ name }: a key named dynamically is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF name = `primary_key`.
      result = id.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX id.
    IF name = `loop_key`.
      " the key of the innermost LOOP over the table
      LOOP AT context-loop_keys INTO loop_key.
        IF loop_key-name = table_source-name.
          found = loop_key-table.
          own = abap_true.
        ENDIF.
      ENDLOOP.
      IF own = abap_true AND found = table_source-table.
        result = id.
        RETURN.
      ENDIF.
    ELSE.
      LOOP AT ir-tables INTO table.
        number = number + 1.
        IF table-base = table_source-table AND table-name = name.
          found = number.
        ENDIF.
      ENDLOOP.
    ENDIF.
    IF found = 0.
      message = |{ plain_name( table_source-name ) }: the key { name } is not found|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    table_source-table = found.
    result = zabap2g_ir=>add_source( EXPORTING source = table_source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD written_statements.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA written TYPE zabap2g_ir=>ty_ids.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA index TYPE i.
    DATA known TYPE abap_bool.

    index = from - 1.
    LOOP AT ir-sources INTO source FROM from.
      index = index + 1.
      IF source-write = abap_false.
        CONTINUE.
      ENDIF.
      known = abap_false.
      LOOP AT names INTO name.
        IF name = source-name.
          known = abap_true.
        ENDIF.
      ENDLOOP.
      IF known = abap_false.
        APPEND source-name TO names.
        APPEND index TO written.
      ENDIF.
    ENDLOOP.
    LOOP AT written INTO index.
      statement-kind = `written`.
      statement-variable = index.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    ENDLOOP.
  ENDMETHOD.

  METHOD loop_structure.
    DATA loop_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA part TYPE i.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part_row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA words TYPE string.
    DATA mode TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA source_node TYPE i.
    DATA target_node TYPE i.
    DATA from_node TYPE i.
    DATA to_node TYPE i.
    DATA step_node TYPE i.
    DATA where_node TYPE i.
    DATA symbol_node TYPE i.
    DATA reference_node TYPE i.
    DATA key_node TYPE i.
    DATA group_node TYPE i.
    DATA of_group TYPE abap_bool.
    DATA group_name TYPE string.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA compiled TYPE abap_bool.
    DATA no_fields TYPE abap_bool.
    DATA else_unassign TYPE abap_bool.
    DATA unsupported TYPE abap_bool.
    DATA same TYPE abap_bool.
    DATA looped TYPE i.
    DATA loop_key TYPE ty_loop_key.
    DATA converted TYPE abap_bool.
    DATA conversions TYPE i.
    DATA to_conversions TYPE i.
    DATA id TYPE i.
    DATA last TYPE i.
    DATA count TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA conversion TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA work TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA pointer TYPE ty_loop_pointer.

    loop_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = `Loop` ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = loop_node ).
    children = zabap2g_cst=>children( dump = dump node = loop_node ).
    " the additions in any order: a word sets the mode in which the expression after it is read
    LOOP AT children INTO child.
      position = position + 1.
      IF position <= 2.
        CONTINUE.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `FROM` OR `TO` OR `STEP` OR `WHERE` OR `USING`.
            mode = word.
          WHEN `GROUP`.
            IF position = 3.
              of_group = abap_true.
            ELSE.
              mode = word.
            ENDIF.
          WHEN `KEY`.
            IF mode <> `USING`.
              unsupported = abap_true.
            ENDIF.
          WHEN `BY`.
            IF mode <> `GROUP`.
              unsupported = abap_true.
            ENDIF.
          WHEN `.`.
          WHEN OTHERS.
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `LoopSource`.
          source_node = child.
        WHEN `LoopTarget`.
          " INTO wa, ASSIGNING <fs> [ELSE UNASSIGN], REFERENCE INTO dref or TRANSPORTING NO FIELDS, not CASTING
          parts = zabap2g_cst=>children( dump = dump node = child ).
          words = ``.
          LOOP AT parts INTO part.
            READ TABLE dump-nodes INTO part_row INDEX part.
            IF part_row-level = `token`.
              word = zabap2g_cst=>concat_tokens( dump = dump node = part ).
              word = to_upper( word ).
            ELSE.
              word = `_`.
            ENDIF.
            words = |{ words } { word }|.
          ENDLOOP.
          IF words = ` INTO _`.
            target_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Target` ).
          ELSEIF words = ` ASSIGNING _` OR words = ` ASSIGNING _ ELSE UNASSIGN`.
            symbol_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `FSTarget` ).
            IF words = ` ASSIGNING _ ELSE UNASSIGN`.
              else_unassign = abap_true.
            ENDIF.
          ELSEIF words = ` REFERENCE INTO _`.
            reference_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression`
                                                        kind = `Target` ).
          ELSEIF words = ` TRANSPORTING NO FIELDS`.
            no_fields = abap_true.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `Source`.
          CASE mode.
            WHEN `FROM`.
              from_node = child.
            WHEN `TO`.
              to_node = child.
            WHEN `STEP`.
              step_node = child.
            WHEN OTHERS.
              unsupported = abap_true.
          ENDCASE.
          mode = ``.
        WHEN `ComponentCond`.
          IF mode = `WHERE`.
            where_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
          mode = ``.
        WHEN `SimpleName`.
          IF mode = `USING`.
            key_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
          mode = ``.
        WHEN `LoopGroupBy`.
          group_node = child.
          mode = ``.
        WHEN OTHERS.
          " a dynamic condition
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF source_node <> 0.
      child = zabap2g_cst=>direct_child( dump = dump node = source_node level = `expression` kind = `Source` ).
      source_node = zabap2g_cst=>direct_child( dump = dump node = source_node level = `expression`
                                               kind = `SimpleSource2` ).
      IF child <> 0.
        IF is_value( dump = dump node = child ) = abap_true.
          source_node = child.
        ENDIF.
      ENDIF.
    ENDIF.
    IF unsupported = abap_true OR source_node = 0
        OR ( target_node = 0 AND symbol_node = 0 AND reference_node = 0 AND no_fields = abap_false ).
      message = |{ text }: only LOOP AT itab INTO wa, ASSIGNING <fs> [ELSE UNASSIGN], REFERENCE INTO dref or |
          && |TRANSPORTING NO FIELDS, with FROM, TO, STEP, WHERE and GROUP BY, is compiled yet|.
      not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
      blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " what the loop adds, its operands and its body, for whether its field symbol needs slots (pointer_slots)
    pointer-first_statement = lines( ir-statements ) + 1.
    pointer-first_source = lines( ir-sources ) + 1.
    statement-kind = `loop`.
    IF of_group = abap_true.
      " LOOP AT GROUP: the group of the innermost loop around it that has the name
      statement-kind = `members`.
      group_name = zabap2g_cst=>concat_tokens( dump = dump node = source_node ).
      group_name = to_lower( group_name ).
      count = strlen( group_name ) - 3.
      IF count > 0 AND find( val = group_name sub = `->*` ) = count.
        group_name = group_name+0(count).
      ENDIF.
      LOOP AT context-loop_keys INTO loop_key.
        IF loop_key-grouping <> 0 AND plain_name( loop_key-group ) = group_name.
          statement-index = loop_key-grouping.
        ENDIF.
      ENDLOOP.
      CLEAR loop_key.
      IF statement-index = 0.
        message = |{ text }: no loop over groups around it that is compiled has the group { group_name }|.
        not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      READ TABLE ir-groupings INTO grouping INDEX statement-index.
      statement-variable = grouping-table.
    ELSE.
      statement-variable = built_operand( EXPORTING dump = dump statement = loop_node node = source_node
                                          CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable <> 0 AND key_node <> 0.
      statement-variable = by_key( EXPORTING dump = dump statement = loop_node id = statement-variable
                                             node = key_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable = 0.
      blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    " ASSIGNING <fs>: the field symbol points at the current row
    IF symbol_node <> 0.
      " the target is no use of the field symbol outside the loop; a loop inside the body of another that assigns
      " the same field symbol leaves it pointing at its own rows behind it
      pointer-symbol = symbol_definition( dump = dump node = symbol_node ).
      READ TABLE context-assigning WITH KEY table_line = pointer-symbol TRANSPORTING NO FIELDS.
      IF sy-subrc = 0.
        APPEND pointer-symbol TO context-escaped.
      ENDIF.
      APPEND pointer-symbol TO context-assigning.
      statement-target = field_symbol_target( EXPORTING dump = dump statement = loop_node node = symbol_node list = list
                                              CHANGING ir = ir context = context ).
      looped = lines( context-assigning ).
      DELETE context-assigning INDEX looped.
      IF statement-target = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      statement-options = ` assigning`.
      " ELSE UNASSIGN: unassigned where no pass ran, sy-subrc 4;
      " behind LOOP AT GROUP sy-subrc is 0, so there it never unassigns
      IF else_unassign = abap_true AND of_group = abap_false.
        statement-options = statement-options && ` unassign`.
      ENDIF.
      " a loop over groups, or over the members of a group, keeps the field symbol in the rows as before; otherwise
      " pointer_slots decides, and a write through the field symbol is checked against the keys either way
      IF of_group = abap_true OR group_node <> 0.
        table-pointed = abap_true.
        pointer-symbol = 0.
      ELSE.
        table-written = abap_true.
      ENDIF.
      MODIFY ir-tables FROM table INDEX table_source-table.
    ENDIF.
    " REFERENCE INTO dref: the reference points at the current row, as a field symbol
    IF reference_node <> 0.
      statement-target = reference_target( EXPORTING dump = dump statement = loop_node node = reference_node
                                                     list = list
                                           CHANGING ir = ir context = context ).
      IF statement-target = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      statement-options = ` assigning`.
      table-pointed = abap_true.
      MODIFY ir-tables FROM table INDEX table_source-table.
    ENDIF.
    " the work area: copied where it has the row type, otherwise the row moved into it by the list expression
    IF target_node <> 0.
      statement-target = work_target( EXPORTING dump = dump statement = loop_node node = target_node list = list
                                      CHANGING ir = ir context = context ).
      IF statement-target = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO work INDEX statement-target.
      same = abap_false.
      IF work-kind = `substring`.
        same = abap_false.
      ELSEIF table-row_type = `structure`.
        IF work-type = `structure`.
          same = compatible( ir = ir a = table-row_structure b = work-structure ).
        ENDIF.
      ELSEIF work-type = table-row_type AND work-length = table-row_length AND work-decimals = table-row_decimals
          AND work-table = table-row_table.
        same = abap_true.
      ENDIF.
      IF same = abap_false.
        " a table row into a table work area of another type is moved as tables are (table_move); a table and
        " another kind is a syntax error
        IF ( work-type = `table` AND table-row_type <> `table` ) OR ( work-type <> `table` AND table-row_type = `table` ).
          message = |{ text }: a work area of another type than the row type of the table is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
          blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
          RETURN.
        ENDIF.
        converted = abap_true.
        CLEAR new_row.
        new_row-kind = `variable`.
        new_row-type = table-row_type.
        new_row-length = table-row_length.
        new_row-decimals = table-row_decimals.
        new_row-structure = table-row_structure.
        new_row-table = table-row_table.
        count = lines( ir-sources ).
        new_row-name = |%row{ count }|.
        statement-value = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
        IF table-row_type = `structure` OR work-type = `structure`.
          READ TABLE ir-sources INTO new_row INDEX statement-value.
          message = structure_move( ir = ir target = work value = new_row ).
          IF message IS NOT INITIAL.
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
            blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
            RETURN.
          ENDIF.
        ENDIF.
        statement-expression = zabap2g_ir=>new_list( CHANGING ir = ir ).
        IF work-type = `table`.
          message = table_move( EXPORTING target = statement-target value = statement-value
                                          list = statement-expression exact = abap_false
                                CHANGING ir = ir ).
          IF message IS NOT INITIAL.
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
            blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
            RETURN.
          ENDIF.
        ELSE.
          CLEAR conversion.
          conversion-kind = `move`.
          conversion-variable = statement-target.
          conversion-value = statement-value.
          zabap2g_ir=>append_statement( EXPORTING list = statement-expression statement = conversion CHANGING ir = ir ).
        ENDIF.
      ENDIF.
    ENDIF.
    " FROM and STEP, evaluated once as the loop starts, converted to i first
    IF from_node <> 0.
      conversions = statement-otherwise.
      id = position_operand( EXPORTING dump = dump statement = loop_node node = from_node list = list
                             CHANGING ir = ir context = context conversions = conversions ).
      statement-otherwise = conversions.
      IF id = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      last = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
      statement-arguments = last.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = `from`.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDIF.
    IF step_node <> 0.
      conversions = statement-otherwise.
      id = position_operand( EXPORTING dump = dump statement = loop_node node = step_node list = list
                             CHANGING ir = ir context = context conversions = conversions ).
      statement-otherwise = conversions.
      IF id = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      last = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
      statement-arguments = last.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = `step`.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDIF.
    " TO, evaluated before every pass: a data object of type i, an arithmetic expression, or any other operand
    " converted to i by the list pass, again before every pass
    IF to_node <> 0.
      to_conversions = 0.
      id = position_operand( EXPORTING dump = dump statement = loop_node node = to_node list = list
                             CHANGING ir = ir context = context conversions = to_conversions ).
      IF id = 0.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      statement-pass = to_conversions.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-kind <> `literal` AND value-kind <> `variable` AND value-kind <> `component`
          AND value-kind <> `system_field` AND value-kind <> `calculation`.
        message = |{ text }: TO with this operand of type i is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      last = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
      statement-arguments = last.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = `to`.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDIF.
    " WHERE: its operands that are not the row's evaluated once as the loop starts, after FROM and STEP
    IF where_node <> 0.
      IF where_condition( EXPORTING dump = dump statement = loop_node node = where_node table = table_source-table
                          CHANGING ir = ir context = context row = statement ) = abap_false.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      conversions = statement-otherwise.
      freeze_condition( EXPORTING dump = dump statement = loop_node id = statement-condition row = statement-label
                                  list = list
                        CHANGING ir = ir moves = conversions ).
      IF of_group = abap_false.
        where_key( EXPORTING table = table_source-table list = list
                   CHANGING ir = ir statement = statement moves = conversions ).
      ENDIF.
      statement-otherwise = conversions.
    ENDIF.
    IF of_group = abap_false.
      ir-loops = ir-loops + 1.
      statement-index = ir-loops.
    ENDIF.
    APPEND table_source-table TO context-looped.
    IF group_node <> 0.
      parts = zabap2g_cst=>children( dump = dump node = group_node ).
      compiled = group_by( EXPORTING dump = dump node = node loop_node = loop_node parts = parts group = 0 list = list
                                     rows = statement
                           CHANGING ir = ir context = context body = id ).
      looped = lines( context-looped ).
      DELETE context-looped INDEX looped.
      IF compiled = abap_false.
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      ENDIF.
      RETURN.
    ENDIF.
    loop_key-name = table_source-name.
    loop_key-table = table_source-table.
    loop_key-number = statement-index.
    loop_key-converted = converted.
    IF of_group = abap_true.
      loop_key-number = -1.
      loop_key-grouped = abap_true.
    ENDIF.
    APPEND loop_key TO context-loop_keys.
    IF pointer-symbol <> 0.
      APPEND pointer-symbol TO context-assigning.
    ENDIF.
    statement-body = loop_body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    IF pointer-symbol <> 0.
      looped = lines( context-assigning ).
      DELETE context-assigning INDEX looped.
      READ TABLE ir-sources INTO value INDEX statement-target.
      pointer-name = value-name.
      pointer-table = table_source-table.
      pointer-last_statement = lines( ir-statements ).
      pointer-last_source = lines( ir-sources ).
      APPEND pointer TO context-loop_pointers.
    ENDIF.
    looped = lines( context-looped ).
    DELETE context-looped INDEX looped.
    looped = lines( context-loop_keys ).
    DELETE context-loop_keys INDEX looped.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD group_by.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part TYPE i.
    DATA operands TYPE zabap2g_ir=>ty_ids.
    DATA operand_node TYPE i.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA number TYPE i.
    DATA position TYPE i.
    DATA count TYPE i.
    DATA built TYPE abap_bool.
    DATA same TYPE abap_bool.
    DATA assigned TYPE abap_bool.
    DATA target_node TYPE i.
    DATA symbol_node TYPE i.
    DATA reference TYPE abap_bool.
    DATA inline TYPE abap_bool.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA reading TYPE zabap2g_ir=>ty_statement.
    DATA moving TYPE zabap2g_ir=>ty_statement.
    DATA movings TYPE zabap2g_ir=>ty_statements.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA key TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA components TYPE zabap2g_ir=>ty_components.
    DATA key_table TYPE zabap2g_ir=>ty_table.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA pointed TYPE zabap2g_ir=>ty_reference.
    DATA loop_key TYPE ty_loop_key.

    ok = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = loop_node ).
    APPEND grouping TO ir-groupings.
    number = lines( ir-groupings ).
    grouping-table = rows-variable.
    grouping-members = abap_true.
    IF rows-kind = `members`.
      grouping-outer = rows-index.
    ENDIF.

    " the parts: the key, its order, WITHOUT MEMBERS and the target of the group
    LOOP AT parts INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `(`.
            built = abap_true.
          WHEN `)` OR `MEMBERS`.
          WHEN `ASCENDING` OR `DESCENDING`.
            grouping-order = to_lower( word ).
          WHEN `WITHOUT`.
            grouping-members = abap_false.
          WHEN `AS`.
          WHEN `TEXT`.
            grouping-text = abap_true.
          WHEN OTHERS.
            message = |{ text }: this GROUP BY is not compiled yet|.
        ENDCASE.
      ELSEIF row-kind = `Source` OR row-kind = `LoopGroupByComponent`.
        APPEND child TO operands.
      ELSEIF row-kind = `LoopGroupByTarget`.
        symbol_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `FSTarget` ).
        target_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Target` ).
        word = upper_text( dump = dump node = child ).
        IF find( val = word sub = `REFERENCE ` ) = 0.
          reference = abap_true.
        ENDIF.
      ELSE.
        message = |{ text }: this GROUP BY is not compiled yet|.
      ENDIF.
    ENDLOOP.
    IF message IS NOT INITIAL.
      not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the key: the statements that move its operands, and its type
    LOOP AT operands INTO child.
      CLEAR component.
      operand_node = child.
      IF built = abap_true.
        " comp = operand, comp = GROUP SIZE or comp = GROUP INDEX
        part = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `ComponentCompareSingle` ).
        IF part = 0.
          part = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `ComponentName` ).
          word = zabap2g_cst=>concat_tokens( dump = dump node = part ).
          component-name = to_lower( word ).
          component-type = `i`.
          APPEND component TO components.
          word = upper_text( dump = dump node = child ).
          IF find( val = word sub = ` GROUP SIZE` ) > 0.
            grouping-size = component-name.
          ELSE.
            grouping-index = component-name.
          ENDIF.
          CONTINUE.
        ENDIF.
        operand_node = zabap2g_cst=>direct_child( dump = dump node = part level = `expression` kind = `Source` ).
        part = zabap2g_cst=>direct_child( dump = dump node = part level = `expression` kind = `ComponentChainSimple` ).
        word = zabap2g_cst=>concat_tokens( dump = dump node = part ).
        component-name = to_lower( word ).
      ENDIF.
      CLEAR value.
      CLEAR moving.
      IF group_operand( EXPORTING dump = dump statement = loop_node node = operand_node
                        CHANGING ir = ir context = context value = value moving = moving ) = abap_false.
        RETURN.
      ENDIF.
      IF value-type = `dref` AND grouping-order IS NOT INITIAL.
        message = |{ text }: an order by references is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      component-type = value-type.
      component-length = value-length.
      component-decimals = value-decimals.
      component-table = value-table.
      component-nested = value-structure.
      APPEND component TO components.
      IF key_table-keys IS NOT INITIAL.
        key_table-keys = |{ key_table-keys } |.
      ENDIF.
      key_table-keys = key_table-keys && component-name.
      " the place of the component, until the key has its source
      moving-variable = lines( components ).
      APPEND moving TO movings.
    ENDLOOP.

    " the target of the group
    IF symbol_node <> 0.
      grouping-assigning = abap_true.
      grouping-target = field_symbol_target( EXPORTING dump = dump statement = loop_node node = symbol_node list = list
                                             CHANGING ir = ir context = context ).
    ELSEIF reference = abap_true.
      grouping-assigning = abap_true.
      grouping-target = reference_target( EXPORTING dump = dump statement = loop_node node = target_node list = list
                                          CHANGING ir = ir context = context ).
    ELSEIF target_node <> 0.
      grouping-target = work_target( EXPORTING dump = dump statement = loop_node node = target_node list = list
                                     CHANGING ir = ir context = context ).
      IF zabap2g_cst=>direct_child( dump = dump node = target_node level = `expression` kind = `InlineData` ) <> 0.
        inline = abap_true.
      ENDIF.
    ENDIF.
    IF ( symbol_node <> 0 OR target_node <> 0 ) AND grouping-target = 0.
      RETURN.
    ENDIF.
    IF group <> 0.
      grouping-target = group.
      inline = abap_true.
      READ TABLE ir-sources INTO target_source INDEX group.
      grouping-assigning = is_field_symbol( target_source-name ).
    ENDIF.
    IF grouping-target <> 0.
      READ TABLE ir-sources INTO target_source INDEX grouping-target.
      loop_key-group = target_source-name.
      IF grouping-assigning = abap_true AND plain_name( target_source-name ) <> target_source-name.
        message = |{ text }: a group assigned to a field symbol or a reference that another procedure uses too is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      loop_key-bound = grouping-assigning.
      IF reference = abap_true.
        READ TABLE ir-references INTO pointed INDEX target_source-table.
        target_source-type = pointed-type.
        target_source-length = pointed-length.
        target_source-decimals = pointed-decimals.
        target_source-structure = pointed-structure.
        target_source-table = pointed-table.
      ENDIF.
    ELSEIF rows-target <> 0.
      READ TABLE ir-sources INTO value INDEX rows-target.
      loop_key-group = value-name.
    ENDIF.

    " the variable of the key; a structure built in place is of the type of the target where that is the same
    key-kind = `variable`.
    key-name = |%key{ number }|.
    IF built = abap_true.
      ir-structures = ir-structures + 1.
      key-type = `structure`.
      key-structure = ir-structures.
      LOOP AT components INTO component.
        component-structure = key-structure.
        APPEND component TO ir-components.
      ENDLOOP.
      IF grouping-target <> 0 AND target_source-type = `structure`.
        IF same_names( ir = ir a = key-structure b = target_source-structure ) = abap_true
            AND compatible( ir = ir a = key-structure b = target_source-structure ) = abap_true.
          key-structure = target_source-structure.
        ENDIF.
      ENDIF.
    ELSE.
      key-type = component-type.
      key-length = component-length.
      key-decimals = component-decimals.
      key-table = component-table.
      key-structure = component-nested.
      key_table-keys = `table_line`.
    ENDIF.
    grouping-key = zabap2g_ir=>add_source( EXPORTING source = key CHANGING ir = ir ).
    statement-kind = `data`.
    statement-variable = grouping-key.
    zabap2g_ir=>append_statement( EXPORTING list = context-declare statement = statement CHANGING ir = ir ).
    key_table-kind = `group_key`.
    key_table-row_type = key-type.
    key_table-row_length = key-length.
    key_table-row_decimals = key-decimals.
    key_table-row_structure = key-structure.
    key_table-row_table = key-table.
    APPEND key_table TO ir-tables.
    grouping-keys = lines( ir-tables ).

    " its way into the target
    IF grouping-assigning = abap_true.
      same = same_type( ir = ir a = key b = target_source ).
      IF same = abap_false.
        message = `a target that points at another type than that of the key is not compiled yet`.
      ENDIF.
    ELSEIF grouping-target <> 0.
      grouping-moves = zabap2g_ir=>new_list( CHANGING ir = ir ).
      message = group_moves( EXPORTING key = grouping-key target = grouping-target built = built inline = inline
                                       moves = grouping-moves
                             CHANGING ir = ir ).
    ENDIF.
    IF message IS NOT INITIAL.
      message = |{ text }: { message }|.
      not_compiled( EXPORTING dump = dump node = loop_node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " what reads the rows: the key moved and given to the grouping
    reading = rows.
    reading-options = |{ rows-options } grouping|.
    reading-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    LOOP AT movings INTO moving.
      position = moving-variable.
      moving-variable = grouping-key.
      IF built = abap_true.
        component = component_at( ir = ir structure = key-structure position = position ).
        moving-variable = component_source( EXPORTING base = grouping-key component = component position = position
                                            CHANGING ir = ir ).
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = reading-body statement = moving CHANGING ir = ir ).
    ENDLOOP.
    CLEAR statement.
    statement-kind = `group_add`.
    statement-index = number.
    zabap2g_ir=>append_statement( EXPORTING list = reading-body statement = statement CHANGING ir = ir ).
    CLEAR statement.
    statement-kind = `group_loop`.
    statement-index = number.
    statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = statement-otherwise statement = reading CHANGING ir = ir ).
    grouping-rows = lines( ir-statements ).
    " the target of the rows before the first pass, that of the group behind the loop
    IF grouping-target <> 0.
      grouping-start = zabap2g_ir=>new_list( CHANGING ir = ir ).
      assigned = abap_false.
      IF find( val = rows-options sub = ` assigning` ) >= 0.
        assigned = abap_true.
      ENDIF.
      release_target( EXPORTING target = rows-target assigned = assigned list = grouping-start CHANGING ir = ir ).
      IF node <> 0.
        grouping-leave = zabap2g_ir=>new_list( CHANGING ir = ir ).
        release_target( EXPORTING target = grouping-target assigned = grouping-assigning list = grouping-leave
                        CHANGING ir = ir ).
      ENDIF.
    ENDIF.
    MODIFY ir-groupings FROM grouping INDEX number.

    READ TABLE ir-sources INTO value INDEX rows-variable.
    loop_key-name = value-name.
    loop_key-table = value-table.
    loop_key-number = -1.
    loop_key-grouped = abap_true.
    loop_key-grouping = number.
    APPEND loop_key TO context-loop_keys.
    ok = abap_true.
    IF node = 0.
      body = zabap2g_ir=>new_list( CHANGING ir = ir ).
      statement-body = body.
      statement-options = ` iteration`.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    statement-body = loop_body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    count = lines( context-loop_keys ).
    DELETE context-loop_keys INDEX count.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD group_operand.
    DATA id TYPE i.
    DATA first TYPE i.
    DATA bound_source TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA function TYPE abap_bool.
    DATA fixed TYPE abap_bool.

    ok = abap_false.
    function = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    moving-kind = `move`.
    IF is_bit_expression( dump = dump node = node ) = abap_true.
      id = bit_expression( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value INDEX id.
    ELSEIF is_data_object_function( dump = dump node = node ) = abap_false
        AND is_arithmetic( dump = dump node = node ) = abap_true.
      first = lines( ir-expressions ) + 1.
      moving-kind = `calculate`.
      moving-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                      CHANGING ir = ir context = context ).
      IF moving-expression = 0.
        RETURN.
      ENDIF.
      value = calculation_type( ir = ir expression = moving-expression first = first ).
      IF function_name( dump = dump node = node ) IS NOT INITIAL.
        function = abap_true.
      ENDIF.
    ELSE.
      id = whole_comparand( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-kind = `function`.
        " calculated, its result has the type of the function
        function = abap_true.
        moving-kind = `calculate`.
        moving-expression = value-expression.
        id = 0.
      ELSE.
        moving-options = row_options( ir = ir value = id ).
      ENDIF.
      IF value-kind = `substring` AND value-type <> `string` AND value-type <> `xstring`.
        fixed = abap_true.
        IF value-offset <> 0.
          READ TABLE ir-sources INTO bound_source INDEX value-offset.
          IF bound_source-kind <> `literal`.
            fixed = abap_false.
          ENDIF.
        ENDIF.
        IF value-sub_length <> 0.
          " a length that is static fixes it whatever the offset
          fixed = abap_true.
          READ TABLE ir-sources INTO bound_source INDEX value-sub_length.
          IF bound_source-kind <> `literal`.
            fixed = abap_false.
          ENDIF.
        ENDIF.
        IF fixed = abap_false.
          message = |{ text }: a subfield whose length is not static is no key of a group|.
        ENDIF.
      ENDIF.
    ENDIF.
    moving-value = id.
    IF function = abap_true AND value-type = `p`.
      " as DATA( ) = abs( pk ) declares it: p LENGTH 8 DECIMALS 0 whatever the argument, the result rounded into it
      value-length = 8.
      value-decimals = 0.
    ENDIF.
    CASE value-type.
      WHEN `table`.
        message = |{ text }: a table is no key of a group|.
      WHEN `ref`.
        message = |{ text }: an object reference is not compiled as the key of a group yet|.
      WHEN `structure`.
        IF zabap2g_ir=>has_tables( ir = ir structure = value-structure ) = abap_true.
          message = |{ text }: a structure that holds a table is no key of a group|.
        ENDIF.
    ENDCASE.
    IF message IS NOT INITIAL.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    ok = abap_true.
  ENDMETHOD.

  METHOD calculation_type.
    DATA rank TYPE i VALUE 1.
    DATA known TYPE abap_bool.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA operand TYPE zabap2g_ir=>ty_source.

    known = abap_true.
    zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = expression CHANGING rank = rank static = known ).
    CASE rank.
      WHEN 1.
        value-type = `i`.
      WHEN 2.
        value-type = `int8`.
      WHEN 3.
        value-type = `p`.
        value-length = 8.
      WHEN 4.
        value-type = `f`.
      WHEN OTHERS.
        value-type = `decfloat16`.
        LOOP AT ir-expressions INTO row FROM first.
          CASE row-kind.
            WHEN `round` OR `rescale`.
              value-type = `decfloat34`.
            WHEN `operand`.
              READ TABLE ir-sources INTO operand INDEX row-source.
              IF operand-type = `decfloat34`.
                value-type = `decfloat34`.
              ENDIF.
          ENDCASE.
        ENDLOOP.
    ENDCASE.
  ENDMETHOD.

  METHOD group_moves.
    DATA key_source TYPE zabap2g_ir=>ty_source.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA components TYPE zabap2g_ir=>ty_components.
    DATA position TYPE i.
    DATA same TYPE abap_bool.
    DATA writes TYPE abap_bool.
    DATA structure TYPE i.
    DATA moved TYPE zabap2g_ir=>ty_statement.

    message = ``.
    READ TABLE ir-sources INTO key_source INDEX key.
    READ TABLE ir-sources INTO target_source INDEX target.
    same = same_type( ir = ir a = key_source b = target_source ).
    IF same = abap_false AND inline = abap_true.
      message = `the type the inline declaration has is not that of the key`.
      RETURN.
    ENDIF.
    moved-kind = `move`.
    IF same = abap_true OR built = abap_false OR target_source-type <> `structure`.
      IF same = abap_false.
        message = group_move( ir = ir key = key_source target = target_source ).
      ENDIF.
      moved-variable = target.
      moved-value = key.
      zabap2g_ir=>append_statement( EXPORTING list = moves statement = moved CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " one component after the other
    IF same_names( ir = ir a = key_source-structure b = target_source-structure ) = abap_false.
      message = `a target with other components than the key is not compiled`.
      RETURN.
    ENDIF.
    writes = target_source-write.
    structure = target_source-structure.
    LOOP AT ir-components INTO component.
      IF component-structure = key_source-structure.
        APPEND component TO components.
      ENDIF.
    ENDLOOP.
    LOOP AT components INTO component.
      position = position + 1.
      moved-value = component_source( EXPORTING base = key component = component position = position CHANGING ir = ir ).
      component = component_at( ir = ir structure = structure position = position ).
      moved-variable = component_source( EXPORTING base = target component = component position = position
                                        CHANGING ir = ir ).
      READ TABLE ir-sources INTO key_source INDEX moved-value.
      READ TABLE ir-sources INTO target_source INDEX moved-variable.
      target_source-write = writes.
      MODIFY ir-sources FROM target_source INDEX moved-variable.
      IF same_type( ir = ir a = key_source b = target_source ) = abap_false.
        message = group_move( ir = ir key = key_source target = target_source ).
      ENDIF.
      IF message IS NOT INITIAL.
        RETURN.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = moves statement = moved CHANGING ir = ir ).
    ENDLOOP.
  ENDMETHOD.

  METHOD group_move.
    message = ``.
    IF key-type = `structure` OR target-type = `structure`.
      message = structure_move( ir = ir target = target value = key ).
    ELSEIF target-type = `table` OR key-type = `dref` OR target-type = `dref`.
      message = `a target of this type is not compiled as that of a group`.
    ENDIF.
  ENDMETHOD.

  METHOD same_type.
    same = abap_false.
    IF a-type <> b-type OR a-length <> b-length OR a-decimals <> b-decimals.
      RETURN.
    ENDIF.
    IF a-type = `structure`.
      same = compatible( ir = ir a = a-structure b = b-structure ).
    ELSEIF a-table = b-table.
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD same_names.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA left TYPE string.
    DATA right TYPE string.

    LOOP AT ir-components INTO row.
      IF row-structure = a.
        left = |{ left } { row-name }|.
      ENDIF.
      IF row-structure = b.
        right = |{ right } { row-name }|.
      ENDIF.
    ENDLOOP.
    same = abap_false.
    IF left = right.
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD release_target.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    IF target = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX target.
    statement-variable = target.
    statement-kind = `clear`.
    " a field symbol is unassigned, also one that points at a data reference; REFERENCE INTO clears the reference, which
    " it writes through a field symbol
    IF assigned = abap_true AND source-write = abap_false AND ( source-type <> `dref`
        OR ( is_field_symbol( source-name ) = abap_true AND source-kind = `variable` ) ).
      statement-kind = `assign`.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bound_to_group.
    DATA changed TYPE zabap2g_ir=>ty_source.
    DATA loop_key TYPE ty_loop_key.

    bound = abap_false.
    READ TABLE ir-sources INTO changed INDEX source.
    LOOP AT context-loop_keys INTO loop_key.
      IF loop_key-bound = abap_true AND loop_key-group = changed-name.
        bound = abap_true.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD group_change.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    IF bound_to_group( ir = ir source = source context = context ) = abap_false.
      RETURN.
    ENDIF.
    statement-kind = `group_changed`.
    statement-options = options.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD at_structure.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA at_node TYPE i.
    DATA text TYPE string.
    DATA word TYPE string.
    DATA name TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.
    DATA message TYPE string.
    DATA count TYPE i.
    DATA number TYPE i.
    DATA end TYPE i.
    DATA dynamic TYPE abap_bool.
    DATA loop_key TYPE ty_loop_key.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA level TYPE zabap2g_ir=>ty_level.
    DATA known TYPE zabap2g_ir=>ty_level.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    READ TABLE dump-nodes INTO row INDEX node.
    at_node = zabap2g_cst=>direct_child( dump = dump node = node level = `statement` kind = row-kind ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = at_node ).
    count = lines( context-loop_keys ).
    IF count > 0.
      READ TABLE context-loop_keys INTO loop_key INDEX count.
      IF loop_key-number = 0.
        " in a loop that is not compiled, which is reported: the block for its findings
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    statement-kind = `at`.
    IF row-kind = `AtFirst`.
      statement-options = ` first`.
    ELSEIF row-kind = `AtLast`.
      statement-options = ` last`.
    ELSE.
      " AT NEW comp, AT END OF comp: the component and its subfield
      children = zabap2g_cst=>children( dump = dump node = at_node ).
      LOOP AT children INTO child.
        READ TABLE dump-nodes INTO part INDEX child.
        word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
        IF part-level = `token`.
          word = to_upper( word ).
          IF word = `NEW`.
            statement-options = ` new`.
          ELSEIF word = `END`.
            statement-options = ` end`.
          ENDIF.
        ELSEIF part-kind = `FieldSub` OR part-kind = `FieldOffset` OR part-kind = `FieldLength`.
          name = name && word.
        ELSE.
          dynamic = abap_true.
        ENDIF.
      ENDLOOP.
    ENDIF.
    IF count = 0 OR statement-options IS INITIAL OR dynamic = abap_true
        OR ( row-kind = `At` AND name IS INITIAL ).
      message = |{ text }: only AT FIRST, AT LAST, AT NEW comp and AT END OF comp in a LOOP AT itab are compiled yet|.
      not_compiled( EXPORTING dump = dump node = at_node message = message CHANGING context = context ).
      blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF loop_key-converted = abap_true.
      message = |{ text }: a control level with a work area of another type than the row type is not compiled|.
      not_compiled( EXPORTING dump = dump node = at_node message = message CHANGING context = context ).
      blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    level-loop = loop_key-number.
    level-table = loop_key-table.
    IF name IS NOT INITIAL.
      split_component( EXPORTING text = name CHANGING path = path offset = offset length = length ).
      component = zabap2g_ir=>key_component( ir = ir table = loop_key-table path = path ).
      IF component-structure = 0 OR component-type = `ref`.
        message = |{ text }: the component { name } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = at_node message = message CHANGING context = context ).
        blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      level-path = path.
      " a subfield ends the key behind its last character; without a length it goes to the end of the component
      IF length IS NOT INITIAL AND length <> `*`.
        CASE component-type.
          WHEN `c` OR `n` OR `d` OR `t` OR `x`.
          WHEN OTHERS.
            message = |{ text }: the subfield { name } is not compiled yet|.
            not_compiled( EXPORTING dump = dump node = at_node message = message CHANGING context = context ).
            blocks_inside( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
            RETURN.
        ENDCASE.
        end = length.
        IF offset IS NOT INITIAL.
          number = offset.
          end = end + number.
        ENDIF.
        level-length = end.
      ENDIF.
    ENDIF.
    " the same level of another AT of the loop, or a new one
    number = 0.
    LOOP AT ir-levels INTO known.
      number = number + 1.
      IF known-loop = level-loop AND known-path = level-path AND known-length = level-length.
        statement-index = number.
        EXIT.
      ENDIF.
    ENDLOOP.
    IF statement-index = 0.
      APPEND level TO ir-levels.
      statement-index = lines( ir-levels ).
    ENDIF.
    number = statement-index.
    set_level( EXPORTING level = number CHANGING context = context ).
    statement-body = body( EXPORTING dump = dump node = node CHANGING ir = ir context = context ).
    " behind the ENDAT the loop is in no level where the block ran, and in the one it was in where it did not
    set_level( EXPORTING level = 0 CHANGING context = context ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD sum_statement.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA loop_key TYPE ty_loop_key.
    DATA count TYPE i.
    DATA message TYPE string.

    statement-kind = `sum`.
    count = lines( context-loop_keys ).
    IF count = 0.
      statement-options = ` outside`.
    ELSE.
      READ TABLE context-loop_keys INTO loop_key INDEX count.
      IF loop_key-number = 0.
        " in a loop that is not compiled, which is reported
        RETURN.
      ENDIF.
      IF loop_key-grouped = abap_true.
        statement-options = ` grouped`.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
        RETURN.
      ENDIF.
      IF loop_key-converted = abap_true.
        message = `SUM: a work area of another type than the row type is not compiled`.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      statement-index = loop_key-level.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD set_level.
    DATA loop_key TYPE ty_loop_key.
    DATA count TYPE i.

    count = lines( context-loop_keys ).
    IF count = 0.
      RETURN.
    ENDIF.
    READ TABLE context-loop_keys INTO loop_key INDEX count.
    loop_key-level = level.
    MODIFY context-loop_keys FROM loop_key INDEX count.
  ENDMETHOD.

  METHOD freeze_condition.
    freeze_operands( EXPORTING dump = dump statement = statement id = id row = row list = list pass = `subfields`
                     CHANGING ir = ir moves = moves ).
    freeze_operands( EXPORTING dump = dump statement = statement id = id row = row list = list pass = `values`
                     CHANGING ir = ir moves = moves ).
  ENDMETHOD.

  METHOD freeze_operands.
    DATA condition_row TYPE zabap2g_ir=>ty_condition.

    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-conditions INTO condition_row INDEX id.
    CASE condition_row-kind.
      WHEN `not`.
        freeze_operands( EXPORTING dump = dump statement = statement id = condition_row-left row = row list = list
                                   pass = pass
                         CHANGING ir = ir moves = moves ).
      WHEN `and` OR `or` OR `equiv`.
        freeze_operands( EXPORTING dump = dump statement = statement id = condition_row-left row = row list = list
                                   pass = pass
                         CHANGING ir = ir moves = moves ).
        freeze_operands( EXPORTING dump = dump statement = statement id = condition_row-right row = row list = list
                                   pass = pass
                         CHANGING ir = ir moves = moves ).
      WHEN `in`.
        " the ranges table is read as it is when a row is checked, and the operand of
        " IN in WHERE is a component of the row
        RETURN.
      WHEN `compare_calc` OR `between_calc`.
        freeze_expression( EXPORTING dump = dump statement = statement id = condition_row-left condition = id
                                     row = row list = list pass = pass
                           CHANGING ir = ir moves = moves ).
        freeze_expression( EXPORTING dump = dump statement = statement id = condition_row-right condition = id
                                     row = row list = list pass = pass
                           CHANGING ir = ir moves = moves ).
        IF condition_row-kind = `between_calc`.
          freeze_expression( EXPORTING dump = dump statement = statement id = condition_row-high condition = id
                                       row = row list = list pass = pass
                             CHANGING ir = ir moves = moves ).
        ENDIF.
      WHEN OTHERS.
        condition_row-left = freeze_source( EXPORTING dump = dump statement = statement id = condition_row-left
                                                      row = row list = list pass = pass
                                            CHANGING ir = ir moves = moves ).
        IF condition_row-kind <> `initial` AND condition_row-kind <> `predicate` AND condition_row-kind <> `bound`
            AND condition_row-kind <> `assigned`.
          condition_row-right = freeze_source( EXPORTING dump = dump statement = statement id = condition_row-right
                                                         row = row list = list pass = pass
                                               CHANGING ir = ir moves = moves ).
        ENDIF.
        MODIFY ir-conditions FROM condition_row INDEX id.
    ENDCASE.
  ENDMETHOD.

  METHOD freeze_expression.
    DATA expression_row TYPE zabap2g_ir=>ty_expression.
    DATA taking TYPE zabap2g_ir=>ty_statement.
    DATA inner TYPE string.
    DATA taken TYPE abap_bool.

    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-expressions INTO expression_row INDEX id.
    inner = pass.
    " a data object next to a calculation is converted for each row it is compared with, so it is not taken as a whole
    IF pass = `values` AND condition <> 0 AND expression_row-kind <> `operand`
        AND expression_dependent( ir = ir id = id row = row ) = abap_false.
      taken = abap_true.
      inner = `once`.
    ENDIF.
    IF expression_row-source <> 0.
      expression_row-source = freeze_source( EXPORTING dump = dump statement = statement id = expression_row-source
                                                       row = row list = list pass = inner
                                             CHANGING ir = ir moves = moves ).
      MODIFY ir-expressions FROM expression_row INDEX id.
    ELSE.
      freeze_expression( EXPORTING dump = dump statement = statement id = expression_row-left condition = 0
                                   row = row list = list pass = inner
                         CHANGING ir = ir moves = moves ).
      freeze_expression( EXPORTING dump = dump statement = statement id = expression_row-right condition = 0
                                   row = row list = list pass = inner
                         CHANGING ir = ir moves = moves ).
    ENDIF.
    IF taken = abap_true.
      IF moves = 0.
        moves = zabap2g_ir=>new_list( CHANGING ir = ir ).
      ENDIF.
      taking-kind = `take`.
      taking-expression = id.
      taking-condition = condition.
      zabap2g_ir=>append_statement( EXPORTING list = moves statement = taking CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD operand_origin.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.

    origin = `fixed`.
    next = id.
    WHILE next <> 0.
      READ TABLE ir-sources INTO value INDEX next.
      CASE value-kind.
        WHEN `literal` OR `system_field`.
          RETURN.
        WHEN `variable`.
          IF value-target <> 0 OR find( val = value-name sub = `%line` ) >= 0
              OR find( val = value-name sub = `%value` ) >= 0.
            origin = `searched`.
          ELSEIF value-reference = abap_true OR find( val = value-name sub = `<` ) >= 0
              OR find( val = value-name sub = `->` ) >= 0.
            origin = `pointed`.
          ENDIF.
          RETURN.
        WHEN `component` OR `substring` OR `group` OR `structure_text`.
          next = value-base.
        WHEN OTHERS.
          origin = `computed`.
          RETURN.
      ENDCASE.
    ENDWHILE.
  ENDMETHOD.

  METHOD freeze_source.
    DATA statement_row TYPE zabap2g_dump=>ty_node.
    DATA origin TYPE string.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA frozen TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA taking TYPE zabap2g_ir=>ty_statement.
    DATA count TYPE i.

    new_id = id.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    IF value-kind = `literal` OR row_dependent( ir = ir id = id row = row ) = abap_true.
      RETURN.
    ENDIF.
    origin = operand_origin( ir = ir id = id ).
    IF value-kind = `substring`.
      " a subfield of a table expression takes its turn among the other operands
      IF ( pass = `subfields` AND origin = `searched` ) OR ( pass <> `subfields` AND origin <> `searched` ).
        RETURN.
      ENDIF.
      IF moves = 0.
        moves = zabap2g_ir=>new_list( CHANGING ir = ir ).
      ENDIF.
      taking-kind = `take`.
      taking-value = id.
      zabap2g_ir=>append_statement( EXPORTING list = moves statement = taking CHANGING ir = ir ).
      RETURN.
    ENDIF.
    IF pass = `subfields`.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO statement_row INDEX statement.
    IF origin = `fixed` AND ( pass = `once` OR ( statement_row-kind <> `Loop` AND statement_row-kind <> `For` ) ).
      RETURN.
    ENDIF.
    IF origin = `pointed` AND pass = `once`.
      RETURN.
    ENDIF.
    " a variable of its type, which takes its value before the first row
    frozen-kind = `variable`.
    frozen-type = value-type.
    frozen-length = value-length.
    frozen-decimals = value-decimals.
    frozen-structure = value-structure.
    frozen-table = value-table.
    frozen-class = value-class.
    count = lines( ir-sources ).
    frozen-name = |%operand{ count }|.
    new_id = zabap2g_ir=>add_source( EXPORTING source = frozen CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = new_id.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
    IF moves = 0.
      moves = zabap2g_ir=>new_list( CHANGING ir = ir ).
    ENDIF.
    taking-kind = `move`.
    taking-variable = new_id.
    taking-value = id.
    zabap2g_ir=>append_statement( EXPORTING list = moves statement = taking CHANGING ir = ir ).
  ENDMETHOD.

  METHOD row_dependent.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.

    dependent = abap_false.
    IF id = 0.
      RETURN.
    ENDIF.
    IF id = row.
      dependent = abap_true.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    " table_line of a structured row in WHERE: the row named through its pointer (where_component)
    IF value-kind = `variable` AND value-reference = abap_true AND row <> 0.
      READ TABLE ir-sources INTO row_source INDEX row.
      IF row_source-name = value-name.
        dependent = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    IF row_dependent( ir = ir id = value-base row = row ) = abap_true
        OR expression_dependent( ir = ir id = value-expression row = row ) = abap_true
        OR condition_dependent( ir = ir id = value-condition row = row ) = abap_true.
      dependent = abap_true.
      RETURN.
    ENDIF.
    next = value-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      IF row_dependent( ir = ir id = argument-source row = row ) = abap_true.
        dependent = abap_true.
        RETURN.
      ENDIF.
      next = argument-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD expression_dependent.
    DATA expression_row TYPE zabap2g_ir=>ty_expression.

    dependent = abap_false.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-expressions INTO expression_row INDEX id.
    IF row_dependent( ir = ir id = expression_row-source row = row ) = abap_true
        OR expression_dependent( ir = ir id = expression_row-left row = row ) = abap_true
        OR expression_dependent( ir = ir id = expression_row-right row = row ) = abap_true.
      dependent = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD condition_dependent.
    DATA condition_row TYPE zabap2g_ir=>ty_condition.

    dependent = abap_false.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-conditions INTO condition_row INDEX id.
    CASE condition_row-kind.
      WHEN `not` OR `and` OR `or` OR `equiv`.
        IF condition_dependent( ir = ir id = condition_row-left row = row ) = abap_true
            OR condition_dependent( ir = ir id = condition_row-right row = row ) = abap_true.
          dependent = abap_true.
        ENDIF.
      WHEN `compare_calc` OR `between_calc`.
        IF expression_dependent( ir = ir id = condition_row-left row = row ) = abap_true
            OR expression_dependent( ir = ir id = condition_row-right row = row ) = abap_true
            OR expression_dependent( ir = ir id = condition_row-high row = row ) = abap_true.
          dependent = abap_true.
        ENDIF.
      WHEN OTHERS.
        IF row_dependent( ir = ir id = condition_row-left row = row ) = abap_true
            OR row_dependent( ir = ir id = condition_row-right row = row ) = abap_true.
          dependent = abap_true.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD read_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA fields TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA part TYPE i.
    DATA field TYPE i.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part_row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA mode TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA table_node TYPE i.
    DATA index_node TYPE i.
    DATA from_node TYPE i.
    DATA result_node TYPE i.
    DATA target_node TYPE i.
    DATA symbol_node TYPE i.
    DATA reference_node TYPE i.
    DATA key_node TYPE i.
    DATA where_node TYPE i.
    DATA moves TYPE i.
    DATA else_unassign TYPE abap_bool.
    DATA table_key TYPE abap_bool.
    DATA binary TYPE abap_bool.
    DATA transport_all TYPE abap_bool.
    DATA no_fields TYPE abap_bool.
    DATA unsupported TYPE abap_bool.
    DATA key_names TYPE ty_strings.
    DATA key_nodes TYPE zabap2g_ir=>ty_ids.
    DATA compare_names TYPE ty_strings.
    DATA transport_names TYPE ty_strings.
    DATA items TYPE ty_strings.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.
    DATA kind TYPE string.
    DATA count TYPE i.
    DATA findings TYPE i.
    DATA id TYPE i.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA value_node TYPE i.
    DATA into_list TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA conversion TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA work TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA same TYPE abap_bool.
    DATA ok TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the additions in any order: the words set the mode in which the expressions after them are read
    LOOP AT children INTO child.
      position = position + 1.
      READ TABLE dump-nodes INTO row INDEX child.
      IF position = 3.
        table_node = child.
        CONTINUE.
      ENDIF.
      IF position < 3.
        CONTINUE.
      ENDIF.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `INDEX`.
            mode = `index`.
          WHEN `FROM`.
            mode = `from`.
          WHEN `WITH`.
            mode = `with`.
          WHEN `TABLE`.
            table_key = abap_true.
          WHEN `USING`.
            mode = `using`.
          WHEN `KEY`.
            IF mode = `with`.
              mode = `key`.
            ELSEIF mode <> `using`.
              unsupported = abap_true.
            ENDIF.
          WHEN `COMPONENTS`.
            IF mode <> `key`.
              unsupported = abap_true.
            ENDIF.
          WHEN `BINARY` OR `SEARCH`.
            binary = abap_true.
          WHEN `COMPARING`.
            mode = `comparing`.
          WHEN `TRANSPORTING`.
            mode = `transporting`.
          WHEN `ALL`.
            IF mode = `transporting`.
              transport_all = abap_true.
            ELSE.
              unsupported = abap_true.
            ENDIF.
          WHEN `NO`.
            IF mode = `transporting`.
              no_fields = abap_true.
            ELSE.
              unsupported = abap_true.
            ENDIF.
          WHEN `WHERE`.
            mode = `where`.
          WHEN `FIELDS` OR `.`.
          WHEN OTHERS.
            " CASTING and WITH KEY = dobj
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `ReadTableTarget`.
          result_node = child.
        WHEN `ComponentCond`.
          where_node = child.
        WHEN `Field` OR `SimpleName`.
          " the name of the key
          IF mode = `key` OR mode = `using`.
            key_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `Source`.
          IF mode = `index`.
            index_node = child.
          ELSEIF mode = `from`.
            from_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `ComponentCompareSimple`.
          " comp = operand, one pair after the other
          parts = zabap2g_cst=>children( dump = dump node = child ).
          LOOP AT parts INTO part.
            READ TABLE dump-nodes INTO part_row INDEX part.
            IF part_row-level = `expression` AND part_row-kind = `ComponentChainSimple`.
              name = zabap2g_cst=>concat_tokens( dump = dump node = part ).
              APPEND name TO key_names.
            ELSEIF part_row-level = `expression` AND part_row-kind = `Source`.
              APPEND part TO key_nodes.
            ELSEIF part_row-level = `expression`.
              unsupported = abap_true.
            ENDIF.
          ENDLOOP.
        WHEN `FieldSub`.
          name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          word = to_upper( name ).
          IF mode = `comparing` AND word = `TRANSPORTING`.
            " abaplint reads COMPARING c1 TRANSPORTING c2 as fields of COMPARING
            mode = `transporting`.
          ELSEIF mode = `comparing`.
            APPEND name TO compare_names.
          ELSE.
            APPEND name TO transport_names.
          ENDIF.
        WHEN `FieldOffset` OR `FieldLength`.
          " the subfield of the component in front of it
          word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          IF mode = `comparing` AND compare_names IS NOT INITIAL.
            last = lines( compare_names ).
            READ TABLE compare_names INTO name INDEX last.
            name = name && word.
            MODIFY compare_names FROM name INDEX last.
          ELSEIF mode = `transporting` AND transport_names IS NOT INITIAL.
            last = lines( transport_names ).
            READ TABLE transport_names INTO name INDEX last.
            name = name && word.
            MODIFY transport_names FROM name INDEX last.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `TransportingFields`.
          fields = zabap2g_cst=>children( dump = dump node = child ).
          LOOP AT fields INTO field.
            READ TABLE dump-nodes INTO part_row INDEX field.
            IF part_row-kind = `FieldSub`.
              name = zabap2g_cst=>concat_tokens( dump = dump node = field ).
              APPEND name TO transport_names.
            ELSEIF ( part_row-kind = `FieldOffset` OR part_row-kind = `FieldLength` )
                AND transport_names IS NOT INITIAL.
              " the subfield of the component in front of it
              word = zabap2g_cst=>concat_tokens( dump = dump node = field ).
              last = lines( transport_names ).
              READ TABLE transport_names INTO name INDEX last.
              name = name && word.
              MODIFY transport_names FROM name INDEX last.
            ELSE.
              unsupported = abap_true.
            ENDIF.
          ENDLOOP.
        WHEN OTHERS.
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF result_node <> 0.
      word = shape( dump = dump node = result_node ).
      IF word = `INTO _`.
        target_node = zabap2g_cst=>direct_child( dump = dump node = result_node level = `expression` kind = `Target` ).
      ELSEIF word = `ASSIGNING _` OR word = `ASSIGNING _ ELSE UNASSIGN`.
        symbol_node = zabap2g_cst=>direct_child( dump = dump node = result_node level = `expression`
                                                 kind = `FSTarget` ).
        IF word = `ASSIGNING _ ELSE UNASSIGN`.
          else_unassign = abap_true.
        ENDIF.
      ELSEIF word = `REFERENCE INTO _`.
        reference_node = zabap2g_cst=>direct_child( dump = dump node = result_node level = `expression`
                                                    kind = `Target` ).
      ELSEIF word = `TRANSPORTING NO FIELDS`.
        no_fields = abap_true.
      ELSE.
        unsupported = abap_true.
      ENDIF.
    ELSE.
      unsupported = abap_true.
    ENDIF.
    IF lines( key_names ) <> lines( key_nodes ).
      unsupported = abap_true.
    ENDIF.
    IF target_node = 0 AND symbol_node = 0 AND reference_node = 0 AND no_fields = abap_false.
      unsupported = abap_true.
    ENDIF.
    IF unsupported = abap_true
        OR ( index_node = 0 AND from_node = 0 AND where_node = 0 AND key_nodes IS INITIAL ).
      message = |{ text }: only READ TABLE itab INTO wa, ASSIGNING <fs>, REFERENCE INTO dref or TRANSPORTING NO FIELDS with INDEX, FROM, |
          && |WITH TABLE KEY, WITH KEY or WHERE is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " COMPARING ALL FIELDS and NO FIELDS, read as two fields each
    IF lines( compare_names ) = 2.
      READ TABLE compare_names INTO name INDEX 1.
      READ TABLE compare_names INTO word INDEX 2.
      name = to_upper( name ).
      word = to_upper( word ).
      IF word = `FIELDS` AND name = `ALL`.
        CLEAR compare_names.
        statement-options = ` compare_all`.
      ELSEIF word = `FIELDS` AND name = `NO`.
        CLEAR compare_names.
      ENDIF.
    ENDIF.

    statement-kind = `read`.
    statement-variable = built_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable <> 0 AND key_node <> 0.
      statement-variable = by_key( EXPORTING dump = dump statement = node id = statement-variable node = key_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    findings = lines( context-findings ).

    IF where_node <> 0.
      " the first row a condition selects: its operands evaluated once, before the search. label and otherwise are
      " those of the conversion into the work area, so the variable that stands for the row is value
      statement-options = statement-options && ` where`.
      IF where_condition( EXPORTING dump = dump statement = node node = where_node table = table_source-table
                          CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
      statement-value = statement-label.
      statement-label = 0.
      moves = statement-body.
      freeze_condition( EXPORTING dump = dump statement = node id = statement-condition row = statement-value
                                  list = list
                        CHANGING ir = ir moves = moves ).
      where_key( EXPORTING table = table_source-table list = list
                 CHANGING ir = ir statement = statement moves = moves ).
      statement-body = moves.
    ELSE.
      " the row: its line number, a work area or the key row
      ok = read_row( EXPORTING dump = dump node = node list = list declare = list table = table_source-table
                               index_node = index_node from_node = from_node key_names = key_names
                               key_nodes = key_nodes table_key = table_key binary = binary
                     CHANGING statement = statement ir = ir context = context ).
      IF ok = abap_false.
        RETURN.
      ENDIF.
    ENDIF.

    " ASSIGNING <fs> and REFERENCE INTO dref: the field symbol or the reference points at the row found
    IF symbol_node <> 0 OR reference_node <> 0.
      IF compare_names IS NOT INITIAL OR transport_names IS NOT INITIAL.
        message = |{ text }: COMPARING and TRANSPORTING with ASSIGNING and REFERENCE INTO are not compiled|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF symbol_node <> 0.
        statement-target = field_symbol_target( EXPORTING dump = dump statement = node node = symbol_node list = list
                                                CHANGING ir = ir context = context ).
      ELSE.
        statement-target = reference_target( EXPORTING dump = dump statement = node node = reference_node list = list
                                             CHANGING ir = ir context = context ).
      ENDIF.
      IF statement-target = 0.
        RETURN.
      ENDIF.
      statement-options = statement-options && ` assigning`.
      IF else_unassign = abap_true.
        statement-options = statement-options && ` unassign`.
      ENDIF.
      flow_pointer( EXPORTING dump = dump target = statement-target table = table_source-table
                    CHANGING ir = ir context = context ).
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.

    " the result: the work area, copied or converted, and the components compared and taken
    IF target_node <> 0 AND no_fields = abap_false.
      statement-target = work_target( EXPORTING dump = dump statement = node node = target_node list = list
                                      CHANGING ir = ir context = context ).
      IF statement-target = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO work INDEX statement-target.
      same = abap_false.
      IF work-kind = `substring`.
        same = abap_false.
      ELSEIF table-row_type = `structure`.
        IF work-type = `structure`.
          same = compatible( ir = ir a = table-row_structure b = work-structure ).
        ENDIF.
      ELSEIF work-type = table-row_type AND work-length = table-row_length AND work-decimals = table-row_decimals
          AND work-table = table-row_table.
        same = abap_true.
      ENDIF.
      IF same = abap_false.
        " a table row into a table work area of another type is moved as tables are (table_move); a table and
        " another kind is a syntax error
        IF ( work-type = `table` AND table-row_type <> `table` ) OR ( work-type <> `table` AND table-row_type = `table` )
            OR compare_names IS NOT INITIAL
            OR transport_names IS NOT INITIAL OR find( val = statement-options sub = ` compare_all` ) >= 0.
          message = |{ text }: a work area of another type than the row type of the table is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        " the row found moved into the work area, a variable of the list otherwise
        CLEAR new_row.
        new_row-kind = `variable`.
        new_row-type = table-row_type.
        new_row-length = table-row_length.
        new_row-decimals = table-row_decimals.
        new_row-structure = table-row_structure.
        new_row-table = table-row_table.
        count = lines( ir-sources ).
        new_row-name = |%found{ count }|.
        statement-label = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
        IF table-row_type = `structure` OR work-type = `structure`.
          READ TABLE ir-sources INTO new_row INDEX statement-label.
          message = structure_move( ir = ir target = work value = new_row ).
          IF message IS NOT INITIAL.
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
          ENDIF.
        ENDIF.
        statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
        IF work-type = `table`.
          message = table_move( EXPORTING target = statement-target value = statement-label
                                          list = statement-otherwise exact = abap_false
                                CHANGING ir = ir ).
          IF message IS NOT INITIAL.
            message = |{ text }: { message }|.
            not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
            RETURN.
          ENDIF.
        ELSE.
          CLEAR conversion.
          conversion-kind = `move`.
          conversion-variable = statement-target.
          conversion-value = statement-label.
          zabap2g_ir=>append_statement( EXPORTING list = statement-otherwise statement = conversion CHANGING ir = ir ).
        ENDIF.
      ENDIF.
    ENDIF.
    " the components of COMPARING, then of TRANSPORTING, as arguments compare and transport of the work area
    IF statement-target <> 0.
      LOOP AT compare_names INTO name.
        kind = |compare { name }|.
        APPEND kind TO items.
      ENDLOOP.
      IF transport_all = abap_false.
        LOOP AT transport_names INTO name.
          kind = |transport { name }|.
          APPEND kind TO items.
        ENDLOOP.
      ENDIF.
    ENDIF.
    LOOP AT items INTO kind.
      position = find( val = kind sub = ` ` ).
      name = kind+position.
      name = name+1.
      kind = kind+0(position).
      IF kind = `transport` AND find( val = statement-options sub = ` transporting` ) < 0.
        statement-options = statement-options && ` transporting`.
      ENDIF.
      split_component( EXPORTING text = name CHANGING path = path offset = offset length = length ).
      IF offset IS NOT INITIAL OR length IS NOT INITIAL.
        " a subfield of a flat character-like component, with its offset and length behind the component
        CLEAR names.
        APPEND name TO names.
        id = statement-target.
        IF component_arguments( EXPORTING dump = dump statement = node names = names kind = kind
                                          table = table_source-table source = id
                                CHANGING ir = ir context = context row = statement ) = abap_false.
          RETURN.
        ENDIF.
        CONTINUE.
      ENDIF.
      component = zabap2g_ir=>key_component( ir = ir table = table_source-table path = path ).
      " a table, or a structure that holds one, is compared by the comparator of its type (row_comparisons) and
      " taken as tables are moved (read_table)
      IF component-structure = 0.
        message = |{ text }: the component { name } of COMPARING or TRANSPORTING is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      link = statement-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = statement-target CHANGING ir = ir first = link ).
      statement-arguments = link.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = |{ kind } { path }|.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDLOOP.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD table_function.
    DATA param TYPE i.
    DATA argument TYPE i.
    DATA chain TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA designators TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA expression_node TYPE i.
    DATA list TYPE i.
    DATA table_id TYPE i.
    DATA declare TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA ok TYPE abap_bool.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA read TYPE zabap2g_ir=>ty_statement.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA chained TYPE abap_bool.
    DATA before TYPE i.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    IF context-where_row <> 0.
      message = |{ text }: { name }( ) in a condition of WHERE is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " the argument: a table, a variable, a component or what other table expressions give, with the table expression
    " that is asked for behind it
    param = zabap2g_cst=>first_expression( dump = dump node = node kind = `MethodCallParam` ).
    argument = function_argument( dump = dump param = param name = `val` ).
    chain = 0.
    IF argument <> 0.
      children = zabap2g_cst=>children( dump = dump node = argument ).
      IF lines( children ) = 1.
        chain = zabap2g_cst=>direct_child( dump = dump node = argument level = `expression` kind = `FieldChain` ).
      ENDIF.
    ENDIF.
    IF chain <> 0.
      children = chain_parts( dump = dump chain = chain ).
      LOOP AT children INTO child.
        READ TABLE dump-nodes INTO row INDEX child.
        IF expression_node <> 0.
          " one in front of the last one: a row that the chain goes on from
          APPEND expression_node TO designators.
          chained = abap_true.
          expression_node = 0.
        ENDIF.
        IF row-level = `expression` AND row-kind = `TableExpression`.
          expression_node = child.
        ELSE.
          APPEND child TO designators.
        ENDIF.
      ENDLOOP.
    ENDIF.
    IF expression_node = 0 OR designators IS INITIAL.
      message = |{ text }: only { name }( ) of a table expression on a table variable or a table component is |
          && |compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " a row in front that does not exist raises nothing
    IF chained = abap_true.
      context-place = `exists`.
    ENDIF.
    table_id = designator( EXPORTING dump = dump statement = statement children = designators field_kind = `SourceField`
                                     whole = abap_true
                           CHANGING ir = ir context = context ).
    CLEAR context-place.
    IF table_id = 0.
      RETURN.
    ENDIF.
    IF table_id <> -1.
      READ TABLE ir-sources INTO table_source INDEX table_id.
    ENDIF.
    IF table_id = -1 OR table_source-type <> `table` OR table_source-kind = `substring`.
      message = |{ text }: only a table variable or a table component is compiled as the table yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the list of the function: the row searched as READ TABLE ... TRANSPORTING NO FIELDS searches it
    list = zabap2g_ir=>new_list( CHANGING ir = ir ).
    read-kind = `read`.
    read-variable = table_id.
    IF name = `line_exists`.
      read-options = ` function exists`.
    ELSE.
      read-options = ` function tabix`.
    ENDIF.
    " the key row and the line number declared once, in the list of the statement, so that a call allocates nothing
    declare = context-declare.
    IF declare = 0.
      declare = list.
    ENDIF.
    before = lines( ir-sources ) + 1.
    ok = bracket_row( EXPORTING dump = dump statement = statement node = expression_node
                                what = |{ text }: in { name }( )| list = list declare = declare
                                table = table_source-table
                      CHANGING read = read ir = ir context = context ).
    IF ok = abap_false.
      RETURN.
    ENDIF.
    IF chained = abap_true.
      " the operands are evaluated also where a row in front is missing, which a method call is not yet
      LOOP AT ir-sources INTO operand FROM before.
        IF operand-kind = `call`.
          message = |{ text }: in { name }( ) of a chain, a method call inside the brackets is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ENDLOOP.
      IF read-index <> 0 AND read-body = 0.
        line_checks( EXPORTING list = list from = before CHANGING ir = ir ).
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = read CHANGING ir = ir ).
    result-kind = `table_function`.
    result-value = name.
    IF name = `line_exists`.
      result-type = `bool`.
    ELSE.
      result-type = `i`.
    ENDIF.
    result-target = list.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bracket_row.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA part TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA mode TYPE string.
    DATA message TYPE string.
    DATA unsupported TYPE abap_bool.
    DATA key_nodes TYPE zabap2g_ir=>ty_ids.
    DATA key_names TYPE ty_strings.
    DATA index_node TYPE i.
    DATA table_source TYPE zabap2g_ir=>ty_source.

    ok = abap_false.
    " the row: a line number, or the components of a free key, also after KEY or TABLE KEY and the name of a key
    parts = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT parts INTO part.
      READ TABLE dump-nodes INTO row INDEX part.
      IF row-level = `token`.
        word = zabap2g_cst=>concat_tokens( dump = dump node = part ).
        word = to_upper( word ).
        CASE word.
          WHEN `[` OR `]` OR `TABLE` OR `KEY` OR `COMPONENTS` OR `=`.
          WHEN `INDEX`.
            mode = `index`.
          WHEN OTHERS.
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `SimpleName`.
          " the name of the key
          read-variable = by_key( EXPORTING dump = dump statement = statement id = read-variable node = part
                                  CHANGING ir = ir context = context ).
          IF read-variable = 0.
            RETURN.
          ENDIF.
        WHEN `ComponentChainSimple`.
          word = zabap2g_cst=>concat_tokens( dump = dump node = part ).
          APPEND word TO key_names.
        WHEN `Source`.
          IF mode = `index` OR key_names IS INITIAL.
            index_node = part.
          ELSE.
            APPEND part TO key_nodes.
          ENDIF.
        WHEN OTHERS.
          " a component named dynamically
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF lines( key_names ) <> lines( key_nodes ) OR ( index_node <> 0 AND key_names IS NOT INITIAL )
        OR ( index_node = 0 AND key_names IS INITIAL ).
      unsupported = abap_true.
    ENDIF.
    IF unsupported = abap_true.
      message = |{ what }, only a line number or a free key of components is compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    READ TABLE ir-sources INTO table_source INDEX read-variable.
    ok = read_row( EXPORTING dump = dump node = statement list = list declare = declare table = table_source-table
                             index_node = index_node from_node = 0 key_names = key_names key_nodes = key_nodes
                             table_key = abap_false binary = abap_false
                   CHANGING statement = read ir = ir context = context ).
  ENDMETHOD.

  METHOD table_line.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA read TYPE zabap2g_ir=>ty_statement.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA line TYPE zabap2g_ir=>ty_source.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA what TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA list TYPE i.
    DATA declare TYPE i.
    DATA count TYPE i.
    DATA before TYPE i.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
    what = |{ text }: in a table expression|.
    READ TABLE ir-sources INTO table_source INDEX base.
    IF table_source-type <> `table` OR context-declare = 0.
      message = |{ text }: a table expression is compiled only on a table yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    list = zabap2g_ir=>new_list( CHANGING ir = ir ).
    declare = context-declare.
    read-kind = `read`.
    read-variable = base.
    read-options = | function { mode }|.
    before = lines( ir-sources ) + 1.
    IF bracket_row( EXPORTING dump = dump statement = statement node = node what = what list = list
                              declare = declare table = table_source-table
                    CHANGING read = read ir = ir context = context ) = abap_false.
      RETURN.
    ENDIF.
    " the row can be searched more often than it is written, which a method must not notice
    LOOP AT ir-sources INTO operand FROM before.
      IF operand-kind = `call`.
        message = |{ what }, a method call inside the brackets is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDLOOP.
    " the table expressions in the brackets before the search of the row in front of them, which sets sy-tabix
    IF mode <> `line` AND read-index <> 0 AND read-body = 0.
      line_checks( EXPORTING list = list from = before CHANGING ir = ir ).
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = read CHANGING ir = ir ).
    line-kind = `variable`.
    line-type = table-row_type.
    line-length = table-row_length.
    line-decimals = table-row_decimals.
    line-structure = table-row_structure.
    line-table = table-row_table.
    count = lines( ir-sources ).
    line-name = |%line{ count }|.
    line-base = base.
    line-target = list.
    id = zabap2g_ir=>add_source( EXPORTING source = line CHANGING ir = ir ).
    " the function that searches the row, declared once, behind those of the table expressions in its brackets
    declaration-kind = `line_function`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = declare statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD line_target.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.

    READ TABLE ir-sources INTO source INDEX line.
    READ TABLE ir-sources INTO table_source INDEX source-base.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    table-written = abap_true.
    MODIFY ir-tables FROM table INDEX table_source-table.
    source-name = |<{ source-name }>|.
    source-base = line.
    source-target = 0.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD line_pointed.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA id TYPE i.

    id = line_table( ir = ir value = value ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-tables INTO table INDEX id.
    table-pointed = abap_true.
    MODIFY ir-tables FROM table INDEX id.
  ENDMETHOD.

  METHOD line_table.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.

    table = 0.
    READ TABLE ir-sources INTO source INDEX value.
    IF find( val = source-name sub = `<%line` ) <> 0 OR find( val = source-name sub = `->*` ) > 0.
      RETURN.
    ENDIF.
    " up to the field symbol, then the row it points at and the table of it
    WHILE source-kind <> `variable`.
      next = source-base.
      READ TABLE ir-sources INTO source INDEX next.
    ENDWHILE.
    next = source-base.
    READ TABLE ir-sources INTO source INDEX next.
    next = source-base.
    READ TABLE ir-sources INTO source INDEX next.
    table = source-table.
  ENDMETHOD.

  METHOD line_target_slots.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA targets TYPE zabap2g_ir=>ty_ids.
    DATA base TYPE i.
    DATA called TYPE abap_bool.

    called = abap_false.
    LOOP AT ir-sources INTO source FROM from.
      IF source-kind = `call`.
        called = abap_true.
      ELSEIF source-kind = `variable` AND find( val = source-name sub = `<%line` ) = 0
          AND find( val = source-name sub = `->*` ) < 0.
        APPEND source-base TO targets.
      ENDIF.
    ENDLOOP.
    IF called = abap_false.
      RETURN.
    ENDIF.
    LOOP AT targets INTO base.
      READ TABLE ir-sources INTO row INDEX base.
      READ TABLE ir-sources INTO table_source INDEX row-base.
      READ TABLE ir-tables INTO table INDEX table_source-table.
      table-pointed = abap_true.
      MODIFY ir-tables FROM table INDEX table_source-table.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_table_line.
    DATA rest TYPE string.

    line = abap_false.
    IF find( val = name sub = `%line` ) <> 0.
      RETURN.
    ENDIF.
    IF whole = abap_true.
      rest = name+5.
      line = is_digits( rest ).
      RETURN.
    ENDIF.
    line = abap_true.
  ENDMETHOD.

  METHOD read_row.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA conversion TYPE zabap2g_ir=>ty_statement.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA count TYPE i.
    DATA id TYPE i.
    DATA position TYPE i.
    DATA value_node TYPE i.
    DATA into_list TYPE i.
    DATA findings TYPE i.
    DATA before TYPE i.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA name TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.
    DATA kind TYPE string.

    ok = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    READ TABLE ir-tables INTO table_row INDEX table.
    findings = lines( context-findings ).
    IF index_node <> 0.
      statement-options = statement-options && ` index`.
      IF is_arithmetic( dump = dump node = index_node ) = abap_true.
        statement-index = int_calculation( EXPORTING dump = dump statement = node node = index_node
                                           CHANGING ir = ir context = context ).
      ELSE.
        before = lines( ir-sources ) + 1.
        statement-index = source( EXPORTING dump = dump statement = node node = index_node what = `index`
                                  CHANGING ir = ir context = context ).
        READ TABLE ir-sources INTO value INDEX statement-index.
        IF statement-index <> 0 AND value-type <> `i`.
          " converted to i only where the table has rows
          CLEAR new_row.
          new_row-kind = `variable`.
          new_row-type = `i`.
          count = lines( ir-sources ).
          new_row-name = |%index{ count }|.
          id = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
          CLEAR declaration.
          declaration-kind = `data`.
          declaration-variable = id.
          zabap2g_ir=>append_statement( EXPORTING list = declare statement = declaration CHANGING ir = ir ).
          statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
          CLEAR conversion.
          conversion-kind = `move`.
          conversion-variable = id.
          conversion-value = statement-index.
          zabap2g_ir=>append_statement( EXPORTING list = statement-body statement = conversion CHANGING ir = ir ).
          statement-index = id.
          line_checks( EXPORTING list = list from = before CHANGING ir = ir ).
        ENDIF.
      ENDIF.
      IF statement-index = 0.
        RETURN.
      ENDIF.
    ELSEIF from_node <> 0.
      statement-options = statement-options && ` from`.
      statement-value = row_operand( EXPORTING dump = dump statement = node node = from_node
                                               table = table
                                     CHANGING ir = ir context = context ).
      IF statement-value = 0.
        RETURN.
      ENDIF.
    ELSE.
      IF table_key = abap_true.
        statement-options = statement-options && ` key`.
      ELSE.
        statement-options = statement-options && ` free`.
      ENDIF.
      IF binary = abap_true.
        statement-options = statement-options && ` binary`.
      ENDIF.
      " the key row, a variable of the row type
      CLEAR new_row.
      new_row-kind = `variable`.
      new_row-type = table_row-row_type.
      new_row-length = table_row-row_length.
      new_row-decimals = table_row-row_decimals.
      new_row-structure = table_row-row_structure.
      new_row-table = table_row-row_table.
      count = lines( ir-sources ).
      new_row-name = |%key{ count }|.
      statement-value = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
      CLEAR declaration.
      declaration-kind = `data`.
      declaration-variable = statement-value.
      zabap2g_ir=>append_statement( EXPORTING list = declare statement = declaration CHANGING ir = ir ).
      position = 0.
      LOOP AT key_names INTO name.
        position = position + 1.
        READ TABLE key_nodes INTO value_node INDEX position.
        split_component( EXPORTING text = name CHANGING path = path offset = offset length = length ).
        component = zabap2g_ir=>key_component( ir = ir table = table path = path ).
        IF component-structure = 0
            OR ( component-type = `table` AND table_key = abap_true )
            OR ( component-type = `structure` AND zabap2g_ir=>has_tables( ir = ir structure = component-nested ) = abap_true ).
          message = |{ text }: the key component { name } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        id = path_source( EXPORTING base = statement-value path = path offset = offset length = length
                          CHANGING ir = ir ).
        IF id = 0.
          message = |{ text }: the key component { name } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        " an arithmetic expression or a function is calculated also for an empty table, any other operand
        " converted only where the table has rows
        IF is_arithmetic( dump = dump node = value_node ) = abap_true.
          into_list = list.
        ELSE.
          IF statement-body = 0.
            statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
          ENDIF.
          into_list = statement-body.
        ENDIF.
        before = lines( ir-sources ) + 1.
        context-place = `key`.
        assign( EXPORTING dump = dump node = node target_node = 0 target_id = id source_node = value_node
                          inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = into_list
                CHANGING ir = ir context = context ).
        CLEAR context-place.
        IF lines( context-findings ) > findings.
          RETURN.
        ENDIF.
        IF into_list <> list.
          line_checks( EXPORTING list = list from = before CHANGING ir = ir ).
        ENDIF.
        IF offset IS INITIAL AND length IS INITIAL.
          kind = |free { path }|.
        ELSE.
          IF offset IS INITIAL.
            offset = `0`.
          ENDIF.
          IF length IS INITIAL.
            length = `0`.
          ENDIF.
          kind = |free { path } { offset } { length }|.
        ENDIF.
        link = statement-arguments.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link ).
        statement-arguments = link.
        last = lines( ir-arguments ).
        READ TABLE ir-arguments INTO argument INDEX last.
        argument-kind = kind.
        MODIFY ir-arguments FROM argument INDEX last.
      ENDLOOP.
    ENDIF.

    ok = abap_true.
  ENDMETHOD.

  METHOD line_checks.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA rows TYPE zabap2g_ir=>ty_ids.
    DATA index TYPE i.
    DATA last TYPE i.
    DATA row TYPE i.

    index = from - 1.
    LOOP AT ir-sources INTO source FROM from.
      index = index + 1.
      IF is_table_line( name = source-name whole = abap_true ) = abap_true.
        APPEND index TO rows.
      ELSEIF source-kind = `variable` AND find( val = source-name sub = `%value` ) = 0.
        " VALUE searches the rows of the table expressions in it itself, those it needs
        last = lines( rows ).
        WHILE last > 0.
          READ TABLE rows INTO row INDEX last.
          IF row < source-component.
            EXIT.
          ENDIF.
          DELETE rows INDEX last.
          last = last - 1.
        ENDWHILE.
        APPEND index TO rows.
      ENDIF.
    ENDLOOP.
    LOOP AT rows INTO index.
      statement-kind = `line_check`.
      statement-variable = index.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    ENDLOOP.
  ENDMETHOD.

  METHOD path_source.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA sub TYPE zabap2g_ir=>ty_source.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA position TYPE i.
    DATA found TYPE abap_bool.
    DATA size TYPE i.
    DATA start TYPE i.

    id = base.
    IF path <> `table_line`.
      SPLIT path AT `-` INTO TABLE names.
      LOOP AT names INTO name.
        READ TABLE ir-sources INTO base_source INDEX id.
        IF base_source-type <> `structure`.
          id = 0.
          RETURN.
        ENDIF.
        position = 0.
        found = abap_false.
        LOOP AT ir-components INTO component.
          IF component-structure = base_source-structure.
            position = position + 1.
            IF component-name = name.
              found = abap_true.
              EXIT.
            ENDIF.
          ENDIF.
        ENDLOOP.
        IF found = abap_false.
          id = 0.
          RETURN.
        ENDIF.
        id = component_source( EXPORTING base = id component = component position = position CHANGING ir = ir ).
      ENDLOOP.
    ENDIF.
    IF offset IS INITIAL AND length IS INITIAL.
      RETURN.
    ENDIF.
    " a subfield of a flat character-like component, its bounds literals
    READ TABLE ir-sources INTO base_source INDEX id.
    CASE base_source-type.
      WHEN `c` OR `n` OR `d` OR `t`.
      WHEN OTHERS.
        id = 0.
        RETURN.
    ENDCASE.
    sub = base_source.
    sub-kind = `substring`.
    sub-name = ``.
    sub-base = id.
    sub-offset = 0.
    sub-sub_length = 0.
    start = 0.
    IF offset IS NOT INITIAL.
      start = offset.
      literal = integer_literal( offset ).
      sub-offset = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
    ENDIF.
    size = base_source-length.
    IF base_source-type = `d`.
      size = 8.
    ELSEIF base_source-type = `t`.
      size = 6.
    ENDIF.
    IF length IS NOT INITIAL.
      size = length.
      literal = integer_literal( length ).
      sub-sub_length = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
    ELSE.
      size = size - start.
    ENDIF.
    sub-length = size.
    IF base_source-type <> `c`.
      sub-type = `n`.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = sub CHANGING ir = ir ).
  ENDMETHOD.

  METHOD split_component.
    DATA rest TYPE string.
    DATA position TYPE i.

    path = to_lower( text ).
    offset = ``.
    length = ``.
    position = find( val = path sub = `(` ).
    IF position >= 0.
      rest = path+position.
      path = path+0(position).
      position = find( val = rest sub = `)` ).
      position = position - 1.
      length = rest+1(position).
    ENDIF.
    position = find( val = path sub = `+` ).
    IF position >= 0.
      rest = path+position.
      path = path+0(position).
      offset = rest+1.
    ENDIF.
  ENDMETHOD.

  METHOD modify_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA position TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA mode TYPE string.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA table_node TYPE i.
    DATA from_node TYPE i.
    DATA index_node TYPE i.
    DATA where_node TYPE i.
    DATA key_node TYPE i.
    DATA table_word TYPE abap_bool.
    DATA unsupported TYPE abap_bool.
    DATA names TYPE ty_strings.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA conversions TYPE i.
    DATA work TYPE i.
    DATA current TYPE abap_bool.
    DATA symbol_node TYPE i.
    DATA reference_node TYPE i.
    DATA else_unassign TYPE abap_bool.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the additions in any order: the words set the mode in which the expressions after them are read
    LOOP AT children INTO child.
      position = position + 1.
      IF position = 1.
        CONTINUE.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `TABLE`.
            table_word = abap_true.
          WHEN `FROM`.
            mode = `from`.
          WHEN `INDEX`.
            mode = `index`.
          WHEN `TRANSPORTING`.
            mode = `transporting`.
          WHEN `WHERE`.
            mode = `where`.
          WHEN `USING`.
            mode = `using`.
          WHEN `KEY`.
            IF mode <> `using`.
              unsupported = abap_true.
            ENDIF.
          WHEN `ASSIGNING`.
            mode = `assigning`.
          WHEN `REFERENCE`.
            mode = `reference`.
          WHEN `INTO`.
            IF mode <> `reference`.
              unsupported = abap_true.
            ENDIF.
          WHEN `ELSE`.
          WHEN `UNASSIGN`.
            else_unassign = abap_true.
          WHEN `.`.
          WHEN OTHERS.
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Target`.
          IF table_node = 0 AND mode IS INITIAL.
            table_node = child.
          ELSEIF mode = `reference` AND reference_node = 0.
            reference_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `FSTarget`.
          IF mode = `assigning` AND symbol_node = 0.
            symbol_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `Source`.
          IF mode = `from`.
            from_node = child.
          ELSEIF mode = `index`.
            index_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `SimpleName`.
          IF mode = `using`.
            key_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `ComponentChainSimple`.
          IF mode = `transporting`.
            name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
            APPEND name TO names.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `ComponentCond`.
          IF mode = `where`.
            where_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN OTHERS.
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF table_node = 0 OR from_node = 0.
      unsupported = abap_true.
    ELSEIF table_word = abap_true AND ( index_node <> 0 OR where_node <> 0 ).
      unsupported = abap_true.
    ELSEIF where_node <> 0 AND ( index_node <> 0 OR names IS INITIAL ).
      unsupported = abap_true.
    ELSEIF where_node <> 0 AND ( symbol_node <> 0 OR reference_node <> 0 ).
      " the result additions with a single row only
      unsupported = abap_true.
    ELSEIF table_word = abap_false AND index_node = 0 AND where_node = 0.
      " the short form: the current row of the innermost LOOP over the table
      current = abap_true.
    ENDIF.
    IF unsupported = abap_true.
      message = |{ text }: only MODIFY itab FROM wa [INDEX idx], MODIFY TABLE itab FROM wa, each with ASSIGNING or |
          && |REFERENCE INTO, and MODIFY itab FROM wa TRANSPORTING ... WHERE ... are compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    statement-kind = `modify`.
    statement-variable = table_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable <> 0 AND key_node <> 0.
      statement-variable = by_key( EXPORTING dump = dump statement = node id = statement-variable node = key_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    " the row: its line number, the key of the work area or the condition
    IF index_node <> 0.
      statement-options = ` index`.
      conversions = statement-otherwise.
      statement-index = position_operand( EXPORTING dump = dump statement = node node = index_node list = list
                                          CHANGING ir = ir context = context conversions = conversions ).
      statement-otherwise = conversions.
      IF statement-index = 0.
        RETURN.
      ENDIF.
    ELSEIF current = abap_true.
      statement-options = ` index current`.
    ELSEIF table_word = abap_true.
      statement-options = ` table`.
    ELSE.
      statement-options = ` where`.
    ENDIF.
    " the work area: a whole row by its line number converted where the row exists, or calculated before; otherwise
    " compatible with the row type
    IF ( index_node <> 0 OR current = abap_true ) AND names IS INITIAL.
      context-place = `operand`.
      IF row_value( EXPORTING dump = dump statement = node node = from_node table = table_source-table
                    CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
    ELSE.
      statement-value = row_operand( EXPORTING dump = dump statement = node node = from_node
                                               table = table_source-table
                                     CHANGING ir = ir context = context ).
      IF statement-value = 0.
        RETURN.
      ENDIF.
    ENDIF.
    IF names IS NOT INITIAL.
      statement-options = statement-options && ` transporting`.
      work = statement-value.
      IF component_arguments( EXPORTING dump = dump statement = node names = names kind = `transport`
                                        table = table_source-table source = work
                              CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
    ENDIF.
    IF where_node <> 0.
      IF where_condition( EXPORTING dump = dump statement = node node = where_node table = table_source-table
                          CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
      conversions = statement-body.
      freeze_condition( EXPORTING dump = dump statement = node id = statement-condition row = statement-label
                                  list = list
                        CHANGING ir = ir moves = conversions ).
      where_key( EXPORTING table = table_source-table list = list
                 CHANGING ir = ir statement = statement moves = conversions ).
      statement-body = conversions.
    ENDIF.
    " ASSIGNING <fs> and REFERENCE INTO dref: the field symbol or the reference points at the row changed
    IF symbol_node <> 0 OR reference_node <> 0.
      IF result_argument( EXPORTING dump = dump node = node list = list symbol_node = symbol_node
                                    reference_node = reference_node else_unassign = else_unassign
                                    table = table_source-table
                          CHANGING ir = ir context = context statement = statement ) = abap_false.
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD delete_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA part TYPE i.
    DATA position TYPE i.
    DATA last TYPE i.
    DATA count TYPE i.
    DATA findings TYPE i.
    DATA id TYPE i.
    DATA value_node TYPE i.
    DATA into_list TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA part_row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA mode TYPE string.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.
    DATA table_node TYPE i.
    DATA from_node TYPE i.
    DATA to_node TYPE i.
    DATA step_node TYPE i.
    DATA index_node TYPE i.
    DATA where_node TYPE i.
    DATA key_node TYPE i.
    DATA table_word TYPE abap_bool.
    DATA current TYPE abap_bool.
    DATA adjacent TYPE abap_bool.
    DATA compare_all TYPE abap_bool.
    DATA unsupported TYPE abap_bool.
    DATA names TYPE ty_strings.
    DATA key_names TYPE ty_strings.
    DATA key_nodes TYPE zabap2g_ir=>ty_ids.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA conversions TYPE i.
    DATA work TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " the additions in any order: the words set the mode in which the expressions after them are read
    LOOP AT children INTO child.
      position = position + 1.
      IF position = 1.
        CONTINUE.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `TABLE`.
            IF table_node = 0.
              table_word = abap_true.
            ENDIF.
          WHEN `ADJACENT` OR `DUPLICATES`.
            adjacent = abap_true.
          WHEN `FROM`.
            mode = `from`.
          WHEN `TO`.
            mode = `to`.
          WHEN `STEP`.
            mode = `step`.
          WHEN `INDEX`.
            mode = `index`.
          WHEN `WHERE`.
            mode = `where`.
          WHEN `WITH`.
            mode = `key`.
          WHEN `USING`.
            mode = `using`.
          WHEN `KEY`.
            IF mode <> `key` AND mode <> `using`.
              unsupported = abap_true.
            ENDIF.
          WHEN `COMPONENTS`.
            IF mode <> `key`.
              unsupported = abap_true.
            ENDIF.
          WHEN `COMPARING`.
            mode = `comparing`.
          WHEN `ALL` OR `FIELDS`.
            IF mode = `comparing`.
              compare_all = abap_true.
            ELSE.
              unsupported = abap_true.
            ENDIF.
          WHEN `.`.
          WHEN OTHERS.
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Target`.
          IF table_node = 0.
            table_node = child.
            mode = ``.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `Source`.
          CASE mode.
            WHEN `from`.
              from_node = child.
            WHEN `to`.
              to_node = child.
            WHEN `step`.
              step_node = child.
            WHEN `index`.
              index_node = child.
            WHEN OTHERS.
              unsupported = abap_true.
          ENDCASE.
        WHEN `ComponentCond`.
          IF mode = `where`.
            where_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `SimpleName`.
          " the name of the key
          IF mode = `key` OR mode = `using`.
            key_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `ComponentCompare`.
          " comp = operand of WITH TABLE KEY
          IF mode <> `key`.
            unsupported = abap_true.
          ENDIF.
          parts = zabap2g_cst=>children( dump = dump node = child ).
          LOOP AT parts INTO part.
            READ TABLE dump-nodes INTO part_row INDEX part.
            IF part_row-level = `expression` AND part_row-kind = `ComponentChainSimple`.
              name = zabap2g_cst=>concat_tokens( dump = dump node = part ).
              APPEND name TO key_names.
            ELSEIF part_row-level = `expression` AND part_row-kind = `Source`.
              APPEND part TO key_nodes.
            ELSEIF part_row-level = `expression` AND part_row-kind = `CompareOperator`.
              IF zabap2g_cst=>concat_tokens( dump = dump node = part ) <> `=`.
                unsupported = abap_true.
              ENDIF.
            ELSE.
              unsupported = abap_true.
            ENDIF.
          ENDLOOP.
        WHEN `SimpleFieldChain2`.
          IF mode = `comparing`.
            name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
            APPEND name TO names.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `FieldOffset` OR `FieldLength`.
          " the subfield of the component of COMPARING in front of it
          last = lines( names ).
          IF mode = `comparing` AND last > 0.
            READ TABLE names INTO name INDEX last.
            word = zabap2g_cst=>concat_tokens( dump = dump node = child ).
            name = name && word.
            MODIFY names FROM name INDEX last.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN OTHERS.
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF table_node = 0 OR lines( key_names ) <> lines( key_nodes ).
      unsupported = abap_true.
    ELSEIF adjacent = abap_true.
      IF table_word = abap_true OR from_node <> 0 OR to_node <> 0 OR step_node <> 0 OR index_node <> 0 OR where_node <> 0.
        unsupported = abap_true.
      ENDIF.
    ELSEIF table_word = abap_true.
      IF ( from_node = 0 AND key_nodes IS INITIAL ) OR ( from_node <> 0 AND key_nodes IS NOT INITIAL )
          OR to_node <> 0 OR step_node <> 0 OR index_node <> 0 OR where_node <> 0.
        unsupported = abap_true.
      ENDIF.
    ELSEIF index_node <> 0.
      IF from_node <> 0 OR to_node <> 0 OR step_node <> 0 OR where_node <> 0.
        unsupported = abap_true.
      ENDIF.
    ELSEIF from_node = 0 AND to_node = 0 AND step_node = 0 AND where_node = 0.
      " the short form, of a LOOP: with a key it can only be an internal table that is meant
      IF key_node = 0.
        unsupported = abap_true.
      ELSE.
        current = abap_true.
      ENDIF.
    ENDIF.
    IF unsupported = abap_true OR ( key_nodes IS NOT INITIAL AND table_word = abap_false ).
      message = |{ text }: only DELETE itab INDEX idx, DELETE TABLE itab FROM wa or WITH TABLE KEY, DELETE itab with |
          && |FROM, TO, STEP or WHERE and DELETE ADJACENT DUPLICATES are compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    statement-kind = `delete`.
    statement-variable = table_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable <> 0 AND key_node <> 0.
      statement-variable = by_key( EXPORTING dump = dump statement = node id = statement-variable node = key_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    IF index_node <> 0 OR table_word = abap_true OR current = abap_true.
      delete_in_loop( EXPORTING deleted = table_source-table CHANGING ir = ir context = context ).
    ENDIF.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    findings = lines( context-findings ).

    IF adjacent = abap_true.
      " the components compared, the key without COMPARING
      statement-options = ` adjacent`.
      IF compare_all = abap_true.
        statement-options = statement-options && ` compare_all`.
      ENDIF.
      work = statement-variable.
      IF component_arguments( EXPORTING dump = dump statement = node names = names kind = `compare`
                                        table = table_source-table source = work
                              CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
    ELSEIF table_word = abap_true AND from_node <> 0.
      statement-options = ` table from`.
      statement-value = row_operand( EXPORTING dump = dump statement = node node = from_node
                                               table = table_source-table
                                     CHANGING ir = ir context = context ).
      IF statement-value = 0.
        RETURN.
      ENDIF.
    ELSEIF table_word = abap_true.
      " the key row, a variable of the row type, takes the operands converted to its components before the search,
      " in an empty table too: an arithmetic expression in the list, any other operand by the conversions
      statement-options = ` table key`.
      CLEAR new_row.
      new_row-kind = `variable`.
      new_row-type = table-row_type.
      new_row-length = table-row_length.
      new_row-decimals = table-row_decimals.
      new_row-structure = table-row_structure.
      new_row-table = table-row_table.
      count = lines( ir-sources ).
      new_row-name = |%key{ count }|.
      statement-value = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
      CLEAR declaration.
      declaration-kind = `data`.
      declaration-variable = statement-value.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
      position = 0.
      LOOP AT key_names INTO name.
        position = position + 1.
        READ TABLE key_nodes INTO value_node INDEX position.
        split_component( EXPORTING text = name CHANGING path = path offset = offset length = length ).
        component = zabap2g_ir=>key_component( ir = ir table = table_source-table path = path ).
        IF component-structure = 0 OR component-type = `table` OR offset IS NOT INITIAL OR length IS NOT INITIAL
            OR ( component-type = `structure` AND zabap2g_ir=>has_tables( ir = ir structure = component-nested ) = abap_true ).
          message = |{ text }: the key component { name } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        id = path_source( EXPORTING base = statement-value path = path offset = offset length = length
                          CHANGING ir = ir ).
        IF id = 0.
          message = |{ text }: the key component { name } is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        IF is_arithmetic( dump = dump node = value_node ) = abap_true.
          into_list = list.
        ELSE.
          IF statement-otherwise = 0.
            statement-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
          ENDIF.
          into_list = statement-otherwise.
        ENDIF.
        context-place = `operand`.
        assign( EXPORTING dump = dump node = node target_node = 0 target_id = id source_node = value_node
                          inline_node = 0 operator = `=` exact = abap_false calculation = abap_false list = into_list
                CHANGING ir = ir context = context ).
        IF lines( context-findings ) > findings.
          RETURN.
        ENDIF.
      ENDLOOP.
    ELSEIF current = abap_true.
      statement-options = ` index current`.
    ELSEIF index_node <> 0.
      statement-options = ` index`.
      conversions = statement-otherwise.
      statement-index = position_operand( EXPORTING dump = dump statement = node node = index_node list = list
                                          CHANGING ir = ir context = context conversions = conversions ).
      statement-otherwise = conversions.
      IF statement-index = 0.
        RETURN.
      ENDIF.
    ELSE.
      " the rows of an interval, with or without a condition
      statement-options = ` lines`.
      IF from_node <> 0.
        conversions = statement-otherwise.
        id = position_operand( EXPORTING dump = dump statement = node node = from_node list = list
                               CHANGING ir = ir context = context conversions = conversions ).
        statement-otherwise = conversions.
        IF id = 0.
          RETURN.
        ENDIF.
        last = statement-arguments.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
        statement-arguments = last.
        last = lines( ir-arguments ).
        READ TABLE ir-arguments INTO argument INDEX last.
        argument-kind = `from`.
        MODIFY ir-arguments FROM argument INDEX last.
      ENDIF.
      IF to_node <> 0.
        conversions = statement-otherwise.
        id = position_operand( EXPORTING dump = dump statement = node node = to_node list = list
                               CHANGING ir = ir context = context conversions = conversions ).
        statement-otherwise = conversions.
        IF id = 0.
          RETURN.
        ENDIF.
        last = statement-arguments.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
        statement-arguments = last.
        last = lines( ir-arguments ).
        READ TABLE ir-arguments INTO argument INDEX last.
        argument-kind = `to`.
        MODIFY ir-arguments FROM argument INDEX last.
      ENDIF.
      IF step_node <> 0.
        conversions = statement-otherwise.
        id = position_operand( EXPORTING dump = dump statement = node node = step_node list = list
                               CHANGING ir = ir context = context conversions = conversions ).
        statement-otherwise = conversions.
        IF id = 0.
          RETURN.
        ENDIF.
        last = statement-arguments.
        zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = last ).
        statement-arguments = last.
        last = lines( ir-arguments ).
        READ TABLE ir-arguments INTO argument INDEX last.
        argument-kind = `step`.
        MODIFY ir-arguments FROM argument INDEX last.
      ENDIF.
      IF where_node <> 0.
        statement-options = statement-options && ` where`.
        IF where_condition( EXPORTING dump = dump statement = node node = where_node table = table_source-table
                            CHANGING ir = ir context = context row = statement ) = abap_false.
          RETURN.
        ENDIF.
        conversions = statement-body.
        freeze_condition( EXPORTING dump = dump statement = node id = statement-condition row = statement-label
                                    list = list
                          CHANGING ir = ir moves = conversions ).
        where_key( EXPORTING table = table_source-table list = list
                   CHANGING ir = ir statement = statement moves = conversions ).
        statement-body = conversions.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD position_operand.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA conversion TYPE zabap2g_ir=>ty_statement.
    DATA count TYPE i.
    DATA variable TYPE i.

    IF is_arithmetic( dump = dump node = node ) = abap_true.
      id = int_calculation( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    id = source( EXPORTING dump = dump statement = statement node = node what = `index`
                 CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    IF value-type = `i` AND value-kind <> `substring`.
      RETURN.
    ENDIF.
    " converted to i by the statement, whose runtime error ends the program
    new_row-kind = `variable`.
    new_row-type = `i`.
    count = lines( ir-sources ).
    new_row-name = |%index{ count }|.
    variable = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = variable.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
    IF conversions = 0.
      conversions = zabap2g_ir=>new_list( CHANGING ir = ir ).
    ENDIF.
    conversion-kind = `move`.
    conversion-variable = variable.
    conversion-value = id.
    zabap2g_ir=>append_statement( EXPORTING list = conversions statement = conversion CHANGING ir = ir ).
    id = variable.
  ENDMETHOD.

  METHOD where_condition.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA count TYPE i.
    DATA saved TYPE i.

    ok = abap_false.
    READ TABLE ir-tables INTO table_row INDEX table.
    row_source-kind = `variable`.
    row_source-type = table_row-row_type.
    row_source-length = table_row-row_length.
    row_source-decimals = table_row-row_decimals.
    row_source-structure = table_row-row_structure.
    row_source-table = table_row-row_table.
    count = lines( ir-sources ).
    row_source-name = |%where{ count }|.
    row-label = zabap2g_ir=>add_source( EXPORTING source = row_source CHANGING ir = ir ).
    saved = context-where_row.
    context-where_row = row-label.
    row-condition = condition( EXPORTING dump = dump statement = statement cond = node
                               CHANGING ir = ir context = context ).
    context-where_row = saved.
    IF row-condition <> 0.
      ok = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD where_key.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA part TYPE zabap2g_ir=>ty_source.
    DATA left TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA comparison TYPE zabap2g_ir=>ty_condition.
    DATA conversion TYPE zabap2g_ir=>ty_statement.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA found TYPE zabap2g_ir=>ty_ids.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA keys TYPE ty_strings.
    DATA paths TYPE ty_strings.
    DATA path TYPE string.
    DATA open TYPE abap_bool.
    DATA id TYPE i.
    DATA given TYPE i.
    DATA key_row TYPE i.
    DATA position TYPE i.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA row TYPE i.

    READ TABLE ir-tables INTO table_row INDEX table.
    IF table_row-kind = `standard`.
      RETURN.
    ENDIF.
    " the variable that stands for the row
    row = statement-label.
    IF statement-kind = `read`.
      row = statement-value.
    ENDIF.
    open = abap_true.
    safe_comparisons( EXPORTING ir = ir id = statement-condition CHANGING found = found open = open ).
    IF found IS INITIAL.
      RETURN.
    ENDIF.
    " the operand of each component, up to the first the condition does not give
    SPLIT table_row-keys AT ` ` INTO TABLE keys.
    LOOP AT keys INTO path.
      id = path_source( EXPORTING base = row path = path offset = `` length = `` CHANGING ir = ir ).
      IF id = 0.
        EXIT.
      ENDIF.
      READ TABLE ir-sources INTO part INDEX id.
      given = 0.
      LOOP AT found INTO id.
        READ TABLE ir-conditions INTO comparison INDEX id.
        IF given <> 0 OR comparison-kind <> `compare` OR comparison-op <> `=`.
          CONTINUE.
        ENDIF.
        READ TABLE ir-sources INTO left INDEX comparison-left.
        READ TABLE ir-sources INTO value INDEX comparison-right.
        IF left-kind = part-kind AND left-name = part-name
            AND compares_as_key( part = part value = value ) = abap_true
            AND row_dependent( ir = ir id = comparison-right row = row ) = abap_false.
          given = comparison-right.
        ENDIF.
      ENDLOOP.
      IF given = 0.
        EXIT.
      ENDIF.
      APPEND path TO paths.
      APPEND given TO values.
    ENDLOOP.
    IF paths IS INITIAL OR ( table_row-kind = `hashed` AND lines( paths ) < lines( keys ) ).
      RETURN.
    ENDIF.

    " the key row, a variable of the row type
    new_row-kind = `variable`.
    new_row-type = table_row-row_type.
    new_row-length = table_row-row_length.
    new_row-decimals = table_row-row_decimals.
    new_row-structure = table_row-row_structure.
    new_row-table = table_row-row_table.
    last = lines( ir-sources ).
    new_row-name = |%key{ last }|.
    key_row = zabap2g_ir=>add_source( EXPORTING source = new_row CHANGING ir = ir ).
    declaration-kind = `data`.
    declaration-variable = key_row.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
    link = statement-arguments.
    zabap2g_ir=>append_argument( EXPORTING source = key_row CHANGING ir = ir first = link ).
    last = lines( ir-arguments ).
    READ TABLE ir-arguments INTO argument INDEX last.
    argument-kind = `row -`.
    MODIFY ir-arguments FROM argument INDEX last.
    IF moves = 0.
      moves = zabap2g_ir=>new_list( CHANGING ir = ir ).
    ENDIF.
    LOOP AT paths INTO path.
      position = position + 1.
      READ TABLE values INTO given INDEX position.
      id = path_source( EXPORTING base = key_row path = path offset = `` length = `` CHANGING ir = ir ).
      CLEAR conversion.
      conversion-kind = `move`.
      conversion-variable = id.
      conversion-value = given.
      zabap2g_ir=>append_statement( EXPORTING list = moves statement = conversion CHANGING ir = ir ).
      zabap2g_ir=>append_argument( EXPORTING source = id CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = |key { path }|.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDLOOP.
    statement-arguments = link.
  ENDMETHOD.

  METHOD safe_comparisons.
    DATA condition_row TYPE zabap2g_ir=>ty_condition.
    DATA left TYPE zabap2g_ir=>ty_source.
    DATA right TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-conditions INTO condition_row INDEX id.
    IF condition_row-kind = `and`.
      safe_comparisons( EXPORTING ir = ir id = condition_row-left CHANGING found = found open = open ).
      IF open = abap_true.
        safe_comparisons( EXPORTING ir = ir id = condition_row-right CHANGING found = found open = open ).
      ENDIF.
      RETURN.
    ENDIF.
    IF condition_row-kind = `compare`.
      READ TABLE ir-sources INTO left INDEX condition_row-left.
      READ TABLE ir-sources INTO right INDEX condition_row-right.
      IF ( left-kind = `variable` OR left-kind = `component` )
          AND ( right-kind = `variable` OR right-kind = `component` OR right-kind = `literal`
          OR right-kind = `system_field` ).
        " one type, two texts or two numbers without a text: nothing is converted that could fail
        IF left-type = right-type
            OR ( ( left-type = `c` OR left-type = `string` ) AND ( right-type = `c` OR right-type = `string` ) )
            OR ( ( left-type = `i` OR left-type = `int8` OR left-type = `p` )
            AND ( right-type = `i` OR right-type = `int8` OR right-type = `p` ) ).
          APPEND id TO found.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    open = abap_false.
  ENDMETHOD.

  METHOD compares_as_key.
    ok = abap_false.
    CASE part-type.
      WHEN `f` OR `decfloat16` OR `decfloat34` OR `structure` OR `table`.
        RETURN.
      WHEN `c` OR `string`.
        IF value-type = `c` OR value-type = `string`.
          ok = abap_true.
        ENDIF.
        RETURN.
    ENDCASE.
    IF value-type = part-type AND value-length = part-length AND value-decimals = part-decimals
        AND value-class = part-class AND value-table = part-table.
      ok = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD where_component.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    split_component( EXPORTING text = text CHANGING path = path offset = offset length = length ).
    READ TABLE ir-sources INTO row_source INDEX context-where_row.
    id = 0.
    " the variable stands for a structured row through a pointer, so the whole row is what it points at, named as a
    " parameter passed by reference is: its components are fields of the pointer either way
    IF path = `table_line` AND row_source-type = `structure` AND offset IS INITIAL AND length IS INITIAL.
      row_source-reference = abap_true.
      id = zabap2g_ir=>add_source( EXPORTING source = row_source CHANGING ir = ir ).
      RETURN.
    ENDIF.
    id = path_source( EXPORTING base = context-where_row path = path offset = offset length = length
                      CHANGING ir = ir ).
    IF id = 0.
      message = |{ text }: this component of the row in WHERE is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD field_symbol_statement.
    DATA symbol_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    symbol_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `FieldSymbol` ).
    READ TABLE dump-nodes INTO row INDEX symbol_node.
    declaration-variable = variable_of( EXPORTING dump = dump statement = node token = row-first whole = abap_true
                                        CHANGING ir = ir context = context ).
    IF declaration-variable = 0.
      RETURN.
    ENDIF.
    declaration-kind = `data`.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD assign_statement.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA source_node TYPE i.
    DATA value_node TYPE i.
    DATA target_node TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA pointed TYPE i.

    READ TABLE dump-nodes INTO row INDEX node.
    children = zabap2g_cst=>children( dump = dump node = node ).
    statement-kind = `assign`.
    IF row-kind = `Unassign`.
      target_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `TargetFieldSymbol` ).
      statement-variable = field_symbol_target( EXPORTING dump = dump statement = node node = target_node list = list
                                                CHANGING ir = ir context = context ).
      IF statement-variable = 0.
        RETURN.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      group_change( EXPORTING source = statement-variable options = `` list = list context = context CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " ASSIGN source TO target.: CASTING, RANGE, ELSE UNASSIGN and the dynamic forms have more
    source_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `AssignSource` ).
    target_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `FSTarget` ).
    value_node = 0.
    IF source_node <> 0.
      children = zabap2g_cst=>children( dump = dump node = source_node ).
      IF lines( children ) = 1.
        READ TABLE children INTO child INDEX 1.
        READ TABLE dump-nodes INTO row INDEX child.
        IF row-level = `expression` AND row-kind = `Source`.
          value_node = child.
        ENDIF.
      ENDIF.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = to_upper( text ).
    IF lines( children ) = 7 AND find( val = text sub = ` ELSE UNASSIGN` ) > 0.
      statement-options = ` unassign`.
    ELSEIF lines( children ) <> 5.
      value_node = 0.
    ENDIF.
    IF value_node = 0 OR target_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only ASSIGN dobj TO <fs> and ASSIGN dref->* TO <fs> are compiled yet, not CASTING, RANGE or the other dynamic forms|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    context-place = `assign`.
    statement-value = whole_comparand( EXPORTING dump = dump statement = node node = value_node
                                       CHANGING ir = ir context = context ).
    CLEAR context-place.
    " ASSIGN dref->* is the dynamic form: sy-subrc 4 where dref points at no data object
    IF statement-value <> 0.
      READ TABLE ir-sources INTO value INDEX statement-value.
      IF find( val = value-name sub = `<%line` ) = 0.
        " itab[ ... ]: sy-subrc and sy-tabix tell whether the row exists
        statement-options = |{ statement-options } line|.
        pointed = line_table( ir = ir value = statement-value ).
      ELSEIF strlen( value-name ) > 3 AND find( val = value-name sub = `->*` ) = strlen( value-name ) - 3.
        statement-options = |{ statement-options } dynamic|.
      ELSEIF statement-options IS NOT INITIAL.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |{ text }: ELSE UNASSIGN is compiled only with ASSIGN dref->* and ASSIGN itab[ ... ] yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    statement-variable = field_symbol_target( EXPORTING dump = dump statement = node node = target_node list = list
                                              CHANGING ir = ir context = context ).
    IF statement-value = 0 OR statement-variable = 0.
      RETURN.
    ENDIF.
    IF pointed <> 0.
      flow_pointer( EXPORTING dump = dump target = statement-variable table = pointed
                    CHANGING ir = ir context = context ).
    ENDIF.
    IF statement-options IS NOT INITIAL
        AND bound_to_group( ir = ir source = statement-variable context = context ) = abap_true.
      " what happens where there is nothing to assign is open
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: the field symbol points at the key of a group, only ASSIGN dobj and UNASSIGN are compiled for it yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    group_change( EXPORTING source = statement-variable options = `` list = list context = context CHANGING ir = ir ).
  ENDMETHOD.

  METHOD get_reference_statement.
    DATA source_node TYPE i.
    DATA target_node TYPE i.
    DATA inline_node TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.

    source_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Source` ).
    target_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Target` ).
    IF source_node = 0 OR target_node = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only GET REFERENCE OF dobj INTO dref is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    statement-kind = `assign`.
    inline_node = zabap2g_cst=>direct_child( dump = dump node = target_node level = `expression` kind = `InlineData` ).
    IF inline_node <> 0.
      statement-variable = inline_variable( EXPORTING dump = dump statement = node node = inline_node list = list
                                            CHANGING ir = ir context = context ).
    ELSE.
      statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                   CHANGING ir = ir context = context ).
    ENDIF.
    statement-value = whole_comparand( EXPORTING dump = dump statement = node node = source_node
                                       CHANGING ir = ir context = context ).
    IF statement-variable = 0 OR statement-value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX statement-value.
    IF is_table_line( name = target_source-name whole = abap_false ) = abap_true.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: GET REFERENCE takes no table expression, only REF does|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX statement-variable.
    IF target_source-type <> `dref`.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: GET REFERENCE is compiled only into a typed data reference yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    group_change( EXPORTING source = statement-variable options = ` reference` list = list context = context
                  CHANGING ir = ir ).
  ENDMETHOD.

  METHOD reference_move.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE i.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA moved TYPE zabap2g_ir=>ty_statement.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA found TYPE zabap2g_ir=>ty_statement.
    DATA cleared TYPE zabap2g_ir=>ty_statement.
    DATA addition TYPE string.
    DATA before TYPE i.
    DATA count TYPE i.

    moved-variable = variable.
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO child INDEX 1.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level <> `expression`.
      word = upper_text( dump = dump node = child ).
    ENDIF.
    count = lines( children ).
    IF word = `REF` AND ( count = 6 OR count = 7 ).
      READ TABLE children INTO child INDEX 5.
      addition = upper_text( dump = dump node = child ).
    ENDIF.
    IF ( count = 6 AND addition = `OPTIONAL` ) OR ( count = 7 AND addition = `DEFAULT` ).
      " REF #( itab[ ... ] OPTIONAL ) or DEFAULT dref: the reference to the row where it exists
      READ TABLE children INTO inner INDEX 4.
      found-kind = `line_value`.
      found-variable = variable.
      found-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
      found-otherwise = zabap2g_ir=>new_list( CHANGING ir = ir ).
      before = lines( ir-sources ) + 1.
      moved-kind = `assign`.
      context-place = `optional_reference`.
      moved-value = whole_comparand( EXPORTING dump = dump statement = statement node = inner
                                     CHANGING ir = ir context = context ).
      CLEAR context-place.
      found-value = found_row( ir = ir from = before ).
      IF count = 6.
        cleared-kind = `clear`.
        cleared-variable = variable.
        zabap2g_ir=>append_statement( EXPORTING list = found-otherwise statement = cleared CHANGING ir = ir ).
      ELSE.
        READ TABLE children INTO child INDEX 6.
        reference_move( EXPORTING dump = dump statement = statement node = child variable = variable
                                  list = found-otherwise
                        CHANGING ir = ir context = context ).
      ENDIF.
      IF moved-value = 0 OR found-value = 0.
        RETURN.
      ENDIF.
      line_pointed( EXPORTING value = moved-value CHANGING ir = ir ).
      zabap2g_ir=>append_statement( EXPORTING list = found-body statement = moved CHANGING ir = ir ).
      zabap2g_ir=>append_statement( EXPORTING list = list statement = found CHANGING ir = ir ).
      RETURN.
    ENDIF.
    IF word = `REF` AND count = 5.
      " REF #( dobj ): a reference to dobj, as GET REFERENCE
      READ TABLE children INTO inner INDEX 4.
      moved-kind = `assign`.
      context-place = `reference`.
      moved-value = whole_comparand( EXPORTING dump = dump statement = statement node = inner
                                     CHANGING ir = ir context = context ).
      CLEAR context-place.
      IF moved-value = 0.
        RETURN.
      ENDIF.
      line_pointed( EXPORTING value = moved-value CHANGING ir = ir ).
      zabap2g_ir=>append_statement( EXPORTING list = list statement = moved CHANGING ir = ir ).
      RETURN.
    ENDIF.
    moved-kind = `move`.
    moved-value = whole_comparand( EXPORTING dump = dump statement = statement node = node
                                   CHANGING ir = ir context = context ).
    IF moved-value = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX moved-value.
    IF value-type <> `dref`.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: a data reference is moved only from REF #( dobj ) or another data reference yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = moved CHANGING ir = ir ).
  ENDMETHOD.

  METHOD field_symbol_target.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA inline_node TYPE i.
    DATA symbol_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA declaration TYPE zabap2g_ir=>ty_statement.

    inline_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `InlineFS` ).
    symbol_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `FieldSymbol` ).
    READ TABLE dump-nodes INTO row INDEX symbol_node.
    id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                      CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX statement.
    IF row-kind <> `Assign` AND row-kind <> `Unassign`
        AND bound_to_group( ir = ir source = id context = context ) = abap_true.
      text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
      message = |{ text }: the field symbol points at the key of a group, only ASSIGN dobj and UNASSIGN are compiled for it yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      id = 0.
      RETURN.
    ENDIF.
    IF inline_node = 0.
      RETURN.
    ENDIF.
    " the field symbol belongs to the whole procedure: the emitter declares it with the variables of DATA
    declaration-kind = `data`.
    declaration-variable = id.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
  ENDMETHOD.

  METHOD chain_parts.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA next_row TYPE zabap2g_dump=>ty_node.

    children = zabap2g_cst=>children( dump = dump node = chain ).
    READ TABLE dump-nodes INTO row INDEX chain.
    IF row-next_sibling <> 0.
      READ TABLE dump-nodes INTO next_row INDEX row-next_sibling.
      IF next_row-level = `expression` AND next_row-kind = `Dereference`.
        APPEND row-next_sibling TO children.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD operand_children.
    DATA first TYPE i.
    DATA second TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA second_row TYPE zabap2g_dump=>ty_node.

    children = zabap2g_cst=>children( dump = dump node = node ).
    IF lines( children ) <> 2.
      RETURN.
    ENDIF.
    READ TABLE children INTO first INDEX 1.
    READ TABLE children INTO second INDEX 2.
    READ TABLE dump-nodes INTO row INDEX first.
    READ TABLE dump-nodes INTO second_row INDEX second.
    IF row-level = `expression` AND row-kind = `FieldChain` AND second_row-level = `expression`
        AND second_row-kind = `Dereference`.
      DELETE children INDEX 2.
    ENDIF.
  ENDMETHOD.

  METHOD is_data_reference.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA type TYPE zabap2g_dump=>ty_type.

    is = abap_false.
    READ TABLE dump-tokens INTO row INDEX token.
    IF row-definition = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX row-definition.
    READ TABLE dump-types INTO type INDEX definition-type.
    IF type-kind = `dref`.
      is = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD plain_name.
    DATA position TYPE i.
    DATA behind TYPE i.
    DATA length TYPE i.

    plain = name.
    position = find( val = name sub = `.` ).
    IF position <= 0.
      RETURN.
    ENDIF.
    behind = find( val = name sub = `-` off = position ).
    plain = name+0(position).
    IF behind > 0.
      length = strlen( name ) - behind.
      plain = plain && name+behind(length).
    ENDIF.
  ENDMETHOD.

  METHOD is_field_symbol.
    symbol = abap_false.
    IF find( val = name sub = `<` ) = 0.
      symbol = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD sort_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA position TYPE i.
    DATA last TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA name TYPE string.
    DATA direction TYPE string.
    DATA table_node TYPE i.
    DATA by TYPE abap_bool.
    DATA descending TYPE abap_bool.
    DATA unsupported TYPE abap_bool.
    DATA names TYPE ty_strings.
    DATA directions TYPE ty_strings.
    DATA texts TYPE ty_strings.
    DATA one TYPE ty_strings.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA work TYPE i.
    DATA as_text TYPE abap_bool.
    DATA mark TYPE string.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    " ASCENDING or DESCENDING behind the table sets the direction of every component, behind a component of BY
    " that of the component alone
    LOOP AT children INTO child.
      position = position + 1.
      IF position = 1.
        CONTINUE.
      ENDIF.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `STABLE` OR `.` OR `AS`.
          WHEN `BY`.
            by = abap_true.
          WHEN `TEXT`.
            " AS TEXT behind a component applies to it, behind the table to every component
            last = lines( names ).
            IF by = abap_true AND last > 0.
              mark = `X`.
              MODIFY texts FROM mark INDEX last.
            ELSE.
              as_text = abap_true.
            ENDIF.
          WHEN `ASCENDING` OR `DESCENDING`.
            last = lines( names ).
            IF by = abap_true AND last > 0.
              direction = to_lower( word ).
              MODIFY directions FROM direction INDEX last.
            ELSEIF word = `DESCENDING`.
              descending = abap_true.
            ENDIF.
          WHEN OTHERS.
            unsupported = abap_true.
        ENDCASE.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Target`.
          IF table_node = 0.
            table_node = child.
          ELSE.
            unsupported = abap_true.
          ENDIF.
        WHEN `ComponentChain`.
          name = zabap2g_cst=>concat_tokens( dump = dump node = child ).
          APPEND name TO names.
          direction = ``.
          APPEND direction TO directions.
          mark = ``.
          APPEND mark TO texts.
        WHEN OTHERS.
          " BY (name), BY (otab) and BY expr
          unsupported = abap_true.
      ENDCASE.
    ENDLOOP.
    IF table_node = 0 OR unsupported = abap_true OR ( by = abap_true AND names IS INITIAL ).
      message = |{ text }: only SORT itab with ASCENDING, DESCENDING, STABLE, AS TEXT and BY components is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    statement-kind = `sort`.
    statement-variable = table_operand( EXPORTING dump = dump statement = node node = table_node
                                        CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO table_source INDEX statement-variable.
    IF descending = abap_true.
      statement-options = ` descending`.
    ENDIF.
    IF as_text = abap_true.
      statement-options = |{ statement-options } text|.
    ENDIF.
    position = 0.
    LOOP AT names INTO name.
      position = position + 1.
      READ TABLE directions INTO direction INDEX position.
      IF direction IS INITIAL AND descending = abap_true.
        direction = `descending`.
      ELSEIF direction IS INITIAL.
        direction = `ascending`.
      ENDIF.
      READ TABLE texts INTO mark INDEX position.
      IF mark IS NOT INITIAL OR as_text = abap_true.
        direction = |{ direction }_text|.
      ENDIF.
      CLEAR one.
      APPEND name TO one.
      work = statement-variable.
      IF component_arguments( EXPORTING dump = dump statement = node names = one kind = direction
                                        table = table_source-table source = work
                              CHANGING ir = ir context = context row = statement ) = abap_false.
        RETURN.
      ENDIF.
    ENDLOOP.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD component_arguments.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA name TYPE string.
    DATA path TYPE string.
    DATA offset TYPE string.
    DATA length TYPE string.
    DATA kind_path TYPE string.
    DATA message TYPE string.
    DATA text TYPE string.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA start TYPE i.
    DATA size TYPE i.

    ok = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = statement ).
    LOOP AT names INTO name.
      split_component( EXPORTING text = name CHANGING path = path offset = offset length = length ).
      component = zabap2g_ir=>key_component( ir = ir table = table path = path ).
      IF component-structure = 0 OR component-type = `ref` OR ( kind <> `ascending` AND kind <> `descending`
          AND kind <> `ascending_text` AND kind <> `descending_text` AND kind <> `compare` AND kind <> `transport` AND ( component-type = `table` OR ( component-type = `structure`
          AND zabap2g_ir=>has_tables( ir = ir structure = component-nested ) = abap_true ) ) ).
        message = |{ text }: the component { name } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      " AS TEXT on a structure that holds tables or references, which its comparator would compare
      IF ( kind = `ascending_text` OR kind = `descending_text` ) AND component-type = `structure`.
        leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
        LOOP AT leaves INTO leaf.
          IF leaf-type = `table` OR leaf-type = `ref` OR leaf-type = `dref`.
            message = |{ text }: the component { name } AS TEXT is not compiled yet|.
          ENDIF.
        ENDLOOP.
        IF message IS NOT INITIAL.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ENDIF.
      IF offset IS INITIAL AND length IS INITIAL.
        kind_path = |{ kind } { path }|.
      ELSE.
        CASE component-type.
          WHEN `c` OR `n` OR `d` OR `t`.
          WHEN OTHERS.
            message = |{ text }: the subfield { name } is not compiled yet|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            RETURN.
        ENDCASE.
        IF offset IS INITIAL.
          offset = `0`.
        ENDIF.
        IF length IS INITIAL.
          start = offset.
          size = component-length.
          IF component-type = `d`.
            size = 8.
          ELSEIF component-type = `t`.
            size = 6.
          ENDIF.
          size = size - start.
          length = |{ size }|.
        ENDIF.
        kind_path = |{ kind } { path } { offset } { length }|.
      ENDIF.
      link = row-arguments.
      zabap2g_ir=>append_argument( EXPORTING source = source CHANGING ir = ir first = link ).
      row-arguments = link.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = kind_path.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDLOOP.
    ok = abap_true.
  ENDMETHOD.

  METHOD row_target.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA same TYPE abap_bool.

    id = target( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-tables INTO table_row INDEX table.
    READ TABLE ir-sources INTO value INDEX id.
    same = abap_false.
    IF value-kind = `substring`.
      same = abap_false.
    ELSEIF table_row-row_type = `structure`.
      IF value-type = `structure`.
        same = compatible( ir = ir a = table_row-row_structure b = value-structure ).
      ENDIF.
    ELSEIF value-type = table_row-row_type AND value-length = table_row-row_length
        AND value-decimals = table_row-row_decimals.
      same = abap_true.
    ENDIF.
    IF same = abap_false.
      id = 0.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: a work area of another type than the row type of the table is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD shape.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.

    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
      ELSE.
        word = `_`.
      ENDIF.
      IF text IS INITIAL.
        text = word.
      ELSE.
        text = |{ text } { word }|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD table_operand.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA chain TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA value TYPE zabap2g_ir=>ty_source.

    id = -1.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-kind = `Target`.
      children = zabap2g_cst=>children( dump = dump node = node ).
      children = without_body( dump = dump children = children ).
      id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `TargetField`
                                 whole = abap_true
                       CHANGING ir = ir context = context ).
    ELSEIF is_value( dump = dump node = node ) = abap_true.
      id = whole_value( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
    ELSE.
      children = operand_children( dump = dump node = node ).
      chain = 0.
      IF lines( children ) = 1.
        chain = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `FieldChain` ).
      ENDIF.
      IF chain <> 0.
        children = chain_parts( dump = dump chain = chain ).
        children = without_body( dump = dump children = children ).
        id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `SourceField`
                                   whole = abap_true
                         CHANGING ir = ir context = context ).
      ENDIF.
    ENDIF.
    IF id = 0.
      RETURN.
    ENDIF.
    IF id <> -1.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-type = `table` AND value-kind <> `substring`.
        RETURN.
      ENDIF.
    ENDIF.
    id = 0.
    message = |{ text }: only a table variable or a table component is compiled as the table yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD without_body.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA last TYPE i.
    DATA child TYPE i.

    result = children.
    last = lines( result ).
    READ TABLE result INTO child INDEX last.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX child.
    IF row-level = `expression` AND row-kind = `TableBody`.
      DELETE result INDEX last.
    ENDIF.
  ENDMETHOD.

  METHOD row_operand.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA converted TYPE zabap2g_ir=>ty_source.
    DATA declaration TYPE zabap2g_ir=>ty_statement.
    DATA list TYPE i.
    DATA number TYPE i.
    DATA built TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    READ TABLE ir-tables INTO table_row INDEX table.
    target-type = table_row-row_type.
    target-length = table_row-row_length.
    target-decimals = table_row-row_decimals.
    target-structure = table_row-row_structure.
    target-table = table_row-row_table.
    IF is_value( dump = dump node = node ) = abap_true.
      " built ahead of the statement, which takes the row once
      list = context-declare.
      id = new_value( EXPORTING dump = dump statement = statement node = node like = target list = list
                      CHANGING ir = ir context = context ).
      IF id = 0.
        RETURN.
      ENDIF.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-type <> target-type OR value-length <> target-length OR value-decimals <> target-decimals
          OR value-structure <> target-structure OR value-table <> target-table.
        " a row of a compatible type under another name
        converted = target.
        built = id.
        number = lines( ir-sources ).
        converted-kind = `variable`.
        converted-name = |%new{ number }|.
        id = zabap2g_ir=>add_source( EXPORTING source = converted CHANGING ir = ir ).
        declaration-kind = `data`.
        declaration-variable = id.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = declaration CHANGING ir = ir ).
        message = value_move( EXPORTING target = id value = built list = list CHANGING ir = ir ).
        IF message IS NOT INITIAL.
          text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
          message = |{ text }: { message }|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          id = 0.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    IF target-type = `structure` OR target-type = `table`.
      id = whole_source( EXPORTING dump = dump statement = statement node = node operator = `=` target = target
                                   convert = abap_false
                         CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    id = source( EXPORTING dump = dump statement = statement node = node what = `row`
                 CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO value INDEX id.
    IF value-type <> target-type OR value-length <> target-length OR value-decimals <> target-decimals.
      id = 0.
      message = |{ text }: a row of another type than the row type of the table is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD corresponding_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA chain_children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA chain TYPE i.
    DATA source_node TYPE i.
    DATA target_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA word TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA exact TYPE abap_bool.
    DATA manner TYPE ty_manner.
    DATA rules TYPE ty_rules.
    DATA before TYPE i.
    DATA target_id TYPE i.
    DATA value_id TYPE i.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        CASE word.
          WHEN `EXACT`.
            exact = abap_true.
          WHEN `EXPANDING`.
            manner-deep = abap_true.
          WHEN `KEEPING`.
            manner-keeping = abap_true.
        ENDCASE.
      ELSEIF row-kind = `Source`.
        source_node = child.
      ELSEIF row-kind = `SimpleTarget`.
        target_node = child.
      ENDIF.
    ENDLOOP.
    IF exact = abap_true.
      message = |{ text }: MOVE-CORRESPONDING EXACT is not compiled|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " the operands: the target first, as in a move, then the source, each a variable or a component
    target_id = target( EXPORTING dump = dump statement = node node = target_node
                        CHANGING ir = ir context = context ).
    value_id = -1.
    before = lines( ir-sources ) + 1.
    chain_children = zabap2g_cst=>children( dump = dump node = source_node ).
    chain = 0.
    IF lines( chain_children ) = 1.
      chain = zabap2g_cst=>direct_child( dump = dump node = source_node level = `expression` kind = `FieldChain` ).
    ENDIF.
    IF chain <> 0.
      chain_children = chain_parts( dump = dump chain = chain ).
      value_id = designator( EXPORTING dump = dump statement = node children = chain_children
                                       field_kind = `SourceField` whole = abap_true
                             CHANGING ir = ir context = context ).
    ENDIF.
    IF is_value( dump = dump node = source_node ) = abap_true.
      value_id = built_operand( EXPORTING dump = dump statement = node node = source_node
                                CHANGING ir = ir context = context ).
    ENDIF.
    IF target_id = 0 OR value_id = 0.
      RETURN.
    ENDIF.
    message = |{ text }: only a variable or a component is compiled as an operand of MOVE-CORRESPONDING yet|.
    IF value_id = -1.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX target_id.
    READ TABLE ir-sources INTO value_source INDEX value_id.
    IF ( target_source-kind <> `variable` AND target_source-kind <> `component` AND target_source-kind <> `group` )
        OR ( value_source-kind <> `variable` AND value_source-kind <> `component` AND value_source-kind <> `group` ).
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " any other pair than two structures or two tables is a syntax error: valid ABAP is assumed
    message = ``.
    IF target_source-type = `structure` AND value_source-type = `structure`.
      value_id = line_once( EXPORTING value = value_id from = before list = list CHANGING ir = ir ).
      message = corresponding_components( EXPORTING target = target_id value = value_id manner = manner
                                                    rules = rules list = list
                                          CHANGING ir = ir ).
    ELSEIF target_source-type = `table` AND value_source-type = `table`.
      message = corresponding_rows( EXPORTING target = target_id value = value_id manner = manner rules = rules
                                              options = `` list = list
                                    CHANGING ir = ir ).
    ENDIF.
    IF message IS NOT INITIAL.
      message = |{ text }: { message }|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD corresponding_components.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA other TYPE zabap2g_ir=>ty_component.
    DATA targets TYPE zabap2g_ir=>ty_components.
    DATA values TYPE zabap2g_ir=>ty_components.
    DATA position TYPE i.
    DATA other_position TYPE i.
    DATA found TYPE i.
    DATA target_id TYPE i.
    DATA value_id TYPE i.
    DATA rule TYPE ty_rule.
    DATA candidate TYPE ty_rule.
    DATA none_by_name TYPE abap_bool.
    DATA deep TYPE abap_bool.
    DATA by_name TYPE ty_manner.
    DATA below TYPE ty_manner.
    DATA into TYPE i.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA choice TYPE zabap2g_ir=>ty_statement.
    DATA link TYPE i.

    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    LOOP AT ir-components INTO row.
      IF row-structure = target_source-structure.
        APPEND row TO targets.
      ENDIF.
      IF value_source-type = `structure` AND row-structure = value_source-structure.
        APPEND row TO values.
      ENDIF.
    ENDLOOP.
    " what is below a level with rules has those of its own, or is assigned by name, row by row
    deep = manner-deep.
    by_name = manner.
    IF manner-level <> 0.
      deep = abap_true.
      by_name-deep = abap_true.
      by_name-discard = abap_false.
      by_name-level = 0.
    ENDIF.
    LOOP AT rules INTO candidate.
      IF candidate-level = manner-level AND candidate-target = `*`.
        none_by_name = abap_true.
      ENDIF.
    ENDLOOP.
    " the components of target in their order, each with the one of value that the rules give it, or the same name
    LOOP AT targets INTO row.
      position = position + 1.
      CLEAR rule.
      rule-source = row-name.
      rule-except = none_by_name.
      IF manner-level <> 0.
        LOOP AT rules INTO candidate.
          IF candidate-level = manner-level AND candidate-target = row-name.
            rule = candidate.
            EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF rule-except = abap_true.
        CONTINUE.
      ENDIF.
      found = 0.
      other_position = 0.
      LOOP AT values INTO other.
        other_position = other_position + 1.
        IF other-name = rule-source.
          found = other_position.
          EXIT.
        ENDIF.
      ENDLOOP.
      value_id = 0.
      IF found <> 0.
        READ TABLE values INTO other INDEX found.
      ELSEIF value_source-type <> `structure` AND rule-source = `table_line`.
        value_id = value.
      ELSEIF rule-value = 0.
        CONTINUE.
      ENDIF.
      target_id = component_source( EXPORTING base = target component = row position = position CHANGING ir = ir ).
      " a write through a field symbol or a reference is checked at the component
      READ TABLE ir-sources INTO target_source INDEX target_id.
      IF is_field_symbol( target_source-name ) = abap_true OR find( val = target_source-name sub = `->*` ) > 0.
        target_source-write = abap_true.
        MODIFY ir-sources FROM target_source INDEX target_id.
      ENDIF.
      IF found <> 0.
        value_id = component_source( EXPORTING base = value component = other position = found CHANGING ir = ir ).
      ENDIF.
      IF value_id = 0.
        message = value_move( EXPORTING target = target_id value = rule-value list = list CHANGING ir = ir ).
        IF message IS NOT INITIAL.
          RETURN.
        ENDIF.
        CONTINUE.
      ENDIF.
      below = by_name.
      IF rule-nested = abap_true.
        below-deep = abap_true.
        below-discard = rule-discard.
        below-level = rule-below.
      ENDIF.
      into = list.
      IF rule-value <> 0.
        " DEFAULT where the component of value is initial
        CLEAR condition.
        condition-kind = `initial`.
        condition-left = value_id.
        CLEAR branch.
        branch-condition = zabap2g_ir=>add_condition( EXPORTING condition = condition CHANGING ir = ir ).
        branch-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
        message = value_move( EXPORTING target = target_id value = rule-value list = branch-body CHANGING ir = ir ).
        IF message IS NOT INITIAL.
          RETURN.
        ENDIF.
        CLEAR choice.
        choice-kind = `if`.
        link = 0.
        zabap2g_ir=>append_branch( EXPORTING branch = branch CHANGING ir = ir first = link ).
        choice-branches = link.
        into = zabap2g_ir=>new_list( CHANGING ir = ir ).
        choice-otherwise = into.
      ENDIF.
      message = corresponding_pair( EXPORTING target = target_id value = value_id manner = below deep = deep
                                              rules = rules list = into
                                    CHANGING ir = ir ).
      IF message IS NOT INITIAL.
        RETURN.
      ENDIF.
      IF rule-value <> 0.
        zabap2g_ir=>append_statement( EXPORTING list = list statement = choice CHANGING ir = ir ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD corresponding_pair.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.

    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    IF target_source-type = `structure` AND value_source-type = `structure`.
      message = corresponding_components( EXPORTING target = target value = value manner = manner rules = rules
                                                    list = list
                                          CHANGING ir = ir ).
    ELSEIF target_source-type = `table` AND value_source-type = `table`.
      message = corresponding_tables( EXPORTING target = target value = value manner = manner deep = deep
                                                rules = rules list = list
                                      CHANGING ir = ir ).
    ELSEIF target_source-type = `table` OR value_source-type = `table`.
      " a table and a component of another kind: a syntax error
      RETURN.
    ELSEIF target_source-type = `ref` OR value_source-type = `ref`.
      message = `a component of a reference type is not compiled in MOVE-CORRESPONDING yet`.
    ELSE.
      message = value_move( EXPORTING target = target value = value list = list CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD corresponding_tables.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    IF deep = abap_true.
      message = corresponding_rows( EXPORTING target = target value = value manner = manner rules = rules
                                              options = ` nonempty` list = list
                                    CHANGING ir = ir ).
      RETURN.
    ENDIF.
    IF manner-keeping = abap_false.
      message = table_move( EXPORTING target = target value = value list = list exact = abap_false CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " the rows added, converted as a whole where they are of another type
    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    statement-variable = target.
    statement-value = value.
    statement-options = ` keeping`.
    statement-kind = `move_rows`.
    IF same_rows( ir = ir a = target_source-table b = value_source-table ) = abap_false.
      statement-kind = `convert_rows`.
      message = row_conversion( EXPORTING target_table = target_source-table value_table = value_source-table
                                          exact = abap_false
                                CHANGING ir = ir statement = statement ).
      IF message IS NOT INITIAL.
        RETURN.
      ENDIF.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD corresponding_rows.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA target_table TYPE zabap2g_ir=>ty_table.
    DATA value_table TYPE zabap2g_ir=>ty_table.
    DATA target_row TYPE zabap2g_ir=>ty_source.
    DATA value_row TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA other TYPE zabap2g_ir=>ty_component.
    DATA shared TYPE abap_bool.
    DATA inner TYPE ty_manner.
    DATA number TYPE i.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    READ TABLE ir-tables INTO target_table INDEX target_source-table.
    READ TABLE ir-tables INTO value_table INDEX value_source-table.
    statement-kind = `corresponding`.
    statement-variable = target.
    statement-value = value.
    statement-options = options.
    IF manner-keeping = abap_true AND find( val = options sub = ` build` ) < 0.
      statement-options = statement-options && ` keeping`.
    ENDIF.
    IF manner-discard = abap_true.
      statement-options = statement-options && ` discard`.
    ENDIF.
    IF manner-level <> 0.
      statement-options = statement-options && ` mapped`.
    ENDIF.
    " nothing where the row types have no component name in common; a row that is no structure counts as one
    " component of a name all such rows share
    shared = abap_false.
    IF target_table-row_type = `structure` AND value_table-row_type = `structure`.
      LOOP AT ir-components INTO row.
        IF row-structure = target_table-row_structure.
          LOOP AT ir-components INTO other.
            IF other-structure = value_table-row_structure AND other-name = row-name.
              shared = abap_true.
            ENDIF.
          ENDLOOP.
        ENDIF.
      ENDLOOP.
    ELSEIF target_table-row_type <> `structure` AND value_table-row_type <> `structure`.
      shared = abap_true.
    ENDIF.
    IF shared = abap_false AND manner-level = 0 AND find( val = options sub = ` build` ) < 0.
      RETURN.
    ENDIF.
    " the new row and the source row, variables of the body of the statement, named as no ABAP name can be
    number = lines( ir-sources ).
    target_row-kind = `variable`.
    target_row-type = target_table-row_type.
    target_row-length = target_table-row_length.
    target_row-decimals = target_table-row_decimals.
    target_row-structure = target_table-row_structure.
    target_row-table = target_table-row_table.
    target_row-name = |%row{ number }|.
    statement-target = zabap2g_ir=>add_source( EXPORTING source = target_row CHANGING ir = ir ).
    value_row-kind = `variable`.
    value_row-type = value_table-row_type.
    value_row-length = value_table-row_length.
    value_row-decimals = value_table-row_decimals.
    value_row-structure = value_table-row_structure.
    value_row-table = value_table-row_table.
    value_row-name = |%source{ number }|.
    statement-index = zabap2g_ir=>add_source( EXPORTING source = value_row CHANGING ir = ir ).
    IF shared = abap_false AND manner-level = 0.
      " no row
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    " a new row starts with empty tables, so that nothing in it is kept
    inner = manner.
    inner-keeping = abap_false.
    IF target_row-type = `structure`.
      message = corresponding_components( EXPORTING target = statement-target value = statement-index manner = inner
                                                    rules = rules list = statement-body
                                          CHANGING ir = ir ).
    ELSEIF target_row-type = `table` AND value_row-type = `table` AND manner-deep = abap_true.
      " rows that are tables: with EXPANDING NESTED TABLES each moved corresponding, otherwise moved
      message = corresponding_rows( EXPORTING target = statement-target value = statement-index manner = inner
                                              rules = rules options = `` list = statement-body
                                    CHANGING ir = ir ).
    ELSE.
      message = value_move( EXPORTING target = statement-target value = statement-index list = statement-body
                            CHANGING ir = ir ).
    ENDIF.
    IF message IS NOT INITIAL.
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD table_move.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    message = ``.
    READ TABLE ir-sources INTO target_source INDEX target.
    READ TABLE ir-sources INTO value_source INDEX value.
    statement-variable = target.
    statement-value = value.
    IF same_rows( ir = ir a = target_source-table b = value_source-table ) = abap_true.
      statement-kind = `move_rows`.
      IF compatible_tables( ir = ir a = target_source-table b = value_source-table ) = abap_true.
        statement-kind = `move`.
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      RETURN.
    ENDIF.
    message = row_conversion( EXPORTING target_table = target_source-table value_table = value_source-table
                                        exact = exact
                              CHANGING ir = ir statement = statement ).
    IF message IS NOT INITIAL.
      RETURN.
    ENDIF.
    statement-kind = `convert_rows`.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD row_conversion.
    DATA target_table_row TYPE zabap2g_ir=>ty_table.
    DATA value_table_row TYPE zabap2g_ir=>ty_table.
    DATA target_row TYPE zabap2g_ir=>ty_source.
    DATA value_row TYPE zabap2g_ir=>ty_source.
    DATA number TYPE i.
    DATA checked TYPE zabap2g_ir=>ty_source.
    DATA row_move TYPE zabap2g_ir=>ty_statement.

    message = ``.
    READ TABLE ir-tables INTO target_table_row INDEX target_table.
    READ TABLE ir-tables INTO value_table_row INDEX value_table.
    " the new row and the source row, variables of the body, named as no ABAP name can be
    number = lines( ir-sources ).
    target_row-kind = `variable`.
    target_row-type = target_table_row-row_type.
    target_row-length = target_table_row-row_length.
    target_row-decimals = target_table_row-row_decimals.
    target_row-structure = target_table_row-row_structure.
    target_row-table = target_table_row-row_table.
    target_row-name = |%row{ number }|.
    statement-target = zabap2g_ir=>add_source( EXPORTING source = target_row CHANGING ir = ir ).
    value_row-kind = `variable`.
    value_row-type = value_table_row-row_type.
    value_row-length = value_table_row-row_length.
    value_row-decimals = value_table_row-row_decimals.
    value_row-structure = value_table_row-row_structure.
    value_row-table = value_table_row-row_table.
    value_row-name = |%source{ number }|.
    statement-index = zabap2g_ir=>add_source( EXPORTING source = value_row CHANGING ir = ir ).
    statement-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
    IF target_row-type = `table` AND value_row-type = `table`.
      message = table_move( EXPORTING target = statement-target value = statement-index list = statement-body
                                      exact = abap_false
                            CHANGING ir = ir ).
    ELSEIF target_row-type = `table` OR value_row-type = `table`.
      message = `a table of tables is moved only into one`.
    ELSEIF target_row-type = `structure` AND value_row-type = `structure`
        AND zabap2g_ir=>is_flat( ir = ir structure = target_row-structure ) = abap_false
        AND compatible( ir = ir a = target_row-structure b = value_row-structure ) = abap_true.
      " compatible rows of two Go types that hold strings, tables or references, which the move between flat structures
      " does not copy
      message = `rows of compatible structured types of two declarations are not moved yet`.
    ELSE.
      IF target_row-type = `structure` OR value_row-type = `structure`.
        message = structure_move( ir = ir target = target_row value = value_row ).
      ENDIF.
      row_move-kind = `move`.
      row_move-variable = statement-target.
      row_move-value = statement-index.
      IF exact = abap_true AND target_row-type <> `structure` AND value_row-type <> `structure`.
        " EXACT checks each row of an elementary type
        checked-kind = `conversion`.
        checked-value = `EXACT`.
        checked-type = target_row-type.
        checked-length = target_row-length.
        checked-decimals = target_row-decimals.
        checked-expression = operand_expression( EXPORTING source = statement-index CHANGING ir = ir ).
        row_move-value = zabap2g_ir=>add_source( EXPORTING source = checked CHANGING ir = ir ).
      ENDIF.
      zabap2g_ir=>append_statement( EXPORTING list = statement-body statement = row_move CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD same_shape.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA other TYPE zabap2g_ir=>ty_component.
    DATA left TYPE zabap2g_ir=>ty_components.
    DATA right TYPE zabap2g_ir=>ty_components.
    DATA left_table TYPE zabap2g_ir=>ty_table.
    DATA right_table TYPE zabap2g_ir=>ty_table.
    DATA index TYPE i.

    same = abap_false.
    LOOP AT ir-components INTO row.
      IF row-structure = a.
        APPEND row TO left.
      ENDIF.
      IF row-structure = b.
        APPEND row TO right.
      ENDIF.
    ENDLOOP.
    IF lines( left ) <> lines( right ).
      RETURN.
    ENDIF.
    LOOP AT left INTO row.
      index = index + 1.
      READ TABLE right INTO other INDEX index.
      IF row-type <> other-type OR row-length <> other-length OR row-decimals <> other-decimals.
        RETURN.
      ENDIF.
      IF row-type = `structure` AND same_shape( ir = ir a = row-nested b = other-nested ) = abap_false.
        RETURN.
      ENDIF.
      IF row-type = `table`.
        READ TABLE ir-tables INTO left_table INDEX row-table.
        READ TABLE ir-tables INTO right_table INDEX other-table.
        IF left_table-row_type <> right_table-row_type OR left_table-row_length <> right_table-row_length
            OR left_table-row_decimals <> right_table-row_decimals.
          RETURN.
        ENDIF.
        IF left_table-row_type = `structure`
            AND compatible( ir = ir a = left_table-row_structure b = right_table-row_structure ) = abap_false.
          RETURN.
        ENDIF.
        IF left_table-row_type = `table` AND same_rows( ir = ir a = row-table b = other-table ) = abap_false.
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
    same = abap_true.
  ENDMETHOD.

  METHOD same_rows.
    DATA left TYPE zabap2g_ir=>ty_table.
    DATA right TYPE zabap2g_ir=>ty_table.

    READ TABLE ir-tables INTO left INDEX a.
    READ TABLE ir-tables INTO right INDEX b.
    same = abap_false.
    IF left-row_type = right-row_type AND left-row_length = right-row_length
        AND left-row_decimals = right-row_decimals AND left-row_structure = right-row_structure
        AND left-row_table = right-row_table.
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD component_source.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA viewed TYPE zabap2g_ir=>ty_component.
    DATA real_base TYPE i.
    DATA real_position TYPE i.

    READ TABLE ir-sources INTO base_source INDEX base.
    real_base = base.
    real_position = position.
    viewed = component.
    " a component of a group is the component of the structure the group views, at the same place in its span
    IF base_source-kind = `group`.
      real_base = base_source-base.
      real_position = base_source-component + position - 1.
      READ TABLE ir-sources INTO base_source INDEX real_base.
      viewed = component_at( ir = ir structure = base_source-structure position = real_position ).
    ENDIF.
    source-kind = `component`.
    source-type = viewed-type.
    source-table = viewed-table.
    source-structure = viewed-nested.
    source-length = viewed-length.
    source-decimals = viewed-decimals.
    source-name = |{ base_source-name }-{ viewed-name }|.
    source-base = real_base.
    source-component = real_position.
    source-reference = base_source-reference.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD group_source.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA viewed TYPE zabap2g_ir=>ty_component.
    DATA written TYPE string.
    DATA position TYPE i.
    DATA at TYPE i.

    READ TABLE ir-sources INTO base_source INDEX base.
    written = |{ base_source-name }-{ group-name }|.
    source-base = base.
    source-component = group-first.
    " a group of a group is one of the structure that one views
    IF base_source-kind = `group`.
      source-base = base_source-base.
      source-component = base_source-component + group-first - 1.
      READ TABLE ir-sources INTO base_source INDEX source-base.
    ENDIF.
    source-kind = `group`.
    source-type = `structure`.
    source-structure = group-nested.
    source-name = written.
    source-reference = base_source-reference.
    source-value = base_source-name.
    LOOP AT ir-components INTO row.
      IF row-structure = group-nested.
        at = source-component + position.
        viewed = component_at( ir = ir structure = base_source-structure position = at ).
        position = position + 1.
        source-value = |{ source-value } { row-name }:{ viewed-name }|.
      ENDIF.
    ENDLOOP.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD component_at.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA count TYPE i.

    CLEAR component.
    LOOP AT ir-components INTO row.
      IF row-structure = structure.
        count = count + 1.
        IF count = position.
          component = row.
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD clear_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA target_node TYPE i.
    DATA value_node TYPE i.
    DATA text TYPE string.
    DATA form TYPE string.
    DATA message TYPE string.
    DATA kinds TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    form = shape( dump = dump node = node ).
    CASE form.
      WHEN `CLEAR _ .` OR `FREE _ .`.
      WHEN `CLEAR _ WITH _ .` OR `CLEAR _ WITH _ IN CHARACTER MODE .`.
        kinds = ` c n d t string `.
      WHEN `CLEAR _ WITH _ IN BYTE MODE .`.
        kinds = ` x xstring `.
        statement-options = ` byte `.
      WHEN OTHERS.
        message = |{ text }: only CLEAR or FREE of a data object and CLEAR ... WITH val are compiled yet|.
        not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
        RETURN.
    ENDCASE.
    children = zabap2g_cst=>children( dump = dump node = node ).
    READ TABLE children INTO target_node INDEX 2.
    statement-kind = `clear`.
    " the target first, so that its subfield is checked before the value is looked at
    statement-variable = target( EXPORTING dump = dump statement = node node = target_node
                                 CHANGING ir = ir context = context ).
    IF statement-variable = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO target_source INDEX statement-variable.
    IF kinds IS INITIAL.
      " a subfield is cleared to the initial value of its type, the rest of the field stays
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
      group_change( EXPORTING source = statement-variable options = ` reference` list = list context = context
                    CHANGING ir = ir ).
      RETURN.
    ENDIF.
    IF target_source-kind = `group`.
      message = |{ text }: a group is compiled as a target only of a move, CLEAR, FREE and MOVE-CORRESPONDING, and without a subfield, yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " CLEAR dobj WITH val: dobj and val character-like, or byte-like in byte mode, val of length 1;
    " a string or a subfield whose length is not static is checked when it runs
    IF kinds = ` c n d t string `.
      statement-variable = character_view( EXPORTING id = statement-variable CHANGING ir = ir ).
      READ TABLE ir-sources INTO target_source INDEX statement-variable.
    ENDIF.
    IF find( val = kinds sub = | { target_source-type } | ) = -1.
      message = |{ text }: the data object of type { target_source-type } is not compiled here|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    READ TABLE children INTO value_node INDEX 4.
    statement-value = whole_operand( EXPORTING dump = dump statement = node node = value_node what = `operand`
                                     CHANGING ir = ir context = context ).
    IF statement-value = 0.
      RETURN.
    ENDIF.
    IF kinds = ` c n d t string `.
      statement-value = character_view( EXPORTING id = statement-value CHANGING ir = ir ).
    ENDIF.
    READ TABLE ir-sources INTO value INDEX statement-value.
    IF find( val = kinds sub = | { value-type } | ) = -1.
      message = |{ text }: a value of type { value-type } is not compiled here|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF value-kind <> `substring` AND value-type <> `string` AND value-type <> `xstring` AND value-length <> 1.
      message = |{ text }: a value of length { value-length } is not compiled, it has to have the length 1|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD source.
    DATA inner TYPE i.
    DATA name TYPE string.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA constant_node TYPE i.
    DATA template_node TYPE i.
    DATA operator TYPE i.
    DATA chain TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA upper TYPE string.
    DATA message TYPE string.
    DATA field TYPE zabap2g_ir=>ty_source.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    IF context-where_row <> 0 AND row-kind = `ComponentChainSimple`.
      id = where_component( EXPORTING dump = dump statement = statement node = node CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF is_bit_expression( dump = dump node = node ) = abap_true.
      " elsewhere, a comparison above all, the lengths follow other rules
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ what } { text }: a bit expression is compiled only as the source of = yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    children = operand_children( dump = dump node = inner ).
    IF lines( children ) = 1.
      constant_node = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `Constant` ).
      IF constant_node <> 0.
        id = constant( EXPORTING dump = dump statement = statement constant = constant_node
                       CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
      template_node = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression`
                                                 kind = `StringTemplate` ).
      IF template_node <> 0.
        id = template( EXPORTING dump = dump statement = statement node = template_node
                       CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF lines( children ) = 4.
      READ TABLE children INTO operator INDEX 1.
      upper = upper_text( dump = dump node = operator ).
      IF upper = `BOOLC` OR upper = `XSDBOOL`.
        id = truth( EXPORTING dump = dump statement = statement node = inner name = upper
                    CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    IF chain_operator( dump = dump node = inner ) <> 0.
      id = string_chain( EXPORTING dump = dump statement = statement node = inner
                         CHANGING ir = ir context = context ).
      RETURN.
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
      id = field_chain( EXPORTING dump = dump statement = statement chain = chain whole = abap_false
                        CHANGING ir = ir context = context ).
      IF id <> -1.
        RETURN.
      ENDIF.
      id = 0.
    ENDIF.
    chain = call_chain( dump = dump node = inner context = context ).
    IF chain <> 0.
      id = method_call( EXPORTING dump = dump statement = statement chain = chain value = abap_true
                        CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " bit-set( n ) and boolx( bool = cond bit = n ): tokens of the Source, not a call
    IF lines( children ) = 6 OR lines( children ) = 9.
      READ TABLE children INTO operator INDEX 1.
      READ TABLE dump-nodes INTO row INDEX operator.
      upper = upper_text( dump = dump node = operator ).
      IF row-level = `token` AND ( upper = `BIT` OR upper = `BOOLX` ).
        id = bit_function( EXPORTING dump = dump statement = statement node = inner CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    name = call_name( dump = dump node = inner ).
    IF is_string_function( name ) = abap_true.
      id = string_function( EXPORTING dump = dump statement = statement node = inner name = name
                            CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF name = `line_index`.
      id = table_function( EXPORTING dump = dump statement = statement node = inner name = name
                           CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF ( lines( children ) = 5 AND is_constructor( dump = dump children = children index = 1 ) = abap_true )
        OR is_value( dump = dump node = inner ) = abap_true.
      id = constructor( EXPORTING dump = dump statement = statement children = children index = 1
                        CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    message = |{ what } { text }: only a literal, a variable, a component or a subfield is compiled yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD field_chain.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA system_field TYPE zabap2g_ir=>ty_source.

    text = zabap2g_cst=>concat_tokens( dump = dump node = chain ).
    text = to_upper( text ).
    IF text = `SY-INDEX` OR text = `SY-SUBRC` OR text = `SY-FDPOS` OR text = `SY-TABIX` OR text = `SY-TFILL`
        OR text = `SY-TLENG`.
      system_field-kind = `system_field`.
      system_field-type = `i`.
      system_field-name = to_lower( text+3 ).
      id = zabap2g_ir=>add_source( EXPORTING source = system_field CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " the system date and time, set when the program starts
    IF text = `SY-DATUM` OR text = `SY-UZEIT`.
      system_field-kind = `system_field`.
      IF text = `SY-DATUM`.
        system_field-type = `d`.
      ELSE.
        system_field-type = `t`.
      ENDIF.
      system_field-name = to_lower( text+3 ).
      id = zabap2g_ir=>add_source( EXPORTING source = system_field CHANGING ir = ir ).
      RETURN.
    ENDIF.
    children = chain_parts( dump = dump chain = chain ).
    " cls=>name: a constant of a class
    IF lines( children ) = 3.
      READ TABLE children INTO first INDEX 1.
      READ TABLE children INTO last INDEX 3.
      READ TABLE dump-nodes INTO row INDEX first.
      READ TABLE dump-nodes INTO name_row INDEX last.
      IF row-kind = `ClassName` AND name_row-kind = `AttributeName`.
        id = variable( EXPORTING dump = dump statement = statement token = name_row-first
                       CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `SourceField`
                               whole = whole
                     CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD designator.
    DATA field TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA dash TYPE i.
    DATA dash_text TYPE string.
    DATA name_node TYPE i.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA from TYPE i VALUE 2.
    DATA bounds TYPE zabap2g_ir=>ty_ids.
    DATA only TYPE abap_bool.
    DATA base TYPE i.
    DATA whole_field TYPE abap_bool.
    DATA names TYPE zabap2g_ir=>ty_ids.
    DATA next TYPE i.
    DATA count TYPE i.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.
    DATA symbol_kind TYPE string.
    DATA expressions TYPE abap_bool.
    DATA parts TYPE zabap2g_ir=>ty_ids.
    DATA lines_left TYPE i.
    DATA place TYPE string.
    DATA mode TYPE string VALUE `line`.

    id = -1.
    " only this operand, not those in its brackets
    place = context-place.
    CLEAR context-place.
    CASE place.
      WHEN `assign`.
        mode = `assign`.
      WHEN `optional` OR `optional_reference` OR `exists`.
        mode = `optional`.
    ENDCASE.
    READ TABLE children INTO field INDEX 1.
    READ TABLE dump-nodes INTO row INDEX field.
    name = zabap2g_cst=>concat_tokens( dump = dump node = field ).
    " a field symbol, <fs>, stands where a field does (SourceFieldSymbol, TargetFieldSymbol)
    symbol_kind = |{ field_kind }Symbol|.
    IF row-level <> `expression` OR ( row-kind <> symbol_kind
        AND ( row-kind <> field_kind OR is_simple_name( name ) = abap_false ) ).
      RETURN.
    ENDIF.
    " the system fields other than sy-index are other chains
    name = to_upper( name ).
    IF name = `SY` AND lines( children ) > 1.
      RETURN.
    ENDIF.
    " ref->attribute of an object reference
    IF lines( children ) = 3 AND is_data_reference( dump = dump token = row-first ) = abap_false.
      READ TABLE children INTO dash INDEX 2.
      READ TABLE children INTO name_node INDEX 3.
      dash_text = zabap2g_cst=>concat_tokens( dump = dump node = dash ).
      READ TABLE dump-nodes INTO name_row INDEX name_node.
      IF dash_text = `->` AND name_row-level = `expression` AND name_row-kind = `AttributeName`.
        id = attribute( EXPORTING dump = dump statement = statement token = row-first node = name_node
                        CHANGING ir = ir context = context ).
        RETURN.
      ENDIF.
    ENDIF.
    " itab[ ... ] is read everywhere and written where a result position takes it: the left of an assignment, CLEAR and
    " SET BIT, not yet as an actual parameter inside such a statement
    expressions = abap_true.
    IF field_kind = `TargetField`.
      expressions = abap_false.
      READ TABLE dump-nodes INTO name_row INDEX statement.
      IF name_row-kind = `Move` OR name_row-kind = `Clear` OR name_row-kind = `SetBit`.
        parts = zabap2g_cst=>children( dump = dump node = statement ).
        LOOP AT parts INTO next.
          READ TABLE dump-nodes INTO name_row INDEX next.
          IF name_row-level = `expression` AND name_row-kind = `Target` AND name_row-first = row-first.
            expressions = abap_true.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
    " the chain behind the name, in any order: -comp, the components of nested structures, and the dereferences of
    " data references ->* and ->comp;
    " names holds the node of each component and 0 for each dereference
    WHILE from <= lines( children ).
      READ TABLE children INTO dash INDEX from.
      READ TABLE dump-nodes INTO name_row INDEX dash.
      " itab[ ... ]: its node negative in names
      IF name_row-level = `expression` AND name_row-kind = `TableExpression` AND expressions = abap_true.
        lines_left = lines_left + 1.
        name_node = 0 - dash.
        APPEND name_node TO names.
        from = from + 1.
        CONTINUE.
      ENDIF.
      IF name_row-level = `expression` AND name_row-kind = `Dereference`
          AND ( from > 2 OR is_data_reference( dump = dump token = row-first ) = abap_true ).
        APPEND 0 TO names.
        from = from + 1.
        CONTINUE.
      ENDIF.
      next = from + 1.
      IF next > lines( children ).
        EXIT.
      ENDIF.
      READ TABLE children INTO name_node INDEX next.
      dash_text = zabap2g_cst=>concat_tokens( dump = dump node = dash ).
      READ TABLE dump-nodes INTO name_row INDEX name_node.
      IF dash_text = `-` AND name_row-level = `expression` AND name_row-kind = `ComponentName`.
        APPEND name_node TO names.
      ELSEIF dash_text = `->` AND name_row-level = `expression` AND name_row-kind = `AttributeName`
          AND ( from > 2 OR is_data_reference( dump = dump token = row-first ) = abap_true ).
        " right behind the name only that of a data reference: obj->attr is an attribute
        APPEND 0 TO names.
        APPEND name_node TO names.
      ELSE.
        EXIT.
      ENDIF.
      from = from + 2.
    ENDWHILE.
    only = collect_bounds( EXPORTING dump = dump children = children from = from CHANGING bounds = bounds ).
    IF only = abap_false.
      RETURN.
    ENDIF.
    IF from > 2.
      id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                        CHANGING ir = ir context = context ).
      count = lines( names ).
      LOOP AT names INTO name_node.
        IF id = 0.
          EXIT.
        ENDIF.
        count = count - 1.
        IF name_node <= 0.
          IF name_node < 0.
            name_node = 0 - name_node.
            id = table_line( EXPORTING dump = dump statement = statement base = id node = name_node
                                       mode = mode
                             CHANGING ir = ir context = context ).
            IF id = 0.
              RETURN.
            ENDIF.
            " the last row of the chain of a target is the one written into, or pointed at by ASSIGN and REF, those
            " before it are read
            lines_left = lines_left - 1.
            IF lines_left = 0 AND place = `optional`.
              id = line_found( EXPORTING line = id CHANGING ir = ir ).
            ELSEIF lines_left = 0 AND place <> `exists` AND ( field_kind = `TargetField` OR place IS NOT INITIAL ).
              id = line_target( EXPORTING line = id CHANGING ir = ir ).
            ENDIF.
          ELSE.
            READ TABLE ir-sources INTO base_source INDEX id.
            IF base_source-type <> `dref` OR base_source-table = 0.
              message = |{ plain_name( base_source-name ) }: only a data reference to a complete type is dereferenced yet|.
              not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
              id = 0.
              RETURN.
            ENDIF.
            id = dereference( EXPORTING base = id CHANGING ir = ir ).
          ENDIF.
          READ TABLE ir-sources INTO base_source INDEX id.
          IF count = 0 AND whole = abap_false AND lines( bounds ) = 0
              AND ( base_source-type = `structure` OR base_source-type = `table` ).
            message = |{ plain_name( base_source-name ) }: a structure or a table is compiled only as a whole in moves and CLEAR yet|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            id = 0.
            RETURN.
          ENDIF.
          CONTINUE.
        ENDIF.
        " a structure on the way to the last component is taken whole, and so is one with a subfield
        whole_field = abap_true.
        IF count = 0 AND lines( bounds ) = 0.
          whole_field = whole.
        ENDIF.
        id = component( EXPORTING dump = dump statement = statement base = id node = name_node
                                  whole = whole_field
                        CHANGING ir = ir context = context ).
      ENDLOOP.
    ELSE.
      " a structure is a data object of its own only where it is taken whole or has a subfield
      whole_field = abap_false.
      IF whole = abap_true OR lines( bounds ) > 0.
        whole_field = abap_true.
      ENDIF.
      id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = whole_field
                        CHANGING ir = ir context = context ).
    ENDIF.
    " a group has no storage of its own: a move, CLEAR, FREE and
    " MOVE-CORRESPONDING write the components it spans; other statements do not take it as a target yet, nor its
    " subfields
    IF id > 0.
      READ TABLE ir-sources INTO base_source INDEX id.
      READ TABLE dump-nodes INTO row INDEX statement.
      IF base_source-kind = `group` AND ( lines( bounds ) > 0 OR ( field_kind = `TargetField`
          AND row-kind <> `Move` AND row-kind <> `Clear` AND row-kind <> `Free` AND row-kind <> `MoveCorresponding` ) ).
        message = |{ plain_name( base_source-name ) }: a group is compiled as a target only of a move, CLEAR, FREE and MOVE-CORRESPONDING, and without a subfield, yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        id = 0.
        RETURN.
      ENDIF.
    ENDIF.
    " a write through a field symbol is checked against what it points at
    IF id > 0 AND field_kind = `TargetField`.
      READ TABLE ir-sources INTO base_source INDEX id.
      IF is_field_symbol( base_source-name ) = abap_true OR find( val = base_source-name sub = `->*` ) > 0.
        base_source-write = abap_true.
        MODIFY ir-sources FROM base_source INDEX id.
      ENDIF.
    ENDIF.
    IF id <> 0 AND lines( bounds ) > 0.
      READ TABLE ir-sources INTO base_source INDEX id.
      IF base_source-type = `structure`.
        id = structure_subfield( EXPORTING dump = dump statement = statement base = id bounds = bounds
                                 CHANGING ir = ir context = context ).
      ELSE.
        id = subfield( EXPORTING dump = dump statement = statement base = id bounds = bounds
                       CHANGING ir = ir context = context ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD collect_bounds.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    only = abap_true.
    LOOP AT children INTO child FROM from.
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
    DATA static_offset TYPE i.
    DATA offset_known TYPE abap_bool.
    DATA static_length TYPE i.
    DATA length_known TYPE abap_bool.
    DATA sub_length TYPE i.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA field_size TYPE i.

    id = 0.
    READ TABLE ir-sources INTO base_source INDEX base.
    text = plain_name( base_source-name ).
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
    " the offset and length known when the program is built: literals and constants
    offset_text = bound_static( dump = dump node = offset_node ).
    length_text = bound_text( dump = dump node = length_node ).
    IF length_text <> `*`.
      length_text = bound_static( dump = dump node = length_node ).
    ENDIF.
    size = flat_length( base_source ).
    field_size = field_length( base_source ).

    " the whole field: an offset of 0 or none, and no length, * or the length of the field
    whole = abap_false.
    IF offset_node = 0 OR offset_text = `0`.
      IF length_node = 0 OR length_text = `*`.
        whole = abap_true.
      ELSEIF length_text IS NOT INITIAL AND field_size <> -1 AND length_text = |{ field_size }|.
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
    ELSEIF offset_text IS NOT INITIAL AND flat = abap_true.
      offset_known = abap_true.
      static_offset = offset_text.
    ENDIF.
    length_known = abap_false.
    IF length <> 0 AND length_text IS NOT INITIAL AND flat = abap_true.
      length_known = abap_true.
      static_length = length_text.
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

  METHOD structure_subfield.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA offset_node TYPE i.
    DATA length_node TYPE i.
    DATA offset_text TYPE string.
    DATA length_text TYPE string.
    DATA text TYPE string.
    DATA part TYPE string.
    DATA message TYPE string.
    DATA char TYPE abap_bool.
    DATA size TYPE i.
    DATA view_id TYPE i.

    id = 0.
    READ TABLE ir-sources INTO base_source INDEX base.
    text = plain_name( base_source-name ).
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
    offset_text = bound_static( dump = dump node = offset_node ).
    length_text = bound_text( dump = dump node = length_node ).
    IF length_text <> `*`.
      length_text = bound_static( dump = dump node = length_node ).
    ENDIF.
    " p+0, p(*) and p+0(*) are the structure, also one that takes no subfields
    IF ( offset_node = 0 OR offset_text = `0` ) AND ( length_node = 0 OR length_text = `*` ).
      id = base.
      RETURN.
    ENDIF.
    IF zabap2g_ir=>is_flat( ir = ir structure = base_source-structure ) = abap_false.
      message = |{ text }: offset/length access to a structure that is not flat is not compiled|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    leaves = zabap2g_ir=>leaves( ir = ir structure = base_source-structure ).
    READ TABLE leaves INTO leaf INDEX 1.
    IF sy-subrc <> 0 OR leaf-class <> `char`.
      message = |{ text }: offset/length access to a structure whose first fragment is not character-like is not compiled|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    char = abap_true.
    LOOP AT leaves INTO leaf.
      IF leaf-class <> `char`.
        char = abap_false.
      ENDIF.
    ENDLOOP.
    size = zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
    " a length of all of a character-like structure from offset 0 is the structure
    IF char = abap_true AND ( offset_node = 0 OR offset_text = `0` ) AND length_text = |{ size }|.
      id = base.
      RETURN.
    ENDIF.
    view-kind = `structure_text`.
    view-type = `c`.
    view-length = size.
    view-base = base.
    view_id = zabap2g_ir=>add_source( EXPORTING source = view CHANGING ir = ir ).
    id = subfield( EXPORTING dump = dump statement = statement base = view_id bounds = bounds
                   CHANGING ir = ir context = context ).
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

  METHOD bound_static.
    DATA values TYPE zabap2g_ir=>ty_ids.
    DATA value TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    text = bound_text( dump = dump node = node ).
    IF text IS INITIAL OR text = `*`.
      text = ``.
      RETURN.
    ENDIF.
    IF is_digits( text ) = abap_true.
      text = without_zeros( text ).
      RETURN.
    ENDIF.
    values = bound_values( dump = dump node = node ).
    IF lines( values ) <> 1 OR is_simple_name( text ) = abap_false.
      text = ``.
      RETURN.
    ENDIF.
    READ TABLE values INTO value INDEX 1.
    READ TABLE dump-nodes INTO row INDEX value.
    text = constant_digits( dump = dump token = row-first ).
  ENDMETHOD.

  METHOD constant_digits.
    DATA name_token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA value_node TYPE i.
    DATA value_row TYPE zabap2g_dump=>ty_node.
    DATA last TYPE zabap2g_dump=>ty_token.
    DATA tokens TYPE i.
    DATA raw TYPE string.
    DATA length TYPE i.

    text = ``.
    READ TABLE dump-tokens INTO name_token INDEX token.
    IF name_token-definition = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX name_token-definition.
    IF definition-token = 0.
      RETURN.
    ENDIF.
    " the CONSTANTS statement: the token, in DefinitionName, in the statement
    node = zabap2g_cst=>token_node( dump = dump token = definition-token ).
    IF node = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX node.
    node = row-parent.
    READ TABLE dump-nodes INTO row INDEX node.
    node = row-parent.
    READ TABLE dump-nodes INTO row INDEX node.
    IF node = 0 OR row-level <> `statement` OR row-kind <> `Constant`.
      RETURN.
    ENDIF.
    value_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Value` ).
    IF value_node = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO value_row INDEX value_node.
    READ TABLE dump-tokens INTO last INDEX value_row-last.
    tokens = value_row-last - value_row-first.
    IF tokens = 2 AND to_upper( last-text ) = `INITIAL`.
      text = `0`.
      RETURN.
    ENDIF.
    IF tokens <> 1.
      RETURN.
    ENDIF.
    " VALUE followed by one token: a number literal, a text literal or another constant
    raw = last-text.
    length = strlen( raw ).
    IF length > 2 AND ( raw(1) = `'` OR raw(1) = |`| ).
      length = length - 2.
      raw = raw+1(length).
    ELSEIF last-definition <> 0 AND is_digits( raw ) = abap_false.
      text = constant_digits( dump = dump token = value_row-last ).
      RETURN.
    ENDIF.
    IF raw IS NOT INITIAL AND is_digits( raw ) = abap_true.
      text = without_zeros( raw ).
    ENDIF.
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

  METHOD concatenated_constant.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA index TYPE i.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA quote TYPE string.
    DATA part TYPE string.
    DATA length TYPE i.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    index = row-first.
    WHILE index <= row-last.
      READ TABLE dump-tokens INTO token INDEX index.
      index = index + 1.
      IF token-text = `&`.
        CONTINUE.
      ENDIF.
      " a text symbol, 'abc'(001), has more tokens than the literal
      IF token-text IS INITIAL OR ( token-text(1) <> `'` AND token-text(1) <> |`| ).
        message = |{ zabap2g_cst=>concat_tokens( dump = dump node = node ) }: a text symbol is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      quote = token-text(1).
      length = strlen( token-text ).
      length = length - 2.
      part = token-text+1(length).
      IF quote = `'`.
        part = replace( val = part sub = `''` with = `'` occ = 0 ).
      ELSE.
        part = replace( val = part sub = |``| with = |`| occ = 0 ).
      ENDIF.
      " the parts keep their trailing blanks, and '' adds nothing
      literal-value = literal-value && part.
    ENDWHILE.
    literal-kind = `literal`.
    IF quote = `'`.
      " joined to nothing, the parts give the text field literal '', one blank
      IF literal-value IS INITIAL.
        literal-value = ` `.
        literal-empty = abap_true.
      ENDIF.
      literal-type = `c`.
      literal-length = strlen( literal-value ).
    ELSE.
      literal-type = `string`.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = literal CHANGING ir = ir ).
  ENDMETHOD.

  METHOD constant.
    DATA concatenated_node TYPE i.
    DATA text_node TYPE i.
    DATA integer_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA raw TYPE string.
    DATA quote TYPE string.
    DATA length TYPE i.
    DATA literal TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    id = 0.
    concatenated_node = zabap2g_cst=>direct_child( dump = dump node = constant level = `expression`
                                                   kind = `ConcatenatedConstant` ).
    IF concatenated_node <> 0.
      id = concatenated_constant( EXPORTING dump = dump statement = statement node = concatenated_node
                                  CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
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

  METHOD is_calculated.
    calculated = is_arithmetic( dump = dump node = node ).
    IF call_name( dump = dump node = node ) = `line_index`.
      calculated = abap_true.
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

  METHOD int_calculation.
    DATA calculation TYPE zabap2g_ir=>ty_source.

    id = 0.
    calculation-expression = arithmetic( EXPORTING dump = dump statement = statement node = node
                                         CHANGING ir = ir context = context ).
    IF calculation-expression <> 0.
      calculation-kind = `calculation`.
      calculation-type = `i`.
      id = zabap2g_ir=>add_source( EXPORTING source = calculation CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD function_name.
    name = call_name( dump = dump node = node ).
    CASE name.
      WHEN `abs` OR `sign` OR `ceil` OR `floor` OR `trunc` OR `frac` OR `ipow` OR `strlen` OR `numofchar` OR `charlen`
          OR `xstrlen` OR `lines` OR `round` OR `rescale` OR `nmax` OR `nmin`.
      WHEN OTHERS.
        IF floating_point( name ) = abap_false.
          name = ``.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD is_string_function.
    CASE name.
      WHEN `to_upper` OR `to_lower` OR `to_mixed` OR `from_mixed` OR `find` OR `replace` OR `cmax` OR `cmin`
          OR `distance` OR `substring` OR `substring_from` OR `substring_after` OR `substring_before`
          OR `substring_to` OR `repeat` OR `reverse` OR `insert` OR `condense` OR `shift_left`
          OR `shift_right` OR `translate` OR `segment` OR `find_end` OR `find_any_of` OR `find_any_not_of`
          OR `count` OR `count_any_of` OR `count_any_not_of` OR `escape` OR `utclong_add` OR `utclong_diff`
          OR `utclong_current`.
        result = abap_true.
      WHEN OTHERS.
        result = abap_false.
    ENDCASE.
  ENDMETHOD.

  METHOD floating_point.
    CASE name.
      WHEN `sqrt` OR `exp` OR `log` OR `log10` OR `sin` OR `cos` OR `tan` OR `asin` OR `acos` OR `atan`
          OR `sinh` OR `cosh` OR `tanh`.
        result = abap_true.
      WHEN OTHERS.
        result = abap_false.
    ENDCASE.
  ENDMETHOD.

  METHOD call_name.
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
    calls = chain_parts( dump = dump chain = chain ).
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
  ENDMETHOD.

  METHOD string_function.
    DATA allowed TYPE string.
    DATA texts TYPE string.
    DATA numbers TYPE string.
    DATA given TYPE string.
    DATA param TYPE i.
    DATA list TYPE i.
    DATA nodes TYPE zabap2g_ir=>ty_ids.
    DATA names TYPE ty_strings.
    DATA parameters TYPE zabap2g_ir=>ty_ids.
    DATA parameter TYPE i.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA argument TYPE i.
    DATA parameter_name TYPE string.
    DATA value TYPE i.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA calculation TYPE zabap2g_ir=>ty_source.
    DATA failed TYPE abap_bool.
    DATA text TYPE string.
    DATA argument_text TYPE string.
    DATA message TYPE string.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA link TYPE i.
    DATA last TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_argument.
    DATA index TYPE i.
    DATA stamps TYPE string.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    READ TABLE context-methods WITH TABLE KEY name = name TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      message = |{ name }( ): a method of the same name hides the built-in function; not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " utclong_current( ) has no arguments
    IF name = `utclong_current`.
      result-kind = `string_function`.
      result-name = name.
      result-type = `utclong`.
      id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
      RETURN.
    ENDIF.
    " the parameters of the function: character-like texts, numbers of type i and case
    texts = ` val `.
    numbers = ``.
    CASE name.
      WHEN `find` OR `find_end` OR `find_any_of` OR `find_any_not_of`.
        texts = ` val sub `.
        numbers = ` off len occ `.
      WHEN `count` OR `count_any_of` OR `count_any_not_of`.
        texts = ` val sub `.
        numbers = ` off len `.
      WHEN `escape`.
        numbers = ` format `.
      WHEN `contains` OR `contains_any_of` OR `contains_any_not_of`.
        texts = ` val sub start end `.
        numbers = ` off len occ `.
      WHEN `replace`.
        texts = ` val sub with `.
        numbers = ` off len occ `.
      WHEN `to_mixed` OR `from_mixed`.
        texts = ` val sep `.
        numbers = ` min `.
      WHEN `cmax` OR `cmin`.
        texts = ` val1 val2 val3 val4 val5 val6 val7 val8 val9 `.
      WHEN `distance`.
        texts = ` val1 val2 `.
        numbers = ` max `.
      WHEN `substring`.
        numbers = ` off len `.
      WHEN `substring_from` OR `substring_after` OR `substring_before` OR `substring_to`.
        texts = ` val sub `.
        numbers = ` occ len `.
      WHEN `repeat`.
        numbers = ` occ `.
      WHEN `insert`.
        texts = ` val sub `.
        numbers = ` off `.
      WHEN `condense`.
        texts = ` val del from to `.
      WHEN `shift_left` OR `shift_right`.
        texts = ` val sub `.
        numbers = ` places circular `.
      WHEN `translate`.
        texts = ` val from to `.
      WHEN `segment`.
        texts = ` val sep space `.
        numbers = ` index `.
      WHEN `utclong_add`.
        " the time stamp and the numbers of days and hours (i), minutes (int8) and seconds (decfloat34)
        texts = ``.
        stamps = ` val `.
        numbers = ` days hours minutes seconds `.
      WHEN `utclong_diff`.
        texts = ``.
        stamps = ` high low `.
    ENDCASE.
    allowed = texts && stamps && numbers.
    CASE name.
      WHEN `find` OR `find_end` OR `count` OR `contains` OR `replace` OR `to_mixed` OR `from_mixed`
          OR `substring_from` OR `substring_after` OR `substring_before` OR `substring_to`.
        allowed = allowed && ` case `.
    ENDCASE.
    param = zabap2g_cst=>first_expression( dump = dump node = node kind = `MethodCallParam` ).
    IF param = 0.
      message = |{ text }: a call of a built-in function without arguments|.
      internal_error( dump = dump node = statement message = message ).
    ENDIF.
    " the arguments in the order written: a single Source is val
    list = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `ParameterListS` ).
    IF list = 0.
      argument = zabap2g_cst=>direct_child( dump = dump node = param level = `expression` kind = `Source` ).
      APPEND argument TO nodes.
      APPEND `val` TO names.
    ELSE.
      parameters = zabap2g_cst=>children( dump = dump node = list ).
      LOOP AT parameters INTO parameter.
        READ TABLE dump-nodes INTO row INDEX parameter.
        IF row-level <> `expression` OR row-kind <> `ParameterS`.
          CONTINUE.
        ENDIF.
        name_node = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression`
                                               kind = `ParameterName` ).
        parameter_name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
        parameter_name = to_lower( parameter_name ).
        argument = zabap2g_cst=>direct_child( dump = dump node = parameter level = `expression` kind = `Source` ).
        APPEND argument TO nodes.
        APPEND parameter_name TO names.
      ENDLOOP.
    ENDIF.
    LOOP AT names INTO parameter_name.
      IF find( val = allowed sub = | { parameter_name } | ) = -1.
        message = |{ text }: the parameter { parameter_name } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      given = given && | { parameter_name } |.
    ENDLOOP.
    " replace( ) either with sub, case and occ or with off and len
    IF name = `replace` AND find( val = given sub = ` sub ` ) <> -1
        AND ( find( val = given sub = ` off ` ) <> -1 OR find( val = given sub = ` len ` ) <> -1 ).
      message = |{ text }: sub together with off or len is not compiled|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    failed = abap_false.
    index = 0.
    LOOP AT names INTO parameter_name.
      index = index + 1.
      READ TABLE nodes INTO argument INDEX index.
      argument_text = zabap2g_cst=>concat_tokens( dump = dump node = argument ).
      IF find( val = numbers sub = | { parameter_name } | ) <> -1
          AND is_arithmetic( dump = dump node = argument ) = abap_true.
        " a numeric expression position: calculated with the type the value is converted to, i, or for the minutes
        " and seconds of utclong_add( ) int8 and decfloat34
        CLEAR calculation.
        calculation-expression = arithmetic( EXPORTING dump = dump statement = statement node = argument
                                             CHANGING ir = ir context = context ).
        value = 0.
        IF calculation-expression <> 0.
          calculation-kind = `calculation`.
          CASE parameter_name.
            WHEN `minutes`.
              calculation-type = `int8`.
            WHEN `seconds`.
              calculation-type = `decfloat34`.
            WHEN OTHERS.
              calculation-type = `i`.
          ENDCASE.
          value = zabap2g_ir=>add_source( EXPORTING source = calculation CHANGING ir = ir ).
        ENDIF.
      ELSE.
        value = source( EXPORTING dump = dump statement = statement node = argument what = `operand`
                        CHANGING ir = ir context = context ).
      ENDIF.
      IF value = 0.
        failed = abap_true.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO operand INDEX value.
      IF find( val = stamps sub = | { parameter_name } | ) <> -1.
        " a time stamp: a data object or a call of type utclong
        IF operand-type <> `utclong` OR operand-kind = `calculation`.
          message = |{ argument_text }: a time stamp of type { operand-type } is not compiled here|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          failed = abap_true.
          CONTINUE.
        ENDIF.
      ELSEIF find( val = texts sub = | { parameter_name } | ) <> -1 OR parameter_name = `case`.
        CASE operand-type.
          WHEN `c` OR `n` OR `d` OR `t` OR `string`.
          WHEN OTHERS.
            " cmax( ) and cmin( ) take a constructor expression of any type as the text |{ x }| gives it
            IF operand-kind <> `conversion` OR ( name <> `cmax` AND name <> `cmin` ).
              message = |{ argument_text }: an operand of another type than c, n, d, t or string is not compiled here|.
              not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
              failed = abap_true.
              CONTINUE.
            ENDIF.
        ENDCASE.
      ELSEIF operand-kind <> `calculation`.
        CASE operand-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            message = |{ argument_text }: an operand that is not elementary is not compiled here|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            failed = abap_true.
            CONTINUE.
        ENDCASE.
      ENDIF.
      zabap2g_ir=>append_argument( EXPORTING source = value CHANGING ir = ir first = link ).
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO entry INDEX last.
      entry-kind = parameter_name.
      MODIFY ir-arguments FROM entry INDEX last.
    ENDLOOP.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    result-kind = `string_function`.
    result-name = name.
    " a predicate function is a condition only, the predicate of a condition of kind predicate
    CASE name.
      WHEN `find` OR `find_end` OR `find_any_of` OR `find_any_not_of` OR `count` OR `count_any_of`
          OR `count_any_not_of` OR `distance`.
        result-type = `i`.
      WHEN `contains` OR `contains_any_of` OR `contains_any_not_of`.
        result-type = `bool`.
      WHEN `utclong_add`.
        result-type = `utclong`.
      WHEN `utclong_diff`.
        result-type = `decfloat34`.
      WHEN OTHERS.
        result-type = `string`.
    ENDCASE.
    result-arguments = link.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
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
    id = variable_of( EXPORTING dump = dump statement = statement token = token whole = abap_false
                      CHANGING ir = ir context = context ).
  ENDMETHOD.

  METHOD variable_of.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA declared TYPE zabap2g_dump=>ty_token.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA metas TYPE ty_strings.
    DATA meta TYPE string.
    DATA read_only TYPE abap_bool.
    DATA reference TYPE abap_bool.
    DATA message TYPE string.
    DATA where TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA lower TYPE string.
    DATA helper TYPE ty_helper.
    DATA flow_type TYPE zabap2g_dump=>ty_type.
    DATA flow_use TYPE ty_flow_use.

    id = 0.
    READ TABLE dump-tokens INTO row INDEX token.
    IF row-definition = 0.
      where = zabap2g_cst=>where( dump = dump node = statement ).
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |internal error in abap2go: { where }: { row-text }: variable not found|.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX row-definition.
    " a field symbol used outside the body of a LOOP AT … ASSIGNING it: the loop's pointer may be read there
    " (pointer_slots); its declaration is no use
    IF is_field_symbol( row-text ) = abap_true AND definition-token <> token.
      " one that lives in the session may be read in another procedure or call
      READ TABLE context-assigning WITH KEY table_line = row-definition TRANSPORTING NO FIELDS.
      IF sy-subrc <> 0 OR session_part( definition = row-definition context = context ) IS NOT INITIAL.
        READ TABLE context-escaped WITH KEY table_line = row-definition TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          APPEND row-definition TO context-escaped.
        ENDIF.
      ENDIF.
    ENDIF.
    " a field symbol or a data reference variable: where it is used tells pointer_slots whether a pointer into rows
    " is read after the rows moved; its declaration is no use
    IF is_field_symbol( row-text ) = abap_false.
      CLEAR flow_type.
      READ TABLE dump-types INTO flow_type INDEX definition-type.
    ENDIF.
    IF is_field_symbol( row-text ) = abap_true OR flow_type-kind = `dref`.
      context-flow_last = row-definition.
      IF definition-token <> token.
        flow_use-symbol = row-definition.
        flow_use-unit = lines( context-units ) + 1.
        APPEND flow_use TO context-flow_uses.
      ENDIF.
    ELSE.
      context-flow_last = 0.
    ENDIF.
    SPLIT definition-meta AT `,` INTO TABLE metas.
    read_only = abap_false.
    reference = abap_false.
    LOOP AT metas INTO meta.
      IF meta = `read_only`.
        read_only = abap_true.
      ELSEIF meta = `importing` OR meta = `changing`.
        reference = abap_true.
      ENDIF.
    ENDLOOP.
    CLEAR declared.
    IF definition-token <> 0.
      READ TABLE dump-tokens INTO declared INDEX definition-token.
    ENDIF.
    " the built-in constants of type c LENGTH 1: space and the flags of the type pool ABAP
    IF definition-token = 0.
      source-kind = `literal`.
      source-type = `c`.
      source-length = 1.
      lower = to_lower( row-text ).
      CASE lower.
        WHEN `abap_true` OR `abap_on`.
          source-value = `X`.
        WHEN `abap_false` OR `abap_off` OR `space`.
          source-value = ` `.
        WHEN `abap_undefined`.
          source-value = `-`.
        WHEN OTHERS.
          source-kind = ``.
      ENDCASE.
      IF source-kind = `literal`.
        id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
        RETURN.
      ENDIF.
      CLEAR source.
    ENDIF.
    " an IMPORTING parameter is read-only; a constant is its literal, or else a variable of the procedure that
    " declares it
    IF reference = abap_true.
      read_only = abap_false.
    ELSEIF read_only = abap_true AND definition-token <> 0.
      id = constant_value( EXPORTING dump = dump statement = statement definition = definition
                           CHANGING ir = ir context = context ).
      IF id <> 0.
        RETURN.
      ENDIF.
      IF declared-file <> context-file OR is_attribute( dump = dump definition = definition ) = abap_true.
        message = |{ row-text }: only a constant of the procedure, or one that is a literal of its own type, is compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      read_only = abap_false.
    ENDIF.
    IF definition-token <> 0 AND is_attribute( dump = dump definition = definition ) = abap_true.
      message = |{ row-text }: an attribute is compiled only as an instance attribute through a reference, ref->attr, yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " built-in data objects (abap_true, space, sy) and constants are not variables of the root
    IF definition-token = 0 OR declared-file <> context-file OR read_only = abap_true.
      message = |{ row-text }: only variables declared with DATA or as parameters, and constants, are compiled yet, not built-in data objects|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    " a helper field of LET, with the type of its first declaration
    lower = to_lower( row-text ).
    READ TABLE context-helpers INTO helper WITH TABLE KEY name = lower.
    IF sy-subrc = 0.
      source = helper-source.
      IF whole = abap_true OR ( source-type <> `structure` AND source-type <> `table` ).
        id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
        RETURN.
      ENDIF.
      CLEAR source.
    ENDIF.
    READ TABLE dump-types INTO type INDEX definition-type.
    IF type-kind = `structure`.
      IF whole = abap_false.
        message = |{ row-text }: a structure is compiled only as a whole in moves and CLEAR yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      source-structure = structure_type( EXPORTING dump = dump type = definition-type CHANGING ir = ir context = context ).
      IF source-structure = 0.
        message = |{ row-text }: a structure with components of other than elementary types is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ELSEIF type-kind = `table`.
      source-table = table_type( EXPORTING dump = dump type = definition-type CHANGING ir = ir context = context ).
      IF source-table = 0.
        message = |{ row-text }: type { type-text } is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      IF whole = abap_false.
        message = |{ row-text }: a table is compiled only as a whole in moves and CLEAR yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ELSEIF type-kind = `ref`.
      message = |{ row-text }: a reference is compiled only as the target of CATCH ... INTO and before -> yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ELSEIF type-kind = `dref`.
      source-table = reference_type( EXPORTING dump = dump type = definition-type CHANGING ir = ir context = context ).
      IF source-table = 0.
        message = |{ row-text }: a reference to a reference or to a generic type is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ELSEIF type-kind = `other`.
      message = |{ row-text }: type { type-text } is not compiled yet, only elementary types|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    source-kind = `variable`.
    source-name = to_lower( row-text ) && session_part( definition = row-definition context = context ).
    source-reference = reference.
    source-type = type-kind.
    source-length = type-length.
    source-decimals = type-decimals.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD structure_type.
    DATA known TYPE ty_structure.
    DATA row TYPE zabap2g_dump=>ty_component.
    DATA component_type TYPE zabap2g_dump=>ty_type.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA components TYPE zabap2g_ir=>ty_components.
    DATA group TYPE zabap2g_ir=>ty_group.
    DATA groups TYPE zabap2g_ir=>ty_groups.
    DATA structure TYPE zabap2g_dump=>ty_type.

    " types that differ only in their names are one structure
    READ TABLE dump-types INTO structure INDEX type.
    READ TABLE context-structures INTO known WITH TABLE KEY type = structure-same.
    IF sy-subrc = 0.
      id = known-structure.
      RETURN.
    ENDIF.
    id = 0.
    LOOP AT dump-components INTO row.
      IF row-structure = structure-same.
        READ TABLE dump-types INTO component_type INDEX row-type.
        " a group (INCLUDE ... AS name) has no storage: a view of the components right before it, which line up with
        " those of its type; a plain include is a group without a name, which
        " counts only for the length in bytes
        IF row-group <> 0.
          CLEAR group.
          group-name = row-name.
          group-count = row-group.
          group-first = lines( components ) - row-group + 1.
          group-nested = structure_type( EXPORTING dump = dump type = row-type CHANGING ir = ir context = context ).
          IF group-nested = 0.
            RETURN.
          ENDIF.
          APPEND group TO groups.
          CONTINUE.
        ENDIF.
        IF component_type-kind = `other` OR component_type-kind = `ref`.
          RETURN.
        ENDIF.
        component-table = 0.
        component-nested = 0.
        IF component_type-kind = `dref`.
          component-table = reference_type( EXPORTING dump = dump type = row-type CHANGING ir = ir context = context ).
          IF component-table = 0.
            RETURN.
          ENDIF.
        ENDIF.
        IF component_type-kind = `structure`.
          component-nested = structure_type( EXPORTING dump = dump type = row-type CHANGING ir = ir context = context ).
          IF component-nested = 0.
            RETURN.
          ENDIF.
        ENDIF.
        IF component_type-kind = `table`.
          component-table = table_type( EXPORTING dump = dump type = row-type CHANGING ir = ir context = context ).
          IF component-table = 0.
            RETURN.
          ENDIF.
        ENDIF.
        component-name = row-name.
        component-type = component_type-kind.
        component-length = component_type-length.
        component-decimals = component_type-decimals.
        APPEND component TO components.
      ENDIF.
    ENDLOOP.
    ir-structures = ir-structures + 1.
    id = ir-structures.
    LOOP AT components INTO component.
      component-structure = id.
      APPEND component TO ir-components.
    ENDLOOP.
    LOOP AT groups INTO group.
      group-structure = id.
      APPEND group TO ir-groups.
    ENDLOOP.
    known-type = structure-same.
    known-structure = id.
    INSERT known INTO TABLE context-structures.
  ENDMETHOD.

  METHOD component.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA message TYPE string.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA position TYPE i.
    DATA group TYPE zabap2g_ir=>ty_group.

    id = 0.
    READ TABLE ir-sources INTO base_source INDEX base.
    name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    name = to_lower( name ).
    IF base_source-type <> `structure`.
      message = |{ plain_name( base_source-name ) }-{ name }: a component of a data object of type { base_source-type } is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    LOOP AT ir-components INTO row.
      IF row-structure = base_source-structure.
        position = position + 1.
        IF row-name = name.
          IF row-type = `table` AND whole = abap_false.
            message = |{ plain_name( base_source-name ) }-{ name }: a table is compiled only as a whole in moves and CLEAR yet|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            RETURN.
          ENDIF.
          IF row-type = `structure` AND whole = abap_false.
            message = |{ plain_name( base_source-name ) }-{ name }: a structure is compiled only as a whole in moves and CLEAR yet|.
            not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
            RETURN.
          ENDIF.
          id = component_source( EXPORTING base = base component = row position = position CHANGING ir = ir ).
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
    " a group (INCLUDE ... AS name): a structure without storage of its own
    LOOP AT ir-groups INTO group.
      IF group-structure = base_source-structure AND group-name = name.
        IF whole = abap_false.
          message = |{ plain_name( base_source-name ) }-{ name }: a structure is compiled only as a whole in moves and CLEAR yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          RETURN.
        ENDIF.
        id = group_source( EXPORTING base = base group = group CHANGING ir = ir ).
        RETURN.
      ENDIF.
    ENDLOOP.
    message = |{ plain_name( base_source-name ) } has no component { name }|.
    internal_error( dump = dump node = statement message = message ).
  ENDMETHOD.

  METHOD compatible.
    DATA row TYPE zabap2g_ir=>ty_component.
    DATA other TYPE zabap2g_ir=>ty_component.
    DATA left TYPE zabap2g_ir=>ty_components.
    DATA right TYPE zabap2g_ir=>ty_components.
    DATA index TYPE i.

    same = abap_false.
    LOOP AT ir-components INTO row.
      IF row-structure = a.
        APPEND row TO left.
      ENDIF.
      IF row-structure = b.
        APPEND row TO right.
      ENDIF.
    ENDLOOP.
    IF lines( left ) <> lines( right ).
      RETURN.
    ENDIF.
    LOOP AT left INTO row.
      index = index + 1.
      READ TABLE right INTO other INDEX index.
      IF row-type <> other-type OR row-length <> other-length OR row-decimals <> other-decimals.
        RETURN.
      ENDIF.
      IF row-type = `table` AND compatible_tables( ir = ir a = row-table b = other-table ) = abap_false.
        RETURN.
      ENDIF.
      IF row-type = `structure` AND compatible( ir = ir a = row-nested b = other-nested ) = abap_false.
        RETURN.
      ENDIF.
    ENDLOOP.
    same = abap_true.
  ENDMETHOD.

  METHOD delete_in_loop.
    DATA looped TYPE i.
    DATA table TYPE zabap2g_ir=>ty_table.

    LOOP AT context-looped INTO looped.
      IF compatible_tables( ir = ir a = looped b = deleted ) = abap_true.
        READ TABLE ir-tables INTO table INDEX deleted.
        table-slots = abap_true.
        MODIFY ir-tables FROM table INDEX deleted.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD reference_type.
    DATA reference TYPE zabap2g_dump=>ty_type.
    DATA target TYPE zabap2g_dump=>ty_type.
    DATA entry TYPE zabap2g_ir=>ty_reference.
    DATA row TYPE zabap2g_ir=>ty_reference.
    DATA index TYPE i.

    id = 0.
    READ TABLE dump-types INTO reference INDEX type.
    READ TABLE dump-types INTO target INDEX reference-row.
    CASE target-kind.
      WHEN `other` OR `ref` OR `dref`.
        RETURN.
      WHEN `table`.
        entry-table = table_type( EXPORTING dump = dump type = reference-row CHANGING ir = ir context = context ).
        IF entry-table = 0.
          RETURN.
        ENDIF.
      WHEN `structure`.
        entry-structure = structure_type( EXPORTING dump = dump type = reference-row CHANGING ir = ir context = context ).
        IF entry-structure = 0.
          RETURN.
        ENDIF.
    ENDCASE.
    entry-type = target-kind.
    entry-length = target-length.
    entry-decimals = target-decimals.
    LOOP AT ir-references INTO row.
      index = index + 1.
      IF row = entry.
        id = index.
        RETURN.
      ENDIF.
    ENDLOOP.
    APPEND entry TO ir-references.
    id = lines( ir-references ).
  ENDMETHOD.

  METHOD dereference.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA reference TYPE zabap2g_ir=>ty_reference.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO base_source INDEX base.
    READ TABLE ir-references INTO reference INDEX base_source-table.
    source-kind = `variable`.
    source-name = |{ base_source-name }->*|.
    source-base = base.
    source-reference = base_source-reference.
    source-type = reference-type.
    source-length = reference-length.
    source-decimals = reference-decimals.
    source-structure = reference-structure.
    source-table = reference-table.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD pointer_slots.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA changed TYPE zabap2g_ir=>ty_ids.
    DATA other TYPE i.
    DATA index TYPE i.
    DATA pointed TYPE abap_bool.
    DATA unknown TYPE abap_bool.
    DATA pointer TYPE ty_loop_pointer.

    " a field symbol of LOOP AT … ASSIGNING used only in the body of its loop, which moves no row, is a plain pointer
    LOOP AT context-loop_pointers INTO pointer.
      READ TABLE context-escaped WITH KEY table_line = pointer-symbol TRANSPORTING NO FIELDS.
      IF sy-subrc = 0 OR loop_moves_rows( ir = ir pointer = pointer ) = abap_true.
        READ TABLE ir-tables INTO table INDEX pointer-table.
        table-pointed = abap_true.
        MODIFY ir-tables FROM table INDEX pointer-table.
      ENDIF.
    ENDLOOP.
    " READ TABLE … ASSIGNING | REFERENCE INTO and ASSIGN itab[ … ]: by the positions of the uses of the pointer
    flow_pointed( EXPORTING context = context CHANGING ir = ir ).
    pointed = abap_false.
    LOOP AT ir-tables INTO table.
      IF table-pointed = abap_true AND table-slots = abap_false.
        pointed = abap_true.
      ENDIF.
    ENDLOOP.
    IF pointed = abap_false.
      RETURN.
    ENDIF.
    unknown = abap_false.
    LOOP AT ir-sources INTO source.
      IF source-kind = `call`.
        unknown = abap_true.
      ENDIF.
    ENDLOOP.
    LOOP AT ir-statements INTO statement.
      other = row_move( ir = ir statement = statement ).
      IF other = -1.
        unknown = abap_true.
      ELSEIF other <> 0.
        APPEND other TO changed.
      ENDIF.
    ENDLOOP.
    LOOP AT ir-tables INTO table.
      index = index + 1.
      IF table-pointed = abap_false OR table-slots = abap_true.
        CONTINUE.
      ENDIF.
      pointed = unknown.
      LOOP AT changed INTO other.
        IF compatible_tables( ir = ir a = index b = other ) = abap_true.
          pointed = abap_true.
        ENDIF.
      ENDLOOP.
      IF pointed = abap_true.
        table-slots = abap_true.
        MODIFY ir-tables FROM table INDEX index.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD loop_moves_rows.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA index TYPE i.
    DATA next TYPE i.

    moves = abap_true.
    index = pointer-first_source.
    WHILE index <= pointer-last_source.
      READ TABLE ir-sources INTO source INDEX index.
      IF source-kind = `call`.
        RETURN.
      ENDIF.
      index = index + 1.
    ENDWHILE.
    index = pointer-first_statement.
    WHILE index <= pointer-last_statement.
      READ TABLE ir-statements INTO statement INDEX index.
      index = index + 1.
      CASE statement-kind.
        WHEN `call` OR `raise`.
          RETURN.
        WHEN `assign`.
          " ASSIGN, GET REFERENCE and REF of the field symbol or a part of it: a pointer that outlives the loop
          next = statement-value.
          WHILE next <> 0.
            READ TABLE ir-sources INTO source INDEX next.
            IF source-name = pointer-name.
              RETURN.
            ENDIF.
            next = source-base.
          ENDWHILE.
        WHEN OTHERS.
          next = row_move( ir = ir statement = statement ).
          IF next = -1.
            RETURN.
          ELSEIF next <> 0 AND compatible_tables( ir = ir a = pointer-table b = next ) = abap_true.
            RETURN.
          ENDIF.
      ENDCASE.
    ENDWHILE.
    moves = abap_false.
  ENDMETHOD.

  METHOD row_move.
    DATA source TYPE zabap2g_ir=>ty_source.

    table = 0.
    CASE statement-kind.
      WHEN `call` OR `raise`.
        table = -1.
      WHEN `read` OR `loop` OR `members` OR `modify` OR `describe_table` OR `assign` OR `data` OR `line_function`
          OR `line_check` OR `written`.
      WHEN OTHERS.
        IF statement-variable <> 0.
          READ TABLE ir-sources INTO source INDEX statement-variable.
          IF source-type = `table`.
            table = source-table.
          ELSEIF source-type = `structure` AND source-kind <> `substring`
              AND zabap2g_ir=>has_tables( ir = ir structure = source-structure ) = abap_true.
            table = -1.
          ENDIF.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD flow_close.
    DATA unit TYPE ty_unit.

    unit-statements = lines( ir-statements ).
    unit-sources = lines( ir-sources ).
    unit-procedure = context-procedure.
    APPEND unit TO context-units.
  ENDMETHOD.

  METHOD flow_pointer.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA pointer TYPE ty_flow_pointer.
    DATA use TYPE ty_flow_use.
    DATA metas TYPE ty_strings.
    DATA meta TYPE string.
    DATA tracked TYPE abap_bool.
    DATA count TYPE i.

    " a field symbol or a data reference variable of the procedure, not a parameter, an attribute or a component
    tracked = abap_false.
    READ TABLE ir-sources INTO source INDEX target.
    IF source-kind = `variable` AND source-reference = abap_false AND context-flow_last <> 0.
      READ TABLE dump-definitions INTO definition INDEX context-flow_last.
      IF to_lower( definition-name ) = source-name.
        tracked = abap_true.
      ENDIF.
      SPLIT definition-meta AT `,` INTO TABLE metas.
      LOOP AT metas INTO meta.
        IF meta = `importing` OR meta = `exporting` OR meta = `changing` OR meta = `returning` OR meta = `static`.
          tracked = abap_false.
        ENDIF.
      ENDLOOP.
      " REFERENCE INTO <fs> sets the reference <fs> points at, which is read under other names too
      IF source-write = abap_true.
        tracked = abap_false.
      ENDIF.
    ENDIF.
    " a write through the pointer is checked against the keys, whatever pointer_slots decides about slots
    READ TABLE ir-tables INTO table_row INDEX table.
    table_row-written = abap_true.
    IF tracked = abap_false.
      table_row-pointed = abap_true.
    ENDIF.
    MODIFY ir-tables FROM table_row INDEX table.
    IF tracked = abap_false.
      RETURN.
    ENDIF.
    pointer-symbol = context-flow_last.
    pointer-name = source-name.
    pointer-table = table.
    pointer-unit = lines( context-units ) + 1.
    IF source-type = `dref`.
      pointer-reference = abap_true.
    ENDIF.
    " the target is pointed elsewhere: no read of what it pointed at before
    count = lines( context-flow_uses ).
    READ TABLE context-flow_uses INTO use INDEX count.
    IF sy-subrc = 0 AND use-symbol = pointer-symbol AND use-unit = pointer-unit.
      DELETE context-flow_uses INDEX count.
    ENDIF.
    APPEND pointer TO context-flow_pointers.
  ENDMETHOD.

  METHOD flow_pointed.
    DATA unit TYPE ty_unit.
    DATA flow_loop TYPE ty_flow_loop.
    DATA use TYPE ty_flow_use.
    DATA move TYPE ty_flow_use.
    DATA pointer TYPE ty_flow_pointer.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA starts TYPE zabap2g_ir=>ty_ids.
    DATA statement_units TYPE zabap2g_ir=>ty_ids.
    DATA source_units TYPE zabap2g_ir=>ty_ids.
    DATA assigns TYPE zabap2g_ir=>ty_ids.
    DATA named TYPE zabap2g_ir=>ty_ids.
    DATA moves TYPE ty_flow_uses.
    DATA allowed TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.
    DATA names TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    DATA count TYPE i.
    DATA index TYPE i.
    DATA position TYPE i.
    DATA start TYPE i.
    DATA reach TYPE i.
    DATA procedure TYPE i.
    DATA moved TYPE i.
    DATA next TYPE i.
    DATA escaped TYPE abap_bool.
    DATA prefix TYPE string.

    IF context-flow_pointers IS INITIAL.
      RETURN.
    ENDIF.
    count = lines( context-units ).
    " the first unit of the outermost loop around each unit, the unit itself outside loops: a unit reaches every unit
    " from there on
    index = 1.
    WHILE index <= count.
      APPEND index TO starts.
      index = index + 1.
    ENDWHILE.
    LOOP AT context-flow_loops INTO flow_loop.
      index = flow_loop-first.
      WHILE index <= flow_loop-last.
        READ TABLE starts INTO start INDEX index.
        IF flow_loop-first < start.
          start = flow_loop-first.
          MODIFY starts FROM start INDEX index.
        ENDIF.
        index = index + 1.
      ENDWHILE.
    ENDLOOP.
    " the unit of each statement, and the changes of tables
    position = 1.
    index = 0.
    LOOP AT ir-statements INTO statement.
      index = index + 1.
      WHILE position < count.
        READ TABLE context-units INTO unit INDEX position.
        IF unit-statements >= index.
          EXIT.
        ENDIF.
        position = position + 1.
      ENDWHILE.
      APPEND position TO statement_units.
      moved = row_move( ir = ir statement = statement ).
      IF moved <> 0.
        move-symbol = moved.
        move-unit = position.
        APPEND move TO moves.
      ENDIF.
      IF statement-kind = `assign`.
        APPEND index TO assigns.
      ENDIF.
    ENDLOOP.
    " the unit of each source, the calls, and the sources that name a data reference variable with a pointer
    LOOP AT context-flow_pointers INTO pointer.
      IF pointer-reference = abap_true.
        INSERT pointer-name INTO TABLE names.
      ENDIF.
    ENDLOOP.
    position = 1.
    index = 0.
    LOOP AT ir-sources INTO source.
      index = index + 1.
      WHILE position < count.
        READ TABLE context-units INTO unit INDEX position.
        IF unit-sources >= index.
          EXIT.
        ENDIF.
        position = position + 1.
      ENDWHILE.
      APPEND position TO source_units.
      IF source-kind = `call`.
        move-symbol = -1.
        move-unit = position.
        APPEND move TO moves.
      ELSEIF source-kind = `variable` AND names IS NOT INITIAL.
        READ TABLE names WITH TABLE KEY table_line = source-name TRANSPORTING NO FIELDS.
        IF sy-subrc = 0.
          APPEND index TO named.
        ENDIF.
      ENDIF.
    ENDLOOP.
    " what a data reference variable is used for without copying it: declared, written, pointed elsewhere,
    " dereferenced, compared and asked whether it is bound or initial
    IF names IS NOT INITIAL.
      LOOP AT ir-statements INTO statement.
        CASE statement-kind.
          WHEN `data` OR `move` OR `clear` OR `assign`.
            INSERT statement-variable INTO TABLE allowed.
          WHEN `read` OR `loop`.
            INSERT statement-target INTO TABLE allowed.
        ENDCASE.
      ENDLOOP.
      LOOP AT ir-sources INTO source.
        IF source-base <> 0 AND find( val = source-name sub = `->` ) > 0.
          INSERT source-base INTO TABLE allowed.
        ENDIF.
      ENDLOOP.
      LOOP AT ir-conditions INTO condition.
        IF condition-kind = `bound` OR condition-kind = `initial` OR condition-kind = `compare_ref`.
          INSERT condition-left INTO TABLE allowed.
          INSERT condition-right INTO TABLE allowed.
        ENDIF.
      ENDLOOP.
    ENDIF.

    LOOP AT context-flow_pointers INTO pointer.
      READ TABLE context-units INTO unit INDEX pointer-unit.
      procedure = unit-procedure.
      escaped = abap_false.
      " used in another procedure: a global field symbol or data reference variable
      LOOP AT context-flow_uses INTO use WHERE symbol = pointer-symbol.
        READ TABLE context-units INTO unit INDEX use-unit.
        IF unit-procedure <> procedure.
          escaped = abap_true.
        ENDIF.
      ENDLOOP.
      " a field symbol or a reference taken from it: ASSIGN, GET REFERENCE and REF of it, of a part of it or of what
      " it points at
      prefix = |{ pointer-name }->|.
      LOOP AT assigns INTO index.
        READ TABLE statement_units INTO position INDEX index.
        READ TABLE context-units INTO unit INDEX position.
        IF unit-procedure <> procedure.
          CONTINUE.
        ENDIF.
        READ TABLE ir-statements INTO statement INDEX index.
        next = statement-value.
        WHILE next <> 0.
          READ TABLE ir-sources INTO source INDEX next.
          IF source-name = pointer-name OR find( val = source-name sub = prefix ) = 0.
            escaped = abap_true.
          ENDIF.
          next = source-base.
        ENDWHILE.
      ENDLOOP.
      " a data reference variable copied, passed or compared otherwise
      IF pointer-reference = abap_true.
        LOOP AT named INTO index.
          READ TABLE ir-sources INTO source INDEX index.
          READ TABLE source_units INTO position INDEX index.
          READ TABLE context-units INTO unit INDEX position.
          IF source-name <> pointer-name OR unit-procedure <> procedure.
            CONTINUE.
          ENDIF.
          READ TABLE allowed WITH TABLE KEY table_line = index TRANSPORTING NO FIELDS.
          IF sy-subrc <> 0.
            escaped = abap_true.
          ENDIF.
        ENDLOOP.
      ENDIF.
      " a change the statement reaches, and a use that change reaches
      IF escaped = abap_false.
        READ TABLE starts INTO start INDEX pointer-unit.
        reach = 0.
        LOOP AT moves INTO move.
          IF move-unit < start.
            CONTINUE.
          ENDIF.
          READ TABLE context-units INTO unit INDEX move-unit.
          IF unit-procedure <> procedure.
            CONTINUE.
          ENDIF.
          IF move-symbol <> -1 AND compatible_tables( ir = ir a = pointer-table b = move-symbol ) = abap_false.
            CONTINUE.
          ENDIF.
          READ TABLE starts INTO position INDEX move-unit.
          IF reach = 0 OR position < reach.
            reach = position.
          ENDIF.
        ENDLOOP.
        IF reach <> 0.
          LOOP AT context-flow_uses INTO use WHERE symbol = pointer-symbol.
            IF use-unit >= reach.
              escaped = abap_true.
            ENDIF.
          ENDLOOP.
        ENDIF.
      ENDIF.
      IF escaped = abap_true.
        READ TABLE ir-tables INTO table INDEX pointer-table.
        table-pointed = abap_true.
        MODIFY ir-tables FROM table INDEX pointer-table.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD symbol_definition.
    DATA symbol_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.

    symbol_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `FieldSymbol` ).
    READ TABLE dump-nodes INTO row INDEX symbol_node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    id = token-definition.
  ENDMETHOD.

  METHOD paged_rows.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA inserted TYPE zabap2g_ir=>ty_ids.
    DATA other TYPE i.
    DATA index TYPE i.

    LOOP AT ir-statements INTO statement.
      IF statement-variable = 0.
        CONTINUE.
      ENDIF.
      " a single row by the key: not at an index, not LINES OF
      IF statement-kind = `insert` AND find( val = statement-options sub = ` index` ) < 0
            AND find( val = statement-options sub = ` lines` ) < 0
          OR statement-kind = `collect`.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        IF source-type = `table` AND source-table <> 0.
          APPEND source-table TO inserted.
        ENDIF.
      ENDIF.
    ENDLOOP.
    IF inserted IS INITIAL.
      RETURN.
    ENDIF.
    LOOP AT ir-tables INTO table.
      index = index + 1.
      IF table-kind <> `sorted` OR table-slots = abap_true OR table-base <> 0.
        CONTINUE.
      ENDIF.
      LOOP AT inserted INTO other.
        IF compatible_tables( ir = ir a = index b = other ) = abap_true.
          table-paged = abap_true.
          MODIFY ir-tables FROM table INDEX index.
          EXIT.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD slotted_structures.
    DATA group TYPE zabap2g_ir=>ty_group.
    DATA seeds TYPE zabap2g_ir=>ty_ids.
    DATA seed TYPE i.
    DATA number TYPE i.

    " a plain include is no data object, so only the groups with a name count
    LOOP AT ir-groups INTO group.
      IF group-name IS NOT INITIAL.
        APPEND group-structure TO seeds.
        APPEND group-nested TO seeds.
      ENDIF.
    ENDLOOP.
    IF seeds IS INITIAL.
      RETURN.
    ENDIF.
    CLEAR ir-slotted.
    WHILE number < ir-structures.
      number = number + 1.
      LOOP AT seeds INTO seed.
        IF compatible( ir = ir a = number b = seed ) = abap_true.
          APPEND number TO ir-slotted.
          EXIT.
        ENDIF.
      ENDLOOP.
    ENDWHILE.
  ENDMETHOD.

  METHOD compatible_tables.
    DATA left TYPE zabap2g_ir=>ty_table.
    DATA right TYPE zabap2g_ir=>ty_table.

    same = abap_false.
    READ TABLE ir-tables INTO left INDEX a.
    READ TABLE ir-tables INTO right INDEX b.
    IF left-kind <> right-kind OR left-unique <> right-unique OR left-keys <> right-keys
        OR left-secondary <> right-secondary.
      RETURN.
    ENDIF.
    IF left-row_type = `table` AND compatible_tables( ir = ir a = left-row_table b = right-row_table ) = abap_false.
      RETURN.
    ENDIF.
    IF left-row_type <> right-row_type OR left-row_length <> right-row_length
        OR left-row_decimals <> right-row_decimals.
      RETURN.
    ENDIF.
    IF left-row_type = `structure` AND compatible( ir = ir a = left-row_structure b = right-row_structure ) = abap_false.
      RETURN.
    ENDIF.
    same = abap_true.
  ENDMETHOD.

  METHOD table_type.
    DATA known TYPE ty_known_table.
    DATA table TYPE zabap2g_dump=>ty_type.
    DATA row_type TYPE zabap2g_dump=>ty_type.
    DATA keys TYPE string.
    DATA entry TYPE zabap2g_ir=>ty_table.
    DATA key_table TYPE zabap2g_ir=>ty_table.
    DATA secondary TYPE zabap2g_dump=>ty_secondary_key.

    " types that differ only in their names are one table type
    READ TABLE dump-types INTO table INDEX type.
    READ TABLE context-tables INTO known WITH TABLE KEY type = table-same.
    IF sy-subrc = 0.
      id = known-table.
      RETURN.
    ENDIF.
    id = 0.
    READ TABLE dump-types INTO row_type INDEX table-row.
    CASE row_type-kind.
      WHEN `other` OR `ref`.
        RETURN.
      WHEN `dref`.
        entry-row_table = reference_type( EXPORTING dump = dump type = table-row CHANGING ir = ir context = context ).
        IF entry-row_table = 0.
          RETURN.
        ENDIF.
      WHEN `table`.
        entry-row_table = table_type( EXPORTING dump = dump type = table-row CHANGING ir = ir context = context ).
        IF entry-row_table = 0.
          RETURN.
        ENDIF.
      WHEN `structure`.
        entry-row_structure = structure_type( EXPORTING dump = dump type = table-row CHANGING ir = ir context = context ).
        IF entry-row_structure = 0.
          RETURN.
        ENDIF.
    ENDCASE.
    entry-kind = table-access.
    entry-row_type = row_type-kind.
    entry-row_length = row_type-length.
    entry-row_decimals = row_type-decimals.
    entry-sorted = abap_false.
    IF table-access = `sorted`.
      entry-sorted = abap_true.
    ENDIF.
    " a hashed table keeps its rows in slots, which its hash index points at
    entry-slots = abap_false.
    IF table-access = `hashed`.
      entry-slots = abap_true.
    ENDIF.
    entry-unique = table-unique.
    LOOP AT dump-secondary_keys INTO secondary.
      IF secondary-table = type.
        entry-slots = abap_true.
      ENDIF.
    ENDLOOP.
    " the table is in the IR before its keys are checked, so that key_component finds it; a refused key takes it out
    APPEND entry TO ir-tables.
    id = lines( ir-tables ).
    keys = ``.
    IF key_paths( EXPORTING dump = dump ir = ir type = type name = `` table = id access = table-access
                  CHANGING keys = keys ) = abap_false.
      DELETE ir-tables INDEX id.
      id = 0.
      RETURN.
    ENDIF.
    entry-keys = keys.
    key_table = entry.
    key_table-base = id.
    key_table-slots = abap_true.
    LOOP AT dump-secondary_keys INTO secondary.
      IF secondary-table <> type.
        CONTINUE.
      ENDIF.
      keys = ``.
      IF key_paths( EXPORTING dump = dump ir = ir type = type name = secondary-name table = id
                              access = secondary-access
                    CHANGING keys = keys ) = abap_false.
        DELETE ir-tables FROM id.
        id = 0.
        RETURN.
      ENDIF.
      key_table-number = key_table-number + 1.
      key_table-name = secondary-name.
      key_table-kind = secondary-access.
      key_table-sorted = abap_false.
      IF secondary-access = `sorted`.
        key_table-sorted = abap_true.
      ENDIF.
      key_table-unique = secondary-unique.
      key_table-keys = keys.
      APPEND key_table TO ir-tables.
      entry-secondary = |{ entry-secondary };{ secondary-access }{ secondary-unique } { keys }|.
    ENDLOOP.
    MODIFY ir-tables FROM entry INDEX id.
    known-type = table-same.
    known-table = id.
    INSERT known INTO TABLE context-tables.
  ENDMETHOD.

  METHOD key_paths.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA key TYPE zabap2g_dump=>ty_key.
    DATA component TYPE zabap2g_ir=>ty_component.

    ok = abap_false.
    LOOP AT dump-keys INTO key.
      IF key-table = type AND key-key = name.
        component = zabap2g_ir=>key_component( ir = ir table = table path = key-component ).
        CASE component-type.
          WHEN `structure` OR `table` OR `ref` OR ``.
            " a key component is elementary or a structure without tables, the row (table_line) or a component of it:
            " the components of the structure, in their order
            IF component-type <> `structure`
                OR zabap2g_ir=>has_tables( ir = ir structure = component-nested ) = abap_true.
              RETURN.
            ENDIF.
            IF access = `hashed`.
              " an f in it as an f that is a component of its own
              leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
              READ TABLE leaves WITH KEY type = `f` TRANSPORTING NO FIELDS.
              IF sy-subrc = 0.
                RETURN.
              ENDIF.
            ENDIF.
          WHEN `f`.
            " whether a hashed key of f compares by value or by representation is open
            IF access = `hashed`.
              RETURN.
            ENDIF.
        ENDCASE.
        IF keys IS NOT INITIAL.
          keys = keys && ` `.
        ENDIF.
        keys = keys && key-component.
      ENDIF.
    ENDLOOP.
    ok = abap_true.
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
  METHOD call_chain.
    DATA chain TYPE i.
    DATA name_node TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA first TYPE i.
    DATA second TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level = `expression` AND row-kind = `MethodCallChain`.
      chain = node.
    ELSE.
      IF row-level = `expression`.
        children = zabap2g_cst=>children( dump = dump node = node ).
        IF lines( children ) <> 1.
          RETURN.
        ENDIF.
      ENDIF.
      chain = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `MethodCallChain` ).
    ENDIF.
    IF chain = 0.
      RETURN.
    ENDIF.
    children = chain_parts( dump = dump chain = chain ).
    READ TABLE children INTO first INDEX 1.
    READ TABLE dump-nodes INTO row INDEX first.
    IF lines( children ) = 1 AND row-kind = `MethodCall`.
      " m( ) of a method of the class being lowered; anything else is a built-in function
      name_node = zabap2g_cst=>direct_child( dump = dump node = first level = `expression` kind = `MethodName` ).
      text = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
      text = to_lower( text ).
      READ TABLE context-methods WITH TABLE KEY name = text TRANSPORTING NO FIELDS.
      IF sy-subrc <> 0 OR context-class IS INITIAL OR function_name( dump = dump node = node ) IS NOT INITIAL.
        RETURN.
      ENDIF.
      id = chain.
    ELSEIF lines( children ) = 3 AND row-kind = `ClassName`.
      READ TABLE children INTO second INDEX 2.
      text = zabap2g_cst=>concat_tokens( dump = dump node = second ).
      IF text = `=>`.
        id = chain.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD call_statement.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    statement-kind = `call`.
    statement-value = method_call( EXPORTING dump = dump statement = node chain = chain value = abap_false
                                   CHANGING ir = ir context = context ).
    IF statement-value <> 0.
      zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
    ENDIF.
  ENDMETHOD.

  METHOD subroutines.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA form TYPE ty_form.
    DATA call TYPE ty_form.
    DATA caller TYPE ty_form.
    DATA calls TYPE ty_forms.
    DATA node TYPE i.
    DATA id TYPE i.
    DATA index TYPE i.
    DATA changed TYPE abap_bool.
    DATA called TYPE abap_bool.

    " the subroutines, and the PERFORMs by their first token; the nodes of a file follow each other
    READ TABLE dump-nodes INTO row INDEX root.
    node = root.
    WHILE sy-subrc = 0 AND ( node = root OR row-parent <> 0 ).
      IF ( row-level = `structure` OR row-level = `statement` ) AND ( row-kind = `Form` OR row-kind = `Perform` ).
        id = zabap2g_cst=>first_expression( dump = dump node = node kind = `FormName` ).
        IF id <> 0.
          CLEAR form.
          form-name = to_upper( zabap2g_cst=>concat_tokens( dump = dump node = id ) ).
          form-node = node.
          form-first = row-first.
          form-last = row-last.
          IF row-kind = `Perform`.
            APPEND form TO calls.
          ELSEIF row-level = `structure`.
            APPEND form TO context-forms.
          ENDIF.
        ENDIF.
      ENDIF.
      node = node + 1.
      READ TABLE dump-nodes INTO row INDEX node.
    ENDWHILE.
    " a subroutine is reached by a PERFORM outside of every subroutine, or in one that is reached
    changed = abap_true.
    WHILE changed = abap_true.
      changed = abap_false.
      LOOP AT calls INTO call.
        called = abap_true.
        LOOP AT context-forms INTO caller.
          IF call-first >= caller-first AND call-first <= caller-last.
            called = caller-reached.
          ENDIF.
        ENDLOOP.
        IF called = abap_false.
          CONTINUE.
        ENDIF.
        index = 0.
        LOOP AT context-forms INTO form.
          index = index + 1.
          IF form-name = call-name AND form-reached = abap_false.
            form-reached = abap_true.
            MODIFY context-forms FROM form INDEX index.
            changed = abap_true.
          ENDIF.
        ENDLOOP.
      ENDLOOP.
    ENDWHILE.
    " what they name of the program's data objects
    LOOP AT context-forms INTO form.
      IF form-reached = abap_false.
        CONTINUE.
      ENDIF.
      id = form-first.
      WHILE id <= form-last.
        READ TABLE dump-tokens INTO token INDEX id.
        id = id + 1.
        IF token-definition = 0.
          CONTINUE.
        ENDIF.
        READ TABLE dump-definitions INTO definition INDEX token-definition.
        IF definition-token <> 0 AND ( definition-token < form-first OR definition-token > form-last ).
          INSERT token-definition INTO TABLE context-shared.
        ENDIF.
      ENDWHILE.
    ENDLOOP.
  ENDMETHOD.

  METHOD session_part.
    part = ``.
    READ TABLE context-shared WITH TABLE KEY table_line = definition TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      part = `.global`.
      RETURN.
    ENDIF.
    READ TABLE context-statics WITH TABLE KEY table_line = definition TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      part = `.static`.
    ENDIF.
  ENDMETHOD.

  METHOD static_definition.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.

    name_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `DefinitionName` ).
    IF name_node = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-nodes INTO row INDEX name_node.
    READ TABLE dump-tokens INTO token INDEX row-first.
    IF token-definition <> 0.
      INSERT token-definition INTO TABLE context-statics.
    ENDIF.
  ENDMETHOD.

  METHOD perform_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA form TYPE ty_form.
    DATA found TYPE i.
    DATA head TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA method TYPE i.
    DATA index TYPE i.
    DATA called TYPE zabap2g_ir=>ty_source.
    DATA statement TYPE zabap2g_ir=>ty_statement.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    children = zabap2g_cst=>children( dump = dump node = node ).
    child = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `FormName` ).
    IF child = 0 OR lines( children ) <> 3.
      message = |{ text }: only PERFORM of a subroutine of the program by its name, without parameters, is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    name = to_upper( zabap2g_cst=>concat_tokens( dump = dump node = child ) ).
    LOOP AT context-forms INTO form.
      IF form-name = name.
        found = form-node.
      ENDIF.
    ENDLOOP.
    IF found = 0.
      message = |{ text }: only a subroutine of the report is compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    LOOP AT ir-methods INTO entry.
      index = index + 1.
      IF entry-class IS INITIAL AND entry-name = name.
        method = index.
      ENDIF.
    ENDLOOP.
    IF method = 0.
      " RAISING changes nothing yet: an exception it does not name leaves the subroutine under its own class as well,
      " not as CX_SY_NO_HANDLER
      head = zabap2g_cst=>direct_child( dump = dump node = found level = `statement` kind = `Form` ).
      children = zabap2g_cst=>children( dump = dump node = head ).
      LOOP AT children INTO child.
        READ TABLE dump-nodes INTO row INDEX child.
        IF row-level = `expression` AND row-kind <> `FormName` AND row-kind <> `FormRaising`.
          text = zabap2g_cst=>concat_tokens( dump = dump node = head ).
          message = |{ text }: a subroutine with parameters is not compiled yet|.
          not_compiled( EXPORTING dump = dump node = head message = message CHANGING context = context ).
          RETURN.
        ENDIF.
      ENDLOOP.
      CLEAR entry.
      entry-name = name.
      APPEND entry TO ir-methods.
      method = lines( ir-methods ).
    ENDIF.
    called-kind = `call`.
    called-method = method.
    statement-kind = `call`.
    statement-value = zabap2g_ir=>add_source( EXPORTING source = called CHANGING ir = ir ).
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD method_call.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA call TYPE i.
    DATA class_node TYPE i.
    DATA name_node TYPE i.
    DATA param TYPE i.
    DATA class TYPE string.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA method TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA actuals TYPE ty_actuals.
    DATA arguments TYPE i.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA returning TYPE zabap2g_ir=>ty_source.

    id = 0.
    text = zabap2g_cst=>concat_tokens( dump = dump node = chain ).
    children = chain_parts( dump = dump chain = chain ).
    IF lines( children ) = 1.
      READ TABLE children INTO call INDEX 1.
      class = context-class.
    ELSE.
      READ TABLE children INTO class_node INDEX 1.
      READ TABLE children INTO call INDEX 3.
      class = zabap2g_cst=>concat_tokens( dump = dump node = class_node ).
      class = to_upper( class ).
    ENDIF.
    name_node = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodName` ).
    param = zabap2g_cst=>direct_child( dump = dump node = call level = `expression` kind = `MethodCallParam` ).
    IF name_node = 0 OR param = 0.
      message = |{ text }: this call is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
    name = to_upper( name ).
    method = method_of( EXPORTING dump = dump statement = statement class = class name = name instance = 0
                        CHANGING ir = ir context = context ).
    IF actual_parameters( EXPORTING dump = dump statement = statement param = param
                          CHANGING actuals = actuals context = context ) = abap_false.
      RETURN.
    ENDIF.
    IF method = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-methods INTO entry INDEX method.
    IF value = abap_true AND entry-returning = 0.
      message = |{ text }: a method without a RETURNING parameter has no value|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    IF bind_arguments( EXPORTING dump = dump statement = statement method = method actuals = actuals text = text
                       CHANGING ir = ir context = context arguments = arguments ) = abap_false.
      RETURN.
    ENDIF.

    result-kind = `call`.
    result-method = method.
    result-arguments = arguments.
    IF entry-returning <> 0.
      READ TABLE ir-sources INTO returning INDEX entry-returning.
      result-type = returning-type.
      result-length = returning-length.
      result-decimals = returning-decimals.
      result-structure = returning-structure.
      result-table = returning-table.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
  ENDMETHOD.

  METHOD bind_arguments.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA actual TYPE ty_actual.
    DATA formal TYPE zabap2g_ir=>ty_argument.
    DATA formal_source TYPE zabap2g_ir=>ty_source.
    DATA actual_id TYPE i.
    DATA passed TYPE zabap2g_ir=>ty_source.
    DATA importing TYPE i.
    DATA next TYPE i.
    DATA found TYPE abap_bool.
    DATA failed TYPE abap_bool.
    DATA changing TYPE ty_names.
    DATA changed TYPE ty_name.
    DATA components TYPE zabap2g_ir=>ty_ids.
    DATA component TYPE i.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    success = abap_false.
    READ TABLE ir-methods INTO entry INDEX method.

    " the IMPORTING parameters, for the one unnamed actual parameter
    next = entry-parameters.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO formal INDEX next.
      IF formal-kind = `importing`.
        importing = importing + 1.
      ENDIF.
      next = formal-next.
    ENDWHILE.

    " one actual parameter for each formal parameter, in the order of the definition
    failed = abap_false.
    next = entry-parameters.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO formal INDEX next.
      READ TABLE ir-sources INTO formal_source INDEX formal-source.
      found = abap_false.
      LOOP AT actuals INTO actual.
        IF actual-kind = formal-kind.
          IF actual-name = to_upper( formal_source-name ) OR ( actual-name IS INITIAL AND importing = 1 ).
            found = abap_true.
            EXIT.
          ENDIF.
        ENDIF.
      ENDLOOP.
      actual_id = 0.
      IF found = abap_false.
        message = |{ text }: no actual parameter for { formal_source-name }, which is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      ELSEIF formal-kind = `importing`.
        actual_id = actual_source( EXPORTING dump = dump statement = statement node = actual-node
                                   CHANGING ir = ir context = context ).
      ELSE.
        actual_id = target( EXPORTING dump = dump statement = statement node = actual-node
                            CHANGING ir = ir context = context ).
      ENDIF.
      IF actual_id <> 0.
        READ TABLE ir-sources INTO passed INDEX actual_id.
        IF formal-kind = `changing` AND passed-kind <> `variable`.
          message = |{ text }: only a variable is compiled as the actual parameter of { formal_source-name } yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          actual_id = 0.
        ELSEIF passed-type <> formal_source-type OR passed-length <> formal_source-length
            OR passed-decimals <> formal_source-decimals.
          message = |{ text }: only an actual parameter of the type of { formal_source-name } is compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          actual_id = 0.
        ELSEIF passed-type = `structure`
            AND compatible( ir = ir a = passed-structure b = formal_source-structure ) = abap_false.
          message = |{ text }: only an actual parameter of the type of { formal_source-name } is compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          actual_id = 0.
        ELSEIF passed-type = `table`
            AND compatible_tables( ir = ir a = passed-table b = formal_source-table ) = abap_false.
          message = |{ text }: only an actual parameter of the type of { formal_source-name } is compiled yet|.
          not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
          actual_id = 0.
        ENDIF.
      ENDIF.
      IF actual_id = 0.
        failed = abap_true.
      ELSE.
        zabap2g_ir=>append_argument( EXPORTING source = actual_id CHANGING ir = ir first = arguments ).
        IF formal-kind = `changing`.
          changed-name = passed-name.
          INSERT changed INTO TABLE changing.
        ELSEIF passed-kind = `component`.
          APPEND actual_id TO components.
        ENDIF.
      ENDIF.
      next = formal-next.
    ENDWHILE.
    IF failed = abap_true.
      RETURN.
    ENDIF.
    " a component is passed as a copy; that is passing by reference only while the method changes no part of its
    " structure, which it could through a CHANGING parameter of the same call
    LOOP AT components INTO component.
      READ TABLE ir-sources INTO passed INDEX component.
      READ TABLE ir-sources INTO base INDEX passed-base.
      READ TABLE changing WITH TABLE KEY name = base-name TRANSPORTING NO FIELDS.
      IF sy-subrc = 0.
        message = |{ text }: a component of a structure that is also a CHANGING actual parameter is not compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
    ENDLOOP.
    success = abap_true.
  ENDMETHOD.

  METHOD actual_parameters.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA keyword TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA actual TYPE ty_actual.

    success = abap_true.
    text = zabap2g_cst=>concat_tokens( dump = dump node = param ).
    message = |{ text }: only actual parameters for EXPORTING and CHANGING are compiled yet|.
    children = zabap2g_cst=>children( dump = dump node = param ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `Source`.
          actual-name = ``.
          actual-node = child.
          actual-kind = `importing`.
          APPEND actual TO actuals.
        WHEN `ParameterListS`.
          parameter_list( EXPORTING dump = dump list = child kind = `importing` CHANGING actuals = actuals ).
        WHEN `MethodParameters`.
          inner = zabap2g_cst=>children( dump = dump node = child ).
          LOOP AT inner INTO child.
            READ TABLE dump-nodes INTO row INDEX child.
            IF row-level = `token`.
              keyword = upper_text( dump = dump node = child ).
            ELSEIF keyword = `EXPORTING` AND row-kind = `ParameterListS`.
              parameter_list( EXPORTING dump = dump list = child kind = `importing` CHANGING actuals = actuals ).
            ELSEIF keyword = `CHANGING` AND row-kind = `ParameterListT`.
              parameter_list( EXPORTING dump = dump list = child kind = `changing` CHANGING actuals = actuals ).
            ELSE.
              success = abap_false.
            ENDIF.
          ENDLOOP.
        WHEN OTHERS.
          success = abap_false.
      ENDCASE.
    ENDLOOP.
    IF success = abap_false.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD parameter_list.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA name_node TYPE i.
    DATA actual TYPE ty_actual.

    children = zabap2g_cst=>children( dump = dump node = list ).
    LOOP AT children INTO child.
      name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `ParameterName` ).
      actual-name = zabap2g_cst=>concat_tokens( dump = dump node = name_node ).
      actual-name = to_upper( actual-name ).
      IF kind = `importing`.
        actual-node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Source` ).
      ELSE.
        actual-node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `Target` ).
      ENDIF.
      actual-kind = kind.
      APPEND actual TO actuals.
    ENDLOOP.
  ENDMETHOD.

  METHOD actual_source.
    DATA inner TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA constant_node TYPE i.
    DATA template_node TYPE i.
    DATA chain TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA passed TYPE zabap2g_ir=>ty_source.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.

    id = 0.
    inner = unparenthesized( dump = dump node = node ).
    text = zabap2g_cst=>concat_tokens( dump = dump node = inner ).
    message = |{ text }: only a literal, a constant, a variable, a component, a template or a chain of && is compiled as an actual parameter yet|.
    IF is_value( dump = dump node = inner ) = abap_true.
      id = whole_value( EXPORTING dump = dump statement = statement node = inner CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = inner ).
    IF lines( children ) = 1.
      constant_node = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `Constant` ).
      chain = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression` kind = `FieldChain` ).
      template_node = zabap2g_cst=>direct_child( dump = dump node = inner level = `expression`
                                                 kind = `StringTemplate` ).
    ENDIF.
    " a template or a chain is computed when the call is made and passed as a copy, as a literal is. It is passed to
    " a parameter of type string only, so ALPHA takes the length of its operand
    IF template_node <> 0.
      id = template( EXPORTING dump = dump statement = statement node = template_node
                     CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF chain_operator( dump = dump node = inner ) <> 0.
      id = string_chain( EXPORTING dump = dump statement = statement node = inner
                         CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF constant_node <> 0.
      id = constant( EXPORTING dump = dump statement = statement constant = constant_node
                     CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF is_simple_name( text ) = abap_true.
      READ TABLE dump-nodes INTO row INDEX inner.
      id = variable_of( EXPORTING dump = dump statement = statement token = row-first whole = abap_true
                        CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    IF chain <> 0.
      children = chain_parts( dump = dump chain = chain ).
      id = designator( EXPORTING dump = dump statement = statement children = children field_kind = `SourceField`
                                 whole = abap_true
                       CHANGING ir = ir context = context ).
      IF id = -1.
        id = 0.
      ELSEIF id <> 0.
        READ TABLE ir-sources INTO passed INDEX id.
        IF passed-kind = `component` OR passed-kind = `variable` OR passed-kind = `literal`.
          " the parameter points into the rows of a table expression, as a field symbol does (pointer_slots)
          WHILE passed-base <> 0.
            READ TABLE ir-sources INTO base_source INDEX passed-base.
            IF is_table_line( name = passed-name whole = abap_true ) = abap_true.
              READ TABLE ir-tables INTO table INDEX base_source-table.
              table-pointed = abap_true.
              MODIFY ir-tables FROM table INDEX base_source-table.
            ENDIF.
            passed = base_source.
          ENDWHILE.
          RETURN.
        ENDIF.
        id = 0.
      ELSE.
        RETURN.
      ENDIF.
    ENDIF.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD method_of.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA object TYPE i.
    DATA file TYPE i.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA definition TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA saved_file TYPE i.
    DATA saved_class TYPE string.
    DATA success TYPE abap_bool.

    id = 0.
    LOOP AT ir-methods INTO entry.
      id = id + 1.
      IF entry-class = class AND entry-name = name.
        RETURN.
      ENDIF.
    ENDLOOP.
    id = 0.
    object = class_object( dump = dump name = class ).
    IF object <> 0.
      file = main_file( dump = dump object = object ).
    ENDIF.
    IF file <> 0.
      READ TABLE dump-sources INTO source INDEX file.
    ENDIF.
    IF source-root <> 0.
      definition = find_definition( dump = dump node = source-root name = name ).
    ENDIF.
    IF definition = 0.
      message = |{ class }=>{ name }: only methods defined in a global class itself are compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    text = zabap2g_cst=>first_text( dump = dump node = definition ).
    IF ( instance = 0 AND to_upper( text ) <> `CLASS` ) OR ( instance <> 0 AND to_upper( text ) <> `METHODS` ).
      message = |{ class }=>{ name }: only static methods are compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.

    " the parameters are data objects of the class's source
    saved_file = context-file.
    saved_class = context-class.
    context-file = file.
    context-class = class.
    CLEAR entry.
    entry-class = class.
    entry-name = name.
    entry-instance = instance.
    success = signature( EXPORTING dump = dump definition = definition
                         CHANGING ir = ir context = context method = entry ).
    context-file = saved_file.
    context-class = saved_class.
    IF success = abap_false.
      RETURN.
    ENDIF.
    APPEND entry TO ir-methods.
    id = lines( ir-methods ).
  ENDMETHOD.

  METHOD class_object.
    DATA object TYPE zabap2g_dump=>ty_object.
    DATA index TYPE i.

    id = 0.
    LOOP AT dump-objects INTO object.
      index = index + 1.
      IF object-type = `CLAS` AND object-name = name.
        id = index.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD main_file.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA index TYPE i.

    id = 0.
    LOOP AT dump-sources INTO source.
      index = index + 1.
      IF source-object = object AND source-main = abap_true.
        id = index.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD find_definition.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA method_name TYPE i.
    DATA text TYPE string.

    id = 0.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level = `statement` AND row-kind = `MethodDef`.
      method_name = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `MethodName` ).
      IF method_name <> 0.
        text = zabap2g_cst=>concat_tokens( dump = dump node = method_name ).
        IF to_upper( text ) = name.
          id = node.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    " the definition part only, not the implementation
    IF row-level <> `structure` OR row-kind = `ClassImplementation`.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      id = find_definition( dump = dump node = child name = name ).
      IF id <> 0.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD signature.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name_node TYPE i.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.

    success = abap_true.
    text = zabap2g_cst=>concat_tokens( dump = dump node = definition ).
    children = zabap2g_cst=>children( dump = dump node = definition ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level <> `expression`.
        CONTINUE.
      ENDIF.
      CASE row-kind.
        WHEN `MethodName`.
        WHEN `MethodDefImporting`.
          IF parameters( EXPORTING dump = dump definition = definition node = child kind = `importing`
                         CHANGING ir = ir context = context method = method ) = abap_false.
            success = abap_false.
          ENDIF.
        WHEN `MethodDefChanging`.
          IF parameters( EXPORTING dump = dump definition = definition node = child kind = `changing`
                         CHANGING ir = ir context = context method = method ) = abap_false.
            success = abap_false.
          ENDIF.
        WHEN `MethodDefReturning`.
          name_node = zabap2g_cst=>direct_child( dump = dump node = child level = `expression` kind = `MethodParamName` ).
          READ TABLE dump-nodes INTO name_row INDEX name_node.
          method-returning = variable_of( EXPORTING dump = dump statement = definition token = name_row-first
                                                    whole = abap_true
                                          CHANGING ir = ir context = context ).
          IF method-returning = 0.
            success = abap_false.
          ENDIF.
        WHEN OTHERS.
          message = |{ text }: only IMPORTING, CHANGING and RETURNING are compiled yet|.
          not_compiled( EXPORTING dump = dump node = definition message = message CHANGING context = context ).
          success = abap_false.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD parameters.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA inner TYPE zabap2g_ir=>ty_ids.
    DATA param TYPE i.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA source TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA last TYPE i.
    DATA link TYPE i.

    success = abap_true.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        text = upper_text( dump = dump node = child ).
        IF text = `IMPORTING` OR text = `CHANGING`.
          CONTINUE.
        ENDIF.
      ENDIF.
      text = zabap2g_cst=>concat_tokens( dump = dump node = child ).
      inner = zabap2g_cst=>children( dump = dump node = child ).
      param = 0.
      IF row-kind = `MethodParamOptional` AND lines( inner ) = 1.
        READ TABLE inner INTO param INDEX 1.
      ENDIF.
      name_node = 0.
      IF param <> 0.
        " by reference: the name first; VALUE( name ) passes by value
        inner = zabap2g_cst=>children( dump = dump node = param ).
        READ TABLE inner INTO name_node INDEX 1.
        READ TABLE dump-nodes INTO name_row INDEX name_node.
        IF name_row-kind <> `MethodParamName`.
          name_node = 0.
        ENDIF.
      ENDIF.
      IF name_node = 0.
        message = |{ text }: only a parameter passed by reference, without OPTIONAL, DEFAULT or PREFERRED PARAMETER, is compiled yet|.
        not_compiled( EXPORTING dump = dump node = definition message = message CHANGING context = context ).
        success = abap_false.
        CONTINUE.
      ENDIF.
      source = variable_of( EXPORTING dump = dump statement = definition token = name_row-first whole = abap_true
                            CHANGING ir = ir context = context ).
      IF source = 0.
        success = abap_false.
        CONTINUE.
      ENDIF.
      link = method-parameters.
      zabap2g_ir=>append_argument( EXPORTING source = source CHANGING ir = ir first = link ).
      method-parameters = link.
      last = lines( ir-arguments ).
      READ TABLE ir-arguments INTO argument INDEX last.
      argument-kind = kind.
      MODIFY ir-arguments FROM argument INDEX last.
    ENDLOOP.
  ENDMETHOD.

  METHOD method_bodies.
    DATA index TYPE i.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA inner TYPE ty_context.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA method TYPE ty_name.
    DATA object TYPE i.
    DATA file TYPE i.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA implementation TYPE i.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA count TYPE i.
    DATA position TYPE i.
    DATA body TYPE zabap2g_ir=>ty_ids.
    DATA method_nodes TYPE ty_method_nodes.
    DATA method_node TYPE ty_method_node.
    DATA form TYPE ty_form.
    DATA walked TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.

    " the bodies call more methods, which are appended to the methods and lowered in turn
    index = 1.
    WHILE index <= lines( ir-methods ).
      READ TABLE ir-methods INTO entry INDEX index.
      implementation = 0.
      object = 0.
      IF entry-class IS INITIAL.
        " a subroutine of the report
        file = context-file.
        LOOP AT context-forms INTO form.
          IF form-name = entry-name.
            implementation = form-node.
          ENDIF.
        ENDLOOP.
      ELSE.
        object = class_object( dump = dump name = entry-class ).
        file = main_file( dump = dump object = object ).
        READ TABLE dump-sources INTO source INDEX file.
        " each source is walked once, for the implementations of all its methods
        READ TABLE walked WITH TABLE KEY table_line = source-root TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          INSERT source-root INTO TABLE walked.
          add_method_nodes( EXPORTING dump = dump root = source-root node = source-root
                            CHANGING methods = method_nodes ).
        ENDIF.
        READ TABLE method_nodes INTO method_node WITH TABLE KEY root = source-root name = entry-name.
        IF sy-subrc = 0.
          implementation = method_node-node.
        ENDIF.
      ENDIF.
      IF implementation = 0.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |internal error in abap2go: { entry-class }=>{ entry-name }: no implementation|.
      ENDIF.
      CLEAR inner.
      inner-file = file.
      inner-class = entry-class.
      inner-instance = entry-instance.
      inner-forms = context-forms.
      inner-shared = context-shared.
      inner-structures = context-structures.
      inner-tables = context-tables.
      inner-findings = context-findings.
      " the flow goes on in the method, a procedure of its own (pointer_slots)
      flow_close( EXPORTING ir = ir CHANGING context = context ).
      inner-procedure = index.
      inner-units = context-units.
      inner-flow_loops = context-flow_loops.
      inner-flow_uses = context-flow_uses.
      inner-flow_pointers = context-flow_pointers.
      inner-escaped = context-escaped.
      inner-loop_pointers = context-loop_pointers.
      LOOP AT dump-attributes INTO attribute.
        IF object <> 0 AND attribute-object = object AND attribute-key = `METHOD`.
          method-name = to_lower( attribute-value ).
          INSERT method INTO TABLE inner-methods.
        ENDIF.
      ENDLOOP.
      entry-body = zabap2g_ir=>new_list( CHANGING ir = ir ).
      MODIFY ir-methods FROM entry INDEX index.
      " without METHOD and ENDMETHOD, FORM and ENDFORM
      children = zabap2g_cst=>children( dump = dump node = implementation ).
      count = lines( children ).
      position = 0.
      CLEAR body.
      LOOP AT children INTO child.
        position = position + 1.
        IF position > 1 AND position < count.
          APPEND child TO body.
        ENDIF.
      ENDLOOP.
      nodes( EXPORTING dump = dump nodes = body list = entry-body CHANGING ir = ir context = inner ).
      flow_close( EXPORTING ir = ir CHANGING context = inner ).
      context-structures = inner-structures.
      context-tables = inner-tables.
      context-findings = inner-findings.
      context-units = inner-units.
      context-flow_loops = inner-flow_loops.
      context-flow_uses = inner-flow_uses.
      context-flow_pointers = inner-flow_pointers.
      context-escaped = inner-escaped.
      context-loop_pointers = inner-loop_pointers.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD class_type.
    DATA entry TYPE zabap2g_ir=>ty_class.
    DATA chain TYPE ty_strings.
    DATA current TYPE string.
    DATA index TYPE i.
    DATA object TYPE i.
    DATA file TYPE i.
    DATA source TYPE zabap2g_dump=>ty_source.
    DATA message TYPE string.
    DATA exception TYPE abap_bool.
    DATA done TYPE abap_bool.
    DATA link TYPE i.

    id = 0.
    LOOP AT ir-classes INTO entry.
      id = id + 1.
      IF entry-name = name.
        RETURN.
      ENDIF.
    ENDLOOP.
    id = 0.
    " the class and its superclasses, up to CX_ROOT for an exception class
    exception = abap_false.
    current = name.
    WHILE current IS NOT INITIAL AND exception = abap_false.
      IF class_object( dump = dump name = current ) = 0 OR lines( chain ) > 1000.
        EXIT.
      ENDIF.
      APPEND current TO chain.
      IF current = `CX_ROOT`.
        exception = abap_true.
      ENDIF.
      current = superclass( dump = dump name = current ).
    ENDWHILE.
    IF exception = abap_false.
      message = |{ name }: only references to global exception classes are compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    CLEAR entry.
    entry-name = name.
    " the attributes of the superclasses first
    index = lines( chain ).
    WHILE index > 0.
      READ TABLE chain INTO current INDEX index.
      object = class_object( dump = dump name = current ).
      file = main_file( dump = dump object = object ).
      CLEAR source.
      IF file <> 0.
        READ TABLE dump-sources INTO source INDEX file.
      ENDIF.
      IF source-root <> 0.
        link = entry-attributes.
        done = class_attributes( EXPORTING dump = dump statement = statement node = source-root
                                 CHANGING ir = ir context = context first = link ).
        entry-attributes = link.
        IF done = abap_false.
          RETURN.
        ENDIF.
      ENDIF.
      index = index - 1.
    ENDWHILE.
    APPEND entry TO ir-classes.
    id = lines( ir-classes ).
  ENDMETHOD.

  METHOD class_attributes.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA name_node TYPE i.
    DATA name_row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA attribute TYPE zabap2g_ir=>ty_source.
    DATA source TYPE i.
    DATA text TYPE string.
    DATA message TYPE string.

    success = abap_true.
    READ TABLE dump-nodes INTO row INDEX node.
    IF row-level = `statement` AND row-kind = `Data`.
      name_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `DefinitionName` ).
      READ TABLE dump-nodes INTO name_row INDEX name_node.
      READ TABLE dump-tokens INTO token INDEX name_row-first.
      READ TABLE dump-definitions INTO definition INDEX token-definition.
      READ TABLE dump-types INTO type INDEX definition-type.
      IF name_node = 0 OR token-definition = 0 OR type-kind = `structure` OR type-kind = `table`
          OR type-kind = `ref` OR type-kind = `dref` OR type-kind = `other`.
        text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
        message = |{ text }: only an attribute of an elementary type is compiled yet|.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        success = abap_false.
        RETURN.
      ENDIF.
      attribute-kind = `variable`.
      attribute-name = definition-name.
      attribute-type = type-kind.
      attribute-length = type-length.
      attribute-decimals = type-decimals.
      source = zabap2g_ir=>add_source( EXPORTING source = attribute CHANGING ir = ir ).
      zabap2g_ir=>append_argument( EXPORTING source = source CHANGING ir = ir first = first ).
      RETURN.
    ENDIF.
    IF row-level = `structure` AND row-kind = `Data`.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: only an attribute of an elementary type is compiled yet|.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      success = abap_false.
      RETURN.
    ENDIF.
    " the definition part only; CLASS-DATA is no part of an instance
    IF row-level <> `structure` OR row-kind = `ClassImplementation`.
      RETURN.
    ENDIF.
    children = zabap2g_cst=>children( dump = dump node = node ).
    LOOP AT children INTO child.
      IF class_attributes( EXPORTING dump = dump statement = statement node = child
                           CHANGING ir = ir context = context first = first ) = abap_false.
        success = abap_false.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD superclass.
    DATA object TYPE i.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.

    parent = ``.
    object = class_object( dump = dump name = name ).
    IF object = 0.
      RETURN.
    ENDIF.
    LOOP AT dump-attributes INTO attribute.
      IF attribute-object = object AND attribute-key = `SUPER`.
        parent = attribute-value.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD constructor_class.
    DATA current TYPE string.
    DATA object TYPE i.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA steps TYPE i.

    owner = ``.
    current = class.
    " steps ends a cycle of superclasses, which the frontend refuses anyway
    WHILE current IS NOT INITIAL AND steps < 1000.
      object = class_object( dump = dump name = current ).
      LOOP AT dump-attributes INTO attribute.
        IF attribute-object = object AND attribute-key = `METHOD` AND attribute-value = `CONSTRUCTOR`.
          owner = current.
          RETURN.
        ENDIF.
      ENDLOOP.
      current = superclass( dump = dump name = current ).
      steps = steps + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD is_attribute.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.

    attribute = abap_false.
    node = zabap2g_cst=>token_node( dump = dump token = definition-token ).
    WHILE node <> 0.
      READ TABLE dump-nodes INTO row INDEX node.
      " the parameters of a method are declared in its definition
      IF row-level = `statement` AND row-kind = `MethodDef`.
        RETURN.
      ENDIF.
      IF row-level = `structure` AND row-kind = `ClassDefinition`.
        attribute = abap_true.
        RETURN.
      ENDIF.
      node = row-parent.
    ENDWHILE.
  ENDMETHOD.

  METHOD token_type.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.

    CLEAR type.
    READ TABLE dump-tokens INTO row INDEX token.
    IF row-definition = 0.
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX row-definition.
    READ TABLE dump-types INTO type INDEX definition-type.
  ENDMETHOD.

  METHOD reference_variable.
    DATA row TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA declared TYPE zabap2g_dump=>ty_token.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.
    DATA where TYPE string.

    id = 0.
    READ TABLE dump-tokens INTO row INDEX token.
    IF row-definition = 0.
      where = zabap2g_cst=>where( dump = dump node = statement ).
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |internal error in abap2go: { where }: { row-text }: variable not found|.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX row-definition.
    READ TABLE dump-types INTO type INDEX definition-type.
    message = |{ row-text }: only a reference variable declared with DATA, or me in an instance constructor, is compiled here yet|.
    IF type-kind <> `ref`.
      not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    source-kind = `variable`.
    source-name = to_lower( row-text ) && session_part( definition = row-definition context = context ).
    source-type = `ref`.
    IF definition-token = 0.
      " me, in the instance constructor being lowered
      IF definition-name <> `me` OR context-instance = 0.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      source-class = context-instance.
    ELSE.
      READ TABLE dump-tokens INTO declared INDEX definition-token.
      IF declared-file <> context-file OR definition-meta IS NOT INITIAL
          OR is_attribute( dump = dump definition = definition ) = abap_true.
        not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
        RETURN.
      ENDIF.
      source-class = class_type( EXPORTING dump = dump statement = statement name = type-text
                                 CHANGING ir = ir context = context ).
      IF source-class = 0.
        RETURN.
      ENDIF.
    ENDIF.
    id = zabap2g_ir=>add_source( EXPORTING source = source CHANGING ir = ir ).
  ENDMETHOD.

  METHOD attribute.
    DATA base TYPE i.
    DATA base_source TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE zabap2g_ir=>ty_class.
    DATA name TYPE string.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA field TYPE zabap2g_ir=>ty_source.
    DATA result TYPE zabap2g_ir=>ty_source.
    DATA message TYPE string.

    id = 0.
    base = reference_variable( EXPORTING dump = dump statement = statement token = token
                               CHANGING ir = ir context = context ).
    IF base = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO base_source INDEX base.
    READ TABLE ir-classes INTO entry INDEX base_source-class.
    name = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    name = to_lower( name ).
    next = entry-attributes.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO field INDEX argument-source.
      IF field-name = name.
        result = field.
        result-kind = `attribute`.
        result-name = |{ base_source-name }->{ name }|.
        result-base = base.
        id = zabap2g_ir=>add_source( EXPORTING source = result CHANGING ir = ir ).
        RETURN.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    message = |{ plain_name( base_source-name ) }->{ name }: only an instance attribute declared with DATA is compiled yet|.
    not_compiled( EXPORTING dump = dump node = statement message = message CHANGING context = context ).
  ENDMETHOD.

  METHOD raise_statement.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA children TYPE zabap2g_ir=>ty_ids.
    DATA child TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA words TYPE string.
    DATA word TYPE string.
    DATA class_node TYPE i.
    DATA list_node TYPE i.
    DATA other TYPE abap_bool.
    DATA name TYPE string.
    DATA owner TYPE string.
    DATA text TYPE string.
    DATA message TYPE string.
    DATA object TYPE i.
    DATA attribute TYPE zabap2g_dump=>ty_attribute.
    DATA actuals TYPE ty_actuals.
    DATA done TYPE abap_bool.
    DATA link TYPE i.

    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    message = |{ text }: only RAISE EXCEPTION TYPE cx [EXPORTING p = a ...] is compiled yet|.
    children = zabap2g_cst=>children( dump = dump node = node ).
    other = abap_false.
    LOOP AT children INTO child.
      READ TABLE dump-nodes INTO row INDEX child.
      IF row-level = `token`.
        word = upper_text( dump = dump node = child ).
        words = |{ words } { word }|.
      ELSEIF row-kind = `ClassName` AND class_node = 0.
        class_node = child.
      ELSEIF row-kind = `ParameterListS` AND list_node = 0.
        list_node = child.
      ELSE.
        other = abap_true.
      ENDIF.
    ENDLOOP.
    IF other = abap_true OR class_node = 0
        OR ( words <> ` RAISE EXCEPTION TYPE .` AND words <> ` RAISE EXCEPTION TYPE EXPORTING .` ).
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    name = zabap2g_cst=>concat_tokens( dump = dump node = class_node ).
    name = to_upper( name ).
    statement-kind = `raise`.
    statement-class = class_type( EXPORTING dump = dump statement = node name = name
                                  CHANGING ir = ir context = context ).
    IF statement-class = 0.
      RETURN.
    ENDIF.
    object = class_object( dump = dump name = name ).
    LOOP AT dump-attributes INTO attribute.
      IF attribute-object = object AND attribute-key = `ABSTRACT` AND attribute-value = `X`.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |internal error in abap2go: { name }: an abstract class cannot be instantiated|.
      ENDIF.
    ENDLOOP.
    owner = constructor_class( dump = dump class = name ).
    IF owner IS NOT INITIAL AND owner <> name.
      message = |{ text }: the instance constructor of the superclass { owner } is not compiled yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
      RETURN.
    ENDIF.
    IF list_node <> 0.
      parameter_list( EXPORTING dump = dump list = list_node kind = `importing` CHANGING actuals = actuals ).
    ENDIF.
    IF owner IS NOT INITIAL.
      statement-value = method_of( EXPORTING dump = dump statement = node class = name name = `CONSTRUCTOR`
                                             instance = statement-class
                                   CHANGING ir = ir context = context ).
      IF statement-value = 0.
        RETURN.
      ENDIF.
      link = statement-arguments.
      done = bind_arguments( EXPORTING dump = dump statement = node method = statement-value actuals = actuals
                                       text = text
                             CHANGING ir = ir context = context arguments = link ).
      statement-arguments = link.
      IF done = abap_false.
        RETURN.
      ENDIF.
    ELSEIF lines( actuals ) > 0.
      RAISE EXCEPTION TYPE zabap2g_cx_compiler
        EXPORTING text = |internal error in abap2go: { name }: EXPORTING without an instance constructor|.
    ENDIF.
    zabap2g_ir=>append_statement( EXPORTING list = list statement = statement CHANGING ir = ir ).
  ENDMETHOD.

  METHOD super_constructor.
    DATA text TYPE string.
    DATA parent TYPE string.
    DATA message TYPE string.

    is_super = abap_false.
    text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
    text = replace( val = text sub = ` ` with = `` occ = 0 ).
    IF to_upper( text ) <> `SUPER->CONSTRUCTOR().`.
      RETURN.
    ENDIF.
    is_super = abap_true.
    parent = superclass( dump = dump name = context-class ).
    IF context-instance = 0 OR constructor_class( dump = dump class = parent ) IS NOT INITIAL.
      text = zabap2g_cst=>concat_tokens( dump = dump node = node ).
      message = |{ text }: super->constructor( ) is compiled only in the instance constructor of an exception class whose superclasses have none yet|.
      not_compiled( EXPORTING dump = dump node = node message = message CHANGING context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD constant_literal.
    DATA node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA value_node TYPE i.
    DATA constant_node TYPE i.
    DATA value_row TYPE zabap2g_dump=>ty_node.
    DATA value_token TYPE zabap2g_dump=>ty_token.
    DATA value_definition TYPE zabap2g_dump=>ty_definition.
    DATA value_tokens TYPE i.
    DATA arrow TYPE i.

    id = 0.
    IF definition-token = 0.
      RETURN.
    ENDIF.
    " the CONSTANTS statement: the token, in DefinitionName, in the statement
    node = zabap2g_cst=>token_node( dump = dump token = definition-token ).
    IF node <> 0.
      READ TABLE dump-nodes INTO row INDEX node.
      node = row-parent.
      READ TABLE dump-nodes INTO row INDEX node.
      node = row-parent.
      READ TABLE dump-nodes INTO row INDEX node.
    ENDIF.
    IF node <> 0 AND row-level = `statement` AND row-kind = `Constant`.
      value_node = zabap2g_cst=>direct_child( dump = dump node = node level = `expression` kind = `Value` ).
    ENDIF.
    IF value_node = 0.
      RETURN.
    ENDIF.
    constant_node = zabap2g_cst=>direct_child( dump = dump node = value_node level = `expression` kind = `Constant` ).
    IF constant_node <> 0.
      id = constant( EXPORTING dump = dump statement = statement constant = constant_node
                     CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    " VALUE name or VALUE class=>name of another constant: its literal
    READ TABLE dump-nodes INTO value_row INDEX value_node.
    value_tokens = value_row-last - value_row-first.
    IF value_tokens = 3.
      arrow = value_row-last - 1.
      READ TABLE dump-tokens INTO value_token INDEX arrow.
      IF value_token-text = `=>`.
        value_tokens = 1.
      ENDIF.
    ENDIF.
    READ TABLE dump-tokens INTO value_token INDEX value_row-last.
    IF value_tokens = 1 AND value_token-definition <> 0.
      READ TABLE dump-definitions INTO value_definition INDEX value_token-definition.
      id = constant_literal( EXPORTING dump = dump statement = statement definition = value_definition
                             CHANGING ir = ir context = context ).
    ENDIF.
  ENDMETHOD.

  METHOD constant_value.
    DATA type TYPE zabap2g_dump=>ty_type.
    DATA literal TYPE zabap2g_ir=>ty_source.

    id = constant_literal( EXPORTING dump = dump statement = statement definition = definition
                           CHANGING ir = ir context = context ).
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO literal INDEX id.
    READ TABLE dump-types INTO type INDEX definition-type.
    " a string literal that fits a c constant becomes a text field literal of the constant's length, filled up with
    " blanks as the conversion from string to c does (CONSTANTS abap_true TYPE abap_bool VALUE `X`)
    IF literal-type = `string` AND type-kind = `c` AND strlen( literal-value ) <= type-length.
      WHILE strlen( literal-value ) < type-length.
        literal-value = literal-value && ` `.
      ENDWHILE.
      literal-type = `c`.
      literal-length = type-length.
      MODIFY ir-sources FROM literal INDEX id.
    ENDIF.
    IF literal-type <> type-kind OR literal-length <> type-length.
      id = 0.
    ENDIF.
  ENDMETHOD.

  METHOD constant_statement.
    DATA name_node TYPE i.
    DATA row TYPE zabap2g_dump=>ty_node.
    DATA token TYPE zabap2g_dump=>ty_token.
    DATA definition TYPE zabap2g_dump=>ty_definition.
    DATA type TYPE zabap2g_dump=>ty_type.

    name_node = zabap2g_cst=>first_expression( dump = dump node = node kind = `DefinitionName` ).
    IF name_node <> 0.
      READ TABLE dump-nodes INTO row INDEX name_node.
      READ TABLE dump-tokens INTO token INDEX row-first.
    ENDIF.
    IF name_node = 0 OR token-definition = 0.
      data( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
      RETURN.
    ENDIF.
    READ TABLE dump-definitions INTO definition INDEX token-definition.
    READ TABLE dump-types INTO type INDEX definition-type.
    " a constant of a structured type is a structure of the statements CONSTANTS BEGIN OF (constant_structure)
    IF type-kind <> `structure` AND type-kind <> `table` AND type-kind <> `ref` AND type-kind <> `dref`.
      IF constant_value( EXPORTING dump = dump statement = node definition = definition
                         CHANGING ir = ir context = context ) <> 0.
        RETURN.
      ENDIF.
    ENDIF.
    data( EXPORTING dump = dump node = node list = list CHANGING ir = ir context = context ).
  ENDMETHOD.
ENDCLASS.
