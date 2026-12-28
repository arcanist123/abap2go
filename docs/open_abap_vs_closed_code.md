# open-abap-core and the closed world for code

How much of [open-abap-core](https://github.com/open-abap/open-abap-core) can be compiled ahead of time, what stands in the
way, and what the closed world means for `REF TO object`. The closed world itself is decided in
[aot_for_abap.md](aot_for_abap.md) ("The closed world", "Dynamic code names: only static names or a finite set"); the work
items in open-abap-core are in [open-abap-roadmap.md](open-abap-roadmap.md).

All numbers are for open-abap-core `84cd297` (2026-12-24), without its test classes, counted on 2026-12-28.

## Summary

- The closed world rules out 4 of the 298 global classes. What limits the rest is JavaScript in the source and stubs.
- 209 of the 278 classes that are neither kernel nor unit test stand-ins are clean as written. With the JavaScript parts
  replaced by abap2go's Go runtime it is 243.
- `REF TO object` holds in the closed world. Creating an object from a name known only at run time does not.
- `CALL TRANSFORMATION` is compiled for data only: a target that can hold an object reference is refused at build time.

## The classes

A class is clean if nothing its methods reach is JavaScript (`WRITE '@KERNEL …'`), a stub (`ASSERT 1 = 'todo'`) or code
named at run time. Its local classes count as part of it, and a call through an interface or a superclass reaches the
classes the reached code creates.

| Classes | Total | Clean as written | Clean with a native Go runtime |
|---|---:|---:|---:|
| Exception classes | 185 | 184 | 185 |
| Definitions only | 9 | 9 | 9 |
| Ordinary classes | 84 | 16 | 49 |
| Kernel and unit test stand-ins (`src/kernel`, `src/unit`, `KERNEL_*`) | 20 | 5 | do not carry over |

The exception classes count with their own methods only: the inherited `get_text( )` reaches JavaScript in
`CL_MESSAGE_HELPER`, so message texts need an implementation in abap2go.

Of the 84 ordinary classes, 49 are clean once the JavaScript is replaced, 34 still reach a stub and one, `CL_SHM_AREA`,
creates objects by a computed name.

- **JavaScript** is in 77 methods of 31 ordinary classes, and many more classes reach it. Native RTTI alone takes the clean
  ordinary classes from 17 (with abap2go's own `CX_ROOT` and message texts) to 27. Next come `CL_ABAP_CONV_IN_CE` and
  `CL_ABAP_CONV_OUT_CE`, each reached by 15 classes, and `CL_ABAP_CHAR_UTILITIES`, reached by 8.
- **Stubs** often affect a small part of a class: 4 of 27 methods of `/UI2/CL_JSON`, 3 of 31 of `CL_SXML_STRING_WRITER`. A
  root that does not reach them can still be compiled. The mail classes (`CL_BCS`, `CL_DOCUMENT_BCS`, …) are mostly stubs.

### What compiles today

For each class, a generated root that calls the class's own methods was given to the compiler. 205 classes are clean and
compile: 183 exception classes, the 9 with definitions only and 13 others. The Go source of every accepted root builds; the
programs were not run. Methods of local classes that are called only through an interface were not covered.

The most frequent refusals, by the number of classes: parameters of the generic types `any` (34), `simple` (22), `xsequence`
(21), `clike` (19) and `csequence` (16), `REF TO data` (13), and `FIND` with a regular expression (8).

open-abap-core cannot be given to `--input` as it is: it has no `.abapgit.xml`, and 49 of its classes are in abap2go's `lib/`
too, which the syntax check reports as defined twice. The count above left out the copies in `lib/`.

## `REF TO object`

`REF TO object` does not open the world. It means an object of any class the program creates, not of any class that exists:
every creation names its class in the source, or takes it from a finite set, so the compiler knows all classes an object can
have. The same holds for an object reference in a parameter of type `any` or `data`.

A cast from `REF TO object` is a switch on the class number over the classes that qualify, and a class that the program never
creates is not compiled. The cost is that all classes share one root type and carry the class number
([aot_for_abap.md](aot_for_abap.md), "Objects").

What breaks the closed world is the creation of an object from a name that arrives as data. Such objects are usually held in a
`REF TO object`, which is why the two are easily taken for one problem.

| Case | Closed world | abap2go |
|---|---|---|
| holding, passing and comparing references, `IS INSTANCE OF`, `?=`, `CAST` | holds | compiled |
| `CALL METHOD o->('M')` with a literal or constant name | holds | not compiled yet |
| `CREATE OBJECT o TYPE (n)`, `n` from a finite set in the method | holds | not compiled yet |
| `CREATE OBJECT o TYPE (n)`, `n` computed | broken | refused |
| `CALL TRANSFORMATION` that reads objects | broken, the XML names the class | refused, see below |
| test doubles, which build a class at run time | broken | not supported |
| RTTI of a class by its name | holds with a table of the compiled classes | not compiled yet |

RTTI only describes a class and creates nothing, so a table of the compiled classes is enough.

## The four classes outside the closed world

| Class | What it does |
|---|---|
| `CL_SHM_AREA` | `CREATE OBJECT … TYPE (n)` for the root of a shared memory area |
| `KERNEL_UNIT_RUNNER` | creates test classes and calls their methods by name |
| `KERNEL_IXML_XML_TO_DATA` | creates the class that the XML names (in JavaScript) |
| `CL_ABAP_TESTDOUBLE` | builds a class for an interface at run time (in JavaScript) |

Little is lost: shared memory is out of scope, abap2go generates its own test runner, and the other two are a kernel and a
unit test stand-in. The last two do it in JavaScript, so a search for dynamic ABAP statements does not find them.

## Rule: `CALL TRANSFORMATION` for data only

Decided 2026-12-28. The statement is not compiled yet; the rule holds from the day it is.

- Reading XML or JSON into data is supported. The types come from the target, and no code is named by the input.
- A target whose type contains an object or interface reference, at any depth, is refused at build time. The XML would name
  the class to create, which is `CREATE OBJECT … TYPE (n)` with a computed name.
- A target whose type is not known at build time (`any`, `data`, `REF TO data`, also as a component) is refused too, as it
  could hide such a reference. Letting it through would mean a failure at run time that ABAP does not have.
- Writing objects to XML names no class to create, so this rule does not refuse it.

## Order of work

1. Decide which copy counts when `lib/` and a package have the same class, so that open-abap-core can be loaded.
2. Generic parameters, `REF TO data` and native RTTI (milestone 4 in [compiler_roadmap.md](compiler_roadmap.md)).
3. The code page classes and `CL_ABAP_CHAR_UTILITIES` in the runtime.
4. The few stubs in `/UI2/CL_JSON` and the sXML classes, upstream.
