# Milestone 2: inventory and plan of the specification

Step 1 of milestone 2 ([compiler_roadmap.md](compiler_roadmap.md), "Milestone 2"), written 2026-12-09. For each
step after this one it lists what is to be specified and where: the keyword documentation pages to read, the spec
file the rules go to and the files of their cells, the transpiler fixtures and issues that become cells, and what the
dump and the runtime lack. File names of cells are proposals; a step may split or merge them as the cells are written.
This file is the plan; the rules themselves go to `docs/spec/`, and the status of the steps stays in the roadmap.

## Where the rules go

[spec/tables.md](spec/tables.md) holds the bootstrap subset today. It grows by subject, one file each, so that no
file has to be read whole to find one statement:

| Spec | Subject | Step |
|---|---|---|
| [spec/storage.md](spec/storage.md) | the value model: nested and deep structures, the table kinds and keys, secondary indexes, field symbols, references, and the invariants | 2 |
| [spec/conversion.md](spec/conversion.md), new section "Structures and tables" | compatibility, moves between structures by fragment views, between a flat structure and an elementary field, moves of tables between kinds and keys, moves of references | 3, 4, 5 |
| `spec/corresponding.md` (new) | `MOVE-CORRESPONDING` and the `CORRESPONDING` operator: by name, nested structures, `EXPANDING NESTED TABLES`, `KEEPING TARGET LINES`, `BASE`, `MAPPING`, `EXCEPT`, `DEEP`, `DISCARDING DUPLICATES` | 3, 9 |
| [spec/comparison.md](spec/comparison.md), new sections | comparisons of structures, tables and references, `IS INITIAL` of them, `IS ASSIGNED`, `IS BOUND`; the comparisons inside statements (table keys, free keys, `SORT`, `DELETE ADJACENT DUPLICATES`, `COMPARING`) | 3, 4, 5 |
| [spec/tables.md](spec/tables.md) | the table types: kinds, primary keys (empty, default, explicit, `table_line`), the order of the rows and the index, moves, `CLEAR`, `FREE`, `lines( )`, `DESCRIBE TABLE`, `sy-tabix` and `sy-tfill`; the bootstrap rules move into the sections below | 4 |
| `spec/table_statements.md` (new) | `APPEND`, `INSERT`, `COLLECT`, `READ TABLE`, `MODIFY`, `DELETE`, `LOOP AT` (without control levels), `SORT`, a section each with its result forms | 4 |
| `spec/references.md` (new) | field symbols and data references: `ASSIGN`, `ASSIGNING`, `REFERENCE INTO`, `REF #( )`, `->*`, `->comp`, `UNASSIGN`, `CLEAR`, what they point at after the table changes | 5 |
| `spec/table_expressions.md` (new) | `itab[ … ]` as operand and target, chained, `OPTIONAL`, `DEFAULT`, `CX_SY_ITAB_LINE_NOT_FOUND`; `line_exists( )` and `line_index( )` of a chain | 6 |
| `spec/secondary_keys.md` (new) | secondary keys: declaration, uniqueness, `USING KEY` in every statement and expression, when the indexes are updated, `sy-tabix` by a secondary key | 7 |
| `spec/grouping.md` (new) | `AT FIRST`, `AT LAST`, `AT NEW`, `AT END OF`, `SUM`, `LOOP AT … GROUP BY`, `LOOP AT GROUP` | 8 |
| `spec/constructors.md` (new) | `VALUE`, `FOR` (with `FOR GROUPS` and `IN GROUP`), `REDUCE`, `FILTER`, `LET`, `COND` and `SWITCH` on structures and tables | 9 |
| [spec/comparison.md](spec/comparison.md) "IN", [spec/functions.md](spec/functions.md), [spec/describe.md](spec/describe.md) | ranges tables, the table forms of the string statements, `DESCRIBE FIELD` of structures, tables and references | 10 |

## Keyword documentation, by subject

Pages of the ABAP keyword documentation by their object name, lower case. Each step reads the pages of its subjects before any cell is
written.

