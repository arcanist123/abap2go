# ABAP style

**Set 2026-12-30.** How we write ABAP, in any project. What holds for the compiler of abap2go only is in [compiler_style.md](compiler_style.md).

The test of every rule is the same: **someone who knows ABAP, but not this program, understands a method on first reading.**

What is not said here is as in [Clean ABAP](https://github.com/SAP/styleguides/blob/main/clean-abap/CleanABAP.md). The guide differs from it on
purpose:
- variables, parameters and types have a prefix, and components of the own class are written with `me->` or the name of the class, so that no
  name hides another ([Names](#names))
- errors are values, not exceptions ([Errors](#errors))
- there is no inheritance ([Classes](#classes))
- conversions are written ([Language](#language))
- calls are indented in blocks, not behind their parenthesis ([Layout](#layout))

In the examples, `zshop_` stands for the prefix of the project.

## Language

- **Modern ABAP**: inline declarations, constructor expressions, table expressions, `xsdbool`, method calls as conditions, enumerated types,
  objects and interfaces.
- A variable is declared where it gets its value, with `DATA(l_row)` or `FINAL(l_row)`. There is no block of `DATA` at the top of a method.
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
- **What belongs together is an object, not a list of parameters.** A class gets the objects it works with once, in its constructor. A method
  takes only what is special to the call.
- **One class for each kind of thing.** A new kind is a new class and one line where the kinds are told apart, not a branch in a method that
  knows all of them.
- **No inheritance.** Every class is `FINAL` and has no superclass. Where callers treat several classes alike, these implement an interface, and what
  they share is an object they hold. Where a framework demands a superclass, the class that has it only passes calls on to our own classes.
- **Static attributes are always written with their class**, also inside it: `zshop_order=>count`, never `count` or `me->count`. No `STATICS`.
- A static method is only for a function without state, whose result depends on its parameters alone. Everything else is a method of an object, but
  for a method `create` of a class whose objects cannot always be created ([Errors](#errors)).
- Attributes are private, or `READ-ONLY` where others read them.

## Methods

- **A method does one thing at one level.** One that handles a request reads it, checks it and builds the answer by calling three others.
- It fits on a screen: about 30 lines, and 60 only for a plain `CASE` over kinds. A comment that heads a part of a method is usually the name
  of a method still to be written.
- At most three levels of nesting. Leave early with `RETURN` or `CONTINUE` rather than nest.
- At most four parameters. More are a structure, or an object that is missing.
- `RETURNING` for the result of a method that cannot fail, `EXPORTING` for one that can ([Errors](#errors)). `CHANGING` is rare.

## Data

- **A field means one thing.** Where the meaning of a component depends on a kind, each kind has a type of its own.
- **A closed set of values is an enumerated type**, not a string: a misspelt name is then a syntax error.
- **Two structures are the same if they are defined the same way**: the same names and types in the same order. The name of the type does not matter.
- **Structures that are not the same are never assigned to or compared with each other.** ABAP does both by position, not by name, and may cut off
  or move values without a word.
- **A conversion of a structure gives every component of the target a value.** `CORRESPONDING` alone is enough where each of them has a component of the
  same name and type in the source, in whatever order. Otherwise `VALUE` names the rest, and those whose types differ:

```abap
l_order = CORRESPONDING #( l_line ).
l_line = VALUE #(
  BASE CORRESPONDING #( l_order )
  position = 1
).
```

- **A `VALUE` of a structure names all components or has a `BASE`**, so that a component added to the type later is noticed wherever one is built. That the
  rest stays initial is written, too, like `..Default::default()` in Rust. `VALUE #( )` alone is the initial structure.

```abap
l_order = VALUE #( id = 1 price = 2 ).
l_order = VALUE #( BASE VALUE #( ) id = 1 ).
l_order = VALUE #( BASE l_other id = 1 ).
```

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
| parameter: `IMPORTING`, `EXPORTING`, `CHANGING`, `RETURNING` | `i_item`, `e_text`, `c_lines`, `r_result` |
| type of a class | `zshop_order=>t_item`, always with the class, also inside it and in its definition. Only its own `TYPES` statement has `t_item` alone |
| type declared in a method | `t_item` |
| attribute of an object | `me->items`, always with `me->`, no prefix |
| static attribute, constant or enumerated constant of a class | `zshop_order=>max_items`, always with the class, also inside it |
| method of the same object | `me->add_item( … )` |
| static method | `zshop_text=>quoted( … )`, always with the class, also inside it |

- **No attribute or constant of a class starts with one of these prefixes**, so that nothing local can hide it.
- A parameter is named like the attribute it fills, with its prefix: `me->order = i_order`.
- ABAP ignores case, so case carries no meaning: words are separated by underscores, and the source is in lower case except for keywords.
- **The namespace first, then what it is**: `zshop_order`. Nothing says that a class is a class. Interfaces and classes share their names, so
  an interface has the general name (`zshop_payment`) and its classes the specific ones (`zshop_card_payment`).
- A class is a noun, an interface what its classes have in common.

## Layout

The source is read from top to bottom, not from left to right. What does not fit on one line is a block, and so is
every call with several arguments.

```abap
DATA(l_discount) = me->discount(
  i_customer = l_customer
  i_date = l_date
).
me->calculator->total(
  EXPORTING
    i_order = l_order
    i_discount = l_discount
  IMPORTING
    e_total = DATA(l_total)
    e_error = DATA(l_error)
).
```

- **A call with several arguments is never on one line**: each argument has a line of its own, however short the call is. This holds for methods,
  `NEW` of a class and built-in functions, and for the parameters in the definition of a method. A call with one argument or none is on one line
  if it fits.
- **A block is indented by one step of two blanks**, never by the position of a parenthesis or a word. A longer name then moves no other line.
- The closing `)` is at the start of a line, in the column where the line with its opening `(` starts. A chain of calls goes on behind it:

```abap
l_text = me->reader(
  i_name = l_name
)->text(
  i_from = 1
  i_to = 2
).
```

- **Constructor expressions that do not fit on one line are blocks in the same way.** Several components may share a line if the whole
  expression or row fits on it: `VALUE #( id = 1 price = 2 )`. In a block, each component, row, `WHEN`, `ELSE`, `INIT`, `FOR`, `WHERE` and
  `NEXT` has a line of its own, and so has the operand of `SWITCH`. A row that does not fit on one line is a block, too:

```abap
DATA(l_text) = COND string(
  WHEN l_count = 0 THEN `none`
  WHEN l_count = 1 THEN `one`
  ELSE `many`
).
DATA(l_name) = SWITCH string(
  l_count
  WHEN 0 THEN `none`
  ELSE `many`
).
DATA(l_total) = REDUCE i(
  INIT l_sum = 0
  FOR l_item IN l_items
  WHERE ( price > 1 )
  NEXT l_sum = l_sum + l_item-price
).
DATA(l_items) = VALUE zshop_order=>t_items(
  ( id = 1 price = 2 )
  (
    id = 2
    price = 3
  )
).
```

- `=` and `TYPE` are not aligned with those of other lines.
- A line has at most 100 characters.
- **A call or constructor expression inside another one is on one line.** If it does not fit, or is a call with several arguments, its result gets a
  name first. So does the result of a call with several arguments in a string template or a condition.

## Errors

As in Go: **an error that can be expected is a value, and a bug ends the program.** We raise no exceptions.

**An error that can be expected** is returned in `e_error`, the last `EXPORTING` parameter, a reference to the error class of the project. The
caller takes it and tests it in the next statement. A method that cannot fail has `RETURNING` instead, so the signature tells the two apart.

```abap
me->read(
  EXPORTING
    i_name = l_name
  IMPORTING
    e_text = DATA(l_text)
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
    OTHERS = 2.
IF sy-subrc <> 0.
  e_error = zshop_error=>with_text( |no price for { i_item }: { sy-subrc }| ).
  RETURN.
ENDIF.
```

- **A framework that expects an exception gets one.** Where an interface we implement declares `RAISING`, its method calls ours, and raises the
  exception of the framework as its last step if there is an `l_error`. Nothing else raises.
- `EXPORTING` parameters are cleared first, as they may still hold what the caller had in them.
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

Database access and unit tests.
