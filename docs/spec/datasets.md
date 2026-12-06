# Dataset statements

What the bootstrap subset ([bootstrap_subset.md](../bootstrap_subset.md), "Statements") uses of the ABAP file
interface, and nothing more: `OPEN DATASET … FOR INPUT` and `… FOR OUTPUT`, both `IN TEXT MODE ENCODING UTF-8 WITH UNIX
LINEFEED`, `READ DATASET … INTO` a `string`, `TRANSFER` of a `string` with and without `NO END OF LINE`, and `CLOSE
DATASET`. The report `ZABAP2G_MAIN` reads the dump and writes the Go source with them. The rest of the file interface
(binary and legacy modes, other encodings and line ends, `FOR APPENDING` and `FOR UPDATE`, `AT POSITION`, `MESSAGE`,
`FILTER`, `MAXIMUM LENGTH`, `LENGTH`, `GET`, `SET`, `TRUNCATE` and `DELETE DATASET`) is not specified.

The keyword documentation pages are `abapopen_dataset`, `abapopen_dataset_access`, `abapopen_dataset_mode`,
`abapopen_dataset_encoding`, `abapopen_dataset_linefeed`, `abapread_dataset`, `abaptransfer` and `abapclose_dataset`.
Where they state a result, the cells hold it; the cases they leave open follow from the neighbouring cases.

## Test cases

| File | Cells | Covers |
|---|---|---|
| [`datasets.tsv`](../../runtime/go/abap/testdata/datasets.tsv) | 59 | each statement on a missing, an empty and an existing file; lines ended by a line feed, a last line without one, empty lines, a carriage return before and inside a line, tabs and trailing blanks, characters of one to four bytes in UTF-8 and a byte order mark; reads after the last line; texts with a line feed inside, empty texts and trailing blanks written, with and without `NO END OF LINE`; a file emptied by `FOR OUTPUT`; two files open at once; `sy-subrc` after each statement; and the exceptions of a file opened twice, of a statement on a file that is not open or open for the other access, and of a text that is not valid UTF-16 |

The header of the file gives its notation: a cell runs statements on files of the working directory, given with their
bytes before the statements, and expects the operands, the bytes of the files afterwards and `sy-subrc`. Every cell runs on
the generic path (`runtime/go/abap/dataset_test.go`, each cell in a folder of its own) and end to end (`test/cells/`,
the files in the working folder of the program). One cell writes a text that starts with U+FEFF, which no literal of a
program may hold ([bootstrap_subset.md](../bootstrap_subset.md), "Text literals in the Go source"); it runs on the
generic path only.

## Names

The name of a dataset is a `string`, the physical name of the file. The subset uses a relative name without folders,
which is the file of that name in the working directory of the program. abap2go passes the name to the operating system
in UTF-8 and specifies no other kind of name. A file is open in the session that opened it until `CLOSE DATASET` or
the end of the program, whether the program ends normally or with a runtime error; what was written is then in the
file.

## `OPEN DATASET`

`OPEN DATASET name FOR INPUT IN TEXT MODE ENCODING UTF-8 WITH UNIX LINEFEED` opens the file for reading, from its start.
`… FOR OUTPUT …` creates the file, or empties the one there, and opens it for writing. `sy-subrc` is 0 when the file is
open, and 8 when it could not be opened: for input, a file that does not exist. A file that could not be opened is not
open, so the statements below treat it as such.

A file the session has open already, for either access, raises `CX_SY_FILE_OPEN` and stays open as it was. Closing a file
and opening it again starts afresh: for input, from the start of the file.

`WITH UNIX LINEFEED` makes the end of a line a line feed alone, on every platform and for either access (per the
keyword documentation, only the default without `WITH … LINEFEED` depends on the operating system and a profile
parameter).

## `READ DATASET`

`READ DATASET name INTO s`, with `s` a `string`, reads the next line of a file opened for input: the bytes up to the next
line feed, which is read but not put into `s`, decoded from UTF-8. A carriage return stays in the line, before the line
feed as anywhere else, since only the line feed ends a line. A last line without a line feed ends at the end of the
file. A file that ends with a line feed has no empty line after it. Trailing blanks, tabs and every other character
stay as they are; a byte order mark at the start of a file is the character U+FEFF at the start of the first line. A
file that is not valid UTF-8 is not specified.

`sy-subrc` is 0 when a line was read, and 4 when none is left: an empty file, after the last line, and on every read
after that. With 4, `s` is empty afterwards, whatever it held.

A file opened for output has its position at its end, so `READ DATASET` gives `sy-subrc` 4 and an empty `s` there.
A file that is not open, never opened, closed or not opened because `OPEN DATASET` failed, raises
`CX_SY_FILE_OPEN_MODE` and leaves `s` as it was.

## `TRANSFER`

`TRANSFER s TO name`, with `s` a `string`, writes the text of `s` in UTF-8 and then a line feed. `… NO END OF LINE` writes
no line feed, so the next `TRANSFER` goes on in the same line. The text is written as it is: trailing blanks stay (they
are cut only from data objects of fixed length, which the subset does not transfer), a line feed or carriage return
inside the text is written as it is, and an empty text writes a line feed alone, or nothing with `NO END OF LINE`.
`sy-subrc` is 0 afterwards.

A file that is not open, or that is open for input, raises `CX_SY_FILE_OPEN_MODE`; `TRANSFER` opens no file. A text
that is not valid UTF-16, a surrogate without its partner, which a subfield can cut out of a character of four bytes
in UTF-8, raises `CX_SY_CONVERSION_CODEPAGE` and writes nothing.

## `CLOSE DATASET`

`CLOSE DATASET name` closes the file; what was written is in the file afterwards. A file that is not open is left
alone. `sy-subrc` is 0 afterwards in both cases.

## The runtime

`abap.OpenDataset`, `abap.ReadDataset`, `abap.TransferDataset` and `abap.CloseDataset` (`runtime/go/abap/dataset.go`)
keep the open files of the session by name, as a buffered reader or writer of the file. The compiled program sets
`sy-subrc` from what they return, and to 0 after `TRANSFER` and `CLOSE DATASET`. The exceptions are those above. An error
of the operating system while a file is read, written or closed, which the cells cannot bring about, raises
`CX_SY_FILE_IO`, or `CX_SY_FILE_CLOSE` for closing, as the keyword documentation names them.
