import { test } from "node:test";
import * as assert from "node:assert/strict";
import { dd03p, doma, dtel, run, tabl, ttyp } from "./harness";

// Dictionary structures (TABL of kind structure) of the package. Per the ABAP keyword documentation ("DDIC -
// Structures", "DDIC - Include Structures"), a data object declared with reference to a dictionary structure is
// structured as the structure is: its components have the types of their data elements, domains or built-in
// dictionary types, a substructure is a structured component, and the components of an include structure are inserted
// as if they were declared at its place, with the suffix of the include appended to their names. So each program is
// to give the same result with the dictionary structures as with the same structures declared with TYPES. An include
// with a group name is a group, as INCLUDE TYPE ... AS name declares one: the group addresses the components it spans
// as a structure of the included type, under the names without the suffix, and MOVE-CORRESPONDING ignores its name.
// A reference component of a dictionary structure is a data reference to its data element, structure or table type,
// as a component declared with TYPE REF TO is.

const digits = (n: number) => String(n).padStart(6, "0");
const builtIn = (type: string, inttype: string, intlen: number, length: number, decimals = 0) =>
  `<INTTYPE>${inttype}</INTTYPE><INTLEN>${digits(intlen)}</INTLEN><DATATYPE>${type}</DATATYPE><LENG>${digits(length)}</LENG>`
  + `<DECIMALS>${digits(decimals)}</DECIMALS><MASK>  ${type}</MASK>`;
const char = (length: number) => builtIn("CHAR", "C", 2 * length, length);
const element = (name: string) => `<ROLLNAME>${name}</ROLLNAME><COMPTYPE>E</COMPTYPE>`;
const structure = (name: string) => `<ROLLNAME>${name}</ROLLNAME><COMPTYPE>S</COMPTYPE>`;
const include = (name: string, group = "") => `<PRECFIELD>${name}</PRECFIELD>`
  + (group === "" ? "" : `<GROUPNAME>${group}</GROUPNAME>`) + "<MASK>      S</MASK><COMPTYPE>S</COMPTYPE>";

const dictionary = {
  ...dtel("ZDT", "<DATATYPE>CHAR</DATATYPE><LENG>000004</LENG><DECIMALS>000000</DECIMALS>"),
  ...doma("ZDO", "<DATATYPE>NUMC</DATATYPE><LENG>000003</LENG><DECIMALS>000000</DECIMALS>"),
  ...dtel("ZDV", "<DOMNAME>ZDO</DOMNAME><REFKIND>D</REFKIND>"),
  ...tabl("ZINC", [dd03p("X", char(2)), dd03p("Y", char(3))]),
  // a component of each kind: data element, data element with a domain, built-in, include, include with a suffix,
  // substructure
  ...tabl("ZFLAT", [
    dd03p("A", element("ZDT")),
    dd03p("B", element("ZDV")),
    dd03p("C", builtIn("DEC", "P", 4, 7, 2)),
    dd03p(".INCLUDE", include("ZINC")),
    dd03p(".INCLU-_S", include("ZINC")),
    dd03p("S", structure("ZINC")),
  ]),
  // includes with a group name, with and without a suffix
  ...tabl("ZGROUPS", [dd03p("A", char(3)), dd03p(".INCLU-_S", include("ZINC", "G")), dd03p(".INCLUDE", include("ZINC", "H"))]),
  // a named include of an included structure: G stays a group of ZOUTER
  ...tabl("ZMID", [dd03p("M", char(2)), dd03p(".INCLUDE", include("ZINC", "G"))]),
  ...tabl("ZOUTER", [dd03p("B", char(1)), dd03p(".INCLUDE", include("ZMID"))]),
  // flat and character-like
  ...tabl("ZCHAR", [dd03p("A", element("ZDT")), dd03p("B", element("ZDV")), dd03p(".INCLUDE", include("ZINC"))]),
  // an include with an integer, laid out as a substructure: 4 bytes of alignment gap behind A, 2 at the end
  ...tabl("ZIINC", [dd03p("P", char(1)), dd03p("Q", builtIn("INT4", "X", 4, 10))]),
  ...tabl("ZWITHI", [dd03p("A", char(1)), dd03p(".INCLUDE", include("ZIINC")), dd03p("Z", char(1))]),
  // deep: a string and a table of the empty key
  ...ttyp("ZROWS", "ZINC", "E"),
  // the standard key: the character-like components of the row
  ...ttyp("ZROWSD", "ZINC", "D"),
  ...tabl("ZDEEP", [
    dd03p("A", char(2)),
    dd03p("STR", "<INTTYPE>g</INTTYPE><INTLEN>000008</INTLEN><DATATYPE>STRG</DATATYPE><MASK>  STRG</MASK>"),
    dd03p("T", "<ROLLNAME>ZROWS</ROLLNAME><COMPTYPE>L</COMPTYPE>"),
  ]),
  // references to a data element, a structure and a table type
  ...tabl("ZREFS", [
    dd03p("A", char(2)),
    dd03p("D", "<ROLLNAME>ZDT</ROLLNAME><COMPTYPE>R</COMPTYPE><REFTYPE>E</REFTYPE>"),
    dd03p("S", "<ROLLNAME>ZINC</ROLLNAME><COMPTYPE>R</COMPTYPE><REFTYPE>S</REFTYPE>"),
    dd03p("L", "<ROLLNAME>ZROWS</ROLLNAME><COMPTYPE>R</COMPTYPE><REFTYPE>L</REFTYPE>"),
  ]),
};

