"! The emitter from the IR to the Go source of package main (src/emit_go.ts in the TypeScript compiler), which it
"! writes line for line alike. The runtime is imported as abap2go/abap. Statements are emitted as lines without
"! indentation; who nests them indents them.
CLASS zabap2g_emit DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

    "! The Go source of one root. cells: for a test runner, the root is a report
    "! whose processing blocks are cells that do not read each other's data objects. Each runs on its own, however it
    "! ends, and then the data objects it declares are checked against their invariants and written (abap.RunCell and
    "! abap.ReportCell). A cell has no list.
    CLASS-METHODS go
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                cells       TYPE abap_bool
      RETURNING VALUE(text) TYPE string.

  PRIVATE SECTION.
    "! A place of an attribute as a Go expression, for the class of that row of the object_classes, 0 for a key row; before:
    "! a statement that comes first.
    TYPES BEGIN OF ty_place.
      TYPES class TYPE i.
      TYPES go TYPE string.
      TYPES before TYPE string.
    TYPES END OF ty_place.
    TYPES ty_places TYPE STANDARD TABLE OF ty_place WITH EMPTY KEY.

    TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    "! A text literal of the program and the name of its package-level variable.
    TYPES BEGIN OF ty_literal.
      TYPES text TYPE string.
      TYPES name TYPE string.
    TYPES END OF ty_literal.
    TYPES ty_literals TYPE SORTED TABLE OF ty_literal WITH UNIQUE KEY text.

    "! The Go value of an elementary component of a structure, by its name, the path s-b in a nested structure.
    TYPES BEGIN OF ty_part.
      TYPES name TYPE string.
      TYPES go TYPE string.
    TYPES END OF ty_part.
    TYPES ty_parts TYPE STANDARD TABLE OF ty_part WITH EMPTY KEY.

    "! Two structured types, by their numbers, compared by a function of compiled code (structure_comparators).
    TYPES BEGIN OF ty_pair.
      TYPES a TYPE i.
      TYPES b TYPE i.
    TYPES END OF ty_pair.
    TYPES ty_pairs TYPE STANDARD TABLE OF ty_pair WITH EMPTY KEY.
    TYPES ty_pair_set TYPE SORTED TABLE OF ty_pair WITH UNIQUE KEY a b.

    "! The Go temporary of an operand, by its id in the sources of the IR.
    TYPES BEGIN OF ty_temporary.
      TYPES source TYPE i.
      TYPES name TYPE string.
      "! of the row of a target itab[ ... ]: searched by a place, an if or a case in front of the writes, each of
      "! which still checks its key
      TYPES unchecked TYPE abap_bool.
    TYPES END OF ty_temporary.
    TYPES ty_temporaries TYPE SORTED TABLE OF ty_temporary WITH UNIQUE KEY source.

    "! A loop being emitted: its label loop<number>, whether a jump names the label, and the number of TRY blocks
    "! (function literals) around it.
    "! A loop being emitted: the number of its label, whether a jump names it, the depth of the TRY blocks around it,
    "! and for a LOOP AT the Go statement that ends it, which a RETURN out of it runs too ("" for DO and WHILE); restore,
    "! the statement that gives sy-tabix or sy-index the value it had before the loop, "" for none. For the
    "! control levels of a LOOP AT: at, its number in the IR, 0 for DO and WHILE; name, its abap.TabLoop; table, the Go
    "! expression of its table; table_id, the row of the tables; target, its work area, 0 without one; reload, the lines
    "! that put the current row into the work area.
    TYPES BEGIN OF ty_loop.
      TYPES number TYPE i.
      TYPES used TYPE abap_bool.
      TYPES depth TYPE i.
      TYPES ender TYPE string.
      TYPES restore TYPE string.
      TYPES at TYPE i.
      TYPES name TYPE string.
      TYPES table TYPE string.
      TYPES table_id TYPE i.
      TYPES target TYPE i.
      TYPES reload TYPE ty_strings.
    TYPES END OF ty_loop.
    TYPES ty_loops TYPE STANDARD TABLE OF ty_loop WITH EMPTY KEY.

    "! A jump that leaves the TRY blocks being emitted, by the name a block returns for it (see escapes in
    "! src/emit_go.ts), recorded at the level of the innermost TRY it leaves.
    TYPES BEGIN OF ty_escape.
      TYPES level TYPE i.
      TYPES name TYPE string.
    TYPES END OF ty_escape.
    TYPES ty_escapes TYPE SORTED TABLE OF ty_escape WITH UNIQUE KEY level name.

    "! Where the jump of a name goes: the depth of the function literal it goes to and its Go statement there. kind:
    "! break or continue of the loop at that row of the loops, return, or block, the break out of the processing
    "! block being emitted.
    TYPES BEGIN OF ty_target.
      TYPES name TYPE string.
      TYPES depth TYPE i.
      TYPES kind TYPE string.
      TYPES loop TYPE i.
    TYPES END OF ty_target.
    TYPES ty_targets TYPE SORTED TABLE OF ty_target WITH UNIQUE KEY name.

    "! What the emitting of one root keeps: the text literals by text and in the order of their first use; the
    "! temporaries of the subfields, numbered in the order they are computed over the whole root, and those of the
    "! expressions taken ahead of a WHERE (taken), by their id in the expressions of the IR; the loops around
    "! the statement being emitted, innermost last, and the number of loop labels so far; the TRY blocks around it
    "! (escape_depth), the jumps that leave them and where these go; the processing block being emitted, which CHECK
    "! outside a loop leaves: its number, whether it is the last and whether a jump names its label. entry: what loop_at
    "! gives loop for the row of the loops it adds. grouping: while the statement that reads the rows of a group_loop is
    "! emitted, that loop's row of the groupings. group_targets: the procedure being emitted has a loop over groups with a
    "! target of the group. procedure: the method or subroutine being emitted, its row of the methods, 0 for the
    "! processing blocks of the root. held: the operands of IN that a Go variable holds, computed once ahead of the rows, by their
    "! id in the sources. ahead: the statements a call evaluates its actual parameters in (source-target) that have been
    "! emitted before it.
    TYPES BEGIN OF ty_state.
      TYPES literals TYPE ty_literals.
      TYPES order TYPE ty_strings.
      TYPES temporaries TYPE ty_temporaries.
      TYPES taken TYPE ty_temporaries.
      TYPES held TYPE ty_temporaries.
      TYPES count TYPE i.
      TYPES loops TYPE ty_loops.
      TYPES labels TYPE i.
      TYPES escape_depth TYPE i.
      TYPES escapes TYPE ty_escapes.
      TYPES targets TYPE ty_targets.
      TYPES block_number TYPE i.
      TYPES block_last TYPE abap_bool.
      TYPES block_used TYPE abap_bool.
      TYPES p_receiver TYPE string.
      TYPES entry TYPE ty_loop.
      TYPES grouping TYPE i.
      TYPES group_targets TYPE abap_bool.
      TYPES procedure TYPE i.
      TYPES again TYPE ty_strings.
      TYPES ahead TYPE i.
    TYPES END OF ty_state.

    "! main of a program: the processing blocks of a report write the basic list, the body of a classrun the
    "! console.
    CLASS-METHODS program
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The processing blocks of the root, run one after the other by a function literal, so that return ends all of
    "! them and what follows the call (the end of the list) still runs. CHECK leaves the last block by returning, an
    "! earlier one by breaking out of a loop that runs it once.
    CLASS-METHODS processing
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! main running the cells, one function per cell: Go compiles many small functions much faster than one large one.
    CLASS-METHODS cells
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The DATA statements of a list and of the lists nested in it, in order, appended to ids.
    CLASS-METHODS data_statements
      IMPORTING ir   TYPE zabap2g_ir=>ty_ir
                list TYPE i
      CHANGING  ids  TYPE zabap2g_ir=>ty_ids.

    "! The functions that search the rows of the table expressions in list and the lists nested in it, behind the
    "! variables of the procedure: line<n>, of the source %line<n>, which returns a pointer to the row and raises
    "! CX_SY_ITAB_LINE_NOT_FOUND where there is none.
    CLASS-METHODS line_functions
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                list  TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The Go name of the function that searches the row of a table expression, name that of its source or of a
    "! component of it.
    CLASS-METHODS line_name
      IMPORTING name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go variable of the row name, %line<n>, that line_value has found: hit<n>.
    CLASS-METHODS found_name
      IMPORTING name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The DATA statements of a list and of the lists nested in it, in order, which processing puts first: every
    "! variable exists from the start, with its start value. The static variables among them are created in the session
    "! by the first call, those the session holds as global ones only get their start value.
    CLASS-METHODS declarations
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                list  TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! Whether the procedure with the statements list has static variables.
    CLASS-METHODS has_statics
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                list           TYPE i
      RETURNING VALUE(statics) TYPE abap_bool.

    "! The type of the session of the program (docs/aot_for_abap.md, "Data-dependent differences", item 9): the
    "! runtime's session, the data objects of the program that subroutines name too, and for each procedure with static
    "! variables a pointer to them.
    CLASS-METHODS session_type
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! For each class with static attributes the type that holds them, and the function that creates them with their
    "! start values. Its first use in the session calls it.
    CLASS-METHODS class_data
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The variables class<n> of a procedure, as class_uses numbers it, that hold the static attributes it names. A
    "! pointer is not replaced while the session lives, so it is read once.
    CLASS-METHODS class_pointers
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                procedure TYPE i
      CHANGING  lines     TYPE ty_strings.

    "! For each class constructor the function that runs it once in a session, after those of the superclasses.
    CLASS-METHODS class_constructors
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The statement event: the loop over the handlers to call, with a case for each.
    CLASS-METHODS event
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The statement set_handler.
    CLASS-METHODS set_handler
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The lists of handlers that the classes call, for each event that has such lists.
    CLASS-METHODS event_levels
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! Whether the structure is that of a class whose objects hold the handlers registered for them.
    CLASS-METHODS is_handled
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                structure  TYPE i
      RETURNING VALUE(yes) TYPE abap_bool.

    "! The statement class_start: runs the class constructors of its place that have not run yet.
    CLASS-METHODS class_start
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                place TYPE i
      CHANGING  lines TYPE ty_strings.

    "! The fields of the variables that the statements list declares and that place holds, session. or static. as
    "! holder gives it.
    CLASS-METHODS session_fields
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                list  TYPE i
                place TYPE string
      CHANGING  lines TYPE ty_strings.

    "! What stands before the Go name of the variable name, or of a component of it: session., static. or class<n>. where
    "! the session holds it, "" for a variable of its procedure.
    CLASS-METHODS holder
      IMPORTING name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The statements of a list without its declarations.
    CLASS-METHODS block
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                list  TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The lines of one statement: its subfields first, then the statement. Conditions compute their own subfields.
    CLASS-METHODS statement
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    CLASS-METHODS statement_only
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! APPEND and INSERT: the rows of line_spec prepared, a conversion of a work area
    "! or of the rows of LINES OF ending the program where it raises an exception, then put into the table by the
    "! functions of the runtime, which set sy-tabix or sy-subrc.
    CLASS-METHODS row_statement
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! Adds the lines of a source that is evaluated before the object is read that an attribute as the target is in: a
    "! calculated value is held in a variable; of a call only the actual parameters are, as its result goes into the
    "! attribute that the reference leads to just before the call. yes: lines were added, whose names are to be known
    "! in the move only.
    CLASS-METHODS before_object
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                statement  TYPE zabap2g_ir=>ty_statement
      CHANGING  state      TYPE ty_state
                lines      TYPE ty_strings
      RETURNING VALUE(yes) TYPE abap_bool.

    "! target = source, converted unless both have the same type.
    CLASS-METHODS move
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! A flat structure of type target, as a Go expression, moved from the flat structure variable source of another
    "! type by their fragment views. In a character-like or byte-like fragment
    "! whose components line up with the source's, each takes the component of the source that starts where it
    "! starts, left-aligned, cut or padded with blanks or bytes 00; any other such fragment takes the characters or
    "! bytes of the source's fragment joined, cut or padded to its length and cut at its components, in a function
    "! literal that gets the joined text as a parameter. A numeric component takes the value of the component at its
    "! place in the same fragment of the source. Any other component gets blanks where it is character-like, its
    "! initial value otherwise.
    CLASS-METHODS structure_from_structure
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                target    TYPE zabap2g_ir=>ty_source
                source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! A flat structure of type target, moved from the text, a Go string expression, of a c field as long as the
    "! first fragment of the structure: the text cut at the lengths of the components of that fragment, the other
    "! components blanks where they are character-like and their initial value otherwise.
    CLASS-METHODS structure_from_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                target    TYPE zabap2g_ir=>ty_source
                text      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The elementary data object id, of the Go value value, as the text of a c field of length size, converted by
    "! the conversion rules: a Go string expression.
    CLASS-METHODS c_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                value     TYPE string
                size      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The characters of the components of the first fragment of the flat structure source, joined, a Go string
    "! expression; empty when that fragment is not character-like.
    CLASS-METHODS fragment_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The base of a subfield as a Go expression of its value: for a base of kind structure_text the characters of the
    "! first fragment of its structure, else the operand.
    CLASS-METHODS subfield_base
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                base      TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The runtime function that takes a subfield of base: FragmentSubstring for a base of kind structure_text over a
    "! structure that is not character-like, whose subfields beyond the first fragment end the program, else Substring.
    CLASS-METHODS subfield_function
      IMPORTING ir              TYPE zabap2g_ir=>ty_ir
                base            TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(function) TYPE string.

    "! Assigns text, a Go expression of the characters of the first fragment of the flat structure, to that fragment:
    "! cut at its components, without a conversion; the components behind it keep their values.
    CLASS-METHODS text_into_structure
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                structure TYPE zabap2g_ir=>ty_source
                text      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! Whether every component of the flat structure, at any depth, is c, n, d or t.
    CLASS-METHODS is_char_structure
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                structure   TYPE i
      RETURNING VALUE(char) TYPE abap_bool.

    "! The condition row, compare_structure, compare_fragments or compare_field, with the Go operator op:
    "! compatible structures by their comparator; flat structures of other
    "! types by the comparator of the longer one, the shorter moved into its type; a character-like structure and an
    "! elementary data object as a c field of the structure's length and that data object (abap.MustCompare); any
    "! other flat structure and a c field by the comparator of the structure, the field moved into its type.
    CLASS-METHODS structure_compare
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                row       TYPE zabap2g_ir=>ty_condition
                op        TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Whether the flat structure a is shorter than the flat structure b of another type: valid ABAP compares only
    "! structures whose fragment views are the same over the shorter one, its last fragment possibly the start of the
    "! other's, so the number of fragments decides and then the length of the last one.
    CLASS-METHODS structure_shorter
      IMPORTING ir             TYPE zabap2g_ir=>ty_ir
                a              TYPE i
                b              TYPE i
      RETURNING VALUE(shorter) TYPE abap_bool.

    "! The comparator of the pair of table types -pair-a and -pair-b, rows of the tables: abap.CompareTables with a
    "! function literal that compares two rows, the pairs of row types it calls the comparators of added to pairs.
    CLASS-METHODS table_comparator
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                pair  TYPE ty_pair
      CHANGING  pairs TYPE ty_pairs
                seen  TYPE ty_pair_set
                lines TYPE ty_strings.

    "! The Go function that compares a structure of type a with one of the compatible type b: cmpS and the number of
    "! a, followed by S and the number of b when they differ. A negative a and b are the table types -a and -b, rows of
    "! the tables, whose comparator is cmpT and the number of -a, then T and the number of -b.
    CLASS-METHODS comparator_name
      IMPORTING a         TYPE i
                b         TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The comparators of the structured types the conditions compare, those of their nested structures included: a
    "! function per pair of compatible types that compares their components in order, nested structures by their own
    "! comparator, and gives the result of the first pair that differs, -1, 0 or +1.
    CLASS-METHODS structure_comparators
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The Go function that tells whether a structure of type number is initial: initialS and the number.
    CLASS-METHODS initial_name
      IMPORTING number    TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The functions of the structured types whose IS INITIAL the conditions ask, those of their nested structures
    "! included: a structure is initial when every component holds the initial
    "! value of its type, a nested structure by its own function, a table component when it has no rows; not by its
    "! bytes, so a decfloat component holding -0 or 0.00 is initial.
    CLASS-METHODS structure_initials
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! Whether the components of a character-like or byte-like fragment line up in two structures: the ends of their
    "! components short of the end of the shorter fragment are the same on both sides.
    CLASS-METHODS lines_up
      IMPORTING target       TYPE zabap2g_ir=>ty_leaves
                source       TYPE zabap2g_ir=>ty_leaves
                fragment     TYPE i
      RETURNING VALUE(lines) TYPE abap_bool.

    "! The Go composite literal of the structure structure, of type s<structure>, its elementary components from
    "! parts by their names prefixed by prefix, nested structures as composite literals of their own.
    CLASS-METHODS structure_literal
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                structure TYPE i
                prefix    TYPE string
                parts     TYPE ty_parts
      RETURNING VALUE(go) TYPE string.

    "! The Go expression of the component name of the structure variable source; of a group, of the component of the
    "! structure it views.
    CLASS-METHODS component_of
      IMPORTING source    TYPE zabap2g_ir=>ty_source
                name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The name of the structure the group source views, and in pairs its components, each as name:viewed_name.
    CLASS-METHODS group_pairs
      IMPORTING source      TYPE zabap2g_ir=>ty_source
      CHANGING  pairs       TYPE ty_strings
      RETURNING VALUE(base) TYPE string.

    "! The Go expression of the structure the group source views.
    CLASS-METHODS group_base
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The group source as the structure of its type in place of the components it spans, which a pointer takes and a
    "! write changes, in parentheses.
    CLASS-METHODS group_value
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The Go statements, separated by semicolons, that write the Go structure value of the group's type into the
    "! components the group source spans.
    CLASS-METHODS group_scatter
      IMPORTING source    TYPE zabap2g_ir=>ty_source
                value     TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The value of a component of a character-like or byte-like fragment that holds nothing, blanks or bytes 00, or
    "! the initial value of any other.
    "! The groups and includes of a structure for its type value, as abap.Group literals with positions from 0:
    "! its own and those of the types of its groups and includes, shifted to where they lie, each once; a group with
    "! its name, an include without. The runtime lays them out as substructures for the length in bytes of a
    "! structure it knows only when a statement runs (abap.StructLength); the suffix of a group is not carried.
    CLASS-METHODS span_literals
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                structure TYPE i
                shift     TYPE i
      CHANGING  groups    TYPE ty_strings
                includes  TYPE ty_strings.

    CLASS-METHODS blank_leaf
      IMPORTING leaf      TYPE zabap2g_ir=>ty_leaf
      RETURNING VALUE(go) TYPE string.

    "! The stores of DESCRIBE FIELD, one per addition, COMPONENTS, LENGTH, TYPE, then DECIMALS, whatever the order
    "! written: the number of components, the length in bytes or characters
    "! (abap.MustFieldLength), the type ID, a c of length 1 (abap.TypeID, as a text of the runtime), and the decimals
    "! (abap.FieldDecimals), of the type of the data object, a subfield's as it turned out when it was computed; each
    "! stored as a statement stores it (abap.DescribeMove). Of a structure, a table and a data reference the results
    "! are constants of the build (zabap2g_ir=>layout), as COMPONENTS is of an elementary data object.
    CLASS-METHODS describing
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! target = what fn (abap.Move or abap.Compute) computes from args, of the target's type: the value an exception
    "! leaves in the target is stored before it is raised.
    CLASS-METHODS store
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                target    TYPE i
                fn        TYPE string
                args      TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The abap.Expr tree of an arithmetic expression.
    CLASS-METHODS expr
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The arithmetic expression at id calculated for a result field of type target, as a Go value of the target's Go
    "! type: static_calculation where it gives one, abap.MustCalculate otherwise.
    CLASS-METHODS calculated
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                target    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The arithmetic expression at id calculated for a result field of type target on native Go values, when every
    "! operand has its type at build time (docs/aot_for_abap.md, "Static operands"); empty otherwise. go is of the
    "! target's Go type; with pair set, it is a value and an error, as a cell of the conversion table gives them, for
    "! abap.To( ).Set or abap.Must.
    CLASS-METHODS static_calculation
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                target    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
                pair      TYPE abap_bool
      RETURNING VALUE(go) TYPE string.

    "! Whether the p calculation of the arithmetic expression at id for a result field of type target can be done in
    "! int64 with the same result (docs/performance/p_arithmetic.md, "Integer calculations"): every operand an i, b or s or a
    "! length, only + - * DIV MOD, - abs sign ceil floor trunc frac nmax nmin, p_bounds proving an integer of at most
    "! 18 digits, and no * for a string, which would show the scale of the product.
    CLASS-METHODS integer_calculation
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                target    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(ok) TYPE abap_bool.

    "! Whether the arithmetic expression at id has only the operands and operations integer_calculation allows; a
    "! product clears ok where product is not set.
    CLASS-METHODS integer_operations
      IMPORTING ir      TYPE zabap2g_ir=>ty_ir
                id      TYPE i
                product TYPE abap_bool
      CHANGING  ok      TYPE abap_bool.

    "! The arithmetic expression at id calculated in p, an abap.PInterim: as a function that abap.CalculateP restarts
    "! with 63 digits when an interim result needs more than 31 before the point; where the types prove that none can,
    "! once, by abap.P31 (docs/performance/p_arithmetic.md).
    CLASS-METHODS p_calculation
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The arithmetic expression at id in the calculation type of rank, a Go value of int32, int64 or float64 for i,
    "! int8 and f, of abap.Decimal for p and decfloat34: each operation a call of its function (abap.AddI,
    "! abap.UnaryF, abap.IpowInt8, abap.AddDecfloat34, ..., for p a method of the abap.PCalc pc), each operand
    "! converted by its cell.
    CLASS-METHODS static_expr
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                rank      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The arguments of nmax( ) or nmin( ), starting at the argument id, each in the calculation type of rank, as
    "! static_expr gives them, separated by commas.
    CLASS-METHODS static_arguments
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                rank      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! dec, prec or mode of round( ) or rescale( ), the expression at id, as an int32: a data object converted by its
    "! cell into i, an expression calculated on its own for an i result field (abap.roundingArgument).
    CLASS-METHODS integer_argument
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! An operand of type source, the Go value b of type value a, as an abap.Decimal of a p calculation (rank 3) or a
    "! decfloat34 calculation (rank 5).
    CLASS-METHODS decimal_operand
      IMPORTING source    TYPE zabap2g_ir=>ty_source
                a         TYPE string
                b         TYPE string
                rank      TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The name of an elementary kind in the Go names of the cells (C, XString, Decfloat34, ...); empty for a type
    "! that is not elementary.
    CLASS-METHODS kind_name
      IMPORTING type        TYPE string
      RETURNING VALUE(kind) TYPE string.

    "! Bounds of the arithmetic expression at id in a p calculation: the digits before the point and the decimals its
    "! value can have, an operation that may round counted with one more digit for a carry; the decimals bound the
    "! smallest value that is not zero, 999 for none (a quotient). Clears bounded where there is no bound: ipow( ),
    "! round( ) and the other functions that are not compiled on the static path.
    CLASS-METHODS p_bounds
      IMPORTING ir       TYPE zabap2g_ir=>ty_ir
                id       TYPE i
      CHANGING  digits   TYPE i
                decimals TYPE i
                bounded  TYPE abap_bool.

    "! The source of the type of a calculation type of rank 1, 2 or 4: i, int8 or f.
    CLASS-METHODS rank_source
      IMPORTING rank          TYPE i
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! The expressions of a chain of arguments, starting at the argument id, separated by commas.
    CLASS-METHODS arguments
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Adds the lines that compute the subfields, functions and results in an arithmetic expression to lines.
    CLASS-METHODS hoist_expr
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! hoist_expr behind the calls.
    CLASS-METHODS hoist_operands
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! Adds the lines that compute the calls and string functions that are operands of an arithmetic expression to
    "! lines, from the left and from inside, each into a temporary that operand_at gives from then on.
    CLASS-METHODS hoist_calls
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The subfield id in front of a method call, hoisted before it: its offset and length are read and checked before
    "! the call. again gets the line that reads the content once more behind the call; a string or an xstring and the
    "! row of a table expression keep the content they had before it.
    CLASS-METHODS hoist_before_call
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings
                again TYPE ty_strings.

    "! Holds the offset or the length id of a subfield in a variable, unless it is a literal.
    CLASS-METHODS hold_position
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The subfield that INSERT ... INDEX inserts, as the value of the statement or moved into its new row; 0 for none.
    CLASS-METHODS inserted_subfield
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(id) TYPE i.

    "! A condition of kind compare_bits.
    CLASS-METHODS compare_bits
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                row       TYPE zabap2g_ir=>ty_condition
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! A condition of kind between_bits.
    CLASS-METHODS between_bits
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                row       TYPE zabap2g_ir=>ty_condition
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Reads the operands of the bit expression or the operand at id into the variables names, its subfields first.
    CLASS-METHODS bit_reads
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings
                names TYPE ty_strings.

    "! Declares the variable length, the length of the longest of the operands names and more.
    CLASS-METHODS bit_length
      IMPORTING names         TYPE ty_strings
                more          TYPE string
      CHANGING  state         TYPE ty_state
                lines         TYPE ty_strings
      RETURNING VALUE(length) TYPE string.

    "! The operands left and right of a comparison computed ahead: a method call before a data object is read, so the call into
    "! a temporary first where a data object stands in front of it or a subfield, which is computed ahead too, beside it.
    CLASS-METHODS hoist_compared
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                left  TYPE i
                right TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! Whether a Go expression or statement calls a method.
    CLASS-METHODS makes_call
      IMPORTING go            TYPE string
      RETURNING VALUE(result) TYPE abap_bool.

    "! Whether the row that a statement inserts is computed and not the value of a data object.
    CLASS-METHODS computed_row
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                statement     TYPE zabap2g_ir=>ty_statement
      RETURNING VALUE(result) TYPE abap_bool.

    "! A relational expression; with subfields or functions, a function literal that computes them first, from the
    "! left. go is the relational expression, built after its operands have been computed.
    CLASS-METHODS relational
      IMPORTING hoisted   TYPE ty_strings
                go        TYPE string
      RETURNING VALUE(fn) TYPE string.

    "! The statements before the first WHEN, then the branches. The operand has been computed (see hoist), which for
    "! a subfield of a flat variable is a copy: it is taken again after those statements, at the same offset and
    "! length.
    CLASS-METHODS case_statement
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! An if chain over the branches of an if or a case, with the lines of otherwise as its else; without a branch
    "! just those lines.
    CLASS-METHODS branches
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! A loop that sets sy-index to the number of each pass and back to its value before the loop when it ends. head
    "! is the for clause, before the lines ahead of the loop, start the lines at the start of each pass after
    "! sy-index is set, after the lines behind the loop. Where sets_index is not set (LOOP AT), sy-index is left alone.
    CLASS-METHODS loop
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                head   TYPE string
                before TYPE ty_strings
                start  TYPE ty_strings
                after  TYPE ty_strings
                sets_index TYPE abap_bool
                body   TYPE i
      CHANGING  state  TYPE ty_state
                lines  TYPE ty_strings.

    "! READ TABLE: the operands of the key converted into the key row
    "! where the table has rows, the search by the kind of the table and of the key (abap.ReadIndex, ReadLinear,
    "! ReadSorted, ReadHashed, ReadBinary), sy-subrc, sy-tabix, sy-tfill and sy-tleng, and where a row is found the
    "! components of COMPARING compared and the row, or the components of TRANSPORTING, taken into the work area.
    CLASS-METHODS read_table
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! line_exists( ) or line_index( ), a source of kind table_function, as a Go closure called where it stands, so
    "! that it runs each time the function is evaluated: the declarations and statements of its list, the search of
    "! the statement read with the option function, which returns whether the row exists (a bool) or its line number
    "! (an int32: 0 where there is none, -1 for a row of a hashed table). Temporaries of the list exist only inside it.
    CLASS-METHODS table_search
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! MODIFY and DELETE: the line numbers and the operands of a
    "! key converted first, then the row by RowAt, the search of the primary key (primary_search), the interval or
    "! the condition of WHERE as a Go function of the row (abap.ModifyWhere, DeleteRows), the work area or the
    "! components of TRANSPORTING put into it (abap.PutRow), the rows deleted (DeleteFound, DeleteRows,
    "! DeleteAdjacent), and sy-subrc.
    CLASS-METHODS change_table
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! SORT (kind sort): abap.Sort with the sort key of each row copied out
    "! into a Go struct of a field per component, by the components of BY or, without BY, the components of the
    "! primary key, and the order of two keys, each pair of fields by the comparison of their type, swapped where the
    "! component is sorted descending: a structure by its components, a table or a structure that holds tables by its
    "! comparator, a subfield as text. Nothing for a table without a sort key.
    CLASS-METHODS sort_table
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The search of the row of the primary key of the key row, the Go pointer key, in the table go of the table type
    "! table (a row of the tables), as READ TABLE ... FROM wa searches it: the Go call of abap.ReadSorted, ReadHashed
    "! or ReadLinear, the first row of a standard table with an empty key.
    CLASS-METHODS primary_search
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                table       TYPE i
                go          TYPE string
      RETURNING VALUE(call) TYPE string.

    "! The statements of list, each move between data objects of different types run by abap.StatementConvert, whose
    "! exceptions end the program (the conversions of a table statement), and each take by take_operand.
    CLASS-METHODS statement_conversions
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                list  TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The statement take: the subfield or the arithmetic expression computed into a temporary that the condition of
    "! WHERE, emitted behind it, names. Its exceptions can be caught.
    CLASS-METHODS take_operand
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The components items of a key or of COMPARING as row_comparisons takes them, the attributes of objects behind all
    "! others: a row that differs in another component may hold an initial reference.
    CLASS-METHODS attributes_last
      IMPORTING items          TYPE ty_strings
      RETURNING VALUE(ordered) TYPE ty_strings.

    "! The comparisons of the rows that the Go pointers a and b point at, rows of the table at row table of the tables,
    "! by the components items, each "path" or "path offset length" for a subfield of a flat character-like
    "! component, with "@row " in front where another Go pointer than b holds the operand, in their order: one Go
    "! expression of type int for each elementary component, a structured one
    "! compared component by component.
    CLASS-METHODS row_comparisons
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                table        TYPE i
                items        TYPE ty_strings
                a            TYPE string
                b            TYPE string
      RETURNING VALUE(found) TYPE ty_strings.

    "! The Go function literal over a row r of Go type type that holds where every comparison of comparisons gives 0,
    "! the comparisons of r with the key row key; nil where there are none.
    CLASS-METHODS match_function
      IMPORTING comparisons TYPE ty_strings
                type        TYPE string
      RETURNING VALUE(go)   TYPE string.

    "! The Go function literal over a row r of Go type type that orders it by the comparisons, the first one that is
    "! not 0 deciding.
    CLASS-METHODS order_function
      IMPORTING comparisons TYPE ty_strings
                type        TYPE string
      RETURNING VALUE(go)   TYPE string.

    "! LOOP AT as an abap.TabLoop registered with the table and the session,
    "! which inserts and deletes in the table move: FROM, STEP and the operands of WHERE evaluated as it starts, TO
    "! before every pass; in each pass sy-tabix and the row in the work area, copied or converted; behind it sy-tabix
    "! as before and sy-subrc 0 where it made a pass, 4 where it made none.
    CLASS-METHODS loop_at
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The lines that give the row at the position at of the table place, a Go expression, to the target of the loop or
    "! members statement: copied or converted into a work area, or a field symbol or reference that points at it. reload:
    "! those that copy it into a work area of the row type. lock: that
    "! of the row, for the latter; owner: what row_owner gives, for the latter.
    CLASS-METHODS bind_row
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
                place     TYPE string
                at        TYPE string
                lock      TYPE string
                owner     TYPE string
      CHANGING  state     TYPE ty_state
                reload    TYPE ty_strings
                lines     TYPE ty_strings.

    "! The condition of the WHERE of a loop or members statement as a function of a row.
    CLASS-METHODS where_function
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The loop over the groups of LOOP AT … GROUP BY as an abap.Groups g<n>, n the number of
    "! the grouping: its table (group_table), taken once; the loop that reads the rows and adds them; then the loop over the
    "! groups, registered with the session, and with the table where the groups have members, which the table is locked
    "! for. In each pass sy-tabix and the first member or the key of the group in its target.
    CLASS-METHODS group_loop
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The Go variable of the table whose rows the grouping number groups, that of the outermost loop over groups where
    "! it groups members.
    CLASS-METHODS group_table
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                number    TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The lock of the rows that the grouping number groups: a Go variable beside that of group_table where only the start of
    "! the loop tells it, as the body can point what leads to the table elsewhere.
    CLASS-METHODS group_lock
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                number    TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The lock of the rows of the table of a grouping as the loop over the groups starts.
    CLASS-METHODS table_lock
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                grouping  TYPE zabap2g_ir=>ty_grouping
      RETURNING VALUE(go) TYPE string.

    "! LOOP AT GROUP over the abap.Members of the current group of its grouping.
    CLASS-METHODS members
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! AT ... ENDAT: where the current row starts or ends the level, the loop enters it, the work
    "! area takes the asterisks and initial values behind the key, and the block runs; ENDAT leaves the level and puts
    "! the current row back into the work area.
    CLASS-METHODS at_level
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The innermost LOOP AT being emitted.
    CLASS-METHODS looping
      IMPORTING state        TYPE ty_state
      RETURNING VALUE(entry) TYPE ty_loop.

    "! SUM: the sums of the level it is in, or where that is not known here a switch over the levels of its loop.
    CLASS-METHODS sum
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! SUM in the loop entry in the level at row level of the levels, 0 for none: the numeric components behind the key
    "! added over the rows of the level, all rows without a key.
    CLASS-METHODS sum_in_level
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                entry TYPE ty_loop
                level TYPE i
      CHANGING  lines TYPE ty_strings.

    "! The elementary components of the rows of a control level: in its key, with the one a subfield of which ends the
    "! key, and behind it. Of an elementary row the component is table_line.
    CLASS-METHODS level_leaves
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                level  TYPE zabap2g_ir=>ty_level
      CHANGING  key    TYPE zabap2g_ir=>ty_leaves
                behind TYPE zabap2g_ir=>ty_leaves.

    "! The Go condition that the rows that the Go pointers a and b point at have the same key of a control level.
    CLASS-METHODS same_level
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                level     TYPE zabap2g_ir=>ty_level
                a         TYPE string
                b         TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go pointer to the work area target, as one to a row of the table at row table of the tables.
    CLASS-METHODS work_pointer
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                target    TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The elementary component path of the rows of a table as a source: its type.
    CLASS-METHODS leaf_source
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                table         TYPE i
                path          TYPE string
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! MOVE-CORRESPONDING between tables, statement corresponding, as
    "! abap.CorrespondingRows: its body, in a function literal of the new row and the source row, assigns the one to
    "! the other; with the option nonempty only where the source has rows. Statement move_rows, the move of a table
    "! into one of another kind or key, or with the option keeping its rows added, as abap.MoveRows. With one of the
    "! options of the operator CORRESPONDING, build and discard, it is abap.BuildCorresponding.
    CLASS-METHODS corresponding
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! Statement filter, the rows FILTER takes (runtime/go/abap/typed_filter.go): the search by the key, and what
    "! compares a row with the others.
    CLASS-METHODS filter
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! Statement lookup, the lookup form of CORRESPONDING (runtime/go/abap/typed_lookup.go): the search by the key, and
    "! a function literal that gives a row the components of the row found, both pointers to the rows.
    CLASS-METHODS lookup
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The comparisons of the statement filter or lookup in Go, statements of a function of its two rows: part, those of
    "! the initial part of the key, with found, what it returns for a row that meets them; meets, the others; and fill,
    "! the assignments of a key row. with_table: the other row is that of a table, a parameter too.
    CLASS-METHODS filter_comparisons
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                statement  TYPE zabap2g_ir=>ty_statement
                with_table TYPE abap_bool
      CHANGING  part       TYPE string
                found      TYPE string
                meets      TYPE string
                fill       TYPE string.

    "! The elementary parts of source, a component of the row of FILTER at row of the sources or that row itself, and in
    "! base the Go of what they are parts of. pointer: the row is a parameter, a pointer to it.
    CLASS-METHODS filter_parts
      IMPORTING ir      TYPE zabap2g_ir=>ty_ir
                source  TYPE i
                row     TYPE i
                pointer TYPE abap_bool
      CHANGING  leaves  TYPE zabap2g_ir=>ty_leaves
                base    TYPE string.

    "! The options of a statement corresponding as an abap.CorrespondingMode.
    CLASS-METHODS corresponding_mode
      IMPORTING options   TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The assignment of row, a Go expression of the Go type of the rows of the table at row table of the tables, to the
    "! work area target, a row of the sources of a compatible type.
    CLASS-METHODS row_assignment
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                target    TYPE i
                row       TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! TRY as abap.Session.Try (runtime/go/abap/try.go). Its blocks are function literals, so the jumps that leave
    "! them come back as names: after the TRY, a jump whose target is in the same literal is made there, any other
    "! name is returned to the literal around it.
    CLASS-METHODS try_statement
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! A function literal returning the jump that left it, "" at its end.
    "! The variables of the procedure that a grouping shared with the functions of its expressions needs: its table, and the
    "! members of the current group (ty_grouping, shared).
    CLASS-METHODS group_declaration
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                number TYPE i
      CHANGING  lines  TYPE ty_strings.

    "! FOR i = start ... UNTIL | WHILE cond: the passes, behind the assignment of start.
    CLASS-METHODS iterate
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The CATCH clauses of each TRY, which are created once; the names of the classes for RAISE EXCEPTION oref; and the
    "! function caught, the object of an exception for INTO.
    CLASS-METHODS exceptions
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! sy-subrc behind a call with EXCEPTIONS.
    CLASS-METHODS handled
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! Whether an exception can be caught in front of a procedure that does not declare it.
    CLASS-METHODS has_declared
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(yes) TYPE abap_bool.

    "! The variable declared: the superclasses of the exception classes, and the RAISING of each procedure.
    CLASS-METHODS declared
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! RAISE EXCEPTION of an object.
    CLASS-METHODS raise
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    CLASS-METHODS closure
      IMPORTING head  TYPE string
                body  TYPE ty_strings
      CHANGING  lines TYPE ty_strings.

    "! Adds an argument of a call whose arguments span lines: it starts on the line where the one before it ends,
    "! after separator.
    CLASS-METHODS argument
      IMPORTING arg       TYPE ty_strings
                separator TYPE string
      CHANGING  lines     TYPE ty_strings.

    "! The Go statement of a jump to depth: the jump there, or returning name from the TRY literals in between.
    CLASS-METHODS leave
      IMPORTING name      TYPE string
                depth     TYPE i
                kind      TYPE string
                loop      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go statement of a jump made where it goes (see ty_target).
    CLASS-METHODS jump_here
      IMPORTING kind      TYPE string
                loop      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The statement that breaks out of the innermost loop or goes on with its next pass; kind break or continue.
    CLASS-METHODS jump
      IMPORTING kind      TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go statement by which CHECK leaves the processing block being emitted.
    CLASS-METHODS leave_block
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! A Go bool expression of a condition, in parentheses unless it is a call. && and || stop as ABAP's AND and OR
    "! do; == evaluates both sides, as EQUIV does. Each relational expression computes its subfields when it is
    "! evaluated, in a function literal.
    CLASS-METHODS condition
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! ASSERT with the condition id. A comparison of elementary data objects or of calculations that does not hold shows both
    "! operands. They are read again for that, which costs nothing where the condition holds. What must not be computed twice, such as
    "! a method call, is computed ahead into a variable. Any other condition is an argument of abap.Assert.
    CLASS-METHODS assertion
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! An operand of the comparison of an ASSERT into a Go variable that operand_at gives from then on, unless it is a data
    "! object, which can be read twice, or computed ahead already.
    CLASS-METHODS hold_asserted
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The condition row, of kind in, as a call of abap.InTable over the rows of its ranges table: the operand
    "! computed once before, the sign and the option of a row, and its comparisons by EQ, GT, LT, BT and CP in a
    "! function of the row, a pointer named as the variable that stands for it.
    CLASS-METHODS in_table
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                row       TYPE zabap2g_ir=>ty_condition
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! left op right, two data objects whose types are known at build time, in the comparison type of the pair:
    "! Go's operators on the values where that type is the type of both and orders as the Go
    "! values do (two integers, two string, two c of one length, ...), else the function of the runtime that
    "! abap.Compare calls for the pair too (abap.CompareC, abap.CompareP, abap.CompareDataFloat, ...); empty for the
    "! other pairs, which keep abap.MustCompare. op is the Go operator.
    CLASS-METHODS static_compare
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                left      TYPE i
                right     TYPE i
                op        TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The group of a type in static_compare: int for i, int8, b and s, decfloat for decfloat16 and decfloat34, the
    "! type itself for the others.
    CLASS-METHODS compare_family
      IMPORTING type          TYPE string
      RETURNING VALUE(family) TYPE string.

    "! value, the data object at id of type i, int8, b, s, p or f, as an f by its cell, for the comparison type f.
    CLASS-METHODS float_comparand
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                value     TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The calculation type, as a rank (zabap2g_ir=>type_rank), of the arithmetic expressions left, right and, unless
    "! it is 0, high of one comparison, which is also the type they are compared in;
    "! 0 when an operand has its type at run time only.
    CLASS-METHODS comparison_rank
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                left        TYPE i
                right       TYPE i
                high        TYPE i
      RETURNING VALUE(rank) TYPE i.

    "! The arithmetic expression at id calculated in the calculation type of rank as an operand of a comparison: as
    "! static_expr gives it, a p calculation as a whole (p_calculation) made a comparand by abap.ComparandP.
    CLASS-METHODS static_comparand
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                rank      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! static_comparand, and for rank 0, a calculation type known at run time only, the expression as expr gives it.
    CLASS-METHODS calculated_comparand
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                rank      TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! What the two expressions of the condition row, of kind compare_calc, compute ahead, the calls of both first.
    CLASS-METHODS hoist_calculations
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                row   TYPE zabap2g_ir=>ty_condition
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The condition row, of kind compare, compare_padded or operate, as a Go bool, behind hoist_compared.
    CLASS-METHODS compare_values
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                row       TYPE zabap2g_ir=>ty_condition
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! a op b, two comparands of rank (calculated_comparand), as Go bool; op is the Go operator.
    CLASS-METHODS compare_comparands
      IMPORTING rank      TYPE i
                a         TYPE string
                b         TYPE string
                op        TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go operator of a relational operator.
    CLASS-METHODS go_compare
      IMPORTING op        TYPE string
      RETURNING VALUE(go) TYPE string.

    "! Leaves out the initial value of a structure that the next statement overwrites as a whole: that of the
    "! RETURNING parameter result, and in a declaration, which gets the value itself. Not where the value names the
    "! variable or takes several lines. An exception in between leaves the block, where nobody sees the variable.
    CLASS-METHODS drop_overwritten
      IMPORTING result    TYPE string
      CHANGING  lines     TYPE ty_strings.

    "! Appends the lines to lines, each after prefix.
    CLASS-METHODS add_lines
      IMPORTING more   TYPE ty_strings
                prefix TYPE string
      CHANGING  lines  TYPE ty_strings.

    "! A source converted to string, as out->write( ) passes it to the console.
    CLASS-METHODS to_string
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The text WRITE outputs: a text literal or a string, a template's included, as it is.
    CLASS-METHODS list_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The start value of a variable declared with VALUE literal, of the variable's Go type: abap.MustStart.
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

    "! The Go value of a source of kind template: its parts joined (abap.MustJoin), a literal part as its text, a
    "! part of type string as its value and any other as the text of |{ x }| (abap.MustEmbed); a single part, which
    "! is not of type string, as its text alone. No part is calculated ahead of its use. Where a part is a call, a
    "! subfield or a string function, or an embedded expression of a call, the template is a closure that computes the
    "! text of each part in turn, the subfields of a part just before it, so that a call changes only the parts after
    "! it.
    CLASS-METHODS template
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go value of a source of kind embedded: abap.MustEmbedWith of its operand with its options, or
    "! abap.MustEmbedCalculated of its expression; a keyword or an i literal as abap.Setting, a calculated value as an
    "! abap.TemplateSetting of type i, any other value as an abap.TemplateSetting of its type, and the length of the
    "! target as abap.OptionTargetLength, for a subfield target as its type gives it at run time. The subfields and
    "! functions of its operand, its values and its expressions are computed in a closure ahead of the call, so that
    "! the template keeps the order of its parts; where the operand or a value is a call, the operand and the values
    "! are computed there too, one after the other.
    CLASS-METHODS embedded
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! Whether the row id of the sources is a call, or an embedded expression whose operand or a value is one. A
    "! line_index( ) in a calculation counts as one, as there may be calls in its brackets.
    CLASS-METHODS has_call
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                id         TYPE i
      RETURNING VALUE(yes) TYPE abap_bool.

    "! Whether a line_index( ) is an operand of the expression id.
    CLASS-METHODS has_table_function
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                id         TYPE i
      RETURNING VALUE(yes) TYPE abap_bool.

    "! The Go name of a format option, given in lower case: abap.OptionWidth, abap.OptionXSD, ...
    CLASS-METHODS go_option
      IMPORTING option    TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The source id as an abap.IntArgument, the argument of a numeric expression position of type i: a data object
    "! or a subfield, its value with its type. Its subfield is computed before.
    CLASS-METHODS int_argument
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go value of a source of kind string_function: abap.ToUpper, abap.ToLower, abap.MustToMixed,
    "! abap.MustFromMixed, abap.MustFindIn, abap.MustReplaceSub, abap.MustReplaceAt, abap.CMax, abap.CMin,
    "! abap.MustDistance, abap.MustSubstring, abap.MustSubstringSearch, abap.MustRepeat, abap.Reverse,
    "! abap.MustInsert, abap.Condense, abap.TranslateFunction, abap.MustShiftPlaces, abap.MustShiftCircular,
    "! abap.ShiftSub, abap.MustSegment, abap.MustEscape, abap.MustBitSet, abap.MustBoolx, abap.MustUtclongAdd,
    "! abap.UtclongDiff or abap.UtclongCurrent of its arguments. Where an
    "! argument is more than a literal or a data object, a function literal evaluates them in this order:
    "! calls, functions, templates and chains in the order written, those inside a calculation too; then the
    "! subfields; then the calculations, each into an i.
    CLASS-METHODS string_function
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The new value of the data object of a statement condense, translate_using, overlay or shift: abap.CondenseStatement,
    "! abap.TranslateStatement, abap.Overlay, abap.ShiftBy, abap.ShiftUpTo or abap.ShiftDeleting of its value, the
    "! last three and abap.Overlay setting sy-subrc. The operands as they are, a fixed field with its trailing blanks;
    "! the number of places of SHIFT ... BY converted to i, a value that does not convert ending the program
    "! (abap.MustStatementInteger).
    CLASS-METHODS characters
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The statement concatenate or split, as a block: the operands and the separator read in the order written, in
    "! the form the mode asks for (abap.CharArgument in character mode, a flat field without its trailing blanks, unless
    "! RESPECTING BLANKS; the separator as it is), then abap.ConcatenateInto or abap.SplitInto, which set sy-subrc,
    "! then the results assigned in the order written. CONCATENATE LINES OF takes the rows of its table as the operands
    "! (abap.RowTexts); SPLIT ... INTO TABLE, the option table, replaces the rows of its table by those of the segments
    "! (abap.SplitRows).
    CLASS-METHODS joining
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The statement find, replace or replace_section, as a block, its operands in this order: as
    "! written, a method call is made and a subfield
    "! computed where it stands; an expression (a template, a chain, a function, a calculation) waits until just before
    "! the next method call or the end, the data object of REPLACE and the subfields among the results until the end.
    "! There the waiting expressions are computed: the subfields that are operands of their calculations first, then
    "! each expression in turn. The other data objects are read last. The texts in the form the mode asks for
    "! (abap.CharArgument in character mode, a flat field without its trailing blanks; the data object as it is), then
    "! abap.FindInto, abap.ReplaceInto or abap.ReplaceSectionInto, which convert OFFSET and LENGTH and set sy-subrc,
    "! then the data object of REPLACE and the results, the count always, the offset and the length where an occurrence
    "! was found.
    CLASS-METHODS searching
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                statement TYPE zabap2g_ir=>ty_statement
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The operands of FIND, REPLACE or SPLIT in the order they are evaluated in,
    "! as lines: ids are the operands in the order written, late the subfields bound after all calls (the
    "! data object of REPLACE, the results), an operand among them is not taken in its place. A method call is made and
    "! a subfield computed where it stands, an expression waits until just before the next call or the end; at the end
    "! the late subfields, then the waiting expressions. names gets, by the index of the operand, the temporary that
    "! holds a call or an expression, empty for an operand read later.
    CLASS-METHODS ordered_operands
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                ids   TYPE zabap2g_ir=>ty_ids
                late  TYPE zabap2g_ir=>ty_ids
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings
                names TYPE ty_strings.

    "! Computes the waiting operands of FIND or REPLACE (see searching) into temporaries named in names, by the index
    "! of the operand: the subfields that are operands of the calculations among them first, then each in turn, a
    "! calculation into an i. Empties waiting.
    CLASS-METHODS searching_flush
      IMPORTING ir      TYPE zabap2g_ir=>ty_ir
                ids     TYPE zabap2g_ir=>ty_ids
      CHANGING  state   TYPE ty_state
                lines   TYPE ty_strings
                waiting TYPE zabap2g_ir=>ty_ids
                names   TYPE ty_strings.

    "! The operands ids of a statement with numeric expression positions of type i (SHIFT, SET BIT, GET BIT), in the
    "! order written, computed ahead: the calls and functions inside the calculations,
    "! then the subfields, also those operands of a calculation, then each calculation into an i, a temporary
    "! operand_at returns.
    CLASS-METHODS hoist_with_calculations
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                ids   TYPE zabap2g_ir=>ty_ids
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! Adds the lines that compute the subfields that are operands of an arithmetic expression, not those inside a
    "! function of it, to lines, from the left.
    CLASS-METHODS hoist_operand_subfields
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The Go value of the operand id of CONCATENATE or SPLIT in the form the statement takes it: in character mode a flat
    "! field without its trailing blanks where trim is set, otherwise as it is. name, where not empty, is the temporary
    "! that already holds the operand.
    CLASS-METHODS joining_operand
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                trim      TYPE abap_bool
                name      TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The function of the row id of CONCATENATE LINES OF or concat_lines_of( ), the variable %rows<n> or its view as a
    "! c field, that gives the text of a row: func(*R) string, the row in the form joining_operand gives it with trim.
    CLASS-METHODS row_text
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                trim      TYPE abap_bool
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The function of the row id of SPLIT ... INTO TABLE, the variable %rows<n> or its view as a c field, that makes
    "! the row of a segment as a result of SPLIT takes it (abap.StoreText, a structure cut at its components): func(string)
    "! (R, int32), the second result 4 where the segment was truncated.
    CLASS-METHODS row_from
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The function of the row id of REPLACE ... IN TABLE, the variable %rows<n> or its view as a c field, that puts the
    "! text replaced, of the type of the view, back into the row: func(*R, string); a structure cut at its components.
    CLASS-METHODS row_store
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
      RETURNING VALUE(go) TYPE string.

    "! One actual parameter of a call of method, the source at row id, as its parameter formal takes it. With object the
    "! method is called with one, which is checked before the parameter is: the variable illegal takes the result.
    CLASS-METHODS passed
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                method    TYPE zabap2g_ir=>ty_method
                formal    TYPE zabap2g_ir=>ty_argument
                id        TYPE i
                object    TYPE abap_bool
      EXPORTING refusable TYPE abap_bool
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The name of the Go parameter that a checked parameter, or a part of it, is held in.
    CLASS-METHODS checked_name
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! value, the pointer to an actual parameter, with the row it lies in or the frame of the call it belongs to, for a
    "! parameter that keeps it. supplied: the call gives it.
    CLASS-METHODS with_row
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                formal    TYPE zabap2g_ir=>ty_argument
                id        TYPE i
                value     TYPE string
                supplied  TYPE abap_bool
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go parameter that tells whether the call gives the parameter.
    CLASS-METHODS supplied_name
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The Go call of a procedure, a source of kind call: a data object is passed by reference, as a pointer,
    "! anything else as a pointer to a copy, a direct parameter as its value. With lists to run before or behind the
    "! call it is that of a function literal.
    CLASS-METHODS call
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                source    TYPE zabap2g_ir=>ty_source
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go function of the method at that row of the methods: m<row>_<class>_<method>, so that no two meet.
    CLASS-METHODS method_name
      IMPORTING method    TYPE i
                entry     TYPE zabap2g_ir=>ty_method
      RETURNING VALUE(go) TYPE string.

    "! The head of the Go function of a method, without its name, from the bracket to the result, and arguments, what
    "! another function with this head passes on to one.
    CLASS-METHODS method_head
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                entry     TYPE zabap2g_ir=>ty_method
      EXPORTING head      TYPE string
                arguments TYPE string.

    "! The names of the class and of the method as two arguments in Go, as the attributes CLASSNAME and METHODNAME have them.
    CLASS-METHODS method_names
      IMPORTING entry     TYPE zabap2g_ir=>ty_method
      RETURNING VALUE(go) TYPE string.

    "! The functions d<n>_<method>, n its row of the dispatches, which call the method that the class of the object has, and
    "! for one that writes a parameter c<n>_<method>, which tells the class that has the method.
    CLASS-METHODS dispatches
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The functions a<n>_<attribute>, n the structure of an interface, which give the place of the attribute in an object of
    "! whatever class that has the interface.
    CLASS-METHODS interface_attributes
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The functions x<n>_<attribute>, n the row of the class_attributes, which give the place of a static attribute of an
    "! interface that the class of the object holds.
    CLASS-METHODS interface_statics
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The variable that the declaration of a static attribute declares.
    CLASS-METHODS attribute_source
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                attribute     TYPE zabap2g_ir=>ty_class_attribute
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! The name of the function that finds the attribute of an interface: letter a or x, number its n.
    CLASS-METHODS place_name
      IMPORTING letter    TYPE string
                number    TYPE string
                name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! A function that returns one of the places by the class of the object: head its name and parameters with the type, the
    "! places with the classes that have each.
    CLASS-METHODS place_function
      IMPORTING head   TYPE string
                places TYPE ty_places
      CHANGING  lines  TYPE ty_strings.

    "! The name of the function of a dispatch.
    CLASS-METHODS dispatch_name
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                dispatch  TYPE i
      RETURNING VALUE(go) TYPE string.

    "! Whether the objects of a structure, that of a class, begin with the number of their class.
    CLASS-METHODS is_numbered
      IMPORTING ir         TYPE zabap2g_ir=>ty_ir
                structure  TYPE i
      RETURNING VALUE(yes) TYPE abap_bool.

    "! While an instance constructor runs, the object counts as one of its class: the statements for that, none for a class
    "! without subclasses that objects are created of.
    CLASS-METHODS counts_as
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                entry TYPE zabap2g_ir=>ty_method
      CHANGING  lines TYPE ty_strings.

    "! The field of the attribute name of the object that pointer points at, through the struct of the class that declares it.
    CLASS-METHODS object_field
      IMPORTING pointer   TYPE string
                name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go functions of the static methods: each parameter a pointer, the RETURNING parameter the named result.
    CLASS-METHODS methods
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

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

    "! Adds the lines that compute the type and the value of a subfield (abap.Substring), a function (abap.ValueOf)
    "! or a CASE result (abap.CaseValue) to lines, if the operand is one and they are not computed yet: since the type
    "! can depend on what is known only at run time (the offsets of a subfield, the decimals of abs( ) of a text or of
    "! a p result), they are computed before the statement that uses them.
    CLASS-METHODS hoist
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! CONV or EXACT, a source of kind conversion, computed ahead of its use into a temporary of its Go type: the
    "! move of a data object (the cell of the conversion table, abap.MustConvert for a source typed at run time only,
    "! abap.MustConvertExact) or the calculation of an arithmetic
    "! expression with its type as the result (abap.MustCalculate, abap.MustCalculateExact), as is a single operand
    "! of EXACT_CALCULATION.
    CLASS-METHODS conversion
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! A bit expression, a source of kind bit_expression, computed ahead of its use:
    "! the subfields of its operands, then each operand once, in the order written, then the
    "! calculation length (abap.BitLength) and the xstring of the operators applied to the operands padded to it
    "! (abap.BitPad, abap.BitNot, abap.BitAnd, abap.BitXor, abap.BitOr).
    CLASS-METHODS bit_expression
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The subfields among the operands of the bit expression tree at id, hoisted in the order written.
    CLASS-METHODS bit_subfields
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! Each operand of the bit expression tree at id read into a temporary, in the order written; names gets their
    "! names.
    CLASS-METHODS bit_operands
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings
                names TYPE ty_strings.

    "! The Go value of the bit expression tree at id over the temporaries names of its operands, each padded to
    "! length; index counts the operands taken.
    CLASS-METHODS bit_value
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                names     TYPE ty_strings
                length    TYPE string
      CHANGING  index     TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The temporary of a subfield, a function, a result, a conversion or a bit expression.
    CLASS-METHODS temporary
      IMPORTING id          TYPE i
                state       TYPE ty_state
      RETURNING VALUE(name) TYPE string.

    "! Assigns value, a Go expression of the target's type, to a variable or a subfield of one; a subfield is
    "! overwritten in its base (abap.Overwrite), a flat character-like structure taken as a c field (kind
    "! structure_text) gets the characters of value cut at the lengths of its components.
    CLASS-METHODS assign
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                target    TYPE i
                value     TYPE string
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The call of the cell of the conversion table that converts value, a Go expression of the type of source, into
    "! the type of target (abap.Conv<source><target> in runtime/go/abap/conv.go), from and to the abap.Type values of
    "! both; empty for a pair that has no cell, utclong with a type other than c, string and utclong. The integer
    "! types share one family of cells, which takes an int64.
    CLASS-METHODS go_cell
      IMPORTING source    TYPE zabap2g_ir=>ty_source
                target    TYPE zabap2g_ir=>ty_source
                value     TYPE string
                from      TYPE string
                to        TYPE string
      RETURNING VALUE(go) TYPE string.

    "! Both operands have the same ABAP type.
    CLASS-METHODS same_type
      IMPORTING a           TYPE zabap2g_ir=>ty_source
                b           TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(same) TYPE abap_bool.

    "! A variable's Go name: a prefix, so no ABAP name collides with a Go keyword or the generated names, and every
    "! character other than a to z, 0 to 9 and _ as _. Of a component, its field in the Go struct of its variable,
    "! which Go can assign to and take the address of.
    CLASS-METHODS go_name
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The row of a table expression that the target id writes into (the field symbol <%line<n>>): found, and checked to
    "! be writable, before anything else of the statement. unchecked: found
    "! only, and checked by each statement that writes into it. Nothing for any other target.
    CLASS-METHODS target_line
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                id        TYPE i
                unchecked TYPE abap_bool
      CHANGING  state     TYPE ty_state
                lines     TYPE ty_strings.

    "! The Go of the result ASSIGNING <fs> [ELSE UNASSIGN] or REFERENCE INTO dref of APPEND, INSERT, COLLECT and MODIFY,
    "! pointer a row of the sources, behind the statement on the table of statement-variable, place go: where done
    "! holds, or always where done is empty, pointer takes row_reference of fn and at; otherwise ELSE UNASSIGN unassigns
    "! it, and it stays as it is without.
    CLASS-METHODS result_lines
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
                statement    TYPE zabap2g_ir=>ty_statement
                pointer      TYPE i
                go           TYPE string
                fn           TYPE string
                at           TYPE string
                done         TYPE string
      RETURNING VALUE(lines) TYPE ty_strings.

    "! The abap.RefOf that ASSIGNING target, a field symbol, takes of a row of the table source, place as a Go
    "! expression: fn (abap.RefRow or abap.RefFound) of it, at and the lock of the row, as the type of the field symbol.
    "! owner: what row_owner gives for the table.
    CLASS-METHODS row_reference
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                place     TYPE string
                target    TYPE i
                fn        TYPE string
                at        TYPE string
                lock      TYPE string
                owner     TYPE string
      RETURNING VALUE(go) TYPE string.

    "! What ends the table source before a pointer at a row of it that may outlive the call (framed of ty_source): the frame of
    "! the call, or the row that the pointer or the parameter that leads to the table holds; "" for nothing.
    CLASS-METHODS row_owner
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
      RETURNING VALUE(go) TYPE string.

    "! row_owner without the question whether a pointer may outlive the call.
    CLASS-METHODS table_owner
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
      RETURNING VALUE(go) TYPE string.

    "! row_owner for the table of the grouping number: as group_lock, a Go variable where a pointer leads to the table.
    CLASS-METHODS group_owner
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                number    TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The lock of a field symbol or a reference into a row of the table source: lock, that of its type, unless the table is
    "! read only as a whole. A field symbol or a reference that leads to the table tells it at run time (abap.RowLock).
    CLASS-METHODS row_lock
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                lock      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The lock of a field symbol or a reference into a row of the table type table, a row of the tables: the variable
    "! lockT of the type; nil for a standard table without secondary keys, whose rows a write can change as it likes.
    CLASS-METHODS lock_name
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
      RETURNING VALUE(go) TYPE string.

    "! The numbers of the secondary keys of the table type table that MODIFY reaches, as further arguments of
    "! abap.ChangeRow, each behind a comma: those with a component among transported, every one for a whole row.
    CLASS-METHODS changed_keys
      IMPORTING ir          TYPE zabap2g_ir=>ty_ir
                table       TYPE i
                transported TYPE ty_strings
      RETURNING VALUE(go)   TYPE string.

    "! The Go that follows a statement that wrote into source, a place behind a field symbol or a data reference, in a
    "! program with secondary keys (abap.RefOf.Written).
    CLASS-METHODS written_line
      IMPORTING ir     TYPE zabap2g_ir=>ty_ir
                source TYPE i
      CHANGING  lines  TYPE ty_strings.

    "! Whether the program has a table type with secondary keys.
    CLASS-METHODS has_secondary_keys
      IMPORTING ir           TYPE zabap2g_ir=>ty_ir
      RETURNING VALUE(found) TYPE abap_bool.

    "! The components of the key keys of a table type (ty_table) as Go strings, separated by commas: what a write must
    "! not change, as paths from the row, "" for table_line.
    CLASS-METHODS lock_keys
      IMPORTING keys      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! Whether a reference type, a row of the references, is that of an object, not of a data object.
    CLASS-METHODS is_object
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                reference     TYPE i
      RETURNING VALUE(object) TYPE abap_bool.

    "! Whether the source is an attribute of an object or lies in one: the last dereference in its name is that of an
    "! object reference.
    CLASS-METHODS in_object
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                source        TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(object) TYPE abap_bool.

    "! For each class that a cast or IS INSTANCE OF asks for, n its row of the object_classes: the function is<n>, the
    "! test, and castO<n>, which raises CX_SY_MOVE_CAST_ERROR where it fails.
    CLASS-METHODS instance_tests
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! Computes the call id ahead of the expression it is an operand of, by lines, and keeps its name for operand_at. Of
    "! a late one only the object is found ahead.
    CLASS-METHODS compute_ahead
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                id    TYPE i
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! For each class the program creates objects of, the function newO<n>, n its row of the object_classes: a new
    "! object with the start values of its attributes.
    CLASS-METHODS new_objects
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The type a data reference type, a row of the references, points to, as an operand of that type.
    CLASS-METHODS pointee
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                reference     TYPE i
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! The Go variable of a field symbol or a data reference, an abap.RefOf: of a field symbol fs and its name as
    "! go_name writes it, also where it points at a data reference, of the data object of a data reference (dref->*) the
    "! reference.
    CLASS-METHODS symbol_name
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! Whether target, that of ASSIGN, ASSIGNING, GET REFERENCE or REFERENCE INTO, is a data reference that is set, and
    "! not a field symbol pointed elsewhere: one that points at a data reference is written through where that is set.
    CLASS-METHODS sets_reference
      IMPORTING target     TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(set) TYPE abap_bool.

    "! The abap.RefOf that a target as in sets_reference changes: the data reference or the field symbol.
    CLASS-METHODS pointer_name
      IMPORTING target    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! What a target as in sets_reference points at, as an operand of that type.
    CLASS-METHODS pointer_target
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                target        TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(source) TYPE zabap2g_ir=>ty_source.

    "! The offset of the last ->* in the name of a source, the dereference that leads to it; negative without one.
    CLASS-METHODS last_dereference
      IMPORTING name          TYPE string
      RETURNING VALUE(offset) TYPE i.

    "! The abap.RefOf that ASSIGN value TO variable, a field symbol, sets it to: a literal or a constant as a copy that
    "! is not written, a field symbol as it is, a component of one in its row and under its lock, any other data object
    "! by its address.
    CLASS-METHODS reference_to
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                variable  TYPE i
                value     TYPE i
      CHANGING  state     TYPE ty_state
      RETURNING VALUE(go) TYPE string.

    "! The Go type that holds a value of the operand's ABAP type.
    CLASS-METHODS go_type
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The abap.Type value of the operand's ABAP type.
    CLASS-METHODS go_type_value
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! The Go expression of sy-tleng for a table of the table type, as DESCRIBE TABLE and READ TABLE set it:
    "! the length of a row in bytes, that of DESCRIBE FIELD ... LENGTH
    "! ... IN BYTE MODE. A structure is laid out by the compiler with the alignment gaps of its components
    "! (zabap2g_ir=>layout), a table and an object reference are 8 bytes, each a constant of the build; any other row
    "! type, row, is given to abap.MustFieldLength.
    CLASS-METHODS row_length
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE zabap2g_ir=>ty_table
                row       TYPE zabap2g_ir=>ty_source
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

    "! The enumerated types: a variable for each constant, enum12_3, its value in the base type, the abap.Type enum12
    "! of the type, and enums12 for an enumerated structure that is read.
    CLASS-METHODS enum_variables
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  state TYPE ty_state
                lines TYPE ty_strings.

    "! The Go name of an enumerated type, enum12 of enum12:i; empty for any other type.
    CLASS-METHODS enum_name
      IMPORTING type        TYPE string
      RETURNING VALUE(name) TYPE string.

    "! The structured types and the table types of the IR. Each structured type is a package-level variable named
    "! struct and its number, so that every data object of the type shares one abap.Type, and the Go struct s and its
    "! number of compiled code, one field per component (docs/aot_for_abap.md, "Typed structures in compiled code"),
    "! with its initial value initS, its copy copyS, which copies the table components, its CLEAR clearS and, where it
    "! holds tables, moveS, a move into it: both keep the tables of its table components.
    "! Each table type as table_type_lines writes it.
    CLASS-METHODS structure_variables
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
      CHANGING  lines TYPE ty_strings.

    "! The Go of the table type at row number of the tables: its abap.Type, the variable table and its number, in
    "! variables; the Go type t and its number, abap.TableOf, for a table of slots abap.SlotTableOf, for one of rows in
    "! pages abap.PagedTableOf, of the Go type
    "! of its row, in types; and in functions newT, a new table of the type, copyT, a copy that shares nothing with
    "! it, for a sorted table keyT, the order of its key, and for a hashed table hashT, the Go value of the key of a
    "! row, of the Go type hT where the key has more than one component.
    CLASS-METHODS table_type_lines
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                number    TYPE i
      CHANGING  variables TYPE ty_strings
                types     TYPE ty_strings
                functions TYPE ty_strings.

    "! The elementary components of the key of the table at row table of the tables, in its order: a table_line key
    "! of a structure is each of its components, nested ones flattened. name is the path, a-b, or table_line for an
    "! elementary row.
    CLASS-METHODS key_leaves
      IMPORTING ir            TYPE zabap2g_ir=>ty_ir
                table         TYPE i
      RETURNING VALUE(leaves) TYPE zabap2g_ir=>ty_leaves.

    "! The Go functions of the key of a table type or of a secondary key, at row number of the tables, with the
    "! components leaves of rows of Go type type: for a sorted one keyT, for a hashed one hashT and, of several
    "! components, the type hT of its Go value.
    CLASS-METHODS key_functions
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                number    TYPE i
                kind      TYPE string
                type      TYPE string
                leaves    TYPE zabap2g_ir=>ty_leaves
      CHANGING  types     TYPE ty_strings
                functions TYPE ty_strings.

    "! The Go of the key component path (see key_leaves) of the row that the Go pointer row points at.
    CLASS-METHODS key_access
      IMPORTING row       TYPE string
                path      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go function literal that orders two rows of Go type type by the primary key of the table at row table of the
    "! tables, as keyT does for a sorted table; nil for an empty key.
    CLASS-METHODS key_order
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                type      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The arguments text and compare of abap.FinishText for an order of groups AS TEXT by the key of the table at row
    "! table of the tables, of Go type type: text the sort keys of the order of texts of its components of type c and
    "! string, those of the key itself, not of a structure in it, as an array; compare the order of two keys, those
    "! components by their sort keys. nil where no component is of type c or string.
    CLASS-METHODS text_key_order
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                type      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go function literal of COLLECT for the table at row table of the tables, rows of Go type type: it adds the
    "! components of the row src outside the primary key to those of the row dst, one after the other in the order of
    "! the row type.
    CLASS-METHODS collect_add
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                type      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go statement that adds the Go value b to the numeric component a of type leaf, as COLLECT and SUM do; "" for
    "! a component of another type.
    CLASS-METHODS collect_call
      IMPORTING leaf      TYPE zabap2g_ir=>ty_leaf
                a         TYPE string
                b         TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go function literal that gives the key of a row of Go type type, by the primary key of the table at row table
    "! of the tables, as a Go value equal exactly where the keys are, as hashT does for a hashed table: the value of the
    "! one component, or an anonymous struct of them (the COLLECT index of a standard table).
    CLASS-METHODS key_value
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                type      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go type of the key component leaf of a hashed key or a COLLECT index, and its value in the row that the Go
    "! pointer row points at: a decfloat by its value, as DecfloatKey gives it.
    CLASS-METHODS key_part
      IMPORTING ir    TYPE zabap2g_ir=>ty_ir
                leaf  TYPE zabap2g_ir=>ty_leaf
                row   TYPE string
      CHANGING  field TYPE string
                value TYPE string.

    "! The Go comparison of two values a and b of one elementary type, as a key orders them: negative, 0 or positive.
    CLASS-METHODS order_of
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                leaf      TYPE zabap2g_ir=>ty_leaf
                a         TYPE string
                b         TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The function of the runtime for a table of the table type at row table of the tables: abap. and name, then
    "! TableOf, for a table of slots SlotTableOf, for one of rows in pages PagedTableOf (Copy and Move).
    CLASS-METHODS table_function
      IMPORTING ir        TYPE zabap2g_ir=>ty_ir
                table     TYPE i
                name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The Go field of a component: F_ and its name, every character other than a to z, 0 to 9 and _ as _. The field
    "! is exported, so that abap.Generic can read it.
    CLASS-METHODS go_field
      IMPORTING name      TYPE string
      RETURNING VALUE(go) TYPE string.

    "! The initial value of the operand's type, a new one for a structure or a table, and a Go constant where it is the
    "! zero value of the Go type: Go inlines a small method only without a call of the runtime for it.
    CLASS-METHODS go_initial
      IMPORTING source    TYPE zabap2g_ir=>ty_source
      RETURNING VALUE(go) TYPE string.

    "! A Go string literal of text in UTF-8: only backslash, double quote, line feed, carriage return and tab are
    "! escaped.
    CLASS-METHODS go_utf8
      IMPORTING text      TYPE string
      RETURNING VALUE(go) TYPE string.

    CLASS-METHODS go_bool
      IMPORTING flag      TYPE abap_bool
      RETURNING VALUE(go) TYPE string.

    CLASS-METHODS internal_error
      IMPORTING message TYPE string.
ENDCLASS.

CLASS zabap2g_emit IMPLEMENTATION.
  METHOD go.
    DATA state TYPE ty_state.
    DATA body TYPE ty_strings.
    DATA lines TYPE ty_strings.
    DATA line TYPE string.

    IF cells = abap_true.
      IF ir-kind <> `report`.
        RAISE EXCEPTION TYPE zabap2g_cx_compiler
          EXPORTING text = |root { ir-name }: only a report can be built as cells|.
      ENDIF.
      cells( EXPORTING ir = ir CHANGING state = state lines = body ).
    ELSE.
      program( EXPORTING ir = ir CHANGING state = state lines = body ).
    ENDIF.
    session_type( EXPORTING ir = ir CHANGING lines = body ).
    class_data( EXPORTING ir = ir CHANGING state = state lines = body ).
    class_constructors( EXPORTING ir = ir CHANGING lines = body ).
    new_objects( EXPORTING ir = ir CHANGING state = state lines = body ).
    instance_tests( EXPORTING ir = ir CHANGING lines = body ).
    methods( EXPORTING ir = ir CHANGING state = state lines = body ).
    dispatches( EXPORTING ir = ir CHANGING lines = body ).
    event_levels( EXPORTING ir = ir CHANGING lines = body ).
    interface_attributes( EXPORTING ir = ir CHANGING lines = body ).
    interface_statics( EXPORTING ir = ir CHANGING lines = body ).
    exceptions( EXPORTING ir = ir CHANGING lines = body ).
    IF has_declared( ir ) = abap_true.
      declared( EXPORTING ir = ir CHANGING lines = body ).
    ENDIF.
    enum_variables( EXPORTING ir = ir CHANGING state = state lines = body ).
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
    structure_variables( EXPORTING ir = ir CHANGING lines = lines ).
    structure_comparators( EXPORTING ir = ir CHANGING lines = lines ).
    structure_initials( EXPORTING ir = ir CHANGING lines = lines ).
    LOOP AT body INTO line.
      APPEND line TO lines.
    ENDLOOP.
    line = ``.
    APPEND line TO lines.
    text = concat_lines_of( table = lines sep = |\n| ).
  ENDMETHOD.

  METHOD program.
    DATA line TYPE string.
    DATA run TYPE ty_strings.

    line = `func main() {`.
    APPEND line TO lines.
    line = |\tsession := &program\{\}|.
    APPEND line TO lines.
    line = |\tabap.Run(&session.Session, func() \{|.
    APPEND line TO lines.
    IF ir-kind = `classrun`.
      line = |\t\tout := abap.NewConsole()|.
      APPEND line TO lines.
      line = |\t\t_ = out|.
      APPEND line TO lines.
    ELSE.
      line = |\t\tsession.List = abap.NewList({ ir-line_size })|.
      APPEND line TO lines.
    ENDIF.
    IF has_declared( ir ) = abap_true.
      line = |\t\tsession.Declared = &declared|.
      APPEND line TO lines.
    ENDIF.
    processing( EXPORTING ir = ir CHANGING state = state lines = run ).
    add_lines( EXPORTING more = run prefix = |\t\t| CHANGING lines = lines ).
    IF ir-kind = `report`.
      line = |\t\tsession.List.End()|.
      APPEND line TO lines.
    ENDIF.
    line = |\t\})|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD processing.
    DATA list TYPE i.
    DATA count TYPE i.
    DATA run TYPE ty_strings.
    DATA inner TYPE ty_strings.
    DATA line TYPE string.

    class_pointers( EXPORTING ir = ir procedure = 0 CHANGING lines = lines ).
    " DATA is not executable: every variable exists from the start, with its start value
    LOOP AT ir-blocks INTO list.
      declarations( EXPORTING ir = ir list = list CHANGING state = state lines = lines ).
    ENDLOOP.
    LOOP AT ir-blocks INTO list.
      line_functions( EXPORTING ir = ir list = list CHANGING state = state lines = lines ).
    ENDLOOP.
    count = lines( ir-blocks ).
    state-block_number = 0.
    LOOP AT ir-blocks INTO list.
      state-block_number = state-block_number + 1.
      state-block_last = abap_false.
      IF state-block_number = count.
        state-block_last = abap_true.
      ENDIF.
      state-block_used = abap_false.
      CLEAR inner.
      block( EXPORTING ir = ir list = list CHANGING state = state lines = inner ).
      " only a report has several blocks
      IF state-block_number > 1.
        line = `session.List.NewBlock()`.
        APPEND line TO run.
      ENDIF.
      IF state-block_used = abap_true.
        line = |block{ state-block_number }:|.
        APPEND line TO run.
        line = `for {`.
        APPEND line TO run.
        line = `break`.
        APPEND line TO inner.
        add_lines( EXPORTING more = inner prefix = |\t| CHANGING lines = run ).
        line = `}`.
        APPEND line TO run.
      ELSE.
        add_lines( EXPORTING more = inner prefix = `` CHANGING lines = run ).
      ENDIF.
    ENDLOOP.
    line = `func() {`.
    APPEND line TO lines.
    add_lines( EXPORTING more = run prefix = |\t| CHANGING lines = lines ).
    line = `}()`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD cells.
    DATA list TYPE i.
    DATA number TYPE i.
    DATA data TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA functions TYPE ty_strings.
    DATA declare TYPE ty_strings.
    DATA run TYPE ty_strings.
    DATA name TYPE string.
    DATA init TYPE string.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA report TYPE string.
    DATA parts TYPE ty_strings.
    DATA line TYPE string.

    number = 0.
    LOOP AT ir-blocks INTO list.
      CLEAR data.
      CLEAR declare.
      class_pointers( EXPORTING ir = ir procedure = 0 CHANGING lines = declare ).
      CLEAR run.
      data_statements( EXPORTING ir = ir list = list CHANGING ids = data ).
      state-block_number = 0.
      state-block_last = abap_true.
      state-block_used = abap_false.
      " the data objects exist with their initial values, so they can be written however the cell ends; a VALUE is
      " moved into its data object as part of the cell
      report = `abap.ReportCell(end`.
      LOOP AT data INTO id.
        READ TABLE ir-statements INTO row INDEX id.
        IF row-options = ` group`.
          group_declaration( EXPORTING ir = ir number = row-index CHANGING lines = declare ).
          CONTINUE.
        ENDIF.
        READ TABLE ir-sources INTO variable INDEX row-variable.
        " a field symbol is no data object of the cell: what it points at is
        IF find( val = variable-name sub = `<` ) = 0.
          name = symbol_name( variable ).
          type = go_type( variable ).
          IF holder( variable-name ) IS NOT INITIAL.
            CONTINUE.
          ENDIF.
          line = |var { name } abap.RefOf[{ type }]|.
          APPEND line TO declare.
          line = |_ = { name }|.
          APPEND line TO declare.
          CONTINUE.
        ENDIF.
        name = go_name( variable ).
        type_value = go_type_value( variable ).
        init = go_initial( variable ).
        IF holder( variable-name ) IS INITIAL.
          line = |{ name } := { init }|.
          APPEND line TO declare.
          line = |_ = { name }|.
          APPEND line TO declare.
        ELSE.
          line = |{ name } = { init }|.
          APPEND line TO declare.
          SPLIT variable-name AT `.` INTO TABLE parts.
          READ TABLE parts INTO variable-name INDEX 1.
        ENDIF.
        report = |{ report }, abap.CellData\{Name: "{ variable-name }", Type: { type_value }, Value: { name }\}|.
      ENDLOOP.
      report = |{ report })|.
      line_functions( EXPORTING ir = ir list = list CHANGING state = state lines = declare ).
      LOOP AT data INTO id.
        READ TABLE ir-statements INTO row INDEX id.
        IF row-value <> 0.
          READ TABLE ir-sources INTO variable INDEX row-variable.
          READ TABLE ir-sources INTO value INDEX row-value.
          name = go_name( variable ).
          init = start( EXPORTING literal = value to = variable CHANGING state = state ).
          line = |{ name } = { init }|.
          APPEND line TO run.
        ENDIF.
        " the start values of the components of DATA or CONSTANTS BEGIN OF
        IF row-body <> 0 AND row-options <> ` group`.
          block( EXPORTING ir = ir list = row-body CHANGING state = state lines = run ).
        ENDIF.
      ENDLOOP.
      block( EXPORTING ir = ir list = list CHANGING state = state lines = run ).

      line = ``.
      APPEND line TO functions.
      line = |func cell{ number }(session *program) \{|.
      APPEND line TO functions.
      add_lines( EXPORTING more = declare prefix = |\t| CHANGING lines = functions ).
      line = |\tend := abap.RunCell(&session.Session, func() \{|.
      APPEND line TO functions.
      add_lines( EXPORTING more = run prefix = |\t\t| CHANGING lines = functions ).
      line = |\t\})|.
      APPEND line TO functions.
      line = |\t{ report }|.
      APPEND line TO functions.
      line = `}`.
      APPEND line TO functions.
      number = number + 1.
    ENDLOOP.

    line = `func main() {`.
    APPEND line TO lines.
    line = |\tsession := &program\{\}|.
    APPEND line TO lines.
    line = |\tabap.Run(&session.Session, func() \{|.
    APPEND line TO lines.
    number = 0.
    LOOP AT ir-blocks INTO list.
      line = |\t\tcell{ number }(session)|.
      APPEND line TO lines.
      number = number + 1.
    ENDLOOP.
    line = |\t\})|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
    LOOP AT functions INTO line.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD data_statements.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA next TYPE i.
    DATA next_branch TYPE i.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      IF row-kind = `data`.
        APPEND next TO ids.
      ELSE.
        " the lists nested in a statement: the body (of a case, the statements before the first WHEN), the
        " branches and otherwise
        IF row-body <> 0.
          data_statements( EXPORTING ir = ir list = row-body CHANGING ids = ids ).
        ENDIF.
        next_branch = row-branches.
        WHILE next_branch <> 0.
          READ TABLE ir-branches INTO branch INDEX next_branch.
          data_statements( EXPORTING ir = ir list = branch-body CHANGING ids = ids ).
          next_branch = branch-next.
        ENDWHILE.
        IF row-otherwise <> 0.
          data_statements( EXPORTING ir = ir list = row-otherwise CHANGING ids = ids ).
        ENDIF.
      ENDIF.
      next = row-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD line_functions.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA next_branch TYPE i.
    DATA name TYPE string.
    DATA go TYPE string.
    DATA line TYPE string.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      IF row-kind = `line_function`.
        READ TABLE ir-sources INTO source INDEX row-variable.
        name = line_name( source-name ).
        go = table_search( EXPORTING ir = ir source = source CHANGING state = state ).
        line = |{ name } := { go }|.
        APPEND line TO lines.
        line = |_ = { name }|.
        APPEND line TO lines.
      ELSE.
        IF row-body <> 0.
          line_functions( EXPORTING ir = ir list = row-body CHANGING state = state lines = lines ).
        ENDIF.
        next_branch = row-branches.
        WHILE next_branch <> 0.
          READ TABLE ir-branches INTO branch INDEX next_branch.
          line_functions( EXPORTING ir = ir list = branch-body CHANGING state = state lines = lines ).
          next_branch = branch-next.
        ENDWHILE.
        IF row-otherwise <> 0.
          line_functions( EXPORTING ir = ir list = row-otherwise CHANGING state = state lines = lines ).
        ENDIF.
      ENDIF.
      next = row-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD found_name.
    DATA number TYPE string.

    number = line_name( name ).
    number = number+4.
    go = |hit{ number }|.
  ENDMETHOD.

  METHOD line_name.
    DATA length TYPE i.

    go = name+1.
    length = find( val = go sub = `-` ).
    IF length >= 0.
      go = go+0(length).
    ENDIF.
  ENDMETHOD.

  METHOD declarations.
    DATA data TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA init TYPE string.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA line TYPE string.
    DATA place TYPE string.
    DATA start TYPE ty_strings.
    DATA static TYPE ty_strings.

    data_statements( EXPORTING ir = ir list = list CHANGING ids = data ).
    LOOP AT data INTO id.
      READ TABLE ir-statements INTO row INDEX id.
      IF row-options = ` group`.
        group_declaration( EXPORTING ir = ir number = row-index CHANGING lines = lines ).
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO variable INDEX row-variable.
      name = go_name( variable ).
      place = holder( variable-name ).
      " a field symbol, unassigned
      IF find( val = variable-name sub = `<` ) = 0.
        IF place IS NOT INITIAL.
          CONTINUE.
        ENDIF.
        name = symbol_name( variable ).
        type = go_type( variable ).
        line = |var { name } abap.RefOf[{ type }]|.
        APPEND line TO lines.
        line = |_ = { name }|.
        APPEND line TO lines.
        CONTINUE.
      ENDIF.
      IF variable-type = `ref`.
        type = go_type( variable ).
        init = |({ type })(nil)|.
      ELSEIF row-value = 0.
        init = go_initial( variable ).
      ELSE.
        READ TABLE ir-sources INTO value INDEX row-value.
        init = start( EXPORTING literal = value to = variable CHANGING state = state ).
      ENDIF.
      CLEAR start.
      IF place IS INITIAL AND variable-kind = `variable`.
        line = |{ name } := { init }|.
        APPEND line TO start.
        line = |_ = { name }|.
        APPEND line TO start.
      ELSE.
        line = |{ name } = { init }|.
        APPEND line TO start.
      ENDIF.
      " the start values of the components of DATA or CONSTANTS BEGIN OF
      IF row-body <> 0.
        block( EXPORTING ir = ir list = row-body CHANGING state = state lines = start ).
      ENDIF.
      IF place = `static.`.
        add_lines( EXPORTING more = start prefix = |\t| CHANGING lines = static ).
      ELSE.
        add_lines( EXPORTING more = start prefix = `` CHANGING lines = lines ).
      ENDIF.
    ENDLOOP.
    IF has_statics( ir = ir list = list ) = abap_false.
      RETURN.
    ENDIF.
    " the static variables of the procedure, which its first call in the session creates with their start values. The
    " pointer is not replaced while the session lives, so it is read once
    line = |static := session.statics{ state-procedure }|.
    APPEND line TO lines.
    line = `if static == nil {`.
    APPEND line TO lines.
    line = |\tstatic = &statics{ state-procedure }\{\}|.
    APPEND line TO lines.
    line = |\tsession.statics{ state-procedure } = static|.
    APPEND line TO lines.
    add_lines( EXPORTING more = static prefix = `` CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD has_statics.
    DATA data TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA variable TYPE zabap2g_ir=>ty_source.

    statics = abap_false.
    data_statements( EXPORTING ir = ir list = list CHANGING ids = data ).
    LOOP AT data INTO id.
      READ TABLE ir-statements INTO row INDEX id.
      IF row-options = ` group`.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO variable INDEX row-variable.
      IF holder( variable-name ) = `static.`.
        statics = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD session_type.
    DATA event TYPE zabap2g_ir=>ty_event.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA list TYPE i.
    DATA number TYPE i.
    DATA fields TYPE ty_strings.
    DATA types TYPE ty_strings.
    DATA line TYPE string.

    LOOP AT ir-blocks INTO list.
      session_fields( EXPORTING ir = ir list = list place = `session.` CHANGING lines = fields ).
    ENDLOOP.
    LOOP AT ir-methods INTO entry.
      number = number + 1.
      IF has_statics( ir = ir list = entry-body ) = abap_false.
        CONTINUE.
      ENDIF.
      line = |\tstatics{ number } *statics{ number }|.
      APPEND line TO fields.
      line = ``.
      APPEND line TO types.
      line = |// statics{ number } holds the static variables of { entry-name }.|.
      APPEND line TO types.
      line = |type statics{ number } struct \{|.
      APPEND line TO types.
      session_fields( EXPORTING ir = ir list = entry-body place = `static.` CHANGING lines = types ).
      line = `}`.
      APPEND line TO types.
    ENDLOOP.
    number = 0.
    WHILE number < lines( ir-class_data ).
      number = number + 1.
      line = |\tclass{ number } *class{ number }|.
      APPEND line TO fields.
    ENDWHILE.
    number = 0.
    WHILE number < lines( ir-class_constructors ).
      number = number + 1.
      line = |\tconstructed{ number } bool|.
      APPEND line TO fields.
    ENDWHILE.
    number = 0.
    LOOP AT ir-events INTO event.
      number = number + 1.
      IF event-lists > 0.
        line = |\tevent{ number } [{ event-lists }]abap.Handlers|.
        APPEND line TO fields.
      ENDIF.
    ENDLOOP.
    line = ``.
    APPEND line TO lines.
    line = |// program is the state of a session of { ir-name }.|.
    APPEND line TO lines.
    line = `type program struct {`.
    APPEND line TO lines.
    line = |\tabap.Session|.
    APPEND line TO lines.
    add_lines( EXPORTING more = fields prefix = `` CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
    add_lines( EXPORTING more = types prefix = `` CHANGING lines = lines ).
  ENDMETHOD.

  METHOD class_data.
    DATA class TYPE zabap2g_ir=>ty_class_data.
    DATA attributes TYPE zabap2g_ir=>ty_class_attributes.
    DATA attribute TYPE zabap2g_ir=>ty_class_attribute.
    DATA number TYPE i.
    DATA procedure TYPE i.
    DATA name TYPE string.
    DATA line TYPE string.
    DATA body TYPE ty_strings.

    " in the order of the class, as a start value can name a constant in front of it
    attributes = ir-class_attributes.
    SORT attributes BY token.
    LOOP AT ir-class_data INTO class.
      number = number + 1.
      name = |class{ number }|.
      line = ``.
      APPEND line TO lines.
      line = |// { name } holds the static attributes of { class-name }.|.
      IF class-key = |PROGRAM { class-name }|.
        line = |// { name } holds the data objects of the program { class-name } that its procedures name.|.
      ENDIF.
      APPEND line TO lines.
      line = |type { name } struct \{|.
      APPEND line TO lines.
      LOOP AT attributes INTO attribute WHERE class = number.
        session_fields( EXPORTING ir = ir list = attribute-body place = |{ name }.| CHANGING lines = lines ).
      ENDLOOP.
      line = `}`.
      APPEND line TO lines.
      line = ``.
      APPEND line TO lines.
      line = |func newClass{ number }(session *program) *{ name } \{|.
      APPEND line TO lines.
      line = |\t{ name } := &{ name }\{\}|.
      APPEND line TO lines.
      line = |\tsession.{ name } = { name }|.
      APPEND line TO lines.
      CLEAR body.
      procedure = 0 - number.
      class_pointers( EXPORTING ir = ir procedure = procedure CHANGING lines = body ).
      LOOP AT attributes INTO attribute WHERE class = number.
        declarations( EXPORTING ir = ir list = attribute-body CHANGING state = state lines = body ).
      ENDLOOP.
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      line = |\treturn { name }|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD class_pointers.
    DATA use TYPE zabap2g_ir=>ty_class_use.
    DATA name TYPE string.
    DATA line TYPE string.

    LOOP AT ir-class_uses INTO use WHERE procedure = procedure.
      " the function that creates the attributes has their pointer
      IF use-class = 0 - procedure.
        CONTINUE.
      ENDIF.
      name = |class{ use-class }|.
      line = |{ name } := session.{ name }|.
      APPEND line TO lines.
      line = |if { name } == nil \{|.
      APPEND line TO lines.
      line = |\t{ name } = newClass{ use-class }(session)|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      line = |_ = { name }|.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD class_constructors.
    DATA constructor TYPE zabap2g_ir=>ty_class_constructor.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA number TYPE i.
    DATA name TYPE string.
    DATA class TYPE string.
    DATA line TYPE string.

    LOOP AT ir-class_constructors INTO constructor.
      number = number + 1.
      READ TABLE ir-methods INTO entry INDEX constructor-method.
      name = method_name( method = constructor-method entry = entry ).
      " the key of a local class is the row of its object, = and its name
      class = substring_after( val = |={ constructor-class }| sub = `=` occ = -1 ).
      line = ``.
      APPEND line TO lines.
      line = |// constructClass{ number } runs the class constructor of { class } unless it has started before.|.
      APPEND line TO lines.
      line = |func constructClass{ number }(session *program) \{|.
      APPEND line TO lines.
      line = |\tif session.constructed{ number } \{|.
      APPEND line TO lines.
      line = |\t\treturn|.
      APPEND line TO lines.
      line = |\t\}|.
      APPEND line TO lines.
      " it counts as started before those of its superclasses run, which can use the class
      line = |\tsession.constructed{ number } = true|.
      APPEND line TO lines.
      IF constructor-super <> 0.
        line = |\tconstructClass{ constructor-super }(session)|.
        APPEND line TO lines.
      ENDIF.
      line = |\tsession.Construct(func() \{ { name }(session) \})|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD class_start.
    DATA start TYPE zabap2g_ir=>ty_class_start.
    DATA done TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.
    DATA line TYPE string.

    LOOP AT ir-class_starts INTO start WHERE place = place.
      READ TABLE done WITH TABLE KEY table_line = start-constructor TRANSPORTING NO FIELDS.
      IF sy-subrc = 0.
        CONTINUE.
      ENDIF.
      INSERT start-constructor INTO TABLE done.
      line = |if !session.constructed{ start-constructor } \{|.
      APPEND line TO lines.
      line = |\tconstructClass{ start-constructor }(session)|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD session_fields.
    DATA data TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA length TYPE i.
    DATA line TYPE string.

    data_statements( EXPORTING ir = ir list = list CHANGING ids = data ).
    LOOP AT data INTO id.
      READ TABLE ir-statements INTO row INDEX id.
      IF row-options = ` group`.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO variable INDEX row-variable.
      IF holder( variable-name ) <> place.
        CONTINUE.
      ENDIF.
      type = go_type( variable ).
      IF find( val = variable-name sub = `<` ) = 0.
        name = symbol_name( variable ).
        type = |abap.RefOf[{ type }]|.
      ELSE.
        name = go_name( variable ).
      ENDIF.
      length = strlen( place ).
      name = name+length.
      line = |\t{ name } { type }|.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD holder.
    DATA length TYPE i.

    go = ``.
    IF find( val = name sub = `.global` ) > 0.
      go = `session.`.
    ELSEIF find( val = name sub = `.static` ) > 0.
      go = `static.`.
    ELSEIF find( val = name sub = `.class` ) > 0.
      go = substring_after( val = name sub = `.` ).
      length = find( val = go sub = `-` ).
      IF length > 0.
        go = go+0(length).
      ENDIF.
      go = go && `.`.
    ENDIF.
  ENDMETHOD.

  METHOD block.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA next TYPE i.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      IF row-kind <> `data` AND row-kind <> `line_function`.
        statement( EXPORTING ir = ir statement = row CHANGING state = state lines = lines ).
      ENDIF.
      next = row-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD statement.
    DATA id TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA unchecked TYPE abap_bool.

    IF statement-kind = `written`.
      written_line( EXPORTING ir = ir source = statement-variable CHANGING lines = lines ).
      RETURN.
    ENDIF.
    unchecked = abap_false.
    IF statement-kind = `if` OR statement-kind = `case`
        OR ( statement-kind = `place` AND statement-options = ` row` ).
      unchecked = abap_true.
    ENDIF.
    target_line( EXPORTING ir = ir id = statement-variable unchecked = unchecked CHANGING state = state lines = lines ).
    " REF #( itab[ ... ] ) points at the row as a target does; ASSIGN searches it with the field symbol
    IF statement-kind = `assign` AND find( val = statement-options sub = ` line` ) < 0.
      target_line( EXPORTING ir = ir id = statement-value unchecked = abap_false
                   CHANGING state = state lines = lines ).
    ENDIF.
    CASE statement-kind.
      WHEN `if`.
        " COND: the subfields of the target once, for all its branches
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
      WHEN `line_value`.
        " the subfields of the target once, for both lists
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
      WHEN `list_write`.
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      WHEN `console_write`.
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-label CHANGING state = state lines = lines ).
      WHEN `move` OR `clear` OR `object_place`.
        " the subfields first, the target's before the source's
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      WHEN `append` OR `insert` OR `collect`.
        " the subfields of the work area, then the line numbers in the order written, calculated
        CLEAR ids.
        APPEND statement-value TO ids.
        CLEAR state-again.
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          APPEND argument-source TO ids.
          next = argument-next.
          " a subfield as the row is checked before the position, and before a method is called for that
          IF statement-kind = `insert` AND argument-kind = `index`.
            id = inserted_subfield( ir = ir statement = statement ).
            IF id <> 0 AND ( statement-otherwise <> 0 OR has_call( ir = ir id = argument-source ) = abap_true ).
              hoist_before_call( EXPORTING ir = ir id = id CHANGING state = state lines = lines again = state-again ).
            ELSEIF id <> 0.
              hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
            ENDIF.
          ENDIF.
        ENDWHILE.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `read`.
        " the line number, calculated also for an empty table; the operands of a key are moved by the statement
        CLEAR ids.
        APPEND statement-index TO ids.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `modify` OR `delete`.
        " the line numbers, calculated before anything else, and the subfields of the work area
        CLEAR ids.
        APPEND statement-index TO ids.
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          IF argument-kind = `from` OR argument-kind = `to` OR argument-kind = `step`.
            APPEND argument-source TO ids.
          ENDIF.
          next = argument-next.
        ENDWHILE.
        APPEND statement-value TO ids.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `open_dataset` OR `read_dataset` OR `close_dataset` OR `set_country`.
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      WHEN `convert_text`.
        " the subfields in the order written: text, then hex
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
      WHEN `upper_case` OR `lower_case`.
        " a subfield is checked before anything changes
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
      WHEN `condense` OR `translate_using` OR `overlay` OR `shift`.
        " the subfields in the order written, before anything changes, then the places of SHIFT if a calculation
        CLEAR ids.
        APPEND statement-variable TO ids.
        APPEND statement-value TO ids.
        APPEND statement-target TO ids.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `transfer`.
        hoist( EXPORTING ir = ir id = statement-target CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      WHEN `describe`.
        " the subfields before any target changes: the data object, then the targets in the order written
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = lines ).
          next = argument-next.
        ENDWHILE.
      WHEN `set_bit` OR `get_bit`.
        " the subfields before the conversions: the sources in the order written, pos, then val of SET BIT or
        " byte_string of GET BIT, then the target; then the calculations
        CLEAR ids.
        APPEND statement-value TO ids.
        APPEND statement-target TO ids.
        APPEND statement-variable TO ids.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `concatenate`.
        " the subfields: the result, the separator, then the operands in the order written
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = lines ).
          next = argument-next.
        ENDWHILE.
      WHEN `concat_lines`.
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = lines ).
          next = argument-next.
        ENDWHILE.
      WHEN `calculate`.
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
        hoist_expr( EXPORTING ir = ir id = statement-expression CHANGING state = state lines = lines ).
      WHEN `case`.
        hoist( EXPORTING ir = ir id = statement-variable CHANGING state = state lines = lines ).
        hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      WHEN `loop`.
        " FROM and STEP, calculated once as the loop starts; TO is calculated before every pass
        CLEAR ids.
        next = statement-arguments.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          IF argument-kind = `from` OR argument-kind = `step`.
            APPEND argument-source TO ids.
          ENDIF.
          next = argument-next.
        ENDWHILE.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines ).
      WHEN `do`.
        IF statement-expression <> 0.
          hoist_expr( EXPORTING ir = ir id = statement-expression CHANGING state = state lines = lines ).
        ELSE.
          hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
        ENDIF.
    ENDCASE.
    statement_only( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD row_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA source_row TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA prepare TYPE ty_strings.
    DATA body TYPE ty_strings.
    DATA converted TYPE ty_strings.
    DATA statement_lines TYPE ty_strings.
    DATA next TYPE i.
    DATA position TYPE i.
    DATA blank TYPE i.
    DATA go TYPE string.
    DATA compare TYPE string VALUE `nil`.
    DATA unique TYPE string VALUE `false`.
    DATA row TYPE string.
    DATA index TYPE string.
    DATA interval TYPE string.
    DATA value TYPE string.
    DATA name TYPE string.
    DATA source_name TYPE string.
    DATA type TYPE string.
    DATA source_type TYPE string.
    DATA initial TYPE string.
    DATA packed TYPE string VALUE `false`.
    DATA size TYPE string.
    DATA path TYPE string.
    DATA order TYPE string.
    DATA key TYPE string.
    DATA key_parts TYPE zabap2g_ir=>ty_leaves.
    DATA nested TYPE i.
    DATA count TYPE i.
    DATA line TYPE string.
    DATA lines_of TYPE abap_bool.
    DATA convert TYPE abap_bool.
    DATA pointer TYPE i.
    DATA pointed TYPE ty_strings.
    DATA at TYPE string.
    DATA early TYPE abap_bool.

    READ TABLE ir-sources INTO source INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX source-table.
    go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    " the order of the key of a sorted table; a standard table appends, a hashed table finds the place by its hash
    CASE table-kind.
      WHEN `sorted`.
        compare = |keyT{ source-table }|.
        unique = go_bool( table-unique ).
      WHEN `hashed`.
        unique = `true`.
    ENDCASE.
    row_type-type = table-row_type.
    row_type-length = table-row_length.
    row_type-decimals = table-row_decimals.
    row_type-structure = table-row_structure.
    row_type-table = table-row_table.
    IF table-row_type = `p`.
      packed = `true`.
    ENDIF.
    IF find( val = statement-options sub = ` lines` ) >= 0.
      lines_of = abap_true.
    ENDIF.
    IF find( val = statement-options sub = ` convert` ) >= 0.
      convert = abap_true.
    ENDIF.
    " the line numbers of another type than i converted to i first, in the order written, in an empty table too
    IF statement-otherwise <> 0.
      statement_conversions( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = lines ).
    ENDIF.
    " the line numbers: INDEX n, and FROM, TO and STEP of LINES OF
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      " the field symbol or the reference of ASSIGNING and REFERENCE INTO, which the statement points
      IF argument-kind = `result`.
        pointer = argument-source.
        next = argument-next.
        CONTINUE.
      ENDIF.
      value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
      CASE argument-kind.
        WHEN `index`.
          index = value.
        WHEN `from`.
          interval = |{ interval }, From: { value }, HasFrom: true|.
        WHEN `to`.
          interval = |{ interval }, To: { value }, HasTo: true|.
        WHEN `step`.
          interval = |{ interval }, Step: { value }, HasStep: true|.
        WHEN `size`.
          size = value.
      ENDCASE.
      next = argument-next.
    ENDWHILE.
    IF interval IS NOT INITIAL.
      interval = interval+2.
    ENDIF.
    interval = |abap.Interval\{{ interval }\}|.
    " the short form INSERT ... INTO itab: in front of the current row of the innermost LOOP over the table
    IF find( val = statement-options sub = ` current` ) >= 0.
      index = |{ go }.CurrentLine()|.
    ENDIF.
    " ASSIGNING and REFERENCE INTO of INSERT: the row put in, at the line number or, by the key, as abap.InsertedRow finds
    " it
    IF pointer <> 0 AND statement-kind = `insert`.
      IF find( val = statement-options sub = ` index` ) >= 0.
        pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefRow` at = `at`
                                done = `rc == 0` ).
      ELSE.
        pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefFound`
                                at = |abap.InsertedRow({ go }, &inserted, { compare })|
                                done = `session.Sy.Subrc == 0` ).
      ENDIF.
    ENDIF.

    " the row or the rows, with the lines that prepare them; a conversion of a work area or of the rows of LINES OF
    " ends the program where it raises an exception
    IF find( val = statement-options sub = ` initial` ) >= 0.
      row = go_initial( row_type ).
    ELSEIF lines_of = abap_true AND convert = abap_true.
      value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
      READ TABLE ir-sources INTO new_row INDEX statement-target.
      READ TABLE ir-sources INTO source_row INDEX statement-index.
      name = go_name( new_row ).
      source_name = go_name( source_row ).
      type = go_type( new_row ).
      source_type = go_type( source_row ).
      initial = go_initial( new_row ).
      line = |rows := abap.ConvertBlock({ value }, { interval }, func() { type } \{ return { initial } \}, |
          && |func(row *{ type }, { source_name } { source_type }) \{|.
      APPEND line TO prepare.
      line = |\t{ name } := *row|.
      APPEND line TO prepare.
      line = |\tdefer func() \{ *row = { name } \}()|.
      APPEND line TO prepare.
      line = |\tabap.StatementConvert({ packed }, func() \{|.
      APPEND line TO prepare.
      block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t\t| CHANGING lines = prepare ).
      line = |\t\})|.
      APPEND line TO prepare.
      line = `})`.
      APPEND line TO prepare.
      row = `rows`.
    ELSEIF lines_of = abap_true.
      value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
      row = |abap.BlockOf({ go }, { value }, { interval })|.
    ELSEIF statement-value <> 0.
      row = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    ELSE.
      " a new row that the body sets
      READ TABLE ir-sources INTO new_row INDEX statement-target.
      name = go_name( new_row ).
      initial = go_initial( new_row ).
      line = |{ name } := { initial }|.
      APPEND line TO prepare.
      block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
      IF convert = abap_true.
        line = |abap.StatementConvert({ packed }, func() \{|.
        APPEND line TO prepare.
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = prepare ).
        line = `})`.
        APPEND line TO prepare.
      ELSE.
        add_lines( EXPORTING more = body prefix = `` CHANGING lines = prepare ).
      ENDIF.
      row = name.
    ENDIF.

    " the statement
    IF statement-kind = `collect`.
      type = go_type( row_type ).
      value = collect_add( ir = ir table = source-table type = type ).
      CASE table-kind.
        WHEN `hashed`.
          " with a result the row added to or put in, in a variable of its own
          IF pointer <> 0.
            line = |collected := abap.CollectHashed({ go }, { row }, { value })|.
            pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefFound`
                                    at = `collected` done = `` ).
          ELSE.
            line = |abap.CollectHashed({ go }, { row }, { value })|.
          ENDIF.
          APPEND line TO statement_lines.
          line = `session.Sy.Tabix = 0`.
        WHEN `sorted`.
          line = |session.Sy.Tabix = abap.CollectRow({ go }, { row }, { compare }, true, { value })|.
        WHEN OTHERS.
          key_parts = key_leaves( ir = ir table = source-table ).
          IF key_parts IS INITIAL.
            line = |session.Sy.Tabix = abap.CollectRow({ go }, { row }, nil, false, { value })|.
          ELSE.
            " found by the COLLECT index of the table (abap.CollectStandard), which needs the key as a Go value
            key = key_value( ir = ir table = source-table type = type ).
            line = |session.Sy.Tabix = abap.CollectStandard({ go }, { row }, { key }, { value })|.
          ENDIF.
      ENDCASE.
      APPEND line TO statement_lines.
      line = `session.Sy.Subrc = 0`.
      APPEND line TO statement_lines.
      " ASSIGNING and REFERENCE INTO: the row added to or put in, row sy-tabix but of a hashed table
      IF pointer <> 0.
        IF table-kind <> `hashed`.
          pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefRow`
                                  at = `session.Sy.Tabix` done = `` ).
        ENDIF.
        add_lines( EXPORTING more = pointed prefix = `` CHANGING lines = statement_lines ).
        IF lines( prepare ) = 0.
          " in a block of its own, for the variable
          line = `{`.
          APPEND line TO lines.
          add_lines( EXPORTING more = statement_lines prefix = |\t| CHANGING lines = lines ).
          line = `}`.
          APPEND line TO lines.
          RETURN.
        ENDIF.
      ENDIF.
    ELSEIF statement-kind = `append`.
      position = find( val = statement-options sub = ` sorted_by:` ).
      IF position >= 0.
        " SORTED BY comp: the ranking list of INITIAL SIZE rows, by the order of comp: a structure by its components
        " in their order, a table or a structure that holds tables by its comparator (structure_comparators)
        position = position + 11.
        path = statement-options+position.
        blank = find( val = path sub = ` ` ).
        IF blank >= 0.
          path = path+0(blank).
        ENDIF.
        component = zabap2g_ir=>key_component( ir = ir table = source-table path = path ).
        value = key_access( row = `a` path = path ).
        order = key_access( row = `b` path = path ).
        CLEAR key_parts.
        nested = 0.
        IF component-type = `table`.
          nested = 0 - component-table.
        ELSEIF component-type = `structure`.
          key_parts = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
          LOOP AT key_parts INTO leaf.
            IF leaf-type = `table`.
              nested = component-nested.
            ENDIF.
          ENDLOOP.
        ENDIF.
        IF nested <> 0.
          name = comparator_name( a = nested b = nested ).
          order = |return { name }({ value }, { order })|.
        ELSEIF component-type = `structure`.
          CLEAR order.
          blank = lines( key_parts ).
          count = 0.
          LOOP AT key_parts INTO leaf.
            count = count + 1.
            IF path = `table_line`.
              key = leaf-name.
            ELSE.
              key = |{ path }-{ leaf-name }|.
            ENDIF.
            value = key_access( row = `a` path = key ).
            name = key_access( row = `b` path = key ).
            value = order_of( ir = ir leaf = leaf a = value b = name ).
            IF count = blank.
              order = |{ order }return { value }|.
            ELSE.
              order = |{ order }if r := { value }; r != 0 \{ return r \}; |.
            ENDIF.
          ENDLOOP.
        ELSE.
          leaf-type = component-type.
          leaf-length = component-length.
          leaf-decimals = component-decimals.
          leaf-table = component-table.
          order = order_of( ir = ir leaf = leaf a = value b = order ).
          order = |return { order }|.
        ENDIF.
        type = go_type( row_type ).
        line = `session.Sy.Subrc = 0`.
        APPEND line TO statement_lines.
        line = |session.Sy.Tabix = abap.AppendSortedBy({ go }, { row }, { size }, |
            && |func(a, b *{ type }) int \{ { order } \})|.
        APPEND line TO statement_lines.
      ELSEIF lines_of = abap_true.
        line = |session.Sy.Tabix = abap.AppendRows({ go }, { row }, { compare }, { unique })|.
        APPEND line TO statement_lines.
      ELSEIF table-sorted = abap_true.
        line = |session.Sy.Tabix = abap.AppendRow({ go }, { row }, { compare }, { unique })|.
        APPEND line TO statement_lines.
      ELSE.
        line = |{ go }.Append({ row })|.
        APPEND line TO statement_lines.
        line = |session.Sy.Tabix = { go }.Lines()|.
        APPEND line TO statement_lines.
      ENDIF.
      " ASSIGNING and REFERENCE INTO: the row appended, row sy-tabix; SORTED BY appends none where sy-tabix is 0
      IF pointer <> 0.
        IF position >= 0.
          pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefRow`
                                  at = `session.Sy.Tabix` done = `session.Sy.Tabix != 0` ).
        ELSE.
          pointed = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefRow`
                                  at = `session.Sy.Tabix` done = `` ).
        ENDIF.
        add_lines( EXPORTING more = pointed prefix = `` CHANGING lines = statement_lines ).
      ENDIF.
    ELSEIF find( val = statement-options sub = ` index` ) >= 0.
      " INSERT ... INDEX n: the position checked before the rows are taken; with a result the line number once, where
      " the row went in, and so a position that a method computes: the call is made once
      CLEAR at.
      IF pointer <> 0 OR makes_call( index ) = abap_true.
        at = index.
        index = `at`.
      ENDIF.
      " a row that is computed comes before the position if either calls a method; a data object is read after it
      early = makes_call( row ).
      LOOP AT prepare INTO line.
        IF makes_call( line ) = abap_true.
          early = abap_true.
        ENDIF.
      ENDLOOP.
      IF early = abap_false AND makes_call( at ) = abap_true.
        early = computed_row( ir = ir statement = statement ).
      ENDIF.
      line = `{`.
      APPEND line TO lines.
      IF early = abap_true.
        add_lines( EXPORTING more = prepare prefix = |\t| CHANGING lines = lines ).
        CLEAR prepare.
        line = |\tinserted := { row }|.
        APPEND line TO lines.
        row = `inserted`.
      ENDIF.
      IF at IS NOT INITIAL.
        line = |\tat := { at }|.
        APPEND line TO lines.
      ENDIF.
      add_lines( EXPORTING more = state-again prefix = |\t| CHANGING lines = lines ).
      CLEAR state-again.
      IF lines_of = abap_true.
        line = |abap.InsertIndexRows({ go }, { row }, { index }, { compare }, { unique })|.
      ELSE.
        line = |abap.InsertIndexRow({ go }, { row }, { index }, { compare }, { unique })|.
      ENDIF.
      APPEND line TO converted.
      line = |\trc := abap.IndexPosition({ go }, { index })|.
      APPEND line TO lines.
      line = |\tif rc == 0 \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = prepare prefix = |\t\t| CHANGING lines = lines ).
      add_lines( EXPORTING more = converted prefix = |\t\t| CHANGING lines = lines ).
      line = |\t\}|.
      APPEND line TO lines.
      line = |\tsession.Sy.Subrc = rc|.
      APPEND line TO lines.
      add_lines( EXPORTING more = pointed prefix = |\t| CHANGING lines = lines ).
      line = `}`.
      APPEND line TO lines.
      RETURN.
    ELSEIF find( val = statement-options sub = ` build` ) >= 0.
      " a row or LINES OF in a VALUE: no system field, a duplicate key an exception
      IF find( val = statement-options sub = ` unnumbered` ) >= 0.
        line = `abap.IllegalIndexOp()`.
      ELSEIF lines_of = abap_true.
        line = |abap.InsertRows({ go }, { row }, { compare }, { unique })|.
      ELSEIF table-kind = `sorted` OR table-kind = `hashed`.
        line = |abap.ConstructedRow({ go }.Insert({ row }, { unique }, { compare }))|.
      ELSE.
        line = |{ go }.Append({ row })|.
      ENDIF.
      APPEND line TO statement_lines.
    ELSEIF lines_of = abap_true.
      line = |abap.InsertRows({ go }, { row }, { compare }, { unique })|.
      APPEND line TO statement_lines.
      line = `session.Sy.Subrc = 0`.
      APPEND line TO statement_lines.
    ELSE.
      " with a result the row in a variable of its own, by whose key abap.InsertedRow finds it
      IF pointer <> 0.
        line = |inserted := { row }|.
        APPEND line TO statement_lines.
        row = `inserted`.
      ENDIF.
      CASE table-kind.
        WHEN `sorted`.
          line = |session.Sy.Subrc = { go }.Insert({ row }, { unique }, { compare })|.
        WHEN `hashed`.
          line = |session.Sy.Subrc = { go }.Insert({ row }, true, nil)|.
        WHEN OTHERS.
          line = |{ go }.Append({ row })|.
          APPEND line TO statement_lines.
          line = `session.Sy.Subrc = 0`.
      ENDCASE.
      APPEND line TO statement_lines.
      add_lines( EXPORTING more = pointed prefix = `` CHANGING lines = statement_lines ).
      IF pointer <> 0 AND lines( prepare ) = 0.
        " in a block of its own, for the variable
        line = `{`.
        APPEND line TO lines.
        add_lines( EXPORTING more = statement_lines prefix = |\t| CHANGING lines = lines ).
        line = `}`.
        APPEND line TO lines.
        RETURN.
      ENDIF.
    ENDIF.
    IF lines( prepare ) = 0.
      add_lines( EXPORTING more = statement_lines prefix = `` CHANGING lines = lines ).
      RETURN.
    ENDIF.
    " the new row in a block of its own
    line = `{`.
    APPEND line TO lines.
    add_lines( EXPORTING more = prepare prefix = |\t| CHANGING lines = lines ).
    add_lines( EXPORTING more = statement_lines prefix = |\t| CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD statement_only.
    DATA moved TYPE zabap2g_ir=>ty_source.
    DATA moved_to TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA entry TYPE ty_loop.
    DATA count TYPE i.
    DATA value TYPE string.
    DATA new_line TYPE string.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA line TYPE string.
    DATA times TYPE string.
    DATA from TYPE string.
    DATA go TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA none TYPE ty_strings.
    DATA restored TYPE string.
    DATA before TYPE ty_strings.
    DATA start TYPE ty_strings.
    DATA pair TYPE abap_bool.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA integer TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA value_source TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA place TYPE string.
    DATA place_type TYPE string.
    DATA length TYPE i.
    DATA name TYPE string.
    DATA saved TYPE ty_state.

    CASE statement-kind.
      WHEN `list_write`.
        value = list_text( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        new_line = go_bool( statement-new_line ).
        line = |session.List.Write({ value }, { new_line })|.
        APPEND line TO lines.
      WHEN `console_write`.
        value = to_string( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        IF statement-label = 0.
          from = `""`.
        ELSE.
          from = to_string( EXPORTING ir = ir id = statement-label CHANGING state = state ).
        ENDIF.
        line = |out.Write({ value }, { from })|.
        APPEND line TO lines.
      WHEN `move`.
        saved = state.
        pair = before_object( EXPORTING ir = ir statement = statement CHANGING state = state lines = before ).
        line = move( EXPORTING ir = ir statement = statement CHANGING state = state ).
        IF find( val = statement-options sub = ` row` ) >= 0.
          " a whole row of a table expression, converted as into a work area: its exceptions end the program
          READ TABLE ir-sources INTO moved_to INDEX statement-variable.
          READ TABLE ir-sources INTO moved INDEX statement-value.
          IF moved_to-kind = `substring` OR same_type( a = moved_to b = moved ) = abap_false.
            go = `false`.
            IF moved_to-type = `p`.
              go = `true`.
            ENDIF.
            line = |abap.StatementConvert({ go }, func() \{ { line } \})|.
          ENDIF.
        ENDIF.
        IF pair = abap_true.
          state-temporaries = saved-temporaries.
          state-taken = saved-taken.
          state-held = saved-held.
          state-ahead = saved-ahead.
          APPEND `{` TO lines.
          add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
          line = |\t{ line }|.
          APPEND line TO lines.
          line = `}`.
        ENDIF.
        APPEND line TO lines.
      WHEN `place`.
        " a target written through a field symbol or a reference, checked before anything is evaluated; the row of
        " itab[ ... ] alone has been searched already
        IF statement-options = ` row`.
          RETURN.
        ENDIF.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        go = go_name( source ).
        IF source-kind = `group`.
          line = |_ = { go }|.
        ELSE.
          line = |_ = &{ go }|.
        ENDIF.
        APPEND line TO lines.
      WHEN `object_place`.
        " the target of CREATE OBJECT holds the new object while its constructor runs, and nothing behind an exception of it
        READ TABLE ir-sources INTO source INDEX statement-variable.
        value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        line = |place := &{ go_name( source ) }|.
        APPEND line TO lines.
        line = |*place = { value }|.
        APPEND line TO lines.
        line = `defer abap.DropObject(place)`.
        APPEND line TO lines.
      WHEN `construct`.
        " the rows of VALUE, put into the table while the loops over it keep their positions, also behind an exception
        go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        name = `HoldLoops`.
        IF find( val = statement-options sub = ` clear` ) >= 0.
          name = `ConstructTable`.
        ENDIF.
        line = `func() {`.
        APPEND line TO lines.
        line = |\tdefer abap.{ name }({ go })()|.
        APPEND line TO lines.
        block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = before ).
        add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
        line = `}()`.
        APPEND line TO lines.
      WHEN `line_once`.
        " the row of a table expression that the statements behind it read, searched once
        READ TABLE ir-sources INTO moved INDEX statement-value.
        READ TABLE ir-sources INTO source INDEX moved-base.
        go = line_name( source-name ).
        name = found_name( source-name ).
        line = |{ name } := { go }()|.
        APPEND line TO lines.
        line = |_ = { name }|.
        APPEND line TO lines.
      WHEN `corresponding_self`.
        go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        line = |abap.CorrespondingSelf(&{ go }, &{ value })|.
        APPEND line TO lines.
      WHEN `line_check`.
        " a table expression inside the brackets of another one, evaluated for an empty table too
        READ TABLE ir-sources INTO moved INDEX statement-variable.
        go = line_name( moved-name ).
        line = |{ go }()|.
        APPEND line TO lines.
      WHEN `line_value`.
        " VALUE and REF with OPTIONAL or DEFAULT: the row, searched once
        READ TABLE ir-sources INTO moved INDEX statement-value.
        READ TABLE ir-sources INTO source INDEX moved-base.
        go = line_name( source-name ).
        name = found_name( source-name ).
        line = |if { name } := { go }(); { name } != nil \{|.
        APPEND line TO lines.
        block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = before ).
        add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
        line = `} else {`.
        APPEND line TO lines.
        block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = start ).
        add_lines( EXPORTING more = start prefix = |\t| CHANGING lines = lines ).
        line = `}`.
        APPEND line TO lines.
      WHEN `line_result`.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        go = go_name( source ).
        line = |return &{ go }|.
        APPEND line TO lines.
      WHEN `assign`.
        " ASSIGN and UNASSIGN
        READ TABLE ir-sources INTO source INDEX statement-variable.
        go = pointer_name( source ).
        IF statement-value = 0.
          value = go_type( source ).
          line = |{ go } = abap.RefOf[{ value }]\{\}|.
        ELSEIF find( val = statement-options sub = ` line` ) >= 0.
          " ASSIGN itab[ ... ]: the search sets sy-subrc and sy-tabix; without a row the field symbol is kept or with
          " ELSE UNASSIGN unassigned
          READ TABLE ir-sources INTO value_source INDEX statement-value.
          CLEAR moved.
          moved-kind = `variable`.
          length = find( val = value_source-name sub = `>` ) + 1.
          moved-name = value_source-name+0(length).
          place = symbol_name( moved ).
          value = reference_to( EXPORTING ir = ir variable = statement-variable value = statement-value
                                CHANGING state = state ).
          length = length - 2.
          from = value_source-name+1(length).
          from = line_name( from ).
          line = |if { place } := { from }(); { place }.P != nil \{|.
          APPEND line TO lines.
          line = |\t{ go } = { value }|.
          APPEND line TO lines.
          IF find( val = statement-options sub = ` unassign` ) >= 0.
            line = `} else {`.
            APPEND line TO lines.
            type = go_type( source ).
            line = |\t{ go } = abap.RefOf[{ type }]\{\}|.
            APPEND line TO lines.
          ENDIF.
          line = `}`.
        ELSEIF find( val = statement-options sub = ` dynamic` ) >= 0.
          " ASSIGN dref->*: sy-subrc 4 where dref points at no data object, the field symbol kept or with ELSE
          " UNASSIGN unassigned
          READ TABLE ir-sources INTO value_source INDEX statement-value.
          place = symbol_name( value_source ).
          value = place.
          type = go_type( source ).
          place_type = go_type( value_source ).
          IF place_type <> type.
            value = |abap.Retype[{ type }]({ value })|.
          ENDIF.
          line = |if { place }.Bound() \{ { go } = { value }; session.Sy.Subrc = 0 \} else \{ |.
          IF find( val = statement-options sub = ` unassign` ) >= 0.
            line = |{ line }{ go } = abap.RefOf[{ type }]\{\}; |.
          ENDIF.
          line = |{ line }session.Sy.Subrc = 4 \}|.
        ELSE.
          value = reference_to( EXPORTING ir = ir variable = statement-variable value = statement-value
                                CHANGING state = state ).
          line = |{ go } = { value }|.
        ENDIF.
        APPEND line TO lines.
      WHEN `append` OR `insert` OR `collect`.
        row_statement( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `read`.
        read_table( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `describe_table`.
        " sy-tfill the number of rows, sy-tleng the length of a row in bytes
        READ TABLE ir-sources INTO source INDEX statement-variable.
        READ TABLE ir-tables INTO table INDEX source-table.
        go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        line = |session.Sy.Tfill = { go }.Lines()|.
        APPEND line TO lines.
        CLEAR integer.
        integer-type = table-row_type.
        integer-length = table-row_length.
        integer-decimals = table-row_decimals.
        value = row_length( ir = ir table = table row = integer ).
        line = |session.Sy.Tleng = { value }|.
        APPEND line TO lines.
      WHEN `modify` OR `delete`.
        change_table( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `sort`.
        sort_table( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `loop`.
        loop_at( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `group_loop`.
        group_loop( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `iterate`.
        iterate( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `members`.
        members( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `group_add`.
        " the key is in its variable, the row that of the loop around
        READ TABLE ir-groupings INTO grouping INDEX statement-index.
        READ TABLE ir-sources INTO source INDEX grouping-key.
        go = go_name( source ).
        count = lines( state-loops ).
        READ TABLE state-loops INTO entry INDEX count.
        line = |g{ statement-index }.Add(&{ go }, l{ entry-number }.Current)|.
        APPEND line TO lines.
      WHEN `group_changed`.
        line = `abap.GroupSymbolAssigned()`.
        IF statement-options = ` reference`.
          line = `abap.GroupReferenceChanged()`.
        ENDIF.
        APPEND line TO lines.
      WHEN `at`.
        at_level( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `sum`.
        sum( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `filter`.
        filter( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `lookup`.
        lookup( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `corresponding` OR `move_rows` OR `convert_rows`.
        corresponding( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `concat_lines`.
        " the table, its row and the separator where there is one, without its trailing blanks where it has a fixed
        " length; the rows as joining_operand gives them with trim
        READ TABLE ir-arguments INTO argument INDEX statement-arguments.
        from = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        READ TABLE ir-arguments INTO argument INDEX argument-next.
        go = row_text( EXPORTING ir = ir id = argument-source trim = abap_true CHANGING state = state ).
        value = `""`.
        IF argument-next <> 0.
          READ TABLE ir-arguments INTO argument INDEX argument-next.
          value = joining_operand( EXPORTING ir = ir id = argument-source trim = abap_true name = ``
                                   CHANGING state = state ).
        ENDIF.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        name = go_name( source ).
        line = |{ name } = abap.ConcatRows({ from }, { go }, { value })|.
        APPEND line TO lines.
      WHEN `set_country`.
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        line = |session.Sy.Subrc = abap.SetCountry(&session.Session, { go })|.
        APPEND line TO lines.
      WHEN `convert_text`.
        " the sort key of the order of texts, an x field padded with hex 00
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        READ TABLE ir-sources INTO source INDEX statement-variable.
        value = go_type_value( source ).
        go = |abap.MustConvertText({ go }, { value })|.
        line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        APPEND line TO lines.
      WHEN `upper_case` OR `lower_case`.
        " one code unit for one: the length and the trailing blanks stay
        value = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        IF statement-kind = `upper_case`.
          go = |abap.UpperCase({ value })|.
        ELSE.
          go = |abap.LowerCase({ value })|.
        ENDIF.
        line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        APPEND line TO lines.
      WHEN `condense` OR `translate_using` OR `overlay` OR `shift`.
        go = characters( EXPORTING ir = ir statement = statement CHANGING state = state ).
        line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        APPEND line TO lines.
      WHEN `set_bit`.
        value = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        go = int_argument( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        IF statement-target = 0.
          line = `abap.IntArgument{}`.
        ELSE.
          line = int_argument( EXPORTING ir = ir id = statement-target CHANGING state = state ).
        ENDIF.
        go = |abap.MustSetBit(&session.Sy, { value }, { go }, { line })|.
        line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        APPEND line TO lines.
      WHEN `describe`.
        describing( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `get_bit`.
        value = operand_at( EXPORTING ir = ir id = statement-target CHANGING state = state ).
        go = int_argument( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        go = |abap.TypeI, abap.MustGetBit(&session.Sy, { value }, { go })|.
        line = store( EXPORTING ir = ir target = statement-variable fn = `Move` args = go CHANGING state = state ).
        APPEND line TO lines.
      WHEN `concatenate` OR `split`.
        joining( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `find` OR `replace` OR `replace_section`.
        searching( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `open_dataset`.
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        IF statement-new_line = abap_true.
          line = |session.Sy.Subrc = abap.OpenDataset(&session.Session, { go }, true)|.
        ELSE.
          line = |session.Sy.Subrc = abap.OpenDataset(&session.Session, { go }, false)|.
        ENDIF.
        APPEND line TO lines.
      WHEN `read_dataset`.
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        READ TABLE ir-sources INTO source INDEX statement-variable.
        value = go_name( source ).
        line = |session.Sy.Subrc = abap.ReadDataset(&session.Session, { go }, &{ value })|.
        APPEND line TO lines.
      WHEN `transfer`.
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        value = operand_at( EXPORTING ir = ir id = statement-target CHANGING state = state ).
        IF statement-new_line = abap_true.
          line = |abap.TransferDataset(&session.Session, { go }, { value }, false)|.
        ELSE.
          line = |abap.TransferDataset(&session.Session, { go }, { value }, true)|.
        ENDIF.
        APPEND line TO lines.
        line = `session.Sy.Subrc = 0`.
        APPEND line TO lines.
      WHEN `close_dataset`.
        go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        line = |abap.CloseDataset(&session.Session, { go })|.
        APPEND line TO lines.
        line = `session.Sy.Subrc = 0`.
        APPEND line TO lines.
      WHEN `clear`.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        IF statement-value <> 0.
          " CLEAR ... WITH val: the field, or the subfield, filled with val
          value = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
          from = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
          IF find( val = statement-options sub = ` byte ` ) <> -1.
            go = |abap.MustClearWith({ value }, { from }, true)|.
          ELSE.
            go = |abap.MustClearWith({ value }, { from }, false)|.
          ENDIF.
          line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        ELSEIF source-kind = `substring`.
          " the initial value of the type of the subfield, a d or t that turns out whole included
          value = type_value( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
          go = |abap.Initial({ value }).(string)|.
          line = assign( EXPORTING ir = ir target = statement-variable value = go CHANGING state = state ).
        ELSEIF source-kind = `group`.
          " a group: the components it spans, cleared as a structure of its type that holds them
          go = go_name( source ).
          value = group_scatter( source = source value = `grp` ).
          line = |\{ grp := { go }; clearS{ source-structure }(&grp); { value } \}|.
        ELSEIF source-type = `structure`.
          " the tables of table components and the table itself stay
          go = go_name( source ).
          line = |clearS{ source-structure }(&{ go })|.
        ELSEIF source-type = `table`.
          go = go_name( source ).
          line = |{ go }.Clear()|.
        ELSE.
          go = go_name( source ).
          value = go_initial( source ).
          line = |{ go } = { value }|.
        ENDIF.
        APPEND line TO lines.
      WHEN `calculate`.
        " into a variable or a component on native values where the calculation type is known at build time; a
        " subfield has its type at run time only
        READ TABLE ir-sources INTO source INDEX statement-variable.
        value = ``.
        pair = abap_false.
        IF source-kind = `variable` OR source-kind = `component`.
          value = static_calculation( EXPORTING ir = ir id = statement-expression target = source
                                      CHANGING state = state pair = pair ).
        ENDIF.
        IF value IS INITIAL.
          value = expr( EXPORTING ir = ir id = statement-expression CHANGING state = state ).
          line = store( EXPORTING ir = ir target = statement-variable fn = `Compute` args = value
                        CHANGING state = state ).
        ELSEIF pair = abap_true.
          go = go_name( source ).
          line = |abap.To(&{ go }).Set({ value })|.
        ELSE.
          go = go_name( source ).
          line = |{ go } = { value }|.
        ENDIF.
        APPEND line TO lines.
      WHEN `assert`.
        assertion( EXPORTING ir = ir id = statement-condition CHANGING state = state lines = lines ).
      WHEN `if`.
        branches( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `case`.
        case_statement( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `do`.
        IF statement-value = 0 AND statement-expression = 0.
          loop( EXPORTING ir = ir head = `pass := int32(1); ; pass++` before = none start = none after = none
                          sets_index = abap_true body = statement-body
                CHANGING state = state lines = lines ).
          RETURN.
        ENDIF.
        " a numeric expression position of operand type i: an expression is calculated as for an i result field, a
        " data object that does not convert ends the program
        READ TABLE ir-sources INTO source INDEX statement-value.
        IF statement-expression <> 0.
          integer-type = `i`.
          times = calculated( EXPORTING ir = ir id = statement-expression target = integer CHANGING state = state ).
        ELSEIF source-kind <> `substring` AND source-type = `i`.
          times = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        ELSE.
          from = type_value( EXPORTING ir = ir id = statement-value CHANGING state = state ).
          value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
          times = |abap.MustStatementInteger({ from }, { value })|.
        ENDIF.
        line = |times := { times }|.
        APPEND line TO before.
        " pass > 0 ends the loop after 2147483647 passes, where pass++ wraps
        loop( EXPORTING ir = ir head = `pass := int32(1); pass > 0 && pass <= times; pass++` before = before
                        start = none after = none sets_index = abap_true body = statement-body
              CHANGING state = state lines = lines ).
      WHEN `while`.
        value = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
        line = |if !{ value } \{|.
        APPEND line TO start.
        line = |\tbreak|.
        APPEND line TO start.
        line = `}`.
        APPEND line TO start.
        loop( EXPORTING ir = ir head = `pass := int32(1); ; pass++` before = none start = start after = none
                        sets_index = abap_true body = statement-body
              CHANGING state = state lines = lines ).
      WHEN `exit`.
        line = jump( EXPORTING kind = `break` CHANGING state = state ).
        APPEND line TO lines.
      WHEN `continue`.
        line = jump( EXPORTING kind = `continue` CHANGING state = state ).
        APPEND line TO lines.
      WHEN `check`.
        value = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
        IF statement-leaves = `pass`.
          go = jump( EXPORTING kind = `continue` CHANGING state = state ).
        ELSE.
          go = leave_block( CHANGING state = state ).
        ENDIF.
        line = |if !{ value } \{|.
        APPEND line TO lines.
        line = |\t{ go }|.
        APPEND line TO lines.
        line = `}`.
        APPEND line TO lines.
      WHEN `return` OR `raise_classic`.
        IF statement-kind = `raise_classic`.
          line = `if v__exc == nil {`.
          APPEND line TO lines.
          line = |\tpanic(abap.Unhandled("{ statement-options }"))|.
          APPEND line TO lines.
          line = `}`.
          APPEND line TO lines.
          line = |*v__exc = { statement-index }|.
          APPEND line TO lines.
        ENDIF.
        " the LOOP ATs it leaves end, innermost first
        count = lines( state-loops ).
        WHILE count > 0.
          READ TABLE state-loops INTO entry INDEX count.
          IF entry-ender IS NOT INITIAL.
            APPEND entry-ender TO lines.
          ENDIF.
          count = count - 1.
        ENDWHILE.
        " the caller goes on with the sy-tabix and sy-index it had, those before the outermost loop of each
        IF state-procedure <> 0.
          LOOP AT state-loops INTO entry.
            IF entry-restore IS NOT INITIAL AND find( val = restored sub = entry-restore+0(16) ) < 0.
              APPEND entry-restore TO lines.
              restored = restored && entry-restore.
            ENDIF.
          ENDLOOP.
        ENDIF.
        IF state-procedure = 0 OR statement-kind = `raise_classic`.
          line = leave( EXPORTING name = `r` depth = 0 kind = `return` loop = 0 CHANGING state = state ).
        ELSE.
          " behind its last statement a procedure passes values back
          line = leave_block( CHANGING state = state ).
        ENDIF.
        APPEND line TO lines.
      WHEN `call`.
        line = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        APPEND line TO lines.
      WHEN `event`.
        event( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `set_handler`.
        set_handler( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `handler_object`.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        line = |{ go_name( source ) } = abap.HandlerAs[s{ statement-index }](&raise)|.
        APPEND line TO lines.
      WHEN `class_start`.
        class_start( EXPORTING ir = ir place = statement-index CHANGING lines = lines ).
      WHEN `parameter`.
        IF statement-variable = 0.
          RETURN.
        ENDIF.
        READ TABLE ir-sources INTO source INDEX statement-variable.
        go = go_name( source ).
        value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        line = |{ go } = { value }|.
        APPEND line TO lines.
      WHEN `try`.
        try_statement( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `raise_check`.
        READ TABLE ir-object_classes INTO class INDEX statement-class.
        line = |if !session.Wanted("{ class-key }") \{|.
        APPEND line TO lines.
        IF statement-options IS INITIAL.
          line = |\tsession.Raise("{ class-key }", nil, false)|.
          APPEND line TO lines.
        ELSE.
          line = |\tsession.Raise("{ class-key }", nil, true)|.
          APPEND line TO lines.
          " the call of the constructor, the function around it, is left
          READ TABLE ir-sources INTO source INDEX statement-variable.
          line = |\t{ go_name( source ) } = { go_initial( source ) }|.
          APPEND line TO lines.
          line = |\treturn|.
          APPEND line TO lines.
        ENDIF.
        line = `}`.
        APPEND line TO lines.
      WHEN `raise`.
        raise( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN `retry`.
        " RETRY is only allowed directly in a CATCH block (loops aside), so it returns from the CATCH literal
        line = `return abap.Retry`.
        APPEND line TO lines.
      WHEN `resume`.
        " as RETRY
        line = `return session.Resume(x)`.
        APPEND line TO lines.
      WHEN `handled`.
        handled( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
      WHEN OTHERS.
        internal_error( |statement { statement-kind } is not emitted| ).
    ENDCASE.
  ENDMETHOD.

  METHOD before_object.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA value TYPE string.
    DATA line TYPE string.

    yes = abap_false.
    READ TABLE ir-sources INTO target INDEX statement-variable.
    READ TABLE ir-sources INTO source INDEX statement-value.
    IF source-kind <> `call` AND source-kind <> `template` AND source-kind <> `embedded`
        AND source-kind <> `string_function` AND source-kind <> `truth` AND source-kind <> `cast`.
      RETURN.
    ENDIF.
    IF in_object( ir = ir source = target ) = abap_false.
      RETURN.
    ENDIF.
    IF source-kind = `call` AND source-method <> 0.
      IF source-target = 0.
        RETURN.
      ENDIF.
      block( EXPORTING ir = ir list = source-target CHANGING state = state lines = lines ).
      state-ahead = source-target.
      yes = abap_true.
      RETURN.
    ENDIF.
    value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    state-count = state-count + 1.
    entry-source = statement-value.
    entry-name = |val{ state-count }|.
    INSERT entry INTO TABLE state-held.
    line = |{ entry-name } := { value }|.
    APPEND line TO lines.
    yes = abap_true.
  ENDMETHOD.

  METHOD move.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA field TYPE zabap2g_ir=>ty_source.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA size TYPE i.
    DATA text TYPE string.
    DATA value TYPE string.
    DATA name TYPE string.
    DATA from TYPE string.
    DATA to TYPE string.
    DATA cell TYPE string.

    READ TABLE ir-sources INTO target INDEX statement-variable.
    READ TABLE ir-sources INTO source INDEX statement-value.
    value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    name = go_name( target ).
    " a data reference: the place it points at, of the same type
    IF target-type = `dref`.
      " of object references, one to a subclass is one to its superclass
      IF source-table <> target-table AND is_object( ir = ir reference = target-table ) = abap_false.
        field = pointee( ir = ir reference = target-table ).
        from = go_type( field ).
        value = |abap.Retype[{ from }]({ value })|.
      ENDIF.
      go = |{ name } = { value }|.
      RETURN.
    ENDIF.
    " the source is of a compatible type: written into the storage of the target, which shares nothing with it
    " afterwards
    IF target-type = `structure`.
      " a group: moved into a structure of its type that holds the components it spans, which are then written
      IF target-kind = `group`.
        name = `grp`.
      ENDIF.
      IF source-type = `structure` AND ( source-structure = target-structure
          OR zabap2g_ir=>is_flat( ir = ir structure = target-structure ) = abap_false ).
        IF source-structure <> target-structure.
          " a compatible type whose components have other names
          from = go_type( target ).
          value = |*abap.As[{ from }](abap.Ref({ value }))|.
        ENDIF.
        go = |{ name } = { value }|.
        " one that holds tables keeps them and takes copies of the rows
        IF zabap2g_ir=>has_tables( ir = ir structure = target-structure ) = abap_true.
          go = |moveS{ target-structure }(&{ name }, { value })|.
        ENDIF.
      ELSEIF source-type = `structure`.
        " a flat structure of another type, or an elementary data object
        text = structure_from_structure( ir = ir target = target source = source ).
        go = |{ name } = { text }|.
      ELSE.
        leaves = zabap2g_ir=>leaves( ir = ir structure = target-structure ).
        size = zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
        text = c_text( EXPORTING ir = ir id = statement-value value = value size = size CHANGING state = state ).
        text = structure_from_text( ir = ir target = target text = text ).
        go = |{ name } = { text }|.
      ENDIF.
      IF target-kind = `group`.
        text = go_name( target ).
        cell = group_scatter( source = target value = name ).
        go = |\{ { name } := { text }; { go }; { cell } \}|.
      ENDIF.
      RETURN.
    ENDIF.
    " a flat structure into an elementary data object: the characters of its first fragment, the whole structure when
    " it is character-like, as a c field
    IF source-type = `structure`.
      leaves = zabap2g_ir=>leaves( ir = ir structure = source-structure ).
      size = zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
      text = fragment_text( ir = ir source = source ).
      " a first fragment that is not character-like: invalid ABAP, whose result is undefined
      IF text IS INITIAL.
        text = `""`.
        size = 0.
      ENDIF.
      CLEAR field.
      field-kind = `variable`.
      field-type = `c`.
      field-length = size.
      from = |abap.TypeC({ size })|.
      IF target-kind = `variable` OR target-kind = `component`.
        to = go_type_value( target ).
        cell = go_cell( source = field target = target value = text from = from to = to ).
        IF cell IS NOT INITIAL.
          go = |abap.To(&{ name }).Set({ cell })|.
          RETURN.
        ENDIF.
      ENDIF.
      go = store( EXPORTING ir = ir target = statement-variable fn = `Move` args = |{ from }, { text }|
                  CHANGING state = state ).
      RETURN.
    ENDIF.
    IF target-type = `table`.
      go = table_function( ir = ir table = target-table name = `Move` ).
      go = |{ go }({ name }, { value })|.
      RETURN.
    ENDIF.
    IF ( target-kind = `variable` OR target-kind = `component`
        OR target-kind = `system_field` )
        AND source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`
        AND same_type( a = source b = target ) = abap_true.
      go = |{ name } = { value }|.
      RETURN.
    ENDIF.
    from = type_value( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    " a static move into a variable or a component calls its cell; a subfield, a function or a result has its type at
    " run time only
    IF ( target-kind = `variable` OR target-kind = `component` )
        AND source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      to = go_type_value( target ).
      cell = go_cell( source = source target = target value = value from = from to = to ).
      IF cell IS NOT INITIAL.
        go = |abap.To(&{ name }).Set({ cell })|.
        RETURN.
      ENDIF.
    ENDIF.
    go = store( EXPORTING ir = ir target = statement-variable fn = `Move` args = |{ from }, { value }|
                CHANGING state = state ).
  ENDMETHOD.

  METHOD c_text.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA field TYPE zabap2g_ir=>ty_source.
    DATA from TYPE string.
    DATA to TYPE string.
    DATA cell TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    field-kind = `variable`.
    field-type = `c`.
    field-length = size.
    to = |abap.TypeC({ size })|.
    from = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      cell = go_cell( source = source target = field value = value from = from to = to ).
    ENDIF.
    IF cell IS INITIAL.
      go = |abap.Must(abap.Convert({ from }, { value }, { to })).(string)|.
    ELSEIF source-type = `c` AND source-length = size AND source-kind <> `substring`.
      go = value.
    ELSE.
      go = |abap.Must({ cell })|.
    ENDIF.
  ENDMETHOD.

  METHOD fragment_text.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA part TYPE string.

    leaves = zabap2g_ir=>leaves( ir = ir structure = source-structure ).
    LOOP AT leaves INTO leaf.
      IF leaf-fragment = 1 AND leaf-class = `char`.
        IF go IS NOT INITIAL.
          go = go && ` + `.
        ENDIF.
        part = component_of( source = source name = leaf-name ).
        go = go && part.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD structure_compare.
    DATA a TYPE zabap2g_ir=>ty_source.
    DATA b TYPE zabap2g_ir=>ty_source.
    DATA structure TYPE zabap2g_ir=>ty_source.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA va TYPE string.
    DATA vb TYPE string.
    DATA vs TYPE string.
    DATA vf TYPE string.
    DATA tf TYPE string.
    DATA text TYPE string.
    DATA fn TYPE string.
    DATA size TYPE i.
    DATA field_id TYPE i.
    DATA char TYPE abap_bool.
    DATA left TYPE abap_bool.

    READ TABLE ir-sources INTO a INDEX row-left.
    READ TABLE ir-sources INTO b INDEX row-right.
    va = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
    vb = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
    CASE row-kind.
      WHEN `compare_structure`.
        fn = comparator_name( a = a-structure b = b-structure ).
        go = |({ fn }({ va }, { vb }) { op } 0)|.
      WHEN `compare_table`.
        size = 0 - a-table.
        field_id = 0 - b-table.
        fn = comparator_name( a = size b = field_id ).
        go = |({ fn }({ va }, { vb }) { op } 0)|.
      WHEN `compare_fragments`.
        " the shorter structure padded to the longer one, as a move pads it
        IF structure_shorter( ir = ir a = a-structure b = b-structure ) = abap_true.
          text = structure_from_structure( ir = ir target = b source = a ).
          fn = comparator_name( a = b-structure b = b-structure ).
          go = |({ fn }({ text }, { vb }) { op } 0)|.
        ELSE.
          text = structure_from_structure( ir = ir target = a source = b ).
          fn = comparator_name( a = a-structure b = a-structure ).
          go = |({ fn }({ va }, { text }) { op } 0)|.
        ENDIF.
      WHEN OTHERS.
        left = abap_false.
        IF a-type = `structure`.
          left = abap_true.
          structure = a.
          vs = va.
          vf = vb.
          field_id = row-right.
        ELSE.
          structure = b.
          vs = vb.
          vf = va.
          field_id = row-left.
        ENDIF.
        leaves = zabap2g_ir=>leaves( ir = ir structure = structure-structure ).
        size = zabap2g_ir=>fragment_size( leaves = leaves fragment = 1 ).
        char = abap_true.
        LOOP AT leaves INTO leaf.
          IF leaf-class <> `char`.
            char = abap_false.
          ENDIF.
        ENDLOOP.
        IF char = abap_true.
          " a character-like structure as a c field of its length
          text = fragment_text( ir = ir source = structure ).
          tf = type_value( EXPORTING ir = ir id = field_id CHANGING state = state ).
          IF left = abap_true.
            go = |(abap.MustCompare(abap.TypeC({ size }), { text }, { tf }, { vf }) { op } 0)|.
          ELSE.
            go = |(abap.MustCompare({ tf }, { vf }, abap.TypeC({ size }), { text }) { op } 0)|.
          ENDIF.
          RETURN.
        ENDIF.
        " the c field put into a structure of the type of the other, as a move puts it there
        text = c_text( EXPORTING ir = ir id = field_id value = vf size = size CHANGING state = state ).
        text = structure_from_text( ir = ir target = structure text = text ).
        fn = comparator_name( a = structure-structure b = structure-structure ).
        IF left = abap_true.
          go = |({ fn }({ vs }, { text }) { op } 0)|.
        ELSE.
          go = |({ fn }({ text }, { vs }) { op } 0)|.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD structure_shorter.
    DATA la TYPE zabap2g_ir=>ty_leaves.
    DATA lb TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA last TYPE zabap2g_ir=>ty_leaf.
    DATA fa TYPE i.
    DATA fb TYPE i.
    DATA na TYPE i.
    DATA nb TYPE i.

    la = zabap2g_ir=>leaves( ir = ir structure = a ).
    lb = zabap2g_ir=>leaves( ir = ir structure = b ).
    LOOP AT la INTO leaf.
      fa = leaf-fragment.
      last = leaf.
    ENDLOOP.
    LOOP AT lb INTO leaf.
      fb = leaf-fragment.
    ENDLOOP.
    shorter = abap_false.
    IF fa <> fb.
      IF fa < fb.
        shorter = abap_true.
      ENDIF.
      RETURN.
    ENDIF.
    IF last-class = `char` OR last-class = `byte`.
      na = zabap2g_ir=>fragment_size( leaves = la fragment = fa ).
      nb = zabap2g_ir=>fragment_size( leaves = lb fragment = fb ).
      IF na < nb.
        shorter = abap_true.
      ENDIF.
      RETURN.
    ENDIF.
    LOOP AT la INTO leaf.
      IF leaf-fragment = fa.
        na = na + 1.
      ENDIF.
    ENDLOOP.
    LOOP AT lb INTO leaf.
      IF leaf-fragment = fb.
        nb = nb + 1.
      ENDIF.
    ENDLOOP.
    IF na < nb.
      shorter = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD table_comparator.
    DATA left TYPE zabap2g_ir=>ty_table.
    DATA right TYPE zabap2g_ir=>ty_table.
    DATA ra TYPE zabap2g_ir=>ty_source.
    DATA rb TYPE zabap2g_ir=>ty_source.
    DATA nested TYPE ty_pair.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA ta TYPE i.
    DATA tb TYPE i.
    DATA fn TYPE string.
    DATA x TYPE string.
    DATA tva TYPE string.
    DATA tvb TYPE string.
    DATA line TYPE string.

    ta = 0 - pair-a.
    tb = 0 - pair-b.
    READ TABLE ir-tables INTO left INDEX ta.
    READ TABLE ir-tables INTO right INDEX tb.
    ra-type = left-row_type.
    ra-length = left-row_length.
    ra-decimals = left-row_decimals.
    ra-structure = left-row_structure.
    ra-table = left-row_table.
    rb-type = right-row_type.
    rb-length = right-row_length.
    rb-decimals = right-row_decimals.
    rb-structure = right-row_structure.
    rb-table = right-row_table.
    CLEAR nested.
    IF ra-type = `structure` AND rb-type = `structure`.
      nested-a = ra-structure.
      nested-b = rb-structure.
    ELSEIF ra-type = `table` AND rb-type = `table`.
      nested-a = 0 - ra-table.
      nested-b = 0 - rb-table.
    ENDIF.
    IF nested-a <> 0.
      INSERT nested INTO TABLE seen.
      IF sy-subrc = 0.
        APPEND nested TO pairs.
      ENDIF.
      x = comparator_name( a = nested-a b = nested-b ).
      x = |{ x }(*x, *y)|.
    ELSEIF ra-type = rb-type AND ra-length = rb-length AND ra-decimals = rb-decimals.
      leaf-type = ra-type.
      leaf-decimals = ra-decimals.
      leaf-table = ra-table.
      x = order_of( ir = ir leaf = leaf a = `*x` b = `*y` ).
      IF ra-type = `f`.
        x = `abap.CompareDataFloat(*x, *y)`.
      ENDIF.
    ELSE.
      " rows of two elementary types, compared by the rules of the pair
      tva = go_type_value( ra ).
      tvb = go_type_value( rb ).
      x = |abap.MustCompare({ tva }, *x, { tvb }, *y)|.
    ENDIF.
    fn = comparator_name( a = pair-a b = pair-b ).
    tva = go_type( ra ).
    tvb = go_type( rb ).
    line = ``.
    APPEND line TO lines.
    line = |func { fn }(a *t{ ta }, b *t{ tb }) int \{|.
    APPEND line TO lines.
    line = |\treturn abap.CompareTables(a, b, func(x *{ tva }, y *{ tvb }) int \{ return { x } \})|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD comparator_name.
    DATA ta TYPE i.
    DATA tb TYPE i.

    IF a < 0.
      ta = 0 - a.
      tb = 0 - b.
      go = |cmpT{ ta }T{ tb }|.
      RETURN.
    ENDIF.
    IF a = b.
      go = |cmpS{ a }|.
    ELSE.
      go = |cmpS{ a }S{ b }|.
    ENDIF.
  ENDMETHOD.

  METHOD initial_name.
    go = |initialS{ number }|.
  ENDMETHOD.

  METHOD structure_initials.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA pair TYPE ty_pair.
    DATA pairs TYPE ty_pairs.
    DATA seen TYPE ty_pair_set.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA element TYPE zabap2g_ir=>ty_source.
    DATA index TYPE i.
    DATA number TYPE i.
    DATA fa TYPE string.
    DATA fn TYPE string.
    DATA x TYPE string.
    DATA t TYPE string.
    DATA line TYPE string.

    " a structured type as the pair of its number with itself
    LOOP AT ir-conditions INTO condition.
      IF condition-kind = `initial`.
        READ TABLE ir-sources INTO source INDEX condition-left.
        IF source-kind <> `substring` AND source-type = `structure`.
          pair-a = source-structure.
          pair-b = source-structure.
          INSERT pair INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND pair TO pairs.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDLOOP.
    " the types of their nested structures, which come after them
    WHILE index < lines( pairs ).
      index = index + 1.
      READ TABLE pairs INTO pair INDEX index.
      number = pair-a.
      fn = initial_name( number ).
      line = ``.
      APPEND line TO lines.
      line = |func { fn }(v s{ number }) bool \{|.
      APPEND line TO lines.
      x = ``.
      LOOP AT ir-components INTO component.
        IF component-structure = number.
          fa = go_field( component-name ).
          CASE component-type.
            WHEN `i` OR `int8` OR `b` OR `s` OR `f` OR `utclong`.
              " f: -0 equals 0, and a data object holds no NaN
              t = |v.{ fa } == 0|.
            WHEN `string` OR `xstring`.
              t = |v.{ fa } == ""|.
            WHEN `table`.
              t = |v.{ fa }.Lines() == 0|.
              READ TABLE ir-tables INTO table INDEX component-table.
              IF table-secondary IS NOT INITIAL.
                t = |v.{ fa }.Empty()|.
              ENDIF.
            WHEN `ref`.
              t = |v.{ fa } == nil|.
            WHEN `dref`.
              " a reference to a deleted row is not initial
              t = |v.{ fa }.IsInitial()|.
            WHEN `structure`.
              t = initial_name( component-nested ).
              t = |{ t }(v.{ fa })|.
              CLEAR pair.
              pair-a = component-nested.
              pair-b = component-nested.
              INSERT pair INTO TABLE seen.
              IF sy-subrc = 0.
                APPEND pair TO pairs.
              ENDIF.
            WHEN OTHERS.
              " c, n, d, t, x, p and the decimal floating point types by the rules of their type
              CLEAR element.
              element-type = component-type.
              element-length = component-length.
              element-decimals = component-decimals.
              t = go_type_value( element ).
              t = |abap.IsInitial({ t }, v.{ fa })|.
          ENDCASE.
          IF x IS NOT INITIAL.
            x = |{ x } && |.
          ENDIF.
          x = x && t.
        ENDIF.
      ENDLOOP.
      IF x IS INITIAL.
        x = `true`.
      ENDIF.
      line = |\treturn { x }|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDWHILE.
  ENDMETHOD.

  METHOD structure_comparators.
    DATA condition TYPE zabap2g_ir=>ty_condition.
    DATA a TYPE zabap2g_ir=>ty_source.
    DATA b TYPE zabap2g_ir=>ty_source.
    DATA pair TYPE ty_pair.
    DATA nested TYPE ty_pair.
    DATA pairs TYPE ty_pairs.
    DATA seen TYPE ty_pair_set.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA other TYPE zabap2g_ir=>ty_component.
    DATA left TYPE zabap2g_ir=>ty_components.
    DATA right TYPE zabap2g_ir=>ty_components.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA index TYPE i.
    DATA position TYPE i.
    DATA count TYPE i.
    DATA fa TYPE string.
    DATA fb TYPE string.
    DATA fn TYPE string.
    DATA x TYPE string.
    DATA line TYPE string.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA parts TYPE ty_strings.
    DATA next TYPE i.
    DATA level TYPE zabap2g_ir=>ty_level.
    DATA behind TYPE zabap2g_ir=>ty_leaves.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA compared TYPE ty_strings.
    DATA tables TYPE ty_strings.

    LOOP AT ir-conditions INTO condition.
      READ TABLE ir-sources INTO a INDEX condition-left.
      READ TABLE ir-sources INTO b INDEX condition-right.
      CLEAR pair.
      CASE condition-kind.
        WHEN `compare_structure`.
          pair-a = a-structure.
          pair-b = b-structure.
        WHEN `compare_table`.
          pair-a = 0 - a-table.
          pair-b = 0 - b-table.
        WHEN `compare_fragments`.
          pair-a = a-structure.
          IF structure_shorter( ir = ir a = a-structure b = b-structure ) = abap_true.
            pair-a = b-structure.
          ENDIF.
          pair-b = pair-a.
        WHEN `compare_field`.
          IF a-type <> `structure`.
            a = b.
          ENDIF.
          " a character-like structure is compared as a c field
          leaves = zabap2g_ir=>leaves( ir = ir structure = a-structure ).
          LOOP AT leaves INTO leaf.
            IF leaf-class <> `char`.
              pair-a = a-structure.
              pair-b = a-structure.
            ENDIF.
          ENDLOOP.
      ENDCASE.
      IF pair-a <> 0.
        INSERT pair INTO TABLE seen.
        IF sy-subrc = 0.
          APPEND pair TO pairs.
        ENDIF.
      ENDIF.
    ENDLOOP.
    " the components of a free key that are tables (row_comparisons)
    LOOP AT ir-statements INTO statement.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        IF find( val = argument-kind sub = `free ` ) <> 0 AND find( val = argument-kind sub = `object ` ) <> 0.
          CONTINUE.
        ENDIF.
        READ TABLE ir-sources INTO a INDEX argument-source.
        IF a-type = `table`.
          pair-a = 0 - a-table.
          pair-b = pair-a.
          INSERT pair INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND pair TO pairs.
          ENDIF.
        ENDIF.
      ENDWHILE.
    ENDLOOP.
    " the component of APPEND ... SORTED BY that is a table or a structure that holds tables (row_statement)
    LOOP AT ir-statements INTO statement.
      IF statement-kind <> `append`.
        CONTINUE.
      ENDIF.
      next = find( val = statement-options sub = ` sorted_by:` ).
      IF next < 0.
        CONTINUE.
      ENDIF.
      next = next + 11.
      fa = statement-options+next.
      position = find( val = fa sub = ` ` ).
      IF position >= 0.
        fa = fa+0(position).
      ENDIF.
      READ TABLE ir-sources INTO a INDEX statement-variable.
      component = zabap2g_ir=>key_component( ir = ir table = a-table path = fa ).
      CLEAR pair.
      IF component-type = `table`.
        pair-a = 0 - component-table.
        pair-b = pair-a.
      ELSEIF component-type = `structure`.
        leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
        LOOP AT leaves INTO leaf.
          IF leaf-type = `table`.
            pair-a = component-nested.
            pair-b = pair-a.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF pair-a <> 0.
        INSERT pair INTO TABLE seen.
        IF sy-subrc = 0.
          APPEND pair TO pairs.
        ENDIF.
      ENDIF.
    ENDLOOP.
    " the components of SORT ... BY that are tables or structures that hold tables (sort_table)
    LOOP AT ir-statements INTO statement.
      IF statement-kind <> `sort`.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO a INDEX statement-variable.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        CLEAR parts.
        SPLIT argument-kind AT ` ` INTO TABLE parts.
        IF lines( parts ) <> 2.
          CONTINUE.
        ENDIF.
        READ TABLE parts INTO fa INDEX 2.
        component = zabap2g_ir=>key_component( ir = ir table = a-table path = fa ).
        CLEAR pair.
        IF component-type = `table`.
          pair-a = 0 - component-table.
          pair-b = pair-a.
        ELSEIF component-type = `structure`.
          leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
          LOOP AT leaves INTO leaf.
            IF leaf-type = `table` OR leaf-type = `ref`.
              pair-a = component-nested.
              pair-b = pair-a.
            ENDIF.
          ENDLOOP.
        ENDIF.
        IF pair-a <> 0.
          INSERT pair INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND pair TO pairs.
          ENDIF.
        ENDIF.
      ENDWHILE.
    ENDLOOP.
    " the tables compared by READ TABLE … COMPARING and DELETE ADJACENT DUPLICATES (row_comparisons): the components
    " named, all of them for ALL FIELDS, the whole row of a table of tables without COMPARING
    LOOP AT ir-statements INTO statement.
      IF statement-kind <> `read` AND ( statement-kind <> `delete`
          OR find( val = statement-options sub = ` adjacent` ) < 0 ).
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO a INDEX statement-variable.
      READ TABLE ir-tables INTO table INDEX a-table.
      CLEAR compared.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        CLEAR parts.
        SPLIT argument-kind AT ` ` INTO TABLE parts.
        READ TABLE parts INTO fa INDEX 1.
        IF fa = `compare` AND lines( parts ) = 2.
          READ TABLE parts INTO fa INDEX 2.
          APPEND fa TO compared.
        ENDIF.
      ENDWHILE.
      IF compared IS INITIAL AND find( val = statement-options sub = ` compare_all` ) >= 0
          AND table-row_type = `structure`.
        leaves = zabap2g_ir=>leaves( ir = ir structure = table-row_structure ).
        LOOP AT leaves INTO leaf.
          APPEND leaf-name TO compared.
        ENDLOOP.
      ELSEIF compared IS INITIAL AND table-row_type = `table` AND ( statement-kind = `delete`
          OR find( val = statement-options sub = ` compare_all` ) >= 0 ).
        fa = `table_line`.
        APPEND fa TO compared.
      ENDIF.
      " each table among them, a component of a structure compared too
      CLEAR tables.
      LOOP AT compared INTO fa.
        component = zabap2g_ir=>key_component( ir = ir table = a-table path = fa ).
        IF component-type = `table`.
          APPEND fa TO tables.
        ELSEIF component-type = `structure`.
          leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
          LOOP AT leaves INTO leaf.
            IF leaf-type = `table` AND fa = `table_line`.
              APPEND leaf-name TO tables.
            ELSEIF leaf-type = `table`.
              fb = |{ fa }-{ leaf-name }|.
              APPEND fb TO tables.
            ENDIF.
          ENDLOOP.
        ENDIF.
      ENDLOOP.
      LOOP AT tables INTO fa.
        b = leaf_source( ir = ir table = a-table path = fa ).
        pair-a = 0 - b-table.
        pair-b = pair-a.
        INSERT pair INTO TABLE seen.
        IF sy-subrc = 0.
          APPEND pair TO pairs.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
    " the tables in the keys of control levels (same_level)
    LOOP AT ir-levels INTO level.
      CLEAR leaves.
      CLEAR behind.
      level_leaves( EXPORTING ir = ir level = level CHANGING key = leaves behind = behind ).
      LOOP AT leaves INTO leaf.
        IF leaf-type = `table`.
          a = leaf_source( ir = ir table = level-table path = leaf-name ).
          pair-a = 0 - a-table.
          pair-b = pair-a.
          INSERT pair INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND pair TO pairs.
          ENDIF.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
    " the pairs of their nested structures, which come after them
    WHILE index < lines( pairs ).
      index = index + 1.
      READ TABLE pairs INTO pair INDEX index.
      IF pair-a < 0.
        table_comparator( EXPORTING ir = ir pair = pair CHANGING pairs = pairs seen = seen lines = lines ).
        CONTINUE.
      ENDIF.
      CLEAR left.
      CLEAR right.
      LOOP AT ir-components INTO component.
        IF component-structure = pair-a.
          APPEND component TO left.
        ENDIF.
        IF component-structure = pair-b.
          APPEND component TO right.
        ENDIF.
      ENDLOOP.
      position = 0.
      LOOP AT left INTO component.
        position = position + 1.
        READ TABLE right INTO other INDEX position.
        IF component-type = `structure`.
          nested-a = component-nested.
          nested-b = other-nested.
          INSERT nested INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND nested TO pairs.
          ENDIF.
        ENDIF.
        IF component-type = `table`.
          nested-a = 0 - component-table.
          nested-b = 0 - other-table.
          INSERT nested INTO TABLE seen.
          IF sy-subrc = 0.
            APPEND nested TO pairs.
          ENDIF.
        ENDIF.
      ENDLOOP.
      fn = comparator_name( a = pair-a b = pair-b ).
      line = ``.
      APPEND line TO lines.
      line = |func { fn }(a s{ pair-a }, b s{ pair-b }) int \{|.
      APPEND line TO lines.
      count = lines( left ).
      position = 0.
      LOOP AT left INTO component.
        position = position + 1.
        READ TABLE right INTO other INDEX position.
        fa = go_field( component-name ).
        fb = go_field( other-name ).
        CASE component-type.
          WHEN `p`.
            x = |abap.CompareP(a.{ fa }, { component-decimals }, b.{ fb }, { other-decimals })|.
          WHEN `f`.
            x = |abap.CompareDataFloat(a.{ fa }, b.{ fb })|.
          WHEN `decfloat16` OR `decfloat34`.
            x = |abap.CompareDecfloat(a.{ fa }, b.{ fb })|.
          WHEN `dref`.
            x = |abap.CompareRef(a.{ fa }, b.{ fb })|.
            IF is_object( ir = ir reference = component-table ) = abap_true.
              x = |abap.CompareObject(a.{ fa }, b.{ fb })|.
            ENDIF.
          WHEN `structure`.
            x = comparator_name( a = component-nested b = other-nested ).
            x = |{ x }(a.{ fa }, b.{ fb })|.
          WHEN `table`.
            nested-a = 0 - component-table.
            nested-b = 0 - other-table.
            x = comparator_name( a = nested-a b = nested-b ).
            x = |{ x }(a.{ fa }, b.{ fb })|.
          WHEN OTHERS.
            x = |abap.Order(a.{ fa }, b.{ fb })|.
        ENDCASE.
        IF position = count.
          line = |\treturn { x }|.
          APPEND line TO lines.
        ELSE.
          line = |\tif r := { x }; r != 0 \{|.
          APPEND line TO lines.
          line = |\t\treturn r|.
          APPEND line TO lines.
          line = |\t\}|.
          APPEND line TO lines.
        ENDIF.
      ENDLOOP.
      IF count = 0.
        line = |\treturn 0|.
        APPEND line TO lines.
      ENDIF.
      line = `}`.
      APPEND line TO lines.
    ENDWHILE.
  ENDMETHOD.

  METHOD structure_from_structure.
    DATA target_leaves TYPE zabap2g_ir=>ty_leaves.
    DATA source_leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA other TYPE zabap2g_ir=>ty_leaf.
    DATA found TYPE abap_bool.
    DATA joined TYPE abap_bool.
    DATA part TYPE string.
    DATA field TYPE string.
    DATA fields TYPE string.
    DATA params TYPE string.
    DATA args TYPE string.
    DATA quote TYPE string VALUE `"`.
    DATA pad TYPE string.
    DATA count TYPE i.
    DATA fragment TYPE i.
    DATA size TYPE i.
    DATA other_size TYPE i.
    DATA from TYPE i.
    DATA to TYPE i.
    DATA unit TYPE i.
    DATA entry TYPE ty_part.
    DATA parts TYPE ty_parts.

    target_leaves = zabap2g_ir=>leaves( ir = ir structure = target-structure ).
    source_leaves = zabap2g_ir=>leaves( ir = ir structure = source-structure ).
    fragment = 0.
    LOOP AT target_leaves INTO leaf.
      " the first component of a fragment that does not line up: the source's fragment joined, cut or padded
      IF leaf-fragment <> fragment.
        fragment = leaf-fragment.
        joined = abap_false.
        found = abap_false.
        LOOP AT source_leaves INTO other.
          IF other-fragment = fragment AND other-class = leaf-class.
            found = abap_true.
          ENDIF.
        ENDLOOP.
        IF found = abap_true AND ( leaf-class = `char` OR leaf-class = `byte` )
            AND lines_up( target = target_leaves source = source_leaves fragment = fragment ) = abap_false.
          joined = abap_true.
          unit = 1.
          IF leaf-class = `char`.
            unit = 2.
          ENDIF.
          part = ``.
          LOOP AT source_leaves INTO other.
            IF other-fragment = fragment.
              IF part IS NOT INITIAL.
                part = part && ` + `.
              ENDIF.
              field = component_of( source = source name = other-name ).
              part = part && field.
            ENDIF.
          ENDLOOP.
          size = zabap2g_ir=>fragment_size( leaves = target_leaves fragment = fragment ).
          other_size = zabap2g_ir=>fragment_size( leaves = source_leaves fragment = fragment ).
          IF other_size > size.
            count = unit * size.
            part = |({ part })[:{ count }]|.
          ELSEIF other_size < size.
            count = size - other_size.
            IF leaf-class = `char`.
              pad = repeat( val = `\x00 ` occ = count ).
            ELSE.
              pad = repeat( val = `\x00` occ = count ).
            ENDIF.
            part = part && ` + ` && quote && pad && quote.
          ENDIF.
          IF params IS NOT INITIAL.
            params = params && `, `.
            args = args && `, `.
          ENDIF.
          params = |{ params }f{ fragment } string|.
          args = args && part.
        ENDIF.
      ENDIF.
      IF joined = abap_true.
        from = unit * leaf-offset.
        to = leaf-offset + leaf-size.
        to = unit * to.
        part = |f{ fragment }[{ from }:{ to }]|.
      ELSE.
        found = abap_false.
        LOOP AT source_leaves INTO other.
          IF other-fragment = leaf-fragment AND other-class = leaf-class.
            IF ( leaf-class = `char` OR leaf-class = `byte` ) AND other-offset = leaf-offset.
              found = abap_true.
              EXIT.
            ENDIF.
            " of the same type, so that invalid ABAP still gives Go that compiles; its result is undefined
            IF leaf-class <> `char` AND leaf-class <> `byte` AND other-position = leaf-position
                AND other-type = leaf-type.
              found = abap_true.
              EXIT.
            ENDIF.
          ENDIF.
        ENDLOOP.
        IF found = abap_false.
          part = blank_leaf( leaf ).
        ELSE.
          part = component_of( source = source name = other-name ).
          IF other-size > leaf-size.
            " cut: a character is two bytes of the text
            count = leaf-size.
            IF leaf-class = `char`.
              count = 2 * count.
            ENDIF.
            part = |{ part }[:{ count }]|.
          ELSEIF other-size < leaf-size.
            count = leaf-size - other-size.
            IF leaf-class = `char`.
              pad = repeat( val = `\x00 ` occ = count ).
            ELSE.
              pad = repeat( val = `\x00` occ = count ).
            ENDIF.
            part = part && ` + ` && quote && pad && quote.
          ENDIF.
        ENDIF.
      ENDIF.
      entry-name = leaf-name.
      entry-go = part.
      APPEND entry TO parts.
    ENDLOOP.
    fields = structure_literal( ir = ir structure = target-structure prefix = `` parts = parts ).
    IF params IS INITIAL.
      go = fields.
    ELSE.
      go = |func({ params }) s{ target-structure } \{ return { fields } \}({ args })|.
    ENDIF.
  ENDMETHOD.

  METHOD lines_up.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA other TYPE zabap2g_ir=>ty_leaf.
    DATA size TYPE i.
    DATA other_size TYPE i.
    DATA end TYPE i.
    DATA other_end TYPE i.
    DATA ends TYPE i.
    DATA other_ends TYPE i.
    DATA matched TYPE i.

    size = zabap2g_ir=>fragment_size( leaves = target fragment = fragment ).
    other_size = zabap2g_ir=>fragment_size( leaves = source fragment = fragment ).
    IF other_size < size.
      size = other_size.
    ENDIF.
    LOOP AT target INTO leaf.
      end = leaf-offset + leaf-size.
      IF leaf-fragment = fragment AND end < size.
        ends = ends + 1.
        LOOP AT source INTO other.
          other_end = other-offset + other-size.
          IF other-fragment = fragment AND other_end = end.
            matched = matched + 1.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
    LOOP AT source INTO other.
      other_end = other-offset + other-size.
      IF other-fragment = fragment AND other_end < size.
        other_ends = other_ends + 1.
      ENDIF.
    ENDLOOP.
    lines = abap_false.
    IF ends = matched AND ends = other_ends.
      lines = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD structure_from_text.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA part TYPE string.
    DATA fields TYPE string.
    DATA from TYPE i.
    DATA to TYPE i.
    DATA entry TYPE ty_part.
    DATA parts TYPE ty_parts.

    leaves = zabap2g_ir=>leaves( ir = ir structure = target-structure ).
    LOOP AT leaves INTO leaf.
      IF leaf-fragment = 1 AND leaf-class = `char`.
        " a character is two bytes of the text
        from = 2 * leaf-offset.
        to = leaf-offset + leaf-size.
        to = 2 * to.
        part = |t[{ from }:{ to }]|.
      ELSE.
        part = blank_leaf( leaf ).
      ENDIF.
      entry-name = leaf-name.
      entry-go = part.
      APPEND entry TO parts.
    ENDLOOP.
    fields = structure_literal( ir = ir structure = target-structure prefix = `` parts = parts ).
    go = |func(t string) s{ target-structure } \{ return { fields } \}({ text })|.
  ENDMETHOD.

  METHOD structure_literal.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA entry TYPE ty_part.
    DATA name TYPE string.
    DATA field TYPE string.
    DATA part TYPE string.
    DATA fields TYPE string.

    LOOP AT ir-components INTO component.
      IF component-structure = structure.
        name = prefix && component-name.
        IF component-type = `structure`.
          part = structure_literal( ir = ir structure = component-nested prefix = |{ name }-| parts = parts ).
        ELSE.
          part = ``.
          LOOP AT parts INTO entry.
            IF entry-name = name.
              part = entry-go.
            ENDIF.
          ENDLOOP.
        ENDIF.
        field = go_field( component-name ).
        IF fields IS NOT INITIAL.
          fields = fields && `, `.
        ENDIF.
        fields = |{ fields }{ field }: { part }|.
      ENDIF.
    ENDLOOP.
    go = |s{ structure }\{{ fields }\}|.
  ENDMETHOD.

  METHOD component_of.
    DATA plain TYPE zabap2g_ir=>ty_source.
    DATA pairs TYPE ty_strings.
    DATA pair TYPE string.
    DATA head TYPE string.
    DATA rest TYPE string.
    DATA base TYPE string.
    DATA own TYPE string.
    DATA position TYPE i.

    plain = source.
    plain-kind = `component`.
    plain-name = |{ source-name }-{ name }|.
    " of a group, the component of the structure it views
    IF source-kind = `group`.
      head = name.
      rest = ``.
      position = find( val = name sub = `-` ).
      IF position >= 0.
        head = name+0(position).
        rest = name+position.
      ENDIF.
      base = group_pairs( EXPORTING source = source CHANGING pairs = pairs ).
      LOOP AT pairs INTO pair.
        position = find( val = pair sub = `:` ).
        own = pair+0(position).
        IF own = head.
          position = position + 1.
          own = pair+position.
          plain-name = |{ base }-{ own }{ rest }|.
        ENDIF.
      ENDLOOP.
    ENDIF.
    go = go_name( plain ).
  ENDMETHOD.

  METHOD group_pairs.
    DATA words TYPE ty_strings.
    DATA word TYPE string.
    DATA index TYPE i.

    SPLIT source-value AT ` ` INTO TABLE words.
    CLEAR pairs.
    LOOP AT words INTO word.
      index = index + 1.
      IF index = 1.
        base = word.
      ELSE.
        APPEND word TO pairs.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD group_base.
    DATA plain TYPE zabap2g_ir=>ty_source.
    DATA pairs TYPE ty_strings.

    plain = source.
    plain-name = group_pairs( EXPORTING source = source CHANGING pairs = pairs ).
    plain-kind = `variable`.
    IF find( val = plain-name sub = `-` ) >= 0.
      plain-kind = `component`.
    ENDIF.
    go = go_name( plain ).
  ENDMETHOD.

  METHOD group_value.
    DATA pairs TYPE ty_strings.
    DATA pair TYPE string.
    DATA viewed TYPE string.
    DATA base TYPE string.
    DATA position TYPE i.

    base = group_pairs( EXPORTING source = source CHANGING pairs = pairs ).
    base = group_base( source ).
    READ TABLE pairs INTO pair INDEX 1.
    position = find( val = pair sub = `:` ) + 1.
    viewed = pair+position.
    viewed = go_field( viewed ).
    go = |(*abap.View[s{ source-structure }](&{ base }.{ viewed }))|.
  ENDMETHOD.

  METHOD group_scatter.
    DATA pairs TYPE ty_strings.
    DATA pair TYPE string.
    DATA own TYPE string.
    DATA viewed TYPE string.
    DATA base TYPE string.
    DATA position TYPE i.

    base = group_pairs( EXPORTING source = source CHANGING pairs = pairs ).
    base = group_base( source ).
    go = ``.
    LOOP AT pairs INTO pair.
      position = find( val = pair sub = `:` ).
      own = pair+0(position).
      own = go_field( own ).
      position = position + 1.
      viewed = pair+position.
      viewed = go_field( viewed ).
      IF go IS NOT INITIAL.
        go = go && `; `.
      ENDIF.
      go = |{ go }{ base }.{ viewed } = { value }.{ own }|.
    ENDLOOP.
  ENDMETHOD.

  METHOD blank_leaf.
    DATA quote TYPE string VALUE `"`.
    DATA pad TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.

    IF leaf-class = `char`.
      pad = repeat( val = `\x00 ` occ = leaf-size ).
      go = quote && pad && quote.
      RETURN.
    ENDIF.
    IF leaf-class = `byte`.
      pad = repeat( val = `\x00` occ = leaf-size ).
      go = quote && pad && quote.
      RETURN.
    ENDIF.
    source-type = leaf-type.
    source-length = leaf-length.
    source-decimals = leaf-decimals.
    go = go_initial( source ).
  ENDMETHOD.

  METHOD describing.
    DATA order TYPE ty_strings.
    DATA kind TYPE string.
    DATA type TYPE string.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA args TYPE string.
    DATA line TYPE string.
    DATA described TYPE zabap2g_ir=>ty_source.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA whole TYPE abap_bool.
    DATA id TYPE string.
    DATA count TYPE i.
    DATA size TYPE i.
    DATA align TYPE i.
    DATA characters TYPE i.

    " a structure, a table, a data reference and an object reference: TYPE u or v, h, l, r, the components of a structure, its length in bytes
    " with the alignment gaps, a table and a reference 8 bytes
    READ TABLE ir-sources INTO described INDEX statement-value.
    CASE described-type.
      WHEN `structure`.
        whole = abap_true.
        id = `v`.
        IF zabap2g_ir=>is_flat( ir = ir structure = described-structure ) = abap_true.
          id = `u`.
        ENDIF.
        LOOP AT ir-components INTO component.
          IF component-structure = described-structure.
            count = count + 1.
          ENDIF.
        ENDLOOP.
        zabap2g_ir=>layout( EXPORTING ir = ir structure = described-structure CHANGING size = size align = align ).
      WHEN `table`.
        whole = abap_true.
        id = `h`.
        size = 8.
      WHEN `dref`.
        whole = abap_true.
        id = `l`.
        IF is_object( ir = ir reference = described-table ) = abap_true.
          id = `r`.
        ENDIF.
        size = 8.
      WHEN OTHERS.
        type = type_value( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    ENDCASE.
    " a flat character-like structure, the only one the lowering takes IN CHARACTER MODE, has no alignment gaps: 2
    " bytes to a character
    IF whole = abap_true AND find( val = statement-options sub = ` character ` ) <> -1.
      characters = 0.
      WHILE characters + characters < size.
        characters = characters + 1.
      ENDWHILE.
      size = characters.
    ENDIF.
    APPEND `components` TO order.
    APPEND `length` TO order.
    APPEND `type` TO order.
    APPEND `decimals` TO order.
    LOOP AT order INTO kind.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        IF argument-kind <> kind.
          CONTINUE.
        ENDIF.
        CASE argument-kind.
          WHEN `components`.
            args = |abap.TypeI, int32({ count })|.
          WHEN `type`.
            IF whole = abap_true.
              args = |abap.TypeC(1), abap.FromUTF8("{ id }")|.
            ELSE.
              args = |abap.TypeC(1), abap.FromUTF8(abap.TypeID({ type }))|.
            ENDIF.
          WHEN `length`.
            IF whole = abap_true.
              args = |abap.TypeI, int32({ size })|.
            ELSEIF find( val = statement-options sub = ` character ` ) <> -1.
              args = |abap.TypeI, abap.MustFieldLength({ type }, true)|.
            ELSE.
              args = |abap.TypeI, abap.MustFieldLength({ type }, false)|.
            ENDIF.
          WHEN OTHERS.
            IF whole = abap_true.
              args = `abap.TypeI, int32(0)`.
            ELSE.
              args = |abap.TypeI, abap.FieldDecimals({ type })|.
            ENDIF.
        ENDCASE.
        line = store( EXPORTING ir = ir target = argument-source fn = `DescribeMove` args = args CHANGING state = state ).
        APPEND line TO lines.
      ENDWHILE.
    ENDLOOP.
  ENDMETHOD.

  METHOD store.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA to TYPE string.
    DATA set TYPE string.

    READ TABLE ir-sources INTO target_source INDEX target.
    IF target_source-kind = `variable` OR target_source-kind = `component`.
      name = go_name( target_source ).
      to = go_type_value( target_source ).
      go = |abap.{ fn }(&{ name }, { args }, { to })|.
      RETURN.
    ENDIF.
    set = assign( EXPORTING ir = ir target = target value = `r` CHANGING state = state ).
    to = type_value( EXPORTING ir = ir id = target CHANGING state = state ).
    go = |abap.{ fn }To(func(r string) \{ { set } \}, { args }, { to })|.
  ENDMETHOD.

  METHOD expr.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA argument TYPE zabap2g_ir=>ty_expression.
    DATA entry TYPE ty_temporary.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA name TYPE string.

    READ TABLE state-taken INTO entry WITH TABLE KEY source = id.
    IF sy-subrc = 0.
      go = entry-name.
      RETURN.
    ENDIF.
    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        a = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Operand({ a }, { b })|.
      WHEN `strlen`.
        a = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Strlen({ a }, { b })|.
      WHEN `numofchar`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Operand(abap.TypeI, abap.Numofchar({ b }))|.
      WHEN `charlen`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Operand(abap.TypeI, abap.Charlen({ b }))|.
      WHEN `xstrlen`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Operand(abap.TypeI, abap.Xstrlen({ b }))|.
      WHEN `lines`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Operand(abap.TypeI, { b }.Lines())|.
      WHEN `binary`.
        CASE row-op.
          WHEN `+`.
            name = `OpAdd`.
          WHEN `-`.
            name = `OpSubtract`.
          WHEN `*`.
            name = `OpMultiply`.
          WHEN `/`.
            name = `OpDivide`.
          WHEN `DIV`.
            name = `OpDiv`.
          WHEN `MOD`.
            name = `OpMod`.
          WHEN `**`.
            name = `OpPower`.
          WHEN OTHERS.
            internal_error( |operator { row-op } is not emitted| ).
        ENDCASE.
        a = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = expr( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |abap.Binary(abap.{ name }, { a }, { b })|.
      WHEN `unary`.
        CASE row-op.
          WHEN `-`.
            name = `Negate`.
          WHEN `abs`.
            name = `Abs`.
          WHEN `sign`.
            name = `Sign`.
          WHEN `ceil`.
            name = `Ceil`.
          WHEN `floor`.
            name = `Floor`.
          WHEN `trunc`.
            name = `Trunc`.
          WHEN `frac`.
            name = `Frac`.
          WHEN `sqrt`.
            name = `Sqrt`.
          WHEN `exp`.
            name = `Exp`.
          WHEN `log`.
            name = `Log`.
          WHEN `log10`.
            name = `Log10`.
          WHEN `sin`.
            name = `Sin`.
          WHEN `cos`.
            name = `Cos`.
          WHEN `tan`.
            name = `Tan`.
          WHEN `asin`.
            name = `Asin`.
          WHEN `acos`.
            name = `Acos`.
          WHEN `atan`.
            name = `Atan`.
          WHEN `sinh`.
            name = `Sinh`.
          WHEN `cosh`.
            name = `Cosh`.
          WHEN `tanh`.
            name = `Tanh`.
          WHEN OTHERS.
            internal_error( |function { row-op } is not emitted| ).
        ENDCASE.
        a = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
        go = |abap.{ name }({ a })|.
      WHEN `ipow`.
        a = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = expr( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |abap.Ipow({ a }, { b })|.
      WHEN `round` OR `rescale`.
        " round( val = x dec = n mode = m ) is abap.Round(x, false, n, m), mode nil for commercial rounding
        a = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = arguments( EXPORTING ir = ir id = row-right CHANGING state = state ).
        IF row-kind = `round`.
          name = `Round`.
        ELSE.
          name = `Rescale`.
        ENDIF.
        READ TABLE ir-expressions INTO argument INDEX row-right.
        IF argument-right = 0.
          b = |{ b }, nil|.
        ENDIF.
        IF row-op = `prec`.
          go = |abap.{ name }({ a }, true, { b })|.
        ELSE.
          go = |abap.{ name }({ a }, false, { b })|.
        ENDIF.
      WHEN `nmax`.
        a = arguments( EXPORTING ir = ir id = row-left CHANGING state = state ).
        go = |abap.Nmax({ a })|.
      WHEN `nmin`.
        a = arguments( EXPORTING ir = ir id = row-left CHANGING state = state ).
        go = |abap.Nmin({ a })|.
      WHEN OTHERS.
        internal_error( |expression { row-kind } is not emitted| ).
    ENDCASE.
  ENDMETHOD.

  METHOD calculated.
    DATA pair TYPE abap_bool.
    DATA value TYPE string.

    go = static_calculation( EXPORTING ir = ir id = id target = target CHANGING state = state pair = pair ).
    IF go IS NOT INITIAL.
      IF pair = abap_true.
        go = |abap.Must({ go })|.
      ENDIF.
      RETURN.
    ENDIF.
    value = expr( EXPORTING ir = ir id = id CHANGING state = state ).
    go = |abap.MustCalculate[{ go_type( target ) }]({ value }, { go_type_value( target ) })|.
  ENDMETHOD.

  METHOD static_calculation.
    DATA rank TYPE i.
    DATA static TYPE abap_bool.
    DATA value TYPE string.
    DATA from TYPE string.
    DATA to TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.

    pair = abap_false.
    rank = zabap2g_ir=>type_rank( target-type ).
    IF rank = 0.
      RETURN.
    ENDIF.
    static = abap_true.
    zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = id CHANGING rank = rank static = static ).
    IF static = abap_false.
      RETURN.
    ENDIF.
    IF rank = 3 AND integer_calculation( ir = ir id = id target = target ) = abap_true.
      value = static_expr( EXPORTING ir = ir id = id rank = 2 CHANGING state = state ).
      pair = abap_true.
      to = go_type_value( target ).
      go = |abap.ResultIntP{ kind_name( target-type ) }({ value }, { to })|.
      RETURN.
    ENDIF.
    IF rank = 3.
      value = p_calculation( EXPORTING ir = ir id = id CHANGING state = state ).
      pair = abap_true.
      to = go_type_value( target ).
      go = |abap.ResultP{ kind_name( target-type ) }({ value }, { to })|.
      RETURN.
    ENDIF.
    value = static_expr( EXPORTING ir = ir id = id rank = rank CHANGING state = state ).
    IF rank = 5.
      " a value of type abap.Decimal, moved into the field by the result cell of decfloat34
      pair = abap_true.
      to = go_type_value( target ).
      go = |abap.ResultDecfloat34{ kind_name( target-type ) }({ value }, { to })|.
      RETURN.
    ENDIF.
    source = rank_source( rank ).
    IF target-type = source-type.
      go = value.
      RETURN.
    ENDIF.
    pair = abap_true.
    " an int8 result outside the range of an i result field and an f result in an int8 result field do not go
    " through their cells
    IF rank = 2 AND target-type = `i`.
      go = |abap.ResultInt8I({ value })|.
      RETURN.
    ENDIF.
    IF rank = 4 AND target-type = `int8`.
      go = |abap.ResultFInt8({ value })|.
      RETURN.
    ENDIF.
    from = go_type_value( source ).
    to = go_type_value( target ).
    go = go_cell( source = source target = target value = value from = from to = to ).
  ENDMETHOD.

  METHOD integer_calculation.
    DATA digits TYPE i.
    DATA decimals TYPE i.
    DATA bounded TYPE abap_bool.
    DATA product TYPE abap_bool.

    ok = abap_false.
    IF target-type <> `p` AND target-type <> `c` AND target-type <> `n` AND target-type <> `string`.
      RETURN.
    ENDIF.
    product = abap_true.
    IF target-type = `string`.
      product = abap_false.
    ENDIF.
    ok = abap_true.
    integer_operations( EXPORTING ir = ir id = id product = product CHANGING ok = ok ).
    IF ok = abap_false.
      RETURN.
    ENDIF.
    digits = 0.
    decimals = 0.
    bounded = abap_true.
    p_bounds( EXPORTING ir = ir id = id CHANGING digits = digits decimals = decimals bounded = bounded ).
    IF bounded = abap_false OR digits > 18 OR decimals <> 0.
      ok = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD integer_operations.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE i.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        IF source-kind = `substring` OR source-kind = `function` OR source-kind = `result`.
          ok = abap_false.
        ENDIF.
        IF source-type <> `i` AND source-type <> `b` AND source-type <> `s`.
          ok = abap_false.
        ENDIF.
      WHEN `strlen` OR `numofchar` OR `charlen` OR `xstrlen` OR `lines`.
      WHEN `binary`.
        CASE row-op.
          WHEN `+` OR `-` OR `DIV` OR `MOD`.
          WHEN `*`.
            IF product = abap_false.
              ok = abap_false.
            ENDIF.
          WHEN OTHERS.
            ok = abap_false.
        ENDCASE.
        integer_operations( EXPORTING ir = ir id = row-left product = product CHANGING ok = ok ).
        integer_operations( EXPORTING ir = ir id = row-right product = product CHANGING ok = ok ).
      WHEN `unary`.
        CASE row-op.
          WHEN `-` OR `abs` OR `sign` OR `ceil` OR `floor` OR `trunc` OR `frac`.
          WHEN OTHERS.
            ok = abap_false.
        ENDCASE.
        integer_operations( EXPORTING ir = ir id = row-left product = product CHANGING ok = ok ).
      WHEN `nmax` OR `nmin`.
        argument = row-left.
        WHILE argument <> 0.
          READ TABLE ir-expressions INTO row INDEX argument.
          integer_operations( EXPORTING ir = ir id = row-left product = product CHANGING ok = ok ).
          argument = row-right.
        ENDWHILE.
      WHEN OTHERS.
        ok = abap_false.
    ENDCASE.
  ENDMETHOD.

  METHOD p_calculation.
    DATA receiver TYPE string.
    DATA digits TYPE i.
    DATA decimals TYPE i.
    DATA bounded TYPE abap_bool.

    receiver = state-p_receiver.
    digits = 0.
    decimals = 0.
    bounded = abap_true.
    p_bounds( EXPORTING ir = ir id = id CHANGING digits = digits decimals = decimals bounded = bounded ).
    IF bounded = abap_true AND digits <= 31.
      state-p_receiver = `abap.P31`.
    ELSE.
      state-p_receiver = `pc`.
    ENDIF.
    go = static_expr( EXPORTING ir = ir id = id rank = 3 CHANGING state = state ).
    IF state-p_receiver = `pc`.
      go = |abap.CalculateP(func(pc abap.PCalc) abap.PInterim \{ return { go } \})|.
    ENDIF.
    state-p_receiver = receiver.
  ENDMETHOD.

  METHOD rank_source.
    CASE rank.
      WHEN 1.
        source-type = `i`.
      WHEN 2.
        source-type = `int8`.
      WHEN OTHERS.
        source-type = `f`.
    ENDCASE.
  ENDMETHOD.

  METHOD static_expr.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA exponent TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_expression.
    DATA suffix TYPE string.
    DATA name TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA mode TYPE string.
    DATA widen TYPE abap_bool.

    target = rank_source( rank ).
    CASE rank.
      WHEN 1.
        suffix = `I`.
      WHEN 2.
        suffix = `Int8`.
      WHEN 3.
        suffix = ``.
      WHEN 4.
        suffix = `F`.
      WHEN OTHERS.
        suffix = `Decfloat34`.
    ENDCASE.
    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        IF rank = 3 OR rank = 5.
          a = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
          go = decimal_operand( source = source a = a b = b rank = rank ).
        ELSEIF source-type = target-type.
          go = b.
        ELSEIF source-type = `i` OR source-type = `b` OR source-type = `s`
            OR ( source-type = `int8` AND rank = 4 ).
          " an integer into a wider integer or into f, exact
          go = |{ go_type( target ) }({ b })|.
        ELSE.
          a = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
          name = go_type_value( target ).
          go = go_cell( source = source target = target value = b from = a to = name ).
          go = |abap.Must({ go })|.
        ENDIF.
      WHEN `strlen`.
        a = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.StrlenOf({ a }, { b })|.
        widen = abap_true.
      WHEN `numofchar`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Numofchar({ b })|.
        widen = abap_true.
      WHEN `charlen`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Charlen({ b })|.
        widen = abap_true.
      WHEN `xstrlen`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |abap.Xstrlen({ b })|.
        widen = abap_true.
      WHEN `lines`.
        b = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        go = |{ b }.Lines()|.
        widen = abap_true.
      WHEN `binary`.
        CASE row-op.
          WHEN `+`.
            name = `Add`.
          WHEN `-`.
            name = `Subtract`.
          WHEN `*`.
            name = `Multiply`.
          WHEN `/`.
            name = `Divide`.
          WHEN `DIV`.
            name = `Div`.
          WHEN `MOD`.
            name = `Mod`.
          WHEN `**`.
            name = `Power`.
          WHEN OTHERS.
            internal_error( |operator { row-op } is not emitted| ).
        ENDCASE.
        a = static_expr( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        b = static_expr( EXPORTING ir = ir id = row-right rank = rank CHANGING state = state ).
        IF rank = 3.
          go = |{ state-p_receiver }.{ name }({ a }, { b })|.
        ELSE.
          go = |abap.{ name }{ suffix }({ a }, { b })|.
        ENDIF.
      WHEN `unary`.
        CASE row-op.
          WHEN `-`.
            name = `Negate`.
          WHEN `abs`.
            name = `Abs`.
          WHEN `sign`.
            name = `Sign`.
          WHEN `ceil`.
            name = `Ceil`.
          WHEN `floor`.
            name = `Floor`.
          WHEN `trunc`.
            name = `Trunc`.
          WHEN `frac`.
            name = `Frac`.
          WHEN `sqrt`.
            name = `Sqrt`.
          WHEN `exp`.
            name = `Exp`.
          WHEN `log`.
            name = `Log`.
          WHEN `log10`.
            name = `Log10`.
          WHEN `sin`.
            name = `Sin`.
          WHEN `cos`.
            name = `Cos`.
          WHEN `tan`.
            name = `Tan`.
          WHEN `asin`.
            name = `Asin`.
          WHEN `acos`.
            name = `Acos`.
          WHEN `atan`.
            name = `Atan`.
          WHEN `sinh`.
            name = `Sinh`.
          WHEN `cosh`.
            name = `Cosh`.
          WHEN `tanh`.
            name = `Tanh`.
          WHEN OTHERS.
            internal_error( |function { row-op } is not emitted| ).
        ENDCASE.
        a = static_expr( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        IF rank = 3.
          go = |{ state-p_receiver }.Unary(abap.Fn{ name }, { a })|.
        ELSE.
          go = |abap.Unary{ suffix }(abap.Fn{ name }, { a })|.
        ENDIF.
      WHEN `ipow`.
        " the base, then the exponent, calculated on its own as for an i result field
        a = static_expr( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        exponent-type = `i`.
        b = calculated( EXPORTING ir = ir id = row-right target = exponent CHANGING state = state ).
        IF rank = 3.
          go = |{ state-p_receiver }.Ipow({ a }, { b })|.
        ELSE.
          go = |abap.Ipow{ suffix }({ a }, { b })|.
        ENDIF.
      WHEN `round` OR `rescale`.
        " val, then mode, then dec or prec, in the order of the generic path; a decfloat34 calculation
        a = static_expr( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        READ TABLE ir-expressions INTO argument INDEX row-right.
        b = integer_argument( EXPORTING ir = ir id = argument-left CHANGING state = state ).
        IF argument-right = 0.
          mode = `abap.RoundHalfUp`.
        ELSE.
          READ TABLE ir-expressions INTO argument INDEX argument-right.
          mode = integer_argument( EXPORTING ir = ir id = argument-left CHANGING state = state ).
          mode = |abap.RoundingMode({ mode })|.
        ENDIF.
        IF row-kind = `round`.
          name = `Round`.
        ELSE.
          name = `Rescale`.
        ENDIF.
        IF row-op = `prec`.
          go = |abap.{ name }Decfloat34({ a }, { mode }, true, { b })|.
        ELSE.
          go = |abap.{ name }Decfloat34({ a }, { mode }, false, { b })|.
        ENDIF.
      WHEN `nmax` OR `nmin`.
        a = static_arguments( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        IF row-kind = `nmax`.
          name = `Nmax`.
        ELSE.
          name = `Nmin`.
        ENDIF.
        IF rank = 3.
          go = |{ state-p_receiver }.{ name }({ a })|.
        ELSE.
          go = |abap.{ name }{ suffix }({ a })|.
        ENDIF.
      WHEN OTHERS.
        internal_error( |expression { row-kind } has no static form| ).
    ENDCASE.
    IF widen = abap_true AND rank = 3.
      go = |abap.IntOperand(int64({ go }))|.
    ELSEIF widen = abap_true AND rank = 5.
      go = |abap.IntOperandDecfloat34(int64({ go }))|.
    ELSEIF widen = abap_true AND rank <> 1.
      go = |{ go_type( target ) }({ go })|.
    ENDIF.
  ENDMETHOD.

  METHOD static_arguments.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA next TYPE i.
    DATA text TYPE string.

    go = ``.
    next = id.
    WHILE next <> 0.
      READ TABLE ir-expressions INTO row INDEX next.
      text = static_expr( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
      IF go IS INITIAL.
        go = text.
      ELSE.
        go = |{ go }, { text }|.
      ENDIF.
      next = row-right.
    ENDWHILE.
  ENDMETHOD.

  METHOD integer_argument.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA integer TYPE zabap2g_ir=>ty_source.
    DATA from TYPE string.
    DATA value TYPE string.

    integer-type = `i`.
    READ TABLE ir-expressions INTO row INDEX id.
    IF row-kind <> `operand`.
      go = calculated( EXPORTING ir = ir id = id target = integer CHANGING state = state ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX row-source.
    value = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
    IF source-type = `i` AND source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      go = value.
      RETURN.
    ENDIF.
    from = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
    IF source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      go = go_cell( source = source target = integer value = value from = from to = `abap.TypeI` ).
    ENDIF.
    IF go IS NOT INITIAL.
      go = |abap.Must({ go })|.
    ELSE.
      go = |abap.MustConvert[int32]({ from }, { value }, abap.TypeI)|.
    ENDIF.
  ENDMETHOD.

  METHOD decimal_operand.
    DATA integer TYPE zabap2g_ir=>ty_source.
    DATA decfloat TYPE zabap2g_ir=>ty_source.
    DATA value TYPE string.

    CASE source-type.
      WHEN `i` OR `b` OR `s`.
        IF rank = 3.
          go = |abap.IntOperand(int64({ b }))|.
        ELSE.
          go = |abap.IntOperandDecfloat34(int64({ b }))|.
        ENDIF.
      WHEN `int8`.
        IF rank = 3.
          go = |abap.IntOperand({ b })|.
        ELSE.
          go = |abap.IntOperandDecfloat34({ b })|.
        ENDIF.
      WHEN OTHERS.
        IF rank = 3.
          CASE source-type.
            WHEN `p`.
              go = |abap.PackedOperand({ b }, { source-decimals })|.
            WHEN `c` OR `n` OR `string`.
              go = |abap.TextOperand({ b })|.
            WHEN OTHERS.
              " d, t, x and xstring go into i first
              integer-type = `i`.
              value = go_cell( source = source target = integer value = b from = a to = `abap.TypeI` ).
              go = |abap.IntOperand(int64(abap.Must({ value })))|.
          ENDCASE.
        ELSEIF source-type = `decfloat34`.
          go = |abap.DecfloatOperand({ b })|.
        ELSEIF source-type = `f`.
          go = |abap.FOperandDecfloat34({ b })|.
        ELSE.
          decfloat-type = `decfloat34`.
          value = go_cell( source = source target = decfloat value = b from = a to = `abap.TypeDecfloat34` ).
          go = |abap.DecfloatOperand(abap.Must({ value }))|.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD p_bounds.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA left_digits TYPE i.
    DATA left_decimals TYPE i.
    DATA right_digits TYPE i.
    DATA right_decimals TYPE i.
    DATA next TYPE i.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        CASE source-type.
          WHEN `p`.
            digits = 2 * source-length - 1 - source-decimals.
            decimals = source-decimals.
          WHEN `int8`.
            digits = 19.
            decimals = 0.
          WHEN `c` OR `n` OR `string`.
            " a number of at most 31 digits (pText), anywhere around the point
            digits = 31.
            decimals = 31.
          WHEN OTHERS.
            " i, b, s and what goes into i first
            digits = 10.
            decimals = 0.
        ENDCASE.
      WHEN `strlen` OR `numofchar` OR `charlen` OR `xstrlen` OR `lines`.
        digits = 10.
        decimals = 0.
      WHEN `binary`.
        p_bounds( EXPORTING ir = ir id = row-left
                  CHANGING digits = left_digits decimals = left_decimals bounded = bounded ).
        p_bounds( EXPORTING ir = ir id = row-right
                  CHANGING digits = right_digits decimals = right_decimals bounded = bounded ).
        CASE row-op.
          WHEN `+` OR `-`.
            digits = nmax( val1 = left_digits val2 = right_digits ) + 1.
            decimals = nmax( val1 = left_decimals val2 = right_decimals ).
          WHEN `*`.
            digits = left_digits + right_digits + 1.
            decimals = left_decimals + right_decimals + 1.
          WHEN `/` OR `DIV`.
            " the smallest divisor that is not zero is one in its last decimal; a quotient has 31 digits after its
            " first one, so it has no such bound and makes a quotient it divides unbounded
            digits = left_digits + right_decimals + 1.
            IF row-op = `DIV`.
              decimals = 0.
            ELSE.
              decimals = 999.
            ENDIF.
          WHEN `MOD`.
            digits = right_digits.
            decimals = nmax( val1 = left_decimals val2 = right_decimals ).
          WHEN OTHERS.
            bounded = abap_false.
        ENDCASE.
      WHEN `unary`.
        p_bounds( EXPORTING ir = ir id = row-left CHANGING digits = digits decimals = decimals bounded = bounded ).
        CASE row-op.
          WHEN `-` OR `abs`.
          WHEN `sign`.
            digits = 1.
            decimals = 0.
          WHEN `ceil` OR `floor` OR `trunc`.
            digits = digits + 1.
            decimals = 0.
          WHEN `frac`.
            digits = 0.
          WHEN OTHERS.
            bounded = abap_false.
        ENDCASE.
      WHEN `nmax` OR `nmin`.
        " one of the arguments, as it is
        digits = 0.
        decimals = 0.
        next = row-left.
        WHILE next <> 0.
          READ TABLE ir-expressions INTO row INDEX next.
          left_digits = 0.
          left_decimals = 0.
          p_bounds( EXPORTING ir = ir id = row-left
                    CHANGING digits = left_digits decimals = left_decimals bounded = bounded ).
          digits = nmax( val1 = digits val2 = left_digits ).
          decimals = nmax( val1 = decimals val2 = left_decimals ).
          next = row-right.
        ENDWHILE.
      WHEN OTHERS.
        bounded = abap_false.
    ENDCASE.
  ENDMETHOD.

  METHOD kind_name.
    CASE type.
      WHEN `c`.
        kind = `C`.
      WHEN `n`.
        kind = `N`.
      WHEN `d`.
        kind = `D`.
      WHEN `t`.
        kind = `T`.
      WHEN `string`.
        kind = `String`.
      WHEN `x`.
        kind = `X`.
      WHEN `xstring`.
        kind = `XString`.
      WHEN `i`.
        kind = `I`.
      WHEN `int8`.
        kind = `Int8`.
      WHEN `b`.
        kind = `B`.
      WHEN `s`.
        kind = `S`.
      WHEN `p`.
        kind = `P`.
      WHEN `f`.
        kind = `F`.
      WHEN `decfloat16`.
        kind = `Decfloat16`.
      WHEN `decfloat34`.
        kind = `Decfloat34`.
      WHEN `utclong`.
        kind = `Utclong`.
      WHEN OTHERS.
        kind = ``.
    ENDCASE.
  ENDMETHOD.

  METHOD arguments.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA next TYPE i.
    DATA text TYPE string.

    go = ``.
    next = id.
    WHILE next <> 0.
      READ TABLE ir-expressions INTO row INDEX next.
      text = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
      IF go IS INITIAL.
        go = text.
      ELSE.
        go = |{ go }, { text }|.
      ENDIF.
      next = row-right.
    ENDWHILE.
  ENDMETHOD.

  METHOD hoist_expr.
    " the calls first: what they change counts for every operand
    IF has_table_function( ir = ir id = id ) = abap_true.
      hoist_calls( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
    ENDIF.
    hoist_operands( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD hoist_operands.
    DATA row TYPE zabap2g_ir=>ty_expression.

    READ TABLE state-taken WITH TABLE KEY source = id TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand` OR `strlen` OR `numofchar` OR `charlen` OR `xstrlen` OR `lines`.
        hoist( EXPORTING ir = ir id = row-source CHANGING state = state lines = lines ).
      WHEN `binary` OR `ipow`.
        hoist_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        hoist_operands( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
      WHEN `unary` OR `nmax` OR `nmin`.
        hoist_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
      WHEN `round` OR `rescale` OR `argument`.
        hoist_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        IF row-right <> 0.
          hoist_operands( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD relational.
    DATA joined TYPE string.

    fn = go.
    IF lines( hoisted ) > 0.
      joined = concat_lines_of( table = hoisted sep = `; ` ).
      fn = |func() bool \{ { joined }; return { go } \}()|.
    ENDIF.
  ENDMETHOD.

  METHOD case_statement.
    DATA operand TYPE zabap2g_ir=>ty_source.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA function TYPE string.
    DATA name TYPE string.
    DATA off TYPE string.
    DATA len TYPE string.
    DATA type_value TYPE string.
    DATA base_name TYPE string.
    DATA has_length TYPE string.
    DATA line TYPE string.
    DATA after TYPE string.

    READ TABLE ir-sources INTO operand INDEX statement-value.
    READ TABLE ir-lists INTO entry INDEX statement-body.
    after = ``.
    IF entry-first <> 0 AND operand-kind = `substring`.
      READ TABLE ir-sources INTO base INDEX operand-base.
      IF base-type <> `string` AND base-type <> `xstring`.
        name = temporary( id = statement-value state = state ).
        " a bound not given is the constant 0
        off = `0`.
        IF operand-offset <> 0.
          off = to_i( EXPORTING ir = ir id = operand-offset CHANGING state = state ).
        ENDIF.
        len = `0`.
        IF operand-sub_length <> 0.
          len = to_i( EXPORTING ir = ir id = operand-sub_length CHANGING state = state ).
        ENDIF.
        line = |{ name }Off, { name }Len := int32({ off }), int32({ len })|.
        APPEND line TO lines.
        type_value = go_type_value( base ).
        base_name = subfield_base( EXPORTING ir = ir base = base CHANGING state = state ).
        function = subfield_function( ir = ir base = base ).
        has_length = `false`.
        IF operand-sub_length <> 0.
          has_length = `true`.
        ENDIF.
        after = |abap.{ function }({ type_value }, { base_name }, { name }Off, { name }Len, { has_length })|.
        after = |{ name }T, { name } = { after }|.
      ENDIF.
    ENDIF.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = lines ).
    IF after IS NOT INITIAL.
      APPEND after TO lines.
    ENDIF.
    branches( EXPORTING ir = ir statement = statement CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD branches.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA comparison TYPE zabap2g_ir=>ty_condition.
    DATA next TYPE i.
    DATA value TYPE i.
    DATA go TYPE string.
    DATA part TYPE string.
    DATA line TYPE string.
    DATA body TYPE ty_strings.

    IF statement-branches = 0.
      IF statement-otherwise <> 0.
        block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = lines ).
      ENDIF.
      RETURN.
    ENDIF.
    next = statement-branches.
    WHILE next <> 0.
      READ TABLE ir-branches INTO branch INDEX next.
      IF statement-kind = `if`.
        go = condition( EXPORTING ir = ir id = branch-condition CHANGING state = state ).
      ELSE.
        " the values of a WHEN, each compared with the operand
        go = ``.
        value = branch-condition.
        WHILE value <> 0.
          part = condition( EXPORTING ir = ir id = value CHANGING state = state ).
          IF value = branch-condition.
            go = part.
          ELSE.
            go = |{ go } \|\| { part }|.
          ENDIF.
          READ TABLE ir-conditions INTO comparison INDEX value.
          value = comparison-next.
        ENDWHILE.
      ENDIF.
      IF next = statement-branches.
        line = |if { go } \{|.
      ELSE.
        line = |\} else if { go } \{|.
      ENDIF.
      APPEND line TO lines.
      CLEAR body.
      block( EXPORTING ir = ir list = branch-body CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      next = branch-next.
    ENDWHILE.
    IF statement-otherwise <> 0.
      line = `} else {`.
      APPEND line TO lines.
      CLEAR body.
      block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD loop.
    DATA entry TYPE ty_loop.
    DATA index TYPE i.
    DATA inner TYPE ty_strings.
    DATA pass TYPE ty_strings.
    DATA line TYPE string.

    state-labels = state-labels + 1.
    " what loop_at gives of a LOOP AT
    entry = state-entry.
    CLEAR state-entry.
    entry-number = state-labels.
    entry-used = abap_false.
    entry-depth = state-escape_depth.
    IF sets_index = abap_true.
      entry-restore = |session.Sy.Index = saved{ entry-number }|.
    ENDIF.
    APPEND entry TO state-loops.
    index = lines( state-loops ).
    inner = start.
    block( EXPORTING ir = ir list = body CHANGING state = state lines = inner ).
    READ TABLE state-loops INTO entry INDEX index.
    DELETE state-loops INDEX index.

    line = `{`.
    APPEND line TO lines.
    IF sets_index = abap_true.
      line = |\tsaved{ entry-number } := session.Sy.Index|.
      APPEND line TO lines.
    ENDIF.
    add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
    IF entry-used = abap_true.
      line = |\tloop{ entry-number }:|.
      APPEND line TO lines.
    ENDIF.
    line = |\tfor { head } \{|.
    APPEND line TO lines.
    IF sets_index = abap_true.
      line = `session.Sy.Index = pass`.
      APPEND line TO pass.
    ENDIF.
    LOOP AT inner INTO line.
      APPEND line TO pass.
    ENDLOOP.
    add_lines( EXPORTING more = pass prefix = |\t\t| CHANGING lines = lines ).
    line = |\t\}|.
    APPEND line TO lines.
    IF sets_index = abap_true.
      line = |\t{ entry-restore }|.
      APPEND line TO lines.
    ENDIF.
    add_lines( EXPORTING more = after prefix = |\t| CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD read_table.
    DATA owner TYPE string.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA key_source TYPE zabap2g_ir=>ty_source.
    DATA searched TYPE zabap2g_ir=>ty_statement.
    DATA work TYPE zabap2g_ir=>ty_source.
    DATA found_row TYPE zabap2g_ir=>ty_source.
    DATA moved TYPE zabap2g_ir=>ty_source.
    DATA place TYPE string.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA body TYPE ty_strings.
    DATA free TYPE ty_strings.
    DATA whole TYPE ty_strings.
    DATA objects TYPE ty_strings.
    DATA keys TYPE ty_strings.
    DATA prefix TYPE ty_strings.
    DATA others TYPE ty_strings.
    DATA compared TYPE ty_strings.
    DATA transported TYPE ty_strings.
    DATA comparisons TYPE ty_strings.
    DATA parts TYPE ty_strings.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA next TYPE i.
    DATA count TYPE i.
    DATA position TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA go TYPE string.
    DATA type TYPE string.
    DATA value TYPE string.
    DATA call TYPE string.
    DATA match TYPE string.
    DATA order TYPE string.
    DATA item TYPE string.
    DATA path TYPE string.
    DATA kind TYPE string.
    DATA name TYPE string.
    DATA target TYPE string.
    DATA line TYPE string.
    DATA hashed TYPE string VALUE `false`.
    DATA missing TYPE string.
    DATA all_named TYPE abap_bool.
    DATA found TYPE abap_bool.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    row_type-type = table_type-row_type.
    row_type-length = table_type-row_length.
    row_type-decimals = table_type-row_decimals.
    row_type-structure = table_type-row_structure.
    row_type-table = table_type-row_table.
    type = go_type( row_type ).
    IF table_type-kind = `hashed`.
      hashed = `true`.
    ENDIF.
    line = `{`.
    APPEND line TO lines.
    " a table that a table expression gives is searched once
    IF find( val = table-name sub = `%line` ) = 0 OR find( val = table-name sub = `%value` ) = 0.
      IF find( val = statement-options sub = ` function optional` ) >= 0.
        missing = `nil`.
      ELSEIF find( val = statement-options sub = ` function exists` ) >= 0.
        missing = `false`.
      ELSEIF find( val = statement-options sub = ` function tabix` ) >= 0.
        missing = `0`.
      ENDIF.
      IF missing IS NOT INITIAL.
        " with OPTIONAL or DEFAULT, and in line_exists( ) and line_index( ), a row in front that is missing ends the
        " search of the chain
        name = line_name( table-name ).
        line = |\tbefore := { name }()|.
        APPEND line TO lines.
        line = `	if before == nil {`.
        APPEND line TO lines.
        line = |\t\treturn { missing }|.
        APPEND line TO lines.
        line = `	}`.
        APPEND line TO lines.
        name = |{ name }()|.
        go = replace( val = go sub = name with = `before` ).
      ELSEIF find( val = statement-options sub = ` function assign` ) >= 0.
        " behind ASSIGN the row in front may be missing, which ends the search of the chain
        name = line_name( table-name ).
        line = |\tbefore := { name }()|.
        APPEND line TO lines.
        line = `	if before.P == nil {`.
        APPEND line TO lines.
        line = |\t\treturn abap.RefOf[{ type }]\{\}|.
        APPEND line TO lines.
        line = `	}`.
        APPEND line TO lines.
        name = |{ name }()|.
        go = replace( val = go sub = name with = `before.P` ).
      ENDIF.
      line = |\tfrom := { go }|.
      APPEND line TO lines.
      go = `from`.
    ENDIF.
    IF statement-condition <> 0.
      " WHERE: its operands once and in an empty table too, then the condition, a function of the row
      IF statement-body <> 0.
        statement_conversions( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      ENDIF.
      searched = statement.
      searched-label = statement-value.
      match = where_function( EXPORTING ir = ir statement = searched CHANGING state = state ).
    ELSEIF statement-body <> 0.
      " the operands converted where the table has rows
      statement_conversions( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
      line = |\tif { go }.Lines() > 0 \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = body prefix = |\t\t| CHANGING lines = lines ).
      line = |\t\}|.
      APPEND line TO lines.
    ENDIF.
    " the key row: the work area of FROM or the variable the operands of the key are in
    IF statement-value <> 0 AND statement-condition = 0.
      READ TABLE ir-sources INTO key_source INDEX statement-value.
      value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
      IF key_source-kind = `variable` OR key_source-kind = `component`.
        line = |\tkey := &{ value }|.
      ELSE.
        line = |\tkeyValue := { value }|.
        APPEND line TO lines.
        line = |\tkey := &keyValue|.
      ENDIF.
      " a work area compatible with the row type, of another structure type, as one of the row type
      IF key_source-type = `structure` AND key_source-structure <> table_type-row_structure.
        position = find( val = line sub = `&` ).
        line = |\tkey := abap.Cast[s{ table_type-row_structure }]({ substring( val = line off = position ) })|.
      ENDIF.
      APPEND line TO lines.
      line = |\t_ = key|.
      APPEND line TO lines.
    ENDIF.
    " the components: of the free key, of COMPARING and of TRANSPORTING
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      position = find( val = argument-kind sub = ` ` ).
      kind = argument-kind+0(position).
      position = position + 1.
      item = argument-kind+position.
      CASE kind.
        WHEN `object`.
          " an attribute whose operand is in a key row of its own, the variable before the path
          position = find( val = item sub = ` ` ).
          name = substring( val = item len = position ).
          item = |@key{ name }{ substring( val = item off = position ) }|.
          APPEND item TO free.
          first = name.
          READ TABLE objects WITH KEY table_line = name TRANSPORTING NO FIELDS.
          IF sy-subrc <> 0.
            APPEND name TO objects.
            value = operand_at( EXPORTING ir = ir id = first CHANGING state = state ).
            line = |\tkey{ name } := &{ value }|.
            APPEND line TO lines.
          ENDIF.
        WHEN `free`.
          APPEND item TO free.
          IF find( val = item sub = ` ` ) < 0.
            APPEND item TO whole.
          ENDIF.
        WHEN `compare`.
          APPEND item TO compared.
        WHEN `transport`.
          APPEND item TO transported.
        WHEN `row`.
          " the key row of a WHERE that gives the key
          value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          line = |\tkey := &{ value }|.
          APPEND line TO lines.
        WHEN `key`.
          APPEND item TO prefix.
      ENDCASE.
      next = argument-next.
    ENDWHILE.
    SPLIT table_type-keys AT ` ` INTO TABLE keys.

    " the search
    IF find( val = statement-options sub = ` index` ) >= 0.
      value = operand_at( EXPORTING ir = ir id = statement-index CHANGING state = state ).
      call = |abap.ReadIndex({ go }, { value })|.
    ELSEIF statement-condition <> 0.
      IF prefix IS INITIAL.
        call = |abap.ReadLinear({ go }, { match }, { hashed })|.
      ELSEIF table_type-kind = `hashed`.
        call = |abap.ReadHashed({ go }, key, { match })|.
      ELSE.
        comparisons = row_comparisons( ir = ir table = table-table items = prefix a = `r` b = `key` ).
        order = order_function( comparisons = comparisons type = type ).
        call = |abap.ReadSortedWhere({ go }, { order }, { match })|.
      ENDIF.
    ELSEIF find( val = statement-options sub = ` free` ) < 0.
      " the primary key: WITH TABLE KEY or FROM wa
      call = primary_search( ir = ir table = table-table go = go ).
    ELSE.
      " BINARY SEARCH compares in the order written
      IF find( val = statement-options sub = ` binary` ) < 0 OR table_type-kind <> `standard`.
        free = attributes_last( free ).
      ENDIF.
      comparisons = row_comparisons( ir = ir table = table-table items = free a = `r` b = `key` ).
      match = match_function( comparisons = comparisons type = type ).
      " the initial part of the primary key that the free key names, each as a whole component
      count = 0.
      LOOP AT keys INTO path.
        all_named = abap_false.
        LOOP AT whole INTO item.
          IF item = path.
            all_named = abap_true.
          ENDIF.
        ENDLOOP.
        IF all_named = abap_false.
          EXIT.
        ENDIF.
        count = count + 1.
        APPEND path TO prefix.
      ENDLOOP.
      all_named = abap_false.
      IF count = lines( keys ) AND count > 0.
        all_named = abap_true.
      ENDIF.
      LOOP AT free INTO item.
        found = abap_false.
        LOOP AT prefix INTO path.
          IF item = path.
            found = abap_true.
          ENDIF.
        ENDLOOP.
        IF found = abap_false.
          APPEND item TO others.
        ENDIF.
      ENDLOOP.
      IF find( val = statement-options sub = ` binary` ) >= 0 AND table_type-kind = `standard`.
        order = order_function( comparisons = comparisons type = type ).
        call = |abap.ReadBinary({ go }, { order })|.
      ELSEIF table_type-kind = `sorted` AND count > 0.
        comparisons = row_comparisons( ir = ir table = table-table items = prefix a = `r` b = `key` ).
        order = order_function( comparisons = comparisons type = type ).
        comparisons = row_comparisons( ir = ir table = table-table items = others a = `r` b = `key` ).
        match = match_function( comparisons = comparisons type = type ).
        value = go_bool( all_named ).
        call = |abap.ReadSorted({ go }, { order }, { match }, { value })|.
      ELSEIF table_type-kind = `hashed` AND all_named = abap_true.
        comparisons = row_comparisons( ir = ir table = table-table items = others a = `r` b = `key` ).
        match = match_function( comparisons = comparisons type = type ).
        call = |abap.ReadHashed({ go }, key, { match })|.
      ELSE.
        call = |abap.ReadLinear({ go }, { match }, { hashed })|.
      ENDIF.
    ENDIF.
    IF find( val = statement-options sub = ` function` ) >= 0.
      " line_exists( ) and line_index( ): the result returned, no system field set
      IF find( val = statement-options sub = ` line` ) >= 0.
        " a table expression: the row itself, which has to exist
        line = |\trow, _, _ := { call }|.
        APPEND line TO lines.
        line = |\treturn abap.ExistingRow(row)|.
        APPEND line TO lines.
      ELSEIF find( val = statement-options sub = ` optional` ) >= 0.
        " that of VALUE and REF with OPTIONAL or DEFAULT: the row or nil
        line = |\trow, _, _ := { call }|.
        APPEND line TO lines.
        line = |\treturn row|.
        APPEND line TO lines.
      ELSEIF find( val = statement-options sub = ` assign` ) >= 0.
        " that of ASSIGN: a reference to the row, the initial one where it does not exist
        line = |\trow, rc, tabix := { call }|.
        APPEND line TO lines.
        line = |\tsession.Sy.Subrc = rc|.
        APPEND line TO lines.
        line = |\tsession.Sy.Tabix = tabix|.
        APPEND line TO lines.
        line = |\tif row == nil \{|.
        APPEND line TO lines.
        line = |\t\treturn abap.RefOf[{ type }]\{\}|.
        APPEND line TO lines.
        line = |\t\}|.
        APPEND line TO lines.
        value = `nil`.
        IF table_type-pointed = abap_true OR table_type-written = abap_true OR table_type-base <> 0
            OR table_type-secondary IS NOT INITIAL.
          value = lock_name( ir = ir table = table-table ).
        ENDIF.
        value = row_lock( ir = ir table = statement-variable lock = value ).
        line = |\treturn abap.RefFound({ go }, row, { value })|.
        owner = row_owner( ir = ir table = statement-variable ).
        IF owner IS NOT INITIAL.
          line = |{ line }.Of({ owner })|.
        ENDIF.
        APPEND line TO lines.
      ELSEIF find( val = statement-options sub = ` exists` ) >= 0.
        line = |\t_, rc, _ := { call }|.
        APPEND line TO lines.
        line = |\treturn rc == 0|.
        APPEND line TO lines.
      ELSE.
        IF table_type-kind = `hashed`.
          line = |\t_, rc, _ := { call }|.
          value = `-1`.
        ELSE.
          line = |\t_, rc, tabix := { call }|.
          value = `tabix`.
        ENDIF.
        APPEND line TO lines.
        line = |\tif rc != 0 \{|.
        APPEND line TO lines.
        line = |\t\treturn 0|.
        APPEND line TO lines.
        line = |\t\}|.
        APPEND line TO lines.
        line = |\treturn { value }|.
        APPEND line TO lines.
      ENDIF.
      line = `}`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    line = |\trow, rc, tabix := { call }|.
    APPEND line TO lines.
    line = |\tsession.Sy.Subrc = rc|.
    APPEND line TO lines.
    line = |\tsession.Sy.Tabix = tabix|.
    APPEND line TO lines.
    line = |\tsession.Sy.Tfill = { go }.Lines()|.
    APPEND line TO lines.
    value = row_length( ir = ir table = table_type row = row_type ).
    line = |\tsession.Sy.Tleng = { value }|.
    APPEND line TO lines.

    " the result
    IF statement-target = 0.
      line = |\t_ = row|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO work INDEX statement-target.
    " ASSIGNING <fs>: the field symbol points at the row found; without one it stays, or with ELSE UNASSIGN it is
    " unassigned
    IF find( val = statement-options sub = ` assigning` ) >= 0.
      name = pointer_name( work ).
      value = lock_name( ir = ir table = table-table ).
      value = row_lock( ir = ir table = statement-variable lock = value ).
      owner = row_owner( ir = ir table = statement-variable ).
      value = row_reference( ir = ir table = statement-variable place = go target = statement-target fn = `RefFound`
                             at = `row` lock = value owner = owner ).
      line = |\tif row != nil \{|.
      APPEND line TO lines.
      line = |\t\t{ name } = { value }|.
      APPEND line TO lines.
      IF find( val = statement-options sub = ` unassign` ) >= 0.
        line = |\t\} else \{|.
        APPEND line TO lines.
        type = go_type( work ).
        line = |\t\t{ name } = abap.RefOf[{ type }]\{\}|.
        APPEND line TO lines.
      ENDIF.
      line = |\t\}|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    target = go_name( work ).
    line = |\tif row != nil \{|.
    APPEND line TO lines.
    IF compared IS NOT INITIAL OR find( val = statement-options sub = ` compare_all` ) >= 0.
      line = |\t\twa := &{ target }|.
      APPEND line TO lines.
      IF compared IS INITIAL.
        IF table_type-row_type = `structure`.
          leaves = zabap2g_ir=>leaves( ir = ir structure = table_type-row_structure ).
          LOOP AT leaves INTO leaf.
            APPEND leaf-name TO compared.
          ENDLOOP.
        ELSE.
          path = `table_line`.
          APPEND path TO compared.
        ENDIF.
      ENDIF.
      compared = attributes_last( compared ).
      comparisons = row_comparisons( ir = ir table = table-table items = compared a = `row` b = `wa` ).
      CLEAR value.
      LOOP AT comparisons INTO item.
        IF value IS NOT INITIAL.
          value = value && ` || `.
        ENDIF.
        value = |{ value }{ item } != 0|.
      ENDLOOP.
      line = |\t\tif { value } \{|.
      APPEND line TO lines.
      line = |\t\t\tsession.Sy.Subrc = 2|.
      APPEND line TO lines.
      line = |\t\t\}|.
      APPEND line TO lines.
    ENDIF.
    IF statement-label <> 0.
      " converted into the work area: a move of the row found, whose exceptions end the program
      READ TABLE ir-sources INTO found_row INDEX statement-label.
      name = go_name( found_row ).
      line = |\t\t{ name } := *row|.
      APPEND line TO lines.
      CLEAR body.
      statement_conversions( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t\t| CHANGING lines = lines ).
    ELSEIF transported IS NOT INITIAL.
      " the components of TRANSPORTING, each into the same component of the work area, one of another, compatible
      " structure type as one of the row type
      place = target.
      IF work-type = `structure` AND work-structure <> table_type-row_structure.
        place = work_pointer( ir = ir table = table-table target = statement-target ).
        place = |({ place })|.
      ENDIF.
      LOOP AT transported INTO item.
        CLEAR parts.
        SPLIT item AT ` ` INTO TABLE parts.
        READ TABLE parts INTO path INDEX 1.
        IF path = `table_line`.
          line = row_assignment( EXPORTING ir = ir table = table-table target = statement-target row = `*row`
                                 CHANGING state = state ).
        ELSEIF lines( parts ) = 3.
          " a subfield of a flat character-like component: its characters, two bytes each
          READ TABLE parts INTO value INDEX 2.
          READ TABLE parts INTO name INDEX 3.
          first = value.
          last = name.
          last = ( first + last ) * 2.
          first = first * 2.
          value = key_access( row = `row` path = path ).
          name = key_access( row = place path = path ).
          line = |{ name } = { name }[:{ first }] + { value }[{ first }:{ last }] + { name }[{ last }:]|.
        ELSE.
          value = key_access( row = `row` path = path ).
          name = key_access( row = place path = path ).
          line = |{ name } = { value }|.
          " a table, or a structure that holds one, is moved: the work area keeps its tables and takes copies of the
          " rows
          moved = leaf_source( ir = ir table = table-table path = path ).
          IF moved-type = `table` OR ( moved-type = `structure`
              AND zabap2g_ir=>has_tables( ir = ir structure = moved-structure ) = abap_true ).
            IF moved-type = `table`.
              line = table_function( ir = ir table = moved-table name = `Move` ).
              line = |{ line }({ name }, { value })|.
            ELSE.
              line = |moveS{ moved-structure }(&{ name }, { value })|.
            ENDIF.
          ENDIF.
        ENDIF.
        line = |\t\t{ line }|.
        APPEND line TO lines.
      ENDLOOP.
    ELSE.
      line = row_assignment( EXPORTING ir = ir table = table-table target = statement-target row = `*row`
                             CHANGING state = state ).
      line = |\t\t{ line }|.
      APPEND line TO lines.
    ENDIF.
    line = |\t\}|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD table_search.
    DATA body TYPE ty_strings.
    DATA indented TYPE ty_strings.
    DATA saved TYPE ty_temporaries.
    DATA joined TYPE string.
    DATA type TYPE string VALUE `int32`.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA search TYPE zabap2g_ir=>ty_statement.

    saved = state-temporaries.
    declarations( EXPORTING ir = ir list = source-target CHANGING state = state lines = body ).
    block( EXPORTING ir = ir list = source-target CHANGING state = state lines = body ).
    state-temporaries = saved.
    IF source-type = `bool`.
      type = `bool`.
    ENDIF.
    add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = indented ).
    joined = concat_lines_of( table = indented sep = |\n| ).
    IF source-kind <> `table_function`.
      " the row of a table expression: the function itself, which line_functions declares
      type = go_type( source ).
      READ TABLE ir-lists INTO entry INDEX source-target.
      READ TABLE ir-statements INTO search INDEX entry-last.
      IF find( val = search-options sub = ` assign` ) >= 0.
        type = |abap.RefOf[{ type }]|.
      ELSE.
        type = |*{ type }|.
      ENDIF.
      go = |func() { type } \{\n{ joined }\n\}|.
      RETURN.
    ENDIF.
    go = |func() { type } \{\n{ joined }\n\}()|.
  ENDMETHOD.

  METHOD change_table.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA owner TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA work TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA where_row TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA body TYPE ty_strings.
    DATA prepare TYPE ty_strings.
    DATA taken TYPE ty_strings.
    DATA converted TYPE ty_strings.
    DATA put TYPE ty_strings.
    DATA keys TYPE ty_strings.
    DATA compared TYPE ty_strings.
    DATA transported TYPE ty_strings.
    DATA comparisons TYPE ty_strings.
    DATA searched TYPE ty_strings.
    DATA order TYPE string.
    DATA parts TYPE ty_strings.
    DATA next TYPE i.
    DATA position TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA go TYPE string.
    DATA type TYPE string.
    DATA value TYPE string.
    DATA call TYPE string.
    DATA kind TYPE string.
    DATA item TYPE string.
    DATA path TYPE string.
    DATA x TYPE string.
    DATA y TYPE string.
    DATA name TYPE string.
    DATA interval TYPE string.
    DATA where TYPE string VALUE `nil`.
    DATA compare TYPE string VALUE `nil`.
    DATA packed TYPE string VALUE `false`.
    DATA line TYPE string.
    DATA convert TYPE abap_bool.
    DATA pointer TYPE i.
    DATA moved TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    row_type-type = table_type-row_type.
    row_type-length = table_type-row_length.
    row_type-decimals = table_type-row_decimals.
    row_type-structure = table_type-row_structure.
    row_type-table = table_type-row_table.
    type = go_type( row_type ).
    IF table_type-row_type = `p`.
      packed = `true`.
    ENDIF.
    IF find( val = statement-options sub = ` convert` ) >= 0.
      convert = abap_true.
    ENDIF.
    line = `{`.
    APPEND line TO lines.
    " the line numbers of another type than i and the operands of a key, converted first, in an empty table too
    IF statement-otherwise <> 0.
      statement_conversions( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
    ENDIF.
    " the condition of WHERE: a function of the row, the variable that stands for it a pointer to a structured row
    IF statement-condition <> 0.
      " its operands taken first, which it then names; their lines go behind the work area and the interval
      IF statement-body <> 0.
        statement_conversions( EXPORTING ir = ir list = statement-body CHANGING state = state lines = taken ).
      ENDIF.
      READ TABLE ir-sources INTO where_row INDEX statement-label.
      name = go_name( where_row ).
      value = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
      IF table_type-row_type = `structure`.
        where = |func({ name } *{ type }) bool \{ return { value } \}|.
      ELSE.
        where = |func(r *{ type }) bool \{ { name } := *r; return { value } \}|.
      ENDIF.
    ENDIF.
    " the components of TRANSPORTING and COMPARING, and the field symbol or the reference of ASSIGNING and REFERENCE
    " INTO
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      position = find( val = argument-kind sub = ` ` ).
      IF argument-kind = `result`.
        pointer = argument-source.
      ELSEIF position > 0.
        kind = argument-kind+0(position).
        position = position + 1.
        item = argument-kind+position.
        IF kind = `transport`.
          APPEND item TO transported.
        ELSEIF kind = `compare`.
          APPEND item TO compared.
        ELSEIF kind = `row`.
          " the key row of a WHERE that gives the key, which its operands are moved into
          value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          line = |by := &{ value }|.
          APPEND line TO taken.
        ELSEIF kind = `key`.
          APPEND item TO searched.
        ENDIF.
      ELSE.
        value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        CASE argument-kind.
          WHEN `from`.
            interval = |{ interval }, From: { value }, HasFrom: true|.
          WHEN `to`.
            interval = |{ interval }, To: { value }, HasTo: true|.
          WHEN `step`.
            interval = |{ interval }, Step: { value }, HasStep: true|.
        ENDCASE.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    " the work area of the key or of TRANSPORTING, as the pointer key
    IF statement-value <> 0 AND ( statement-kind = `delete` OR find( val = statement-options sub = ` table` ) >= 0
        OR transported IS NOT INITIAL ).
      READ TABLE ir-sources INTO work INDEX statement-value.
      value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
      IF work-kind = `variable` OR work-kind = `component`.
        line = |\tkey := &{ value }|.
      ELSE.
        line = |\tkeyValue := { value }|.
        APPEND line TO lines.
        line = |\tkey := &keyValue|.
      ENDIF.
      " a work area compatible with the row type, of another structure type, as one of the row type
      IF work-type = `structure` AND work-structure <> table_type-row_structure.
        position = find( val = line sub = `&` ).
        x = line+position.
        line = |\tkey := abap.Cast[s{ table_type-row_structure }]({ x })|.
      ENDIF.
      APPEND line TO lines.
      line = |\t_ = key|.
      APPEND line TO lines.
    ENDIF.
    " MODIFY: the components of TRANSPORTING into the row r, or the whole row
    IF statement-kind = `modify`.
      LOOP AT transported INTO item.
        CLEAR parts.
        SPLIT item AT ` ` INTO TABLE parts.
        READ TABLE parts INTO path INDEX 1.
        IF path = `table_line`.
          line = `*r = *key`.
        ELSEIF lines( parts ) = 3.
          " a subfield of a flat character-like component: its characters, two bytes each
          READ TABLE parts INTO x INDEX 2.
          READ TABLE parts INTO y INDEX 3.
          first = x.
          last = y.
          last = ( first + last ) * 2.
          first = first * 2.
          x = key_access( row = `r` path = path ).
          y = key_access( row = `key` path = path ).
          line = |{ x } = { x }[:{ first }] + { y }[{ first }:{ last }] + { x }[{ last }:]|.
        ELSE.
          x = key_access( row = `r` path = path ).
          y = key_access( row = `key` path = path ).
          line = |{ x } = { y }|.
          " a table, or a structure that holds one, is moved: the row keeps its tables and takes copies of the rows
          moved = leaf_source( ir = ir table = table-table path = path ).
          IF moved-type = `table`.
            line = table_function( ir = ir table = moved-table name = `Move` ).
            line = |{ line }({ x }, { y })|.
          ELSEIF moved-type = `structure`
              AND zabap2g_ir=>has_tables( ir = ir structure = moved-structure ) = abap_true.
            line = |moveS{ moved-structure }(&{ x }, { y })|.
          ENDIF.
        ENDIF.
        APPEND line TO put.
      ENDLOOP.
      IF transported IS INITIAL.
        IF table_type-base <> 0.
          " found by a secondary key: the primary key of a sorted or hashed table must not change
          READ TABLE ir-tables INTO owner INDEX table_type-base.
          IF owner-kind = `sorted`.
            compare = |keyT{ table_type-base }|.
          ELSEIF owner-kind = `hashed`.
            compare = key_order( ir = ir table = table_type-base type = type ).
          ENDIF.
        ELSEIF find( val = statement-options sub = ` index` ) >= 0 AND table_type-kind = `sorted`.
          compare = |keyT{ table-table }|.
        ENDIF.
        IF find( val = statement-options sub = ` table` ) >= 0.
          value = `*key`.
        ELSEIF statement-value <> 0.
          value = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
        ELSE.
          READ TABLE ir-sources INTO new_row INDEX statement-target.
          value = go_name( new_row ).
        ENDIF.
        line = |abap.PutRow({ go }, r, { value }, { compare })|.
        APPEND line TO put.
      ENDIF.
      " the secondary keys the statement reaches follow the row
      position = table-table.
      IF table_type-base <> 0.
        position = table_type-base.
      ENDIF.
      x = changed_keys( ir = ir table = position transported = transported ).
      IF x IS NOT INITIAL.
        parts = put.
        CLEAR put.
        line = |abap.ChangeRow({ go }, r, func(r *{ type }) \{|.
        APPEND line TO put.
        add_lines( EXPORTING more = parts prefix = |\t| CHANGING lines = put ).
        line = |\}{ x })|.
        APPEND line TO put.
      ENDIF.
    ENDIF.

    " the operands of the condition of WHERE, once and in an empty table too, behind the work area and the interval
    IF statement-condition <> 0 AND statement-body <> 0.
      IF statement-kind = `delete` AND interval IS NOT INITIAL.
        interval = interval+2.
        line = |\tinterval := abap.Interval\{{ interval }\}|.
        APPEND line TO lines.
        interval = `interval`.
      ENDIF.
      add_lines( EXPORTING more = taken prefix = |\t| CHANGING lines = lines ).
    ENDIF.
    IF searched IS NOT INITIAL AND table_type-kind = `sorted`.
      comparisons = row_comparisons( ir = ir table = table-table items = searched a = `r` b = `by` ).
      order = order_function( comparisons = comparisons type = type ).
    ENDIF.
    IF statement-kind = `modify` AND find( val = statement-options sub = ` where` ) >= 0.
      line = |\tabap.StatementConvert(false, func() \{|.
      APPEND line TO lines.
      call = |abap.ModifyWhere({ go }, |.
      IF order IS NOT INITIAL.
        call = |abap.ModifySorted({ go }, { order }, |.
      ELSEIF searched IS NOT INITIAL.
        call = |abap.ModifyHashed({ go }, by, |.
      ENDIF.
      line = |\t\tsession.Sy.Subrc = { call }{ where }, func(r *{ type }) \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = put prefix = |\t\t\t| CHANGING lines = lines ).
      line = |\t\t\})|.
      APPEND line TO lines.
      line = |\t\})|.
      APPEND line TO lines.
    ELSEIF statement-kind = `modify`.
      " the work area of another type converted where the row exists, an expression calculated before
      IF statement-target <> 0.
        READ TABLE ir-sources INTO new_row INDEX statement-target.
        name = go_name( new_row ).
        value = go_initial( new_row ).
        line = |{ name } := { value }|.
        CLEAR body.
        block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
        IF convert = abap_true.
          APPEND line TO converted.
          line = |abap.StatementConvert({ packed }, func() \{|.
          APPEND line TO converted.
          add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = converted ).
          line = `})`.
          APPEND line TO converted.
        ELSE.
          APPEND line TO prepare.
          add_lines( EXPORTING more = body prefix = `` CHANGING lines = prepare ).
        ENDIF.
      ENDIF.
      add_lines( EXPORTING more = prepare prefix = |\t| CHANGING lines = lines ).
      IF find( val = statement-options sub = ` index` ) >= 0.
        IF find( val = statement-options sub = ` current` ) >= 0.
          " the short form: the current row of the innermost LOOP over the table
          value = |{ go }.CurrentLine()|.
        ELSE.
          value = operand_at( EXPORTING ir = ir id = statement-index CHANGING state = state ).
        ENDIF.
        line = |\tr := abap.RowAt({ go }, { value })|.
        APPEND line TO lines.
        line = |\tsession.Sy.Subrc = 4|.
        APPEND line TO lines.
        line = |\tif r != nil \{|.
        APPEND line TO lines.
        line = `session.Sy.Subrc = 0`.
        APPEND line TO converted.
      ELSE.
        call = primary_search( ir = ir table = table-table go = go ).
        line = |\tr, _, _ := { call }|.
        APPEND line TO lines.
        line = |\tsession.Sy.Subrc = abap.Found({ go }, r)|.
        APPEND line TO lines.
        line = |\tif r != nil \{|.
        APPEND line TO lines.
      ENDIF.
      add_lines( EXPORTING more = converted prefix = |\t\t| CHANGING lines = lines ).
      add_lines( EXPORTING more = put prefix = |\t\t| CHANGING lines = lines ).
      line = |\t\}|.
      APPEND line TO lines.
      " ASSIGNING and REFERENCE INTO: the row changed
      IF pointer <> 0.
        body = result_lines( ir = ir statement = statement pointer = pointer go = go fn = `RefFound` at = `r`
                             done = `r != nil` ).
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      ENDIF.
    ELSEIF find( val = statement-options sub = ` index` ) >= 0.
      " DELETE itab INDEX idx: a runtime error panics, to end the program
      IF find( val = statement-options sub = ` current` ) >= 0.
        " the current row of the innermost LOOP over the table by the key
        value = |{ go }.CurrentLine()|.
      ELSE.
        value = operand_at( EXPORTING ir = ir id = statement-index CHANGING state = state ).
      ENDIF.
      line = |\trc, err := { go }.Delete({ value })|.
      APPEND line TO lines.
      line = |\tif err != nil \{|.
      APPEND line TO lines.
      line = |\t\tpanic(err)|.
      APPEND line TO lines.
      line = |\t\}|.
      APPEND line TO lines.
      line = |\tsession.Sy.Subrc = rc|.
      APPEND line TO lines.
    ELSEIF find( val = statement-options sub = ` table` ) >= 0.
      " DELETE TABLE: the row of the key of the key row, the first of a standard table with an empty key
      IF table_type-kind = `hashed`.
        line = |\tsession.Sy.Subrc = { go }.DeleteKey(key)|.
        APPEND line TO lines.
      ELSE.
        call = primary_search( ir = ir table = table-table go = go ).
        line = |\tr, _, tabix := { call }|.
        APPEND line TO lines.
        line = |\tsession.Sy.Subrc = abap.DeleteFound({ go }, r, tabix)|.
        APPEND line TO lines.
      ENDIF.
    ELSEIF find( val = statement-options sub = ` lines` ) >= 0.
      " DELETE itab FROM idx1 TO idx2 STEP n WHERE cond
      IF interval <> `interval`.
        IF interval IS NOT INITIAL.
          interval = interval+2.
        ENDIF.
        interval = |abap.Interval\{{ interval }\}|.
      ENDIF.
      call = |abap.DeleteRows({ go }, { interval }, { where })|.
      IF order IS NOT INITIAL.
        call = |abap.DeleteSorted({ go }, { interval }, { order }, { where })|.
      ELSEIF searched IS NOT INITIAL.
        " neither FROM nor TO go with a hashed key
        call = |abap.DeleteHashed({ go }, by, { where })|.
      ENDIF.
      line = |session.Sy.Subrc = { call }|.
      IF statement-condition <> 0.
        " an exception of the condition ends the program
        line = |\tabap.StatementConvert(false, func() \{ { line } \})|.
      ELSE.
        line = |\t{ line }|.
      ENDIF.
      APPEND line TO lines.
    ELSE.
      " DELETE ADJACENT DUPLICATES: the components named, all of them, or the key
      IF compared IS INITIAL.
        IF find( val = statement-options sub = ` compare_all` ) < 0.
          SPLIT table_type-keys AT ` ` INTO TABLE keys.
          LOOP AT keys INTO item.
            IF item IS NOT INITIAL.
              APPEND item TO compared.
            ENDIF.
          ENDLOOP.
        ENDIF.
        IF compared IS INITIAL AND table_type-row_type = `structure`
            AND find( val = statement-options sub = ` compare_all` ) >= 0.
          leaves = zabap2g_ir=>leaves( ir = ir structure = table_type-row_structure ).
          LOOP AT leaves INTO leaf.
            APPEND leaf-name TO compared.
          ENDLOOP.
        ELSEIF compared IS INITIAL AND table_type-row_type <> `structure`.
          item = `table_line`.
          APPEND item TO compared.
        ENDIF.
      ENDIF.
      IF compared IS INITIAL.
        " a standard table with an empty key of a structured row: no row is deleted
        line = |\tsession.Sy.Subrc = 4|.
      ELSE.
        compared = attributes_last( compared ).
        comparisons = row_comparisons( ir = ir table = table-table items = compared a = `a` b = `b` ).
        CLEAR value.
        LOOP AT comparisons INTO item.
          IF value IS NOT INITIAL.
            value = value && ` && `.
          ENDIF.
          value = |{ value }{ item } == 0|.
        ENDLOOP.
        line = |\tsession.Sy.Subrc = abap.DeleteAdjacent({ go }, func(a, b *{ type }) bool \{ return { value } \})|.
      ENDIF.
      APPEND line TO lines.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD primary_search.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA keys TYPE ty_strings.
    DATA comparisons TYPE ty_strings.
    DATA type TYPE string.
    DATA match TYPE string.

    READ TABLE ir-tables INTO table_type INDEX table.
    row_type-type = table_type-row_type.
    row_type-length = table_type-row_length.
    row_type-decimals = table_type-row_decimals.
    row_type-structure = table_type-row_structure.
    row_type-table = table_type-row_table.
    type = go_type( row_type ).
    CASE table_type-kind.
      WHEN `sorted`.
        call = |abap.ReadSorted({ go }, func(r *{ type }) int \{ return keyT{ table }(r, key) \}, nil, true)|.
      WHEN `hashed`.
        call = |abap.ReadHashed({ go }, key, nil)|.
      WHEN OTHERS.
        SPLIT table_type-keys AT ` ` INTO TABLE keys.
        comparisons = row_comparisons( ir = ir table = table items = keys a = `r` b = `key` ).
        match = match_function( comparisons = comparisons type = type ).
        call = |abap.ReadLinear({ go }, { match }, false)|.
    ENDCASE.
  ENDMETHOD.

  METHOD statement_conversions.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA one TYPE ty_strings.
    DATA next TYPE i.
    DATA packed TYPE string.
    DATA line TYPE string.

    READ TABLE ir-lists INTO entry INDEX list.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      next = row-next.
      IF row-kind = `data`.
        CONTINUE.
      ENDIF.
      IF row-kind = `take`.
        take_operand( EXPORTING ir = ir statement = row CHANGING state = state lines = lines ).
        CONTINUE.
      ENDIF.
      CLEAR one.
      statement( EXPORTING ir = ir statement = row CHANGING state = state lines = one ).
      READ TABLE ir-sources INTO variable INDEX row-variable.
      READ TABLE ir-sources INTO value INDEX row-value.
      IF row-kind = `move` AND value-type = variable-type AND value-length = variable-length
          AND value-decimals = variable-decimals AND value-structure = variable-structure
          AND value-kind <> `substring` AND variable-kind <> `substring`.
        add_lines( EXPORTING more = one prefix = `` CHANGING lines = lines ).
        CONTINUE.
      ENDIF.
      packed = `false`.
      IF variable-type = `p`.
        packed = `true`.
      ENDIF.
      line = |abap.StatementConvert({ packed }, func() \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = one prefix = |\t| CHANGING lines = lines ).
      line = `})`.
      APPEND line TO lines.
    ENDWHILE.
  ENDMETHOD.

  METHOD take_operand.
    DATA comparison TYPE zabap2g_ir=>ty_condition.
    DATA entry TYPE ty_temporary.
    DATA static TYPE abap_bool.
    DATA rank TYPE i.
    DATA value TYPE string.
    DATA type TYPE string.
    DATA line TYPE string.

    IF statement-value <> 0.
      hoist( EXPORTING ir = ir id = statement-value CHANGING state = state lines = lines ).
      RETURN.
    ENDIF.
    READ TABLE ir-conditions INTO comparison INDEX statement-condition.
    IF comparison-kind <> `between_calc`.
      comparison-high = 0.
    ENDIF.
    hoist_expr( EXPORTING ir = ir id = statement-expression CHANGING state = state lines = lines ).
    rank = comparison_rank( ir = ir left = comparison-left right = comparison-right high = comparison-high ).
    IF rank <> 0.
      value = static_comparand( EXPORTING ir = ir id = statement-expression rank = rank CHANGING state = state ).
    ELSE.
      " an operand has its type at run time only, but the calculation type is known: the length does not count
      rank = 1.
      zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = comparison-left CHANGING rank = rank static = static ).
      zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = comparison-right CHANGING rank = rank static = static ).
      IF comparison-high <> 0.
        zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = comparison-high CHANGING rank = rank static = static ).
      ENDIF.
      CASE rank.
        WHEN 1.
          type = `CalcI`.
        WHEN 2.
          type = `CalcInt8`.
        WHEN 3.
          type = `CalcP`.
        WHEN 4.
          type = `CalcF`.
        WHEN OTHERS.
          type = `CalcDecfloat34`.
      ENDCASE.
      value = expr( EXPORTING ir = ir id = statement-expression CHANGING state = state ).
      value = |abap.MustTake({ value }, abap.{ type })|.
    ENDIF.
    state-count = state-count + 1.
    entry-source = statement-expression.
    entry-name = |calc{ state-count }|.
    INSERT entry INTO TABLE state-taken.
    line = |{ entry-name } := { value }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD sort_table.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA field_type TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA items TYPE ty_strings.
    DATA parts TYPE ty_strings.
    DATA comparisons TYPE ty_strings.
    DATA next TYPE i.
    DATA position TYPE i.
    DATA first TYPE i.
    DATA last TYPE i.
    DATA count TYPE i.
    DATA nested TYPE i.
    DATA go TYPE string.
    DATA type TYPE string.
    DATA item TYPE string.
    DATA direction TYPE string.
    DATA path TYPE string.
    DATA field TYPE string.
    DATA fields TYPE string.
    DATA values TYPE string.
    DATA value TYPE string.
    DATA x TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA order TYPE string.
    DATA body TYPE string.
    DATA line TYPE string.
    DATA sub TYPE string.
    DATA comparator TYPE abap_bool.
    DATA as_text TYPE abap_bool.
    DATA count_leaf TYPE i.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    " the components of BY, each with its direction, or without BY those of the primary key; a direction with the suffix
    " _text where AS TEXT applies to the component
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      APPEND argument-kind TO items.
      next = argument-next.
    ENDWHILE.
    IF items IS INITIAL.
      direction = `ascending`.
      IF find( val = statement-options sub = ` descending` ) >= 0.
        direction = `descending`.
      ENDIF.
      IF find( val = statement-options sub = ` text` ) >= 0.
        direction = |{ direction }_text|.
      ENDIF.
      leaves = key_leaves( ir = ir table = table-table ).
      LOOP AT leaves INTO leaf.
        item = |{ direction } { leaf-name }|.
        APPEND item TO items.
      ENDLOOP.
    ENDIF.
    IF items IS INITIAL.
      " an empty key: the table stays as it is
      RETURN.
    ENDIF.
    go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    row_type-type = table_type-row_type.
    row_type-length = table_type-row_length.
    row_type-decimals = table_type-row_decimals.
    row_type-structure = table_type-row_structure.
    row_type-table = table_type-row_table.
    type = go_type( row_type ).

    LOOP AT items INTO item.
      position = position + 1.
      CLEAR parts.
      SPLIT item AT ` ` INTO TABLE parts.
      READ TABLE parts INTO direction INDEX 1.
      READ TABLE parts INTO path INDEX 2.
      as_text = abap_false.
      IF find( val = direction sub = `_text` ) > 0.
        as_text = abap_true.
        direction = replace( val = direction sub = `_text` with = `` ).
      ENDIF.
      component = zabap2g_ir=>key_component( ir = ir table = table-table path = path ).
      field = |K{ position }|.
      " descending: the two keys swapped
      IF direction = `descending`.
        a = |b.{ field }|.
        b = |a.{ field }|.
      ELSE.
        a = |a.{ field }|.
        b = |b.{ field }|.
      ENDIF.
      value = key_access( row = `r` path = path ).
      CLEAR field_type.
      IF lines( parts ) = 4.
        " a subfield of a flat character-like component: its characters, two bytes each, compared as text
        READ TABLE parts INTO x INDEX 3.
        first = x.
        READ TABLE parts INTO x INDEX 4.
        last = x.
        last = ( first + last ) * 2.
        first = first * 2.
        value = |{ value }[{ first }:{ last }]|.
        IF as_text = abap_true.
          " compared as text: by its sort key of the order of texts
          value = |abap.TextKey({ value })|.
        ENDIF.
        field_type-type = `string`.
        order = |abap.Order({ a }, { b })|.
        APPEND order TO comparisons.
      ELSE.
        field_type-type = component-type.
        field_type-length = component-length.
        field_type-decimals = component-decimals.
        field_type-structure = component-nested.
        field_type-table = component-table.
        comparator = abap_false.
        CLEAR leaves.
        IF component-type = `table`.
          comparator = abap_true.
          nested = 0 - component-table.
        ELSEIF component-type = `structure`.
          nested = component-nested.
          leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
          LOOP AT leaves INTO leaf.
            IF leaf-type = `table` OR leaf-type = `ref`.
              comparator = abap_true.
            ENDIF.
          ENDLOOP.
        ELSEIF as_text = abap_true AND ( component-type = `c` OR component-type = `string` ).
          " compared as text: by its sort key of the order of texts, which the key holds
          value = |abap.TextKey({ value })|.
          field_type-type = `string`.
          order = |abap.Order({ a }, { b })|.
          APPEND order TO comparisons.
        ELSE.
          CLEAR leaf.
          leaf-type = component-type.
          leaf-length = component-length.
          leaf-decimals = component-decimals.
          leaf-table = component-table.
          order = order_of( ir = ir leaf = leaf a = a b = b ).
          APPEND order TO comparisons.
        ENDIF.
        IF as_text = abap_true AND component-type = `structure` AND comparator = abap_false.
          " a structure compared as text: a key per component, the sort key of the order of texts for one of type c
          " or string, the component itself for the others
          count_leaf = 0.
          LOOP AT leaves INTO leaf.
            count_leaf = count_leaf + 1.
            sub = |{ field }_{ count_leaf }|.
            IF direction = `descending`.
              a = |b.{ sub }|.
              b = |a.{ sub }|.
            ELSE.
              a = |a.{ sub }|.
              b = |b.{ sub }|.
            ENDIF.
            x = key_access( row = value path = leaf-name ).
            CLEAR field_type.
            IF leaf-type = `c` OR leaf-type = `string`.
              x = |abap.TextKey({ x })|.
              field_type-type = `string`.
              order = |abap.Order({ a }, { b })|.
            ELSE.
              field_type-type = leaf-type.
              field_type-length = leaf-length.
              field_type-decimals = leaf-decimals.
              order = order_of( ir = ir leaf = leaf a = a b = b ).
            ENDIF.
            APPEND order TO comparisons.
            order = go_type( field_type ).
            IF fields IS NOT INITIAL.
              fields = fields && `; `.
              values = values && `, `.
            ENDIF.
            fields = |{ fields }{ sub } { order }|.
            values = values && x.
          ENDLOOP.
          CONTINUE.
        ENDIF.
        IF comparator = abap_true.
          " by the comparator of its type, which structure_comparators writes for the SORT
          order = comparator_name( a = nested b = nested ).
          order = |{ order }({ a }, { b })|.
          APPEND order TO comparisons.
        ELSEIF component-type = `structure` AND as_text = abap_false.
          LOOP AT leaves INTO leaf.
            x = key_access( row = a path = leaf-name ).
            order = key_access( row = b path = leaf-name ).
            order = order_of( ir = ir leaf = leaf a = x b = order ).
            APPEND order TO comparisons.
          ENDLOOP.
        ENDIF.
      ENDIF.
      x = go_type( field_type ).
      IF fields IS NOT INITIAL.
        fields = fields && `; `.
        values = values && `, `.
      ENDIF.
      fields = |{ fields }{ field } { x }|.
      values = values && value.
    ENDLOOP.

    count = lines( comparisons ).
    position = 0.
    LOOP AT comparisons INTO order.
      position = position + 1.
      IF position = count.
        body = |{ body }return { order }|.
      ELSE.
        body = |{ body }if c := { order }; c != 0 \{ return c \}; |.
      ENDIF.
    ENDLOOP.
    line = `{`.
    APPEND line TO lines.
    line = |\ttype sortKey struct \{ { fields } \}|.
    APPEND line TO lines.
    line = |\tabap.Sort({ go }, func(r *{ type }) sortKey \{ return sortKey\{{ values }\} \}, |
        && |func(a, b *sortKey) int \{ { body } \})|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD attributes_last.
    DATA item TYPE string.

    LOOP AT items INTO item.
      IF find( val = item sub = `->*` ) < 0.
        APPEND item TO ordered.
      ENDIF.
    ENDLOOP.
    LOOP AT items INTO item.
      IF find( val = item sub = `->*` ) >= 0.
        APPEND item TO ordered.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD row_comparisons.
    DATA parts TYPE ty_strings.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA item TYPE string.
    DATA path TYPE string.
    DATA x TYPE string.
    DATA y TYPE string.
    DATA go TYPE string.
    DATA other TYPE string.
    DATA first TYPE i.
    DATA last TYPE i.

    LOOP AT items INTO item.
      other = b.
      IF find( val = item sub = `@` ) = 0.
        " cut off before the SPLIT: a DELETE in this LOOP would put every table of strings of the compiler into slots
        first = find( val = item sub = ` ` ).
        other = substring( val = item off = 1 len = first - 1 ).
        item = substring( val = item off = first + 1 ).
      ENDIF.
      CLEAR parts.
      SPLIT item AT ` ` INTO TABLE parts.
      READ TABLE parts INTO path INDEX 1.
      component = zabap2g_ir=>key_component( ir = ir table = table path = path ).
      IF lines( parts ) = 3.
        " a subfield of a flat character-like component: its characters, two bytes each
        READ TABLE parts INTO x INDEX 2.
        READ TABLE parts INTO y INDEX 3.
        first = x.
        last = y.
        last = ( first + last ) * 2.
        first = first * 2.
        x = key_access( row = a path = path ).
        y = key_access( row = other path = path ).
        go = |abap.Order({ x }[{ first }:{ last }], { y }[{ first }:{ last }])|.
        APPEND go TO found.
        CONTINUE.
      ENDIF.
      CLEAR leaves.
      IF component-type = `structure`.
        leaves = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
      ELSE.
        CLEAR leaf.
        leaf-type = component-type.
        leaf-length = component-length.
        leaf-decimals = component-decimals.
        leaf-table = component-table.
        APPEND leaf TO leaves.
      ENDIF.
      LOOP AT leaves INTO leaf.
        IF component-type <> `structure`.
          leaf-name = path.
        ELSEIF path <> `table_line`.
          leaf-name = |{ path }-{ leaf-name }|.
        ENDIF.
        x = key_access( row = a path = leaf-name ).
        y = key_access( row = other path = leaf-name ).
        IF leaf-type = `table`.
          " by the comparator of its type, which structure_comparators writes
          source = leaf_source( ir = ir table = table path = leaf-name ).
          first = 0 - source-table.
          go = comparator_name( a = first b = first ).
          go = |{ go }({ x }, { y })|.
        ELSE.
          go = order_of( ir = ir leaf = leaf a = x b = y ).
        ENDIF.
        APPEND go TO found.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD match_function.
    DATA comparison TYPE string.
    DATA all TYPE string.

    IF comparisons IS INITIAL.
      go = `nil`.
      RETURN.
    ENDIF.
    LOOP AT comparisons INTO comparison.
      IF all IS NOT INITIAL.
        all = all && ` && `.
      ENDIF.
      all = |{ all }{ comparison } == 0|.
    ENDLOOP.
    go = |func(r *{ type }) bool \{ return { all } \}|.
  ENDMETHOD.

  METHOD order_function.
    DATA comparison TYPE string.
    DATA body TYPE string.
    DATA count TYPE i.
    DATA position TYPE i.

    count = lines( comparisons ).
    LOOP AT comparisons INTO comparison.
      position = position + 1.
      IF position = count.
        body = |{ body }return { comparison }|.
      ELSE.
        body = |{ body }if c := { comparison }; c != 0 \{ return c \}; |.
      ENDIF.
    ENDLOOP.
    go = |func(r *{ type }) int \{ { body } \}|.
  ENDMETHOD.

  METHOD loop_at.
    DATA owner TYPE string.
    DATA lock TYPE string.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA to_source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA before TYPE ty_strings.
    DATA start TYPE ty_strings.
    DATA after TYPE ty_strings.
    DATA body TYPE ty_strings.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA next TYPE i.
    DATA to_id TYPE i.
    DATA go TYPE string.
    DATA value TYPE string.
    DATA from TYPE string VALUE `0`.
    DATA has_from TYPE string VALUE `false`.
    DATA step TYPE string VALUE `0`.
    DATA has_step TYPE string VALUE `false`.
    DATA to TYPE string VALUE `0`.
    DATA has_to TYPE string VALUE `false`.
    DATA where TYPE string VALUE `nil`.
    DATA has_where TYPE string VALUE `false`.
    DATA loop_name TYPE string.
    DATA at TYPE string.
    DATA head TYPE string.
    DATA line TYPE string.
    DATA reload TYPE ty_strings.
    DATA iteration TYPE abap_bool.
    DATA index TYPE string.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA searched TYPE ty_strings.
    DATA comparisons TYPE ty_strings.
    DATA order TYPE string.
    DATA key TYPE string.
    DATA item TYPE string.
    DATA row TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    " FOR: no system field changes
    IF find( val = statement-options sub = ` iteration` ) >= 0.
      iteration = abap_true.
    ENDIF.
    " the abap.TabLoop, named after the label loop gives the loop
    next = state-labels + 1.
    loop_name = |l{ next }|.
    IF find( val = statement-options sub = ` grouping` ) >= 0.
      go = group_table( ir = ir number = state-grouping ).
    ELSE.
      go = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
      " a table that a table expression gives is searched once, as the loop starts
      " and so is one that a field symbol, a data reference or a row passed on leads to, as they can point elsewhere or
      " at nothing in the next pass
      IF find( val = table-name sub = `%line` ) = 0 OR find( val = table-name sub = `%value` ) = 0
          OR find( val = table-name sub = `<` ) = 0 OR find( val = table-name sub = `->` ) >= 0
          OR table-checked = abap_true.
        line = |{ loop_name }Table := { go }|.
        APPEND line TO before.
        go = |{ loop_name }Table|.
      ENDIF.
    ENDIF.
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      CASE argument-kind.
        WHEN `from`.
          from = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          has_from = `true`.
        WHEN `step`.
          step = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          has_step = `true`.
        WHEN `to`.
          to_id = argument-source.
          has_to = `true`.
        WHEN `number`.
          " INDEX INTO; the rows of a FOR GROUPS are read without it
          IF find( val = statement-options sub = ` grouping` ) < 0.
            index = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          ENDIF.
        WHEN `row -`.
          " the key row of a WHERE that gives the key, which its operands are moved into
          value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          key = |{ loop_name }Key|.
          line = |{ key } := &{ value }|.
          APPEND line TO before.
        WHEN OTHERS.
          IF find( val = argument-kind sub = `key ` ) = 0.
            item = argument-kind+4.
            APPEND item TO searched.
          ENDIF.
      ENDCASE.
      next = argument-next.
    ENDWHILE.
    " sy-tabix behind the loop is the value it had before
    IF iteration = abap_false.
      line = |{ loop_name }Tabix := session.Sy.Tabix|.
      APPEND line TO before.
    ENDIF.
    " FROM and STEP converted, then the operands of the condition taken
    IF statement-otherwise <> 0.
      statement_conversions( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = before ).
    ENDIF.
    IF statement-condition <> 0.
      has_where = `true`.
      where = where_function( EXPORTING ir = ir statement = statement CHANGING state = state ).
    ENDIF.
    line = |{ loop_name } := { go }.StartLoop(&session.Session, { from }, { has_from }, { step }, { has_step }, { has_where })|.
    APPEND line TO before.
    " TO before every pass: a data object as it is, a calculation or the conversion of pass in a function literal
    IF to_id <> 0 AND iteration = abap_true.
      " once, as FROM
      CLEAR ids.
      APPEND to_id TO ids.
      hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = before ).
      value = operand_at( EXPORTING ir = ir id = to_id CHANGING state = state ).
      to = |{ loop_name }To|.
      line = |{ to } := int32({ value })|.
      APPEND line TO before.
    ELSEIF to_id <> 0.
      READ TABLE ir-sources INTO to_source INDEX to_id.
      IF statement-pass <> 0.
        " converted into the variable of type i before every pass, its exceptions ending the program
        CLEAR body.
        statement_conversions( EXPORTING ir = ir list = statement-pass CHANGING state = state lines = body ).
        value = operand_at( EXPORTING ir = ir id = to_id CHANGING state = state ).
        line = |{ loop_name }To := func() int32 \{|.
        APPEND line TO before.
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = before ).
        line = |\treturn { value }|.
        APPEND line TO before.
        line = `}`.
        APPEND line TO before.
        to = |{ loop_name }To()|.
      ELSEIF to_source-kind = `calculation`.
        CLEAR ids.
        APPEND to_id TO ids.
        CLEAR body.
        hoist_with_calculations( EXPORTING ir = ir ids = ids CHANGING state = state lines = body ).
        value = operand_at( EXPORTING ir = ir id = to_id CHANGING state = state ).
        line = |{ loop_name }To := func() int32 \{|.
        APPEND line TO before.
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = before ).
        line = |\treturn { value }|.
        APPEND line TO before.
        line = `}`.
        APPEND line TO before.
        to = |{ loop_name }To()|.
      ELSE.
        to = operand_at( EXPORTING ir = ir id = to_id CHANGING state = state ).
      ENDIF.
    ENDIF.
    IF searched IS NOT INITIAL AND table_type-kind = `hashed`.
      head = |{ go }.NextHashed({ loop_name }, { key }, { where })|.
    ELSEIF searched IS NOT INITIAL.
      READ TABLE ir-sources INTO row INDEX statement-label.
      type = go_type( row ).
      comparisons = row_comparisons( ir = ir table = table-table items = searched a = `r` b = key ).
      order = order_function( comparisons = comparisons type = type ).
      head = |{ go }.NextSorted({ loop_name }, { to }, { has_to }, { order }, { where })|.
    ELSEIF statement-condition <> 0.
      head = |{ go }.NextWhere({ loop_name }, { to }, { has_to }, { where })|.
    ELSE.
      head = |{ loop_name }.Next({ go }.Lines(), { to }, { has_to })|.
    ENDIF.
    " a pass: sy-tabix, 0 in a hashed table, and the row into the work area
    IF table_type-kind = `hashed`.
      line = `session.Sy.Tabix = 0`.
    ELSE.
      line = |session.Sy.Tabix = { loop_name }.Current|.
    ENDIF.
    IF iteration = abap_false.
      APPEND line TO start.
    ENDIF.
    at = |{ loop_name }.Current|.
    IF index IS NOT INITIAL.
      line = |{ index } = { at }|.
      IF table_type-kind = `hashed`.
        line = |{ index } = 0|.
      ENDIF.
      APPEND line TO start.
    ENDIF.
    IF find( val = statement-options sub = ` assigning` ) >= 0.
      lock = lock_name( ir = ir table = table-table ).
      lock = row_lock( ir = ir table = statement-variable lock = lock ).
      IF find( val = lock sub = `.RowLock(` ) >= 0.
        " once, as the body can point what leads to the table elsewhere
        line = |{ loop_name }Lock := { lock }|.
        APPEND line TO before.
        lock = |{ loop_name }Lock|.
      ENDIF.
      owner = row_owner( ir = ir table = statement-variable ).
      IF find( val = owner sub = `.Row` ) >= 0.
        line = |{ loop_name }Owner := { owner }|.
        APPEND line TO before.
        owner = |{ loop_name }Owner|.
      ENDIF.
    ENDIF.
    bind_row( EXPORTING ir = ir statement = statement place = go at = at lock = lock owner = owner
              CHANGING state = state reload = reload lines = start ).
    IF iteration = abap_true OR find( val = statement-options sub = ` assigning` ) >= 0.
      " the loop holds the row the field symbol or the reference points at; FOR holds its table with a work area too
      line = |{ loop_name }.HoldRow()|.
      APPEND line TO before.
    ENDIF.
    IF reload IS NOT INITIAL.
      state-entry-target = statement-target.
    ENDIF.
    line = |{ go }.EndLoop({ loop_name })|.
    APPEND line TO after.
    IF iteration = abap_false.
      line = |session.Sy.Tabix = { loop_name }Tabix|.
      state-entry-restore = line.
      APPEND line TO after.
      line = |session.Sy.Subrc = { loop_name }.Subrc()|.
      APPEND line TO after.
      " ELSE UNASSIGN: the field symbol unassigned where no pass ran
      IF find( val = statement-options sub = ` unassign` ) >= 0.
        READ TABLE ir-sources INTO target INDEX statement-target.
        value = symbol_name( target ).
        type = go_type( target ).
        line = |if { loop_name }.Subrc() != 0 \{|.
        APPEND line TO after.
        line = |\t{ value } = abap.RefOf[{ type }]\{\}|.
        APPEND line TO after.
        line = `}`.
        APPEND line TO after.
      ENDIF.
    ELSEIF index IS NOT INITIAL AND table_type-kind <> `hashed`.
      line = |if { loop_name }.Subrc() == 0 \{|.
      APPEND line TO after.
      line = |\t{ index } = { loop_name }.Behind()|.
      APPEND line TO after.
      line = `}`.
      APPEND line TO after.
    ENDIF.
    state-entry-ender = |{ go }.EndLoop({ loop_name })|.
    state-entry-at = statement-index.
    state-entry-name = loop_name.
    state-entry-table = go.
    state-entry-table_id = table-table.
    state-entry-reload = reload.
    loop( EXPORTING ir = ir head = head before = before start = start after = after sets_index = abap_false
                    body = statement-body
          CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD where_function.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA value TYPE string.

    " the variable that stands for the row a pointer to a structured one
    READ TABLE ir-sources INTO row INDEX statement-label.
    name = go_name( row ).
    type = go_type( row ).
    value = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
    IF row-type = `structure`.
      go = |func({ name } *{ type }) bool \{ return { value } \}|.
    ELSE.
      go = |func(r *{ type }) bool \{ { name } := *r; return { value } \}|.
    ENDIF.
  ENDMETHOD.

  METHOD bind_row.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA new_row TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA body TYPE ty_strings.
    DATA row TYPE string.
    DATA pointer TYPE string.
    DATA value TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    row = |{ place }.At(int({ at }))|.
    IF statement-value <> 0.
      " converted into the work area, its exceptions ending the program
      READ TABLE ir-sources INTO new_row INDEX statement-value.
      pointer = go_name( new_row ).
      line = |{ pointer } := { row }|.
      APPEND line TO lines.
      statement_conversions( EXPORTING ir = ir list = statement-expression CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = `` CHANGING lines = lines ).
    ELSEIF find( val = statement-options sub = ` assigning` ) >= 0.
      " ASSIGNING <fs> or REFERENCE INTO: the target points at the row
      READ TABLE ir-sources INTO target INDEX statement-target.
      pointer = pointer_name( target ).
      value = row_reference( ir = ir table = statement-variable place = place target = statement-target
                             fn = `RefRow` at = at lock = lock owner = owner ).
      line = |{ pointer } = { value }|.
      APPEND line TO lines.
    ELSEIF statement-target <> 0.
      line = row_assignment( EXPORTING ir = ir table = table-table target = statement-target row = row
                             CHANGING state = state ).
      APPEND line TO reload.
      " a work area that is a row of a table with secondary keys
      READ TABLE ir-sources INTO target INDEX statement-target.
      IF target-write = abap_true.
        written_line( EXPORTING ir = ir source = statement-target CHANGING lines = reload ).
      ENDIF.
      add_lines( EXPORTING more = reload prefix = `` CHANGING lines = lines ).
    ENDIF.
  ENDMETHOD.

  METHOD group_loop.
    DATA lock TYPE string.
    DATA owner TYPE string.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA rows TYPE zabap2g_ir=>ty_statement.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA key TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA pointed TYPE zabap2g_ir=>ty_source.
    DATA before TYPE ty_strings.
    DATA start TYPE ty_strings.
    DATA after TYPE ty_strings.
    DATA part TYPE ty_strings.
    DATA reload TYPE ty_strings.
    DATA name TYPE string.
    DATA place TYPE string.
    DATA go TYPE string.
    DATA type TYPE string.
    DATA symbol_type TYPE string.
    DATA value TYPE string.
    DATA set TYPE string VALUE `nil`.
    DATA order TYPE string VALUE `nil`.
    DATA descending TYPE string VALUE `false`.
    DATA leave TYPE string VALUE `nil`.
    DATA members TYPE string.
    DATA outer TYPE i.
    DATA line TYPE string.
    DATA iteration TYPE abap_bool.
    DATA index TYPE string.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.

    READ TABLE ir-groupings INTO grouping INDEX statement-index.
    READ TABLE ir-statements INTO rows INDEX grouping-rows.
    READ TABLE ir-sources INTO table INDEX grouping-table.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    READ TABLE ir-sources INTO key INDEX grouping-key.
    name = |g{ statement-index }|.
    place = group_table( ir = ir number = statement-index ).
    type = go_type( key ).
    IF find( val = statement-options sub = ` iteration` ) >= 0.
      " FOR GROUPS: the system fields stay, but for sy-subrc behind groups that have their members
      iteration = abap_true.
      next = rows-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        IF argument-kind = `number`.
          index = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        ENDIF.
        next = argument-next.
      ENDWHILE.
    ELSE.
      line = |{ name }Tabix := session.Sy.Tabix|.
      APPEND line TO before.
    ENDIF.
    IF grouping-outer = 0.
      " the same table to the end of the loop, whatever the body makes of a field symbol or a reference to it
      go = operand_at( EXPORTING ir = ir id = grouping-table CHANGING state = state ).
      line = |{ place } := { go }|.
      IF grouping-shared = abap_true.
        line = |{ place } = { go }|.
      ENDIF.
      APPEND line TO before.
      lock = table_lock( ir = ir grouping = grouping ).
      IF find( val = lock sub = `.RowLock(` ) >= 0.
        " and its lock, for the rows of the groups and for the members
        value = group_lock( ir = ir number = statement-index ).
        line = |{ value } := { lock }|.
        IF grouping-shared = abap_true.
          line = |{ value } = { lock }|.
        ENDIF.
        APPEND line TO before.
        line = |_ = { value }|.
        APPEND line TO before.
      ENDIF.
      owner = row_owner( ir = ir table = grouping-table ).
      IF find( val = owner sub = `.Row` ) >= 0.
        line = |{ name }Owner := { owner }|.
        IF grouping-shared = abap_true.
          line = |{ name }Owner = { owner }|.
        ENDIF.
        APPEND line TO before.
        line = |_ = { name }Owner|.
        APPEND line TO before.
      ENDIF.
    ENDIF.
    value = key_value( ir = ir table = grouping-keys type = type ).
    members = go_bool( grouping-members ).
    line = |{ name } := abap.NewGroups({ value }, { members })|.
    APPEND line TO before.
    " the rows
    outer = state-grouping.
    state-grouping = statement-index.
    block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = part ).
    state-grouping = outer.
    add_lines( EXPORTING more = part prefix = `` CHANGING lines = before ).
    " GROUP SIZE and GROUP INDEX, and the order
    IF grouping-size IS NOT INITIAL OR grouping-index IS NOT INITIAL.
      set = |func(k *{ type }, size, number int32) \{ |.
      IF grouping-size IS NOT INITIAL.
        go = key_access( row = `k` path = grouping-size ).
        set = |{ set }{ go } = size; |.
      ENDIF.
      IF grouping-index IS NOT INITIAL.
        go = key_access( row = `k` path = grouping-index ).
        set = |{ set }{ go } = number; |.
      ENDIF.
      set = |{ set }\}|.
    ENDIF.
    IF grouping-order = `descending`.
      descending = `true`.
    ENDIF.
    IF grouping-text = abap_true.
      " AS TEXT: the components of type c and string by their sort keys of the order of texts
      order = text_key_order( ir = ir table = grouping-keys type = type ).
    ENDIF.
    IF order <> `nil`.
      line = |abap.FinishText({ name }, { set }, { order }, { descending })|.
    ELSE.
      IF grouping-order IS NOT INITIAL.
        order = key_order( ir = ir table = grouping-keys type = type ).
      ENDIF.
      line = |{ name }.Finish({ set }, { order }, { descending })|.
    ENDIF.
    APPEND line TO before.
    IF grouping-leave <> 0.
      " the target of the group loses what it holds as the loop ends, also by an exception caught in the procedure
      state-group_targets = abap_true.
      CLEAR part.
      block( EXPORTING ir = ir list = grouping-leave CHANGING state = state lines = part ).
      line = |{ name }Leave := func() \{|.
      APPEND line TO before.
      add_lines( EXPORTING more = part prefix = |\t| CHANGING lines = before ).
      line = `}`.
      APPEND line TO before.
      leave = |{ name }Leave|.
    ENDIF.
    " the members of another group: its loop has the table locked
    go = `session.StartGroups(`.
    IF grouping-members = abap_true AND grouping-outer = 0.
      go = |{ place }.StartGroups(&session.Session, |.
    ENDIF.
    line = |{ name }Loop := { go }{ leave })|.
    APPEND line TO before.
    IF grouping-target <> 0.
      CLEAR part.
      block( EXPORTING ir = ir list = grouping-start CHANGING state = state lines = part ).
      add_lines( EXPORTING more = part prefix = `` CHANGING lines = before ).
    ENDIF.
    IF iteration = abap_false.
      line = `session.Sy.Subrc = 0`.
      APPEND line TO before.
    ENDIF.
    IF grouping-shared = abap_true.
      line = |{ name }Members = { name }.Members()|.
      APPEND line TO start.
    ENDIF.
    " a pass
    IF grouping-target = 0.
      line = |session.Sy.Tabix = { name }.First()|.
      IF table_type-kind = `hashed`.
        line = `session.Sy.Tabix = 0`.
      ENDIF.
      IF iteration = abap_false.
        APPEND line TO start.
      ELSEIF index IS NOT INITIAL.
        line = |{ index } = { name }.First()|.
        IF table_type-kind = `hashed`.
          line = |{ index } = 0|.
        ENDIF.
        APPEND line TO start.
      ENDIF.
      value = |{ name }.First()|.
      lock = group_lock( ir = ir number = statement-index ).
      owner = group_owner( ir = ir number = statement-index ).
      bind_row( EXPORTING ir = ir statement = rows place = place at = value lock = lock owner = owner
                CHANGING state = state reload = reload lines = start ).
    ELSE.
      line = |session.Sy.Tabix = { name }.Pass()|.
      IF iteration = abap_false.
        APPEND line TO start.
      ELSEIF index IS NOT INITIAL.
        line = |{ index } = { name }.Pass()|.
        APPEND line TO start.
      ENDIF.
      READ TABLE ir-sources INTO target INDEX grouping-target.
      IF grouping-assigning = abap_true.
        value = |abap.RefOf[{ type }]\{P: { name }.Key(), Row: { name }Loop, Lock: abap.Constant\}|.
        pointed = pointer_target( ir = ir target = target ).
        symbol_type = go_type( pointed ).
        IF symbol_type <> type.
          value = |abap.Retype[{ symbol_type }]({ value })|.
        ENDIF.
        go = pointer_name( target ).
        line = |{ go } = { value }|.
        APPEND line TO start.
      ELSE.
        go = go_name( key ).
        line = |{ go } = *{ name }.Key()|.
        APPEND line TO start.
        CLEAR part.
        statement_conversions( EXPORTING ir = ir list = grouping-moves CHANGING state = state lines = part ).
        add_lines( EXPORTING more = part prefix = `` CHANGING lines = start ).
      ENDIF.
    ENDIF.
    line = |{ name }Loop.End()|.
    APPEND line TO after.
    IF iteration = abap_false.
      line = |session.Sy.Tabix = { name }Tabix|.
      state-entry-restore = line.
      APPEND line TO after.
      line = |session.Sy.Subrc = { name }.Subrc()|.
      APPEND line TO after.
      " ELSE UNASSIGN: the field symbol of the rows unassigned where no group was formed
      IF find( val = rows-options sub = ` unassign` ) >= 0.
        READ TABLE ir-sources INTO pointed INDEX rows-target.
        go = symbol_name( pointed ).
        symbol_type = go_type( pointed ).
        line = |if { name }.Subrc() != 0 \{|.
        APPEND line TO after.
        line = |\t{ go } = abap.RefOf[{ symbol_type }]\{\}|.
        APPEND line TO after.
        line = `}`.
        APPEND line TO after.
      ENDIF.
    ELSEIF grouping-members = abap_true.
      line = |if { name }.Subrc() == 0 \{|.
      APPEND line TO after.
      line = |\tsession.Sy.Subrc = 0|.
      APPEND line TO after.
      line = `}`.
      APPEND line TO after.
    ENDIF.
    " a RETURN leaves the target of the group as it is
    state-entry-ender = |{ name }Loop.Return()|.
    line = |{ name }.Next()|.
    loop( EXPORTING ir = ir head = line before = before start = start after = after sets_index = abap_false
                    body = statement-body
          CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD group_declaration.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA line TYPE string.

    READ TABLE ir-groupings INTO grouping INDEX number.
    IF grouping-outer = 0.
      READ TABLE ir-sources INTO table INDEX grouping-table.
      READ TABLE ir-tables INTO table_type INDEX table-table.
      IF table_type-base <> 0.
        " by a secondary key
        row_type-type = table_type-row_type.
        row_type-structure = table_type-row_structure.
        row_type-table = table_type-row_table.
        type = go_type( row_type ).
        type = |*abap.KeyOf[{ type }]|.
      ELSE.
        type = go_type( table ).
      ENDIF.
      line = |var g{ number }Table { type }|.
      APPEND line TO lines.
      line = |_ = g{ number }Table|.
      APPEND line TO lines.
      type = row_owner( ir = ir table = grouping-table ).
      IF find( val = type sub = `.Row` ) >= 0.
        line = |var g{ number }Owner interface\{ In() bool \}|.
        APPEND line TO lines.
        line = |_ = g{ number }Owner|.
        APPEND line TO lines.
      ENDIF.
      type = table_lock( ir = ir grouping = grouping ).
      IF find( val = type sub = `.RowLock(` ) >= 0.
        line = |var g{ number }Lock *abap.Lock|.
        APPEND line TO lines.
        line = |_ = g{ number }Lock|.
        APPEND line TO lines.
      ENDIF.
    ENDIF.
    line = |var g{ number }Members *abap.Members|.
    APPEND line TO lines.
    line = |_ = g{ number }Members|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD iterate.
    DATA go TYPE string.
    DATA inner TYPE ty_strings.
    DATA line TYPE string.

    go = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
    line = `for {`.
    IF find( val = statement-options sub = ` while` ) >= 0.
      line = |for { go } \{|.
    ENDIF.
    APPEND line TO lines.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = inner ).
    block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = inner ).
    IF find( val = statement-options sub = ` until` ) >= 0.
      line = |if { go } \{|.
      APPEND line TO inner.
      line = |\tbreak|.
      APPEND line TO inner.
      line = `}`.
      APPEND line TO inner.
    ENDIF.
    add_lines( EXPORTING more = inner prefix = |\t| CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD group_table.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA index TYPE i.

    index = number.
    READ TABLE ir-groupings INTO grouping INDEX index.
    WHILE grouping-outer <> 0.
      index = grouping-outer.
      READ TABLE ir-groupings INTO grouping INDEX index.
    ENDWHILE.
    go = |g{ index }Table|.
  ENDMETHOD.

  METHOD group_lock.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA index TYPE i.

    index = number.
    READ TABLE ir-groupings INTO grouping INDEX index.
    WHILE grouping-outer <> 0.
      index = grouping-outer.
      READ TABLE ir-groupings INTO grouping INDEX index.
    ENDWHILE.
    go = table_lock( ir = ir grouping = grouping ).
    IF find( val = go sub = `.RowLock(` ) >= 0.
      go = |g{ index }Lock|.
    ENDIF.
  ENDMETHOD.

  METHOD table_lock.
    DATA table TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-sources INTO table INDEX grouping-table.
    go = lock_name( ir = ir table = table-table ).
    go = row_lock( ir = ir table = grouping-table lock = go ).
  ENDMETHOD.

  METHOD members.
    DATA lock TYPE string.
    DATA owner TYPE string.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA before TYPE ty_strings.
    DATA start TYPE ty_strings.
    DATA after TYPE ty_strings.
    DATA reload TYPE ty_strings.
    DATA number TYPE i.
    DATA name TYPE string.
    DATA place TYPE string.
    DATA where TYPE string.
    DATA head TYPE string.
    DATA line TYPE string.
    DATA iteration TYPE abap_bool.
    DATA index TYPE string.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.

    READ TABLE ir-sources INTO table INDEX statement-variable.
    READ TABLE ir-tables INTO table_type INDEX table-table.
    " named after the label loop gives the loop
    number = state-labels + 1.
    name = |l{ number }|.
    place = group_table( ir = ir number = statement-index ).
    IF find( val = statement-options sub = ` iteration` ) >= 0.
      " FOR ... IN GROUP: no system field changes
      iteration = abap_true.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        IF argument-kind = `number`.
          index = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        ENDIF.
        next = argument-next.
      ENDWHILE.
    ELSE.
      line = |{ name }Tabix := session.Sy.Tabix|.
      APPEND line TO before.
    ENDIF.
    IF statement-otherwise <> 0.
      statement_conversions( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = before ).
    ENDIF.
    line = |{ name } := g{ statement-index }.Members()|.
    READ TABLE ir-groupings INTO grouping INDEX statement-index.
    IF grouping-shared = abap_true.
      line = |{ name } := g{ statement-index }Members.Again()|.
    ENDIF.
    APPEND line TO before.
    IF index IS NOT INITIAL AND table_type-kind <> `hashed`.
      line = |{ name }At := int32(0)|.
      APPEND line TO before.
    ENDIF.
    head = |{ name }.Next()|.
    IF statement-condition <> 0.
      where = where_function( EXPORTING ir = ir statement = statement CHANGING state = state ).
      head = |{ place }.NextMember({ name }, { where })|.
    ENDIF.
    line = |session.Sy.Tabix = { name }.Current|.
    IF table_type-kind = `hashed`.
      line = `session.Sy.Tabix = 0`.
    ENDIF.
    IF iteration = abap_false.
      APPEND line TO start.
    ELSEIF index IS NOT INITIAL AND table_type-kind = `hashed`.
      line = |{ index } = 0|.
      APPEND line TO start.
    ELSEIF index IS NOT INITIAL.
      line = |{ name }At = { name }.Current|.
      APPEND line TO start.
      line = |{ index } = { name }At|.
      APPEND line TO start.
    ENDIF.
    line = |{ name }.Current|.
    lock = group_lock( ir = ir number = statement-index ).
    owner = group_owner( ir = ir number = statement-index ).
    bind_row( EXPORTING ir = ir statement = statement place = place at = line lock = lock owner = owner
              CHANGING state = state reload = reload lines = start ).
    IF iteration = abap_false.
      " an exception that leaves the loop restores sy-tabix
      line = |{ name }Loop := session.StartGroups(nil)|.
      APPEND line TO before.
      line = |{ name }Loop.End()|.
      APPEND line TO after.
      state-entry-ender = line.
      line = |session.Sy.Tabix = { name }Tabix|.
      state-entry-restore = line.
      APPEND line TO after.
      line = `session.Sy.Subrc = 0`.
      APPEND line TO after.
    ELSEIF index IS NOT INITIAL AND table_type-kind <> `hashed`.
      line = |if { name }At > 0 \{|.
      APPEND line TO after.
      line = |\t{ index } = { name }At + 1|.
      APPEND line TO after.
      line = `}`.
      APPEND line TO after.
    ENDIF.
    loop( EXPORTING ir = ir head = head before = before start = start after = after sets_index = abap_false
                    body = statement-body
          CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD corresponding.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA source_row TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA body TYPE ty_strings.
    DATA dst TYPE string.
    DATA src TYPE string.
    DATA name TYPE string.
    DATA source_name TYPE string.
    DATA type TYPE string.
    DATA source_type TYPE string.
    DATA initial TYPE string.
    DATA compare TYPE string VALUE `nil`.
    DATA unique TYPE string VALUE `false`.
    DATA keeping TYPE string VALUE `false`.
    DATA prefix TYPE string.
    DATA line TYPE string.
    DATA function TYPE string.
    DATA ending TYPE string.
    DATA mode TYPE string.

    READ TABLE ir-sources INTO target INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX target-table.
    dst = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    src = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    " the order of the key of a sorted table; a standard table appends
    IF table-sorted = abap_true.
      compare = |keyT{ target-table }|.
      unique = go_bool( table-unique ).
    ENDIF.
    IF find( val = statement-options sub = ` keeping` ) >= 0.
      keeping = `true`.
    ENDIF.
    IF statement-kind = `move_rows`.
      line = |abap.MoveRows({ dst }, { src }, { keeping }, { compare }, { unique })|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO row INDEX statement-target.
    READ TABLE ir-sources INTO source_row INDEX statement-index.
    name = go_name( row ).
    source_name = go_name( source_row ).
    type = go_type( row ).
    source_type = go_type( source_row ).
    IF row-type = `structure`.
      initial = |initS{ row-structure }|.
    ELSE.
      initial = go_initial( row ).
      initial = |func() { type } \{ return { initial } \}|.
    ENDIF.
    IF find( val = statement-options sub = ` nonempty` ) >= 0.
      line = |if { src }.Lines() > 0 \{|.
      APPEND line TO lines.
      prefix = |\t|.
    ENDIF.
    " the new row is a variable of the body, written back when the body ends, also by an exception
    ending = |, { compare }, { unique })|.
    IF statement-kind = `convert_rows` AND keeping = `true`.
      function = |abap.InsertRows({ dst }, abap.ConvertBlock({ src }, abap.Interval\{\}, { initial }|.
      ending = |){ ending }|.
    ELSEIF statement-kind = `convert_rows`.
      function = |abap.ConvertRows({ dst }, { src }, { initial }|.
    ELSEIF find( val = statement-options sub = ` build` ) >= 0
        OR find( val = statement-options sub = ` discard` ) >= 0.
      mode = corresponding_mode( statement-options ).
      function = |{ prefix }abap.BuildCorresponding({ dst }, { src }, { mode }, { initial }|.
    ELSE.
      function = |{ prefix }abap.CorrespondingRows({ dst }, { src }, { keeping }, { initial }|.
    ENDIF.
    IF statement-body = 0.
      " no component in common: no row
      line = |{ function }, (func(row *{ type }, { source_name } { source_type }))(nil){ ending }|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    line = |{ function }, func(row *{ type }, { source_name } { source_type }) \{|.
    APPEND line TO lines.
    line = |{ prefix }\t{ name } := *row|.
    APPEND line TO lines.
    line = |{ prefix }\tdefer func() \{ *row = { name } \}()|.
    APPEND line TO lines.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
    line = |{ prefix }\t|.
    add_lines( EXPORTING more = body prefix = line CHANGING lines = lines ).
    line = |{ prefix }\}{ ending }|.
    APPEND line TO lines.
    IF prefix IS NOT INITIAL.
      line = `}`.
      APPEND line TO lines.
    ENDIF.
  ENDMETHOD.

  METHOD filter.
    DATA keyed TYPE zabap2g_ir=>ty_source.
    DATA other TYPE zabap2g_ir=>ty_source.
    DATA selected TYPE zabap2g_ir=>ty_source.
    DATA a TYPE string.
    DATA part TYPE string.
    DATA meets TYPE string.
    DATA fill TYPE string.
    DATA found TYPE string.
    DATA parameters TYPE string.
    DATA src TYPE string.
    DATA by TYPE string.
    DATA except TYPE string VALUE `false`.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA initial TYPE string.
    DATA line TYPE string.
    DATA with_table TYPE abap_bool.

    READ TABLE ir-sources INTO keyed INDEX statement-label.
    READ TABLE ir-sources INTO other INDEX statement-target.
    READ TABLE ir-sources INTO selected INDEX statement-variable.
    IF statement-index <> 0.
      with_table = abap_true.
    ENDIF.
    filter_comparisons( EXPORTING ir = ir statement = statement with_table = with_table
                        CHANGING part = part found = found meets = meets fill = fill ).

    src = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    IF find( val = statement-options sub = ` except` ) >= 0.
      except = `true`.
    ENDIF.
    name = go_name( keyed ).
    type = go_type( keyed ).
    parameters = |{ name } *{ type }|.
    IF with_table = abap_true.
      by = operand_at( EXPORTING ir = ir id = statement-index CHANGING state = state ).
      by = |, { by }|.
      name = go_name( other ).
      type = go_type( other ).
      parameters = |{ parameters }, { name } *{ type }|.
    ENDIF.
    name = go_name( selected ).
    IF find( val = statement-options sub = ` hashed` ) >= 0.
      IF with_table = abap_false.
        a = go_name( other ).
        line = |{ name } := abap.FilterHashed({ src }, { except }, &{ a })|.
      ELSE.
        type = go_type( keyed ).
        initial = go_initial( keyed ).
        a = `FilterHashedBy`.
        IF find( val = statement-options sub = ` by` ) >= 0.
          a = `FilterByHashed`.
        ENDIF.
        line = |{ name } := abap.{ a }({ src }{ by }, { except }, func() { type } \{ return { initial } \}, |
            && |func({ parameters }) \{ { fill }\})|.
      ENDIF.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    IF part IS INITIAL.
      part = `nil`.
    ELSE.
      part = |func({ parameters }) int \{ { part }return { found } \}|.
    ENDIF.
    IF meets IS INITIAL.
      meets = `nil`.
    ELSE.
      meets = |func({ parameters }) bool \{ { meets }return true \}|.
    ENDIF.
    a = `FilterSorted`.
    IF find( val = statement-options sub = ` by` ) >= 0.
      a = `FilterBySorted`.
    ELSEIF with_table = abap_true.
      a = `FilterSortedBy`.
    ENDIF.
    line = |{ name } := abap.{ a }({ src }{ by }, { except }, { part }, { meets })|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD filter_comparisons.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.
    DATA left TYPE i.
    DATA kind TYPE string.
    DATA operator TYPE string.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA other_leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA other_leaf TYPE zabap2g_ir=>ty_leaf.
    DATA position TYPE i.
    DATA count TYPE i.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA x TYPE string.
    DATA base TYPE string.
    DATA other_base TYPE string.
    DATA tests TYPE string.

    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      left = argument-source.
      kind = argument-kind.
      next = argument-next.
      READ TABLE ir-arguments INTO argument INDEX next.
      next = argument-next.
      CLEAR leaves.
      CLEAR other_leaves.
      filter_parts( EXPORTING ir = ir source = left row = statement-label pointer = abap_true
                    CHANGING leaves = leaves base = base ).
      filter_parts( EXPORTING ir = ir source = argument-source row = statement-target pointer = with_table
                    CHANGING leaves = other_leaves base = other_base ).
      position = find( val = kind sub = ` ` ) + 1.
      operator = kind+position.
      count = lines( leaves ).
      position = 0.
      CLEAR tests.
      LOOP AT leaves INTO leaf.
        position = position + 1.
        READ TABLE other_leaves INTO other_leaf INDEX position.
        a = base.
        b = other_base.
        IF leaf-name IS NOT INITIAL.
          a = key_access( row = base path = leaf-name ).
          b = key_access( row = other_base path = other_leaf-name ).
        ENDIF.
        fill = |{ fill }{ a } = { b }; |.
        x = order_of( ir = ir leaf = leaf a = a b = b ).
        IF find( val = kind sub = `part` ) = 0.
          CASE operator.
            WHEN `eq`.
              part = |{ part }if r := { x }; r != 0 \{ return r \}; |.
            WHEN `lt` OR `le`.
              part = |{ part }if r := { x }; r < 0 \{ return 0 \} else if r > 0 \{ return 1 \}; |.
            WHEN OTHERS.
              part = |{ part }if r := { x }; r > 0 \{ return 0 \} else if r < 0 \{ return -1 \}; |.
          ENDCASE.
          IF position = count.
            found = `0`.
            IF operator = `lt`.
              found = `1`.
            ELSEIF operator = `gt`.
              found = `-1`.
            ENDIF.
          ENDIF.
          CONTINUE.
        ENDIF.
        " a row that does not meet the comparison leaves the function
        CASE operator.
          WHEN `eq`.
            meets = |{ meets }if { x } != 0 \{ return false \}; |.
          WHEN `ne`.
            IF position > 1.
              tests = tests && ` && `.
            ENDIF.
            tests = |{ tests }{ x } == 0|.
            IF position = count.
              meets = |{ meets }if { tests } \{ return false \}; |.
            ENDIF.
          WHEN OTHERS.
            tests = |{ tests }if r := { x }; r != 0 \{ return r \}; |.
            IF position = count.
              tests = |func() int \{ { tests }return 0 \}()|.
              IF count = 1.
                tests = x.
              ENDIF.
              CASE operator.
                WHEN `lt`.
                  meets = |{ meets }if { tests } >= 0 \{ return false \}; |.
                WHEN `le`.
                  meets = |{ meets }if { tests } > 0 \{ return false \}; |.
                WHEN `gt`.
                  meets = |{ meets }if { tests } <= 0 \{ return false \}; |.
                WHEN OTHERS.
                  meets = |{ meets }if { tests } < 0 \{ return false \}; |.
              ENDCASE.
            ENDIF.
        ENDCASE.
      ENDLOOP.
    ENDWHILE.
  ENDMETHOD.

  METHOD lookup.
    DATA found_row TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA changed TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA part TYPE string.
    DATA found TYPE string.
    DATA meets TYPE string.
    DATA fill TYPE string.
    DATA dst TYPE string.
    DATA by TYPE string.
    DATA found_name TYPE string.
    DATA found_type TYPE string.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA rekey TYPE string VALUE `false`.
    DATA compare TYPE string VALUE `nil`.
    DATA unique TYPE string VALUE `false`.
    DATA line TYPE string.
    DATA body TYPE ty_strings.

    READ TABLE ir-sources INTO found_row INDEX statement-label.
    READ TABLE ir-sources INTO row INDEX statement-target.
    READ TABLE ir-sources INTO changed INDEX statement-variable.
    READ TABLE ir-tables INTO table INDEX changed-table.
    filter_comparisons( EXPORTING ir = ir statement = statement with_table = abap_true
                        CHANGING part = part found = found meets = meets fill = fill ).
    dst = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    by = operand_at( EXPORTING ir = ir id = statement-index CHANGING state = state ).
    found_name = go_name( found_row ).
    found_type = go_type( found_row ).
    name = go_name( row ).
    type = go_type( row ).
    IF find( val = statement-options sub = ` rekey` ) >= 0.
      rekey = `true`.
      IF table-sorted = abap_true.
        compare = |keyT{ changed-table }|.
        unique = go_bool( table-unique ).
      ENDIF.
    ENDIF.
    IF find( val = statement-options sub = ` hashed` ) >= 0.
      line = |abap.LookupHashed({ dst }, { by }, initS{ found_row-structure }, |
          && |func({ found_name } *{ found_type }, { name } *{ type }) \{ { fill }\}, |.
    ELSE.
      line = |abap.LookupSorted({ dst }, { by }, |
          && |func({ found_name } *{ found_type }, { name } *{ type }) int \{ { part }return { found } \}, |.
    ENDIF.
    line = |{ line }func({ name } *{ type }, { found_name } *{ found_type }) \{|.
    APPEND line TO lines.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
    add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
    line = |\}, { rekey }, { compare }, { unique })|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD filter_parts.
    DATA component TYPE zabap2g_ir=>ty_source.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.

    READ TABLE ir-sources INTO component INDEX source.
    base = go_name( component ).
    IF component-type = `structure`.
      leaves = zabap2g_ir=>leaves( ir = ir structure = component-structure ).
      RETURN.
    ENDIF.
    IF source = row AND pointer = abap_true.
      base = |(*{ base })|.
    ENDIF.
    leaf-type = component-type.
    leaf-length = component-length.
    leaf-decimals = component-decimals.
    leaf-table = component-table.
    APPEND leaf TO leaves.
  ENDMETHOD.

  METHOD corresponding_mode.
    DATA names TYPE ty_strings.

    IF find( val = options sub = ` keeping` ) >= 0.
      APPEND `abap.CorrKeep` TO names.
    ENDIF.
    IF find( val = options sub = ` build` ) >= 0.
      APPEND `abap.CorrBuilt` TO names.
    ENDIF.
    IF find( val = options sub = ` held` ) >= 0.
      APPEND `abap.CorrHeld` TO names.
    ENDIF.
    IF find( val = options sub = ` copied` ) >= 0.
      APPEND `abap.CorrCopied` TO names.
    ENDIF.
    IF find( val = options sub = ` mapped` ) >= 0.
      APPEND `abap.CorrMapped` TO names.
    ENDIF.
    IF find( val = options sub = ` discard` ) >= 0.
      APPEND `abap.CorrDiscard` TO names.
    ENDIF.
    go = concat_lines_of( table = names sep = `|` ).
  ENDMETHOD.

  METHOD row_assignment.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA name TYPE string.
    DATA place TYPE string.

    READ TABLE ir-sources INTO source INDEX target.
    name = go_name( source ).
    go = |{ name } = { row }|.
    " a work area that holds tables keeps them and takes copies of the rows
    IF source-type = `table`.
      go = table_function( ir = ir table = source-table name = `Move` ).
      go = |{ go }({ name }, { row })|.
    ELSEIF source-type = `structure`.
      READ TABLE ir-tables INTO table_type INDEX table.
      place = work_pointer( ir = ir table = table target = target ).
      " a structure of another, compatible type: written in its place as one of the row type
      IF table_type-row_structure <> source-structure.
        go = |*{ place } = { row }|.
      ENDIF.
      IF zabap2g_ir=>has_tables( ir = ir structure = source-structure ) = abap_true.
        go = |moveS{ table_type-row_structure }({ place }, { row })|.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD work_pointer.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.

    READ TABLE ir-sources INTO source INDEX target.
    READ TABLE ir-tables INTO table_type INDEX table.
    go = go_name( source ).
    go = |&{ go }|.
    IF source-type = `structure` AND table_type-row_structure <> source-structure.
      go = |abap.Cast[s{ table_type-row_structure }]({ go })|.
    ENDIF.
  ENDMETHOD.

  METHOD leaf_source.
    DATA component TYPE zabap2g_ir=>ty_component.

    component = zabap2g_ir=>key_component( ir = ir table = table path = path ).
    source-type = component-type.
    source-length = component-length.
    source-decimals = component-decimals.
    source-structure = component-nested.
    source-table = component-table.
  ENDMETHOD.

  METHOD level_leaves.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA last TYPE i.
    DATA position TYPE i.

    READ TABLE ir-tables INTO table_type INDEX level-table.
    IF table_type-row_type = `structure`.
      leaves = zabap2g_ir=>leaves( ir = ir structure = table_type-row_structure ).
    ELSE.
      leaf-name = `table_line`.
      leaf-type = table_type-row_type.
      leaf-length = table_type-row_length.
      leaf-decimals = table_type-row_decimals.
      leaf-table = table_type-row_table.
      APPEND leaf TO leaves.
    ENDIF.
    " the last component of the key
    IF level-path = `table_line`.
      last = lines( leaves ).
    ELSEIF level-path IS NOT INITIAL.
      LOOP AT leaves INTO leaf.
        position = position + 1.
        IF leaf-name = level-path OR find( val = leaf-name sub = |{ level-path }-| ) = 0.
          last = position.
        ENDIF.
      ENDLOOP.
    ENDIF.
    position = 0.
    LOOP AT leaves INTO leaf.
      position = position + 1.
      IF position <= last.
        APPEND leaf TO key.
      ELSE.
        APPEND leaf TO behind.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD same_level.
    DATA key TYPE zabap2g_ir=>ty_leaves.
    DATA behind TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA items TYPE ty_strings.
    DATA item TYPE string.
    DATA comparisons TYPE ty_strings.
    DATA comparison TYPE string.
    DATA position TYPE i.
    DATA x TYPE string.
    DATA y TYPE string.
    DATA unit TYPE i.

    level_leaves( EXPORTING ir = ir level = level CHANGING key = key behind = behind ).
    LOOP AT key INTO leaf.
      position = position + 1.
      IF level-length = 0 OR position < lines( key ).
        item = leaf-name.
        APPEND item TO items.
      ENDIF.
    ENDLOOP.
    comparisons = row_comparisons( ir = ir table = level-table items = items a = a b = b ).
    LOOP AT comparisons INTO comparison.
      IF go IS NOT INITIAL.
        go = go && ` && `.
      ENDIF.
      go = |{ go }{ comparison } == 0|.
    ENDLOOP.
    IF level-length <> 0.
      " the subfield that ends the key: its characters, two bytes each, or its bytes
      unit = 2.
      IF leaf-type = `x`.
        unit = 1.
      ENDIF.
      unit = unit * level-length.
      x = key_access( row = a path = leaf-name ).
      y = key_access( row = b path = leaf-name ).
      IF go IS NOT INITIAL.
        go = go && ` && `.
      ENDIF.
      go = |{ go }{ x }[:{ unit }] == { y }[:{ unit }]|.
    ENDIF.
  ENDMETHOD.

  METHOD at_level.
    DATA entry TYPE ty_loop.
    DATA level TYPE zabap2g_ir=>ty_level.
    DATA key TYPE zabap2g_ir=>ty_leaves.
    DATA behind TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA mask TYPE ty_strings.
    DATA body TYPE ty_strings.
    DATA size TYPE i.
    DATA count TYPE i.
    DATA type TYPE string.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA go TYPE string.
    DATA line TYPE string.

    entry = looping( state ).
    READ TABLE ir-levels INTO level INDEX statement-index.
    READ TABLE ir-tables INTO table_type INDEX level-table.
    source-type = table_type-row_type.
    source-length = table_type-row_length.
    source-decimals = table_type-row_decimals.
    source-structure = table_type-row_structure.
    source-table = table_type-row_table.
    type = go_type( source ).
    CASE statement-options.
      WHEN ` first`.
        go = |{ entry-name }.First()|.
      WHEN ` last`.
        go = |{ entry-name }.Last({ entry-table }.Lines())|.
      WHEN OTHERS.
        value = same_level( ir = ir level = level a = `a` b = `b` ).
        go = `AtNew`.
        IF statement-options = ` end`.
          go = `AtEndOf`.
        ENDIF.
        go = |{ entry-table }.{ go }({ entry-name }, func(a, b *{ type }) bool \{ return { value } \})|.
    ENDCASE.
    line = |if { go } \{|.
    APPEND line TO lines.
    line = |\t{ entry-name }.Level = { statement-index }|.
    APPEND line TO lines.
    " the work area behind the key
    IF entry-target <> 0.
      level_leaves( EXPORTING ir = ir level = level CHANGING key = key behind = behind ).
      IF level-length <> 0.
        count = lines( key ).
        READ TABLE key INTO leaf INDEX count.
        name = key_access( row = `wa` path = leaf-name ).
        source = leaf_source( ir = ir table = level-table path = leaf-name ).
        value = go_type_value( source ).
        line = |{ name } = abap.LevelText({ name }, { level-length }, { value })|.
        APPEND line TO mask.
      ENDIF.
      LOOP AT behind INTO leaf.
        name = key_access( row = `wa` path = leaf-name ).
        CASE leaf-type.
          WHEN `c` OR `n` OR `d` OR `t`.
            size = leaf-length.
            IF leaf-type = `d`.
              size = 8.
            ELSEIF leaf-type = `t`.
              size = 6.
            ENDIF.
            value = repeat( val = `*` occ = size ).
            value = go_text( EXPORTING text = value CHANGING state = state ).
            line = |{ name } = { value }|.
          WHEN `table`.
            line = |{ name }.Clear()|.
          WHEN `ref`.
            line = |{ name } = nil|.
          WHEN `i` OR `int8` OR `b` OR `s` OR `f` OR `utclong`.
            line = |{ name } = 0|.
          WHEN `string` OR `xstring`.
            line = |{ name } = ""|.
          WHEN OTHERS.
            source = leaf_source( ir = ir table = level-table path = leaf-name ).
            value = go_initial( source ).
            line = |{ name } = { value }|.
        ENDCASE.
        APPEND line TO mask.
      ENDLOOP.
    ENDIF.
    IF mask IS NOT INITIAL.
      line = `{`.
      APPEND line TO body.
      value = work_pointer( ir = ir table = level-table target = entry-target ).
      line = |\twa := { value }|.
      APPEND line TO body.
      add_lines( EXPORTING more = mask prefix = |\t| CHANGING lines = body ).
      line = `}`.
      APPEND line TO body.
      READ TABLE ir-sources INTO target INDEX entry-target.
      IF target-write = abap_true.
        written_line( EXPORTING ir = ir source = entry-target CHANGING lines = body ).
      ENDIF.
    ENDIF.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
    " ENDAT
    line = |{ entry-name }.Level = 0|.
    APPEND line TO body.
    IF entry-reload IS NOT INITIAL.
      line = |if { entry-name }.OnRow({ entry-table }.Lines()) \{|.
      APPEND line TO body.
      add_lines( EXPORTING more = entry-reload prefix = |\t| CHANGING lines = body ).
      line = `}`.
      APPEND line TO body.
    ENDIF.
    add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD looping.
    DATA loop TYPE ty_loop.

    LOOP AT state-loops INTO loop.
      IF loop-at <> 0.
        entry = loop.
      ENDIF.
    ENDLOOP.
    IF entry-at = 0.
      internal_error( `AT or SUM outside a LOOP` ).
    ENDIF.
  ENDMETHOD.

  METHOD sum.
    DATA entry TYPE ty_loop.
    DATA level TYPE zabap2g_ir=>ty_level.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA body TYPE ty_strings.
    DATA number TYPE i.
    DATA several TYPE abap_bool.
    DATA line TYPE string.

    IF statement-options = ` outside`.
      line = `abap.SumOutsideLoop()`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    IF statement-options = ` grouped`.
      line = `abap.SumInGroups()`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    entry = looping( state ).
    " a loop without a work area has none it could change
    IF entry-target = 0.
      RETURN.
    ENDIF.
    IF statement-index <> 0.
      sum_in_level( EXPORTING ir = ir entry = entry level = statement-index CHANGING lines = lines ).
    ELSE.
      LOOP AT ir-levels INTO level.
        number = number + 1.
        IF level-loop <> entry-at.
          CONTINUE.
        ENDIF.
        IF several = abap_false.
          line = |switch { entry-name }.Level \{|.
          APPEND line TO lines.
          several = abap_true.
        ENDIF.
        line = |case { number }:|.
        APPEND line TO lines.
        CLEAR body.
        sum_in_level( EXPORTING ir = ir entry = entry level = number CHANGING lines = body ).
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      ENDLOOP.
      CLEAR body.
      sum_in_level( EXPORTING ir = ir entry = entry level = 0 CHANGING lines = body ).
      IF several = abap_true.
        line = `default:`.
        APPEND line TO lines.
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
        line = `}`.
        APPEND line TO lines.
      ELSE.
        add_lines( EXPORTING more = body prefix = `` CHANGING lines = lines ).
      ENDIF.
    ENDIF.
    READ TABLE ir-sources INTO target INDEX entry-target.
    IF target-write = abap_true.
      written_line( EXPORTING ir = ir source = entry-target CHANGING lines = lines ).
    ENDIF.
  ENDMETHOD.

  METHOD sum_in_level.
    DATA row TYPE zabap2g_ir=>ty_level.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA key TYPE zabap2g_ir=>ty_leaves.
    DATA behind TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA zeros TYPE ty_strings.
    DATA adds TYPE ty_strings.
    DATA type TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA value TYPE string.
    DATA line TYPE string.

    row-table = entry-table_id.
    IF level <> 0.
      READ TABLE ir-levels INTO row INDEX level.
    ENDIF.
    READ TABLE ir-tables INTO table_type INDEX row-table.
    " in no level an elementary work area keeps its value
    IF level = 0 AND table_type-row_type <> `structure`.
      RETURN.
    ENDIF.
    source-type = table_type-row_type.
    source-length = table_type-row_length.
    source-decimals = table_type-row_decimals.
    source-structure = table_type-row_structure.
    source-table = table_type-row_table.
    type = go_type( source ).
    level_leaves( EXPORTING ir = ir level = row CHANGING key = key behind = behind ).
    LOOP AT behind INTO leaf.
      IF leaf-type = `table`.
        line = `abap.SumNotNumeric()`.
        APPEND line TO lines.
        RETURN.
      ENDIF.
      a = key_access( row = `wa` path = leaf-name ).
      b = key_access( row = `r` path = leaf-name ).
      line = collect_call( leaf = leaf a = a b = b ).
      IF line IS INITIAL.
        CONTINUE.
      ENDIF.
      APPEND line TO adds.
      CASE leaf-type.
        WHEN `i` OR `int8` OR `b` OR `s` OR `f`.
          line = |{ a } = 0|.
        WHEN OTHERS.
          source = leaf_source( ir = ir table = row-table path = leaf-name ).
          value = go_initial( source ).
          line = |{ a } = { value }|.
      ENDCASE.
      APPEND line TO zeros.
    ENDLOOP.
    IF adds IS INITIAL AND row-path IS INITIAL.
      RETURN.
    ENDIF.
    line = `{`.
    APPEND line TO lines.
    value = work_pointer( ir = ir table = row-table target = entry-target ).
    line = |\twa := { value }|.
    APPEND line TO lines.
    IF row-path IS NOT INITIAL.
      " the rows of the level are found also where there is nothing to add: without a current row the program ends
      value = same_level( ir = ir level = row a = `r` b = `wa` ).
      value = |{ entry-table }.LevelSpan({ entry-name }, func(r *{ type }) bool \{ return { value } \})|.
      IF adds IS INITIAL.
        line = |\t{ value }|.
      ELSE.
        line = |\tfrom, to := { value }|.
      ENDIF.
    ELSE.
      line = |\tfrom, to := int32(0), { entry-table }.Lines()|.
    ENDIF.
    APPEND line TO lines.
    IF adds IS NOT INITIAL.
      add_lines( EXPORTING more = zeros prefix = |\t| CHANGING lines = lines ).
      line = |\t{ entry-table }.EachRow(from, to, func(r *{ type }) \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = adds prefix = |\t\t| CHANGING lines = lines ).
      line = |\t\})|.
      APPEND line TO lines.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD try_statement.
    DATA level TYPE i.
    DATA body TYPE ty_strings.
    DATA body_closure TYPE ty_strings.
    DATA handler TYPE ty_strings.
    DATA handler_body TYPE ty_strings.
    DATA cleanup TYPE ty_strings.
    DATA catches TYPE ty_strings.
    DATA call TYPE ty_strings.
    DATA cases TYPE ty_strings.
    DATA names TYPE ty_strings.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA escape TYPE ty_escape.
    DATA kept TYPE ty_escapes.
    DATA target TYPE ty_target.
    DATA next TYPE i.
    DATA k TYPE i.
    DATA count TYPE i.
    DATA name TYPE string.
    DATA text TYPE string.
    DATA line TYPE string.
    DATA go TYPE string.
    DATA returns TYPE abap_bool.

    state-escape_depth = state-escape_depth + 1.
    level = state-escape_depth.
    block( EXPORTING ir = ir list = statement-body CHANGING state = state lines = body ).
    closure( EXPORTING head = `func() string` body = body CHANGING lines = body_closure ).
    IF statement-branches = 0.
      line = `nil`.
      APPEND line TO handler.
    ELSE.
      line = `switch k {`.
      APPEND line TO handler_body.
      k = 0.
      next = statement-branches.
      WHILE next <> 0.
        READ TABLE ir-branches INTO branch INDEX next.
        line = |case { k }:|.
        APPEND line TO handler_body.
        CLEAR body.
        block( EXPORTING ir = ir list = branch-body CHANGING state = state lines = body ).
        add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = handler_body ).
        k = k + 1.
        next = branch-next.
      ENDWHILE.
      line = `}`.
      APPEND line TO handler_body.
      closure( EXPORTING head = `func(k int, x *abap.Exception) string` body = handler_body CHANGING lines = handler ).
    ENDIF.
    IF statement-otherwise = 0.
      line = `nil`.
      APPEND line TO cleanup.
    ELSE.
      line = `func(x *abap.Exception) {`.
      APPEND line TO cleanup.
      CLEAR body.
      block( EXPORTING ir = ir list = statement-otherwise CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = cleanup ).
      line = `}`.
      APPEND line TO cleanup.
    ENDIF.
    LOOP AT state-escapes INTO escape.
      IF escape-level = level.
        APPEND escape-name TO names.
      ELSE.
        INSERT escape INTO TABLE kept.
      ENDIF.
    ENDLOOP.
    state-escapes = kept.
    state-escape_depth = state-escape_depth - 1.

    IF statement-branches = 0.
      text = `nil`.
    ELSE.
      text = |catches{ statement-branches }|.
    ENDIF.
    APPEND text TO catches.

    line = `session.Try(`.
    APPEND line TO call.
    argument( EXPORTING arg = body_closure separator = `` CHANGING lines = call ).
    argument( EXPORTING arg = catches separator = `, ` CHANGING lines = call ).
    argument( EXPORTING arg = handler separator = `, ` CHANGING lines = call ).
    argument( EXPORTING arg = cleanup separator = `, ` CHANGING lines = call ).
    CLEAR catches.
    text = `false`.
    IF find( val = statement-options sub = ` into` ) >= 0.
      text = `true`.
    ENDIF.
    APPEND text TO catches.
    argument( EXPORTING arg = catches separator = `, ` CHANGING lines = call ).
    count = lines( call ).
    READ TABLE call INTO line INDEX count.
    line = |{ line })|.
    MODIFY call FROM line INDEX count.
    IF lines( names ) = 0.
      add_lines( EXPORTING more = call prefix = `` CHANGING lines = lines ).
      RETURN.
    ENDIF.

    returns = abap_false.
    LOOP AT names INTO name.
      READ TABLE state-targets INTO target WITH TABLE KEY name = name.
      IF target-depth = state-escape_depth.
        line = |case "{ name }":|.
        APPEND line TO cases.
        go = jump_here( EXPORTING kind = target-kind loop = target-loop CHANGING state = state ).
        line = |\t{ go }|.
        APPEND line TO cases.
      ELSE.
        escape-level = state-escape_depth.
        escape-name = name.
        INSERT escape INTO TABLE state-escapes.
        returns = abap_true.
      ENDIF.
    ENDLOOP.
    IF returns = abap_true.
      line = `default:`.
      APPEND line TO cases.
      line = |\treturn j|.
      APPEND line TO cases.
    ENDIF.
    READ TABLE call INTO line INDEX 1.
    line = |if j := { line }|.
    MODIFY call FROM line INDEX 1.
    count = lines( call ).
    READ TABLE call INTO line INDEX count.
    line = |{ line }; j != "" \{|.
    MODIFY call FROM line INDEX count.
    add_lines( EXPORTING more = call prefix = `` CHANGING lines = lines ).
    line = |\tswitch j \{|.
    APPEND line TO lines.
    add_lines( EXPORTING more = cases prefix = |\t| CHANGING lines = lines ).
    line = |\t\}|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD raise.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA go TYPE string.
    DATA resumable TYPE string.
    DATA prefix TYPE string.
    DATA line TYPE string.

    resumable = `false`.
    IF find( val = statement-options sub = ` resumable` ) >= 0.
      resumable = `true`.
    ENDIF.
    go = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    IF statement-class = 0.
      " the class of the object, which the initial reference does not have
      line = `{`.
      APPEND line TO lines.
      line = |\to := { go }.Raised()|.
      APPEND line TO lines.
      line = |\tsession.Raise(exceptionKeys[o.P.class-1], o, { resumable })|.
      IF statement-options = ` shortdump`.
        line = |\tabap.Shortdump(exceptionKeys[o.P.class-1], o)|.
      ENDIF.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    READ TABLE ir-object_classes INTO class INDEX statement-class.
    IF statement-options = ` shortdump`.
      line = |abap.Shortdump("{ class-key }", { go })|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    IF find( val = statement-options sub = ` held` ) >= 0.
      line = |if { go }.P != nil \{|.
      APPEND line TO lines.
      prefix = |\t|.
    ELSEIF find( val = statement-options sub = ` wanted` ) >= 0.
      line = |if !session.Wanted("{ class-key }") \{|.
      APPEND line TO lines.
      line = |\tsession.Raise("{ class-key }", nil, { resumable })|.
      APPEND line TO lines.
      line = `} else {`.
      APPEND line TO lines.
      prefix = |\t|.
    ENDIF.
    line = |{ prefix }session.Raise("{ class-key }", { go }, { resumable })|.
    APPEND line TO lines.
    IF prefix IS NOT INITIAL.
      line = `}`.
      APPEND line TO lines.
    ENDIF.
  ENDMETHOD.

  METHOD handled.
    DATA number TYPE zabap2g_ir=>ty_source.
    DATA parts TYPE ty_strings.
    DATA part TYPE string.
    DATA index TYPE string.
    DATA value TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO number INDEX statement-variable.
    line = `session.Sy.Subrc = 0`.
    APPEND line TO lines.
    IF statement-options IS INITIAL.
      RETURN.
    ENDIF.
    line = |switch { go_name( number ) } \{|.
    APPEND line TO lines.
    value = statement-options+1.
    SPLIT value AT ` ` INTO TABLE parts.
    LOOP AT parts INTO part.
      SPLIT part AT `:` INTO index value.
      line = |case { index }:|.
      APPEND line TO lines.
      IF value(1) = `!`.
        line = |\tpanic(abap.Unhandled("{ value+1 }"))|.
      ELSE.
        line = |\tsession.Sy.Subrc = { operand_at( EXPORTING ir = ir id = CONV i( value ) CHANGING state = state ) }|.
      ENDIF.
      APPEND line TO lines.
    ENDLOOP.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD has_declared.
    READ TABLE ir-statements WITH KEY kind = `try` TRANSPORTING NO FIELDS.
    yes = abap_false.
    IF sy-subrc = 0 AND ir-methods IS NOT INITIAL.
      yes = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD declared.
    DATA class TYPE zabap2g_ir=>ty_exception_class.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA index TYPE i.
    DATA line TYPE string.

    line = ``.
    APPEND line TO lines.
    line = `// declared is what the procedures declare with RAISING.`.
    APPEND line TO lines.
    line = `var declared = abap.Declared{`.
    APPEND line TO lines.
    line = |\tSupers: map[string]string\{|.
    APPEND line TO lines.
    LOOP AT ir-exception_classes INTO class.
      line = |\t\t"{ class-key }": "{ class-super }",|.
      APPEND line TO lines.
    ENDLOOP.
    line = |\t\},|.
    APPEND line TO lines.
    line = |\tProcedures: map[string]abap.Raising\{|.
    APPEND line TO lines.
    LOOP AT ir-methods INTO entry.
      index = index + 1.
      IF entry-abstract = abap_true OR entry-missing IS NOT INITIAL OR entry-event <> 0.
        " DEFAULT FAIL raises its exception at the call, and RAISE EVENT only passes on what its handlers let out
        CONTINUE.
      ENDIF.
      line = |\t\t"{ method_name( method = index entry = entry ) }": \{|.
      IF entry-raising IS NOT INITIAL.
        line = |{ line }Classes: []string\{"{ replace( val = entry-raising sub = `,` with = `", "` occ = 0 ) }"\}|.
      ENDIF.
      IF entry-resumable IS NOT INITIAL.
        line = |{ line }, Resumable: []string\{"{ replace( val = entry-resumable sub = `,` with = `", "` occ = 0 ) }"\}|.
      ENDIF.
      line = |{ line }\},|.
      APPEND line TO lines.
    ENDLOOP.
    line = |\t\},|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD exceptions.
    DATA statement TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA root TYPE zabap2g_ir=>ty_object_class.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA classes TYPE ty_strings.
    DATA name TYPE string.
    DATA number TYPE i.
    DATA next TYPE i.
    DATA keys TYPE abap_bool.
    DATA line TYPE string.

    LOOP AT ir-statements INTO statement.
      IF statement-kind = `raise` AND statement-class = 0.
        keys = abap_true.
      ENDIF.
      IF statement-kind <> `try` OR statement-branches = 0.
        CONTINUE.
      ENDIF.
      line = ``.
      APPEND line TO lines.
      line = |// catches{ statement-branches } are the CATCH clauses of a TRY.|.
      APPEND line TO lines.
      line = |var catches{ statement-branches } = []abap.Catch\{|.
      APPEND line TO lines.
      next = statement-branches.
      WHILE next <> 0.
        READ TABLE ir-branches INTO branch INDEX next.
        next = branch-next.
        CLEAR classes.
        SPLIT branch-classes AT `,` INTO TABLE classes.
        line = ``.
        LOOP AT classes INTO name.
          IF line IS NOT INITIAL.
            line = line && `, `.
          ENDIF.
          line = |{ line }"{ name }"|.
        ENDLOOP.
        line = |Classes: []string\{{ line }\}\},|.
        IF branch-before = abap_true.
          line = |Before: true, { line }|.
        ENDIF.
        line = |\t\{Into: { go_bool( branch-into ) }, { line }|.
        APPEND line TO lines.
      ENDWHILE.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
    IF keys = abap_true.
      line = ``.
      APPEND line TO lines.
      line = `// exceptionKeys are the names that the CATCH clauses know the classes by, by their numbers.`.
      APPEND line TO lines.
      line = `var exceptionKeys = [...]string{`.
      APPEND line TO lines.
      LOOP AT ir-object_classes INTO class.
        line = |\t"{ class-key }",|.
        APPEND line TO lines.
      ENDLOOP.
      line = `}`.
      APPEND line TO lines.
    ENDIF.
    READ TABLE ir-sources INTO source WITH KEY kind = `caught`.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    READ TABLE ir-object_classes INTO class WITH KEY key = `CX_ROOT`.
    READ TABLE ir-object_classes INTO root INDEX class-root.
    line = ``.
    APPEND line TO lines.
    line = `// caught is the object of the exception x: the one raised, or a new one for an exception that the runtime raised.`.
    APPEND line TO lines.
    line = |func caught(session *program, x *abap.Exception) abap.ObjectOf[s{ root-structure }] \{|.
    APPEND line TO lines.
    line = |\tif o, ok := x.Object.(abap.ObjectOf[s{ root-structure }]); ok \{|.
    APPEND line TO lines.
    line = |\t\treturn o|.
    APPEND line TO lines.
    line = |\t\}|.
    APPEND line TO lines.
    line = |\tsubrc := session.Sy.Subrc|.
    APPEND line TO lines.
    line = |\tdefer func() \{ session.Sy.Subrc = subrc \}()|.
    APPEND line TO lines.
    line = |\tswitch x.Class \{|.
    APPEND line TO lines.
    LOOP AT ir-object_classes INTO class.
      number = number + 1.
      IF class-created = abap_false OR find( val = class-key sub = `CX_SY_` ) <> 0.
        CONTINUE.
      ENDIF.
      line = |\tcase "{ class-key }":|.
      APPEND line TO lines.
      line = |\t\to := newO{ number }(session)|.
      APPEND line TO lines.
      " the attributes that the runtime gave the exception
      LOOP AT ir-components INTO component WHERE structure = class-structure.
        IF component-type <> `i` AND component-type <> `string`.
          CONTINUE.
        ENDIF.
        name = object_field( pointer = `o.P` name = component-name ).
        IF find( val = component-name sub = `%` ) < 0.
          name = |abap.ObjectAs[s{ class-structure }](o.P).{ go_field( component-name ) }|.
        ENDIF.
        line = to_upper( component-name ).
        IF find( val = line sub = `%` ) > 0.
          line = substring_before( val = line sub = `%` ).
        ENDIF.
        line = |\t\t{ name } = abap.Attribute(x, "{ line }", { name })|.
        APPEND line TO lines.
      ENDLOOP.
      LOOP AT ir-components INTO component WHERE structure = class-structure.
        IF component-name = `previous` OR find( val = component-name sub = `previous%` ) = 0.
          line = |\t\tif x.Previous != nil \{|.
          APPEND line TO lines.
          line = |\t\t\t{ object_field( pointer = `o.P` name = component-name ) } = caught(session, x.Previous)|.
          APPEND line TO lines.
          line = |\t\t\}|.
          APPEND line TO lines.
          EXIT.
        ENDIF.
      ENDLOOP.
      line = |\t\treturn x.Keep(o).(abap.ObjectOf[s{ root-structure }])|.
      APPEND line TO lines.
    ENDLOOP.
    line = |\t\}|.
    APPEND line TO lines.
    line = |\tpanic("no object for the exception " + x.Class)|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
    READ TABLE ir-sources INTO source WITH KEY kind = `caught` late = abap_true.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    READ TABLE ir-object_classes INTO class WITH KEY key = `CX_ROOT`.
    LOOP AT ir-components INTO component WHERE structure = class-structure.
      IF component-name = `is_resumable` OR find( val = component-name sub = `is_resumable%` ) = 0.
        name = object_field( pointer = `o.P` name = component-name ).
        EXIT.
      ENDIF.
    ENDLOOP.
    line = ``.
    APPEND line TO lines.
    line = `// caughtBefore is caught for CATCH BEFORE UNWIND, which sets IS_RESUMABLE.`.
    APPEND line TO lines.
    line = |func caughtBefore(session *program, x *abap.Exception) abap.ObjectOf[s{ root-structure }] \{|.
    APPEND line TO lines.
    line = |\to := caught(session, x)|.
    APPEND line TO lines.
    line = |\t{ name } = "\\x00 "|.
    APPEND line TO lines.
    line = |\tif x.Resumable() \{|.
    APPEND line TO lines.
    line = |\t\t{ name } = "\\x00X"|.
    APPEND line TO lines.
    line = |\t\}|.
    APPEND line TO lines.
    line = |\treturn o|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD closure.
    DATA line TYPE string.

    line = |{ head } \{|.
    APPEND line TO lines.
    add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
    line = |\treturn ""|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD argument.
    DATA line TYPE string.
    DATA first TYPE string.
    DATA count TYPE i.

    count = lines( lines ).
    READ TABLE lines INTO line INDEX count.
    READ TABLE arg INTO first INDEX 1.
    line = line && separator && first.
    MODIFY lines FROM line INDEX count.
    LOOP AT arg INTO line FROM 2.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD leave.
    DATA target TYPE ty_target.
    DATA old TYPE ty_target.
    DATA escape TYPE ty_escape.
    DATA index TYPE i.
    DATA found TYPE i.

    IF depth < state-escape_depth.
      target-name = name.
      target-depth = depth.
      target-kind = kind.
      target-loop = loop.
      found = 0.
      index = 0.
      LOOP AT state-targets INTO old.
        index = index + 1.
        IF old-name = name.
          found = index.
        ENDIF.
      ENDLOOP.
      IF found <> 0.
        DELETE state-targets INDEX found.
      ENDIF.
      INSERT target INTO TABLE state-targets.
      escape-level = state-escape_depth.
      escape-name = name.
      INSERT escape INTO TABLE state-escapes.
      go = |return "{ name }"|.
      RETURN.
    ENDIF.
    go = jump_here( EXPORTING kind = kind loop = loop CHANGING state = state ).
  ENDMETHOD.

  METHOD jump_here.
    DATA entry TYPE ty_loop.

    CASE kind.
      WHEN `break` OR `continue`.
        READ TABLE state-loops INTO entry INDEX loop.
        entry-used = abap_true.
        MODIFY state-loops FROM entry INDEX loop.
        go = |{ kind } loop{ entry-number }|.
      WHEN `return`.
        go = `return`.
      WHEN OTHERS.
        state-block_used = abap_true.
        go = |break block{ state-block_number }|.
    ENDCASE.
  ENDMETHOD.

  METHOD jump.
    DATA entry TYPE ty_loop.
    DATA index TYPE i.
    DATA name TYPE string.
    DATA letter TYPE string.

    index = lines( state-loops ).
    IF index = 0.
      internal_error( `EXIT, CONTINUE or CHECK outside a loop` ).
    ENDIF.
    READ TABLE state-loops INTO entry INDEX index.
    letter = kind(1).
    name = |{ letter }{ entry-number }|.
    go = leave( EXPORTING name = name depth = entry-depth kind = kind loop = index CHANGING state = state ).
  ENDMETHOD.

  METHOD leave_block.
    DATA name TYPE string.

    IF state-block_last = abap_true.
      go = leave( EXPORTING name = `r` depth = 0 kind = `return` loop = 0 CHANGING state = state ).
      RETURN.
    ENDIF.
    name = |k{ state-block_number }|.
    go = leave( EXPORTING name = name depth = 0 kind = `block` loop = 0 CHANGING state = state ).
  ENDMETHOD.

  METHOD condition.
    DATA row TYPE zabap2g_ir=>ty_condition.
    DATA parameter TYPE zabap2g_ir=>ty_argument.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA left TYPE zabap2g_ir=>ty_source.
    DATA hoisted TYPE ty_strings.
    DATA op TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA ta TYPE string.
    DATA tb TYPE string.
    DATA rank TYPE i.
    DATA line TYPE string.

    READ TABLE ir-conditions INTO row INDEX id.
    CASE row-kind.
      WHEN `compare` OR `compare_padded` OR `operate`.
        hoist_compared( EXPORTING ir = ir left = row-left right = row-right CHANGING state = state lines = hoisted ).
        go = compare_values( EXPORTING ir = ir row = row CHANGING state = state ).
        go = relational( hoisted = hoisted go = go ).
      WHEN `compare_structure` OR `compare_fragments` OR `compare_field` OR `compare_table`.
        op = go_compare( row-op ).
        hoist_compared( EXPORTING ir = ir left = row-left right = row-right CHANGING state = state lines = hoisted ).
        go = structure_compare( EXPORTING ir = ir row = row op = op CHANGING state = state ).
        go = relational( hoisted = hoisted go = go ).
      WHEN `compare_calc`.
        op = go_compare( row-op ).
        hoist_calculations( EXPORTING ir = ir row = row CHANGING state = state lines = hoisted ).
        rank = comparison_rank( ir = ir left = row-left right = row-right high = 0 ).
        a = calculated_comparand( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        b = calculated_comparand( EXPORTING ir = ir id = row-right rank = rank CHANGING state = state ).
        go = compare_comparands( rank = rank a = a b = b op = op ).
        go = relational( hoisted = hoisted go = go ).
      WHEN `between_calc`.
        " the subfields of high are computed before the comparison with low; exact as long as computing them raises
        " nothing, so not where high calls a method: then all of high comes after that comparison
        rank = comparison_rank( ir = ir left = row-left right = row-right high = row-high ).
        IF has_table_function( ir = ir id = row-left ) = abap_true
            OR has_table_function( ir = ir id = row-right ) = abap_true.
          hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
          hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted ).
        ENDIF.
        hoist_expr( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
        hoist_expr( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted ).
        IF rank <> 0 AND has_table_function( ir = ir id = row-high ) = abap_true.
          a = static_comparand( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
          b = static_comparand( EXPORTING ir = ir id = row-right rank = rank CHANGING state = state ).
          line = |bx, bl := { a }, { b }|.
          APPEND line TO hoisted.
          tb = compare_comparands( rank = rank a = `bx` b = `bl` op = `>=` ).
          line = |if !{ tb } \{ return false \}|.
          APPEND line TO hoisted.
          hoist_expr( EXPORTING ir = ir id = row-high CHANGING state = state lines = hoisted ).
          ta = static_comparand( EXPORTING ir = ir id = row-high rank = rank CHANGING state = state ).
          go = compare_comparands( rank = rank a = `bx` b = ta op = `<=` ).
          go = relational( hoisted = hoisted go = go ).
          RETURN.
        ENDIF.
        hoist_expr( EXPORTING ir = ir id = row-high CHANGING state = state lines = hoisted ).
        IF rank <> 0.
          " the operand and low first; high only when the operand is not below low, as abap.MustBetweenCalculated
          a = static_comparand( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
          b = static_comparand( EXPORTING ir = ir id = row-right rank = rank CHANGING state = state ).
          ta = static_comparand( EXPORTING ir = ir id = row-high rank = rank CHANGING state = state ).
          tb = compare_comparands( rank = rank a = `bx` b = `bl` op = `>=` ).
          ta = compare_comparands( rank = rank a = `bx` b = ta op = `<=` ).
          go = |func() bool \{ bx, bl := { a }, { b }; return { tb } && { ta } \}()|.
          go = relational( hoisted = hoisted go = go ).
          RETURN.
        ENDIF.
        a = expr( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = expr( EXPORTING ir = ir id = row-right CHANGING state = state ).
        ta = expr( EXPORTING ir = ir id = row-high CHANGING state = state ).
        go = |abap.MustBetweenCalculated({ a }, { b }, { ta })|.
        go = relational( hoisted = hoisted go = go ).
      WHEN `compare_bits`.
        go = compare_bits( EXPORTING ir = ir row = row CHANGING state = state ).
      WHEN `between_bits`.
        go = between_bits( EXPORTING ir = ir row = row CHANGING state = state ).
      WHEN `supplied`.
        READ TABLE ir-arguments INTO parameter INDEX row-left.
        READ TABLE ir-sources INTO left INDEX parameter-source.
        go = supplied_name( left ).
      WHEN `requested`.
        READ TABLE ir-sources INTO left INDEX row-left.
        go = supplied_name( left ).
      WHEN `assigned`.
        READ TABLE ir-sources INTO left INDEX row-left.
        a = symbol_name( left ).
        go = |{ a }.Bound()|.
      WHEN `bound`.
        hoist( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        go = relational( hoisted = hoisted go = |{ a }.Bound()| ).
      WHEN `instance`.
        hoist( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = `false`.
        IF row-op = `initial`.
          b = `true`.
        ENDIF.
        go = relational( hoisted = hoisted go = |is{ row-right }({ a }.P, { b })| ).
      WHEN `compare_ref`.
        hoist_compared( EXPORTING ir = ir left = row-left right = row-right CHANGING state = state lines = hoisted ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |abap.SameRef({ a }, { b })|.
        READ TABLE ir-sources INTO left INDEX row-left.
        IF is_object( ir = ir reference = left-table ) = abap_true.
          go = |abap.SameObject({ a }, { b })|.
        ENDIF.
        IF row-op = `<>`.
          go = |!{ go }|.
        ENDIF.
        go = relational( hoisted = hoisted go = go ).
      WHEN `initial`.
        hoist( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
        ta = type_value( EXPORTING ir = ir id = row-left CHANGING state = state ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        READ TABLE ir-sources INTO left INDEX row-left.
        IF left-kind <> `substring` AND left-type = `structure`.
          ta = initial_name( left-structure ).
          go = |{ ta }({ a })|.
        ELSEIF left-type = `table`.
          go = |({ a }.Lines() == 0)|.
          READ TABLE ir-tables INTO table INDEX left-table.
          IF table-secondary IS NOT INITIAL.
            " no access to the table
            go = |{ a }.Empty()|.
          ENDIF.
        ELSEIF left-type = `dref`.
          go = |{ a }.IsInitial()|.
        ELSE.
          go = |abap.IsInitial({ ta }, { a })|.
        ENDIF.
        go = relational( hoisted = hoisted go = go ).
      WHEN `predicate`.
        " a predicate function, a Go bool
        go = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
      WHEN `in`.
        go = in_table( EXPORTING ir = ir row = row CHANGING state = state ).
      WHEN `in_pattern`.
        ta = type_value( EXPORTING ir = ir id = row-left CHANGING state = state ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        tb = type_value( EXPORTING ir = ir id = row-right CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
        op = type_value( EXPORTING ir = ir id = row-high CHANGING state = state ).
        go = operand_at( EXPORTING ir = ir id = row-high CHANGING state = state ).
        go = |abap.MustInPattern(&session.Sy, { ta }, { a }, { tb }, { b }, { op }, { go })|.
      WHEN `in_fail`.
        go = |abap.InFails("{ row-op }")|.
      WHEN `not`.
        a = condition( EXPORTING ir = ir id = row-left CHANGING state = state ).
        go = |!{ a }|.
      WHEN `and`.
        a = condition( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = condition( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |({ a } && { b })|.
      WHEN `or`.
        a = condition( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = condition( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |({ a } \|\| { b })|.
      WHEN `equiv`.
        a = condition( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = condition( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |({ a } == { b })|.
      WHEN OTHERS.
        internal_error( |condition { row-kind } is not emitted| ).
    ENDCASE.
  ENDMETHOD.

  METHOD assertion.
    DATA row TYPE zabap2g_ir=>ty_condition.
    DATA rank TYPE i.
    DATA op TYPE string.
    DATA go TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA ta TYPE string.
    DATA tb TYPE string.
    DATA line TYPE string.

    READ TABLE ir-conditions INTO row INDEX id.
    CASE row-kind.
      WHEN `compare` OR `compare_padded` OR `operate`.
        hoist_compared( EXPORTING ir = ir left = row-left right = row-right CHANGING state = state lines = lines ).
        hold_asserted( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        hold_asserted( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
        go = compare_values( EXPORTING ir = ir row = row CHANGING state = state ).
        ta = type_value( EXPORTING ir = ir id = row-left CHANGING state = state ).
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        tb = type_value( EXPORTING ir = ir id = row-right CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
        a = |abap.Shown({ ta }, { a })|.
        b = |abap.Shown({ tb }, { b })|.
      WHEN `compare_calc`.
        hoist_calculations( EXPORTING ir = ir row = row CHANGING state = state lines = lines ).
        rank = comparison_rank( ir = ir left = row-left right = row-right high = 0 ).
        a = calculated_comparand( EXPORTING ir = ir id = row-left rank = rank CHANGING state = state ).
        b = calculated_comparand( EXPORTING ir = ir id = row-right rank = rank CHANGING state = state ).
        state-count = state-count + 1.
        line = |left{ state-count }, right{ state-count } := { a }, { b }|.
        APPEND line TO lines.
        a = |left{ state-count }|.
        b = |right{ state-count }|.
        op = go_compare( row-op ).
        go = compare_comparands( rank = rank a = a b = b op = op ).
        a = |abap.ShownCalculated({ a })|.
        b = |abap.ShownCalculated({ b })|.
      WHEN OTHERS.
        go = condition( EXPORTING ir = ir id = id CHANGING state = state ).
        line = |abap.Assert({ go })|.
        APPEND line TO lines.
        RETURN.
    ENDCASE.
    line = |if !{ go } \{|.
    APPEND line TO lines.
    line = |\tabap.AssertFails({ a }, "{ row-op }", { b })|.
    APPEND line TO lines.
    APPEND `}` TO lines.
  ENDMETHOD.

  METHOD hold_asserted.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA held TYPE ty_temporary.
    DATA line TYPE string.

    READ TABLE state-temporaries WITH TABLE KEY source = id TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    CASE source-kind.
      WHEN `call` OR `cast` OR `string_function` OR `template` OR `embedded` OR `calculation` OR `table_function` OR `truth`.
      WHEN OTHERS.
        " the row of a table expression is searched each time it is read
        IF find( val = source-name sub = `%line` ) < 0.
          RETURN.
        ENDIF.
    ENDCASE.
    line = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    state-count = state-count + 1.
    held-source = id.
    held-name = |as{ state-count }|.
    INSERT held INTO TABLE state-held.
    line = |{ held-name } := { line }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD compare_values.
    DATA left TYPE zabap2g_ir=>ty_source.
    DATA right TYPE zabap2g_ir=>ty_source.
    DATA op TYPE string.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA ta TYPE string.
    DATA tb TYPE string.

    op = go_compare( row-op ).
    IF row-kind = `compare`.
      READ TABLE ir-sources INTO left INDEX row-left.
      READ TABLE ir-sources INTO right INDEX row-right.
      IF ( left-kind = `variable` OR left-kind = `component` OR left-kind = `conversion` ) AND left-type = `f`
          AND ( right-kind = `variable` OR right-kind = `component` OR right-kind = `conversion` )
          AND right-type = `f`.
        " a NaN orders two statically typed f, CONV f( ) included, otherwise than other data objects
        a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
        b = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
        go = |(abap.CompareFloat({ a }, { b }) { op } 0)|.
        RETURN.
      ENDIF.
      go = static_compare( EXPORTING ir = ir left = row-left right = row-right op = op CHANGING state = state ).
      IF go IS NOT INITIAL.
        RETURN.
      ENDIF.
    ENDIF.
    ta = type_value( EXPORTING ir = ir id = row-left CHANGING state = state ).
    a = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
    tb = type_value( EXPORTING ir = ir id = row-right CHANGING state = state ).
    b = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
    CASE row-kind.
      WHEN `compare`.
        go = |(abap.MustCompare({ ta }, { a }, { tb }, { b }) { op } 0)|.
      WHEN `compare_padded`.
        go = |(abap.CompareBits({ a }, { b }) { op } 0)|.
      WHEN OTHERS.
        op = row-op.
        IF strlen( op ) > 5 AND op(5) = `BYTE-`.
          op = |Byte{ op+5 }|.
        ENDIF.
        go = |abap.MustOperate(&session.Sy, abap.Op{ op }, { ta }, { a }, { tb }, { b })|.
    ENDCASE.
  ENDMETHOD.

  METHOD hoist_calculations.
    IF has_table_function( ir = ir id = row-left ) = abap_true
        OR has_table_function( ir = ir id = row-right ) = abap_true.
      hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
      hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
    ENDIF.
    hoist_expr( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
    hoist_expr( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD calculated_comparand.
    IF rank = 0.
      go = expr( EXPORTING ir = ir id = id CHANGING state = state ).
    ELSE.
      go = static_comparand( EXPORTING ir = ir id = id rank = rank CHANGING state = state ).
    ENDIF.
  ENDMETHOD.

  METHOD in_table.
    DATA hoisted TYPE ty_strings.
    DATA held TYPE ty_temporary.
    DATA variable TYPE zabap2g_ir=>ty_source.
    DATA part TYPE zabap2g_ir=>ty_condition.
    DATA labels TYPE ty_strings.
    DATA label TYPE string.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA table TYPE string.
    DATA sign TYPE string.
    DATA option TYPE string.
    DATA value TYPE string.
    DATA cases TYPE string.
    DATA next TYPE i.

    " the operand once, ahead of the rows: a call, a function or the row of a table expression in a variable
    hoist( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
    READ TABLE ir-sources INTO variable INDEX row-left.
    IF variable-kind = `call` OR variable-kind = `string_function` OR variable-kind = `template`
        OR variable-kind = `embedded` OR variable-kind = `table_function` OR variable-kind = `truth`
        OR find( val = variable-name sub = `%line` ) = 0 OR find( val = variable-name sub = `%value` ) = 0.
      value = operand_at( EXPORTING ir = ir id = row-left CHANGING state = state ).
      state-count = state-count + 1.
      held-source = row-left.
      held-name = |in{ state-count }|.
      INSERT held INTO TABLE state-held.
      value = |{ held-name } := { value }|.
      APPEND value TO hoisted.
    ENDIF.
    table = operand_at( EXPORTING ir = ir id = row-right CHANGING state = state ).
    READ TABLE ir-sources INTO variable INDEX row-high.
    name = go_name( variable ).
    type = go_type( variable ).
    READ TABLE ir-conditions INTO part INDEX row-next.
    sign = operand_at( EXPORTING ir = ir id = part-left CHANGING state = state ).
    option = operand_at( EXPORTING ir = ir id = part-right CHANGING state = state ).
    next = part-next.
    APPEND `InEQ` TO labels.
    APPEND `InGT` TO labels.
    APPEND `InLT` TO labels.
    APPEND `InBT` TO labels.
    LOOP AT labels INTO label.
      READ TABLE ir-conditions INTO part INDEX next.
      value = condition( EXPORTING ir = ir id = next CHANGING state = state ).
      cases = |{ cases } case abap.{ label }: return { value };|.
      next = part-next.
    ENDLOOP.
    " CP
    value = condition( EXPORTING ir = ir id = next CHANGING state = state ).
    go = |abap.InTable({ table }, func({ name } *{ type }) (string, string) \{ return { sign }, { option } \}, |
      && |func({ name } *{ type }, o int) bool \{ switch o \{{ cases } \}; return { value } \})|.
    go = relational( hoisted = hoisted go = go ).
  ENDMETHOD.

  METHOD go_compare.
    CASE op.
      WHEN `=`.
        go = `==`.
      WHEN `<>`.
        go = `!=`.
      WHEN OTHERS.
        go = op.
    ENDCASE.
  ENDMETHOD.

  METHOD static_compare.
    DATA a TYPE zabap2g_ir=>ty_source.
    DATA b TYPE zabap2g_ir=>ty_source.
    DATA fa TYPE string.
    DATA fb TYPE string.
    DATA form TYPE string.
    DATA va TYPE string.
    DATA vb TYPE string.

    READ TABLE ir-sources INTO a INDEX left.
    READ TABLE ir-sources INTO b INDEX right.
    IF a-kind = `substring` OR a-kind = `function` OR a-kind = `result`
        OR b-kind = `substring` OR b-kind = `function` OR b-kind = `result`.
      RETURN.
    ENDIF.
    fa = compare_family( a-type ).
    fb = compare_family( b-type ).
    " the comparison type of the pair decides the form
    IF fa = `int` AND fb = `int`.
      " i or int8: an int8 holds every integer exactly
      IF a-type = b-type.
        form = `native`.
      ELSE.
        form = `int64`.
      ENDIF.
    ELSEIF a-type = b-type
        AND ( a-type = `string` OR a-type = `xstring` OR a-type = `d` OR a-type = `t` OR a-type = `utclong` ).
      form = `native`.
    ELSEIF ( a-type = `x` AND b-type = `xstring` ) OR ( a-type = `xstring` AND b-type = `x` ).
      " the comparison type xstring: the bytes as they are
      form = `native`.
    ELSEIF a-type = b-type AND ( a-type = `c` OR a-type = `n` OR a-type = `x` ).
      " a field holds exactly its length, so two of one length compare as they are
      IF a-length = b-length.
        form = `native`.
      ELSE.
        form = |Compare{ kind_name( a-type ) }|.
      ENDIF.
    ELSEIF a-type = `c` AND b-type = `string`.
      form = `CompareCString`.
    ELSEIF a-type = `string` AND b-type = `c`.
      form = `CompareStringC`.
    ELSEIF fa = `decfloat` AND fb = `decfloat`.
      form = `CompareDecfloat`.
    ELSEIF ( fa = `p` OR fa = `int` ) AND ( fb = `p` OR fb = `int` ).
      form = `CompareP`.
    ELSEIF ( fa = `f` OR fa = `p` OR fa = `int` ) AND ( fb = `f` OR fb = `p` OR fb = `int` ).
      form = `CompareDataFloat`.
    ELSE.
      RETURN.
    ENDIF.

    va = operand_at( EXPORTING ir = ir id = left CHANGING state = state ).
    vb = operand_at( EXPORTING ir = ir id = right CHANGING state = state ).
    CASE form.
      WHEN `native`.
        go = |({ va } { op } { vb })|.
      WHEN `int64`.
        go = |(int64({ va }) { op } int64({ vb }))|.
      WHEN `CompareP`.
        " an integer is a p with no decimals
        IF fa = `p`.
          va = |{ va }, { a-decimals }|.
        ELSE.
          va = |abap.PackedInt(int64({ va })), 0|.
        ENDIF.
        IF fb = `p`.
          vb = |{ vb }, { b-decimals }|.
        ELSE.
          vb = |abap.PackedInt(int64({ vb })), 0|.
        ENDIF.
        go = |(abap.CompareP({ va }, { vb }) { op } 0)|.
      WHEN `CompareDataFloat`.
        IF fa <> `f`.
          va = float_comparand( EXPORTING ir = ir id = left value = va CHANGING state = state ).
        ENDIF.
        IF fb <> `f`.
          vb = float_comparand( EXPORTING ir = ir id = right value = vb CHANGING state = state ).
        ENDIF.
        go = |(abap.CompareDataFloat({ va }, { vb }) { op } 0)|.
      WHEN OTHERS.
        go = |(abap.{ form }({ va }, { vb }) { op } 0)|.
    ENDCASE.
  ENDMETHOD.

  METHOD compare_family.
    CASE type.
      WHEN `i` OR `int8` OR `b` OR `s`.
        family = `int`.
      WHEN `decfloat16` OR `decfloat34`.
        family = `decfloat`.
      WHEN OTHERS.
        family = type.
    ENDCASE.
  ENDMETHOD.

  METHOD float_comparand.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA from TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    target-type = `f`.
    from = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
    go = go_cell( source = source target = target value = value from = from to = `abap.TypeF` ).
    go = |abap.Must({ go })|.
  ENDMETHOD.

  METHOD comparison_rank.
    DATA static TYPE abap_bool.

    static = abap_true.
    rank = 0.
    zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = left CHANGING rank = rank static = static ).
    zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = right CHANGING rank = rank static = static ).
    IF high <> 0.
      zabap2g_ir=>calculation_rank( EXPORTING ir = ir id = high CHANGING rank = rank static = static ).
    ENDIF.
    IF static = abap_false.
      rank = 0.
    ELSEIF rank = 0.
      " operands of type i only, such as strlen( )
      rank = 1.
    ENDIF.
  ENDMETHOD.

  METHOD static_comparand.
    DATA entry TYPE ty_temporary.

    READ TABLE state-taken INTO entry WITH TABLE KEY source = id.
    IF sy-subrc = 0.
      go = entry-name.
      RETURN.
    ENDIF.
    IF rank = 3.
      go = p_calculation( EXPORTING ir = ir id = id CHANGING state = state ).
      go = |abap.ComparandP({ go })|.
    ELSE.
      go = static_expr( EXPORTING ir = ir id = id rank = rank CHANGING state = state ).
    ENDIF.
  ENDMETHOD.

  METHOD compare_comparands.
    CASE rank.
      WHEN 0.
        go = |(abap.MustCompareCalculated({ a }, { b }) { op } 0)|.
      WHEN 1 OR 2.
        go = |({ a } { op } { b })|.
      WHEN 3.
        go = |(abap.CompareCalculatedP({ a }, { b }) { op } 0)|.
      WHEN 4.
        go = |(abap.CompareDataFloat({ a }, { b }) { op } 0)|.
      WHEN OTHERS.
        go = |(abap.CompareCalculatedDecfloat34({ a }, { b }) { op } 0)|.
    ENDCASE.
  ENDMETHOD.

  METHOD add_lines.
    DATA line TYPE string.

    LOOP AT more INTO line.
      line = prefix && line.
      APPEND line TO lines.
    ENDLOOP.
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
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA reference TYPE zabap2g_ir=>ty_reference.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA table TYPE zabap2g_ir=>ty_table.

    READ TABLE state-held INTO entry WITH TABLE KEY source = id.
    IF sy-subrc = 0.
      go = entry-name.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `call` OR source-kind = `string_function` OR source-kind = `calculation`.
      " computed ahead of an arithmetic expression it is an operand of, or a calculation computed ahead
      READ TABLE state-temporaries INTO entry WITH TABLE KEY source = id.
      IF sy-subrc = 0.
        go = entry-name.
        RETURN.
      ENDIF.
    ENDIF.
    IF source-kind = `substring` OR source-kind = `function` OR source-kind = `result`
        OR source-kind = `conversion` OR source-kind = `bit_expression`.
      go = temporary( id = id state = state ).
    ELSEIF source-kind = `call`.
      go = call( EXPORTING ir = ir source = source CHANGING state = state ).
    ELSEIF source-kind = `cast`.
      go = operand_at( EXPORTING ir = ir id = source-base CHANGING state = state ).
      IF source-class <> 0.
        go = |castO{ source-class }({ go })|.
      ENDIF.
    ELSEIF source-kind = `caught`.
      go = `caught(session, x)`.
      IF source-late = abap_true.
        go = `caughtBefore(session, x)`.
      ENDIF.
    ELSEIF source-kind = `new`.
      READ TABLE ir-references INTO reference INDEX source-table.
      go = |newO{ reference-class }(session)|.
    ELSEIF source-kind = `holder`.
      " an object of a key row (key_objects of the lowering), without the start values of its class
      READ TABLE ir-references INTO reference INDEX source-table.
      go = |new(s{ reference-structure })|.
      READ TABLE ir-object_classes INTO class INDEX reference-class.
      IF class-super <> 0.
        READ TABLE ir-object_classes INTO class INDEX class-root.
        go = |abap.ObjectAs[s{ class-structure }]({ go })|.
      ENDIF.
      go = |r{ source-table }\{P: { go }\}|.
    ELSEIF source-kind = `template`.
      go = template( EXPORTING ir = ir source = source CHANGING state = state ).
    ELSEIF source-kind = `embedded`.
      go = embedded( EXPORTING ir = ir source = source CHANGING state = state ).
    ELSEIF source-kind = `string_function`.
      go = string_function( EXPORTING ir = ir source = source CHANGING state = state ).
    ELSEIF source-kind = `table_function`.
      go = table_search( EXPORTING ir = ir source = source CHANGING state = state ).
    ELSEIF source-kind = `truth`.
      go = condition( EXPORTING ir = ir id = source-condition CHANGING state = state ).
      go = |abap.Truth({ go })|.
    ELSEIF source-kind = `structure_text`.
      " a flat character-like structure as a c field of its length: the characters of its components, joined
      READ TABLE ir-sources INTO base INDEX source-base.
      go = fragment_text( ir = ir source = base ).
    ELSE.
      go = operand( EXPORTING source = source CHANGING state = state ).
    ENDIF.
    IF source-type = `table`.
      " the table by a secondary key
      READ TABLE ir-tables INTO table INDEX source-table.
      IF table-base <> 0.
        go = |{ go }.By({ table-number })|.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD template.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA part TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA value TYPE string.
    DATA type_value TYPE string.
    DATA parts TYPE string.
    DATA count TYPE i.
    DATA ordered TYPE abap_bool.
    DATA body TYPE ty_strings.
    DATA name TYPE string.
    DATA line TYPE string.
    DATA joined TYPE string.

    ordered = abap_false.
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO part INDEX argument-source.
      IF part-kind = `substring` OR part-kind = `string_function` OR part-kind = `conversion`
          OR has_call( ir = ir id = argument-source ) = abap_true.
        ordered = abap_true.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO part INDEX argument-source.
      IF ordered = abap_true.
        hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = body ).
      ENDIF.
      value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
      IF part-type <> `string` OR part-kind = `substring`.
        type_value = type_value( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        value = |abap.MustEmbed({ type_value }, { value })|.
      ENDIF.
      IF ordered = abap_true AND part-kind <> `literal`.
        " the text of the part now, before the parts after it
        state-count = state-count + 1.
        name = |tp{ state-count }|.
        line = |{ name } := { value }|.
        APPEND line TO body.
        value = name.
      ENDIF.
      IF parts IS INITIAL.
        parts = value.
      ELSE.
        parts = |{ parts }, { value }|.
      ENDIF.
      count = count + 1.
      next = argument-next.
    ENDWHILE.
    IF count = 1.
      go = parts.
    ELSE.
      go = |abap.MustJoin({ parts })|.
    ENDIF.
    IF lines( body ) > 0.
      joined = concat_lines_of( table = body sep = `; ` ).
      go = |func() string \{ { joined }; return { go } \}()|.
    ENDIF.
  ENDMETHOD.

  METHOD has_call.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.

    yes = abap_false.
    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `call` OR source-kind = `cast`.
      yes = abap_true.
      RETURN.
    ENDIF.
    IF source-kind <> `embedded` AND source-kind <> `calculation`.
      RETURN.
    ENDIF.
    IF source-expression <> 0.
      yes = has_table_function( ir = ir id = source-expression ).
      IF yes = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    IF source-base <> 0.
      yes = has_call( ir = ir id = source-base ).
      IF yes = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      yes = has_call( ir = ir id = argument-source ).
      IF yes = abap_true.
        RETURN.
      ENDIF.
      next = argument-next.
    ENDWHILE.
  ENDMETHOD.

  METHOD has_table_function.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA operand TYPE zabap2g_ir=>ty_source.

    yes = abap_false.
    READ TABLE ir-expressions INTO row INDEX id.
    IF row-source <> 0.
      READ TABLE ir-sources INTO operand INDEX row-source.
      IF operand-kind = `table_function` OR operand-kind = `call`.
        yes = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    IF row-left <> 0.
      yes = has_table_function( ir = ir id = row-left ).
    ENDIF.
    IF yes = abap_false AND row-right <> 0.
      yes = has_table_function( ir = ir id = row-right ).
    ENDIF.
  ENDMETHOD.

  METHOD embedded.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA setting TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA value TYPE string.
    DATA type_value TYPE string.
    DATA option TYPE string.
    DATA settings TYPE string.
    DATA hoisted TYPE ty_strings.
    DATA joined TYPE string.
    DATA ordered TYPE abap_bool.
    DATA line TYPE string.
    DATA name TYPE string.
    DATA integer TYPE zabap2g_ir=>ty_source.

    " a call as the operand or a value: each computed in turn, the operand first
    ordered = abap_false.
    IF source-base <> 0.
      ordered = has_call( ir = ir id = source-base ).
    ELSE.
      ordered = has_table_function( ir = ir id = source-expression ).
    ENDIF.
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      IF has_call( ir = ir id = argument-source ) = abap_true.
        ordered = abap_true.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    IF source-base = 0.
      hoist_expr( EXPORTING ir = ir id = source-expression CHANGING state = state lines = hoisted ).
      value = expr( EXPORTING ir = ir id = source-expression CHANGING state = state ).
      IF ordered = abap_true AND source-arguments <> 0.
        state-count = state-count + 1.
        line = |ev{ state-count } := { value }|.
        APPEND line TO hoisted.
        value = |ev{ state-count }|.
      ENDIF.
      go = |abap.MustEmbedCalculated(&session.Session, { value }|.
    ELSE.
      hoist( EXPORTING ir = ir id = source-base CHANGING state = state lines = hoisted ).
      value = operand_at( EXPORTING ir = ir id = source-base CHANGING state = state ).
      type_value = type_value( EXPORTING ir = ir id = source-base CHANGING state = state ).
      IF ordered = abap_true.
        state-count = state-count + 1.
        line = |ev{ state-count } := { value }|.
        APPEND line TO hoisted.
        value = |ev{ state-count }|.
      ENDIF.
      go = |abap.MustEmbedWith(&session.Session, { type_value }, { value }|.
    ENDIF.
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO setting INDEX argument-source.
      option = go_option( argument-kind ).
      IF setting-kind = `literal` AND setting-type = `i`.
        settings = |{ settings }, abap.Setting({ option }, { setting-value })|.
      ELSE.
        IF setting-kind = `calculation`.
          hoist_expr( EXPORTING ir = ir id = setting-expression CHANGING state = state lines = hoisted ).
          integer-type = `i`.
          value = calculated( EXPORTING ir = ir id = setting-expression target = integer CHANGING state = state ).
          type_value = `abap.TypeI`.
        ELSE.
          hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = hoisted ).
          value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          type_value = type_value( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        ENDIF.
        IF ordered = abap_true.
          state-count = state-count + 1.
          line = |ev{ state-count } := { value }|.
          APPEND line TO hoisted.
          value = |ev{ state-count }|.
        ENDIF.
        settings = |{ settings }, abap.TemplateSetting\{Option: { option }, Type: { type_value }, Value: { value }\}|.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    IF source-length > 0.
      settings = |{ settings }, abap.Setting(abap.OptionTargetLength, { source-length })|.
    ENDIF.
    IF source-target <> 0.
      " the subfield target, computed before its source: the runtime decides by its type, c, n or a whole d or t
      name = temporary( id = source-target state = state ).
      settings = |{ settings }, abap.Setting(abap.OptionTargetLength, abap.AlphaTargetLength({ name }T))|.
    ENDIF.
    go = |{ go }{ settings })|.
    IF lines( hoisted ) > 0.
      joined = concat_lines_of( table = hoisted sep = `; ` ).
      go = |func() string \{ { joined }; return { go } \}()|.
    ENDIF.
  ENDMETHOD.

  METHOD go_option.
    DATA first TYPE string.
    DATA rest TYPE string.

    CASE option.
      WHEN `xsd`.
        go = `abap.OptionXSD`.
      WHEN `width` OR `align` OR `pad` OR `case` OR `sign` OR `zero` OR `decimals` OR `style` OR `exponent`
          OR `alpha` OR `currency` OR `number` OR `date` OR `time` OR `timestamp` OR `country` OR `timezone`.
        first = option(1).
        rest = option+1.
        first = to_upper( first ).
        go = |abap.Option{ first }{ rest }|.
      WHEN OTHERS.
        internal_error( |format option { option } is not emitted| ).
    ENDCASE.
  ENDMETHOD.

  METHOD characters.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA type_value TYPE string.
    DATA value TYPE string.
    DATA operand TYPE string.
    DATA mask TYPE string.
    DATA right TYPE string VALUE `false`.
    DATA circular TYPE string VALUE `false`.
    DATA from TYPE string.

    type_value = type_value( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    value = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
    IF statement-value <> 0.
      operand = operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ).
    ENDIF.
    IF find( val = statement-options sub = ` right ` ) <> -1.
      right = `true`.
    ENDIF.
    IF find( val = statement-options sub = ` circular ` ) <> -1.
      circular = `true`.
    ENDIF.
    CASE statement-kind.
      WHEN `condense`.
        IF find( val = statement-options sub = ` no_gaps ` ) <> -1.
          go = |abap.CondenseStatement({ type_value }, { value }, true)|.
        ELSE.
          go = |abap.CondenseStatement({ type_value }, { value }, false)|.
        ENDIF.
      WHEN `translate_using`.
        go = |abap.TranslateStatement({ value }, { operand })|.
      WHEN `overlay`.
        IF statement-target = 0.
          go = |abap.Overlay(&session.Sy, { value }, { operand }, false, "")|.
        ELSE.
          mask = operand_at( EXPORTING ir = ir id = statement-target CHANGING state = state ).
          go = |abap.Overlay(&session.Sy, { value }, { operand }, true, { mask })|.
        ENDIF.
      WHEN OTHERS.
        IF find( val = statement-options sub = ` up_to ` ) <> -1.
          go = |abap.ShiftUpTo(&session.Sy, { type_value }, { value }, { operand }, { right }, { circular })|.
        ELSEIF find( val = statement-options sub = ` deleting ` ) <> -1.
          go = |abap.ShiftDeleting(&session.Sy, { type_value }, { value }, { operand }, { right })|.
        ELSE.
          " BY num PLACES, one place without it: num in a numeric expression position of type i
          IF statement-value = 0.
            operand = `1`.
          ELSE.
            READ TABLE ir-sources INTO source INDEX statement-value.
            IF source-kind = `substring` OR source-type <> `i`.
              from = type_value( EXPORTING ir = ir id = statement-value CHANGING state = state ).
              operand = |abap.MustStatementInteger({ from }, { operand })|.
            ENDIF.
          ENDIF.
          go = |abap.ShiftBy(&session.Sy, { type_value }, { value }, { operand }, { right }, { circular })|.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD joining.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA count TYPE i.
    DATA trim TYPE abap_bool.
    DATA byte TYPE string VALUE `false`.
    DATA fixed TYPE string VALUE `false`.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA parts TYPE string.
    DATA types TYPE string.
    DATA type_value TYPE string.
    DATA separator TYPE string VALUE `""`.
    DATA line TYPE string.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA late TYPE zabap2g_ir=>ty_ids.
    DATA names TYPE ty_strings.
    DATA body TYPE ty_strings.

    trim = abap_true.
    IF find( val = statement-options sub = ` byte ` ) <> -1.
      byte = `true`.
      trim = abap_false.
    ENDIF.
    line = `{`.
    APPEND line TO lines.
    IF statement-kind = `concatenate`.
      IF find( val = statement-options sub = ` respecting ` ) <> -1.
        trim = abap_false.
      ENDIF.
      " the operands one by one, in the order written, then the separator as it is; LINES OF: the rows of the table
      READ TABLE ir-arguments INTO argument INDEX statement-arguments.
      READ TABLE ir-sources INTO source INDEX argument-source.
      next = statement-arguments.
      IF source-type = `table`.
        value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        READ TABLE ir-arguments INTO argument INDEX argument-next.
        name = row_text( EXPORTING ir = ir id = argument-source trim = trim CHANGING state = state ).
        line = |\tjl := abap.RowTexts({ value }, { name })|.
        APPEND line TO lines.
        next = 0.
      ENDIF.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        count = count + 1.
        name = |jp{ count }|.
        value = joining_operand( EXPORTING ir = ir id = argument-source trim = trim name = `` CHANGING state = state ).
        line = |\t{ name } := { value }|.
        APPEND line TO lines.
        IF parts IS INITIAL.
          parts = name.
        ELSE.
          parts = |{ parts }, { name }|.
        ENDIF.
        next = argument-next.
      ENDWHILE.
      IF statement-value <> 0.
        separator = joining_operand( EXPORTING ir = ir id = statement-value trim = abap_false name = ``
                                   CHANGING state = state ).
      ENDIF.
      type_value = type_value( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
      IF source-type = `table`.
        value = |abap.ConcatenateInto(&session.Sy, { type_value }, jl, { separator })|.
      ELSE.
        value = |abap.ConcatenateInto(&session.Sy, { type_value }, []string\{{ parts }\}, { separator })|.
      ENDIF.
      line = assign( EXPORTING ir = ir target = statement-variable value = value CHANGING state = state ).
      line = |\t{ line }|.
      APPEND line TO lines.
    ELSE.
      " the text and the separator in the order of FIND and REPLACE, the results bound after all calls
      APPEND statement-value TO ids.
      APPEND statement-target TO ids.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        APPEND argument-source TO late.
        next = argument-next.
      ENDWHILE.
      ordered_operands( EXPORTING ir = ir ids = ids late = late CHANGING state = state lines = body names = names ).
      LOOP AT body INTO line.
        line = |\t{ line }|.
        APPEND line TO lines.
      ENDLOOP.
      " the text without its trailing blanks where it is a flat field, in character mode; each segment likewise
      READ TABLE ir-sources INTO source INDEX statement-value.
      IF trim = abap_true AND source-type <> `string`.
        fixed = `true`.
      ENDIF.
      READ TABLE names INTO name INDEX 1.
      value = joining_operand( EXPORTING ir = ir id = statement-value trim = trim name = name CHANGING state = state ).
      line = |\tjv := { value }|.
      APPEND line TO lines.
      READ TABLE names INTO name INDEX 2.
      separator = joining_operand( EXPORTING ir = ir id = statement-target trim = abap_false name = name
                                   CHANGING state = state ).
      IF find( val = statement-options sub = ` table ` ) <> -1.
        " INTO TABLE: the rows of the segments, which replace those of the table
        value = operand_at( EXPORTING ir = ir id = statement-variable CHANGING state = state ).
        READ TABLE ir-arguments INTO argument INDEX statement-arguments.
        name = row_from( ir = ir id = argument-source ).
        line = |\tsession.Sy.Subrc = abap.SplitRows(jv, { separator }, { byte }, { fixed }, { value }, { name })|.
        APPEND line TO lines.
        APPEND `}` TO lines.
        RETURN.
      ENDIF.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        type_value = type_value( EXPORTING ir = ir id = argument-source CHANGING state = state ).
        types = |{ types }, { type_value }|.
        next = argument-next.
      ENDWHILE.
      line = |\tjs := abap.SplitInto(&session.Sy, jv, { separator }, { byte }, { fixed }{ types })|.
      APPEND line TO lines.
      " a result named twice keeps the segment of its last place
      next = statement-arguments.
      count = 0.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        value = |js[{ count }]|.
        line = assign( EXPORTING ir = ir target = argument-source value = value CHANGING state = state ).
        line = |\t{ line }|.
        APPEND line TO lines.
        count = count + 1.
        next = argument-next.
      ENDWHILE.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD searching.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA index TYPE i.
    DATA id TYPE i.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA late TYPE zabap2g_ir=>ty_ids.
    DATA kinds TYPE ty_strings.
    DATA names TYPE ty_strings.
    DATA body TYPE ty_strings.
    DATA result_kinds TYPE ty_strings.
    DATA result_kind TYPE string.
    DATA kind TYPE string.
    DATA trim TYPE abap_bool.
    DATA byte TYPE string VALUE `false`.
    DATA all TYPE string VALUE `false`.
    DATA ignore_case TYPE string VALUE `false`.
    DATA section TYPE string VALUE `abap.SearchSection{}`.
    DATA off TYPE string.
    DATA len TYPE string.
    DATA sub TYPE string.
    DATA with TYPE string.
    DATA object TYPE string.
    DATA object_type TYPE string.
    DATA params TYPE string.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA type_value TYPE string.
    DATA result TYPE string.
    DATA line TYPE string.
    DATA found TYPE ty_strings.
    DATA results TYPE abap_bool.
    DATA range TYPE string.
    DATA row_id TYPE i.
    DATA results_id TYPE i.
    DATA collect TYPE string VALUE `false`.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA row_source TYPE zabap2g_ir=>ty_source.
    DATA row_lines TYPE string.
    DATA counted TYPE ty_strings.

    trim = abap_true.
    IF find( val = statement-options sub = ` byte ` ) <> -1.
      byte = `true`.
      trim = abap_false.
    ENDIF.
    IF find( val = statement-options sub = ` all ` ) <> -1.
      all = `true`.
    ENDIF.
    IF find( val = statement-options sub = ` ignoring ` ) <> -1.
      ignore_case = `true`.
    ENDIF.
    " the operands in the order written; the data object of REPLACE, then the results, bound at the end
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      next = argument-next.
      IF argument-kind = `count` OR argument-kind = `offset` OR argument-kind = `length` OR argument-kind = `line`
          OR argument-kind = `results`.
        results = abap_true.
        IF argument-kind = `results`.
          results_id = argument-source.
        ENDIF.
        CONTINUE.
      ENDIF.
      IF argument-kind = `row`.
        row_id = argument-source.
        CONTINUE.
      ENDIF.
      IF strlen( argument-kind ) > 4 AND ( argument-kind(4) = `res_` OR argument-kind(4) = `row_` ).
        CONTINUE.
      ENDIF.
      APPEND argument-source TO ids.
      APPEND argument-kind TO kinds.
      IF argument-kind = `object` AND statement-kind <> `find`.
        APPEND argument-source TO late.
      ENDIF.
    ENDWHILE.
    next = statement-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      next = argument-next.
      IF argument-kind = `count` OR argument-kind = `offset` OR argument-kind = `length` OR argument-kind = `line`
          OR argument-kind = `results`.
        APPEND argument-source TO late.
      ENDIF.
    ENDWHILE.
    ordered_operands( EXPORTING ir = ir ids = ids late = late CHANGING state = state lines = body names = names ).
    line = `{`.
    APPEND line TO lines.
    LOOP AT body INTO line.
      line = |\t{ line }|.
      APPEND line TO lines.
    ENDLOOP.
    " the operands as the runtime takes them: sub and new in the form the mode asks for, the data object as it is, off
    " and len as the numbers they are; the other data objects are read now
    index = 0.
    LOOP AT ids INTO id.
      index = index + 1.
      READ TABLE kinds INTO kind INDEX index.
      READ TABLE names INTO name INDEX index.
      READ TABLE ir-sources INTO source INDEX id.
      IF name IS INITIAL.
        value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
      ELSE.
        value = name.
      ENDIF.
      IF source-kind = `calculation`.
        type_value = `abap.TypeI`.
      ELSEIF source-type = `table`.
        type_value = ``.
      ELSE.
        type_value = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
      ENDIF.
      CASE kind.
        WHEN `sub` OR `with`.
          IF trim = abap_true AND source-type <> `string`.
            value = |abap.CharArgument({ type_value }, { value })|.
          ENDIF.
          IF kind = `sub`.
            sub = value.
          ELSE.
            with = value.
          ENDIF.
        WHEN `object`.
          object = value.
          object_type = type_value.
        WHEN `off` OR `len`.
          value = |abap.IntArg({ type_value }, { value })|.
          IF kind = `off`.
            off = |, Off: { value }|.
          ELSE.
            len = |, Len: { value }|.
          ENDIF.
        WHEN `from` OR `from_off` OR `to` OR `to_off`.
          value = |abap.IntArg({ type_value }, { value })|.
          CASE kind.
            WHEN `from`.
              value = |From: { value }|.
            WHEN `from_off`.
              value = |FromOffset: { value }|.
            WHEN `to`.
              value = |To: { value }|.
            WHEN OTHERS.
              value = |ToOffset: { value }|.
          ENDCASE.
          IF range IS INITIAL.
            range = value.
          ELSE.
            range = |{ range }, { value }|.
          ENDIF.
      ENDCASE.
    ENDLOOP.
    IF find( val = statement-options sub = ` section ` ) <> -1.
      section = |abap.SearchSection\{Given: true{ off }{ len }\}|.
    ENDIF.
    params = |abap.SearchParams\{All: { all }, IgnoreCase: { ignore_case }, ByteMode: { byte }, Section: { section }\}|.
    CASE statement-kind.
      WHEN `find`.
        " without a result the result of FIND is not needed; IN TABLE over the rows as they are, RESULTS with the
        " occurrences
        READ TABLE ir-sources INTO target INDEX results_id.
        IF results_id <> 0 AND target-type = `table`.
          collect = `true`.
        ENDIF.
        IF row_id <> 0.
          value = row_text( EXPORTING ir = ir id = row_id trim = abap_false CHANGING state = state ).
          line = |abap.FindRows(&session.Sy, { object }, { value }, { sub }, { params }, abap.TableRange\{{ range }\}, |
            && |{ collect })|.
        ELSEIF results_id <> 0.
          line = |abap.FindFieldInto(&session.Sy, { object }, { sub }, { params })|.
        ELSE.
          line = |abap.FindInto(&session.Sy, { object }, { sub }, { params })|.
        ENDIF.
        IF results = abap_true.
          line = |sr := { line }|.
        ENDIF.
        line = |\t{ line }|.
        APPEND line TO lines.
      WHEN `replace`.
        " IN TABLE: the rows replaced in place, each read and put back through a function; RESULTS with the
        " replacements counted
        READ TABLE ir-sources INTO target INDEX results_id.
        IF results_id <> 0 AND target-type = `table`.
          collect = `true`.
        ENDIF.
        IF row_id <> 0.
          value = row_text( EXPORTING ir = ir id = row_id trim = abap_false CHANGING state = state ).
          name = row_store( ir = ir id = row_id ).
          READ TABLE ir-sources INTO row_source INDEX row_id.
          type_value = go_type_value( row_source ).
          line = |abap.ReplaceRows(&session.Sy, { object }, { type_value }, { value }, { name }, { sub }, { with }, |
            && |{ params }, abap.TableRange\{{ range }\}, { collect })|.
          IF results = abap_true.
            line = |sr := { line }|.
          ENDIF.
          line = |\t{ line }|.
          APPEND line TO lines.
        ELSE.
          IF results_id <> 0.
            line = |\tsr := abap.ReplaceFieldInto(&session.Sy, { object_type }, { object }, { sub }, { with }, { params })|.
          ELSE.
            line = |\tsr := abap.ReplaceInto(&session.Sy, { object_type }, { object }, { sub }, { with }, { params })|.
          ENDIF.
          APPEND line TO lines.
          line = assign( EXPORTING ir = ir target = statement-variable value = `sr.Value` CHANGING state = state ).
          line = |\t{ line }|.
          APPEND line TO lines.
        ENDIF.
      WHEN OTHERS.
        value = |abap.ReplaceSectionInto(&session.Sy, { object_type }, { object }, { with }, { section }, { byte })|.
        line = assign( EXPORTING ir = ir target = statement-variable value = value CHANGING state = state ).
        line = |\t{ line }|.
        APPEND line TO lines.
    ENDCASE.
    " the results in this order whatever the order written: the count always, the offset and the length of the last
    " occurrence only where there is one
    APPEND `count` TO result_kinds.
    APPEND `offset` TO result_kinds.
    APPEND `length` TO result_kinds.
    APPEND `line` TO result_kinds.
    APPEND `res_line` TO result_kinds.
    APPEND `res_offset` TO result_kinds.
    APPEND `res_length` TO result_kinds.
    APPEND `res_sub` TO result_kinds.
    APPEND `row_line` TO result_kinds.
    APPEND `row_offset` TO result_kinds.
    APPEND `row_length` TO result_kinds.
    LOOP AT result_kinds INTO result_kind.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        IF argument-kind <> result_kind.
          CONTINUE.
        ENDIF.
        CASE argument-kind.
          WHEN `count`.
            result = `sr.Count`.
          WHEN `offset` OR `res_offset`.
            result = `sr.Offset`.
          WHEN `length` OR `res_length`.
            result = `sr.Length`.
          WHEN `row_line`.
            result = `rm.Line`.
          WHEN `row_offset`.
            result = `rm.Offset`.
          WHEN `row_length`.
            result = `rm.Length`.
          WHEN OTHERS.
            result = `sr.Line`.
        ENDCASE.
        READ TABLE ir-sources INTO source INDEX argument-source.
        IF argument-kind = `res_sub`.
          " the submatches of the structure, none in this form
          value = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          line = |{ value }.Clear()|.
        ELSEIF ( source-kind = `variable` OR source-kind = `component` )
            AND source-type = `i`.
          name = go_name( source ).
          line = |{ name } = { result }|.
        ELSE.
          line = store( EXPORTING ir = ir target = argument-source fn = `Move` args = |abap.TypeI, { result }|
                        CHANGING state = state ).
        ENDIF.
        IF strlen( argument-kind ) > 4 AND argument-kind(4) = `row_`.
          row_lines = |{ row_lines }; { line }|.
        ELSEIF strlen( argument-kind ) > 4 AND argument-kind(4) = `res_`.
          line = |\t\t{ line }|.
          APPEND line TO counted.
        ELSEIF argument-kind = `count`.
          line = |\t{ line }|.
          APPEND line TO lines.
        ELSE.
          line = |\t\t{ line }|.
          APPEND line TO found.
        ENDIF.
      ENDWHILE.
    ENDLOOP.
    IF lines( found ) > 0.
      line = |\tif sr.Found \{|.
      APPEND line TO lines.
      LOOP AT found INTO line.
        APPEND line TO lines.
      ENDLOOP.
      line = |\t\}|.
      APPEND line TO lines.
    ENDIF.
    " RESULTS into a structure: the last replacement counted, of FIND the last occurrence
    IF lines( counted ) > 0.
      line = |\tif sr.Count > 0 \{|.
      APPEND line TO lines.
      LOOP AT counted INTO line.
        APPEND line TO lines.
      ENDLOOP.
      line = |\t\}|.
      APPEND line TO lines.
    ENDIF.
    " RESULTS into a table: its rows replaced by one for each occurrence, none where there is none
    IF collect = `true`.
      next = statement-arguments.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        next = argument-next.
        IF argument-kind = `res_row`.
          READ TABLE ir-sources INTO row_source INDEX argument-source.
        ENDIF.
      ENDWHILE.
      value = operand_at( EXPORTING ir = ir id = results_id CHANGING state = state ).
      name = go_name( row_source ).
      type_value = go_type( row_source ).
      line = |\tabap.MatchRows({ value }, sr.Matches, func(rm abap.TableMatch) { type_value } \{ { name } := initS{ row_source-structure }()|
        && |{ row_lines }; return { name } \})|.
      APPEND line TO lines.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD ordered_operands.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA waiting TYPE zabap2g_ir=>ty_ids.
    DATA index TYPE i.
    DATA id TYPE i.
    DATA late_id TYPE i.
    DATA is_late TYPE abap_bool.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA line TYPE string.

    CLEAR names.
    LOOP AT ids INTO id.
      APPEND `` TO names.
    ENDLOOP.
    LOOP AT ids INTO id.
      index = index + 1.
      is_late = abap_false.
      LOOP AT late INTO late_id.
        IF late_id = id.
          is_late = abap_true.
        ENDIF.
      ENDLOOP.
      IF is_late = abap_true.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO source INDEX id.
      CASE source-kind.
        WHEN `call`.
          searching_flush( EXPORTING ir = ir ids = ids
                           CHANGING state = state lines = lines waiting = waiting names = names ).
          IF source-late = abap_true.
            compute_ahead( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
            CONTINUE.
          ENDIF.
          state-count = state-count + 1.
          name = |sa{ state-count }|.
          value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
          line = |{ name } := { value }|.
          APPEND line TO lines.
          MODIFY names FROM name INDEX index.
        WHEN `substring`.
          hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
        WHEN `literal` OR `variable` OR `component` OR `system_field` OR `structure_text`.
          " read last
        WHEN OTHERS.
          APPEND index TO waiting.
      ENDCASE.
    ENDLOOP.
    " the end: the late subfields, then the waiting expressions
    LOOP AT late INTO id.
      hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
    ENDLOOP.
    searching_flush( EXPORTING ir = ir ids = ids CHANGING state = state lines = lines waiting = waiting names = names ).
  ENDMETHOD.

  METHOD searching_flush.
    DATA index TYPE i.
    DATA id TYPE i.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA integer TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA line TYPE string.

    " the subfields that are operands of the calculations, in the order written
    LOOP AT waiting INTO index.
      READ TABLE ids INTO id INDEX index.
      READ TABLE ir-sources INTO source INDEX id.
      IF source-kind = `calculation`.
        hoist_operand_subfields( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
      ENDIF.
    ENDLOOP.
    " then each expression in turn, the calls and functions inside a calculation with it
    LOOP AT waiting INTO index.
      READ TABLE ids INTO id INDEX index.
      READ TABLE ir-sources INTO source INDEX id.
      state-count = state-count + 1.
      name = |sa{ state-count }|.
      IF source-kind = `calculation`.
        hoist_calls( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
        hoist_expr( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
        integer-type = `i`.
        value = calculated( EXPORTING ir = ir id = source-expression target = integer CHANGING state = state ).
      ELSE.
        hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
        value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
      ENDIF.
      line = |{ name } := { value }|.
      APPEND line TO lines.
      MODIFY names FROM name INDEX index.
    ENDLOOP.
    CLEAR waiting.
  ENDMETHOD.

  METHOD hoist_with_calculations.
    DATA id TYPE i.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA integer TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA value TYPE string.
    DATA line TYPE string.

    LOOP AT ids INTO id.
      IF id = 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO source INDEX id.
      IF source-kind = `calculation`.
        hoist_calls( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
      ENDIF.
    ENDLOOP.
    LOOP AT ids INTO id.
      IF id = 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO source INDEX id.
      IF source-kind = `calculation`.
        hoist_expr( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
      ELSE.
        hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
      ENDIF.
    ENDLOOP.
    LOOP AT ids INTO id.
      IF id = 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-sources INTO source INDEX id.
      IF source-kind = `calculation`.
        integer-type = `i`.
        value = calculated( EXPORTING ir = ir id = source-expression target = integer CHANGING state = state ).
        state-count = state-count + 1.
        entry-source = id.
        entry-name = |ca{ state-count }|.
        INSERT entry INTO TABLE state-temporaries.
        line = |{ entry-name } := { value }|.
        APPEND line TO lines.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD hoist_operand_subfields.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        IF source-kind = `substring`.
          hoist( EXPORTING ir = ir id = row-source CHANGING state = state lines = lines ).
        ENDIF.
      WHEN `binary` OR `ipow`.
        hoist_operand_subfields( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        hoist_operand_subfields( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
      WHEN `unary`.
        hoist_operand_subfields( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
    ENDCASE.
  ENDMETHOD.

  METHOD joining_operand.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA type_value TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    IF name IS INITIAL.
      go = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    ELSE.
      go = name.
    ENDIF.
    IF enum_name( source-type ) IS NOT INITIAL.
      " the name of the enumerated constant
      type_value = go_type_value( source ).
      go = |abap.MustConvert[string]({ type_value }, { go }, abap.TypeString)|.
      RETURN.
    ENDIF.
    IF trim = abap_true AND source-type <> `string`.
      type_value = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
      go = |abap.CharArgument({ type_value }, { go })|.
    ENDIF.
  ENDMETHOD.

  METHOD row_text.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA text TYPE string.

    READ TABLE ir-sources INTO view INDEX id.
    row = view.
    IF view-kind = `structure_text`.
      READ TABLE ir-sources INTO row INDEX view-base.
    ENDIF.
    name = go_name( row ).
    type = go_type( row ).
    text = joining_operand( EXPORTING ir = ir id = id trim = trim name = `` CHANGING state = state ).
    IF row-type = `structure`.
      " the components through the pointer, without a copy of the row
      go = |func({ name } *{ type }) string \{ return { text } \}|.
    ELSE.
      go = |func(p *{ type }) string \{ { name } := *p; return { text } \}|.
    ENDIF.
  ENDMETHOD.

  METHOD row_from.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO view INDEX id.
    row = view.
    IF view-kind = `structure_text`.
      READ TABLE ir-sources INTO row INDEX view-base.
    ENDIF.
    type = go_type( row ).
    IF row-type = `string` OR row-type = `xstring`.
      go = |func(js string) ({ type }, int32) \{ return js, 0 \}|.
    ELSEIF row-type = `structure`.
      name = go_name( row ).
      type_value = go_type_value( view ).
      line = text_into_structure( ir = ir structure = row text = `jr` ).
      go = |func(js string) ({ type }, int32) \{ var { name } { type }; jr, rc := abap.StoreText({ type_value }, js); |
        && |{ line }; return { name }, rc \}|.
    ELSE.
      type_value = go_type_value( row ).
      go = |func(js string) ({ type }, int32) \{ return abap.StoreText({ type_value }, js) \}|.
    ENDIF.
  ENDMETHOD.

  METHOD row_store.
    DATA view TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO view INDEX id.
    row = view.
    IF view-kind = `structure_text`.
      READ TABLE ir-sources INTO row INDEX view-base.
    ENDIF.
    type = go_type( row ).
    IF row-type = `structure`.
      name = go_name( row ).
      line = text_into_structure( ir = ir structure = row text = `js` ).
      go = |func(p *{ type }, js string) \{ { name } := *p; { line }; *p = { name } \}|.
    ELSE.
      go = |func(p *{ type }, js string) \{ *p = js \}|.
    ENDIF.
  ENDMETHOD.

  METHOD int_argument.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA value TYPE string.
    DATA type_value TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-type = `i`.
      go = |abap.IntArg(abap.TypeI, { value })|.
    ELSE.
      type_value = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
      go = |abap.IntArg({ type_value }, { value })|.
    ENDIF.
  ENDMETHOD.

  METHOD string_function.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA index TYPE i.
    DATA kinds TYPE ty_strings.
    DATA values TYPE ty_strings.
    DATA ids TYPE zabap2g_ir=>ty_ids.
    DATA body TYPE ty_strings.
    DATA kind TYPE string.
    DATA go_value TYPE string.
    DATA type_value TYPE string.
    DATA name TYPE string.
    DATA line TYPE string.
    DATA id TYPE i.
    DATA val TYPE string.
    DATA val_type TYPE string VALUE `abap.TypeString`.
    DATA sub TYPE string.
    DATA with TYPE string.
    DATA off TYPE string VALUE `abap.IntArgument{}`.
    DATA len TYPE string VALUE `abap.IntArgument{}`.
    DATA occ TYPE string VALUE `abap.IntArgument{}`.
    DATA ignore_case TYPE string VALUE `false`.
    DATA sep TYPE string VALUE `abap.MixedSep`.
    DATA mixed TYPE string VALUE `abap.MixedDefault`.
    DATA min TYPE string VALUE `abap.IntArgument{}`.
    DATA maximum TYPE string VALUE `abap.IntArgument{}`.
    DATA places TYPE string VALUE `abap.IntArgument{}`.
    DATA circular TYPE string.
    DATA del TYPE string VALUE `abap.Blank`.
    DATA from_text TYPE string VALUE `abap.Blank`.
    DATA to_text TYPE string VALUE `abap.Blank`.
    DATA index_value TYPE string VALUE `abap.IntArgument{}`.
    DATA format TYPE string.
    DATA bit TYPE string VALUE `abap.IntArgument{}`.
    DATA cond TYPE string.
    DATA days TYPE string VALUE `abap.IntArgument{}`.
    DATA hours TYPE string VALUE `abap.IntArgument{}`.
    DATA minutes TYPE string VALUE `abap.IntArgument{}`.
    DATA seconds TYPE string VALUE `abap.IntArgument{}`.
    DATA high TYPE string.
    DATA low TYPE string.
    DATA delim TYPE string VALUE `abap.Blank`.
    DATA limits TYPE string VALUE `false`.
    DATA text1 TYPE string.
    DATA text2 TYPE string.
    DATA texts TYPE string.
    DATA has_sub TYPE abap_bool.
    DATA result_type TYPE string.
    DATA joined TYPE string.
    DATA form TYPE string VALUE `abap.ContainsSub`.
    DATA search_kind TYPE string VALUE `abap.FindOffset`.

    " 1. calls, functions, templates and chains, also those inside a calculation, in the order written
    next = source-arguments.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO value INDEX argument-source.
      APPEND argument-kind TO kinds.
      APPEND argument-source TO ids.
      go_value = ``.
      IF value-kind = `truth` AND argument-kind = `bool`.
        " the condition of boolx( ), a Go bool; boolc( ) and xsdbool( ) elsewhere are texts, as the others below
        state-count = state-count + 1.
        go_value = |fa{ state-count }|.
        line = condition( EXPORTING ir = ir id = value-condition CHANGING state = state ).
        line = |{ go_value } := { line }|.
        APPEND line TO body.
        APPEND go_value TO values.
        next = argument-next.
        CONTINUE.
      ENDIF.
      CASE value-kind.
        WHEN `calculation`.
          hoist_calls( EXPORTING ir = ir id = value-expression CHANGING state = state lines = body ).
        WHEN `literal` OR `variable` OR `component` OR `system_field` OR `substring`.
        WHEN OTHERS.
          hoist( EXPORTING ir = ir id = argument-source CHANGING state = state lines = body ).
          state-count = state-count + 1.
          go_value = |fa{ state-count }|.
          line = operand_at( EXPORTING ir = ir id = argument-source CHANGING state = state ).
          line = |{ go_value } := { line }|.
          APPEND line TO body.
      ENDCASE.
      APPEND go_value TO values.
      next = argument-next.
    ENDWHILE.
    " 2. the subfields, in the order written
    LOOP AT ids INTO id.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-kind = `substring`.
        hoist( EXPORTING ir = ir id = id CHANGING state = state lines = body ).
      ENDIF.
    ENDLOOP.
    " 3. the calculations, in the order written, each into its type: an i, or the int8 and decfloat34 of the minutes
    " and seconds of utclong_add( )
    index = 0.
    LOOP AT ids INTO id.
      index = index + 1.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-kind = `calculation`.
        hoist_expr( EXPORTING ir = ir id = value-expression CHANGING state = state lines = body ).
        state-count = state-count + 1.
        go_value = |fa{ state-count }|.
        line = calculated( EXPORTING ir = ir id = value-expression target = value CHANGING state = state ).
        line = |{ go_value } := { line }|.
        APPEND line TO body.
        MODIFY values FROM go_value INDEX index.
      ENDIF.
    ENDLOOP.
    " the arguments as the runtime takes them; the data objects are read now
    index = 0.
    LOOP AT ids INTO id.
      index = index + 1.
      READ TABLE kinds INTO kind INDEX index.
      READ TABLE values INTO go_value INDEX index.
      READ TABLE ir-sources INTO value INDEX id.
      IF value-kind = `calculation`.
        type_value = go_type_value( value ).
      ELSE.
        type_value = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
        IF go_value IS INITIAL.
          go_value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
        ENDIF.
      ENDIF.
      CASE kind.
        WHEN `bool`.
          cond = go_value.
        WHEN `high`.
          high = go_value.
        WHEN `low`.
          low = go_value.
        WHEN `off` OR `len` OR `occ` OR `min` OR `max` OR `places` OR `circular` OR `index` OR `format` OR `bit`
            OR `days` OR `hours` OR `minutes` OR `seconds`.
          IF value-kind <> `calculation` AND value-kind <> `substring` AND value-type = `i`.
            go_value = |abap.IntArg(abap.TypeI, { go_value })|.
          ELSE.
            go_value = |abap.IntArg({ type_value }, { go_value })|.
          ENDIF.
          CASE kind.
            WHEN `off`.
              off = go_value.
            WHEN `len`.
              len = go_value.
            WHEN `min`.
              min = go_value.
            WHEN `max`.
              maximum = go_value.
            WHEN `places`.
              places = go_value.
            WHEN `circular`.
              circular = go_value.
            WHEN `index`.
              index_value = go_value.
            WHEN `format`.
              format = go_value.
            WHEN `bit`.
              bit = go_value.
            WHEN `days`.
              days = go_value.
            WHEN `hours`.
              hours = go_value.
            WHEN `minutes`.
              minutes = go_value.
            WHEN `seconds`.
              seconds = go_value.
            WHEN OTHERS.
              occ = go_value.
          ENDCASE.
        WHEN `val`.
          " find( ) takes the field as it is, the others the text without trailing blanks
          val = go_value.
          val_type = type_value.
        WHEN `val1` OR `val2` OR `val3` OR `val4` OR `val5` OR `val6` OR `val7` OR `val8` OR `val9`.
          " the texts of cmax( ), cmin( ) and distance( ); a constructor expression of another type as |{ x }|
          CASE value-type.
            WHEN `c` OR `n` OR `d` OR `t` OR `string`.
              IF value-kind = `substring` OR value-type <> `string`.
                go_value = |abap.CharArgument({ type_value }, { go_value })|.
              ENDIF.
            WHEN OTHERS.
              go_value = |abap.MustEmbed({ type_value }, { go_value })|.
          ENDCASE.
          IF kind = `val1`.
            text1 = go_value.
          ELSEIF kind = `val2`.
            text2 = go_value.
          ENDIF.
          IF texts IS INITIAL.
            texts = go_value.
          ELSE.
            texts = |{ texts }, { go_value }|.
          ENDIF.
        WHEN OTHERS.
          IF value-kind = `substring` OR value-type <> `string`.
            go_value = |abap.CharArgument({ type_value }, { go_value })|.
          ENDIF.
          CASE kind.
            WHEN `sub`.
              sub = go_value.
              has_sub = abap_true.
            WHEN `start`.
              sub = go_value.
              form = `abap.ContainsStart`.
            WHEN `end`.
              sub = go_value.
              form = `abap.ContainsEnd`.
            WHEN `with`.
              with = go_value.
            WHEN `sep`.
              sep = go_value.
              delim = go_value.
            WHEN `space`.
              delim = go_value.
              limits = `true`.
            WHEN `del`.
              del = go_value.
            WHEN `from`.
              from_text = go_value.
            WHEN `to`.
              to_text = go_value.
            WHEN OTHERS.
              " case: abap_false ignores the case of the search functions, the first character asks the mixed
              " functions for upper or lower case
              ignore_case = |{ go_value } == ""|.
              mixed = |abap.CaseArgument({ go_value })|.
          ENDCASE.
      ENDCASE.
    ENDLOOP.
    result_type = `string`.
    " the variant of a search function: of the characters of sub, or of those not in it
    IF find( val = source-name sub = `_any_not_of` ) <> -1.
      search_kind = `abap.FindAnyNotOf`.
    ELSEIF find( val = source-name sub = `_any_of` ) <> -1.
      search_kind = `abap.FindAnyOf`.
    ELSEIF source-name = `find_end`.
      search_kind = `abap.FindEnd`.
    ENDIF.
    CASE source-name.
      WHEN `find` OR `find_end` OR `find_any_of` OR `find_any_not_of`.
        go = |abap.MustFindOf({ search_kind }, { val_type }, { val }, { sub }, { off }, { len }, { occ }, | &&
             |{ ignore_case })|.
        result_type = `int32`.
      WHEN `count` OR `count_any_of` OR `count_any_not_of`.
        go = |abap.MustCountOf({ search_kind }, { val_type }, { val }, { sub }, { off }, { len }, { ignore_case })|.
        result_type = `int32`.
      WHEN `distance`.
        go = |abap.MustDistance({ text1 }, { text2 }, { maximum })|.
        result_type = `int32`.
      WHEN `bit_set`.
        go = |abap.MustBitSet({ bit })|.
      WHEN `boolx`.
        go = |abap.MustBoolx({ cond }, { bit })|.
      WHEN `utclong_add`.
        " the steps in the order days, hours, minutes, seconds, whatever the order written
        go = |abap.MustUtclongAdd({ val }, { days }, { hours }, { minutes }, { seconds })|.
        result_type = `abap.Utclong`.
      WHEN `utclong_diff`.
        go = |abap.UtclongDiff({ high }, { low })|.
        result_type = `abap.Decfloat`.
      WHEN `utclong_current`.
        go = `abap.UtclongCurrent()`.
        result_type = `abap.Utclong`.
      WHEN `cmax`.
        go = |abap.CMax({ texts })|.
      WHEN `cmin`.
        go = |abap.CMin({ texts })|.
      WHEN OTHERS.
        IF val_type <> `abap.TypeString`.
          val = |abap.CharArgument({ val_type }, { val })|.
        ENDIF.
        CASE source-name.
          WHEN `to_upper`.
            go = |abap.ToUpper({ val })|.
          WHEN `to_lower`.
            go = |abap.ToLower({ val })|.
          WHEN `to_mixed`.
            go = |abap.MustToMixed({ val }, { sep }, { mixed }, { min })|.
          WHEN `from_mixed`.
            go = |abap.MustFromMixed({ val }, { sep }, { mixed }, { min })|.
          WHEN `substring`.
            go = |abap.MustSubstring({ val }, { off }, { len })|.
          WHEN `substring_from`.
            go = |abap.MustSubstringSearch(abap.SubstringFrom, { val }, { sub }, { occ }, { len }, { ignore_case })|.
          WHEN `substring_after`.
            go = |abap.MustSubstringSearch(abap.SubstringAfter, { val }, { sub }, { occ }, { len }, { ignore_case })|.
          WHEN `substring_before`.
            go = |abap.MustSubstringSearch(abap.SubstringBefore, { val }, { sub }, { occ }, { len }, | &&
                 |{ ignore_case })|.
          WHEN `substring_to`.
            go = |abap.MustSubstringSearch(abap.SubstringTo, { val }, { sub }, { occ }, { len }, { ignore_case })|.
          WHEN `repeat`.
            go = |abap.MustRepeat({ val }, { occ })|.
          WHEN `escape`.
            go = |abap.MustEscape({ val }, { format })|.
          WHEN `reverse`.
            go = |abap.Reverse({ val })|.
          WHEN `insert`.
            go = |abap.MustInsert({ val }, { sub }, { off })|.
          WHEN `condense`.
            go = |abap.Condense({ val }, { del }, { from_text }, { to_text })|.
          WHEN `translate`.
            go = |abap.TranslateFunction({ val }, { from_text }, { to_text })|.
          WHEN `segment`.
            " sep or space; neither is sep = ` `
            go = |abap.MustSegment({ val }, { index_value }, { delim }, { limits })|.
          WHEN `contains` OR `contains_any_of` OR `contains_any_not_of`.
            " one of sub, start and end
            go = |abap.MustContains({ search_kind }, { form }, { val }, { sub }, { off }, { len }, { occ }, | &&
                 |{ ignore_case })|.
            result_type = `bool`.
          WHEN `shift_left` OR `shift_right`.
            " one of places, circular and sub; none is sub = ` `
            IF source-name = `shift_left`.
              line = `false`.
            ELSE.
              line = `true`.
            ENDIF.
            IF circular IS NOT INITIAL.
              go = |abap.MustShiftCircular({ val }, { circular }, { line })|.
            ELSEIF places <> `abap.IntArgument{}`.
              go = |abap.MustShiftPlaces({ val }, { places }, { line })|.
            ELSEIF has_sub = abap_true.
              go = |abap.ShiftSub({ val }, { sub }, { line })|.
            ELSE.
              go = |abap.ShiftSub({ val }, abap.Blank, { line })|.
            ENDIF.
          WHEN OTHERS.
            IF has_sub = abap_true.
              go = |abap.MustReplaceSub({ val }, { sub }, { with }, { occ }, { ignore_case })|.
            ELSE.
              go = |abap.MustReplaceAt({ val }, { off }, { len }, { with })|.
            ENDIF.
        ENDCASE.
    ENDCASE.
    IF lines( body ) > 0.
      joined = concat_lines_of( table = body sep = `; ` ).
      go = |func() { result_type } \{ { joined }; return { go } \}()|.
    ENDIF.
  ENDMETHOD.

  METHOD hold_position.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA line TYPE string.

    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `literal`.
      RETURN.
    ENDIF.
    line = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    state-count = state-count + 1.
    entry-source = id.
    entry-name = |so{ state-count }|.
    INSERT entry INTO TABLE state-held.
    line = |{ entry-name } := { line }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD hoist_before_call.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.
    DATA count TYPE i.
    DATA line TYPE string.

    READ TABLE state-temporaries WITH TABLE KEY source = id TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    hold_position( EXPORTING ir = ir id = source-offset CHANGING state = state lines = lines ).
    hold_position( EXPORTING ir = ir id = source-sub_length CHANGING state = state lines = lines ).
    hoist( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
    READ TABLE ir-sources INTO base INDEX source-base.
    IF base-type = `string` OR base-type = `xstring`.
      RETURN.
    ENDIF.
    next = source-base.
    WHILE next <> 0.
      READ TABLE ir-sources INTO base INDEX next.
      next = base-base.
      IF find( val = base-name sub = `%` ) = 0.
        RETURN.
      ENDIF.
      IF base-kind = `variable`.
        next = 0.
      ENDIF.
    ENDWHILE.
    " the line of hoist that declares the subfield, as an assignment
    count = lines( lines ) - 1.
    READ TABLE lines INTO line INDEX count.
    line = replace( val = line sub = ` := ` with = ` = ` ).
    APPEND line TO again.
  ENDMETHOD.

  METHOD inserted_subfield.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.

    id = statement-value.
    IF id = 0 AND statement-body <> 0.
      READ TABLE ir-lists INTO entry INDEX statement-body.
      next = entry-first.
      WHILE next <> 0.
        READ TABLE ir-statements INTO row INDEX next.
        next = row-next.
        IF row-kind = `move` AND row-expression = 0 AND row-variable = statement-target.
          id = row-value.
        ENDIF.
      ENDWHILE.
    ENDIF.
    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind <> `substring`.
      id = 0.
    ENDIF.
  ENDMETHOD.

  METHOD bit_reads.
    bit_subfields( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
    bit_operands( EXPORTING ir = ir id = id CHANGING state = state lines = lines names = names ).
  ENDMETHOD.

  METHOD bit_length.
    DATA all TYPE ty_strings.
    DATA line TYPE string.

    all = names.
    IF more IS NOT INITIAL.
      APPEND more TO all.
    ENDIF.
    state-count = state-count + 1.
    length = |bn{ state-count }|.
    line = concat_lines_of( table = all sep = `, ` ).
    line = |{ length } := abap.BitLength({ line })|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD compare_bits.
    DATA hoisted TYPE ty_strings.
    DATA names TYPE ty_strings.
    DATA length TYPE string.
    DATA index TYPE i.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA op TYPE string.

    " the calls, then the subfields, then the operands of both sides, padded to the longest of them all
    hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
    hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted ).
    bit_subfields( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
    bit_subfields( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted ).
    bit_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted names = names ).
    bit_operands( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted names = names ).
    length = bit_length( EXPORTING names = names more = `` CHANGING state = state lines = hoisted ).
    a = bit_value( EXPORTING ir = ir id = row-left names = names length = length CHANGING index = index ).
    b = bit_value( EXPORTING ir = ir id = row-right names = names length = length CHANGING index = index ).
    IF row-op = `O` OR row-op = `Z` OR row-op = `M`.
      go = |abap.MustOperate(&session.Sy, abap.Op{ row-op }, abap.TypeXString, { a }, abap.TypeXString, { b })|.
    ELSE.
      op = go_compare( row-op ).
      go = |({ a } { op } { b })|.
    ENDIF.
    go = relational( hoisted = hoisted go = go ).
  ENDMETHOD.

  METHOD between_bits.
    DATA hoisted TYPE ty_strings.
    DATA names TYPE ty_strings.
    DATA length TYPE string.
    DATA index TYPE i.
    DATA value TYPE string.
    DATA operand TYPE string.
    DATA line TYPE string.

    " the calls of the operand and of low, then the operand, once and in its own length
    hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted ).
    hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted ).
    bit_reads( EXPORTING ir = ir id = row-left CHANGING state = state lines = hoisted names = names ).
    length = bit_length( EXPORTING names = names more = `` CHANGING state = state lines = hoisted ).
    value = bit_value( EXPORTING ir = ir id = row-left names = names length = length CHANGING index = index ).
    state-count = state-count + 1.
    operand = |bx{ state-count }|.
    line = |{ operand } := { value }|.
    APPEND line TO hoisted.
    " low, and high only where the operand is not less than low, each in the length of its comparison
    CLEAR names.
    index = 0.
    bit_reads( EXPORTING ir = ir id = row-right CHANGING state = state lines = hoisted names = names ).
    length = bit_length( EXPORTING names = names more = operand CHANGING state = state lines = hoisted ).
    value = bit_value( EXPORTING ir = ir id = row-right names = names length = length CHANGING index = index ).
    line = |if abap.BitPad({ operand }, { length }) < { value } \{ return false \}|.
    APPEND line TO hoisted.
    CLEAR names.
    index = 0.
    hoist_calls( EXPORTING ir = ir id = row-high CHANGING state = state lines = hoisted ).
    bit_reads( EXPORTING ir = ir id = row-high CHANGING state = state lines = hoisted names = names ).
    length = bit_length( EXPORTING names = names more = operand CHANGING state = state lines = hoisted ).
    value = bit_value( EXPORTING ir = ir id = row-high names = names length = length CHANGING index = index ).
    go = |abap.BitPad({ operand }, { length }) <= { value }|.
    go = relational( hoisted = hoisted go = go ).
  ENDMETHOD.

  METHOD hoist_compared.
    DATA a TYPE zabap2g_ir=>ty_source.
    DATA b TYPE zabap2g_ir=>ty_source.
    DATA call TYPE i.
    DATA again TYPE ty_strings.

    READ TABLE ir-sources INTO a INDEX left.
    READ TABLE ir-sources INTO b INDEX right.
    IF a-late = abap_true AND b-kind = `call`.
      " the attribute of a cast is read behind the call on the right
      compute_ahead( EXPORTING ir = ir id = left CHANGING state = state lines = lines ).
      compute_ahead( EXPORTING ir = ir id = right CHANGING state = state lines = lines ).
      RETURN.
    ENDIF.
    IF a-kind = `call` AND b-kind = `substring`.
      call = left.
    ELSEIF b-kind = `call` AND ( a-kind = `substring` OR a-kind = `variable` OR a-kind = `component` OR a-kind = `system_field` ).
      call = right.
    ENDIF.
    IF call = right AND a-kind = `substring`.
      hoist_before_call( EXPORTING ir = ir id = left CHANGING state = state lines = lines again = again ).
    ENDIF.
    IF call <> 0.
      compute_ahead( EXPORTING ir = ir id = call CHANGING state = state lines = lines ).
    ENDIF.
    add_lines( EXPORTING more = again prefix = `` CHANGING lines = lines ).
    hoist( EXPORTING ir = ir id = left CHANGING state = state lines = lines ).
    hoist( EXPORTING ir = ir id = right CHANGING state = state lines = lines ).
  ENDMETHOD.

  METHOD makes_call.
    result = abap_false.
    IF find( val = go sub = `(session,` ) >= 0 OR find( val = go sub = `(session)` ) >= 0.
      result = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD computed_row.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA row TYPE zabap2g_ir=>ty_statement.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA next TYPE i.

    result = abap_false.
    IF statement-value <> 0.
      READ TABLE ir-sources INTO source INDEX statement-value.
      IF source-kind = `call` OR source-kind = `string_function` OR source-kind = `template` OR source-kind = `embedded`
          OR source-kind = `truth`.
        result = abap_true.
      ENDIF.
      RETURN.
    ENDIF.
    IF statement-body = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-lists INTO entry INDEX statement-body.
    next = entry-first.
    WHILE next <> 0.
      READ TABLE ir-statements INTO row INDEX next.
      next = row-next.
      IF row-kind = `data`.
        CONTINUE.
      ENDIF.
      " anything but one move into the whole row computes it: COND an IF, VALUE its components
      IF row-kind <> `move` OR row-expression <> 0 OR row-variable <> statement-target OR row-value = 0.
        result = abap_true.
      ELSE.
        READ TABLE ir-sources INTO source INDEX row-value.
        IF source-kind = `conversion` AND source-base <> 0.
          READ TABLE ir-sources INTO source INDEX source-base.
        ENDIF.
        IF source-kind <> `variable` AND source-kind <> `component`
            AND source-kind <> `system_field` AND source-kind <> `substring` AND source-kind <> `literal`.
          result = abap_true.
        ENDIF.
      ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD hoist_calls.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand` OR `strlen` OR `numofchar` OR `charlen` OR `xstrlen` OR `lines`.
        READ TABLE ir-sources INTO source INDEX row-source.
        IF source-kind = `string_function` AND source-name = `bit_set`.
          " no buffered function: only a call that is its argument comes first
          next = source-arguments.
          WHILE next <> 0.
            READ TABLE ir-arguments INTO argument INDEX next.
            next = argument-next.
            READ TABLE ir-sources INTO source INDEX argument-source.
            IF source-kind = `call`.
              compute_ahead( EXPORTING ir = ir id = argument-source CHANGING state = state lines = lines ).
            ENDIF.
          ENDWHILE.
          RETURN.
        ENDIF.
        READ TABLE state-temporaries WITH TABLE KEY source = row-source TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0 AND ( source-kind = `call` OR source-kind = `string_function` ).
          compute_ahead( EXPORTING ir = ir id = row-source CHANGING state = state lines = lines ).
        ENDIF.
      WHEN `binary` OR `ipow` OR `bit`.
        hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
      WHEN `unary` OR `nmax` OR `nmin` OR `bit_not`.
        hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
      WHEN `round` OR `rescale` OR `argument`.
        hoist_calls( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        IF row-right <> 0.
          hoist_calls( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD call.
    DATA given TYPE zabap2g_ir=>ty_argument.
    DATA object TYPE zabap2g_ir=>ty_source.
    DATA dispatch TYPE zabap2g_ir=>ty_dispatch.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA formal TYPE zabap2g_ir=>ty_argument.
    DATA saved TYPE ty_state.
    DATA before TYPE ty_strings.
    DATA after TYPE ty_strings.
    DATA lines TYPE ty_strings.
    DATA next TYPE i.
    DATA next_formal TYPE i.
    DATA value TYPE string.
    DATA type TYPE string.
    DATA line TYPE string.
    DATA by_place TYPE abap_bool.
    DATA called TYPE zabap2g_ir=>ty_method.
    DATA with_object TYPE abap_bool.
    DATA refusable TYPE abap_bool.
    DATA illegal TYPE abap_bool.

    saved = state.
    " the actual parameters evaluated before the call, in the order written
    IF source-target <> 0 AND source-target <> state-ahead.
      block( EXPORTING ir = ir list = source-target CHANGING state = state lines = before ).
    ENDIF.
    IF source-method = 0.
      " a value behind its statements (inline_value of the lowering)
      go = operand_at( EXPORTING ir = ir id = source-base CHANGING state = state ).
      state-temporaries = saved-temporaries.
      state-taken = saved-taken.
      state-held = saved-held.
      IF lines( before ) = 0.
        RETURN.
      ENDIF.
      type = `bool`.
      IF source-type <> `bool`.
        type = go_type( source ).
      ENDIF.
      by_place = abap_false.
      IF source-late = abap_true AND ( source-type = `structure` OR source-type = `table` ).
        " not copied
        by_place = abap_true.
        type = |*{ type }|.
        go = |&{ go }|.
      ENDIF.
      line = |func() { type } \{|.
      IF by_place = abap_true.
        line = |(*{ line }|.
      ENDIF.
      APPEND line TO lines.
      add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
      line = |\treturn { go }|.
      APPEND line TO lines.
      line = `}()`.
      IF by_place = abap_true.
        line = `}())`.
      ENDIF.
      APPEND line TO lines.
      go = concat_lines_of( table = lines sep = |\n| ).
      RETURN.
    ENDIF.
    READ TABLE ir-methods INTO entry INDEX source-method.
    go = method_name( method = source-method entry = entry ).
    with_object = abap_false.
    IF source-receiver <> 0 AND entry-object <> 0.
      with_object = abap_true.
    ENDIF.
    IF source-dispatch <> 0.
      go = dispatch_name( ir = ir dispatch = source-dispatch ).
      " a static method of an interface: where classes differ, the dispatch takes the object
      READ TABLE ir-dispatches INTO dispatch INDEX source-dispatch.
      IF dispatch-only = 0 AND source-receiver <> 0.
        with_object = abap_true.
      ENDIF.
    ENDIF.
    called = entry.
    IF source-dispatch <> 0 AND dispatch-only <> 0.
      READ TABLE ir-methods INTO called INDEX dispatch-only.
    ENDIF.
    illegal = abap_false.
    go = |{ go }(session|.
    next = source-arguments.
    next_formal = entry-parameters.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-arguments INTO formal INDEX next_formal.
      passed( EXPORTING ir = ir method = called formal = formal id = argument-source object = with_object
              IMPORTING refusable = refusable CHANGING state = state RECEIVING go = value ).
      IF refusable = abap_true.
        illegal = abap_true.
      ENDIF.
      IF formal-checked = abap_true.
        value = with_row( EXPORTING ir = ir formal = formal id = argument-source value = value supplied = argument-supplied
                          CHANGING state = state ).
      ENDIF.
      go = |{ go }, { value }|.
      IF formal-asked = abap_true.
        value = `false`.
        IF argument-supplied = abap_true.
          value = `true`.
        ELSEIF argument-given <> 0.
          " as RAISE EVENT tells it
          READ TABLE ir-arguments INTO given INDEX argument-given.
          READ TABLE ir-sources INTO object INDEX given-source.
          value = supplied_name( object ).
        ENDIF.
        go = |{ go }, { value }|.
      ENDIF.
      next = argument-next.
      next_formal = formal-next.
    ENDWHILE.
    IF entry-asked = abap_true.
      value = `false`.
      IF source-requested = abap_true.
        value = `true`.
      ENDIF.
      go = |{ go }, { value }|.
    ENDIF.
    " the object behind the actual parameters, as ABAP reads and checks the reference last; a static method takes none, but
    " its reference is checked
    IF source-receiver <> 0 AND with_object = abap_false.
      value = operand_at( EXPORTING ir = ir id = source-receiver CHANGING state = state ).
      line = |_ = { value }.Receiver()|.
      APPEND line TO before.
    ELSEIF source-receiver <> 0.
      READ TABLE ir-sources INTO object INDEX source-receiver.
      value = operand_at( EXPORTING ir = ir id = source-receiver CHANGING state = state ).
      IF object-name <> `%me`.
        value = |{ value }.Receiver()|.
      ENDIF.
      IF illegal = abap_true.
        line = `illegal := false`.
        APPEND line TO before.
        IF source-dispatch <> 0 AND dispatch-only = 0.
          line = dispatch_name( ir = ir dispatch = source-dispatch ).
          value = |abap.AcceptOf({ value }, &illegal, c{ line+1 }, "{ entry-name }")|.
        ELSE.
          value = |abap.Accept({ value }, &illegal, { method_names( called ) })|.
        ENDIF.
      ENDIF.
      go = |{ go }, { value }|.
    ENDIF.
    IF source-handled <> 0.
      READ TABLE ir-sources INTO object INDEX source-handled.
      line = |{ go_name( object ) } = 0|.
      APPEND line TO before.
    ENDIF.
    IF entry-exceptions IS NOT INITIAL.
      value = `nil`.
      IF source-handled <> 0.
        value = |&{ go_name( object ) }|.
      ENDIF.
      go = |{ go }, { value }|.
    ENDIF.
    go = go && `)`.
    IF source-after <> 0.
      block( EXPORTING ir = ir list = source-after CHANGING state = state lines = after ).
    ENDIF.
    " the names that before and after declare are known only in there
    state-temporaries = saved-temporaries.
    state-taken = saved-taken.
    state-held = saved-held.
    IF lines( before ) = 0 AND lines( after ) = 0.
      RETURN.
    ENDIF.
    line = `func() {`.
    IF entry-returning <> 0.
      type = go_type( source ).
      line = |func() { type } \{|.
      go = |return { go }|.
    ENDIF.
    APPEND line TO lines.
    add_lines( EXPORTING more = before prefix = |\t| CHANGING lines = lines ).
    IF lines( after ) > 0.
      line = |\tdefer func() \{|.
      APPEND line TO lines.
      add_lines( EXPORTING more = after prefix = |\t\t| CHANGING lines = lines ).
      line = |\t\}()|.
      APPEND line TO lines.
    ENDIF.
    line = |\t{ go }|.
    APPEND line TO lines.
    line = `}()`.
    APPEND line TO lines.
    go = concat_lines_of( table = lines sep = |\n| ).
  ENDMETHOD.

  METHOD passed.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA parameter TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA function TYPE string.
    DATA before TYPE string.

    refusable = abap_false.
    READ TABLE ir-sources INTO source INDEX id.
    READ TABLE ir-sources INTO parameter INDEX formal-source.
    type = go_type( parameter ).
    IF formal-direct = abap_true.
      IF source-kind = `initial`.
        go = go_initial( parameter ).
      ELSE.
        go = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
      ENDIF.
      RETURN.
    ENDIF.
    IF source-kind = `initial`.
      go = go_initial( parameter ).
      go = |abap.Ref[{ type }]({ go })|.
      RETURN.
    ENDIF.
    IF source-kind <> `variable` AND source-kind <> `component`
        AND source-kind <> `system_field`.
      " a literal, a template or a chain, which nothing can change: a copy
      go = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
      go = |abap.Ref[{ type }]({ go })|.
      RETURN.
    ENDIF.
    " by reference; through a field symbol or a reference checked as written where the procedure writes it: a method
    " refuses the key of a table with an exception
    source-write = formal-written.
    IF source-kind = `system_field`.
      go = operand( EXPORTING source = source CHANGING state = state ).
    ELSE.
      go = go_name( source ).
    ENDIF.
    IF source-write = abap_true AND method-class IS NOT INITIAL AND object = abap_true.
      before = go.
      go = replace( val = go sub = `.DW("` with = `.PassedToD(&illegal, "` ).
      go = replace( val = go sub = `.W("` with = `.PassedTo(&illegal, "` ).
      IF go <> before.
        refusable = abap_true.
      ENDIF.
    ELSEIF source-write = abap_true AND method-class IS NOT INITIAL.
      function = |.PassedD({ method_names( method ) }, "|.
      go = replace( val = go sub = `.DW("` with = function ).
      function = |.Passed({ method_names( method ) }, "|.
      go = replace( val = go sub = `.W("` with = function ).
    ENDIF.
    go = |&{ go }|.
    IF source-type = `structure` AND source-structure <> parameter-structure.
      " a compatible type
      go = |abap.As[{ type }]({ go })|.
    ENDIF.
  ENDMETHOD.

  METHOD method_name.
    DATA name TYPE string.

    IF entry-class IS INITIAL.
      name = to_lower( entry-name ).
      name = go_field( name ).
      go = |f{ method }_{ name+2 }|.
      RETURN.
    ENDIF.
    name = to_lower( |{ entry-class }_{ entry-name }| ).
    " RAISE and the name of an event
    name = replace( val = name sub = ` ` with = `_` ).
    name = replace( val = name sub = `/` with = `_` occ = 0 ).
    name = replace( val = name sub = `=` with = `_` occ = 0 ).
    name = replace( val = name sub = `~` with = `I` ).
    go = |m{ method }_{ name }|.
  ENDMETHOD.

  METHOD method_head.
    DATA next TYPE i.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA parameter TYPE zabap2g_ir=>ty_source.
    DATA returning TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA type TYPE string.

    head = `(session *program`.
    arguments = `session`.
    next = entry-parameters.
    WHILE next <> 0.
      READ TABLE ir-arguments INTO argument INDEX next.
      READ TABLE ir-sources INTO parameter INDEX argument-source.
      parameter-reference = abap_false.
      parameter-checked = abap_false.
      name = go_name( parameter ).
      type = go_type( parameter ).
      arguments = |{ arguments }, { name }|.
      IF argument-checked = abap_true.
        head = |{ head }, { name } abap.RefOf[{ type }]|.
      ELSEIF argument-direct = abap_true.
        head = |{ head }, { name } { type }|.
      ELSE.
        head = |{ head }, { name } *{ type }|.
      ENDIF.
      IF argument-asked = abap_true.
        name = supplied_name( parameter ).
        head = |{ head }, { name } bool|.
        arguments = |{ arguments }, { name }|.
      ENDIF.
      next = argument-next.
    ENDWHILE.
    IF entry-asked = abap_true.
      READ TABLE ir-sources INTO returning INDEX entry-returning.
      name = supplied_name( returning ).
      head = |{ head }, { name } bool|.
      arguments = |{ arguments }, { name }|.
    ENDIF.
    IF entry-object <> 0.
      head = |{ head }, v__me r{ entry-object }|.
      arguments = |{ arguments }, v__me|.
    ENDIF.
    IF entry-exceptions IS NOT INITIAL.
      head = |{ head }, v__exc *int32|.
      arguments = |{ arguments }, v__exc|.
    ENDIF.
    head = head && `)`.
    IF entry-returning <> 0.
      READ TABLE ir-sources INTO returning INDEX entry-returning.
      name = go_name( returning ).
      type = go_type( returning ).
      head = |{ head } ({ name } { type })|.
    ENDIF.
  ENDMETHOD.

  METHOD dispatch_name.
    DATA dispatch_row TYPE zabap2g_ir=>ty_dispatch.
    DATA entry TYPE zabap2g_ir=>ty_method.

    READ TABLE ir-dispatches INTO dispatch_row INDEX dispatch.
    IF dispatch_row-only <> 0.
      READ TABLE ir-methods INTO entry INDEX dispatch_row-only.
      go = method_name( method = dispatch_row-only entry = entry ).
      RETURN.
    ENDIF.
    READ TABLE ir-methods INTO entry INDEX dispatch_row-method.
    go = method_name( method = dispatch entry = entry ).
    go = |d{ go+1 }|.
  ENDMETHOD.

  METHOD method_names.
    DATA class TYPE string.

    " a local class without its object
    class = substring_after( val = |={ entry-class }| sub = `=` occ = -1 ).
    go = |"{ class }", "{ entry-name }"|.
  ENDMETHOD.

  METHOD dispatches.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA next TYPE i.
    DATA writes TYPE abap_bool.
    DATA refused TYPE ty_strings.
    DATA owners TYPE ty_strings.
    DATA quoted TYPE string.
    DATA dispatch TYPE zabap2g_ir=>ty_dispatch.
    DATA target TYPE zabap2g_ir=>ty_dispatch_target.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA implementation TYPE zabap2g_ir=>ty_method.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA done TYPE zabap2g_ir=>ty_ids.
    DATA method TYPE i.
    DATA number TYPE i.
    DATA head TYPE string.
    DATA arguments TYPE string.
    DATA name TYPE string.
    DATA classes TYPE string.
    DATA static TYPE abap_bool.
    DATA cases TYPE ty_strings.
    DATA line TYPE string.

    WHILE number < lines( ir-dispatches ).
      number = number + 1.
      READ TABLE ir-dispatches INTO dispatch INDEX number.
      IF dispatch-only <> 0.
        CONTINUE.
      ENDIF.
      READ TABLE ir-methods INTO entry INDEX dispatch-method.
      READ TABLE ir-object_classes INTO class INDEX dispatch-class.
      static = abap_false.
      IF entry-object = 0.
        static = abap_true.
        entry-object = class-reference.
      ENDIF.
      method_head( EXPORTING ir = ir entry = entry IMPORTING head = head arguments = arguments ).
      IF static = abap_true.
        arguments = replace( val = arguments sub = `, v__me` with = `` ).
      ENDIF.
      name = dispatch_name( ir = ir dispatch = number ).
      line = ``.
      APPEND line TO lines.
      line = |// { name } calls the method { entry-name } of the class of the object.|.
      APPEND line TO lines.
      line = |func { name }{ head } \{|.
      APPEND line TO lines.
      " one case for each method, with the classes that have it
      CLEAR cases.
      CLEAR refused.
      CLEAR owners.
      CLEAR done.
      LOOP AT ir-dispatch_targets INTO target WHERE dispatch = number.
        method = target-method.
        READ TABLE done WITH KEY table_line = method TRANSPORTING NO FIELDS.
        IF sy-subrc = 0.
          CONTINUE.
        ENDIF.
        APPEND method TO done.
        READ TABLE ir-methods INTO implementation INDEX method.
        classes = ``.
        LOOP AT ir-dispatch_targets INTO target WHERE dispatch = number AND method = method.
          IF classes IS NOT INITIAL.
            classes = classes && `, `.
          ENDIF.
          classes = |{ classes }{ target-class }|.
        ENDLOOP.
        line = |\tcase { classes }:|.
        IF implementation-abstract = abap_true.
          " called while the constructor of its class runs
          IF method <> dispatch-method.
            APPEND line TO refused.
            line = |\t\tpanic(abap.IllegalMethod({ method_names( implementation ) }))|.
            APPEND line TO refused.
          ENDIF.
          CONTINUE.
        ENDIF.
        APPEND line TO cases.
        APPEND line TO owners.
        quoted = method_names( implementation ).
        quoted = substring_before( val = quoted sub = `,` ).
        line = |\t\treturn { quoted }|.
        APPEND line TO owners.
        name = method_name( method = method entry = implementation ).
        IF entry-returning <> 0.
          line = |\t\treturn { name }({ arguments })|.
          APPEND line TO cases.
        ELSE.
          line = |\t\t{ name }({ arguments })|.
          APPEND line TO cases.
          line = |\t\treturn|.
          APPEND line TO cases.
        ENDIF.
      ENDLOOP.
      IF lines( cases ) > 0 OR lines( refused ) > 0.
        line = |\tswitch v__me.P.class \{|.
        APPEND line TO lines.
        add_lines( EXPORTING more = cases prefix = `` CHANGING lines = lines ).
        add_lines( EXPORTING more = refused prefix = `` CHANGING lines = lines ).
        line = |\t\}|.
        APPEND line TO lines.
      ENDIF.
      " an abstract method, called while the constructor of its class runs
      quoted = method_names( entry ).
      line = |\tpanic(abap.IllegalMethod({ quoted }))|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      " an actual parameter that cannot be written is refused with the name of the class
      writes = abap_false.
      next = entry-parameters.
      WHILE next <> 0.
        READ TABLE ir-arguments INTO argument INDEX next.
        IF argument-written = abap_true AND argument-direct = abap_false.
          writes = abap_true.
        ENDIF.
        next = argument-next.
      ENDWHILE.
      IF writes = abap_false.
        CONTINUE.
      ENDIF.
      name = dispatch_name( ir = ir dispatch = number ).
      line = ``.
      APPEND line TO lines.
      line = |// c{ name+1 } is the class that has the method { entry-name } for the object.|.
      APPEND line TO lines.
      line = |func c{ name+1 }(object r{ entry-object }) string \{|.
      APPEND line TO lines.
      IF lines( owners ) > 0.
        line = |\tswitch object.P.class \{|.
        APPEND line TO lines.
        add_lines( EXPORTING more = owners prefix = `` CHANGING lines = lines ).
        line = |\t\}|.
        APPEND line TO lines.
      ENDIF.
      quoted = substring_before( val = quoted sub = `,` ).
      line = |\treturn { quoted }|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDWHILE.
  ENDMETHOD.

  METHOD is_numbered.
    DATA class TYPE zabap2g_ir=>ty_object_class.

    yes = abap_false.
    LOOP AT ir-object_classes INTO class.
      IF class-structure = structure.
        READ TABLE ir-object_classes INTO class INDEX class-root.
        yes = class-numbered.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD event.
    DATA event TYPE zabap2g_ir=>ty_event.
    DATA method TYPE zabap2g_ir=>ty_method.
    DATA branch TYPE zabap2g_ir=>ty_branch.
    DATA next TYPE i.
    DATA own TYPE string.
    DATA all TYPE string.
    DATA body TYPE ty_strings.
    DATA line TYPE string.

    IF statement-branches = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-events INTO event INDEX statement-index.
    READ TABLE ir-methods INTO method INDEX state-procedure.
    own = `nil`.
    IF event-single = abap_true.
      own = |v__me.P.handlers.Of({ statement-index })|.
    ENDIF.
    all = `nil, nil`.
    IF event-lists > 0.
      all = |session.event{ statement-index }[:], levels{ statement-index }[v__me.P.class]|.
      IF event-static = abap_true.
        all = |session.event{ statement-index }[:], levels{ statement-index }[{ method-raiser }]|.
      ENDIF.
    ENDIF.
    line = |raise := abap.RaiseEvent({ own }, { all })|.
    APPEND line TO lines.
    line = `for raise.Next() {`.
    APPEND line TO lines.
    line = |\tswitch raise.Handler \{|.
    APPEND line TO lines.
    next = statement-branches.
    WHILE next <> 0.
      READ TABLE ir-branches INTO branch INDEX next.
      next = branch-next.
      line = |\tcase { branch-handler }:|.
      APPEND line TO lines.
      CLEAR body.
      block( EXPORTING ir = ir list = branch-body CHANGING state = state lines = body ).
      add_lines( EXPORTING more = body prefix = |\t\t| CHANGING lines = lines ).
    ENDWHILE.
    line = |\t\}|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD set_handler.
    DATA handler TYPE zabap2g_ir=>ty_handler.
    DATA object TYPE string.
    DATA list TYPE string.
    DATA on TYPE string.
    DATA go TYPE string.
    DATA line TYPE string.

    READ TABLE ir-handlers INTO handler INDEX statement-index.
    object = `nil`.
    IF statement-value <> 0.
      object = |{ operand_at( EXPORTING ir = ir id = statement-value CHANGING state = state ) }.Handler()|.
    ENDIF.
    list = |&session.event{ handler-event }[{ handler-list }]|.
    IF statement-target <> 0.
      list = operand_at( EXPORTING ir = ir id = statement-target CHANGING state = state ).
      list = |abap.HandlersOf(&{ list }.Sender().handlers, { handler-event })|.
    ENDIF.
    on = `true`.
    IF statement-condition <> 0.
      on = condition( EXPORTING ir = ir id = statement-condition CHANGING state = state ).
    ENDIF.
    go = |abap.SetHandler({ object }, { list }, { statement-index }, { handler-of }, { on })|.
    line = |session.Sy.Subrc = max(session.Sy.Subrc, { go })|.
    IF statement-options = ` first`.
      line = |session.Sy.Subrc = { go }|.
    ENDIF.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD event_levels.
    DATA event TYPE zabap2g_ir=>ty_event.
    DATA level TYPE zabap2g_ir=>ty_event_level.
    DATA last TYPE zabap2g_ir=>ty_event_level.
    DATA number TYPE i.
    DATA classes TYPE string.
    DATA line TYPE string.

    LOOP AT ir-events INTO event.
      number = number + 1.
      IF event-lists = 0.
        CONTINUE.
      ENDIF.
      line = ``.
      APPEND line TO lines.
      line = |// levels{ number } are the lists of the handlers of { event-name } that a class calls, by its number.|.
      APPEND line TO lines.
      line = |var levels{ number } = [...][]abap.Level\{|.
      APPEND line TO lines.
      CLEAR last.
      line = ``.
      classes = ``.
      LOOP AT ir-event_levels INTO level WHERE event = number.
        IF level-class = last-class AND level-list = last-list.
          classes = |{ classes }, { level-of }|.
          CONTINUE.
        ENDIF.
        IF classes IS NOT INITIAL.
          line = |{ line }, Of: []int32\{{ classes }\}|.
        ENDIF.
        IF level-class <> last-class.
          IF line IS NOT INITIAL.
            line = |{ line }\}\},|.
            APPEND line TO lines.
          ENDIF.
          line = |\t{ level-class }: \{\{List: { level-list }|.
        ELSE.
          line = |{ line }\}, \{List: { level-list }|.
        ENDIF.
        classes = ``.
        IF level-of <> 0.
          classes = |{ level-of }|.
        ENDIF.
        last = level.
        IF level-list = -1.
          line = |\t{ level-class }: nil,|.
          APPEND line TO lines.
          line = ``.
        ENDIF.
      ENDLOOP.
      IF classes IS NOT INITIAL.
        line = |{ line }, Of: []int32\{{ classes }\}|.
      ENDIF.
      IF line IS NOT INITIAL.
        line = |{ line }\}\},|.
        APPEND line TO lines.
      ENDIF.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_handled.
    DATA class TYPE zabap2g_ir=>ty_object_class.

    yes = abap_false.
    LOOP AT ir-object_classes INTO class.
      IF class-structure = structure.
        READ TABLE ir-object_classes INTO class INDEX class-root.
        yes = class-handled.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD counts_as.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA other TYPE zabap2g_ir=>ty_object_class.
    DATA number TYPE i.
    DATA next TYPE i.
    DATA below TYPE abap_bool.
    DATA line TYPE string.

    IF entry-object = 0 OR entry-name <> `CONSTRUCTOR`.
      RETURN.
    ENDIF.
    LOOP AT ir-object_classes INTO class.
      IF class-key = entry-class.
        number = sy-tabix.
        EXIT.
      ENDIF.
    ENDLOOP.
    IF number = 0 OR is_numbered( ir = ir structure = class-structure ) = abap_false.
      RETURN.
    ENDIF.
    LOOP AT ir-object_classes INTO other WHERE created = abap_true.
      next = other-super.
      WHILE next > number.
        READ TABLE ir-object_classes INTO other INDEX next.
        next = other-super.
      ENDWHILE.
      IF next = number.
        below = abap_true.
      ENDIF.
    ENDLOOP.
    IF below = abap_false.
      RETURN.
    ENDIF.
    line = |if v__me.P.class != { number } \{|.
    APPEND line TO lines.
    line = |\tdefer abap.Constructed(&v__me.P.class, v__me.P.class)|.
    APPEND line TO lines.
    line = |\tv__me.P.class = { number }|.
    APPEND line TO lines.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD interface_attributes.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA root TYPE zabap2g_ir=>ty_object_class.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA entry TYPE zabap2g_ir=>ty_attribute_place.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA place TYPE ty_place.
    DATA places TYPE ty_places.
    DATA name TYPE string.
    DATA head TYPE string.
    DATA line TYPE string.

    LOOP AT ir-object_classes INTO class WHERE interface = abap_true.
      READ TABLE ir-object_classes INTO root INDEX class-root.
      LOOP AT ir-components INTO component WHERE structure = class-structure.
        CLEAR places.
        CLEAR place.
        LOOP AT ir-attribute_places INTO entry WHERE structure = class-structure AND attribute = component-name.
          place-class = entry-class.
          IF entry-class = 0.
            place-go = |&abap.ObjectAs[s{ class-structure }](object).{ go_field( component-name ) }|.
          ELSE.
            place-go = |&{ object_field( pointer = `object` name = entry-component ) }|.
          ENDIF.
          APPEND place TO places.
        ENDLOOP.
        CLEAR source.
        source-type = component-type.
        source-length = component-length.
        source-decimals = component-decimals.
        source-table = component-table.
        source-structure = component-nested.
        name = place_name( letter = `a` number = |{ class-structure }| name = component-name ).
        line = ``.
        APPEND line TO lines.
        line = |// { name } is the attribute { to_upper( substring_before( val = component-name sub = `%` ) ) } of the object.|.
        APPEND line TO lines.
        head = |{ name }(object *s{ root-structure }) *{ go_type( source ) }|.
        place_function( EXPORTING head = head places = places CHANGING lines = lines ).
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD interface_statics.
    DATA attribute TYPE zabap2g_ir=>ty_class_attribute.
    DATA held TYPE zabap2g_ir=>ty_class_attribute.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA entry TYPE zabap2g_ir=>ty_static_place.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA place TYPE ty_place.
    DATA places TYPE ty_places.
    DATA index TYPE i.
    DATA name TYPE string.
    DATA own TYPE string.
    DATA head TYPE string.
    DATA line TYPE string.

    LOOP AT ir-class_attributes INTO attribute.
      index = index + 1.
      source = attribute_source( ir = ir attribute = attribute ).
      IF find( val = source-name sub = `.interface` ) < 0.
        CONTINUE.
      ENDIF.
      CLEAR places.
      LOOP AT ir-static_places INTO entry WHERE attribute = index.
        READ TABLE ir-class_attributes INTO held INDEX entry-place.
        own = |class{ held-class }|.
        place-class = entry-class.
        place-before = |if session.{ own } == nil \{ newClass{ held-class }(session) \}|.
        place-go = |&session.{ go_name( attribute_source( ir = ir attribute = held ) ) }|.
        APPEND place TO places.
      ENDLOOP.
      READ TABLE ir-object_classes INTO class WITH KEY key = `OBJECT`.
      name = place_name( letter = `x` number = |{ index }| name = source-name ).
      line = ``.
      APPEND line TO lines.
      line = |// { name } is the static attribute { to_upper( substring_before( val = source-name sub = `.` ) ) } of the class of the object.|.
      APPEND line TO lines.
      head = |{ name }(session *program, object *s{ class-structure }) *{ go_type( source ) }|.
      place_function( EXPORTING head = head places = places CHANGING lines = lines ).
    ENDLOOP.
  ENDMETHOD.

  METHOD attribute_source.
    DATA data TYPE zabap2g_ir=>ty_ids.
    DATA id TYPE i.
    DATA row TYPE zabap2g_ir=>ty_statement.

    CLEAR source.
    data_statements( EXPORTING ir = ir list = attribute-body CHANGING ids = data ).
    LOOP AT data INTO id.
      READ TABLE ir-statements INTO row INDEX id.
      IF row-options <> ` group`.
        READ TABLE ir-sources INTO source INDEX row-variable.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD place_name.
    DATA field TYPE string.

    field = name.
    IF find( val = field sub = `%` ) > 0.
      field = substring_before( val = field sub = `%` ).
    ENDIF.
    IF find( val = field sub = `.` ) > 0.
      field = substring_before( val = field sub = `.` ).
    ENDIF.
    field = go_field( field ).
    go = |{ letter }{ number }_{ field+2 }|.
  ENDMETHOD.

  METHOD place_function.
    DATA place TYPE ty_place.
    DATA other TYPE ty_place.
    DATA several TYPE abap_bool.
    DATA classes TYPE string.
    DATA done TYPE ty_strings.
    DATA line TYPE string.

    line = |func { head } \{|.
    APPEND line TO lines.
    READ TABLE places INTO other INDEX 1.
    LOOP AT places INTO place.
      IF place-go <> other-go.
        several = abap_true.
      ENDIF.
    ENDLOOP.
    IF places IS INITIAL.
      " no object that has the attribute is ever created
      line = |\tpanic(abap.ErrIllegalMethod)|.
      APPEND line TO lines.
    ELSEIF several = abap_false.
      IF other-before IS NOT INITIAL.
        line = |\t{ other-before }|.
        APPEND line TO lines.
      ENDIF.
      line = |\treturn { other-go }|.
      APPEND line TO lines.
    ELSE.
      line = |\tswitch object.class \{|.
      APPEND line TO lines.
      LOOP AT places INTO place.
        READ TABLE done WITH KEY table_line = place-go TRANSPORTING NO FIELDS.
        IF sy-subrc = 0.
          CONTINUE.
        ENDIF.
        APPEND place-go TO done.
        classes = ``.
        LOOP AT places INTO other WHERE go = place-go.
          IF classes IS NOT INITIAL.
            classes = classes && `, `.
          ENDIF.
          classes = |{ classes }{ other-class }|.
        ENDLOOP.
        line = |\tcase { classes }:|.
        APPEND line TO lines.
        IF place-before IS NOT INITIAL.
          line = |\t\t{ place-before }|.
          APPEND line TO lines.
        ENDIF.
        line = |\t\treturn { place-go }|.
        APPEND line TO lines.
      ENDLOOP.
      line = |\t\}|.
      APPEND line TO lines.
      line = |\tpanic(abap.ErrIllegalMethod)|.
      APPEND line TO lines.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD object_field.
    DATA position TYPE i.
    DATA field TYPE string.
    DATA number TYPE string.

    field = go_field( name ).
    go = |{ pointer }.{ field }|.
    position = find( val = name sub = `%` ).
    IF position > 0.
      position = position + 1.
      number = name+position.
      IF number(1) = `i`.
        " declared by the interface of the reference: it lies where the class of the object has it
        go = |(*{ place_name( letter = `a` number = substring( val = number off = 1 ) name = name ) }({ pointer }))|.
        RETURN.
      ENDIF.
      go = |abap.ObjectAs[s{ number }]({ pointer }).{ field }|.
    ENDIF.
  ENDMETHOD.

  METHOD methods.
    DATA entry TYPE zabap2g_ir=>ty_method.
    DATA argument TYPE zabap2g_ir=>ty_argument.
    DATA parameter TYPE zabap2g_ir=>ty_source.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA returning TYPE zabap2g_ir=>ty_source.
    DATA body TYPE ty_strings.
    DATA inner TYPE ty_strings.
    DATA end TYPE ty_strings.
    DATA head TYPE string.
    DATA name TYPE string.
    DATA type_value TYPE string.
    DATA result TYPE string.
    DATA line TYPE string.

    LOOP AT ir-methods INTO entry.
      index = index + 1.
      IF entry-abstract = abap_true.
        CONTINUE.
      ENDIF.
      name = method_name( method = index entry = entry ).
      method_head( EXPORTING ir = ir entry = entry IMPORTING head = head ).
      head = |func { name }{ head }|.
      CLEAR body.
      CLEAR inner.
      CLEAR end.
      CLEAR result.
      IF entry-missing = `fail`.
        line = ``.
        APPEND line TO lines.
        line = |{ head } \{|.
        APPEND line TO lines.
        line = |\tpanic(abap.IllegalMethod({ method_names( entry ) }))|.
        APPEND line TO lines.
        line = `}`.
        APPEND line TO lines.
        CONTINUE.
      ENDIF.
      counts_as( EXPORTING ir = ir entry = entry CHANGING lines = body ).
      IF entry-returning <> 0.
        READ TABLE ir-sources INTO returning INDEX entry-returning.
        result = go_name( returning ).
      ENDIF.
      " what a procedure does behind its last statement, unless an exception leaves it: the values passed back, and
      " sy-subrc, which a method sets
      state-block_number = 0.
      state-block_last = abap_true.
      state-procedure = index.
      IF entry-finish <> 0.
        block( EXPORTING ir = ir list = entry-finish CHANGING state = state lines = end ).
      ENDIF.
      " the handlers of an event set it themselves
      IF entry-class IS NOT INITIAL AND entry-missing IS INITIAL AND entry-event = 0.
        line = `session.Sy.Subrc = 0`.
        APPEND line TO end.
      ENDIF.
      IF lines( end ) > 0.
        state-block_number = 1.
        state-block_last = abap_false.
      ENDIF.
      " a RETURN, a CHECK outside a loop and an EXIT outside a loop return
      CLEAR state-loops.
      state-escape_depth = 0.
      CLEAR state-escapes.
      CLEAR state-targets.
      state-block_used = abap_false.
      state-group_targets = abap_false.
      class_pointers( EXPORTING ir = ir procedure = index CHANGING lines = body ).
      IF entry-returning <> 0.
        " the RETURNING parameter starts with its initial value in every call
        type_value = go_initial( returning ).
        line = |{ result } = { type_value }|.
        APPEND line TO body.
      ENDIF.
      declarations( EXPORTING ir = ir list = entry-body CHANGING state = state lines = body ).
      line_functions( EXPORTING ir = ir list = entry-body CHANGING state = state lines = body ).
      block( EXPORTING ir = ir list = entry-body CHANGING state = state lines = inner ).
      IF state-block_used = abap_true.
        line = |block{ state-block_number }:|.
        APPEND line TO body.
        line = `for {`.
        APPEND line TO body.
        line = `break`.
        APPEND line TO inner.
        add_lines( EXPORTING more = inner prefix = |\t| CHANGING lines = body ).
        line = `}`.
        APPEND line TO body.
      ELSE.
        add_lines( EXPORTING more = inner prefix = `` CHANGING lines = body ).
      ENDIF.
      add_lines( EXPORTING more = end prefix = `` CHANGING lines = body ).
      drop_overwritten( EXPORTING result = result CHANGING lines = body ).
      line = ``.
      APPEND line TO lines.
      line = |{ head } \{|.
      APPEND line TO lines.
      IF entry-framed = abap_true.
        line = |\tframe := new(abap.Frame)|.
        APPEND line TO lines.
        line = |\tdefer frame.End()|.
        APPEND line TO lines.
        next = entry-parameters.
        WHILE next <> 0.
          READ TABLE ir-arguments INTO argument INDEX next.
          next = argument-next.
          IF argument-framed = abap_true.
            READ TABLE ir-sources INTO parameter INDEX argument-source.
            name = checked_name( parameter ).
            line = |\t{ name }.Owned(frame)|.
            APPEND line TO lines.
          ENDIF.
        ENDWHILE.
      ENDIF.
      IF state-group_targets = abap_true.
        line = |\tdefer session.LeaveLoops(session.Loops())|.
        APPEND line TO lines.
      ENDIF.
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      IF entry-returning <> 0.
        line = |\treturn|.
        APPEND line TO lines.
      ENDIF.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD drop_overwritten.
    DATA kept TYPE ty_strings.
    DATA line TYPE string.
    DATA follow TYPE string.
    DATA name TYPE string.
    DATA plain TYPE string.
    DATA target TYPE string.
    DATA value TYPE string.
    DATA index TYPE i.
    DATA next TYPE i.
    DATA position TYPE i.
    DATA declared TYPE abap_bool.
    DATA started TYPE abap_bool.

    WHILE index < lines( lines ).
      index = index + 1.
      READ TABLE lines INTO line INDEX index.
      position = find( val = line sub = `= initS` ).
      IF position <= 0.
        APPEND line TO kept.
        CONTINUE.
      ENDIF.
      declared = abap_false.
      next = index + 1.
      position = find( val = line sub = ` := initS` ).
      IF position > 0.
        " name := initS1(), then _ = name
        declared = abap_true.
        next = index + 2.
      ELSE.
        position = find( val = line sub = ` = initS` ).
      ENDIF.
      IF position <= 0.
        APPEND line TO kept.
        CONTINUE.
      ENDIF.
      name = line+0(position).
      IF declared = abap_false.
        " only the first value of the RETURNING parameter: a later one can be seen behind an exception
        IF name <> result OR started = abap_true.
          APPEND line TO kept.
          CONTINUE.
        ENDIF.
        started = abap_true.
      ENDIF.
      CLEAR follow.
      READ TABLE lines INTO follow INDEX next.
      target = |{ name } = |.
      IF find( val = follow sub = target ) <> 0.
        APPEND line TO kept.
        CONTINUE.
      ENDIF.
      value = substring_after( val = follow sub = target ).
      plain = replace( val = name sub = |\t| with = `` occ = 0 ).
      IF find( val = value sub = plain ) >= 0 OR find( val = value sub = |\n| ) >= 0
          OR substring( val = value off = strlen( value ) - 1 ) = `{` OR substring( val = value off = strlen( value ) - 1 ) = `(`.
        APPEND line TO kept.
        CONTINUE.
      ENDIF.
      IF declared = abap_false.
        CONTINUE.
      ENDIF.
      line = |{ name } := { value }|.
      APPEND line TO kept.
      index = index + 1.
      READ TABLE lines INTO line INDEX index.
      APPEND line TO kept.
      index = index + 1.
    ENDWHILE.
    lines = kept.
  ENDMETHOD.

  METHOD checked_name.
    DATA plain TYPE zabap2g_ir=>ty_source.
    DATA length TYPE i.

    plain-kind = `variable`.
    plain-name = source-name.
    length = find( val = plain-name sub = `-` ).
    IF length > 0.
      plain-name = plain-name+0(length).
    ENDIF.
    go = go_name( plain ).
  ENDMETHOD.

  METHOD with_row.
    DATA owner TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA parameter TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA name TYPE string.
    DATA place TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    READ TABLE ir-sources INTO parameter INDEX formal-source.
    type = go_type( parameter ).
    IF formal-framed = abap_true AND supplied = abap_false.
      go = |abap.RefOf[{ type }]\{P: { value }, Row: abap.Omitted\}|.
      RETURN.
    ENDIF.
    IF source-framed = abap_true.
      go = |abap.RefOf[{ type }]\{P: { value }, Row: frame\}|.
      RETURN.
    ENDIF.
    go = |abap.RefOf[{ type }]\{P: { value }\}|.
    IF source-kind <> `variable` AND source-kind <> `component`.
      RETURN.
    ENDIF.
    IF in_object( ir = ir source = source ) = abap_true.
      RETURN.
    ENDIF.
    IF find( val = source-name sub = `->` ) > 0 OR find( val = source-name sub = `<` ) = 0.
      name = symbol_name( source ).
    ELSEIF find( val = source-name sub = `%line` ) = 0.
      " the row of a table expression, searched once: where it lies is asked right after the search
      name = |{ line_name( source-name ) }()|.
      WHILE find( val = source-name sub = `-` ) >= 0.
        READ TABLE ir-sources INTO source INDEX source-base.
      ENDWHILE.
      place = operand_at( EXPORTING ir = ir id = source-base CHANGING state = state ).
      go = replace( val = value sub = name with = `row` ).
      name = |row := { name }; |.
      place = |abap.RefFound({ place }, row, nil)|.
      owner = row_owner( ir = ir table = source-base ).
      IF owner IS NOT INITIAL.
        place = |{ place }.Of({ owner })|.
      ENDIF.
      go = |func() abap.RefOf[{ type }] \{ { name }return abap.RefOf[{ type }]\{P: { go }, Row: { place }.Row\} \}()|.
      RETURN.
    ELSEIF source-checked = abap_true.
      " a parameter of the caller handed on
      name = checked_name( source ).
    ELSE.
      RETURN.
    ENDIF.
    go = |abap.RefOf[{ type }]\{P: { value }, Row: { name }.Row\}|.
  ENDMETHOD.

  METHOD supplied_name.
    DATA plain TYPE zabap2g_ir=>ty_source.

    plain-kind = `variable`.
    plain-name = source-name.
    go = go_name( plain ).
    go = |has{ go+1 }|.
  ENDMETHOD.

  METHOD type_value.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind = `substring` OR source-kind = `function` OR source-kind = `result`.
      name = temporary( id = id state = state ).
      go = |{ name }T|.
    ELSE.
      go = go_type_value( source ).
    ENDIF.
  ENDMETHOD.

  METHOD to_string.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA value TYPE string.
    DATA from TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    from = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
    value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-type = `string`.
      go = value.
      RETURN.
    ENDIF.
    IF source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      target-type = `string`.
      go = go_cell( source = source target = target value = value from = from to = `abap.TypeString` ).
      IF go IS NOT INITIAL.
        go = |abap.Must({ go })|.
        RETURN.
      ENDIF.
    ENDIF.
    go = |abap.MustConvert[string]({ from }, { value }, abap.TypeString)|.
  ENDMETHOD.

  METHOD to_i.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA value TYPE string.
    DATA from TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    value = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-type = `i`.
      go = value.
      RETURN.
    ENDIF.
    from = type_value( EXPORTING ir = ir id = id CHANGING state = state ).
    IF source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`.
      target-type = `i`.
      go = go_cell( source = source target = target value = value from = from to = `abap.TypeI` ).
      IF go IS NOT INITIAL.
        go = |abap.Must({ go })|.
        RETURN.
      ENDIF.
    ENDIF.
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
    DATA function TYPE string.
    DATA name TYPE string.
    DATA call TYPE string.
    DATA line TYPE string.

    IF id = 0.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO source INDEX id.
    IF source-kind <> `substring` AND source-kind <> `function` AND source-kind <> `result`
        AND source-kind <> `conversion` AND source-kind <> `bit_expression`.
      RETURN.
    ENDIF.
    READ TABLE state-temporaries WITH TABLE KEY source = id TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.
    IF source-kind = `bit_expression`.
      bit_expression( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
      RETURN.
    ENDIF.
    IF source-kind = `conversion`.
      conversion( EXPORTING ir = ir id = id CHANGING state = state lines = lines ).
      RETURN.
    ENDIF.
    IF source-kind <> `substring`.
      " the subfields of the call or the expression first
      hoist_expr( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
      state-count = state-count + 1.
      IF source-kind = `function`.
        name = |fn{ state-count }|.
        call = `MustValueOf`.
      ELSE.
        name = |res{ state-count }|.
        call = `MustCaseValue`.
      ENDIF.
      entry-source = id.
      entry-name = name.
      INSERT entry INTO TABLE state-temporaries.
      line = expr( EXPORTING ir = ir id = source-expression CHANGING state = state ).
      line = |{ name }T, { name } := abap.{ call }({ line })|.
      APPEND line TO lines.
      line = |_, _ = { name }T, { name }|.
      APPEND line TO lines.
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
    base_name = subfield_base( EXPORTING ir = ir base = base CHANGING state = state ).
    function = subfield_function( ir = ir base = base ).
    has_length = `false`.
    IF source-sub_length <> 0.
      has_length = `true`.
    ENDIF.
    line = |abap.{ function }({ type_value }, { base_name }, { off }, { len }, { has_length })|.
    line = |{ name }T, { name } := { line }|.
    APPEND line TO lines.
    line = |_, _ = { name }T, { name }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD conversion.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA argument TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA entry TYPE ty_temporary.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA to TYPE string.
    DATA from TYPE string.
    DATA value TYPE string.
    DATA exact TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    " the subfields and conversions of the argument first
    hoist_expr( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
    type = go_type( source ).
    to = go_type_value( source ).
    IF source-value = `EXACT` OR source-value = `EXACT_CALCULATION`.
      exact = `Exact`.
    ENDIF.
    READ TABLE ir-expressions INTO row INDEX source-expression.
    IF row-kind = `operand` AND source-value <> `EXACT_CALCULATION`.
      from = type_value( EXPORTING ir = ir id = row-source CHANGING state = state ).
      value = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
      READ TABLE ir-sources INTO argument INDEX row-source.
      IF exact IS INITIAL AND argument-kind <> `substring` AND argument-kind <> `function` AND argument-kind <> `result`.
        line = go_cell( source = argument target = source value = value from = from to = to ).
      ENDIF.
      IF line IS NOT INITIAL.
        line = |abap.Must({ line })|.
      ELSE.
        line = |abap.MustConvert{ exact }[{ type }]({ from }, { value }, { to })|.
      ENDIF.
    ELSEIF exact IS INITIAL.
      line = calculated( EXPORTING ir = ir id = source-expression target = source CHANGING state = state ).
    ELSE.
      value = expr( EXPORTING ir = ir id = source-expression CHANGING state = state ).
      line = |abap.MustCalculate{ exact }[{ type }]({ value }, { to })|.
    ENDIF.
    state-count = state-count + 1.
    name = |cv{ state-count }|.
    entry-source = id.
    entry-name = name.
    INSERT entry INTO TABLE state-temporaries.
    line = |{ name } := { line }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD bit_expression.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA names TYPE ty_strings.
    DATA length TYPE string.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA index TYPE i.
    DATA line TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    hoist_calls( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
    " the subfields next, every one before any operand is read (bit-set( ) converts its argument)
    bit_subfields( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines ).
    bit_operands( EXPORTING ir = ir id = source-expression CHANGING state = state lines = lines names = names ).
    state-count = state-count + 1.
    length = |bn{ state-count }|.
    name = |bx{ state-count }|.
    line = concat_lines_of( table = names sep = `, ` ).
    line = |{ length } := abap.BitLength({ line })|.
    APPEND line TO lines.
    index = 0.
    value = bit_value( EXPORTING ir = ir id = source-expression names = names length = length
                       CHANGING index = index ).
    line = |{ name } := { value }|.
    APPEND line TO lines.
    entry-source = id.
    entry-name = name.
    INSERT entry INTO TABLE state-temporaries.
  ENDMETHOD.

  METHOD bit_subfields.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA source TYPE zabap2g_ir=>ty_source.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        IF source-kind = `substring`.
          hoist( EXPORTING ir = ir id = row-source CHANGING state = state lines = lines ).
        ENDIF.
      WHEN `bit`.
        bit_subfields( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
        bit_subfields( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines ).
      WHEN `bit_not`.
        bit_subfields( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines ).
    ENDCASE.
  ENDMETHOD.

  METHOD bit_operands.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA value TYPE string.
    DATA name TYPE string.
    DATA line TYPE string.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        value = operand_at( EXPORTING ir = ir id = row-source CHANGING state = state ).
        state-count = state-count + 1.
        name = |bo{ state-count }|.
        line = |{ name } := { value }|.
        APPEND line TO lines.
        APPEND name TO names.
      WHEN `bit`.
        bit_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines names = names ).
        bit_operands( EXPORTING ir = ir id = row-right CHANGING state = state lines = lines names = names ).
      WHEN `bit_not`.
        bit_operands( EXPORTING ir = ir id = row-left CHANGING state = state lines = lines names = names ).
    ENDCASE.
  ENDMETHOD.

  METHOD bit_value.
    DATA row TYPE zabap2g_ir=>ty_expression.
    DATA name TYPE string.
    DATA left TYPE string.
    DATA right TYPE string.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        index = index + 1.
        READ TABLE names INTO name INDEX index.
        go = |abap.BitPad({ name }, { length })|.
      WHEN `bit_not`.
        left = bit_value( EXPORTING ir = ir id = row-left names = names length = length CHANGING index = index ).
        go = |abap.BitNot({ left })|.
      WHEN `bit`.
        left = bit_value( EXPORTING ir = ir id = row-left names = names length = length CHANGING index = index ).
        right = bit_value( EXPORTING ir = ir id = row-right names = names length = length CHANGING index = index ).
        CASE row-op.
          WHEN `BIT-AND`.
            go = |abap.BitAnd({ left }, { right })|.
          WHEN `BIT-OR`.
            go = |abap.BitOr({ left }, { right })|.
          WHEN OTHERS.
            go = |abap.BitXor({ left }, { right })|.
        ENDCASE.
      WHEN OTHERS.
        internal_error( |bit expression of kind { row-kind }| ).
    ENDCASE.
  ENDMETHOD.

  METHOD temporary.
    DATA entry TYPE ty_temporary.

    READ TABLE state-temporaries INTO entry WITH TABLE KEY source = id.
    IF sy-subrc <> 0.
      internal_error( `subfield or function not computed before its use` ).
    ENDIF.
    name = entry-name.
  ENDMETHOD.

  METHOD assign.
    DATA target_source TYPE zabap2g_ir=>ty_source.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA structure TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA current TYPE string.
    DATA off TYPE string.
    DATA type_value TYPE string.

    READ TABLE ir-sources INTO target_source INDEX target.
    IF target_source-kind = `variable` OR target_source-kind = `component`.
      name = go_name( target_source ).
      go = |{ name } = { value }|.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO base INDEX target_source-base.
    IF target_source-kind = `structure_text`.
      go = text_into_structure( ir = ir structure = base text = value ).
      RETURN.
    ENDIF.
    current = subfield_base( EXPORTING ir = ir base = base CHANGING state = state ).
    type_value = go_type_value( base ).
    off = `0`.
    IF target_source-offset <> 0.
      off = to_i( EXPORTING ir = ir id = target_source-offset CHANGING state = state ).
    ENDIF.
    current = |abap.Overwrite({ type_value }, { current }, { off }, { value })|.
    IF base-kind = `structure_text`.
      READ TABLE ir-sources INTO structure INDEX base-base.
      go = text_into_structure( ir = ir structure = structure text = current ).
      RETURN.
    ENDIF.
    name = go_name( base ).
    go = |{ name } = { current }|.
  ENDMETHOD.

  METHOD text_into_structure.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA name TYPE string.
    DATA part TYPE string.
    DATA parts TYPE string.
    DATA from TYPE i.
    DATA to TYPE i.

    name = go_name( structure ).
    IF is_char_structure( ir = ir structure = structure-structure ) = abap_true.
      " the characters of the c field cut at the lengths of the components, without a conversion
      part = structure_from_text( ir = ir target = structure text = text ).
      go = |{ name } = { part }|.
      RETURN.
    ENDIF.
    " the components of the first fragment only, the others as they are
    leaves = zabap2g_ir=>leaves( ir = ir structure = structure-structure ).
    LOOP AT leaves INTO leaf.
      IF leaf-fragment <> 1.
        EXIT.
      ENDIF.
      from = 2 * leaf-offset.
      to = leaf-offset + leaf-size.
      to = 2 * to.
      part = component_of( source = structure name = leaf-name ).
      parts = |{ parts }{ part } = t[{ from }:{ to }]; |.
    ENDLOOP.
    go = |func(t string) \{ { parts }\}({ text })|.
  ENDMETHOD.

  METHOD subfield_base.
    DATA structure TYPE zabap2g_ir=>ty_source.

    IF base-kind <> `structure_text`.
      go = operand( EXPORTING source = base CHANGING state = state ).
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO structure INDEX base-base.
    go = fragment_text( ir = ir source = structure ).
  ENDMETHOD.

  METHOD subfield_function.
    DATA structure TYPE zabap2g_ir=>ty_source.

    function = `Substring`.
    IF base-kind = `structure_text`.
      READ TABLE ir-sources INTO structure INDEX base-base.
      IF is_char_structure( ir = ir structure = structure-structure ) = abap_false.
        function = `FragmentSubstring`.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD is_char_structure.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.

    char = abap_true.
    leaves = zabap2g_ir=>leaves( ir = ir structure = structure ).
    LOOP AT leaves INTO leaf.
      IF leaf-class <> `char`.
        char = abap_false.
      ENDIF.
    ENDLOOP.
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
      WHEN `template`.
        internal_error( `a template where only a data object is emitted` ).
      WHEN `variable`.
        go = go_name( source ).
      WHEN `component` OR `group`.
        go = go_name( source ).
      WHEN `system_field`.
        go = go_name( source ).
      WHEN OTHERS.
        IF source-type = `i`.
          go = |int32({ source-value })|.
        ELSEIF source-type = `p`.
          text = go_text( EXPORTING text = source-value CHANGING state = state ).
          type_value = go_type_value( source ).
          go = |abap.Must(abap.ConvTextP({ text }, abap.TypeString, { type_value }))|.
        ELSE.
          go = go_text( EXPORTING text = source-value CHANGING state = state ).
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD go_cell.
    DATA family TYPE string.
    DATA kind TYPE string.
    DATA input TYPE string.

    input = value.
    CASE source-type.
      WHEN `c` OR `string`.
        family = `Text`.
      WHEN `n`.
        family = `N`.
      WHEN `d`.
        family = `D`.
      WHEN `t`.
        family = `T`.
      WHEN `x` OR `xstring`.
        family = `Bytes`.
      WHEN `i` OR `b` OR `s`.
        family = `Int`.
        input = |int64({ value })|.
      WHEN `int8`.
        family = `Int`.
      WHEN `p`.
        family = `P`.
      WHEN `f`.
        family = `F`.
      WHEN `decfloat16` OR `decfloat34`.
        family = `Decfloat`.
      WHEN `utclong`.
        family = `Utclong`.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    kind = kind_name( target-type ).
    IF kind IS INITIAL.
      RETURN.
    ENDIF.
    IF family = `Utclong` AND kind <> `Utclong` AND kind <> `C` AND kind <> `String`.
      RETURN.
    ENDIF.
    IF kind = `Utclong` AND family <> `Utclong` AND family <> `Text`.
      RETURN.
    ENDIF.
    go = |abap.Conv{ family }{ kind }({ input }, { from }, { to })|.
  ENDMETHOD.

  METHOD same_type.
    same = abap_false.
    IF a-type = b-type AND a-length = b-length AND a-decimals = b-decimals.
      same = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD is_object.
    DATA entry TYPE zabap2g_ir=>ty_reference.

    object = abap_false.
    READ TABLE ir-references INTO entry INDEX reference.
    IF sy-subrc = 0 AND entry-class <> 0.
      object = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD in_object.
    DATA position TYPE i.
    DATA next TYPE i.
    DATA base TYPE zabap2g_ir=>ty_source.

    object = abap_false.
    position = last_dereference( source-name ).
    IF position <= 0.
      RETURN.
    ENDIF.
    " the reference that is dereferenced last, among the sources this one is a part of
    next = source-base.
    WHILE next <> 0.
      READ TABLE ir-sources INTO base INDEX next.
      IF strlen( base-name ) = position.
        IF base-type = `dref`.
          object = is_object( ir = ir reference = base-table ).
        ENDIF.
        RETURN.
      ENDIF.
      next = base-base.
    ENDWHILE.
  ENDMETHOD.

  METHOD instance_tests.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA root TYPE zabap2g_ir=>ty_object_class.
    DATA entry TYPE zabap2g_ir=>ty_instance.
    DATA number TYPE i.
    DATA index TYPE i.
    DATA classes TYPE string.
    DATA name TYPE string.
    DATA line TYPE string.

    LOOP AT ir-object_classes INTO class.
      number = number + 1.
      IF class-tested = abap_false.
        CONTINUE.
      ENDIF.
      READ TABLE ir-object_classes INTO root INDEX class-root.
      name = substring_after( val = |={ class-key }| sub = `=` occ = -1 ).
      classes = ``.
      LOOP AT ir-instances INTO entry WHERE class = number.
        IF classes IS NOT INITIAL.
          classes = classes && `, `.
        ENDIF.
        classes = |{ classes }{ entry-member }|.
      ENDLOOP.
      line = ``.
      APPEND line TO lines.
      line = |// is{ number } tells whether object is one of { name }; initial is the answer without an object.|.
      APPEND line TO lines.
      line = |func is{ number }(object *s{ root-structure }, initial bool) bool \{|.
      APPEND line TO lines.
      line = |\tif object == nil \{|.
      APPEND line TO lines.
      line = |\t\treturn initial|.
      APPEND line TO lines.
      line = |\t\}|.
      APPEND line TO lines.
      IF classes IS NOT INITIAL.
        line = |\tswitch object.class \{|.
        APPEND line TO lines.
        line = |\tcase { classes }:|.
        APPEND line TO lines.
        line = |\t\treturn true|.
        APPEND line TO lines.
        line = |\t\}|.
        APPEND line TO lines.
      ENDIF.
      line = |\treturn false|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
      IF class-cast = abap_false.
        CONTINUE.
      ENDIF.
      READ TABLE ir-object_names INTO name INDEX number.
      line = ``.
      APPEND line TO lines.
      line = |// castO{ number } is the reference to an object of { substring_after( val = |={ class-key }| sub = `=` occ = -1 ) }, or initial.|.
      APPEND line TO lines.
      line = |func castO{ number }(r abap.ObjectOf[s{ root-structure }]) abap.ObjectOf[s{ root-structure }] \{|.
      APPEND line TO lines.
      line = |\tif !is{ number }(r.P, true) \{|.
      APPEND line TO lines.
      line = |\t\tpanic(abap.MoveCastError(objectNames[r.P.class-1], objectNames[{ number }-1]))|.
      APPEND line TO lines.
      line = |\t\}|.
      APPEND line TO lines.
      line = |\treturn r|.
      APPEND line TO lines.
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
    IF ir-object_names IS INITIAL.
      RETURN.
    ENDIF.
    line = ``.
    APPEND line TO lines.
    line = `// objectNames are the absolute type names of the classes, by their numbers.`.
    APPEND line TO lines.
    line = `var objectNames = [...]string{`.
    APPEND line TO lines.
    LOOP AT ir-object_names INTO name.
      index = index + 1.
      line = |\t"{ replace( val = name sub = `\` with = `\\` occ = 0 ) }",|.
      APPEND line TO lines.
    ENDLOOP.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD compute_ahead.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA entry TYPE ty_temporary.
    DATA before TYPE ty_strings.
    DATA line TYPE string.

    READ TABLE ir-sources INTO source INDEX id.
    entry-source = id.
    IF source-late = abap_true.
      block( EXPORTING ir = ir list = source-target CHANGING state = state lines = before ).
      add_lines( EXPORTING more = before prefix = `` CHANGING lines = lines ).
      entry-name = operand_at( EXPORTING ir = ir id = source-base CHANGING state = state ).
      INSERT entry INTO TABLE state-temporaries.
      RETURN.
    ENDIF.
    line = operand_at( EXPORTING ir = ir id = id CHANGING state = state ).
    state-count = state-count + 1.
    entry-name = |fc{ state-count }|.
    INSERT entry INTO TABLE state-temporaries.
    line = |{ entry-name } := { line }|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD new_objects.
    DATA root TYPE zabap2g_ir=>ty_object_class.
    DATA class TYPE zabap2g_ir=>ty_object_class.
    DATA number TYPE i.
    DATA procedure TYPE i.
    DATA line TYPE string.
    DATA body TYPE ty_strings.

    LOOP AT ir-object_classes INTO class.
      number = number + 1.
      IF class-created = abap_false.
        CONTINUE.
      ENDIF.
      line = ``.
      APPEND line TO lines.
      line = |// newO{ number } is a new object of { substring_after( val = |={ class-key }| sub = `=` occ = -1 ) }.|.
      APPEND line TO lines.
      line = |func newO{ number }(session *program) r{ class-reference } \{|.
      APPEND line TO lines.
      CLEAR body.
      IF class-constructor <> 0.
        line = |if !session.constructed{ class-constructor } \{|.
        APPEND line TO body.
        line = |\tconstructClass{ class-constructor }(session)|.
        APPEND line TO body.
        line = `}`.
        APPEND line TO body.
      ENDIF.
      IF class-super = 0.
        line = |v__me := r{ class-reference }\{P: new(s{ class-structure })\}|.
        APPEND line TO body.
        line = |*v__me.P = initS{ class-structure }()|.
        APPEND line TO body.
      ELSE.
        " a reference to any class of a tree points at the attributes of its root, which the object begins with
        READ TABLE ir-object_classes INTO root INDEX class-root.
        line = |object := new(s{ class-structure })|.
        APPEND line TO body.
        line = |*object = initS{ class-structure }()|.
        APPEND line TO body.
        line = |v__me := r{ class-reference }\{P: abap.ObjectAs[s{ root-structure }](object)\}|.
        APPEND line TO body.
      ENDIF.
      IF is_numbered( ir = ir structure = class-structure ) = abap_true.
        line = |v__me.P.class = { number }|.
        APPEND line TO body.
      ENDIF.
      " behind the methods in the count of the procedures
      procedure = lines( ir-methods ) + number.
      class_pointers( EXPORTING ir = ir procedure = procedure CHANGING lines = body ).
      IF class-body <> 0.
        declarations( EXPORTING ir = ir list = class-body CHANGING state = state lines = body ).
      ENDIF.
      line = `session.Sy.Subrc = 0`.
      APPEND line TO body.
      line = `return v__me`.
      APPEND line TO body.
      add_lines( EXPORTING more = body prefix = |\t| CHANGING lines = lines ).
      line = `}`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD pointee.
    DATA entry TYPE zabap2g_ir=>ty_reference.

    READ TABLE ir-references INTO entry INDEX reference.
    source-kind = `variable`.
    source-type = entry-type.
    source-length = entry-length.
    source-decimals = entry-decimals.
    source-structure = entry-structure.
    source-table = entry-table.
  ENDMETHOD.

  METHOD target_line.
    DATA owner TYPE string.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA written TYPE zabap2g_ir=>ty_source.
    DATA symbol TYPE zabap2g_ir=>ty_source.
    DATA row TYPE zabap2g_ir=>ty_source.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA entry TYPE zabap2g_ir=>ty_list.
    DATA search TYPE zabap2g_ir=>ty_statement.
    DATA next TYPE i.
    DATA found TYPE abap_bool.
    DATA lock TYPE string VALUE `nil`.
    DATA symbol_id TYPE i.
    DATA temporary TYPE ty_temporary.
    DATA known TYPE abap_bool.
    DATA place TYPE string.
    DATA name TYPE string.
    DATA go TYPE string.
    DATA line TYPE string.

    " from the target to the field symbol of the row: the subfield, what is written, the components up to the row
    next = id.
    found = abap_false.
    WHILE next <> 0 AND found = abap_false.
      READ TABLE ir-sources INTO source INDEX next.
      IF source-write = abap_true.
        written = source.
      ENDIF.
      IF source-kind = `variable` AND find( val = source-name sub = `<%line` ) = 0
          AND find( val = source-name sub = `->*` ) < 0.
        found = abap_true.
        symbol = source.
        symbol_id = next.
      ENDIF.
      next = source-base.
    ENDWHILE.
    IF found = abap_false.
      RETURN.
    ENDIF.
    " once for the statement: line_value has it in front of both of its lists
    known = abap_false.
    READ TABLE state-temporaries INTO temporary WITH TABLE KEY source = symbol_id.
    IF sy-subrc = 0.
      IF temporary-unchecked = abap_false OR unchecked = abap_true.
        RETURN.
      ENDIF.
      known = abap_true.
    ELSE.
      temporary-source = symbol_id.
      temporary-name = symbol_name( symbol ).
      temporary-unchecked = unchecked.
      INSERT temporary INTO TABLE state-temporaries.
    ENDIF.
    READ TABLE ir-sources INTO row INDEX symbol-base.
    READ TABLE ir-sources INTO table_source INDEX row-base.
    READ TABLE ir-tables INTO table INDEX table_source-table.
    name = symbol_name( symbol ).
    go = line_name( row-name ).
    place = operand_at( EXPORTING ir = ir id = row-base CHANGING state = state ).
    lock = lock_name( ir = ir table = table_source-table ).
    lock = row_lock( ir = ir table = row-base lock = lock ).
    go = |{ go }()|.
    " the row that line_value has found
    READ TABLE ir-lists INTO entry INDEX row-target.
    READ TABLE ir-statements INTO search INDEX entry-last.
    IF find( val = search-options sub = ` optional` ) >= 0.
      go = found_name( row-name ).
    ENDIF.
    IF known = abap_false.
      line = |{ name } := abap.RefFound({ place }, { go }, { lock })|.
      owner = row_owner( ir = ir table = row-base ).
      IF owner IS NOT INITIAL.
        line = |{ line }.Of({ owner })|.
      ENDIF.
      APPEND line TO lines.
    ENDIF.
    IF unchecked = abap_true.
      line = |_ = { name }|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    " the key of a sorted or hashed table and the initial reference end the program before the source is evaluated
    IF written-name IS NOT INITIAL AND ( lock <> `nil` OR find( val = written-name sub = `->*` ) > 0 ).
      go = go_name( written ).
      IF written-kind = `group`.
        line = |_ = { go }|.
      ELSE.
        line = |_ = &{ go }|.
      ENDIF.
      APPEND line TO lines.
    ENDIF.
  ENDMETHOD.

  METHOD result_lines.
    DATA owner TYPE string.
    DATA work TYPE zabap2g_ir=>ty_source.
    DATA table TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA value TYPE string.
    DATA type TYPE string.
    DATA line TYPE string.

    READ TABLE ir-sources INTO work INDEX pointer.
    name = pointer_name( work ).
    READ TABLE ir-sources INTO table INDEX statement-variable.
    " the statement has written the table, so only the lock of its type is left
    value = lock_name( ir = ir table = table-table ).
    owner = row_owner( ir = ir table = statement-variable ).
    value = row_reference( ir = ir table = statement-variable place = go target = pointer fn = fn at = at lock = value
                           owner = owner ).
    IF done IS INITIAL.
      line = |{ name } = { value }|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    line = |if { done } \{|.
    APPEND line TO lines.
    line = |\t{ name } = { value }|.
    APPEND line TO lines.
    IF find( val = statement-options sub = ` unassign` ) >= 0.
      line = `} else {`.
      APPEND line TO lines.
      type = go_type( work ).
      line = |\t{ name } = abap.RefOf[{ type }]\{\}|.
      APPEND line TO lines.
    ENDIF.
    line = `}`.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD row_reference.
    DATA table_source TYPE zabap2g_ir=>ty_source.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA row_type TYPE zabap2g_ir=>ty_source.
    DATA symbol TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA symbol_type TYPE string.

    READ TABLE ir-sources INTO table_source INDEX table.
    READ TABLE ir-tables INTO table_type INDEX table_source-table.
    READ TABLE ir-sources INTO symbol INDEX target.
    go = |abap.{ fn }({ place }, { at }, { lock })|.
    IF owner IS NOT INITIAL.
      go = |{ go }.Of({ owner })|.
    ENDIF.
    row_type-type = table_type-row_type.
    row_type-length = table_type-row_length.
    row_type-decimals = table_type-row_decimals.
    row_type-structure = table_type-row_structure.
    row_type-table = table_type-row_table.
    type = go_type( row_type ).
    symbol = pointer_target( ir = ir target = symbol ).
    symbol_type = go_type( symbol ).
    " a structure of another type declared the same way
    IF type <> symbol_type.
      go = |abap.Retype[{ symbol_type }]({ go })|.
    ENDIF.
  ENDMETHOD.

  METHOD row_owner.
    DATA source TYPE zabap2g_ir=>ty_source.

    go = ``.
    READ TABLE ir-sources INTO source INDEX table.
    IF source-framed = abap_true.
      go = table_owner( ir = ir table = table ).
    ENDIF.
  ENDMETHOD.

  METHOD table_owner.
    DATA source TYPE zabap2g_ir=>ty_source.

    go = ``.
    READ TABLE ir-sources INTO source INDEX table.
    " in a row that a table expression reads: that of its table
    IF find( val = source-name sub = `%line` ) = 0 OR find( val = source-name sub = `%hit` ) = 0.
      WHILE source-base <> 0 AND ( find( val = source-name sub = `-` ) >= 0 OR find( val = source-name sub = `%hit` ) = 0 ).
        READ TABLE ir-sources INTO source INDEX source-base.
      ENDWHILE.
      IF source-base <> 0.
        go = table_owner( ir = ir table = source-base ).
      ENDIF.
      RETURN.
    ENDIF.
    IF in_object( ir = ir source = source ) = abap_true OR find( val = source-name sub = `->*=` ) >= 0.
      RETURN.
    ENDIF.
    IF last_dereference( source-name ) > 0 OR find( val = source-name sub = `<` ) = 0.
      go = |{ symbol_name( source ) }.Row|.
    ELSEIF source-checked = abap_true.
      go = |{ checked_name( source ) }.Row|.
    ELSEIF source-constant = abap_false AND find( val = source-name sub = `.` ) < 0.
      go = `frame`.
    ENDIF.
  ENDMETHOD.

  METHOD group_owner.
    DATA grouping TYPE zabap2g_ir=>ty_grouping.
    DATA index TYPE i.

    index = number.
    READ TABLE ir-groupings INTO grouping INDEX index.
    WHILE grouping-outer <> 0.
      index = grouping-outer.
      READ TABLE ir-groupings INTO grouping INDEX index.
    ENDWHILE.
    go = row_owner( ir = ir table = grouping-table ).
    IF find( val = go sub = `.Row` ) >= 0.
      go = |g{ index }Owner|.
    ENDIF.
  ENDMETHOD.

  METHOD row_lock.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA symbol TYPE string.
    DATA path TYPE string.
    DATA position TYPE i.

    go = lock.
    READ TABLE ir-sources INTO source INDEX table.
    IF source-locked = abap_true.
      go = `abap.Constant`.
      RETURN.
    ENDIF.
    " in a row that a table expression reads: the lock of a row of that table
    IF find( val = source-name sub = `%line` ) = 0 OR find( val = source-name sub = `%hit` ) = 0.
      WHILE find( val = source-name sub = `-` ) >= 0.
        READ TABLE ir-sources INTO source INDEX source-base.
      ENDWHILE.
      IF source-base <> 0.
        go = row_lock( ir = ir table = source-base lock = lock ).
      ENDIF.
      RETURN.
    ENDIF.
    position = last_dereference( source-name ).
    IF ( find( val = source-name sub = `<` ) <> 0 AND position < 0 ) OR in_object( ir = ir source = source ) = abap_true
        OR find( val = source-name sub = `->*=` ) >= 0.
      RETURN.
    ENDIF.
    symbol = symbol_name( source ).
    IF position > 0.
      position = position + 3.
    ELSE.
      position = find( val = source-name sub = `-` ).
    ENDIF.
    IF position >= 0 AND position < strlen( source-name ).
      position = position + 1.
      path = source-name+position.
    ENDIF.
    go = |{ symbol }.RowLock("{ path }", { lock })|.
  ENDMETHOD.

  METHOD lock_name.
    DATA number TYPE i.
    DATA table_type TYPE zabap2g_ir=>ty_table.

    go = `nil`.
    number = table.
    READ TABLE ir-tables INTO table_type INDEX number.
    IF table_type-base <> 0.
      number = table_type-base.
      READ TABLE ir-tables INTO table_type INDEX number.
    ENDIF.
    IF table_type-kind <> `standard` OR table_type-secondary IS NOT INITIAL.
      go = |lockT{ number }|.
    ENDIF.
  ENDMETHOD.

  METHOD lock_keys.
    DATA names TYPE ty_strings.
    DATA name TYPE string.

    SPLIT keys AT ` ` INTO TABLE names.
    LOOP AT names INTO name.
      IF go IS NOT INITIAL.
        go = go && `, `.
      ENDIF.
      IF name = `table_line`.
        go = go && `""`.
      ELSE.
        name = go_utf8( name ).
        go = go && name.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD changed_keys.
    DATA table_type TYPE zabap2g_ir=>ty_table.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA item TYPE string.
    DATA path TYPE string.
    DATA position TYPE i.
    DATA reached TYPE abap_bool.

    LOOP AT ir-tables INTO table_type.
      IF table_type-base <> table.
        CONTINUE.
      ENDIF.
      reached = abap_false.
      IF transported IS INITIAL.
        reached = abap_true.
      ENDIF.
      CLEAR keys.
      SPLIT table_type-keys AT ` ` INTO TABLE keys.
      LOOP AT transported INTO item.
        " a subfield has its offset and length behind the component
        path = item.
        position = find( val = path sub = ` ` ).
        IF position > 0.
          path = path+0(position).
        ENDIF.
        LOOP AT keys INTO key.
          IF path = key OR path = `table_line` OR key = `table_line` OR find( val = path sub = |{ key }-| ) = 0
              OR find( val = key sub = |{ path }-| ) = 0.
            reached = abap_true.
          ENDIF.
        ENDLOOP.
      ENDLOOP.
      IF reached = abap_true.
        go = |{ go }, { table_type-number }|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD has_secondary_keys.
    DATA table_type TYPE zabap2g_ir=>ty_table.

    found = abap_false.
    LOOP AT ir-tables INTO table_type.
      IF table_type-secondary IS NOT INITIAL.
        found = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD written_line.
    DATA place TYPE zabap2g_ir=>ty_source.
    DATA base TYPE i.
    DATA go TYPE string.
    DATA path TYPE string.
    DATA position TYPE i.
    DATA start TYPE i.
    DATA length TYPE i.
    DATA line TYPE string.

    IF has_secondary_keys( ir ) = abap_false.
      RETURN.
    ENDIF.
    READ TABLE ir-sources INTO place INDEX source.
    IF place-kind = `substring`.
      " a subfield: its component is written
      base = place-base.
      READ TABLE ir-sources INTO place INDEX base.
    ENDIF.
    IF place-kind = `group`.
      " any component of the row
      go = symbol_name( place ).
      line = |{ go }.Written("")|.
      APPEND line TO lines.
      RETURN.
    ENDIF.
    IF in_object( ir = ir source = place ) = abap_true.
      " an attribute is no part of a row
      RETURN.
    ENDIF.
    " (*fs.W("path")) or (*ref.DW("path")): the field symbol or the reference, and the path
    go = go_name( place ).
    start = 5.
    position = find( val = go sub = `.DW("` ).
    IF position < 0.
      start = 4.
      position = find( val = go sub = `.W("` ).
    ENDIF.
    start = position + start.
    path = go+start.
    length = find( val = path sub = `"` ).
    path = path+0(length).
    position = position - 2.
    go = go+2(position).
    line = |{ go }.Written("{ path }")|.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD symbol_name.
    DATA plain TYPE zabap2g_ir=>ty_source.
    DATA length TYPE i.

    plain-kind = `variable`.
    plain-name = source-name.
    length = last_dereference( plain-name ).
    IF length > 0.
      plain-name = plain-name+0(length).
      IF find( val = plain-name sub = `-` ) > 0.
        plain-kind = `component`.
      ENDIF.
      plain-reference = source-reference.
      plain-checked = source-checked.
      go = go_name( plain ).
      RETURN.
    ENDIF.
    length = find( val = plain-name sub = `-` ).
    IF length > 0.
      plain-name = plain-name+0(length).
    ENDIF.
    go = go_name( plain ).
    " (*fs_name.R()): the name between the parenthesis and the dot
    length = strlen( go ) - 7.
    go = go+2(length).
  ENDMETHOD.

  METHOD sets_reference.
    set = abap_false.
    IF target-type <> `dref`.
      RETURN.
    ENDIF.
    IF target-write = abap_true OR target-kind <> `variable` OR find( val = target-name sub = `<` ) <> 0
        OR find( val = target-name sub = `->*` ) > 0.
      set = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD pointer_name.
    IF sets_reference( target ) = abap_true.
      go = go_name( target ).
    ELSE.
      go = symbol_name( target ).
    ENDIF.
  ENDMETHOD.

  METHOD pointer_target.
    source = target.
    IF sets_reference( target ) = abap_true.
      source = pointee( ir = ir reference = target-table ).
    ENDIF.
  ENDMETHOD.

  METHOD last_dereference.
    DATA next TYPE i.

    offset = find( val = name sub = `->*` ).
    IF offset < 0.
      RETURN.
    ENDIF.
    next = find( val = name sub = `->*` off = offset + 3 ).
    WHILE next > 0.
      offset = next.
      next = find( val = name sub = `->*` off = offset + 3 ).
    ENDWHILE.
  ENDMETHOD.

  METHOD reference_to.
    DATA target TYPE zabap2g_ir=>ty_source.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA place TYPE string.
    DATA symbol TYPE string.
    DATA path TYPE string.
    DATA position TYPE i.
    DATA from TYPE string.
    DATA base TYPE string.
    DATA prefix TYPE string.
    DATA names TYPE string.
    DATA pairs TYPE ty_strings.
    DATA pair TYPE string.
    DATA own TYPE string.
    DATA viewed TYPE string.
    DATA at TYPE i.

    READ TABLE ir-sources INTO target INDEX variable.
    READ TABLE ir-sources INTO source INDEX value.
    target = pointer_target( ir = ir target = target ).
    type = go_type( target ).
    IF source-kind = `literal`.
      place = start( EXPORTING literal = source to = target CHANGING state = state ).
      go = |abap.Literal[{ type }]({ place })|.
      RETURN.
    ENDIF.
    IF source-kind = `call`.
      " a constant named behind an object reference, which is checked first: its value
      place = operand_at( EXPORTING ir = ir id = value CHANGING state = state ).
      go = |abap.Literal[{ type }]({ place })|.
      RETURN.
    ENDIF.
    place = go_name( source ).
    from = go_type( source ).
    IF ( source-type = `structure` OR source-type = `table` OR source-type = `dref` ) AND from <> type.
      " a structure of another type declared the same way
      place = |abap.Cast[{ type }](&{ place })|.
    ELSE.
      place = |&{ place }|.
    ENDIF.
    position = last_dereference( source-name ).
    IF source-framed = abap_true.
      place = |{ place }, Row: frame|.
    ELSEIF source-checked = abap_true AND position < 0.
      " a parameter: in the row, or of the call, that the actual parameter is of
      from = checked_name( source ).
      place = |{ place }, Row: { from }.Row|.
    ENDIF.
    IF source-locked = abap_true.
      go = |abap.RefOf[{ type }]\{P: { place }, Lock: abap.Constant\}|.
      RETURN.
    ENDIF.
    IF ( find( val = source-name sub = `<` ) <> 0 AND position < 0 ) OR in_object( ir = ir source = source ) = abap_true.
      go = |abap.RefOf[{ type }]\{P: { place }\}|.
      RETURN.
    ENDIF.
    symbol = symbol_name( source ).
    IF position > 0.
      position = position + 3.
    ELSE.
      position = find( val = source-name sub = `-` ).
    ENDIF.
    IF position < 0 OR position >= strlen( source-name ).
      go = |{ symbol }.Checked()|.
      IF find( val = source-name sub = `->*` ) > 0.
        go = |{ symbol }.Pointee()|.
      ENDIF.
      IF from <> type AND ( source-type = `structure` OR source-type = `table` OR source-type = `dref` ).
        go = |abap.Retype[{ type }]({ go })|.
      ENDIF.
      RETURN.
    ENDIF.
    position = position + 1.
    path = source-name+position.
    " a group: the lock of each key it spans goes with the name the key has in the group, as the group's components
    " are those of the structure it views under other names
    IF source-kind = `group`.
      base = group_pairs( EXPORTING source = source CHANGING pairs = pairs ).
      prefix = ``.
      IF strlen( base ) > position.
        prefix = base+position.
        prefix = prefix && `-`.
      ENDIF.
      names = ``.
      LOOP AT pairs INTO pair.
        at = find( val = pair sub = `:` ).
        own = pair+0(at).
        at = at + 1.
        viewed = pair+at.
        names = |{ names }, "{ own }", "{ prefix }{ viewed }"|.
      ENDLOOP.
      go = |abap.IntoGroup({ symbol }, { place }{ names })|.
      RETURN.
    ENDIF.
    go = |abap.Into({ symbol }, { place }, "{ path }")|.
  ENDMETHOD.

  METHOD go_name.
    DATA index TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.
    DATA position TYPE i.
    DATA base TYPE string.
    DATA field TYPE string.
    DATA fields TYPE ty_strings.
    DATA plain TYPE zabap2g_ir=>ty_source.
    DATA place TYPE string.

    " a group: the structure of its type that lies in place of the components it spans, which start in an 8-byte
    " slot of a structure in slots, in parentheses so that it is a single operand also in the head of an if
    IF source-kind = `group`.
      go = group_value( source ).
      RETURN.
    ENDIF.
    " dref->* and its components: the data object the reference points at, checked as read or as written at the
    " component written. The reference is what stands before the last ->*: a variable, a
    " component (s-d->*) or itself a dereference (d->*-d->*), only read
    position = last_dereference( source-name ).
    IF position > 0.
      plain-kind = `variable`.
      plain-name = source-name+0(position).
      IF find( val = plain-name sub = `-` ) > 0.
        plain-kind = `component`.
      ENDIF.
      plain-reference = source-reference.
      plain-checked = source-checked.
      base = go_name( plain ).
      position = position + 3.
      field = source-name+position.
      IF find( val = field sub = `=` ) = 0 AND find( val = field sub = `.interface` ) > 0.
        " a static attribute of an interface, of the class of the object
        SPLIT field+1 AT `-` INTO TABLE fields.
        LOOP AT fields INTO field.
          IF sy-tabix = 1.
            go = place_name( letter = `x` number = substring_after( val = field sub = `.interface` ) name = field ).
            go = |(*{ go }(session, { base }.D()))|.
            CONTINUE.
          ENDIF.
          go = |{ go }.{ go_field( field ) }|.
        ENDLOOP.
        RETURN.
      ENDIF.
      IF find( val = field sub = `=` ) = 0.
        " a static attribute named behind a reference: itself, after the check of the reference
        CLEAR plain.
        plain-kind = `variable`.
        plain-name = field+1.
        IF find( val = plain-name sub = `-` ) > 0.
          plain-kind = `component`.
        ENDIF.
        field = go_name( plain ).
        go = |(*abap.ByObject({ base }, &{ field }))|.
        RETURN.
      ENDIF.
      IF field IS NOT INITIAL.
        field = field+1.
      ENDIF.
      IF plain-name = `%me`.
        " never initial
        go = |{ base }.P|.
      ELSEIF source-write = abap_true.
        go = |(*{ base }.DW("{ field }"))|.
      ELSE.
        go = |(*{ base }.D())|.
      ENDIF.
      IF field IS NOT INITIAL.
        SPLIT field AT `-` INTO TABLE fields.
        LOOP AT fields INTO field.
          IF sy-tabix = 1 AND find( val = field sub = `%` ) > 0.
            " an attribute that a subclass declares: of the pointer, not of what it points at
            IF plain-name <> `%me`.
              go = |{ base }.D()|.
            ENDIF.
            go = object_field( pointer = go name = field ).
            CONTINUE.
          ENDIF.
          field = go_field( field ).
          go = |{ go }.{ field }|.
        ENDLOOP.
      ENDIF.
      RETURN.
    ENDIF.
    " a system field: a field of the session
    IF source-kind = `system_field`.
      IF source-name = `mandt`.
        " the system fields DESCRIBE FIELD describes by their type only
        internal_error( |the value of sy-{ source-name } is not compiled| ).
      ENDIF.
      go = |session.Sy.{ to_upper( source-name+0(1) ) }{ source-name+1 }|.
      RETURN.
    ENDIF.
    " the row of a table expression or VALUE, what its function returns, and the components of it; the row that
    " line_value has found
    IF find( val = source-name sub = `%line` ) = 0 OR find( val = source-name sub = `%value` ) = 0
        OR find( val = source-name sub = `%hit` ) = 0.
      go = line_name( source-name ).
      IF find( val = source-name sub = `%hit` ) = 0.
        go = |(*{ go })|.
      ELSE.
        go = |(*{ go }())|.
      ENDIF.
      position = find( val = source-name sub = `-` ).
      IF position > 0.
        position = position + 1.
        field = source-name+position.
        SPLIT field AT `-` INTO TABLE fields.
        LOOP AT fields INTO field.
          field = go_field( field ).
          go = |{ go }.{ field }|.
        ENDLOOP.
      ENDIF.
      RETURN.
    ENDIF.
    go = `v_`.
    length = strlen( source-name ).
    " an enumerated constant or structure, a variable of the package
    IF find( val = source-name sub = `%enum` ) = 0.
      go = ``.
      index = 1.
    ENDIF.
    " a component: the field of its structure, named before the -
    IF source-kind = `component`.
      length = find( val = source-name sub = `-` ).
      position = length + 1.
      field = source-name+position.
    ENDIF.
    " a variable that the session holds
    place = holder( source-name ).
    IF place IS NOT INITIAL.
      length = find( val = source-name sub = `.` ).
    ENDIF.
    WHILE index < length.
      char = source-name+index(1).
      IF char = `~`.
        char = `I`.
      ELSEIF ( char < `a` OR char > `z` ) AND ( char < `0` OR char > `9` ) AND char <> `_`.
        char = `_`.
      ENDIF.
      go = go && char.
      index = index + 1.
    ENDWHILE.
    " a field symbol: the place it points at, checked as read or as written at the component written
    IF find( val = source-name sub = `<` ) = 0.
      go = |{ place }fs{ go+2 }|.
      IF source-write = abap_true.
        go = |(*{ go }.W("{ field }"))|.
      ELSE.
        go = |(*{ go }.R())|.
      ENDIF.
    ELSE.
      go = place && go.
    ENDIF.
    " a parameter passed by reference is a pointer to the actual parameter
    IF source-checked = abap_true AND find( val = source-name sub = `%in_` ) = 0.
      " a value passed back
      go = |(*{ go }.D())|.
    ELSEIF source-checked = abap_true.
      go = |(*{ go }.R())|.
    ELSEIF source-reference = abap_true.
      go = |(*{ go })|.
    ENDIF.
    " a component of a nested structure: a field of each structure on its path, a-s-b as v_a.F_s.F_b
    IF source-kind = `component`.
      SPLIT field AT `-` INTO TABLE fields.
      LOOP AT fields INTO field.
        field = go_field( field ).
        go = |{ go }.{ field }|.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD enum_variables.
    DATA enum TYPE zabap2g_ir=>ty_enum.
    DATA constant TYPE zabap2g_ir=>ty_enum_constant.
    DATA structure TYPE zabap2g_ir=>ty_enum_structure.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA base TYPE zabap2g_ir=>ty_source.
    DATA value TYPE zabap2g_ir=>ty_source.
    DATA name TYPE string.
    DATA names TYPE string.
    DATA values TYPE string.
    DATA number TYPE i.
    DATA go TYPE string.
    DATA line TYPE string.

    LOOP AT ir-enums INTO enum.
      CLEAR base.
      base-type = zabap2g_dump=>base_kind( enum-type ).
      base-length = enum-length.
      base-decimals = enum-decimals.
      name = enum_name( enum-type ).
      CLEAR names.
      CLEAR values.
      number = 0.
      line = ``.
      APPEND line TO lines.
      LOOP AT ir-enum_constants INTO constant.
        IF constant-type <> enum-type.
          CONTINUE.
        ENDIF.
        number = number + 1.
        IF constant-value = 0.
          go = go_initial( base ).
        ELSE.
          READ TABLE ir-sources INTO value INDEX constant-value.
          go = start( EXPORTING literal = value to = base CHANGING state = state ).
        ENDIF.
        line = |var { name }_{ number } { go_type( base ) } = { go }|.
        APPEND line TO lines.
        IF names IS NOT INITIAL.
          names = names && ` `.
        ENDIF.
        names = names && constant-name.
        values = |{ values }, { name }_{ number }|.
      ENDLOOP.
      go = go_utf8( names ).
      line = |var { name } = abap.EnumType({ go_type_value( base ) }, { go }{ values })|.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT ir-enum_structures INTO structure.
      name = enum_name( structure-type ).
      line = ``.
      APPEND line TO lines.
      line = |var enums{ substring( val = name off = 4 ) } = func() (v s{ structure-structure }) \{|.
      APPEND line TO lines.
      number = 0.
      LOOP AT ir-components INTO component.
        IF component-structure = structure-structure.
          number = number + 1.
          line = |\tv.{ go_field( component-name ) } = { name }_{ number }|.
          APPEND line TO lines.
        ENDIF.
      ENDLOOP.
      line = |\treturn|.
      APPEND line TO lines.
      line = `}()`.
      APPEND line TO lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD enum_name.
    DATA colon TYPE i.

    colon = find( val = type sub = `:` ).
    IF colon > 0.
      name = substring( val = type len = colon ).
    ENDIF.
  ENDMETHOD.

  METHOD go_type.
    DATA base TYPE zabap2g_ir=>ty_source.

    IF enum_name( source-type ) IS NOT INITIAL.
      base-type = zabap2g_dump=>base_kind( source-type ).
      go = go_type( base ).
      RETURN.
    ENDIF.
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
      WHEN `structure`.
        go = |s{ source-structure }|.
      WHEN `table`.
        go = |*t{ source-table }|.
      WHEN `ref`.
        go = |*o{ source-class }|.
      WHEN `dref`.
        go = |r{ source-table }|.
      WHEN OTHERS.
        internal_error( |type { source-type } has no Go type| ).
    ENDCASE.
  ENDMETHOD.

  METHOD row_length.
    DATA size TYPE i.
    DATA align TYPE i.

    CASE table-row_type.
      WHEN `structure`.
        zabap2g_ir=>layout( EXPORTING ir = ir structure = table-row_structure CHANGING size = size align = align ).
        go = |{ size }|.
      WHEN `table` OR `ref`.
        go = `8`.
      WHEN OTHERS.
        go = |abap.MustFieldLength({ go_type_value( row ) }, false)|.
    ENDCASE.
  ENDMETHOD.

  METHOD go_type_value.
    go = enum_name( source-type ).
    IF go IS NOT INITIAL.
      RETURN.
    ENDIF.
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
      WHEN `structure`.
        go = |struct{ source-structure }|.
      WHEN `table`.
        go = |table{ source-table }|.
      WHEN `dref`.
        go = |ref{ source-table }|.
      WHEN OTHERS.
        internal_error( |type { source-type } has no abap.Type| ).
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

  METHOD structure_variables.
    DATA number TYPE i.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA components TYPE string.
    DATA name TYPE string.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA line TYPE string.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA unique TYPE string.
    DATA count TYPE i.
    DATA types TYPE ty_strings.
    DATA zero TYPE ty_strings.
    DATA init TYPE ty_strings.
    DATA copy TYPE ty_strings.
    DATA move TYPE ty_strings.
    DATA clear TYPE ty_strings.
    DATA free TYPE ty_strings.
    DATA ends TYPE abap_bool.
    DATA tables TYPE abap_bool.
    DATA span_groups TYPE ty_strings.
    DATA span_includes TYPE ty_strings.
    DATA span TYPE string.
    DATA separator TYPE string.
    DATA slotted TYPE abap_bool.
    DATA slotted_number TYPE i.
    DATA reference TYPE zabap2g_ir=>ty_reference.
    DATA class TYPE zabap2g_ir=>ty_object_class.

    IF ir-structures = 0 AND lines( ir-tables ) = 0 AND lines( ir-references ) = 0.
      RETURN.
    ENDIF.
    line = `var (`.
    APPEND line TO lines.
    WHILE number < ir-structures.
      number = number + 1.
      components = ``.
      line = ``.
      APPEND line TO types.
      line = |type s{ number } struct \{|.
      APPEND line TO types.
      IF is_numbered( ir = ir structure = number ) = abap_true.
        line = |\tclass int32|.
        APPEND line TO types.
      ENDIF.
      IF is_handled( ir = ir structure = number ) = abap_true.
        line = |\thandlers *abap.ObjectHandlers|.
        APPEND line TO types.
      ENDIF.
      slotted = abap_false.
      LOOP AT ir-slotted INTO slotted_number.
        IF slotted_number = number.
          slotted = abap_true.
        ENDIF.
      ENDLOOP.
      line = |\tzeroS{ number } = s{ number }\{|.
      APPEND line TO zero.
      line = ``.
      APPEND line TO init.
      line = |func initS{ number }() s{ number } \{|.
      APPEND line TO init.
      line = |\tv := zeroS{ number }|.
      APPEND line TO init.
      line = ``.
      APPEND line TO copy.
      line = |func copyS{ number }(v s{ number }) s{ number } \{|.
      APPEND line TO copy.
      tables = zabap2g_ir=>has_tables( ir = ir structure = number ).
      IF tables = abap_true.
        line = ``.
        APPEND line TO move.
        line = |func moveS{ number }(dst *s{ number }, src s{ number }) \{|.
        APPEND line TO move.
      ENDIF.
      line = ``.
      APPEND line TO clear.
      line = |func clearS{ number }(v *s{ number }) \{|.
      APPEND line TO clear.
      line = |\tw := zeroS{ number }|.
      APPEND line TO clear.
      ends = zabap2g_ir=>ends_rows( ir = ir type = `structure` table = 0 structure = number ).
      IF ends = abap_true.
        line = ``.
        APPEND line TO free.
        line = |func freeS{ number }(v *s{ number }) \{|.
        APPEND line TO free.
      ENDIF.
      LOOP AT ir-components INTO component.
        IF component-structure = number.
          CLEAR source.
          source-type = component-type.
          source-length = component-length.
          source-decimals = component-decimals.
          source-table = component-table.
          source-structure = component-nested.
          name = go_utf8( component-name ).
          type_value = go_type_value( source ).
          IF components IS NOT INITIAL.
            components = components && `, `.
          ENDIF.
          components = |{ components }abap.Component\{Name: { name }, Type: { type_value }\}|.
          name = go_field( component-name ).
          type = go_type( source ).
          " in 8-byte slots each field starts at a multiple of 8 bytes, so that the fields a group spans lie as
          " those of a structure of its type, and a structure of a compatible type lies the same
          IF slotted = abap_true.
            line = |\t_ [0]int64|.
            APPEND line TO types.
          ENDIF.
          line = |\t{ name } { type }|.
          APPEND line TO types.
          " a table component gets a new table of its own in every initial value and every copy
          IF ends = abap_true AND zabap2g_ir=>ends_rows( ir = ir type = component-type table = component-table
                                                         structure = component-nested ) = abap_true.
            line = |\tfreeS{ component-nested }(&v.{ name })|.
            IF component-type = `table`.
              line = |\tv.{ name }.EndRows()|.
            ENDIF.
            APPEND line TO free.
          ENDIF.
          IF component-type = `table`.
            line = |\tv.{ name } = newT{ component-table }()|.
            APPEND line TO init.
            line = |\tv.{ name } = copyT{ component-table }(v.{ name })|.
            APPEND line TO copy.
            line = table_function( ir = ir table = component-table name = `Move` ).
            line = |\t{ line }(dst.{ name }, src.{ name })|.
            APPEND line TO move.
            line = |\tsrc.{ name } = dst.{ name }|.
            APPEND line TO move.
            line = |\tv.{ name }.Clear()|.
            APPEND line TO clear.
            line = |\tw.{ name } = v.{ name }|.
            APPEND line TO clear.
          ELSEIF component-type = `structure`.
            " a nested structure: its initial value, and where it holds tables, its tables as those of a table
            " component
            line = |\t\t{ name }: zeroS{ component-nested },|.
            APPEND line TO zero.
            IF zabap2g_ir=>has_tables( ir = ir structure = component-nested ) = abap_true.
              line = |\tv.{ name } = initS{ component-nested }()|.
              APPEND line TO init.
              line = |\tv.{ name } = copyS{ component-nested }(v.{ name })|.
              APPEND line TO copy.
              line = |\tmoveS{ component-nested }(&dst.{ name }, src.{ name })|.
              APPEND line TO move.
              line = |\tsrc.{ name } = dst.{ name }|.
              APPEND line TO move.
              line = |\tclearS{ component-nested }(&v.{ name })|.
              APPEND line TO clear.
              line = |\tw.{ name } = v.{ name }|.
              APPEND line TO clear.
            ENDIF.
          ELSE.
            type_value = go_initial( source ).
            line = |\t\t{ name }: { type_value },|.
            APPEND line TO zero.
          ENDIF.
        ENDIF.
      ENDLOOP.
      CLEAR span_groups.
      CLEAR span_includes.
      span_literals( EXPORTING ir = ir structure = number shift = 0
                     CHANGING groups = span_groups includes = span_includes ).
      IF span_groups IS INITIAL AND span_includes IS INITIAL.
        line = |\tstruct{ number } = abap.Structure({ components })|.
      ELSE.
        line = |\tstruct{ number } = abap.Type\{Kind: abap.KindStruct, Struct: &abap.StructType\{|
            && |Components: []abap.Component\{{ components }\}|.
        IF span_groups IS NOT INITIAL.
          line = |{ line }, Groups: []abap.Group\{|.
          separator = ``.
          LOOP AT span_groups INTO span.
            line = |{ line }{ separator }{ span }|.
            separator = `, `.
          ENDLOOP.
          line = |{ line }\}|.
        ENDIF.
        IF span_includes IS NOT INITIAL.
          line = |{ line }, Includes: []abap.Group\{|.
          separator = ``.
          LOOP AT span_includes INTO span.
            line = |{ line }{ separator }{ span }|.
            separator = `, `.
          ENDLOOP.
          line = |{ line }\}|.
        ENDIF.
        line = |{ line }\}\}|.
      ENDIF.
      APPEND line TO lines.
      IF components IS INITIAL.
        " a class without attributes: Go gives objects without a size no places of their own
        line = |\t_ byte|.
        APPEND line TO types.
      ENDIF.
      line = `}`.
      APPEND line TO types.
      line = |\t\}|.
      APPEND line TO zero.
      line = |\treturn v|.
      APPEND line TO init.
      APPEND line TO copy.
      IF tables = abap_true.
        line = |\t*dst = src|.
        APPEND line TO move.
      ENDIF.
      line = |\t*v = w|.
      APPEND line TO clear.
      line = `}`.
      APPEND line TO init.
      APPEND line TO copy.
      IF tables = abap_true.
        APPEND line TO move.
      ENDIF.
      APPEND line TO clear.
      IF ends = abap_true.
        APPEND line TO free.
      ENDIF.
    ENDWHILE.
    " Go orders the initialization of these variables by their dependencies
    number = 0.
    LOOP AT ir-tables INTO table.
      number = number + 1.
      IF table-kind = `group_key`.
        " the type of a key of groups, no table
        CONTINUE.
      ENDIF.
      table_type_lines( EXPORTING ir = ir number = number CHANGING variables = lines types = types functions = copy ).
    ENDLOOP.
    " a data reference type: a pointer to its type
    number = 0.
    WHILE number < lines( ir-references ).
      number = number + 1.
      source = pointee( ir = ir reference = number ).
      type = go_type( source ).
      type_value = go_type_value( source ).
      line = ``.
      APPEND line TO types.
      IF is_object( ir = ir reference = number ) = abap_true.
        " an object reference: a pointer to the attributes. Its type does not describe them, as a class can refer to
        " itself
        READ TABLE ir-references INTO reference INDEX number.
        READ TABLE ir-object_classes INTO class INDEX reference-class.
        name = go_utf8( substring_after( val = |={ class-key }| sub = `=` occ = -1 ) ).
        " one type for all classes of a tree, so that a reference to a subclass is one to its superclass
        READ TABLE ir-object_classes INTO class INDEX class-root.
        type = |s{ class-structure }|.
        line = |type r{ number } = abap.ObjectOf[{ type }]|.
        APPEND line TO types.
        line = |\tref{ number } = abap.ObjectType({ name })|.
        APPEND line TO lines.
        CONTINUE.
      ENDIF.
      line = |type r{ number } = abap.RefOf[{ type }]|.
      APPEND line TO types.
      line = |\tref{ number } = abap.RefType({ type_value })|.
      APPEND line TO lines.
    ENDWHILE.
    LOOP AT zero INTO line.
      APPEND line TO lines.
    ENDLOOP.
    line = `)`.
    APPEND line TO lines.
    LOOP AT types INTO line.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT init INTO line.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT copy INTO line.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT move INTO line.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT clear INTO line.
      APPEND line TO lines.
    ENDLOOP.
    LOOP AT free INTO line.
      APPEND line TO lines.
    ENDLOOP.
    line = ``.
    APPEND line TO lines.
  ENDMETHOD.

  METHOD table_type_lines.
    DATA table TYPE zabap2g_ir=>ty_table.
    DATA by_key TYPE zabap2g_ir=>ty_table.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA type TYPE string.
    DATA type_value TYPE string.
    DATA form TYPE string.
    DATA copy_row TYPE string VALUE `nil`.
    DATA components TYPE string.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA key_number TYPE i.
    DATA secondary TYPE string.
    DATA locks TYPE string.
    DATA adding TYPE ty_strings.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA value TYPE string.
    DATA x TYPE string.
    DATA line TYPE string.

    READ TABLE ir-tables INTO table INDEX number.
    CLEAR source.
    source-type = table-row_type.
    source-length = table-row_length.
    source-decimals = table-row_decimals.
    source-structure = table-row_structure.
    source-table = table-row_table.
    type_value = go_type_value( source ).
    type = go_type( source ).
    " a row that holds tables is copied into a table, so that the table owns its tables
    IF table-row_type = `table`.
      copy_row = |copyT{ table-row_table }|.
    ELSEIF table-row_type = `structure`.
      IF zabap2g_ir=>has_tables( ir = ir structure = table-row_structure ) = abap_true.
        copy_row = |copyS{ table-row_structure }|.
      ENDIF.
    ENDIF.
    " the table by a secondary key: the order or the hash of the key alone
    leaves = key_leaves( ir = ir table = number ).
    IF table-base <> 0.
      key_functions( EXPORTING ir = ir number = number kind = table-kind type = type leaves = leaves
                     CHANGING types = types functions = functions ).
      RETURN.
    ENDIF.
    form = `TableOf`.
    IF table-slots = abap_true.
      form = `SlotTableOf`.
    ELSEIF table-paged = abap_true.
      form = `PagedTableOf`.
    ENDIF.
    line = ``.
    APPEND line TO types.
    line = |type t{ number } = abap.{ form }[{ type }]|.
    APPEND line TO types.
    components = ``.
    SPLIT table-keys AT ` ` INTO TABLE keys.
    LOOP AT keys INTO key.
      x = go_utf8( key ).
      components = |{ components }, { x }|.
    ENDLOOP.
    CASE table-kind.
      WHEN `sorted`.
        x = go_bool( table-unique ).
        value = |abap.SortedTable({ type_value }, { x }{ components })|.
      WHEN `hashed`.
        value = |abap.HashedTable({ type_value }{ components })|.
      WHEN OTHERS.
        IF components IS INITIAL.
          value = |abap.StandardTable({ type_value })|.
        ELSE.
          value = |abap.StandardTableKey({ type_value }{ components })|.
        ENDIF.
    ENDCASE.
    IF table-secondary IS NOT INITIAL.
      " the secondary keys in the order of their numbers
      LOOP AT ir-tables INTO by_key.
        key_number = key_number + 1.
        IF by_key-base <> number.
          CONTINUE.
        ENDIF.
        components = ``.
        CLEAR keys.
        SPLIT by_key-keys AT ` ` INTO TABLE keys.
        LOOP AT keys INTO key.
          x = go_utf8( key ).
          components = |{ components }, { x }|.
        ENDLOOP.
        x = go_bool( by_key-unique ).
        key = go_utf8( by_key-name ).
        line = `abap.AccessSorted`.
        IF by_key-kind = `hashed`.
          line = `abap.AccessHashed`.
        ENDIF.
        secondary = |{ secondary }, abap.SecondaryKey({ type_value }, { key }, { line }, { x }{ components })|.
        components = lock_keys( by_key-keys ).
        IF locks IS NOT INITIAL.
          locks = locks && `, `.
        ENDIF.
        locks = |{ locks }\{{ components }\}|.
        IF by_key-kind = `hashed`.
          line = |\tabap.AddHashedKey(t, hashT{ key_number })|.
        ELSE.
          line = |\tabap.AddSortedKey(t, keyT{ key_number }, { x })|.
        ENDIF.
        APPEND line TO adding.
      ENDLOOP.
      type_value = value.
      value = |abap.KeyedTable({ type_value }{ secondary })|.
    ENDIF.
    line = |\ttable{ number } = { value }|.
    APPEND line TO variables.
    " what a write through a field symbol into a row must not change, the primary key of a sorted or hashed table, and
    " the secondary keys it has to tell of it
    components = lock_keys( table-keys ).
    IF table-kind = `standard`.
      components = ``.
    ELSE.
      components = |Keys: []string\{{ components }\}|.
    ENDIF.
    IF table-secondary IS NOT INITIAL.
      IF components IS NOT INITIAL.
        components = components && `, `.
      ENDIF.
      components = |{ components }Secondary: [][]string\{{ locks }\}|.
    ELSEIF table-pointed = abap_false AND table-written = abap_false.
      components = ``.
    ENDIF.
    IF components IS NOT INITIAL.
      line = |\tlockT{ number } = &abap.Lock\{{ components }\}|.
      APPEND line TO variables.
    ENDIF.
    line = ``.
    APPEND line TO functions.
    line = |func newT{ number }() *t{ number } \{|.
    APPEND line TO functions.
    IF table-kind = `hashed`.
      value = |abap.NewHashedOf(hashT{ number }, { copy_row })|.
    ELSE.
      value = |abap.New{ form }[{ type }]({ copy_row })|.
    ENDIF.
    " a row that goes takes the rows of its tables with it
    IF zabap2g_ir=>ends_rows( ir = ir type = table-row_type table = table-row_table structure = table-row_structure )
        = abap_true.
      IF table-row_type = `table`.
        value = |{ value }.Holding(func(v *{ type }) \{ (*v).EndRows() \})|.
      ELSE.
        value = |{ value }.Holding(freeS{ table-row_structure })|.
      ENDIF.
    ENDIF.
    IF adding IS INITIAL.
      line = |\treturn { value }|.
      APPEND line TO functions.
    ELSE.
      line = |\tt := { value }|.
      APPEND line TO functions.
      LOOP AT adding INTO line.
        APPEND line TO functions.
      ENDLOOP.
      line = |\treturn t|.
      APPEND line TO functions.
    ENDIF.
    line = `}`.
    APPEND line TO functions.
    line = ``.
    APPEND line TO functions.
    line = |func copyT{ number }(t *t{ number }) *t{ number } \{|.
    APPEND line TO functions.
    line = |\treturn abap.Copy{ form }(t)|.
    APPEND line TO functions.
    line = `}`.
    APPEND line TO functions.
    key_functions( EXPORTING ir = ir number = number kind = table-kind type = type leaves = leaves
                   CHANGING types = types functions = functions ).
  ENDMETHOD.

  METHOD key_functions.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA count TYPE i.
    DATA position TYPE i.
    DATA x TYPE string.
    DATA field TYPE string.
    DATA fields TYPE string.
    DATA key_type TYPE string.
    DATA line TYPE string.

    count = lines( leaves ).
    IF kind = `sorted`.
      " the order of the key: its components one after the other
      line = ``.
      APPEND line TO functions.
      line = |func keyT{ number }(a, b *{ type }) int \{|.
      APPEND line TO functions.
      position = 0.
      LOOP AT leaves INTO leaf.
        position = position + 1.
        field = key_access( row = `a` path = leaf-name ).
        fields = key_access( row = `b` path = leaf-name ).
        x = order_of( ir = ir leaf = leaf a = field b = fields ).
        IF position = count.
          line = |\treturn { x }|.
          APPEND line TO functions.
        ELSE.
          line = |\tif r := { x }; r != 0 \{|.
          APPEND line TO functions.
          line = |\t\treturn r|.
          APPEND line TO functions.
          line = |\t\}|.
          APPEND line TO functions.
        ENDIF.
      ENDLOOP.
      IF count = 0.
        line = |\treturn 0|.
        APPEND line TO functions.
      ENDIF.
      line = `}`.
      APPEND line TO functions.
    ENDIF.
    IF kind = `hashed`.
      " the key of a row as a Go value that is equal exactly where the keys are: a decfloat by its value
      fields = ``.
      key_type = ``.
      position = 0.
      LOOP AT leaves INTO leaf.
        position = position + 1.
        key_part( EXPORTING ir = ir leaf = leaf row = `r` CHANGING field = field value = x ).
        IF count = 1.
          key_type = field.
          fields = x.
        ELSE.
          key_type = |{ key_type }\tK{ position } { field }\n|.
          IF fields IS NOT INITIAL.
            fields = fields && `, `.
          ENDIF.
          fields = |{ fields }K{ position }: { x }|.
        ENDIF.
      ENDLOOP.
      IF count > 1.
        line = ``.
        APPEND line TO types.
        line = |type hT{ number } struct \{\n{ key_type }\}|.
        APPEND line TO types.
        key_type = |hT{ number }|.
        fields = |hT{ number }\{{ fields }\}|.
      ENDIF.
      line = ``.
      APPEND line TO functions.
      line = |func hashT{ number }(r *{ type }) { key_type } \{|.
      APPEND line TO functions.
      line = |\treturn { fields }|.
      APPEND line TO functions.
      line = `}`.
      APPEND line TO functions.
    ENDIF.
  ENDMETHOD.

  METHOD key_leaves.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA keys TYPE ty_strings.
    DATA key TYPE string.
    DATA component TYPE zabap2g_ir=>ty_component.
    DATA inner TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.

    READ TABLE ir-tables INTO table_row INDEX table.
    SPLIT table_row-keys AT ` ` INTO TABLE keys.
    LOOP AT keys INTO key.
      component = zabap2g_ir=>key_component( ir = ir table = table path = key ).
      IF component-type = `structure`.
        inner = zabap2g_ir=>leaves( ir = ir structure = component-nested ).
        LOOP AT inner INTO leaf.
          IF key <> `table_line`.
            leaf-name = |{ key }-{ leaf-name }|.
          ENDIF.
          APPEND leaf TO leaves.
        ENDLOOP.
      ELSE.
        CLEAR leaf.
        leaf-name = key.
        leaf-type = component-type.
        leaf-length = component-length.
        leaf-decimals = component-decimals.
        leaf-table = component-table.
        APPEND leaf TO leaves.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD key_access.
    DATA pointer TYPE string.
    DATA names TYPE ty_strings.
    DATA name TYPE string.
    DATA field TYPE string.

    IF path = `table_line`.
      go = |(*{ row })|.
      RETURN.
    ENDIF.
    go = row.
    SPLIT path AT `-` INTO TABLE names.
    LOOP AT names INTO name.
      " table_line->*-attr and comp->*-attr: an attribute of the object that the reference points at
      IF name = `table_line`.
        go = |(*{ row })|.
        CONTINUE.
      ENDIF.
      IF name = `>*`.
        pointer = |{ go }.D()|.
        go = |(*{ pointer })|.
        CONTINUE.
      ENDIF.
      IF find( val = name sub = `%` ) > 0.
        go = object_field( pointer = pointer name = name ).
        CONTINUE.
      ENDIF.
      field = go_field( name ).
      go = |{ go }.{ field }|.
    ENDLOOP.
  ENDMETHOD.

  METHOD key_order.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA x TYPE string.
    DATA count TYPE i.
    DATA position TYPE i.

    leaves = key_leaves( ir = ir table = table ).
    count = lines( leaves ).
    IF count = 0.
      go = `nil`.
      RETURN.
    ENDIF.
    go = |func(a, b *{ type }) int \{ |.
    LOOP AT leaves INTO leaf.
      position = position + 1.
      a = key_access( row = `a` path = leaf-name ).
      b = key_access( row = `b` path = leaf-name ).
      x = order_of( ir = ir leaf = leaf a = a b = b ).
      IF position = count.
        go = |{ go }return { x } \}|.
      ELSE.
        go = |{ go }if r := { x }; r != 0 \{ return r \}; |.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD text_key_order.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA x TYPE string.
    DATA keys TYPE string.
    DATA compare TYPE string.
    DATA count TYPE i.
    DATA position TYPE i.
    DATA texts TYPE i.

    leaves = key_leaves( ir = ir table = table ).
    count = lines( leaves ).
    LOOP AT leaves INTO leaf.
      position = position + 1.
      IF ( leaf-type = `c` OR leaf-type = `string` ) AND find( val = leaf-name sub = `-` ) < 0.
        x = key_access( row = `k` path = leaf-name ).
        IF texts > 0.
          keys = keys && `, `.
        ENDIF.
        keys = |{ keys }abap.TextKey({ x })|.
        x = |abap.Order(x[{ texts }], y[{ texts }])|.
        texts = texts + 1.
      ELSE.
        a = key_access( row = `a` path = leaf-name ).
        b = key_access( row = `b` path = leaf-name ).
        x = order_of( ir = ir leaf = leaf a = a b = b ).
      ENDIF.
      IF position = count.
        compare = |{ compare }return { x } \}|.
      ELSE.
        compare = |{ compare }if r := { x }; r != 0 \{ return r \}; |.
      ENDIF.
    ENDLOOP.
    IF texts = 0.
      go = `nil`.
      RETURN.
    ENDIF.
    go = |func(k *{ type }) [{ texts }]string \{ return [{ texts }]string\{{ keys }\} \}, |
      && |func(a, b *{ type }, x, y *[{ texts }]string) int \{ { compare }|.
  ENDMETHOD.

  METHOD key_value.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA field TYPE string.
    DATA value TYPE string.
    DATA key_type TYPE string.
    DATA fields TYPE string.
    DATA count TYPE i.
    DATA position TYPE i.

    leaves = key_leaves( ir = ir table = table ).
    count = lines( leaves ).
    LOOP AT leaves INTO leaf.
      position = position + 1.
      key_part( EXPORTING ir = ir leaf = leaf row = `r` CHANGING field = field value = value ).
      IF count = 1.
        key_type = field.
        fields = value.
      ELSE.
        IF position > 1.
          key_type = key_type && `; `.
          fields = fields && `, `.
        ENDIF.
        key_type = |{ key_type }K{ position } { field }|.
        fields = |{ fields }K{ position }: { value }|.
      ENDIF.
    ENDLOOP.
    IF count > 1.
      key_type = |struct \{ { key_type } \}|.
      fields = |{ key_type }\{{ fields }\}|.
    ENDIF.
    go = |func(r *{ type }) { key_type } \{ return { fields } \}|.
  ENDMETHOD.

  METHOD key_part.
    DATA source TYPE zabap2g_ir=>ty_source.

    source-type = leaf-type.
    source-length = leaf-length.
    source-decimals = leaf-decimals.
    value = key_access( row = row path = leaf-name ).
    IF leaf-type <> `dref`.
      field = go_type( source ).
    ENDIF.
    IF leaf-type = `decfloat16` OR leaf-type = `decfloat34`.
      value = |abap.DecfloatKey({ value })|.
      field = `string`.
    ENDIF.
    " a reference by the place it points at, as two references of one type are equal
    IF leaf-type = `dref`.
      IF is_object( ir = ir reference = leaf-table ) = abap_true.
        value = |abap.ObjectKey({ value })|.
      ELSE.
        value = |abap.RefKey({ value })|.
      ENDIF.
      field = `abap.Place`.
    ENDIF.
  ENDMETHOD.

  METHOD collect_add.
    DATA table_row TYPE zabap2g_ir=>ty_table.
    DATA keys TYPE zabap2g_ir=>ty_leaves.
    DATA leaves TYPE zabap2g_ir=>ty_leaves.
    DATA leaf TYPE zabap2g_ir=>ty_leaf.
    DATA names TYPE string VALUE ` `.
    DATA a TYPE string.
    DATA b TYPE string.
    DATA x TYPE string.
    DATA adds TYPE string.

    READ TABLE ir-tables INTO table_row INDEX table.
    keys = key_leaves( ir = ir table = table ).
    LOOP AT keys INTO leaf.
      names = |{ names }{ leaf-name } |.
    ENDLOOP.
    IF table_row-row_type = `structure`.
      leaves = zabap2g_ir=>leaves( ir = ir structure = table_row-row_structure ).
    ELSE.
      leaf-name = `table_line`.
      leaf-type = table_row-row_type.
      leaf-length = table_row-row_length.
      leaf-decimals = table_row-row_decimals.
      APPEND leaf TO leaves.
    ENDIF.
    " every component outside the key is numeric, which the syntax check makes sure of
    LOOP AT leaves INTO leaf.
      IF find( val = names sub = | { leaf-name } | ) >= 0.
        CONTINUE.
      ENDIF.
      a = key_access( row = `dst` path = leaf-name ).
      b = key_access( row = `src` path = leaf-name ).
      x = collect_call( leaf = leaf a = a b = b ).
      IF x IS INITIAL.
        CONTINUE.
      ENDIF.
      IF adds IS INITIAL.
        adds = x.
      ELSE.
        adds = |{ adds }; { x }|.
      ENDIF.
    ENDLOOP.
    IF adds IS INITIAL.
      go = |func(_, _ *{ type }) \{\}|.
    ELSE.
      go = |func(dst, src *{ type }) \{ { adds } \}|.
    ENDIF.
  ENDMETHOD.

  METHOD collect_call.
    DATA source TYPE zabap2g_ir=>ty_source.
    DATA type_value TYPE string.

    source-type = leaf-type.
    source-length = leaf-length.
    source-decimals = leaf-decimals.
    CASE leaf-type.
      WHEN `i`.
        go = |abap.CollectI(&{ a }, { b })|.
      WHEN `int8`.
        go = |abap.CollectInt8(&{ a }, { b })|.
      WHEN `b`.
        go = |abap.CollectB(&{ a }, { b })|.
      WHEN `s`.
        go = |abap.CollectS(&{ a }, { b })|.
      WHEN `f`.
        go = |abap.CollectF(&{ a }, { b })|.
      WHEN `p`.
        type_value = go_type_value( source ).
        go = |abap.CollectP(&{ a }, { b }, { type_value })|.
      WHEN `decfloat16` OR `decfloat34`.
        type_value = go_type_value( source ).
        go = |abap.CollectDecfloat(&{ a }, { b }, { type_value })|.
    ENDCASE.
  ENDMETHOD.

  METHOD order_of.
    CASE leaf-type.
      WHEN `p`.
        go = |abap.CompareP({ a }, { leaf-decimals }, { b }, { leaf-decimals })|.
      WHEN `f`.
        go = |abap.CompareDataFloat({ a }, { b })|.
      WHEN `decfloat16` OR `decfloat34`.
        go = |abap.CompareDecfloat({ a }, { b })|.
      WHEN `dref`.
        " equal or not: references have no order
        go = |abap.CompareRef({ a }, { b })|.
        IF is_object( ir = ir reference = leaf-table ) = abap_true.
          go = |abap.CompareObject({ a }, { b })|.
        ENDIF.
      WHEN OTHERS.
        go = |abap.Order({ a }, { b })|.
    ENDCASE.
  ENDMETHOD.

  METHOD table_function.
    DATA table_row TYPE zabap2g_ir=>ty_table.

    READ TABLE ir-tables INTO table_row INDEX table.
    IF table_row-slots = abap_true.
      go = |abap.{ name }SlotTableOf|.
    ELSEIF table_row-paged = abap_true.
      go = |abap.{ name }PagedTableOf|.
    ELSE.
      go = |abap.{ name }TableOf|.
    ENDIF.
  ENDMETHOD.

  METHOD go_field.
    DATA index TYPE i.
    DATA length TYPE i.
    DATA char TYPE string.

    go = `F_`.
    length = strlen( name ).
    WHILE index < length.
      char = name+index(1).
      IF char = `%`.
        char = `S`.
      ELSEIF char = `~`.
        char = `I`.
      ELSEIF ( char < `a` OR char > `z` ) AND ( char < `0` OR char > `9` ) AND char <> `_`.
        char = `_`.
      ENDIF.
      go = go && char.
      index = index + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD go_initial.
    DATA type_value TYPE string.
    DATA type TYPE string.

    CASE source-type.
      WHEN `structure`.
        go = |initS{ source-structure }()|.
      WHEN `table`.
        go = |newT{ source-table }()|.
      WHEN `dref`.
        go = |r{ source-table }\{\}|.
      WHEN `string` OR `xstring`.
        go = `""`.
      WHEN `i` OR `int8` OR `b` OR `s` OR `f` OR `utclong`.
        type = go_type( source ).
        go = |{ type }(0)|.
      WHEN `p` OR `decfloat16` OR `decfloat34`.
        type = go_type( source ).
        go = |{ type }\{\}|.
      WHEN `c`.
        go = |abap.Blanks({ source-length })|.
      WHEN `n`.
        go = |abap.Zeros({ source-length })|.
      WHEN `d`.
        go = `abap.Zeros(8)`.
      WHEN `t`.
        go = `abap.Zeros(6)`.
      WHEN `x`.
        go = |abap.NullBytes({ source-length })|.
      WHEN OTHERS.
        " enumerated types
        type_value = go_type_value( source ).
        type = go_type( source ).
        go = |abap.Initial({ type_value }).({ type })|.
    ENDCASE.
  ENDMETHOD.

  METHOD span_literals.
    DATA group TYPE zabap2g_ir=>ty_group.
    DATA literal TYPE string.
    DATA known TYPE string.
    DATA first TYPE i.
    DATA seen TYPE abap_bool.

    LOOP AT ir-groups INTO group.
      IF group-structure <> structure.
        CONTINUE.
      ENDIF.
      first = shift + group-first - 1.
      IF group-name IS INITIAL.
        literal = |\{First: { first }, Count: { group-count }\}|.
      ELSE.
        literal = go_utf8( group-name ).
        literal = |\{Name: { literal }, First: { first }, Count: { group-count }\}|.
      ENDIF.
      seen = abap_false.
      LOOP AT groups INTO known.
        IF known = literal.
          seen = abap_true.
        ENDIF.
      ENDLOOP.
      LOOP AT includes INTO known.
        IF known = literal.
          seen = abap_true.
        ENDIF.
      ENDLOOP.
      IF seen = abap_false.
        IF group-name IS INITIAL.
          APPEND literal TO includes.
        ELSE.
          APPEND literal TO groups.
        ENDIF.
      ENDIF.
      span_literals( EXPORTING ir = ir structure = group-nested shift = first
                     CHANGING groups = groups includes = includes ).
    ENDLOOP.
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

  METHOD internal_error.
    RAISE EXCEPTION TYPE zabap2g_cx_compiler
      EXPORTING text = |internal error in abap2go: { message }|.
  ENDMETHOD.
ENDCLASS.
