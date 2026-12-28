# Built-in library package

An abapGit package that is part of every build's world, next to the packages given with `--input`. It holds the
SAP interfaces that roots implement and that the runtime provides natively, and the exception classes the runtime
raises.

| Object | Source |
|---|---|
| `IF_OO_ADT_CLASSRUN`, `IF_OO_ADT_CLASSRUN_OUT` | [open-abap-core](https://github.com/open-abap/open-abap-core) `src/classrun/` at `133fe9e`, MIT, Copyright (c) 2020 open-abap ([license](../LICENSES/open-abap-core.txt)). The `.intf.xml` files are written here. |
| `CL_ABAP_FORMAT` | Written here: the constants `E_*`, the formats of `escape( )`. Definitions only. |
| `CX_ROOT`, `CX_STATIC_CHECK`, `CX_DYNAMIC_CHECK`, `CX_NO_CHECK`, the `CX_SY_*` classes | Written here: the classes `abap2go/abap` raises (`runtime/go/abap/errors.go`, `substring.go`, `case.go`, `strsearchstmt.go`, `escape.go`, `exact.go`, `enum.go`, `dataset.go`, `table_expression.go`, `table_secondary.go`, `objectref.go`) and their superclasses, as ABAP's class hierarchy has them. Definitions only, without methods, and without attributes but for `OFFSET`, `LENGTH` and `SIZE` of `CX_SY_RANGE_OUT_OF_BOUNDS` and `SOURCE_TYPENAME` and `TARGET_TYPENAME` of `CX_SY_MOVE_CAST_ERROR`, which the runtime fills: an exception the runtime raises gets an instance with those values when `CATCH … INTO` catches it, every other attribute initial, and a subclass's `super->constructor( )` calls nothing. |