/** The same types declared with TYPES, under the names of the dictionary. */
const local = `TYPES: BEGIN OF zinc, x TYPE c LENGTH 2, y TYPE c LENGTH 3, END OF zinc.
TYPES BEGIN OF zflat.
TYPES: a TYPE c LENGTH 4, b TYPE n LENGTH 3, c TYPE p LENGTH 4 DECIMALS 2.
INCLUDE TYPE zinc.
INCLUDE TYPE zinc RENAMING WITH SUFFIX _s.
TYPES s TYPE zinc.
TYPES END OF zflat.
TYPES BEGIN OF zgroups.
TYPES a TYPE c LENGTH 3.
INCLUDE TYPE zinc AS g RENAMING WITH SUFFIX _s.
INCLUDE TYPE zinc AS h.
TYPES END OF zgroups.
TYPES BEGIN OF zmid.
TYPES m TYPE c LENGTH 2.
INCLUDE TYPE zinc AS g.
TYPES END OF zmid.
TYPES BEGIN OF zouter.
TYPES b TYPE c LENGTH 1.
INCLUDE TYPE zmid.
TYPES END OF zouter.
TYPES BEGIN OF zchar.
TYPES: a TYPE c LENGTH 4, b TYPE n LENGTH 3.
INCLUDE TYPE zinc.
TYPES END OF zchar.
TYPES: BEGIN OF ziinc, p TYPE c LENGTH 1, q TYPE i, END OF ziinc.
TYPES BEGIN OF zwithi.
TYPES a TYPE c LENGTH 1.
INCLUDE TYPE ziinc.
TYPES z TYPE c LENGTH 1.
TYPES END OF zwithi.
TYPES zrows TYPE STANDARD TABLE OF zinc WITH EMPTY KEY.
TYPES zrowsd TYPE STANDARD TABLE OF zinc WITH DEFAULT KEY.
TYPES: BEGIN OF zdeep, a TYPE c LENGTH 2, str TYPE string, t TYPE zrows, END OF zdeep.
TYPES zdt TYPE c LENGTH 4.
TYPES: BEGIN OF zrefs, a TYPE c LENGTH 2, d TYPE REF TO zdt, s TYPE REF TO zinc, l TYPE REF TO zrows, END OF zrefs.
`;

/** Runs the report with the dictionary types and with the local ones, and checks that both print expected. */
function same(body: string, expected: string): void {
  const withDictionary = run("prog", `REPORT zprobe.\n${body}`, undefined, dictionary);
  assert.deepEqual(withDictionary, { stdout: `${expected}\n` }, "with the dictionary structures");
  assert.deepEqual(run("prog", `REPORT zprobe.\n${local}${body}`), withDictionary, "with the structures declared with TYPES");
}

test("the components of a dictionary structure: data elements, domains, built-in types, includes, substructures", () => {
  same(`DATA s1 TYPE zflat.
DATA s2 TYPE zflat.
DATA i TYPE zinc.
DATA r TYPE string.
s1-a = 'ABCDEF'. s1-b = '12345'. s1-c = '1.235'. s1-x = 'xx'. s1-y = 'yyy'.
s1-x_s = 'pp'. s1-y_s = 'qqq'. s1-s-x = 'kk'. s1-s-y = 'lll'.
s2 = s1.
r = |{ s2-a }/{ s2-b }/{ s2-c }/{ s2-x }{ s2-y }/{ s2-x_s }{ s2-y_s }/{ s2-s-x }{ s2-s-y }|.
IF s2 = s1. r = r && \` eq\`. ENDIF.
i = s2-s.
MOVE-CORRESPONDING s2 TO i.
r = |{ r } { i-x }{ i-y }|.
CLEAR s2-s.
IF s2-s IS INITIAL. r = r && \` si\`. ENDIF.
IF s2 <> s1. r = r && \` ne\`. ENDIF.
CLEAR s2.
IF s2 IS INITIAL. r = r && \` init\`. ENDIF.
WRITE r.`, "ABCD/345/1.24/xxyyy/ppqqq/kklll eq xxyyy si ne init");
});