- **Declarations** (step 2): `abaptypes_struc`, `abapdata_struc`, `abapconstants`, `abapinclude_type`,
  `abaptypes_itab`, `abapdata_itab`, `abaptypes_primary_key`, `abaptypes_secondary_key`, `abapdata_secondary_key`,
  `abaptypes_keydef`, `abaptypes_ranges`, `abapdata_ranges`, `abaptypes_references`, `abapdata_references`,
  `abapfield-symbols`, `abaptable_line`, `abendata_inline`, `abenfinal_inline`, `abenfield-symbol_inline`,
  `abendata_objects_structure`, `abenstructure_component_selector`, `abenitab`, `abenitab_data_type`,
  `abenitab_cat`, `abenitab_key`, `abenitab_key_primary`, `abenitab_standard_key`, `abenitab_empty_key`,
  `abenitab_initial_mem_req`, `abenddic_structures`, `abenddic_include_structure`, `abenddic_table_types`,
  `abenddic_table_types_tech`, `abenddic_table_types_ranges`
- **Structures** (step 3): `abenconversion_struc`, `abenconversion_flat_flat`, `abenconversion_flat_elementary`,
  `abencorresponding`, `abapmove-corresponding`, `abenlogexp_rules_operands_struc`, `abenlogexp_initial`,
  `abapclear`, `abapfree_dataobject`
- **Tables, the primary key** (step 4): `abenconversion_itab`, `abenlogexp_rules_operands_itab`,
  `abentable_processing_statements`, `abenitab_access`, `abenitab_components`, `abenitab_short_forms`,
  `abenitab_key_duplicates`, `abenitab_loop_change`, `abeninternal_table_interval_spcl`;
  `abapappend`, `abapappend_linespec`, `abapappend_result`;
  `abapinsert_itab`, `abapinsert_itab_linespec`, `abapinsert_itab_position`, `abapinsert_itab_result`;
  `abapcollect`, `abapcollect_itab_result`;
  `abapread_table`, `abapread_table_index`, `abapread_table_key`, `abapread_table_free`, `abapread_table_outdesc`,
  `abapread_table_transport_options`;
  `abapmodify_itab`, `abapmodify_itab_index`, `abapmodify_itab_single`, `abapmodify_itab_table_key`,
  `abapmodify_itab_multiple`, `abapmodify_itab_result`;
  `abapdelete_itab`, `abapdelete_itab_index`, `abapdelete_itab_key`, `abapdelete_itab_line`,
  `abapdelete_itab_lines`, `abapdelete_duplicates`;
  `abaploop_at_itab_variants`, `abaploop_at_itab`, `abaploop_at_itab_cond`, `abaploop_at_itab_result`,
  `abapendloop`; `abapsort_itab`; `abapdescribe_table`; `abenitab_functions`,
  `abendescriptive_functions_table`, `abenline_exists_function`, `abenline_index_function`,
  `abenpredicate_functions_tabs`
- **Field symbols and references** (step 5): `abenabap_field_symbols`, `abenset_field_symbols`, `abapassign`,
  `abapassign_mem_area`, `abapassign_mem_area_static_dobj`, `abapassign_mem_area_writable_exp`,
  `abapassign_else_unassign`, `abapunassign`, `abenset_references`, `abapget_reference`,
  `abenconstructor_expression_ref`, `abendata_references`, `abendata_reference_type`, `abendereferencing_operator`,
  `abenconversion_references`, `abenconversion_references_data`, `abenlogexp_assigned`, `abenlogexp_bound`,
  `abenlogexp_rules_operands_ref`
- **Table expressions** (step 6): `abentable_expressions`, `abentable_exp_itab_line`, `abentable_exp_result`,
  `abentable_exp_chaining`, `abentable_exp_lhs`, `abentable_exp_optional_default`
- **Secondary keys** (step 7): `abenitab_key_secondary`, `abenitab_key_secondary_usage`,
  `abenitab_key_secondary_update`, `abenitab_key_secondary_restrict`, `abenitab_key_secondary_duplicates`,
  `abenkeyname`
