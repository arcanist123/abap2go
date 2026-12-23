"! The compiled compiler (docs/bootstrap_subset.md, "The entry point"). In its working directory it reads compile.tsv
"! (the columns root and cells, one row) and the files of the dump under their fixed names, compiles the root and
"! writes the Go source to main.go, or the text of the exception to refused.txt when the compiler refuses the root.
REPORT zabap2g_main.

TYPES abap_bool TYPE c LENGTH 1.
CONSTANTS abap_true TYPE abap_bool VALUE `X`.
CONSTANTS abap_false TYPE abap_bool VALUE ` `.

TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

CONSTANTS request TYPE string VALUE `compile.tsv`.
CONSTANTS dump_files TYPE string
  VALUE `objects.tsv attributes.tsv files.tsv tokens.tsv nodes.tsv definitions.tsv references.tsv types.tsv components.tsv keys.tsv secondary_keys.tsv enum_constants.tsv`.
CONSTANTS output TYPE string VALUE `main.go`.
CONSTANTS refused TYPE string VALUE `refused.txt`.

DATA names TYPE ty_strings.
DATA name TYPE string.
DATA line TYPE string.
DATA text TYPE string.
DATA file TYPE zabap2g_compiler=>ty_file.
DATA files TYPE zabap2g_compiler=>ty_files.
DATA rows TYPE ty_strings.
DATA fields TYPE ty_strings.
DATA root TYPE string.
DATA flag TYPE string.
DATA cells TYPE abap_bool.
DATA go TYPE string.
DATA cx TYPE REF TO zabap2g_cx_compiler.

START-OF-SELECTION.
  OPEN DATASET request FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
  DO.
    READ DATASET request INTO line.
    IF sy-subrc <> 0.
      EXIT.
    ENDIF.
    APPEND line TO rows.
  ENDDO.
  CLOSE DATASET request.
  READ TABLE rows INTO line INDEX 2.
  SPLIT line AT |\t| INTO TABLE fields.
  READ TABLE fields INTO root INDEX 1.
  READ TABLE fields INTO flag INDEX 2.
  IF flag = `X`.
    cells = abap_true.
  ELSE.
    cells = abap_false.
  ENDIF.

  SPLIT dump_files AT ` ` INTO TABLE names.
  LOOP AT names INTO name.
    OPEN DATASET name FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
    IF sy-subrc <> 0.
      CONTINUE.
    ENDIF.
    CLEAR rows.
    DO.
      READ DATASET name INTO line.
      IF sy-subrc <> 0.
        EXIT.
      ENDIF.
      APPEND line TO rows.
    ENDDO.
    CLOSE DATASET name.
    file-name = name.
    file-text = concat_lines_of( table = rows sep = |\n| ).
    INSERT file INTO TABLE files.
  ENDLOOP.

  TRY.
      go = zabap2g_compiler=>compile( files = files root = root cells = cells ).
      OPEN DATASET output FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
      TRANSFER go TO output NO END OF LINE.
      CLOSE DATASET output.
    CATCH zabap2g_cx_compiler INTO cx.
      text = cx->text.
      OPEN DATASET refused FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
      TRANSFER text TO refused.
      CLOSE DATASET refused.
  ENDTRY.