// DESCRIBE FIELD lays an include out as a substructure of the included type (docs/spec/describe.md, "Structures,
// tables and references"), with a group name or without.
test("DESCRIBE FIELD of dictionary structures with includes", () => {
  same(`DATA w TYPE zwithi.
DATA f TYPE zflat.
DATA g TYPE zgroups.
DATA o TYPE zouter.
DATA t TYPE c LENGTH 1.
DATA n TYPE i.
DATA l TYPE i.
DATA r TYPE string.
DESCRIBE FIELD w TYPE t COMPONENTS n LENGTH l IN BYTE MODE. r = |{ t } { n } { l }|.
DESCRIBE FIELD f TYPE t COMPONENTS n LENGTH l IN BYTE MODE. r = |{ r }/{ t } { n } { l }|.
DESCRIBE FIELD g TYPE t COMPONENTS n LENGTH l IN BYTE MODE. r = |{ r }/{ t } { n } { l }|.
DESCRIBE FIELD o TYPE t COMPONENTS n LENGTH l IN BYTE MODE. r = |{ r }/{ t } { n } { l }|.
DESCRIBE FIELD g-h TYPE t COMPONENTS n LENGTH l IN BYTE MODE. r = |{ r }/{ t } { n } { l }|.
WRITE r.`, "u 4 16/u 8 48/u 5 26/u 4 16/u 2 10");
});

test("includes with a group name: the components through the group, the group as a structure", () => {
  same(`DATA s TYPE zgroups.
DATA i TYPE zinc.
DATA r TYPE string.
s-a = 'abc'. s-x_s = 'de'. s-y_s = 'fgh'. s-h-x = 'pq'. s-y = 'rst'.
r = |{ s-g-x }{ s-g-y }/{ s-x }{ s-h-y }|.
i = s-g.
r = |{ r }/{ i-x }{ i-y }|.
s-g = s-h.
r = |{ r }/{ s-x_s }{ s-y_s }|.
IF s-g = s-h. r = r && \` eq\`. ENDIF.
CLEAR s-h.
IF s-h IS INITIAL. r = r && \` init\`. ENDIF.
i-x = 'zz'.
MOVE-CORRESPONDING i TO s.
r = |{ r }/{ s-h-x }{ s-h-y }/{ s-a }|.
MOVE-CORRESPONDING s-g TO i.
r = |{ r }/{ i-x }{ i-y }/{ strlen( s ) }|.
WRITE r.`, "defgh/pqrst/defgh/pqrst eq init/zzfgh/abc/pqrst/13");
});

test("a structured component and a group as the source of a move into an elementary field", () => {
  same(`DATA s TYPE zgroups.
DATA f TYPE zflat.
DATA c TYPE c LENGTH 5.
DATA d TYPE c LENGTH 3.
DATA r TYPE string.
s-x_s = 'de'. s-y_s = 'fgh'. s-x = 'pq'. s-y = 'rst'.
f-s-x = 'kk'. f-s-y = 'lll'.
c = s-g.
r = c.
c = s-h.
d = s-g.
r = |{ r }/{ c }/{ d }|.
c = f-s.
r = |{ r }/{ c }|.
WRITE r.`, "defgh/pqrst/def/kklll");
});

test("a named include of an included structure stays a group", () => {
  same(`DATA s TYPE zouter.
DATA i TYPE zinc.
DATA r TYPE string.
s-b = 'b'. s-m = 'mm'. s-x = 'xx'. s-g-y = 'yyy'.
r = |{ s-g-x }{ s-y }/{ strlen( s ) }|.
i = s-g.
r = |{ r }/{ i-x }{ i-y }|.
i-x = 'pp'.
s-g = i.
r = |{ r }/{ s-x }{ s-y }|.
CLEAR s-g.
IF s-g IS INITIAL. r = r && \` init\`. ENDIF.
MOVE-CORRESPONDING i TO s.
r = |{ r }/{ s-b }{ s-m }{ s-x }{ s-y }|.
WRITE r.`, "xxyyy/8/xxyyy/ppyyy init/bmmppyyy");
});

test("a flat character-like dictionary structure as a character-like operand", () => {
  same(`DATA c TYPE zchar.
DATA n TYPE i.
DATA p TYPE c LENGTH 3.
DATA r TYPE string.
c-a = 'ab'. c-b = '7'. c-x = 'cd'. c-y = 'e'.
CONCATENATE c '|' INTO r.
DESCRIBE FIELD c LENGTH n IN CHARACTER MODE.
p = c+4(3).
r = |{ r }{ strlen( c ) }/{ n }/{ p }|.
IF c CS 'cde'. r = r && \` cs\`. ENDIF.
WRITE r.`, "ab  007cde|10/12/007 cs");
});

