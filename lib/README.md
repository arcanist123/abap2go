# Built-in library package

An abapGit package that is part of every build's world, next to the packages given with `--input`. It holds the
SAP interfaces that roots implement and that the runtime provides natively, and the exception classes the runtime
raises with the interface they share.

| Object | Source |
|---|---|
| `IF_OO_ADT_CLASSRUN`, `IF_OO_ADT_CLASSRUN_OUT` | [open-abap-core](https://github.com/open-abap/open-abap-core) `src/classrun/` at `133fe9e`, MIT, Copyright (c) 2020 open-abap ([license](../LICENSES/open-abap-core.txt)). The `.intf.xml` files are written here. |
| `CL_ABAP_FORMAT` | Written here: the constants `E_*`, the formats of `escape( )`. Definitions only. |
| `CX_ROOT`, `CX_STATIC_CHECK`, `CX_DYNAMIC_CHECK`, `CX_NO_CHECK`, the `CX_SY_*` classes | Written here: the classes `abap2go/abap` raises (`runtime/go/abap/errors.go`, `substring.go`, `case.go`, `strsearchstmt.go`, `escape.go`, `exact.go`, `enum.go`, `dataset.go`, `table_expression.go`, `table_secondary.go`, `objectref.go`, `try.go`) and their superclasses, as ABAP's class hierarchy has them. Without attributes but for `PREVIOUS`, `IS_RESUMABLE` and `OFFSET`, `LENGTH` and `SIZE` of `CX_SY_RANGE_OUT_OF_BOUNDS` `SOURCE_TYPENAME` and `TARGET_TYPENAME` of `CX_SY_MOVE_CAST_ERROR`, `CLASSNAME` and `METHODNAME` of `CX_SY_DYN_CALL_ERROR` and its subclasses and `CLASSNAME` of `CX_SY_NO_HANDLER`, which the runtime fills in the exceptions it raises. |
| `IF_MESSAGE` | Written here, with `GET_TEXT` only. |

Limits of the exception classes:

- `get_text( )` of a class the runtime raises returns a short English sentence written here, not the text of the standard
  class. A class that redefines `get_text( )` itself is compiled as it is written.
- Messages and text ids are not supported yet, so `IF_T100_MESSAGE`, `TEXTID` and `GET_LONGTEXT` are missing, and a class that uses them
  is refused.