- **Control levels and groups** (step 8): `abapat_itab`, `abapendat`, `abapsum`, `abaploop_at_itab_group_by`,
  `abaploop_at_itab_group_by_key`, `abaploop_at_itab_group_by_binding`, `abaploop_at_group`
- **Constructor expressions** (step 9): `abenconstructor_expression_value`, `abenvalue_constructor_params_init`,
  `abenvalue_constructor_params_struc`, `abenvalue_constructor_params_itab`, `abenvalue_constructor_params_lspc`;
  `abenconstructor_expr_corresponding`, `abencorresponding_constr_arg_type`, `abencorresponding_constr_mapping`,
  `abencorresponding_constr_dupl` (`abencorresponding_constr_using`, the lookup table, is not in the milestone);
  `abenfor_itab`, `abenfor_in_itab`, `abenfor_conditional`, `abenfor_cond`, `abenfor_groups_of`,
  `abenfor_in_group`; `abenconstructor_expression_reduce`; `abenconstructor_expression_filter`,
  `abenconstructor_expr_filter_basic`, `abenconstructor_expr_filter_table`; `abenconditional_expression_cond`,
  `abenconditional_expression_switch`, `abenconditional_expression_result`; `abaplet`
- **Ranges, string tables, `DESCRIBE FIELD`** (step 10): `abenlogexp_select_option`, `abapconcatenate`,
  `abapsplit`, `abapfind_itab`, `abapfind_itab_options`, `abapfind_table_range`, `abapreplace_itab`,
  `abapreplace_itab_options`, `abapreplace_table_range`, `abapdescribe_field`

Not read for the milestone (out of its scope): `abapassign_casting`, `abapassign_dynamic_components`,
`abapassign_mem_area_dynamic_access`, `abapassign_mem_area_dynamic_dobj`, `abapassign_range`,
`abenconstructor_expression_new`, `abenboxed_components`, `abenstatic_boxes`, `abapprovide`, `abenitab_header_line`,
`abenitab_obsolete` and the meshes.

## The waiting transpiler fixtures

14 of the 163 fixtures in `test/transpiler/` wait for structures, tables or field symbols. 13 fall in the
milestone; one does not:

| Fixture | Needs | Step |
|---|---|---|
| `arithmetics`: multiply two short hex values | `APPEND` of a literal to a table of `i`, a table expression as target and operand | 4, 6 |
| `decfloat_operations`: decfloat16 and decfloat34, `SORT` and `READ TABLE WITH KEY` (2 fixtures) | a standard table with the default key, `SORT BY … [DESCENDING]`, `READ TABLE … WITH KEY` with a text literal against a decfloat component, `TRANSPORTING NO FIELDS` | 4 |
| `float_operations`, `int1_int2_operations`, `integer_operations`, `integer8_operations`, `packed_operations`: `COLLECT` sums, `SORT`, `READ TABLE WITH KEY` (5 fixtures) | `COLLECT` with the default key (the `c` component the key, the numeric component summed in the calculation type of its type), `SORT`, `READ TABLE … WITH KEY`; an `INT2` component, an `int8` beyond 2^53 | 4 |
| `integer8_calculation_type`: field symbol operand | `FIELD-SYMBOLS … TYPE i`, `ASSIGN`, a field symbol as an arithmetic operand | 5 |
| `numc_operations`: a text key converted to the `n` component (2 fixtures, the second the sixth literal move of milestone 1, as written) | `READ TABLE … WITH KEY` and `… WITH TABLE KEY` on standard, sorted and hashed tables, the key operand converted to the type of the component, `VALUE #( itab[ … ] OPTIONAL )` | 4, 6 |
| `numc_operations`: `LOOP WHERE` with a text that is no number | `LOOP AT … WHERE` with a conversion that raises `CONVT_NO_NUMBER` | 4 |
| `numc_operations`: strlen, CLEAR, offset, …, `SORT` | `APPEND` of a literal, `SORT … DESCENDING` of a table of `n` with the default key, `concat_lines_of( )` of a table of `n` | 4 |
| `numc_operations`: character statements keep blanks and other characters in `n` | `FIELD-SYMBOLS <lv_fs> TYPE any`: a generic field symbol, not in the milestone. Its reason is now "waits: generic field symbols" | — |