test("a deep dictionary structure: a string and a dictionary table type of the empty key", () => {
  same(`DATA d TYPE zdeep.
DATA e TYPE zdeep.
DATA w TYPE zinc.
DATA t TYPE zrows.
DATA r TYPE string.
d-a = 'ab'. d-str = \`xyz \`.
w-x = '1'. APPEND w TO d-t. w-x = '2'. APPEND w TO d-t.
e = d.
t = e-t.
r = |{ e-a }/{ e-str }/{ lines( t ) }/|.
LOOP AT e-t INTO w. r = r && w-x. ENDLOOP.
IF e IS NOT INITIAL. r = r && \` ni\`. ENDIF.
FREE e-t.
r = |{ r } { lines( e-t ) }|.
CLEAR e.
IF e IS INITIAL. r = r && \` init\`. ENDIF.
WRITE r.`, "ab/xyz /2/12 ni 0 init");
});

test("a dictionary table type with the standard key: moves into tables of other keys and kinds, comparisons", () => {
  same(`DATA t TYPE zrowsd.
DATA d TYPE STANDARD TABLE OF zinc WITH DEFAULT KEY.
DATA s TYPE SORTED TABLE OF zinc WITH NON-UNIQUE KEY y x.
DATA h TYPE HASHED TABLE OF zinc WITH UNIQUE KEY x.
DATA w TYPE zinc.
DATA n TYPE i.
DATA r TYPE string.
w-x = 'b'. w-y = '2'. APPEND w TO t. w-x = 'a'. w-y = '1'. APPEND w TO t.
d = t.
s = t.
h = t.
LOOP AT s INTO w. r = r && w-x && w-y. ENDLOOP.
r = r && '/'.
LOOP AT h INTO w. r = r && w-x. ENDLOOP.
IF d = t. r = r && \` eq\`. ENDIF.
IF s < t. r = r && \` lt\`. ENDIF.
DESCRIBE TABLE h LINES n.
r = |{ r } { n }|.
WRITE r.`, "a1b2/ba eq lt 2");
});

test("a dictionary structure in TYPES, LIKE, an inline declaration and as the type of its component", () => {
  same(`TYPES ty TYPE zflat.
DATA a TYPE ty.
DATA b LIKE a.
DATA k TYPE zflat-s-y.
DATA r TYPE string.
a-s-y = 'uvwxyz'.
b = a.
DATA(d) = b.
k = d-s-y.
DATA(m) = d-s.
r = |{ k }/{ m-y }|.
WRITE r.`, "uvw/uvw");
});

// A table type whose rows are deleted one by one in a LOOP keeps them in slots (docs/spec/storage.md, "The compiled
// form"), and table types that moves connect have one form: here the dictionary table type and the same table declared
// in the program, moved into each other.
test("rows deleted one by one in a LOOP: a compatible dictionary table type moved into and from the table", () => {
  const result = run("prog", `REPORT zprobe.
DATA t TYPE zrows.
DATA u TYPE STANDARD TABLE OF zinc WITH EMPTY KEY.
DATA w TYPE zinc.
DATA r TYPE string.
DO 6 TIMES.
  w-x = sy-index.
  APPEND w TO t.
ENDDO.
u = t.
LOOP AT u INTO w.
  IF w-x MOD 2 = 0.
    DELETE u INDEX sy-tabix.
  ENDIF.
ENDLOOP.
t = u.
LOOP AT t INTO w.
  r = r && |{ w-x }|.
ENDLOOP.
WRITE r.`, undefined, dictionary);
  assert.deepEqual(result, { stdout: "135\n" });
});

test("reference components: to a data element, a structure and a table type; moves, dereferences, comparisons", () => {
  same(`DATA s TYPE zrefs.
DATA t TYPE zrefs.
DATA c TYPE zdt.
DATA i TYPE zinc.
DATA rows TYPE zrows.
DATA r TYPE string.
c = 'abcd'.
i-x = 'pq'.
s-a = 'zz'.
s-d = REF #( c ).
s-s = REF #( i ).
t = s.
t-d->* = 'wxyz'.
t-s->x = 'kk'.
APPEND i TO rows.
s-l = REF #( rows ).
r = |{ c }/{ i-x }/{ lines( rows ) }/{ t-a }|.
IF t <> s. r = r && \` ne\`. ENDIF.
CLEAR s-l.
IF t = s. r = r && \` eq\`. ENDIF.
IF t-d IS BOUND AND t IS NOT INITIAL. r = r && \` b\`. ENDIF.
CLEAR t.
IF t IS INITIAL. r = r && \` init\`. ENDIF.
WRITE r.`, "wxyz/kk/1/zz ne eq b init");
});
