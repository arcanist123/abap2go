"! The IR of the compiler written in ABAP (src/ir.ts in the TypeScript compiler), as flat tables whose rows link by
"! id, the id of a row being its index (docs/bootstrap_subset.md, "Trees as flat tables"). A link to no row is 0.
CLASS zabap2g_ir DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    "! The flag type of the subset, declared by each class itself instead of taken from the type pool ABAP.
    TYPES abap_bool TYPE c LENGTH 1.
    CONSTANTS abap_true TYPE abap_bool VALUE `X`.
    CONSTANTS abap_false TYPE abap_bool VALUE ` `.

    TYPES ty_ids TYPE STANDARD TABLE OF i WITH EMPTY KEY.

    "! An operand. kind: literal, variable, system_field (those of zabap2g_lower=>known_system_field; for DESCRIBE FIELD
    "! also sy-mandt, by its type only), component or substring. type: the kind of its ABAP type (c, string, i, p, ..., structure), as types.tsv names it; length: that of a c, n, x or p, 0 for the
    "! others; decimals: those of a p; structure: of a structure, its row of the structures, numbered from 1 (the
    "! components of the IR name it). value: the characters of a text literal, the decimal digits of an integer, with its sign.
    "! empty: the text field literal '', which holds one blank. name: a variable's ABAP name, lower case;
    "! .global behind it where the session holds it as a data object of the program that a subroutine names too, .static
    "! where it is a static variable of its procedure, .class and the row of its class in class_data where it is a static
    "! attribute, as x.global-comp.
    "! A substring is the subfield base+offset(sub_length) of a variable of type c, n, d, t, string, x or xstring
    "! (IRSubstring in src/ir.ts): base the variable, offset and sub_length an i literal or a variable, 0 when not
    "! given. Its type is that of the subfield, with the length known at build time: the length of base when it is
    "! not; the runtime gives the real one (abap.Substring), which also checks the bounds.
    "! A structure text is a flat structure whose components are all c, n, d or t, at any depth, taken as a field of
    "! type c of its length (kind structure_text, type c, length that of the structure) where a statement on character
    "! strings takes a character-like operand: base
    "! the variable or component of the structure. It reads as the characters of the components joined, and a value
    "! written to it is cut at the lengths of the components, without a conversion.
    "! A component is base-name of the structure variable base: component its position in the structure, from 1, its
    "! type that of the component, name the whole name base-name.
    "! A group is base-name of a group of the structure variable or component base (INCLUDE ... AS name, kind group,
    "! type structure, structure the group's structured type): it has no storage of
    "! its own and reads as a structure of its type built from the components it spans; component the position of the
    "! first of them in the structure of base, name the whole name base-name, value the name of base and then, for each
    "! component of the group's type, its name and that of the component of base it views, as name:base_name, all
    "! separated by blanks. A component of a group is the component of base it views.
    "! table: of a table, its row of the tables; of a data reference (type dref, REF TO a complete type), its row of
    "! the references, the type it points at.
    "! A dereference dref->* is a variable whose name is that of dref and ->* (kind variable, the type that of the
    "! referenced type, dref its base source), dref->comp the component comp of it, named dref->*-comp.
    "! reference: a variable that is a parameter of the procedure being lowered, passed by reference; it names the actual parameter of the caller. Of a component, its base is such a parameter.
    "! checked: such a parameter that keeps the row it may be, as the procedure can delete it (ty_argument).
    "! An object reference is of type dref too, its row of the references that of the class: o->* is then the object, a
    "! structure of the instance attributes, and o->attr the component o->*-attr. me is the variable %me.
    "! A new object, NEW class( ) and CREATE OBJECT, is of kind new, with the type of the reference; an object of a key
    "! row that only holds the operands compared with attributes of kind holder.
    "! A call is the functional call of a method (kind call): method its row of the methods, receiver the reference
    "! an instance method is called with, read and checked behind the actual parameters, 0 for a static one; arguments the
    "! first of the actual parameters, one for each parameter of the method in the order of its definition; its type is
    "! that of the RETURNING parameter. target, 0 for none: the list that evaluates actual parameters before the call,
    "! in the order written, into variables of the caller; after: the list that runs behind it, also where an exception
    "! leaves it. dispatch: of a call that the class of the object decides, its row of the dispatches, 0 for any other.
    "! The actual parameter of an optional parameter that is not given and has no DEFAULT is a source of kind initial,
    "! the initial value of the type of the parameter.
    "! The object of the exception that a CATCH or CLEANUP block handles is of kind caught, a reference for INTO; late: of
    "! CATCH BEFORE UNWIND, which sets IS_RESUMABLE. handled: of a call with EXCEPTIONS, the variable of type i that takes the
    "! number of the exception that ended the method, 0 for none.
    "! A function is abs( ), sqrt( ), strlen( ), numofchar( ), charlen( ) or xstrlen( ) of a single data object as an
    "! operand of a comparison of data
    "! objects (IRFunction): expression the call, its type that of the result. A result is the operand of CASE that is
    "! an arithmetic expression (IRResult): expression the expression. Both are calculated ahead of their use.
    "! A conversion is CONV type( x ) or EXACT type( x ) (kind conversion), value CONV or EXACT, of the elementary
    "! type type: expression x, an operand for a data object, otherwise an arithmetic expression calculated with type
    "! as its result. Value EXACT_CALCULATION is the lossless calculation, of EXACT type( x ) with x an arithmetic
    "! expression and of COMPUTE EXACT, whose expression is calculated also when it is a single operand. It is
    "! calculated ahead of its use.
    "! A template is a string template or a chain of operands joined by && (kind template), of type string: arguments
    "! the first of its parts, at least two, whose texts it joins. A literal of type string, a literal part, stands for
    "! its characters; any other part gives the text of |{ x }|. Each part is a literal, a
    "! variable, a component, an attribute, a system field, a subfield, a string function, a call, a template or an
    "! embedded expression, none calculated ahead of its use: the parts are evaluated in turn, from left to right.
    "! An embedded expression with format options, |{ x options }| (kind embedded), is of type string: base the
    "! operand x, a part as above, or 0 for an arithmetic expression or a numeric function x, which is expression
    "! then, calculated in the calculation type of its operands (also without options); arguments its options in the
    "! order in which they are written, each with the option in lower case as its kind (width, align, ...) and its
    "! value as its source: the i literal of the number a keyword stands for or of a
    "! negative integer in parentheses, or a literal, a variable, a component, an attribute, a system field, a
    "! subfield or a call, read in turn after the operand, or for
    "! width, decimals and exponent an arithmetic expression (kind calculation, type i: expression calculated with
    "! the i it is converted to). length: the length of the c, d or t field a
    "! template of this one expression is assigned to, which ALPHA takes without WIDTH; 0 otherwise (an n field takes
    "! the length of the operand). target: the subfield of a c, d or t field such a template is assigned to instead,
    "! whose length ALPHA takes where its type at run time is c, d or t (its offset and length may be variables).
    "! A string function is a call of the built-in function name (kind string_function): to_upper( ), to_lower( ),
    "! to_mixed( ), from_mixed( ), find( ), replace( ), cmax( ), cmin( ), distance( ), substring( ), substring_from( ),
    "! substring_after( ), substring_before( ), substring_to( ), repeat( ), reverse( ), insert( ), condense( ),
    "! shift_left( ), shift_right( ) or translate( ), of type string, find and distance of type i. arguments: its
    "! arguments in the order written, each with the name of its parameter, lower case, as its kind: val, sub, with,
    "! sep, del, from, to, case and val1 to val9 a source of type c, n, d, t or string (val1 to val9 of cmax and cmin
    "! also a conversion of another elementary type, taken as |{ x }|); off, len, occ, min, max, places and circular
    "! an elementary source or an arithmetic expression (kind calculation, type i: expression
    "! calculated with the i it is converted to). They are evaluated in this order:
    "! calls, functions, templates and chains first, also those inside a calculation, in the order
    "! written; then the subfields; then the calculations; the function converts its numbers and checks them.
    "! bit-set( n ) and boolx( bool = cond bit = n ) are string functions of type xstring, name bit_set and boolx: bit
    "! a data object of an elementary type, bool a truth value (value boolx) whose condition is evaluated first.
    "! utclong_add( ) and utclong_current( ) are string functions of type utclong, utclong_diff( ) one of type
    "! decfloat34: val, high and low a source of type utclong, days and hours of a numeric expression position of type
    "! i, minutes and seconds elementary; utclong_current( ) has no arguments.
    "! A truth value is boolc( cond ) (type string) or xsdbool( cond ) (type c of length 1), kind truth: X where the
    "! row condition of the conditions holds, a blank otherwise; value the name of the function.
    "! A table function is line_exists( itab[ ... ] ) or line_index( itab[ ... ] ) (kind table_function, value the name
    "! of the function), of type bool or i: target a list that runs each time the function is evaluated, its last
    "! statement a read with the option function.
    "! The row of a table expression itab[ ... ] that is read is a variable whose name is %line<n>:
    "! base the table, target a list that searches it, its last statement a read with the options
    "! function line. It is searched each time the source is evaluated, and raises CX_SY_ITAB_LINE_NOT_FOUND where
    "! there is none; components of it are components of the variable.
    "! The row of a table expression that is written is a field symbol named <%line<n>>, base the row %line<n> that is
    "! read: the statement points it at the row before anything else.
    "! A field symbol is a variable whose name is <name>: it reads and writes the data object
    "! it points at, and its components and subfields are those of that data object. write: the source is written, a
    "! field symbol or a component or subfield of one as a target, which a literal, a constant or the key of a sorted
    "! or hashed table does not take.
    "! A bit expression (kind bit_expression, type xstring) is expression, a tree of the expressions of kind bit and
    "! bit_not over operands of type x or xstring: data objects, subfields, bit-set( ) and boolx( ). It is computed
    "! ahead of its use in the length of its longest operand.
    "! A cast (kind cast) is the reference base as one of the type of the source: with class, a row of the object_classes, it
    "! raises CX_SY_MOVE_CAST_ERROR where base points at an object of another class. late: a call without a method
    "! whose list finds an object, and whose value is an attribute of it that is read where the operand is, behind the
    "! calls that follow it. requested: the result of a call of a method is used, as an operand or by RECEIVING.
    "! locked: the data object is read only (an IMPORTING parameter passed by reference, a variable of FINAL, a constant)
    "! or part of one: what points at it, or at a row of it, must not write. framed: a pointer at this data object of the
    "! procedure may outlive the call (framed of ty_method); of a table, a pointer at a row of it may. constant: declared with CONSTANTS, which no call ends.
    TYPES BEGIN OF ty_source.
      TYPES kind TYPE string.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES value TYPE string.
      TYPES empty TYPE abap_bool.
      TYPES name TYPE string.
      TYPES base TYPE i.
      TYPES offset TYPE i.
      TYPES sub_length TYPE i.
      TYPES expression TYPE i.
      TYPES structure TYPE i.
      TYPES component TYPE i.
      TYPES table TYPE i.
      TYPES reference TYPE abap_bool.
      TYPES checked TYPE abap_bool.
      TYPES method TYPE i.
      TYPES receiver TYPE i.
      TYPES arguments TYPE i.
      TYPES class TYPE i.
      TYPES target TYPE i.
      TYPES condition TYPE i.
      TYPES write TYPE abap_bool.
      TYPES after TYPE i.
      TYPES dispatch TYPE i.
      TYPES late TYPE abap_bool.
      TYPES handled TYPE i.
      TYPES requested TYPE abap_bool.
      TYPES locked TYPE abap_bool.
      TYPES framed TYPE abap_bool.
      TYPES constant TYPE abap_bool.
    TYPES END OF ty_source.
    TYPES ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY.

    "! A statement of a list. next: the next statement of the list, 0 for the last. body, otherwise: lists, 0 for
    "! none; branches: the first row of a chain of branches, 0 for none; condition: a row of the conditions. kind:
    "! - list_write: WRITE [/] of value, a text literal, a string data object or a string of a template, a string function or a call, onto the basic list; new_line for /.
    "! - console_write: out->write( value ) of a class root onto the console, label the source of NAME, 0 when it is
    "!   not supplied (IRConsoleWrite).
    "! - data: DATA variable [VALUE value]; value 0 for the initial value. The variable exists from the start. A field
    "!   symbol is declared the same way, unassigned.
    "! - clear: CLEAR variable, a variable, a component or a subfield: its initial value; with value, CLEAR variable
    "!   WITH value, every character, or every byte for the option byte, replaced by value, of length 1.
    "! - move: variable = value, value converted to the type of variable; variable is a
    "!   variable, a component or a substring. Between structures of compatible types value is copied; a flat
    "!   structure of another type, a variable, and an elementary data object are moved into a flat structure, and a
    "!   flat structure into an elementary data object, by their fragment views.
    "!   With the option row value is a whole row of a table expression, whose conversion ends the program where it
    "!   raises an exception.
    "! - calculate: variable = expression, by its calculation type (IRCalculate);
    "!   variable is a variable or a substring.
    "! - if: the body of the first of the branches whose condition holds, else otherwise (IRIf in src/ir.ts).
    "!   variable: of COND, the target that the bodies write; a row itab[ ... ] of it is searched before the conditions.
    "! - case: value is the operand, evaluated first; then the list body, the statements before the first WHEN;
    "!   then the body of the first of the branches with a value equal to the operand, else otherwise (IRCase).
    "!   variable: of SWITCH, as that of an if for COND.
    "! - do: DO [value TIMES] with the list body; value 0 without TIMES (IRDo). An arithmetic expression as the
    "!   number of passes is expression instead of value, calculated as for an i result field.
    "! - while: WHILE condition with the list body (IRWhile).
    "! - iterate: FOR ... UNTIL | WHILE condition: the list body runs for each
    "!   pass, then the list otherwise, which gives the variable its next value. By the options while, the condition checked
    "!   in front of each pass, or until, checked behind otherwise.
    "! - check: CHECK condition; leaves is pass in a loop, block outside one (IRCheck).
    "! - assert: ASSERT condition.
    "! - exit, continue, return, retry: as IRExit, IRContinue, IRReturn and IRRetry. resume: RESUME.
    "! - try: TRY with the list body, the CATCH clauses as branches and CLEANUP as otherwise (IRTry), with the
    "!   option into for CLEANUP INTO.
    "! - append: APPEND line_spec TO variable, a standard or a sorted table; insert: INSERT line_spec INTO TABLE
    "!   variable, a table of any kind (a standard table appends), or with the option index INTO variable INDEX n, a
    "!   standard or a sorted table; with the options index current the short form
    "!   INSERT ... INTO variable, n the current row of the innermost LOOP over the table. line_spec is by the options:
    "!   initial for INITIAL LINE; lines for LINES OF value, a table; otherwise one row, value, or with value 0 the new
    "!   row target that the list body sets. The rows of LINES OF are copied, or with the option convert, by row_conversion, each
    "!   converted: the body moves the source row index into the new row target. A single row with the option convert
    "!   is a move of a data object of another type, whose exceptions end the program. arguments: the line numbers,
    "!   each with its kind: index for INDEX n, from, to and step for LINES OF; the list otherwise moves those of
    "!   another type than i into variables of type i first, in an empty table too, its exceptions ending the program.
    "!   The option sorted_by:comp is APPEND ... SORTED BY comp, comp the path of a component of the row,
    "!   or table_line, with the INITIAL SIZE of the table as an argument of kind size, an i literal. With the option
    "!   build insert is a row or LINES OF in
    "!   a VALUE: it sets no system field, a duplicate of a unique key raises an
    "!   exception, and unnumbered is LINES OF with FROM or TO by a hashed key, which ends the program.
    "! - construct: the rows of VALUE put into the table variable by the list body, while the loops over it keep their
    "!   positions, with the option clear cleared first; place: variable, a target written through a field symbol or a
    "!   reference, checked before anything is evaluated, or with the option row only the row of a target itab[ ... ]
    "!   searched, whose key each write behind it checks.
    "! - collect: COLLECT value INTO variable, a table of any kind, value one row as for append, or with value 0 the
    "!   new row target that the list body sets.
    "! - move_rows: the move of the table value into the table variable of another kind or key with rows of the same
    "!   type, with the option keeping its rows added; convert_rows: the move of the table value into the table
    "!   variable of another row type, the list body moving the row index, a variable of the body, into the new row
    "!   target, with the option keeping its rows added.
    "! - corresponding: the rows of the table value assigned by name to new rows of the table variable, by the list body
    "!   from the row index to the new row target, both variables of the body; without a body
    "!   no row. The options: keeping, its rows are kept; nonempty, nothing where value has no row; of the operator
    "!   CORRESPONDING build, the table it builds, held, its loops keep their positions, copied, value is a copy of variable,
    "!   mapped, with MAPPING or EXCEPT, and discard, DISCARDING DUPLICATES.
    "! - object_place: the reference variable, the target of CREATE OBJECT, set to the new object value before its
    "!   constructor runs, in the list target of that call; initial where an exception leaves the call.
    "! - corresponding_self: ends the program where the structures variable and value are one data object.
    "! - filter: the rows of the table value that FILTER takes become the table variable.
    "! label is a variable for a row of the table whose key is used, target one for what it is compared with:
    "!   the key row, or with index, the table behind IN, a row of the other table. arguments: pairs of a component of
    "!   label and one of target; the kind of the first is part, a component of the initial part of the key that the
    "!   search uses, in the order of the key, or meets, followed by the operator eq, ne, lt, le, gt or ge. The options:
    "!   except, EXCEPT; in, with the table index; by, its key is used; hashed, that key is a hashed one.
    "! - lookup: the lookup form of CORRESPONDING in the table variable, also
    "!   value: the list body gives each row target the components of the row label, the first one of the table index with
    "!   the key that the arguments, pairs of kind part eq as those of filter, compare: a component of label and one of
    "!   target. The options: hashed, the key is a hashed one; rekey, the body may write a component of a key of variable.
    "! - line_once: the row value, a source %hit<n> whose base is the row %line<n>, searched for the statements behind it.
    "! - describe_table: what DESCRIBE TABLE variable sets besides its targets: sy-tfill and sy-tleng.
    "! - read: READ TABLE variable INTO target (0 for TRANSPORTING NO FIELDS); with the option assigning ASSIGNING target, a field symbol, and with unassign ELSE UNASSIGN. The row by the options: index, INDEX index; from, FROM value, a work area of the row type; key, WITH
    "!   TABLE KEY, and free, WITH KEY, with binary for BINARY SEARCH: value is the key row, a variable of the row type
    "!   whose components the operands are moved into, and the arguments of kind "free path" or "free path offset
    "!   length" are the components of the free key in the order written, each source the component or subfield of
    "!   the key row. The list body converts the operands, also the index of another type than i, and runs only where
    "!   the table has rows. where, the first row the condition selects: value is the variable of the row type that
    "!   stands for the row, and the list body takes the operands of the condition as for modify, in an empty table too;
    "!   where the condition gives the key of a sorted or hashed table, the argument of kind "row -" is the key row and
    "!   those of kind "key path" are the components the search goes by, whose operands body moves into it.
    "!   The result: target takes the row found, as a copy, or with label set by the list
    "!   otherwise, which moves label, a variable of the row type holding the row found, into target; the arguments
    "!   of kind "compare path" and "transport path" are the components of COMPARING and TRANSPORTING (option
    "!   transporting), option compare_all for COMPARING ALL FIELDS. With the option function the statement is the
    "!   search of a table function and sets no system field: it gives whether the row exists (option exists) or its
    "!   line number (option tabix), or it is that of a table expression and gives the row (option line);
    "!   behind ASSIGN (option assign) a reference to the row, initial where there is none, and sy-subrc and sy-tabix;
    "!   with OPTIONAL or DEFAULT (option optional) the row or nil.
    "! - line_function: the function that searches variable, the row of a table expression, declared behind the
    "!   variables of the procedure; line_check: variable, such a row, searched for its exception only.
    "! - line_value: VALUE or REF of a table expression with OPTIONAL or DEFAULT, assigned to variable: the list body
    "!   where the row exists, which value names (the source %hit<n> or <%line<n>>, whose base is the row %line<n>),
    "!   otherwise where it does not.
    "! - line_result: variable, what the function of a source %value<n> returns, its last statement.
    "! - modify: MODIFY variable. The row by the options: index, INDEX index,
    "!   or with current the short form, the current row of the innermost LOOP over the table;
    "!   table, the row of the primary key of the work area value, searched as READ TABLE ... FROM value; where, every
    "!   row the condition selects. The work area: value, of the row type, or with index and without TRANSPORTING the
    "!   new row target that the list body sets, as for append: with the option convert a move of a data object, run
    "!   where row index exists, whose exceptions end the program, otherwise a calculation run before the row is
    "!   looked up. With the option transporting the arguments of kind "transport path" or "transport path offset
    "!   length" are the components taken from value.
    "! - delete: DELETE variable ("DELETE"), by the options: index, INDEX index; table from, the row of the primary key
    "!   of value, a work area of the row type; table key, the row of the key row value, a variable of the row type
    "!   whose components take the operands of WITH TABLE KEY; lines, the rows of the interval of the arguments of
    "!   kind from, to and step, with where those the condition selects; adjacent, ADJACENT DUPLICATES, the components
    "!   compared the arguments of kind "compare path" or "compare path offset length", option compare_all for ALL
    "!   FIELDS, the primary key without either.
    "!   In both, the list otherwise converts the line numbers of another type than i into variables of type i and the
    "!   operands of WITH TABLE KEY into the key row, first and in an empty table too, its exceptions ending the
    "!   program; an arithmetic line number is a calculation of type i. A condition of WHERE is condition, label the
    "!   variable of the row type that stands for the row it is applied to; the list body then moves the operands of
    "!   the condition that could change or raise an exception into the variables it names, or takes them, once, after
    "!   the work area and the interval are evaluated, in an empty table too. Where the condition gives the key of a
    "!   sorted or hashed table, the arguments of kind "row -" and "key path" are those of read, the list body moving the
    "!   operands into the key row.
    "! - take: an operand of the condition of WHERE computed ahead of the first row, which the condition then names by
    "!   its temporary: the subfield value, or the expression, an operand of the comparison condition (compare_calc or
    "!   between_calc) in whose calculation type it is calculated.
    "! - loop: LOOP AT variable with the list body, INTO target or with
    "!   target 0 TRANSPORTING NO FIELDS; with the option assigning, ASSIGNING target, a field symbol. Where target has another type than the row, value is a variable of the row
    "!   type that takes the row, and the list expression moves it into target, its exceptions ending the program.
    "!   arguments: FROM, TO and STEP as the arguments of kind from, to and step, of type i; FROM and STEP evaluated
    "!   once as the loop starts, TO, a data object or a calculation, before every pass. The list pass, 0 for none, runs
    "!   before every pass ahead of TO: it converts TO of another type than i into a variable of type i, its exceptions
    "!   ending the program. A condition of WHERE is
    "!   condition, label the variable of the row type that stands for the row it is applied to. The list otherwise
    "!   runs as the loop starts: it converts FROM and STEP of another type than i into variables of type i, its
    "!   exceptions ending the program, then moves the operands of the condition that are not the row's into the
    "!   variables the condition names, or takes them. Where the condition gives the key, the arguments of kind "row -"
    "!   and "key path" are those of read, the list otherwise moving the operands. index: the number of the loop, by which the levels name it.
    "!   With the option grouping the loop only reads the rows of a group_loop, which has the table.
    "!   With the option iteration it is a FOR, as are group_loop and members with it: no
    "!   system field changes, the exceptions of otherwise can be caught, TO is evaluated once too, and the argument of kind
    "!   number is the variable of INDEX INTO.
    "! - group_loop: the loop over the groups of the grouping at row index of the groupings, with the list body; the list
    "!   otherwise reads the rows (ty_grouping).
    "! - group_add: gives the current row of the loop around it, with the key evaluated, to the grouping index.
    "! - members: LOOP AT GROUP over the members of the current group of the grouping index, rows of the table variable;
    "!   the rest as for loop, without arguments.
    "! - at: AT ... ENDAT in the innermost LOOP AT around it with the list body, by the options:
    "!   first, last, new or end; index its level, a row of the levels.
    "! - sum: SUM in the innermost LOOP AT around it; index the level it is in, a row of the levels, or 0 where it can be
    "!   in any of the loop's or in none. With the option outside a SUM outside a LOOP, with grouped
    "!   one in a loop over groups, which end the program.
    "! - group_changed: a change of the field symbol, or with the option reference of the reference variable, that a loop
    "!   around the statement binds to the key of its group; it ends the program.
    "! - call: the static method call value, a call of the sources, as a statement; its RETURNING value, if any, is
    "!   dropped.
    "! - raise: RAISE EXCEPTION of the object that value, a reference of the sources, points at: of the class at row class of
    "!   the object_classes, with 0 of the class that the object has. The option resumable is RAISE RESUMABLE; with wanted the
    "!   object is created only where a reference takes it, with held value is initial where raise_check has raised. The
    "!   option shortdump is RAISE SHORTDUMP, which ends the program.
    "! - raise_check: raises the exception of the class at row class of the object_classes without an object, unless a CATCH
    "!   or CLEANUP takes it into a reference: then the statements behind it create the object. With the option resumable it
    "!   makes variable, which would hold the object, initial, and leaves the list behind RESUME.
    "! - set_handler: SET HANDLER of the handler at row index of the handlers with the object value, 0 for a static method, FOR the
    "!   object target, 0 for all objects and a static event. condition: ACTIVATION registers it, 0 for a registration. The first
    "!   one of its statement has the option first; sets sy-subrc.
    "! - event: calls the handlers of the event at row index of the events, in the method of the event. Each has a branch, whose
    "!   body calls it. handler_object: variable is the object of the handler that the branch around it calls.
    "! - raise_classic: RAISE of the exception number index of the EXCEPTIONS of the method, options its name.
    "! - handled: sy-subrc behind a call with EXCEPTIONS, variable the handled of the call. options: for each exception of the
    "!   method its number, a colon and the row of the sources with its value, or ! and its name where it has none.
    "! - parameter: variable, a parameter passed by value, is value, the actual parameter, itself: no copy is needed.
    "!   With variable 0 there is nothing to do: the procedure reads the actual parameter through a reference.
    "! - open_dataset: OPEN DATASET value FOR INPUT, or FOR OUTPUT with new_line set, IN TEXT MODE ENCODING UTF-8
    "!   WITH UNIX LINEFEED; read_dataset: READ DATASET value INTO variable, a string variable; transfer: TRANSFER
    "!   target TO value, with new_line unless NO END OF LINE; close_dataset: CLOSE DATASET value. value is the name of
    "!   the file and target the text, both of type string.
    "! - set_country: SET COUNTRY value, a character-like source; sets sy-subrc.
    "! - convert_text: CONVERT TEXT value INTO SORTABLE CODE variable, value of type c or string, variable of type x or
    "!   xstring.
    "! - upper_case, lower_case: TRANSLATE variable TO UPPER CASE or TO LOWER CASE, variable a variable, a component or
    "!   a subfield of type c, n, d, t or string.
    "! - condense: CONDENSE variable, options no_gaps for NO-GAPS; translate_using: TRANSLATE variable USING value.
    "!   variable is a variable, a component or a subfield of type c, n, d, t or string, value character-like.
    "! - overlay: OVERLAY variable WITH value [ONLY target], target 0 without ONLY; sets sy-subrc. variable as for
    "!   condense, value and target character-like.
    "! - set_bit: SET BIT value OF variable [TO target], target 0 without TO; get_bit: GET BIT value OF target INTO
    "!   variable. variable of set_bit and target of get_bit (the byte string) of type x or xstring; value and the
    "!   target of set_bit data objects of an elementary type, the variable of get_bit elementary. Set sy-subrc.
    "! - describe: DESCRIBE FIELD value with the additions as the chain of arguments in the order written, each a
    "!   target with its addition as its kind: type, components, length or decimals; options byte or character for the
    "!   mode of LENGTH. value is a data object of an elementary type, a structure, a group, a table or a data
    "!   reference, with character a flat character-like structure; the targets elementary.
    "! - shift: SHIFT variable, by options: by for BY value PLACES (value 0 for none, one place), up_to for UP TO value,
    "!   deleting for LEFT DELETING LEADING value or RIGHT DELETING TRAILING value; and right, circular and byte for
    "!   RIGHT, CIRCULAR and IN BYTE MODE. variable as for condense, or of type x or xstring with byte; value of
    "!   UP TO and DELETING character-like, or byte-like with byte; value of BY elementary. Sets sy-subrc.
    "! - assign: ASSIGN value TO variable, a field symbol; value a variable,
    "!   a component, a field symbol or a component of one, a literal or a constant; with value 0 UNASSIGN variable.
    "!   With the option dynamic ASSIGN dref->* TO variable, value the dereference, which sets sy-subrc, and with
    "!   unassign ELSE UNASSIGN. With the option line ASSIGN itab[ ... ], value the field symbol <%line<n>> of the row
    "!   or a part of it, which sets sy-subrc and sy-tabix. variable a data reference: GET REFERENCE OF value INTO variable, variable = REF #(
    "!   value ).
    "! - find, replace, replace_section: FIND, REPLACE with a substring and REPLACE SECTION; the operands are the chain
    "!   of arguments in the order written, each with its role as its kind: sub, with (new), object (dobj, also
    "!   variable), off and len of SECTION, and count, offset and length, the targets of MATCH or REPLACEMENT. options:
    "!   all for ALL OCCURRENCES, ignoring for IGNORING CASE, byte for IN BYTE MODE, section for SECTION. Sets sy-subrc.
    TYPES BEGIN OF ty_statement.
      TYPES kind TYPE string.
      TYPES next TYPE i.
      TYPES new_line TYPE abap_bool.
      TYPES value TYPE i.
      TYPES variable TYPE i.
      TYPES condition TYPE i.
      TYPES body TYPE i.
      TYPES otherwise TYPE i.
      TYPES branches TYPE i.
      TYPES leaves TYPE string.
      TYPES expression TYPE i.
      TYPES label TYPE i.
      TYPES target TYPE i.
      TYPES index TYPE i.
      TYPES arguments TYPE i.
      TYPES class TYPE i.
      TYPES options TYPE string.
      TYPES pass TYPE i.
    TYPES END OF ty_statement.
    TYPES ty_statements TYPE STANDARD TABLE OF ty_statement WITH EMPTY KEY.

    "! A branch of an if, a case or a try, with its list body. next: the next branch, 0 for the last. condition: that
    "! of an IF or ELSEIF; of a WHEN, the first of the comparisons operand = value of its values, chained by their
    "! next. classes: the exception classes a CATCH clause catches, by their keys, sorted and separated by commas.
    "! into: CATCH ... INTO, which the body begins with; before: BEFORE UNWIND. handler: of the statement event, the row of
    "! the handlers that body calls.
    TYPES BEGIN OF ty_branch.
      TYPES next TYPE i.
      TYPES condition TYPE i.
      TYPES body TYPE i.
      TYPES classes TYPE string.
      TYPES into TYPE abap_bool.
      TYPES before TYPE abap_bool.
      TYPES handler TYPE i.
    TYPES END OF ty_branch.
    TYPES ty_branches TYPE STANDARD TABLE OF ty_branch WITH EMPTY KEY.

    "! A logical expression (IRCondition in src/ir.ts). kind:
    "! - compare: left op right, both rows of the sources; op in its symbolic form (=, <>, <, >, <=, >=).
    "! - compare_structure, compare_fragments, compare_field: left op right, both rows of the sources, compatible
    "!   structures, flat structures of other types, and a flat structure and an elementary data object.
    "! - compare_calc: left op right, both rows of the expressions, in one calculation type.
    "! - between_calc: left >= right AND left <= high, all three rows of the expressions, in one calculation type.
    "! - compare_bits: left op right with a bit expression on either side, both rows of the expressions, a bit expression
    "!   or an operand; op also O, Z or M. All operands count in the length of the longest of them.
    "! - between_bits: left >= right AND left <= high, all three as in compare_bits: left once, in its own length, each
    "!   comparison in the length of the longest of its operands.
    "! - compare_padded: left op right, both rows of the sources, byte strings, the shorter padded with zero bytes.
    "! - supplied: left IS SUPPLIED, left the parameter, a row of the arguments.
    "! - requested: left IS SUPPLIED, left the RETURNING parameter, a row of the sources.
    "! - assigned: left IS ASSIGNED, left a field symbol; bound: left IS BOUND, left a data reference.
    "! - instance: left IS INSTANCE OF right, left an object reference, right a row of the object_classes; op initial
    "!   where the initial reference is one, too, by its static type.
    "! - compare_ref: left op right of two data references, op = or <>.
    "! - initial: left IS INITIAL, left a row of the sources of an elementary, a structured or a table type.
    "! - compare_table: left op right, both rows of the sources, tables whose rows compare.
    "! - predicate: the predicate function left, a row of the sources of kind string_function and type bool.
    "! - in: left IN right: left a row of the sources, the operand, evaluated once,
    "!   of kind result for an arithmetic expression; right a ranges table, a row of the sources; high the variable,
    "!   a row of the sources of its row type, that stands for the row of it being compared. next: the first of six
    "!   conditions chained by their next: in_parts, left the sign and right the option of that row, then the
    "!   comparisons of the operand with the row by EQ, GT, LT, BT (an and) and CP. in_pattern: left CP the pattern of
    "!   right, its low, and high (abap.InPattern), each a data object or a structure_text. in_fail: a comparison that
    "!   ends the program where it is made, op the name of the runtime error.
    "! - not: NOT left, a condition.
    "! - and, or, equiv: left and right, both conditions.
    "! next: the next comparison of the values of one WHEN, 0 for the last.
    TYPES BEGIN OF ty_condition.
      TYPES kind TYPE string.
      TYPES op TYPE string.
      TYPES left TYPE i.
      TYPES right TYPE i.
      TYPES next TYPE i.
      TYPES high TYPE i.
    TYPES END OF ty_condition.
    TYPES ty_conditions TYPE STANDARD TABLE OF ty_condition WITH EMPTY KEY.

    "! An arithmetic expression (IRExpr in src/ir.ts). kind:
    "! - operand: source, a row of the sources.
    "! - strlen, numofchar, charlen, xstrlen: the function of source, a row of the sources, of type c, n, d, t or
    "!   string, for xstrlen x or xstring.
    "! - binary: left op right, both expressions; op one of + - * / DIV MOD **.
    "! - unary: op of left, an expression; op - or a numeric function of one argument (abs, sqrt, exp, sin, …).
    "! - ipow: ipow( base = left exp = right ), both expressions.
    "! - bit: left op right of a bit expression, both bit expressions or operands; op BIT-AND, BIT-OR or BIT-XOR.
    "! - bit_not: BIT-NOT left, of a bit expression.
    TYPES BEGIN OF ty_expression.
      TYPES kind TYPE string.
      TYPES op TYPE string.
      TYPES left TYPE i.
      TYPES right TYPE i.
      TYPES source TYPE i.
    TYPES END OF ty_expression.
    TYPES ty_expressions TYPE STANDARD TABLE OF ty_expression WITH EMPTY KEY.

    "! An argument of a statement: source, a row of the sources; next the next argument, 0 for the last. kind: of a
    "! parameter of a procedure, importing, exporting or changing, for a subroutine using or changing; empty otherwise.
    "! Of a parameter: by_value, passed by value; direct, the value itself is passed, for an elementary parameter that
    "! is only passed in; optional; default_node, the node of its DEFAULT in the dump, 0 for none; written, the procedure may
    "! write the actual parameter; asked, IS SUPPLIED asks for it, so that the call tells it.
    "! checked, a call passes a row of a table, or a part of one, and the procedure can remove rows: the parameter is a field
    "! symbol in the Go source, so that every access to a deleted row ends the program. The same where a pointer at the parameter
    "! may outlive the call: it holds the frame of the call that owns the data object (abap.Frame). framed: that call is the one
    "! of the procedure itself where the parameter is not supplied, and a call says so.
    "! default_class: the class or interface in which the DEFAULT is evaluated, where it is not that of the method.
    "! Of an actual parameter: supplied, whether the call gives it. given: the parameter of the event, a row of the arguments, that
    "! is passed on to a handler: the RAISE EVENT then tells whether it is supplied.
    TYPES BEGIN OF ty_argument.
      TYPES source TYPE i.
      TYPES next TYPE i.
      TYPES kind TYPE string.
      TYPES by_value TYPE abap_bool.
      TYPES direct TYPE abap_bool.
      TYPES optional TYPE abap_bool.
      TYPES default_node TYPE i.
      TYPES written TYPE abap_bool.
      TYPES asked TYPE abap_bool.
      TYPES checked TYPE abap_bool.
      TYPES framed TYPE abap_bool.
      TYPES supplied TYPE abap_bool.
      TYPES default_class TYPE string.
      TYPES given TYPE i.
    TYPES END OF ty_argument.
    TYPES ty_arguments TYPE STANDARD TABLE OF ty_argument WITH EMPTY KEY.

    "! A component of a structured type: structure its number, name in lower case, and its type as in the sources
    "! (table: of a table component, its row of the tables; nested: of a component of type structure, the number of
    "! its structured type). The components of a structure are rows one after the other, in its order.
    "! The attributes of a class are such components, those of the superclass first. One that a subclass declares is
    "! named with % and the structure of that class behind it, v%5; hidden: a private one of a superclass.
    TYPES BEGIN OF ty_component.
      TYPES structure TYPE i.
      TYPES name TYPE string.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES table TYPE i.
      TYPES nested TYPE i.
      TYPES hidden TYPE abap_bool.
      "! the definition of a READ-ONLY attribute, a row of the dump; 0 for any other component
      TYPES read_only TYPE i.
    TYPES END OF ty_component.
    TYPES ty_components TYPE STANDARD TABLE OF ty_component WITH EMPTY KEY.

    "! A group of a structured type (INCLUDE ... AS name): structure its number, name in lower case, first the position
    "! of the first component it spans, from 1, count their number, nested the number of its structured type, whose
    "! components line up with those it spans one by one. A group has no storage:
    "! it is not one of the components. A plain include (INCLUDE TYPE | STRUCTURE without AS name) is a group without
    "! a name: it counts for nothing but the length in bytes, where it is laid out as a structure of its type.
    TYPES BEGIN OF ty_group.
      TYPES structure TYPE i.
      TYPES name TYPE string.
      TYPES first TYPE i.
      TYPES count TYPE i.
      TYPES nested TYPE i.
    TYPES END OF ty_group.
    TYPES ty_groups TYPE STANDARD TABLE OF ty_group WITH EMPTY KEY.

    "! A table type: kind standard, sorted or hashed (sorted set for a sorted table), its primary key unique or not,
    "! keys the components of the primary key in the order of the key, separated by blanks, each the name of a
    "! component in lower case, a-b for a component of a nested structure or table_line for the row; empty for the
    "! empty key. The row type is as in the sources: an elementary type, a structure (row_structure) or a table
    "! (row_table, its row of the tables). slots: the table is held in slots that never move (abap.SlotTableOf), not
    "! as rows next to each other (abap.TableOf). paged: a sorted table
    "! without slots that single rows go into by the key, held as rows next to each other in pages (abap.PagedTableOf).
    "! size: its INITIAL SIZE,
    "! 0 for none. pointed: a field symbol points into its rows (ASSIGNING), which a write through it must not change
    "! where they are a key of a sorted or hashed table. looped: a loop runs over it that a field symbol, a data reference
    "! or a parameter leads to, and the program changes a table whose rows hold it: it ends with its row. written: a table expression writes into its rows, or a field
    "! symbol or a data reference points into them whose slots pointer_slots decides by its uses, under the same check;
    "! pointed is set with it only where the pointer may be used after a change of the table.
    "!
    "! A table type with secondary keys has them in secondary, one behind the other, each
    "! its access, unique or not and its components, for the comparison of two types; it is held in slots. Behind it
    "! comes a row per secondary key: the table in the order of that key, a sorted or a hashed table of the same rows
    "! with the components of the key as its keys, base the row of the table type itself, number the number of the key
    "! from 1 and name its name. A source whose table is such a row is the table by that key.
    TYPES BEGIN OF ty_table.
      TYPES kind TYPE string.
      TYPES row_type TYPE string.
      TYPES row_length TYPE i.
      TYPES row_decimals TYPE i.
      TYPES row_structure TYPE i.
      TYPES row_table TYPE i.
      TYPES sorted TYPE abap_bool.
      TYPES unique TYPE abap_bool.
      TYPES keys TYPE string.
      TYPES slots TYPE abap_bool.
      TYPES looped TYPE abap_bool.
      TYPES paged TYPE abap_bool.
      TYPES size TYPE i.
      TYPES pointed TYPE abap_bool.
      TYPES written TYPE abap_bool.
      TYPES secondary TYPE string.
      TYPES base TYPE i.
      TYPES number TYPE i.
      TYPES name TYPE string.
    TYPES END OF ty_table.
    TYPES ty_tables TYPE STANDARD TABLE OF ty_table WITH EMPTY KEY.

    "! A control level of a LOOP AT, by which its statements AT and SUM name it: loop the number of the loop, table the
    "! row of the tables it runs over. path: the component that ends the key of the level, a-b for one of a nested
    "! structure, table_line for the row; "" for AT FIRST and AT LAST, which have no key. length: where a subfield ends
    "! the key, the characters or bytes of the component up to its end; 0 for the whole component. AT NEW and AT END OF
    "! the same component are one level.
    TYPES BEGIN OF ty_level.
      TYPES loop TYPE i.
      TYPES table TYPE i.
      TYPES path TYPE string.
      TYPES length TYPE i.
    TYPES END OF ty_level.
    TYPES ty_levels TYPE STANDARD TABLE OF ty_level WITH EMPTY KEY.

    "! The grouping of a LOOP AT … GROUP BY. table: the source of the table
    "! whose rows are grouped; outer: the grouping whose members are grouped again, LOOP AT GROUP … GROUP BY, 0 otherwise.
    "! rows: the statement that reads the rows, a loop or members with the option grouping, the only one the list
    "! otherwise of the group_loop runs, whose body moves the key into key, a variable, and gives it to group_add. keys: a
    "! row of the tables of kind group_key, whose row type is the type of the key and whose keys are what the groups are
    "! told apart and ordered by, the key without size and index, its components GROUP SIZE and GROUP INDEX ("" for none).
    "! order: ascending, descending or "". text: the order is AS TEXT. members: not set for WITHOUT MEMBERS. target: that of the group, 0 where the
    "! target of the rows takes the first member; with assigning a field symbol or a reference to the key, otherwise a
    "! variable that the list moves moves key into, its exceptions ending the program. start, leave: the lists that
    "! make the target of the rows initial before the first pass, and that of the group behind the loop, also by an EXIT;
    "! leave is 0 for FOR GROUPS. shared: a FOR runs over the members, maybe in a function in front of the loop, so that the
    "! table and the members of the current group are variables of the procedure, declared by a data with the option group.
    TYPES BEGIN OF ty_grouping.
      TYPES table TYPE i.
      TYPES outer TYPE i.
      TYPES rows TYPE i.
      TYPES key TYPE i.
      TYPES keys TYPE i.
      TYPES size TYPE string.
      TYPES index TYPE string.
      TYPES order TYPE string.
      TYPES text TYPE abap_bool.
      TYPES members TYPE abap_bool.
      TYPES target TYPE i.
      TYPES assigning TYPE abap_bool.
      TYPES moves TYPE i.
      TYPES start TYPE i.
      TYPES leave TYPE i.
      TYPES shared TYPE abap_bool.
    TYPES END OF ty_grouping.
    TYPES ty_groupings TYPE STANDARD TABLE OF ty_grouping WITH EMPTY KEY.

    "! A data reference type, REF TO the type type, length, decimals, structure (a row of the structures) and table (a
    "! row of the tables) say, as a source does. class: of an object reference, the row of the object_classes, whose
    "! attributes are the structure; 0 for a data reference.
    TYPES BEGIN OF ty_reference.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES structure TYPE i.
      TYPES table TYPE i.
      TYPES class TYPE i.
    TYPES END OF ty_reference.
    TYPES ty_references TYPE STANDARD TABLE OF ty_reference WITH EMPTY KEY.

    "! A class that the program has references to: key as the methods name it; node its ClassDefinition in the dump, file
    "! the row of its source; structure the row of the structures with its instance attributes as components, which are
    "! there once filled is set; reference the row of the references. created: the program creates objects of it; body
    "! then is the list that gives the attributes of the new object %me their start values, constructor the row of the class
    "! constructor to run before that, 0 for none. super: the row of the superclass, always in front of this one, 0 for
    "! none; root the row of the class of that chain that has none. numbered: of a root, each object of it holds the row of its
    "! class, which a dispatch and a cast read. tested: a cast or IS INSTANCE OF asks for the class; cast: a cast. The class OBJECT, without a node, is the root of all interfaces and of every class of
    "! a tree in which one has an interface, so that all references to them have one type. interface: the row is that of an
    "! interface, whose attributes lie in the objects of the classes that have it. handled: of a root, each object of it holds the
    "! handlers that SET HANDLER registers for it alone.
    TYPES BEGIN OF ty_object_class.
      TYPES key TYPE string.
      TYPES node TYPE i.
      TYPES file TYPE i.
      TYPES structure TYPE i.
      TYPES reference TYPE i.
      TYPES filled TYPE abap_bool.
      TYPES created TYPE abap_bool.
      TYPES constructor TYPE i.
      TYPES body TYPE i.
      TYPES super TYPE i.
      TYPES root TYPE i.
      TYPES numbered TYPE abap_bool.
      TYPES interface TYPE abap_bool.
      TYPES tested TYPE abap_bool.
      TYPES cast TYPE abap_bool.
      TYPES handled TYPE abap_bool.
    TYPES END OF ty_object_class.
    TYPES ty_object_classes TYPE STANDARD TABLE OF ty_object_class WITH EMPTY KEY.

    "! The absolute type name of each row of the object_classes, once a cast can raise CX_SY_MOVE_CAST_ERROR.
    TYPES ty_object_names TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    "! An object of the class member, a row of the object_classes, is one of the class or the interface class: of the classes
    "! that IS INSTANCE OF or a cast tests.
    TYPES BEGIN OF ty_instance.
      TYPES class TYPE i.
      TYPES member TYPE i.
    TYPES END OF ty_instance.
    TYPES ty_instances TYPE STANDARD TABLE OF ty_instance WITH EMPTY KEY.

    "! Where an attribute named through an interface reference lies in the objects of one class: structure the one of the
    "! interface, attribute the name of its component, class the row of the class of the object, component the name of the
    "! component of its structure. class is 0 for a key row that holds the attributes of the interface itself.
    TYPES BEGIN OF ty_attribute_place.
      TYPES structure TYPE i.
      TYPES attribute TYPE string.
      TYPES class TYPE i.
      TYPES component TYPE string.
    TYPES END OF ty_attribute_place.
    TYPES ty_attribute_places TYPE STANDARD TABLE OF ty_attribute_place WITH EMPTY KEY.

    "! The same of a static attribute of an interface, a row of the class_attributes: place the row of the class_attributes
    "! that holds it for the class.
    TYPES BEGIN OF ty_static_place.
      TYPES attribute TYPE i.
      TYPES class TYPE i.
      TYPES place TYPE i.
    TYPES END OF ty_static_place.
    TYPES ty_static_places TYPE STANDARD TABLE OF ty_static_place WITH EMPTY KEY.

    "! The calls of an instance method that subclasses can redefine, through references to one class: class the row of that
    "! class, name the method, upper case, method its row for the class itself, statement the first such call in the dump.
    "! only: the method that every call reaches, 0 where the class of the object decides or no method can be reached.
    TYPES BEGIN OF ty_dispatch.
      TYPES class TYPE i.
      TYPES name TYPE string.
      TYPES method TYPE i.
      TYPES statement TYPE i.
      TYPES only TYPE i.
    TYPES END OF ty_dispatch.
    TYPES ty_dispatches TYPE STANDARD TABLE OF ty_dispatch WITH EMPTY KEY.

    "! The method that the dispatch reaches for an object of the class, a row of the object_classes.
    TYPES BEGIN OF ty_dispatch_target.
      TYPES dispatch TYPE i.
      TYPES class TYPE i.
      TYPES method TYPE i.
    TYPES END OF ty_dispatch_target.
    TYPES ty_dispatch_targets TYPE SORTED TABLE OF ty_dispatch_target WITH UNIQUE KEY dispatch class.

    "! An enumerated type that the program uses: type as the sources and the components name it, enum12:i, with the
    "! kind of its base type behind the colon, whose length and decimals it has. A value of it is a value of the base
    "! type.
    TYPES BEGIN OF ty_enum.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
    TYPES END OF ty_enum.
    TYPES ty_enums TYPE STANDARD TABLE OF ty_enum WITH EMPTY KEY.

    "! A constant of the enumerated type type, the constants of a type one after the other: its name and its value, a
    "! literal of the sources, 0 for the initial value of the base type. A constant is read as the variable %enum12_3,
    "! the third of its type.
    TYPES BEGIN OF ty_enum_constant.
      TYPES type TYPE string.
      TYPES name TYPE string.
      TYPES value TYPE i.
    TYPES END OF ty_enum_constant.
    TYPES ty_enum_constants TYPE STANDARD TABLE OF ty_enum_constant WITH EMPTY KEY.

    "! An enumerated structure that the program reads, as the variable %enums12: the type of its components, the
    "! constants of the type in their order, and its structure, a row of the structures.
    TYPES BEGIN OF ty_enum_structure.
      TYPES type TYPE string.
      TYPES structure TYPE i.
    TYPES END OF ty_enum_structure.
    TYPES ty_enum_structures TYPE STANDARD TABLE OF ty_enum_structure WITH EMPTY KEY.

    "! A list of statements, by its first and last statement, 0 for an empty list.
    TYPES BEGIN OF ty_list.
      TYPES first TYPE i.
      TYPES last TYPE i.
    TYPES END OF ty_list.
    TYPES ty_lists TYPE STANDARD TABLE OF ty_list WITH EMPTY KEY.

    "! A method of a class, compiled because the root calls it, directly or through other methods.
    "! class and name: upper case. parameters: the first of the chain of its parameters but RETURNING, in
    "! the order of the definition, each a variable of the sources passed by reference; one passed by value that is no
    "! direct one is named %in_ and its name, a move at the beginning of body copies it into the variable of its name.
    "! preferred: the name of the PREFERRED PARAMETER, upper case. returning: the variable of its
    "! RETURNING parameter, 0 for none. body: the list of its statements; finish: the list that passes the values of
    "! the parameters passed by value back where no exception leaves it, 0 for none. object: of
    "! an instance method, the row of the references of its class, the type of me; 0 for a static method. A
    "! subroutine is a method without a class, program the object of its program. constructed: its class or a superclass has a class
    "! constructor, which the method runs first and before it copies its parameters. class is the one that implements the
    "! method, declared the one that declares it with its parameters: a redefinition has those of its superclass.
    "! abstract: it has no body. private: no subclass knows it. missing: a method of an interface that the class does not
    "! implement, ignore or fail as DEFAULT says. A method of an interface is named with it, LIF~M. raising: the keys of the
    "! classes behind RAISING, separated by commas, resumable those with RESUMABLE; exceptions: the names behind EXCEPTIONS,
    "! upper case, separated by commas. event: the method stands for RAISE EVENT of the event at that row of the events, with the
    "! parameters of the event, and calls its handlers; its name is RAISE and that of the event. raiser: of a static event the row
    "! of the object_classes whose methods raise it, for each such class there is a method. handlers: the number of rows of the
    "! handlers that its body knows already. asked: IS SUPPLIED asks for the RETURNING parameter, so that a call tells whether
    "! its result is requested. framed: each call has a frame (abap.Frame), which ends what still points at its data objects.
    TYPES BEGIN OF ty_method.
      TYPES class TYPE string.
      TYPES name TYPE string.
      TYPES program TYPE i.
      TYPES object TYPE i.
      TYPES parameters TYPE i.
      TYPES preferred TYPE string.
      TYPES returning TYPE i.
      TYPES body TYPE i.
      TYPES finish TYPE i.
      TYPES constructed TYPE abap_bool.
      TYPES declared TYPE string.
      TYPES abstract TYPE abap_bool.
      TYPES private TYPE abap_bool.
      TYPES missing TYPE string.
      TYPES raising TYPE string.
      TYPES resumable TYPE string.
      TYPES exceptions TYPE string.
      TYPES event TYPE i.
      TYPES raiser TYPE i.
      TYPES handlers TYPE i.
      TYPES asked TYPE abap_bool.
      TYPES framed TYPE abap_bool.
    TYPES END OF ty_method.
    TYPES ty_methods TYPE STANDARD TABLE OF ty_method WITH EMPTY KEY.

    "! An event that the program raises or has handlers for. key: the class or the interface that declares it, name upper case, of
    "! an interface with it, LIF~E; definition: its node in the dump, file the row of its source; class the row of the
    "! object_classes. static: CLASS-EVENTS. single: a SET HANDLER registers handlers for one object. lists: the number of lists
    "! of the session with the handlers for all objects and those of a static event.
    TYPES BEGIN OF ty_event.
      TYPES key TYPE string.
      TYPES name TYPE string.
      TYPES definition TYPE i.
      TYPES file TYPE i.
      TYPES class TYPE i.
      TYPES static TYPE abap_bool.
      TYPES single TYPE abap_bool.
      TYPES lists TYPE i.
    TYPES END OF ty_event.
    TYPES ty_events TYPE STANDARD TABLE OF ty_event WITH EMPTY KEY.

    "! A method that a SET HANDLER names: event a row of the events; key and name its class and its name, the class that declares
    "! an instance method and the one named with a static one; method its row, dispatch that of the dispatches or 0. class: of an
    "! instance method the row of the object_classes of key, 0 of a static one. of: the row of the class or interface behind OF.
    "! all: registered for all objects or of a static event, in the list with the number list, from 0.
    TYPES BEGIN OF ty_handler.
      TYPES event TYPE i.
      TYPES key TYPE string.
      TYPES name TYPE string.
      TYPES method TYPE i.
      TYPES dispatch TYPE i.
      TYPES class TYPE i.
      TYPES of TYPE i.
      TYPES all TYPE abap_bool.
      TYPES list TYPE i.
    TYPES END OF ty_handler.
    TYPES ty_handlers TYPE STANDARD TABLE OF ty_handler WITH EMPTY KEY.

    "! The lists of an event that an object of the class, or a method of it for a static event, calls, in the order of the rows:
    "! the handlers in list whose class behind OF is of, all of them with 0. Rows of one list follow each other. list is -1
    "! in the only row of a class that calls none.
    TYPES BEGIN OF ty_event_level.
      TYPES event TYPE i.
      TYPES class TYPE i.
      TYPES list TYPE i.
      TYPES of TYPE i.
    TYPES END OF ty_event_level.
    TYPES ty_event_levels TYPE STANDARD TABLE OF ty_event_level WITH EMPTY KEY.

    "! A class with static attributes that the program uses: name upper case; key as the methods name it; node its
    "! ClassDefinition in the dump, file the row of its source. constructor: the row of the class_constructors that using
    "! the class runs, -1 for none, 0 as long as it is not known. The data objects of a program whose subroutines another one
    "! calls are held in the same way: key PROGRAM and its name, node the root of its source.
    TYPES BEGIN OF ty_class_data.
      TYPES name TYPE string.
      TYPES key TYPE string.
      TYPES node TYPE i.
      TYPES file TYPE i.
      TYPES constructor TYPE i.
    TYPES END OF ty_class_data.
    TYPES ty_classes_data TYPE STANDARD TABLE OF ty_class_data WITH EMPTY KEY.

    "! A static attribute that the program uses, a constant that is no literal among them: class its row of class_data,
    "! token the one that declares it, which gives the order in the class, definition its row of the dump, body the
    "! list with its declaration. owner: of a static attribute of an interface, which each class that has the interface
    "! holds, the key of that class; of one named through an interface reference, which the class of the object holds, the
    "! key of the interface.
    TYPES BEGIN OF ty_class_attribute.
      TYPES class TYPE i.
      TYPES token TYPE i.
      TYPES definition TYPE i.
      TYPES body TYPE i.
      TYPES owner TYPE string.
    TYPES END OF ty_class_attribute.
    TYPES ty_class_attributes TYPE STANDARD TABLE OF ty_class_attribute WITH EMPTY KEY.

    "! A procedure that names a static attribute of the class: the row of the method, 0 for the blocks of the root, or
    "! the negative row of the class whose start values name it.
    TYPES BEGIN OF ty_class_use.
      TYPES procedure TYPE i.
      TYPES class TYPE i.
    TYPES END OF ty_class_use.
    TYPES ty_class_uses TYPE SORTED TABLE OF ty_class_use WITH UNIQUE KEY procedure class.

    "! A class constructor that the program can run: class the key of its class, method its row of the methods, super the
    "! row of the next superclass with a class constructor, which runs before it, 0 for none.
    TYPES BEGIN OF ty_class_constructor.
      TYPES class TYPE string.
      TYPES method TYPE i.
      TYPES super TYPE i.
    TYPES END OF ty_class_constructor.
    TYPES ty_class_constructors TYPE STANDARD TABLE OF ty_class_constructor WITH EMPTY KEY.

    "! A class constructor that the statement class_start with the index place runs, unless it has run before: constructor
    "! its row of the class_constructors, token the first use of the class, as they run in the order of the source.
    TYPES BEGIN OF ty_class_start.
      TYPES place TYPE i.
      TYPES token TYPE i.
      TYPES constructor TYPE i.
    TYPES END OF ty_class_start.
    TYPES ty_class_starts TYPE SORTED TABLE OF ty_class_start WITH UNIQUE KEY place token constructor.

    "! One root. kind: report or classrun. name: upper case. line_size: LINE-SIZE of REPORT, 0 when not given.
    "! blocks: of a report, the lists of the START-OF-SELECTION blocks in the order they run, the first one holding the
    "! statements before any event keyword; of a classrun (a class implementing IF_OO_ADT_CLASSRUN), one list, the
    "! body of IF_OO_ADT_CLASSRUN~MAIN. structures: the number of structured types, whose components are components.
    "! tables: the table types. methods: the methods the root calls. object_classes: the classes of its objects. loops: the number
    "! of LOOP ATs, levels: their control levels. slotted: the structured types whose Go fields lie in 8-byte slots,
    "! so that a group is a structure of its type in place: those with a
    "! group, the types of groups and the types compatible with one of them.
    TYPES BEGIN OF ty_exception_class.
      TYPES key TYPE string.
      TYPES super TYPE string.
    TYPES END OF ty_exception_class.
    TYPES ty_exception_classes TYPE STANDARD TABLE OF ty_exception_class WITH EMPTY KEY.

    TYPES BEGIN OF ty_ir.
      TYPES kind TYPE string.
      TYPES name TYPE string.
      TYPES line_size TYPE i.
      TYPES blocks TYPE ty_ids.
      TYPES lists TYPE ty_lists.
      TYPES statements TYPE ty_statements.
      TYPES branches TYPE ty_branches.
      TYPES conditions TYPE ty_conditions.
      TYPES sources TYPE ty_sources.
      TYPES expressions TYPE ty_expressions.
      TYPES structures TYPE i.
      TYPES components TYPE ty_components.
      TYPES groups TYPE ty_groups.
      TYPES tables TYPE ty_tables.
      TYPES references TYPE ty_references.
      TYPES enums TYPE ty_enums.
      TYPES enum_constants TYPE ty_enum_constants.
      TYPES enum_structures TYPE ty_enum_structures.
      TYPES arguments TYPE ty_arguments.
      TYPES methods TYPE ty_methods.
      TYPES object_classes TYPE ty_object_classes.
      TYPES instances TYPE ty_instances.
      TYPES object_names TYPE ty_object_names.
      TYPES attribute_places TYPE ty_attribute_places.
      TYPES static_places TYPE ty_static_places.
      TYPES dispatches TYPE ty_dispatches.
      TYPES dispatch_targets TYPE ty_dispatch_targets.
      TYPES class_data TYPE ty_classes_data.
      TYPES class_attributes TYPE ty_class_attributes.
      TYPES class_uses TYPE ty_class_uses.
      TYPES class_constructors TYPE ty_class_constructors.
      TYPES class_starts TYPE ty_class_starts.
      TYPES places TYPE i.
      TYPES loops TYPE i.
      TYPES levels TYPE ty_levels.
      TYPES groupings TYPE ty_groupings.
      TYPES slotted TYPE ty_ids.
      "! the exception classes by their keys, each with its superclass
      TYPES exception_classes TYPE ty_exception_classes.
      TYPES events TYPE ty_events.
      TYPES handlers TYPE ty_handlers.
      TYPES event_levels TYPE ty_event_levels.
    TYPES END OF ty_ir.

    "! A new empty list.
    CLASS-METHODS new_list
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Appends a statement to the end of a list.
    CLASS-METHODS append_statement
      IMPORTING list      TYPE i
                statement TYPE ty_statement
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    CLASS-METHODS add_source
      IMPORTING source    TYPE ty_source
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Adds a row to the conditions.
    CLASS-METHODS add_condition
      IMPORTING condition TYPE ty_condition
      CHANGING  ir        TYPE ty_ir
      RETURNING VALUE(id) TYPE i.

    "! Adds a row to the expressions.
    CLASS-METHODS add_expression
      IMPORTING expression TYPE ty_expression
      CHANGING  ir         TYPE ty_ir
      RETURNING VALUE(id)  TYPE i.

    "! Appends an argument to the chain that starts at first, which is set when the chain is empty (0).
    CLASS-METHODS append_argument
      IMPORTING source TYPE i
      CHANGING  ir     TYPE ty_ir
                first  TYPE i.

    "! Appends a branch to the chain that starts at first, which is set when the chain is empty (0).
    CLASS-METHODS append_branch
      IMPORTING branch TYPE ty_branch
      CHANGING  ir     TYPE ty_ir
                first  TYPE i.

    "! Raises rank to the calculation type the arithmetic expression at id asks for, as a rank (type_rank), f for **
    "! and the floating point functions, decfloat34 for round( ) and rescale( ); clears static for an operand that has
    "! its type at run time only (a subfield, a function, a CASE result) or of no rank. The exponent of ipow( ) and
    "! dec, prec and mode of round( ) and rescale( ) do not count: they are calculated on their own.
    CLASS-METHODS calculation_rank
      IMPORTING ir     TYPE ty_ir
                id     TYPE i
      CHANGING  rank   TYPE i
                static TYPE abap_bool.

    "! The calculation type a data type asks for as a rank: 1 i (also b, s, d, t, x and
    "! xstring), 2 int8, 3 p (also c, n and string), 4 f, 5 decfloat34 (also decfloat16); 0 for a type that is no
    "! operand of an arithmetic expression.
    CLASS-METHODS type_rank
      IMPORTING type        TYPE string
      RETURNING VALUE(rank) TYPE i.

    "! A component of a flat structure in its fragment view: fragment its
    "! number, from 1; class char (c, n, d and t), byte (x), p (every p a fragment of its own), bs (b and s) or the
    "! type for the others; component its position among the elementary components, from 1, nested structures
    "! flattened, with its name and type, of a reference table its row of the references; the name of a component of a nested structure is its path, s-b. size: the
    "! characters of a character-like and the bytes of a byte-like component, 0 for the others; offset: the
    "! characters or bytes of its fragment before it; position: its place in its fragment, from 1.
    TYPES BEGIN OF ty_leaf.
      TYPES fragment TYPE i.
      TYPES class TYPE string.
      TYPES component TYPE i.
      TYPES name TYPE string.
      TYPES type TYPE string.
      TYPES length TYPE i.
      TYPES decimals TYPE i.
      TYPES table TYPE i.
      TYPES size TYPE i.
      TYPES offset TYPE i.
      TYPES position TYPE i.
    TYPES END OF ty_leaf.
    TYPES ty_leaves TYPE STANDARD TABLE OF ty_leaf WITH EMPTY KEY.

    "! The elementary components of a structure, in their order, nested structures flattened, in its fragment view.
    "! Of a structure that is not flat the fragments say nothing.
    CLASS-METHODS leaves
      IMPORTING ir            TYPE ty_ir
                structure     TYPE i
      RETURNING VALUE(leaves) TYPE ty_leaves.

    "! Whether a structure is flat: no component of type string, xstring or table, at any depth.
    CLASS-METHODS is_flat
      IMPORTING ir          TYPE ty_ir
                structure   TYPE i
      RETURNING VALUE(flat) TYPE abap_bool.

    "! The key component path of the table at row table of the tables (a component, a-b for one of a nested
    "! structure, table_line for the row) as a component: its type, length, decimals, table and nested structure.
    "! structure is 0 where the path names nothing.
    CLASS-METHODS key_component
      IMPORTING ir               TYPE ty_ir
                table            TYPE i
                path             TYPE string
      RETURNING VALUE(component) TYPE ty_component.

    "! Whether a table with this source ends pointers into rows and loops when it goes: its rows, or those of a table in
    "! them, lie in slots, or a loop runs over it (looped). For a structure whether a table in it does.
    CLASS-METHODS ends_rows
      IMPORTING ir          TYPE ty_ir
                type        TYPE string
                table       TYPE i
                structure   TYPE i
      RETURNING VALUE(ends) TYPE abap_bool.

    "! Whether a value of the type type is or holds a reference, whose order ABAP leaves open: a structure, by its row
    "! structure, at any depth, a table, by its row table, in its rows.
    CLASS-METHODS holds_reference
      IMPORTING ir           TYPE ty_ir
                type         TYPE string
                structure    TYPE i
                table        TYPE i
      RETURNING VALUE(holds) TYPE abap_bool.

    "! Whether a structure has a table component, at any depth.
    CLASS-METHODS has_tables
      IMPORTING ir          TYPE ty_ir
                structure   TYPE i
      RETURNING VALUE(has)  TYPE abap_bool.

    "! The length in bytes of a structure and the alignment of its address, both as a component of another
    "! (abap.StructLength): each part at the next offset
    "! its alignment allows, a nested structure and the longest group or include that starts at a component laid out as
    "! the structure of its type, and the whole padded to a multiple of the strictest alignment of its parts.
    CLASS-METHODS layout
      IMPORTING ir        TYPE ty_ir
                structure TYPE i
      CHANGING  size      TYPE i
                align     TYPE i.

    "! The length in bytes and the alignment of a data object of an elementary type, a table or a data reference, as
    "! a component of a structure: a string, an xstring and a reference 8 bytes aligned to 4, a table 8 bytes aligned
    "! to 8.
    CLASS-METHODS element_layout
      IMPORTING type   TYPE string
                length TYPE i
      CHANGING  size   TYPE i
                align  TYPE i.

    "! The characters (or bytes) of a fragment of a structure, 0 for one it does not have.
    CLASS-METHODS fragment_size
      IMPORTING leaves      TYPE ty_leaves
                fragment    TYPE i
      RETURNING VALUE(size) TYPE i.

    "! Whether a source stands for an operand that is not compiled, which has a finding already.
    CLASS-METHODS is_invalid
      IMPORTING
        i_self TYPE zabap2g_ir=>ty_ir
        i_source TYPE i
      RETURNING
        VALUE(r_result) TYPE abap_bool.
    "! Holds a table type in slots, which never move.
    CLASS-METHODS set_slots
      IMPORTING
        i_table TYPE i
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir.
    "! Sets a source to an operand that is not compiled.
    CLASS-METHODS set_invalid
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir
        c_source TYPE i.
    "! Methods of zabap2g_lower return 0 for an operand that is not compiled. It becomes an invalid one.
    CLASS-METHODS take_missing_as_invalid
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir
        c_source TYPE i.
    "! A variable of the row type of a table type, which is not among the sources yet.
    CLASS-METHODS row_variable
      IMPORTING
        i_table TYPE zabap2g_ir=>ty_table
        i_name TYPE string
      RETURNING
        VALUE(r_result) TYPE zabap2g_ir=>ty_source.
    "! Adds a variable, and the number of the sources in front of it to its name, which is unique then.
    CLASS-METHODS add_variable
      IMPORTING
        i_source TYPE zabap2g_ir=>ty_source
      EXPORTING
        e_source TYPE i
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir.
    "! Adds a variable as add_variable does, and its declaration to a list.
    CLASS-METHODS declare
      IMPORTING
        i_list TYPE i
        i_source TYPE zabap2g_ir=>ty_source
      EXPORTING
        e_source TYPE i
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir.
    "! Whether the options of a statement have a word, or several that follow each other. The last one
    "! can also be the beginning of a longer word.
    CLASS-METHODS has_option
      IMPORTING
        i_statement TYPE zabap2g_ir=>ty_statement
        i_option    TYPE string
      RETURNING
        VALUE(r_result) TYPE abap_bool.

    "! Adds an argument of a kind to a statement.
    CLASS-METHODS add_argument
      IMPORTING
        i_source TYPE i
        i_kind TYPE string
      CHANGING
        c_self TYPE zabap2g_ir=>ty_ir
        c_statement TYPE zabap2g_ir=>ty_statement.

  PRIVATE SECTION.
    "! The elementary components of a structure, nested structures flattened, each with its name prefixed by prefix:
    "! name, type, length and decimals of a leaf, without its fragment.
    CLASS-METHODS flatten
      IMPORTING ir            TYPE ty_ir
                structure     TYPE i
                prefix        TYPE string
      RETURNING VALUE(leaves) TYPE ty_leaves.
