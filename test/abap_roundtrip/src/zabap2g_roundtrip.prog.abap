"! The round trip of a dump, for the tests of the reader (test/abap_compiler.test.ts): in its working directory it
"! reads the files of the dump under their fixed names, as ZABAP2G_MAIN does, reads them with ZABAP2G_DUMP=>READ,
"! writes them again with ZABAP2G_DUMP=>WRITE into the folder back, which must exist, and writes the text of the
"! exception to refused.txt when the reader refuses the dump.
REPORT zabap2g_roundtrip.

TYPES ty_strings TYPE STANDARD TABLE OF string WITH EMPTY KEY.

CONSTANTS dump_files TYPE string
  VALUE `objects.tsv attributes.tsv files.tsv tokens.tsv nodes.tsv definitions.tsv references.tsv types.tsv components.tsv keys.tsv secondary_keys.tsv`.
CONSTANTS refused TYPE string VALUE `refused.txt`.

DATA names TYPE ty_strings.
DATA name TYPE string.
DATA line TYPE string.
DATA text TYPE string.
DATA path TYPE string.
DATA file TYPE zabap2g_dump=>ty_file.
DATA files TYPE zabap2g_dump=>ty_files.
DATA back TYPE zabap2g_dump=>ty_files.
DATA rows TYPE ty_strings.
DATA dump TYPE zabap2g_dump=>ty_dump.
DATA cx TYPE REF TO zabap2g_cx_compiler.

START-OF-SELECTION.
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
      dump = zabap2g_dump=>read( files ).
      back = zabap2g_dump=>write( dump ).
      LOOP AT back INTO file.
        name = file-name.
        text = file-text.
        path = `back/` && name.
        OPEN DATASET path FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
        TRANSFER text TO path NO END OF LINE.
        CLOSE DATASET path.
      ENDLOOP.
    CATCH zabap2g_cx_compiler INTO cx.
      text = cx->text.
      OPEN DATASET refused FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED.
      TRANSFER text TO refused.
      CLOSE DATASET refused.
  ENDTRY.
