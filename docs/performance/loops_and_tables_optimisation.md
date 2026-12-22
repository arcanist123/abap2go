# Loops and tables: optimisation

Optimisations of compiled loops and internal tables that are designed but not yet taken up. Each one keeps the
result of the program exactly as it is; it only changes how fast it gets there. The timings of the
forms of a compiled table are in
[compiler_performance.md](compiler_performance.md).

## Pointers into rows: a flow analysis (proposed 2026-12-19, open)

### Where it stands

A table type gets slots (`abap.SlotTableOf`) instead of rows next to each other where a field symbol or a data
reference into its rows may be used after the rows moved. Milestone
2, step 12, decides that with two checks:

- **the loop on its own**: a field symbol of `LOOP AT … ASSIGNING` used only in the body of its loop, where the loop
  changes no table of a compatible type, calls no method and passes the pointer to nothing else, needs no slots;
- **by position**: the pointer of `READ TABLE … ASSIGNING | REFERENCE INTO` or `ASSIGN itab[ … ]` needs slots only
  where a change of a compatible table may follow its statement and a use may follow the change. A statement may be
  followed by every statement behind it and, inside a loop, by every statement of the outermost loop around it.

The position check knows only which statement may follow which. It cannot see that a statement points a field symbol
elsewhere: `UNASSIGN` and `ELSE UNASSIGN` change nothing for it, and neither does a `READ TABLE` that finds a row, as
one that finds none leaves the field symbol as it was. So two common patterns still get slots although no moved row
can be read:

```abap
" 1: the pointer is used only where the READ just found a row
LOOP AT input INTO wa.
  READ TABLE agg ASSIGNING <a> WITH TABLE KEY k = wa-k.
  IF sy-subrc = 0.
    <a>-sum = <a>-sum + wa-n.
  ELSE.
    INSERT VALUE #( k = wa-k ) INTO TABLE agg.
  ENDIF.
ENDLOOP.

" 2: the field symbol is unassigned at the end of each pass
LOOP AT input INTO wa.
  READ TABLE agg ASSIGNING <a> WITH TABLE KEY k = wa-k.
  IF <a> IS NOT ASSIGNED.
    INSERT VALUE #( k = wa-k ) INTO TABLE agg.
    READ TABLE agg ASSIGNING <a> WITH TABLE KEY k = wa-k.
  ENDIF.
  <a>-sum = <a>-sum + wa-n.
  UNASSIGN <a>.
ENDLOOP.
```

In both the `INSERT` and the use stand in one loop, so the position check gives `agg` slots. For a sorted table
filled this way that means slots instead of rows in pages: filling about twice as slow, `LOOP AT` two to eight times
([compiler_performance.md](compiler_performance.md), "Sorted tables that grow out of order").

### The analysis

A forward analysis of the data flow of each procedure, over its statements as the IR nests them. For each field
symbol and data reference variable that a pointer into rows may reach, the state at each point is the set of what it
may hold:

- *unassigned* (or an initial reference);
- *fresh from P*: the pointer that statement P set, with no change of a compatible table since;
- *moved from P*: that pointer after such a change may have moved the rows;
- *other*: something that is not the rows of a tracked table (a static `ASSIGN` of a variable).

The statements act on it:

| Statement | Effect |
|---|---|
| declaration, start of a method | unassigned |
| `READ TABLE … ASSIGNING`, `ASSIGN itab[ … ]`, `REFERENCE INTO`, `REF #( itab[ … ] )` (P) | adds *fresh from P*; with `ELSE UNASSIGN` it is *fresh from P* or *unassigned* |
| `UNASSIGN`, `CLEAR dref` | unassigned |
| static `ASSIGN dobj TO <fs>`, `GET REFERENCE OF dobj` | other |
| a change of a table of a compatible type (the statements counted today), a call, `RAISE`, a write of a structure that holds a table | every *fresh from P* of that table type becomes *moved from P* (every one for a call) |
| a use of the field symbol or the reference | where the set holds *moved from P*, the table type of P gets slots |

The branches narrow the set:

- `IF <fs> IS ASSIGNED` / `IS BOUND`: *unassigned* is dropped in the branch where the test holds, everything else in
  the other one;
- `IF sy-subrc = 0` and `IF sy-subrc <> 0`, and `CHECK sy-subrc = 0`, **directly** behind the statement P that set
  `sy-subrc`: where it is 0 the set is *fresh from P*; where it is not, P's pointer is dropped and the set is what it
  was before P. Only `= 0` and `<> 0` count, as a `READ TABLE … BINARY SEARCH` that finds no row may set 8 as well
  as 4 (per the keyword documentation, `READ TABLE`): an `ELSE` behind `IF sy-subrc = 4` would take a row that was not
  found. A test of a variable that `sy-subrc` was copied into, or one behind another statement, narrows nothing.

The flow: the branches of `IF` and `CASE` join by the union of their sets; a loop (`LOOP AT`, `DO`, `WHILE`, a `TRY`
that `RETRY` runs again) is gone through again until its sets no longer grow, the sets being finite; `EXIT`,
`CONTINUE`, `CHECK` and `RETURN` carry their set to where they jump; a `CATCH` and `CLEANUP` start with the union of
every set inside the `TRY`. A use in the statement of a change counts as following it, as today.

With it pattern 1 needs no slots: the use stands where `sy-subrc` is 0 directly behind the `READ`, so it sees only
the fresh pointer, and the `INSERT` in the other branch marks nothing the use can see. Nor does pattern 2: at the
first `READ` the field symbol is unassigned, from its declaration or the `UNASSIGN` of the pass before; where the
`READ` finds nothing it stays unassigned through the `INSERT`, and the second `READ` gives it a fresh pointer or
leaves it unassigned. No path brings a moved pointer to the use. A use of the unassigned field symbol ends the
program the same way in both forms of the table.

Without the `UNASSIGN`, pattern 2 keeps its slots: in the second pass the field symbol may still hold the pointer of
the pass before, which the `INSERT` moved, and the analysis cannot know that the second `READ` finds the row just
inserted. Proving that would need the values of the keys, and a wrong proof reads a stale row without a sign; it is
not attempted.

### What stays as it is

What the analysis cannot follow keeps the rule of today, which costs speed and never correctness:

- a target that is a parameter, an attribute or a component, or a field symbol or variable used in another procedure;
- a pointer copied: `ASSIGN`, `GET REFERENCE` or `REF #( )` of the field symbol, of a part of it or of what a
  reference points at, and a data reference variable used otherwise than declared, written, dereferenced, compared or
  asked whether it is bound or initial;
- a loop over groups or over the members of a group.

A write through a pointer is checked against the keys of a sorted or hashed table whatever the form.

### Also part of it

- `LOOP AT … REFERENCE INTO dref`: the loop on its own for references, as for field symbols.
- `FOR <r> IN itab` and `FOR GROUPS`: the pointer lives only inside the expression, so it needs slots only where that
  statement changes a table of a compatible type or calls a method.
- The two checks of step 12 become cases of the analysis and are replaced by it.

### Tests

- compiler cases (`test/abap_compiler.test.ts`) for each pattern above and for each case that keeps slots, the form
  of each table type read from the Go it writes;
- the cells: a table of rows next to each other counts the changes that move its rows, and a pointer into it checks
  the count wherever it is used, so a wrong proof fails a cell;
- the compiler's own table types and its time on its source, and the benchmark of step 11, measured before and after.