ENDCLASS.

CLASS zabap2g_ir IMPLEMENTATION.
  METHOD new_list.
    DATA list TYPE ty_list.

    APPEND list TO ir-lists.
    id = lines( ir-lists ).
  ENDMETHOD.

  METHOD append_statement.
    DATA row TYPE ty_statement.
    DATA entry TYPE ty_list.
    DATA before TYPE ty_statement.

    row = statement.
    row-next = 0.
    APPEND row TO ir-statements.
    id = lines( ir-statements ).
    READ TABLE ir-lists INTO entry INDEX list.
    IF entry-last = 0.
      entry-first = id.
    ELSE.
      READ TABLE ir-statements INTO before INDEX entry-last.
      before-next = id.
      MODIFY ir-statements FROM before INDEX entry-last.
    ENDIF.
    entry-last = id.
    MODIFY ir-lists FROM entry INDEX list.
  ENDMETHOD.

  METHOD add_source.
    APPEND source TO ir-sources.
    id = lines( ir-sources ).
  ENDMETHOD.

  METHOD add_condition.
    APPEND condition TO ir-conditions.
    id = lines( ir-conditions ).
  ENDMETHOD.

  METHOD add_expression.
    APPEND expression TO ir-expressions.
    id = lines( ir-expressions ).
  ENDMETHOD.

  METHOD append_argument.
    DATA row TYPE ty_argument.
    DATA id TYPE i.
    DATA last TYPE i.
    DATA before TYPE ty_argument.

    row-source = source.
    row-next = 0.
    APPEND row TO ir-arguments.
    id = lines( ir-arguments ).
    IF first = 0.
      first = id.
      RETURN.
    ENDIF.
    last = first.
    READ TABLE ir-arguments INTO before INDEX last.
    WHILE before-next <> 0.
      last = before-next.
      READ TABLE ir-arguments INTO before INDEX last.
    ENDWHILE.
    before-next = id.
    MODIFY ir-arguments FROM before INDEX last.
  ENDMETHOD.

  METHOD append_branch.
    DATA row TYPE ty_branch.
    DATA id TYPE i.
    DATA last TYPE i.
    DATA before TYPE ty_branch.

    row = branch.
    row-next = 0.
    APPEND row TO ir-branches.
    id = lines( ir-branches ).
    IF first = 0.
      first = id.
      RETURN.
    ENDIF.
    last = first.
    READ TABLE ir-branches INTO before INDEX last.
    WHILE before-next <> 0.
      last = before-next.
      READ TABLE ir-branches INTO before INDEX last.
    ENDWHILE.
    before-next = id.
    MODIFY ir-branches FROM before INDEX last.
  ENDMETHOD.

  METHOD calculation_rank.
    DATA row TYPE ty_expression.
    DATA source TYPE ty_source.
    DATA operand TYPE i.
    DATA argument TYPE i.

    READ TABLE ir-expressions INTO row INDEX id.
    CASE row-kind.
      WHEN `operand`.
        READ TABLE ir-sources INTO source INDEX row-source.
        IF source-kind = `substring` OR source-kind = `function` OR source-kind = `result`.
          static = abap_false.
        ENDIF.
        operand = type_rank( source-type ).
        IF operand = 0.
          static = abap_false.
        ELSEIF operand > rank.
          rank = operand.
        ENDIF.
      WHEN `strlen` OR `numofchar` OR `charlen` OR `xstrlen` OR `lines`.
        " an operand of type i, the lowest rank
      WHEN `binary`.
        calculation_rank( EXPORTING ir = ir id = row-left CHANGING rank = rank static = static ).
        calculation_rank( EXPORTING ir = ir id = row-right CHANGING rank = rank static = static ).
        IF row-op = `**` AND rank < 4.
          rank = 4.
        ENDIF.
      WHEN `unary`.
        calculation_rank( EXPORTING ir = ir id = row-left CHANGING rank = rank static = static ).
        CASE row-op.
          WHEN `-` OR `abs` OR `sign` OR `ceil` OR `floor` OR `trunc` OR `frac`.
          WHEN OTHERS.
            IF rank < 4.
              rank = 4.
            ENDIF.
        ENDCASE.
      WHEN `ipow`.
        calculation_rank( EXPORTING ir = ir id = row-left CHANGING rank = rank static = static ).
      WHEN `round` OR `rescale`.
        calculation_rank( EXPORTING ir = ir id = row-left CHANGING rank = rank static = static ).
        rank = 5.
      WHEN `nmax` OR `nmin`.
        argument = row-left.
        WHILE argument <> 0.
          READ TABLE ir-expressions INTO row INDEX argument.
          calculation_rank( EXPORTING ir = ir id = row-left CHANGING rank = rank static = static ).
          argument = row-right.
        ENDWHILE.
      WHEN OTHERS.
        static = abap_false.
    ENDCASE.
  ENDMETHOD.

  METHOD type_rank.
    CASE type.
      WHEN `i` OR `b` OR `s` OR `d` OR `t` OR `x` OR `xstring`.
        rank = 1.
      WHEN `int8`.
        rank = 2.
      WHEN `p` OR `c` OR `n` OR `string`.
        rank = 3.
      WHEN `f`.
        rank = 4.
      WHEN `decfloat16` OR `decfloat34`.
        rank = 5.
      WHEN OTHERS.
        rank = 0.
    ENDCASE.
  ENDMETHOD.

  METHOD leaves.
    DATA flat TYPE ty_leaves.
    DATA leaf TYPE ty_leaf.
    DATA previous TYPE ty_leaf.
    DATA count TYPE i.

    flat = flatten( ir = ir structure = structure prefix = `` ).
    LOOP AT flat INTO leaf.
      count = count + 1.
      leaf-component = count.
      CASE leaf-type.
        WHEN `c` OR `n`.
          leaf-class = `char`.
          leaf-size = leaf-length.
        WHEN `d`.
          leaf-class = `char`.
          leaf-size = 8.
        WHEN `t`.
          leaf-class = `char`.
          leaf-size = 6.
        WHEN `x`.
          leaf-class = `byte`.
          leaf-size = leaf-length.
        WHEN `b` OR `s`.
          leaf-class = `bs`.
        WHEN OTHERS.
          leaf-class = leaf-type.
      ENDCASE.
      IF count > 1 AND previous-class = leaf-class AND leaf-class <> `p`.
        leaf-fragment = previous-fragment.
        leaf-offset = previous-offset + previous-size.
        leaf-position = previous-position + 1.
      ELSE.
        leaf-fragment = previous-fragment + 1.
        leaf-offset = 0.
        leaf-position = 1.
      ENDIF.
      APPEND leaf TO leaves.
      previous = leaf.
    ENDLOOP.
  ENDMETHOD.

  METHOD flatten.
    DATA component TYPE ty_component.
    DATA leaf TYPE ty_leaf.
    DATA inner TYPE ty_leaves.
    DATA name TYPE string.

    LOOP AT ir-components INTO component.
      IF component-structure = structure.
        name = prefix && component-name.
        IF component-type = `structure`.
          inner = flatten( ir = ir structure = component-nested prefix = |{ name }-| ).
          LOOP AT inner INTO leaf.
            APPEND leaf TO leaves.
          ENDLOOP.
        ELSE.
          CLEAR leaf.
          leaf-name = name.
          leaf-type = component-type.
          leaf-length = component-length.
          leaf-decimals = component-decimals.
          leaf-table = component-table.
          APPEND leaf TO leaves.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_flat.
    DATA component TYPE ty_component.

    flat = abap_true.
    LOOP AT ir-components INTO component.
      IF component-structure = structure AND ( component-type = `string` OR component-type = `xstring`
          OR component-type = `table` OR component-type = `dref` ).
        flat = abap_false.
      ENDIF.
      IF component-structure = structure AND component-type = `structure`
          AND is_flat( ir = ir structure = component-nested ) = abap_false.
        flat = abap_false.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD key_component.
    DATA entry TYPE ty_table.
    DATA names TYPE STANDARD TABLE OF string WITH EMPTY KEY.
    DATA name TYPE string.
    DATA structure TYPE i.
    DATA row TYPE ty_component.
    DATA found TYPE abap_bool.
    DATA pointee TYPE ty_reference.
    DATA kind TYPE string.
    DATA target TYPE i.

    CLEAR component.
    READ TABLE ir-tables INTO entry INDEX table.
    IF path = `table_line`.
      component-structure = -1.
      component-name = path.
      component-type = entry-row_type.
      component-length = entry-row_length.
      component-decimals = entry-row_decimals.
      component-nested = entry-row_structure.
      component-table = entry-row_table.
      RETURN.
    ENDIF.
    SPLIT path AT `-` INTO TABLE names.
    structure = entry-row_structure.
    kind = entry-row_type.
    target = entry-row_table.
    LOOP AT names INTO name.
      " table_line->*-attr and comp->*-attr: an attribute of the object that the reference points at
      IF name = `table_line`.
        CONTINUE.
      ENDIF.
      IF name = `>*` AND kind = `dref`.
        READ TABLE ir-references INTO pointee INDEX target.
        structure = pointee-structure.
        CONTINUE.
      ENDIF.
      found = abap_false.
      LOOP AT ir-components INTO row.
        IF row-structure = structure AND row-name = name.
          found = abap_true.
          EXIT.
        ENDIF.
      ENDLOOP.
      IF found = abap_false OR structure = 0.
        CLEAR component.
        RETURN.
      ENDIF.
      component = row.
      structure = row-nested.
      kind = row-type.
      target = row-table.
    ENDLOOP.
    component-name = path.
  ENDMETHOD.

  METHOD layout.
    DATA components TYPE ty_components.
    DATA component TYPE ty_component.
    DATA group TYPE ty_group.
    DATA span TYPE ty_group.
    DATA position TYPE i.
    DATA offset TYPE i.
    DATA part_size TYPE i.
    DATA part_align TYPE i.
    DATA padded TYPE i.

    LOOP AT ir-components INTO component.
      IF component-structure = structure.
        APPEND component TO components.
      ENDIF.
    ENDLOOP.
    offset = 0.
    align = 1.
    position = 1.
    WHILE position <= lines( components ).
      CLEAR span.
      LOOP AT ir-groups INTO group.
        IF group-structure = structure AND group-first = position AND group-count > span-count.
          span = group.
        ENDIF.
      ENDLOOP.
      part_size = 0.
      part_align = 1.
      IF span-count > 0.
        layout( EXPORTING ir = ir structure = span-nested CHANGING size = part_size align = part_align ).
        position = position + span-count.
      ELSE.
        READ TABLE components INTO component INDEX position.
        IF component-type = `structure`.
          layout( EXPORTING ir = ir structure = component-nested CHANGING size = part_size align = part_align ).
        ELSE.
          element_layout( EXPORTING type = component-type length = component-length
                          CHANGING size = part_size align = part_align ).
        ENDIF.
        position = position + 1.
      ENDIF.
      padded = 0.
      WHILE padded < offset.
        padded = padded + part_align.
      ENDWHILE.
      offset = padded + part_size.
      IF part_align > align.
        align = part_align.
      ENDIF.
    ENDWHILE.
    size = 0.
    WHILE size < offset.
      size = size + align.
    ENDWHILE.
  ENDMETHOD.

  METHOD element_layout.
    CASE type.
      WHEN `c` OR `n`.
        size = length + length.
        align = 2.
      WHEN `d`.
        size = 16.
        align = 2.
      WHEN `t`.
        size = 12.
        align = 2.
      WHEN `x` OR `p`.
        size = length.
        align = 1.
      WHEN `b`.
        size = 1.
        align = 1.
      WHEN `s`.
        size = 2.
        align = 2.
      WHEN `i`.
        size = 4.
        align = 4.
      WHEN `string` OR `xstring` OR `dref` OR `ref`.
        size = 8.
        align = 4.
      WHEN `decfloat34`.
        size = 16.
        align = 16.
      WHEN OTHERS.
        " int8, f, decfloat16, utclong and a table
        size = 8.
        align = 8.
    ENDCASE.
  ENDMETHOD.

  METHOD ends_rows.
    DATA row TYPE ty_table.
    DATA component TYPE ty_component.

    ends = abap_false.
    IF type = `table` AND table <> 0.
      READ TABLE ir-tables INTO row INDEX table.
      ends = row-slots.
      IF row-looped = abap_true.
        ends = abap_true.
      ENDIF.
      IF ends = abap_false.
        ends = ends_rows( ir = ir type = row-row_type table = row-row_table structure = row-row_structure ).
      ENDIF.
    ELSEIF type = `structure`.
      LOOP AT ir-components INTO component.
        IF component-structure = structure AND ends = abap_false.
          ends = ends_rows( ir = ir type = component-type table = component-table structure = component-nested ).
        ENDIF.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD holds_reference.
    DATA component TYPE ty_component.
    DATA entry TYPE ty_table.

    holds = abap_false.
    CASE type.
      WHEN `dref` OR `ref`.
        holds = abap_true.
      WHEN `structure`.
        LOOP AT ir-components INTO component.
          IF component-structure = structure AND holds_reference( ir = ir type = component-type
              structure = component-nested table = component-table ) = abap_true.
            holds = abap_true.
            RETURN.
          ENDIF.
        ENDLOOP.
      WHEN `table`.
        READ TABLE ir-tables INTO entry INDEX table.
        holds = holds_reference( ir = ir type = entry-row_type structure = entry-row_structure table = entry-row_table ).
    ENDCASE.
  ENDMETHOD.

  METHOD has_tables.
    DATA component TYPE ty_component.

    has = abap_false.
    LOOP AT ir-components INTO component.
      IF component-structure = structure AND component-type = `table`.
        has = abap_true.
      ENDIF.
      IF component-structure = structure AND component-type = `structure`
          AND has_tables( ir = ir structure = component-nested ) = abap_true.
        has = abap_true.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD fragment_size.
    DATA leaf TYPE ty_leaf.

    size = 0.
    LOOP AT leaves INTO leaf.
      IF leaf-fragment = fragment.
        size = size + leaf-size.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_invalid.
    IF i_source <> 0.
      r_result = xsdbool( i_self-sources[ i_source ]-kind = `invalid` ).
    ENDIF.
  ENDMETHOD.

  METHOD set_slots.
    c_self-tables[ i_table ]-slots = abap_true.
  ENDMETHOD.

  METHOD set_invalid.
    DATA(l_source) = VALUE zabap2g_ir=>ty_source( kind = `invalid` ).
    c_source = zabap2g_ir=>add_source( EXPORTING source = l_source CHANGING ir = c_self ).
  ENDMETHOD.

  METHOD take_missing_as_invalid.
    IF c_source = 0.
      zabap2g_ir=>set_invalid( CHANGING c_self = c_self c_source = c_source ).
    ENDIF.
  ENDMETHOD.

  METHOD row_variable.
    r_result = VALUE #(
      kind = `variable`
      type = i_table-row_type
      length = i_table-row_length
      decimals = i_table-row_decimals
      name = i_name
      structure = i_table-row_structure
      table = i_table-row_table
    ).
  ENDMETHOD.

  METHOD add_variable.
    DATA(l_source) = i_source.
    l_source-name = |{ i_source-name }{ lines( c_self-sources ) }|.
    e_source = zabap2g_ir=>add_source( EXPORTING source = l_source CHANGING ir = c_self ).
  ENDMETHOD.

  METHOD declare.
    zabap2g_ir=>add_variable( EXPORTING i_source = i_source IMPORTING e_source = e_source CHANGING c_self = c_self ).
    DATA(l_declaration) = VALUE zabap2g_ir=>ty_statement( kind = `data` variable = e_source ).
    zabap2g_ir=>append_statement( EXPORTING list = i_list statement = l_declaration CHANGING ir = c_self ).
  ENDMETHOD.

  METHOD has_option.
    DATA(l_position) = find( val = i_statement-options sub = | { i_option }| ).
    r_result = xsdbool( l_position >= 0 ).
  ENDMETHOD.

  METHOD add_argument.
    zabap2g_ir=>append_argument( EXPORTING source = i_source CHANGING ir = c_self first = c_statement-arguments ).
    DATA(l_last) = lines( c_self-arguments ).
    c_self-arguments[ l_last ]-kind = i_kind.
  ENDMETHOD.
ENDCLASS.