Each fixture becomes cells of its step besides running as it is: the default key of a row with a `c` and a numeric
component, `COLLECT` of every numeric kind, `SORT` and the free key by every numeric kind.

## The transpiler issues, as cells to write

The issues and PRs from #2019 on, and the older ones that fall in the milestone. Each is a source of cells of its
subject, not a JS fix (roadmap, "Purpose").

| Step | Issue or PR | Cells |
|---|---|---|
| 3 | #2229, PR #2153 | moves between flat structures: views that match move by fragments; views that do not match are build errors (decision "Storage") |
| 3 | #419 | a flat character-like structure of `c5 c5` from one of `c10`: one character fragment each, moved as one block |
| 3 | #2227, PR #2228 | `MOVE-CORRESPONDING` of an elementary component into a sub structure of the same name, and the other way round |
| 4 | #2140, PR #2154 | `SORT itab` without `BY` on a table with the empty key keeps the order; the default key and `table_line` sort |
| 4 | #2183 | `COLLECT` of a `decfloat34` component sums exactly: -1.10 + 0.35 is -0.75, found by `READ TABLE … WITH KEY` afterwards |
| 4 | #408 | `READ TABLE … WITH KEY … COMPARING ALL FIELDS`: `sy-subrc` 2 when the key matches and another component differs |
| 5 | #2062, PR #2063 | inline `DATA( )` and `FIELD-SYMBOL( )` in `READ TABLE … INTO`, `ASSIGNING` and in `IF` and `DO` blocks, used after them |
| 5 | #409 | a table of references to rows, each pointing at its own row after the loop |
| 6, 7 | #2020, PR #2129 | `itab[ KEY primary_key COMPONENTS … ]`, `itab[ KEY name INDEX n ]` for the primary and a secondary key; a component named `key` or `components` |
| 8 | #2022, PR #2138 | `LOOP AT … GROUP BY` with a structured key, `GROUP SIZE`, `GROUP INDEX`, `ASCENDING`/`DESCENDING`, `WITHOUT MEMBERS`, the group as `INTO`, `ASSIGNING`, `REFERENCE INTO` and the representative binding; `LOOP AT GROUP` |
| 9 | #2226, PR #2261 | `CORRESPONDING #( BASE ( t2 ) t1 )` of tables: the rows of the base kept, the new rows appended (inserted for sorted and hashed targets); also with `MAPPING` |
| 9 | #2225 | `CORRESPONDING` into a unique key: `DISCARDING DUPLICATES` keeps the first row of each key; without it the program ends with `ITAB_DUPLICATE_KEY` |
| 9 | #2224 | `CORRESPONDING #( DEEP … )` with table components, row by row by name |
| 9 | #2223 | `CORRESPONDING … EXCEPT` with names and `EXCEPT *` with `MAPPING`, on structures and per row of tables |
| 9 | #2222 | `MAPPING` of two sub structures matches their components by name, not by position; with `BASE` the unmatched keep their value |
| 9 | #2150, PR #2151 | `VALUE` with an integer literal beyond 2^53 into `int8` and `p` components |

Outside the milestone, so not cells of it: #2249 (`ASSIGN (name)`), #2246 (field symbols of the generic type
`decfloat`), #2239 and #2019 (`NEW`), #2136, #406 and PR #2137 (`ASSIGN` with offset and length, `INCREMENT` and
`RANGE`, which show the bytes of a field), #418 (`CASTING`), #416 and PR #2141 (`ASSIGN COMPONENT`), #2139, #2160
and PRs #2159 and #2161 (`AS TEXT`).

## The cells, by file

In `runtime/go/abap/testdata`. `structure.tsv` and `itab.tsv` keep the cells of the bootstrap subset; new cells go
to files by subject:

