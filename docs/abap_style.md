# ABAP style

**Set 2026-12-30.** How we write ABAP, in any project. What holds for the compiler of abap2go only is in [compiler_style.md](compiler_style.md).

The test of every rule is the same: **someone who knows ABAP, but not this program, understands a method on first reading.**

What is not said here is as in [Clean ABAP](https://github.com/SAP/styleguides/blob/main/clean-abap/CleanABAP.md). The guide differs from it on
purpose:
- variables, parameters and types have a prefix, and components of the own class are written with `me->` or the name of the class, so that no
  name hides another ([Names](#names))
- errors are values, not exceptions ([Errors](#errors))
- data is a structure with static methods, and an object needs a reason ([Classes](#classes))
- there is no inheritance ([Classes](#classes))
- conversions are written ([Language](#language))
- the layout is that of a formatter, with calls indented in blocks and not behind their parenthesis ([Layout](#layout))

In the examples, `zshop_` stands for the prefix of the project.

## Language

- **Modern ABAP**: inline declarations, constructor expressions, table expressions, `xsdbool`, method calls as conditions, objects
  and interfaces.
- A variable is declared where it gets its value, with `DATA(l_row)`. There is no block of `DATA` at the top of a method.
- **No implicit conversions.** Where the types of source and target differ, the conversion is written: `EXACT` where a value could be lost,
  `CONV` where that is impossible or intended. This holds for assignments, components in `VALUE`, parameters, comparisons and calculations.
  Not written are a literal that fits its target, a value in a string template, and `abap_true` and `abap_false`.
- **Dates and times are calculated with as they are**: `l_date + 1`, `l_date - 7` and `l_end - l_start`, in days or seconds, also assigned to a date or
  time again. ABAP converts them for this purpose. A time starts again at midnight, and the day that has passed is lost.
- **No chained statements**: no colon, one statement for each declaration (`TYPES BEGIN OF t_item.`, `TYPES price TYPE i.`).
- `abap_bool`, `abap_true` and `abap_false` are the built-in ones. A class does not declare its own.
- A flag is tested by itself where it can be: `IF me->order->has_items( ).`, not `= abap_true`.
- `me->items[ id = l_id ]` for a row that must exist. `READ TABLE` with `sy-subrc` for one that may be missing ([Errors](#errors)).

## Classes

- **A class has one subject**, which its name says. A class of more than about 1,000 lines has more than one.
- **Data is a structure, and its class has the methods for it**, as in Go. The structure is the type `t_self` of the class. The methods are static and
  get it as a parameter: `i_self` if they only read it, `c_self` if they change it. So the signature and the call show what changes:

```abap
CLASS zshop_order DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  TYPES BEGIN OF t_item.
    TYPES id    TYPE i.
    TYPES price TYPE i.
  TYPES END OF t_item.
  TYPES t_items TYPE STANDARD TABLE OF zshop_order=>t_item WITH EMPTY KEY.
  TYPES BEGIN OF t_self.
    TYPES customer TYPE string.
    TYPES items    TYPE zshop_order=>t_items.
  TYPES END OF t_self.
  CLASS-METHODS total
    IMPORTING
      i_self TYPE zshop_order=>t_self
    RETURNING
      VALUE(r_result) TYPE i.
  CLASS-METHODS add_item
    IMPORTING
      i_item TYPE zshop_order=>t_item
    CHANGING
      c_self TYPE zshop_order=>t_self.
ENDCLASS.
```

```abap
zshop_order=>add_item(
  EXPORTING
    i_item = l_item
  CHANGING
    c_self = l_order
).
DATA(l_total) = zshop_order=>total( l_order ).
```

- **Everyone may read the components, but only the methods of the class change them.** This is a convention, ABAP does not check it.
- **What a call changes is not passed to it a second time.** An argument is never a part of the variable passed as `c_self`, also not through a field
  symbol or a reference. ABAP passes references, so it would change while the method runs. It is copied to a variable first:

```abap
DATA(l_item) = l_order-items[ 1 ].
zshop_order=>add_item(
  EXPORTING
    i_item = l_item
  CHANGING
    c_self = l_order
).
```

- The same holds for a method that changes attributes of its object: the ones it changes are not passed to it.
- **Parameters are passed by reference.** `VALUE(i_item)` is only for a method whose callers do not follow this guide.
- **What a call returns never goes into a variable that is passed to it as `IMPORTING`**, as clearing the result would clear the input.
- A method checks everything that can fail before it changes `c_self`, so that after an error the structure is as before.
- **An object needs a reason.** Start with a structure and static methods. An object is only for:
  - a method that is chosen at run time: callers treat several kinds alike, or a test puts a double in the place of the outside world. Only an object
    can implement an interface. One that stands for a kind of data holds a copy of the structure, not a reference to it.
  - a framework that demands one, such as a handler of its events.
  - a value of a closed set, so that ABAP checks its type ([Data](#data)).
  - something that many methods add to, such as a log or the text being written: `me->code->add( l_line ).` is one line, a call with `c_self` is six.
  - an error ([Errors](#errors)).
- **Only the outside world gets a test double**: the database, files, the clock, the network, the user. It is behind an interface. A test of
  anything else runs its real code.
- **A calculation does not read or write the outside world.** It gets its data as parameters: first read, then calculate, then write. Where the
  calculation decides what has to be read, it gets the object that reads as a parameter, typed with the interface.
- **An object gets the objects it works with once, in its constructor.** They are not passed from method to method. A method takes only what is
  special to the call.
- **Many of a thing are a table of its structure**, and many of different kinds a table of references to their interface:

```abap
DATA l_orders   TYPE STANDARD TABLE OF zshop_order=>t_self WITH EMPTY KEY.
DATA l_payments TYPE STANDARD TABLE OF REF TO zshop_payment WITH EMPTY KEY.
APPEND NEW zshop_card_payment( l_card ) TO l_payments.
```

- **An interface has only methods and types**, no attributes. It either asks or commands. Code that only reads an object that others change gets an interface
  that only asks.
- **One class for each kind of thing.** Where the kinds are treated alike, a new kind is a new class and one line where the kinds are told apart,
  not a branch in a method that knows all of them.
- **No inheritance.** Every class is `FINAL` and has no superclass. What several classes share is a structure or an object they hold. Where a
  framework demands a superclass, the class that has it only passes calls on to our own classes.
- **No events of our own**: no `EVENTS`, `CLASS-EVENTS` or `RAISE EVENT`. They do not say who is called, or in which order. An object that has to tell
  others something holds references to them, typed with an interface, and calls their method. The events of a framework, such as a double click in
  SALV, are handled with `SET HANDLER`. The class that handles them only passes them on to our own classes.
- **Static attributes are always written with their class**, also inside it: `zshop_order=>count`, never `count` or `me->count`. No `STATICS`.
- **The result of a static method depends on its parameters alone.** It uses no static attributes. What needs more is a method of an object, but
  for a method `create` of a class whose objects cannot always be created ([Errors](#errors)), and `from_code` of a closed set of values
  ([Data](#data)).
- Attributes of an object are private, or `READ-ONLY` where others read them.

## Methods

- **A method does one thing at one level.** One that handles a request reads it, checks it and builds the answer by calling three others.
- It has at most 100 lines. The layout takes many of them, such as one for each argument of a longer call.
- A comment that heads a part of a method is usually the name of a method still to be written.
- At most three levels of nesting. Leave early with `RETURN` or `CONTINUE` rather than nest.
- At most four parameters. More are a structure, or an object that is missing.
- `RETURNING` for the result of a method that cannot fail, `EXPORTING` for one that can ([Errors](#errors)). `CHANGING` is for `c_self`, and rare
  otherwise.

## Data

- **A field means one thing.** Where the meaning of a component depends on a kind, each kind has a type of its own.
- **A closed set of values is a class with one object for each value**, not a string and not an enumerated type, which ABAP 7.50 does not have. Nobody
  else can create an object of it, so a misspelt name and any other value are syntax errors:

```abap
CLASS zshop_payment_kind DEFINITION PUBLIC FINAL CREATE PRIVATE.
PUBLIC SECTION.
  CLASS-DATA card    TYPE REF TO zshop_payment_kind READ-ONLY.
  CLASS-DATA invoice TYPE REF TO zshop_payment_kind READ-ONLY.
  DATA code TYPE string READ-ONLY.
  CLASS-METHODS class_constructor.
  METHODS constructor IMPORTING i_code TYPE string.
ENDCLASS.

CLASS zshop_payment_kind IMPLEMENTATION.
  METHOD class_constructor.
    zshop_payment_kind=>card = NEW zshop_payment_kind( `card` ).
    zshop_payment_kind=>invoice = NEW zshop_payment_kind( `invoice` ).
  ENDMETHOD.

  METHOD constructor.
    me->code = i_code.
  ENDMETHOD.
ENDCLASS.
```

- The values are told apart with `CASE`, `IF` or `COND`. `SWITCH` takes only constants. A `CASE` ends with `WHEN OTHERS` and an `ASSERT`, as a reference
  can also be initial.
- What is stored, sorted or sent to others is the `code`, not the reference. A static method `from_code` finds the object for a code, and returns
  `e_error` if there is none.
- **Constants are for values that others define**, such as the types of a message. They are in a class of their own, not in an interface.
- **Two structures are the same if they are defined the same way**: the same names and types in the same order. The name of the type does not matter.
- **Structures that are not the same are never assigned to or compared with each other.** ABAP does both by position, not by name, and may cut off
  or move values without a word.
- **A conversion of a structure gives every component of the target a value.** `CORRESPONDING` alone is enough where each of them has a component of the
  same name and type in the source, in whatever order. Otherwise `VALUE` names the rest, also what stays initial, and those whose types differ:

```abap
l_order = CORRESPONDING #( l_line ).
l_line = VALUE #( BASE CORRESPONDING #( l_order ) position = 1 ).
```

- **A `VALUE` that builds a new structure names only what is not initial**: `VALUE #( id = 1 )`. One that copies several components of another
  structure is a conversion and starts with `BASE CORRESPONDING`.
- **A property is a component**, not a word looked for in a string of options.
- No setting that changes how a later call works. It is a parameter of that call, or a method with a name of its own.

## Names

- Whole words in the language of the reader.
- A method is a verb with its object (`add_item`), or a question if it returns a flag (`is_paid`, `has_items`). A method that only returns
  something has the name of what it returns (`total`).
- **Nothing hides anything else**: every name says where it comes from.

| Name | Written |
|---|---|
| local variable, reference or constant | `l_item` |
| field symbol | `<l_item>` |
| the structure that the methods of a class are for | `t_self`, as a parameter `i_self` or `c_self`, the first behind its keyword |
| parameter: `IMPORTING`, `EXPORTING`, `CHANGING`, `RETURNING` | `i_item`, `e_text`, `c_lines`, `r_result` |
| type of a class | `zshop_order=>t_item`, always with the class, also inside it and in its definition. Only its own `TYPES` statement has `t_item` alone |
| type declared in a method | `t_item` |
| attribute of an object | `me->items`, always with `me->`, no prefix |
| static attribute or constant of a class | `zshop_order=>max_items`, always with the class, also inside it |
| method of the same object | `me->add_item( … )` |
| static method | `zshop_text=>quoted( … )`, always with the class, also inside it |

- **No attribute or constant of a class starts with one of these prefixes**, so that nothing local can hide it.
- A parameter is named like the attribute it fills, with its prefix: `me->order = i_order`.
- ABAP ignores case, so case carries no meaning: words are separated by underscores, and the source is in lower case except for keywords.
- **The namespace first, then what it is**: `zshop_order`. Nothing says that a class is a class. Interfaces and classes share their names, so
  an interface has the general name (`zshop_payment`) and its classes the specific ones (`zshop_card_payment`).
- A class is a noun, an interface what its classes have in common.

## Layout

**There is one format, and a tool decides it**: the rule `block_indentation` of abaplint with the option `fullFormat`. Its quick fix rewrites the
source, so nobody formats by hand or discusses layout. The line breaks somebody typed do not matter, except at comments. The other layout rules
of abaplint are off, as some contradict it. Only `line_length` stays on, with 100. This section says what the format looks like. Where the two differ, the tool is right.

```abap
DATA(l_discount) = me->discount( i_customer = l_customer i_date = l_date ).
me->calculator->total(
  EXPORTING
    i_order    = l_order
    i_discount = l_discount
  IMPORTING
    e_total = DATA(l_total)
    e_error = DATA(l_error)
).
```

- **A statement is on one line if it has at most 100 characters**, with its indentation. A longer one is split at its clauses, at `AND` and `OR`, in
  front of the operators of a calculation, and in its lists.
- **A list is on one line if it has at most 60 characters**: arguments, components, rows, and what is in the brackets of `COND`, `SWITCH` and
  `REDUCE`. In a longer one each part has a line of its own. This holds for the parameters in the definition of a method, too.
- **More than one of the words like `EXPORTING` and `IMPORTING` are never on one line.** Each is alone on its line, with its parameters below.
- **A block is indented by one step of two blanks**, never by the position of a parenthesis or a word. The other lines of a statement are, too, and
  by two steps if the statement opens a block, so that a condition does not run into the code below it:

```abap
IF l_order_customer = l_invoice_customer
    AND l_order_currency = l_invoice_currency
    AND l_order_total = l_invoice_total.
  l_matches = abap_true.
ENDIF.
```

- The closing `)` is at the start of a line, in the column where the line with its opening `(` starts. A chain of calls goes on behind it:

```abap
l_text = me->reader( i_name = l_name )->text(
  i_from      = l_first_position
  i_to        = l_last_position
  i_separator = l_separator
).
```

- Constructor expressions are blocks in the same way:

```abap
DATA(l_text) = COND string(
  WHEN l_count = 0 THEN `none`
  WHEN l_count = 1 THEN `one`
  ELSE `many`
).
DATA(l_name) = SWITCH string( l_count WHEN 0 THEN `none` ELSE `many` ).
DATA(l_total) = REDUCE i(
  INIT l_sum = 0
  FOR l_item IN l_items
  WHERE ( price > 1 )
  NEXT l_sum = l_sum + l_item-price
).
DATA(l_items) = VALUE zshop_order=>t_items(
  ( id = 1 price = 2 )
  ( id = 2 price = 3 )
  ( id = 3 price = 5 )
).
```

- **A branch or section is in the column of the statement it belongs to**: `WHEN` of `CASE`, `CATCH` of `TRY`, `ELSE` of `IF`, and `PUBLIC SECTION`
  of `CLASS`.

```abap
CASE l_kind.
WHEN zshop_payment_kind=>card.
  l_fee = 2.
WHEN zshop_payment_kind=>invoice.
  l_fee = 0.
WHEN OTHERS.
  ASSERT `unknown kind of payment` = ``.
ENDCASE.
```

- **In consecutive lines these are in one column**: the `=` of arguments and components, `TYPE` and `VALUE` of declarations with the same keyword,
  `TYPE` of the parameters of a method, and comments behind the code. Everywhere else there is one blank, also in assignments. An empty line, a
  comment or something with more than one line ends the column.

```abap
TYPES BEGIN OF t_item.
  TYPES id    TYPE i.
  TYPES price TYPE i.
TYPES END OF t_item.
CONSTANTS max_items TYPE i      VALUE 10.
CONSTANTS currency  TYPE string VALUE `EUR`.
METHODS find
  IMPORTING
    i_id       TYPE i
    i_customer TYPE string
  EXPORTING
    e_item  TYPE zshop_order=>t_item
    e_error TYPE REF TO zshop_error.
```

- **A declaration or parameter that is too long is split in front of its additions**, such as `WITH … KEY`, `VALUE`, `READ-ONLY`, `DEFAULT` and
  `OPTIONAL`. `TYPE` stays behind the name. The blanks of a column count for the length of the line.

```abap
TYPES t_items TYPE STANDARD TABLE OF zshop_order=>t_item
  WITH NON-UNIQUE KEY id
  WITH NON-UNIQUE SORTED KEY by_price COMPONENTS price id.
```

- There is one empty line between methods, and at most one anywhere else. Comments start with `"`.

What the tool does not decide:
- **Constructor expressions are not nested.** The result of the inner one gets a name first. Allowed inside a call or another constructor expression
  are only `CONV`, `EXACT`, `CORRESPONDING`, `REF` and `CAST`, and any constructor expression directly behind `BASE`. The rows of a table are not nested.

```abap
DATA(l_address) = VALUE zshop_order=>t_address( city = l_city ).
l_order = VALUE #( id = 1 address = l_address ).
DATA(l_count) = COND i( WHEN l_is_empty = abap_true THEN 1 ELSE 2 ).
me->add( l_count ).
```

- **A call inside another call or constructor expression has at most one argument.** Otherwise its result gets a name first.
- **What is inside something else is on one line**: an expression that may be nested, and a call in a string template or a condition. If the tool
  splits it, its result gets a name first.
- **Comments and literals are not split by the tool.** They are kept within the 100 characters by hand.

## Errors

As in Go: **an error that can be expected is a value, and a bug ends the program.** We raise no exceptions.

**An error that can be expected** is returned in `e_error`, the last `EXPORTING` parameter, a reference to the error class of the project. The
caller takes it and tests it in the next statement. A method that cannot fail has `RETURNING` instead, so the signature tells the two apart.

```abap
me->read(
  EXPORTING
    i_name = l_name
  IMPORTING
    e_text  = DATA(l_text)
    e_error = DATA(l_error)
).
IF l_error IS BOUND.
  e_error = l_error->wrap( |reading { l_name }| ).
  RETURN.
ENDIF.
```

**A bug** ends the program with `ASSERT`: with the condition that must hold, or with a message where no branch should lead, as a message is never
equal to the empty text. In a dialog or a service this ends the whole session or request. That is intended: a program that goes on
after a bug writes wrong data.

```abap
ASSERT l_count = 1.
ASSERT |unknown kind { l_kind }| = ||.
```

**An exception of a library** is caught where the library is called, and returned as `e_error`.

```abap
TRY.
  e_bytes = cl_abap_conv_codepage=>create_out( )->convert( i_text ).
CATCH cx_sy_conversion_codepage INTO DATA(l_exception).
  e_error = zshop_error=>from( l_exception ).
ENDTRY.
```

**A classic exception** is the same: the call lists all of them, and the next statement looks at `sy-subrc`.

```abap
CALL FUNCTION 'Z_SHOP_READ_PRICE'
  EXPORTING
    i_item = i_item
  IMPORTING
    e_price = e_price
  EXCEPTIONS
    not_found = 1
    OTHERS    = 2.
IF sy-subrc <> 0.
  e_error = zshop_error=>with_text( |no price for { i_item }: { sy-subrc }| ).
  RETURN.
ENDIF.
```

- **What happens in normal operation is a result, not an error.** A search that finds nothing returns `e_found`, without a text.
- **An error is an object because it is passed on so often**: `l_error->wrap( … )` is one line. It never changes, `wrap` returns a new one.
- **A framework that expects an exception gets one.** Where an interface we implement declares `RAISING`, its method calls ours, and raises the
  exception of the framework as its last step if there is an `l_error`. Nothing else raises.
- `EXPORTING` parameters are cleared first, as they may still hold what the caller had in them.
- What can fail while a structure is built is a static method `create` with `e_self` and `e_error`.
- A constructor cannot return an error. A class whose objects cannot always be created has a static method `create` with `e_error`.
- A row that may be missing is read with `READ TABLE` and `sy-subrc`. `OPTIONAL` is only for a row whose initial value is the wanted default.

## Comments

- A comment says **why**: a rule of ABAP that surprises, a decision, a measurement. What the code does is said by its names.
- ABAP Doc for a class and its public methods: one or two sentences. A comment that has to explain a component for each kind shows
  that a type is missing.
- A comment names nothing that no longer exists, and has no history. That is what git is for.

## Speed

Readable code comes first. It is made less readable only where a measurement of the whole program shows that it has to be.

## Not covered yet

Database access, and how unit tests are written.