| Step | Files |
|---|---|
| 3 | `structure.tsv` (nested and deep structures, `CLEAR`, `FREE`, `IS INITIAL`), `structure_move.tsv` (fragment views, a flat structure and an elementary field), `structure_operand.tsv` (a flat character-like structure as operand), `move_corresponding.tsv`, `structure_comparison.tsv` |
| 4 | `itab_types.tsv` (kinds and primary keys, moves between kinds and keys, comparisons of tables, `DESCRIBE TABLE`), `itab_insert.tsv` (`APPEND`, `INSERT`), `itab_collect.tsv`, `itab_read.tsv`, `itab_change.tsv` (`MODIFY`, `DELETE`), `itab_loop.tsv`, `itab_sort.tsv`, `itab_functions.tsv` (`lines( )`, `line_exists( )`, `line_index( )`) |
| 5 | `reference.tsv` (field symbols and references, what they point at after the table changes) |
| 6 | `itab_expression.tsv` |
| 7 | `secondary_key.tsv` (the order of the indexes, the statements and expressions by a key, unique keys, the delayed update) |
| 8 | `control_level.tsv` (the levels, the work area in their blocks, `SUM`, changes of the table in the loop), `group_by.tsv` (group keys, the order of groups and members, both bindings, the members and groups of them, changes of the table in the loop) |
| 9 | `value_constructor.tsv` (structures, rows, `BASE`, the short form, `LINES OF`, where the value is built), `corresponding.tsv`, `for_reduce.tsv` (`FOR` over tables, with a condition and over groups, `REDUCE`), `filter.tsv`, `cond_switch.tsv` (`COND`, `SWITCH` and `LET`, elementary types included) |
| 10 | `comparison_in.tsv` and `comparison_in_random.tsv` (exist), `string_tables.tsv`, `describe_field.tsv` (extended) |

**The notation of the types.** The cells of `itab.tsv` name their types by short names that the Go tests and
`test/cells/tables.ts` each define in code (`std`, `uk`, `nkn`, `ds`, …). Milestone 2 needs many more types; defining
each twice does not scale. Step 2 decides a notation in which a cell file declares its own types, read by the Go
tests and by `test/cells` alike, before the first new cell file is written. Decided with step 3 (2026-12-10): a line
`#type <name> <definition>` declares a type for the cells of its file, a definition being an elementary type in the
notation of `conversion.tsv`, a type declared before it, or a structure `{name:definition ...}` with nested structures
in place; `runtime/go/abap/celltypes_test.go` and `test/cells/types.ts` read it. Table types joined the notation
with `MOVE-CORRESPONDING` (2026-12-11): `<kind key row>`, kind `std`, `sorted` or `hashed`, key `empty`, `default`,
`unique:c,...` or `nonunique:c,...`, row a declared or an elementary type.

## What the dump lacks

The dump ([dump_format.md](dump_format.md)) carries what milestone 1 and the bootstrap subset need. Step 2 adds what
follows. The open questions of step 1 were checked on 2026-12-09 by dumping a probe program with the writer as it is
(abaplint as `package.json` pins it, with the patch); the results are given with each item.

- **table types**: `types.tsv` has a `table` of two forms only, a standard table with the empty key and a sorted
  table with a key of components. Missing: hashed tables, the default key (resolved to its components, since the
  lowering should not work out the standard key), an explicit key on a standard table, `table_line` as the key,
  `INITIAL SIZE` (accepted, without effect), and the secondary keys with their names, kinds, uniqueness and
  components (a new file). Ranges tables are standard tables with the default key of a row `sign option low high`, so
  they come with the above. abaplint's table options carry all of it: the access kind, the key type (`EMPTY`,
  `DEFAULT`, `USER`), the key fields (`TABLE_LINE` as a field name) with uniqueness, and the secondary keys with name,
  kind, uniqueness and fields. One gap: a standard table without a key addition has the key type `USER` and no key
  fields, for `TYPES` (where the keyword documentation makes the key generic) and `DATA` (the standard key) alike. The
  type of a data object is never generic, so the writer resolves that form to the standard key wherever it types a
  data object; field symbols and parameters of a generic table type wait for generic types.
- **data references**: `REF TO` a data type is `other`; it needs a kind of its own with the referenced type, as
  `ref` has the class for an object reference. abaplint gives a `DataReference` with the referenced type, also for
  `REF #( )`, `DATA(r) = REF #( )` and `REFERENCE INTO DATA( )`.
- **field symbols**: `definitions.tsv` lists them with their types, those of `FIELD-SYMBOLS` and of
  `FIELD-SYMBOL( )` (meta `inline`), and `references.tsv` every use. abaplint has no class or meta of its own for
  them, so the lowering tells one from a variable by its name in angle brackets.
- **`INCLUDE … AS name`**: abaplint lists the included components with their suffix (`k_x`, `v_x`) and, after them,
  the group `name` as one more component of the included structure's type, marked `asInclude` with the suffix. As
  `components.tsv` has it today the group would be a component with storage of its own. It needs a column that marks
  it as a view of the components before it, so that `s-name` addresses them. Done 2026-12-10 (the column `group`);
  groups compiled with step 3 (2026-12-11).
- **the types of constructor expressions**: `definitions.tsv` gives the type of `CONV` and `EXACT`. abaplint reports
  the inferred type of `VALUE`, `CORRESPONDING`, `REF`, `REDUCE`, `FILTER`, `COND` and `SWITCH` too, with `#` and with
  a type name, and the writer already takes them: nothing to add beyond the types themselves.
- **the declarations of `FOR`, `LET` and `GROUP BY`**: the variables of `FOR … IN`, `FOR … WHILE`, `LET`, the `INIT`
  of `REDUCE`, the group of `LOOP AT … GROUP BY … INTO` and of `FOR GROUPS` are definitions (meta `inline`) with their
  types, the group typed as its key, and every use refers to them. Nothing to add.
- **dictionary structures and table types**: `TABL` of kind structure and `TTYP` of the package, typed by abaplint as
  their structures and tables; `objects.tsv` lists them, and nothing of their XML is needed beyond what abaplint
  reads. A structure with an `.INCLUDE` is typed with the included components in place; a `TTYP` with the standard
  key (`KEYDEF` `D`) gets the key type `DEFAULT`, one with key components (`K`) its key fields, one with the row type
  as key (`T`) `table_line`, and the secondary keys of `DD43V`. A gap in abaplint: the empty key (`KEYDEF` `E`) is
  read as the key type `USER` without fields, the same as a key not specified (`G`), so the dump cannot tell an
  empty key from a generic one. To be fixed upstream before dictionary table types with an empty key are compiled.
  The structures came with step 3 (2026-12-11, `test/ddic_structure.test.ts`); the table types with a key come with
  step 4.

## What the runtime lacks

The Go runtime holds structures (`structure.go`) and tables (`table.go`) as the bootstrap subset needs them: a
`TableType` is a row type, a flag for sorted, a uniqueness flag and the key positions; a `*Table` is its rows. Step 2
adds hashed tables, the default and the `table_line` key, secondary keys with their indexes, field symbols and data references, and checks the invariants of
[spec/storage.md](spec/storage.md) in `abap.CheckValue`: the order of a sorted table, no duplicates under a unique
key, every secondary index in step with its table.

The order of the rows of a hashed table is not data-dependent: the keyword documentation specifies it. A `LOOP`
without `USING KEY` runs in the order the rows were inserted, or in the order of the last `SORT`; `STEP -1` runs it
backwards; a secondary hash key keeps an insertion order of its own that `SORT` does not change. What the
documentation leaves to that rule is expected to follow it as well, and these cases become cells of step 2:
- a row inserted after a `DELETE` goes to the end, also with a key deleted before; it does not take the deleted
  row's place
- a row inserted after a `SORT` goes after the sorted rows
- `MODIFY` of a non-key component and `COLLECT` into an existing row leave the row in its place; `COLLECT` of a new
  key appends
- a move into a hashed table, and from one into a standard table, keeps the order of the source

So a hashed table is a hash index over its rows kept in a list, which `SORT` rearranges.
