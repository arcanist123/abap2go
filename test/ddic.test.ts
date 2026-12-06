import { test } from "node:test";
import * as assert from "node:assert/strict";
import { doma, dtel, run } from "./harness";

// Data elements and domains of the package. Per the ABAP keyword documentation ("DDIC - Overview of All Built-In
// Dictionary Types"), a data object typed through a data element has the built-in ABAP type its dictionary type is
// mapped to, whether the data element names the dictionary type itself or a domain does. So every declaration and
// move of step 6 is to give the same result through a data element, through a data element with a domain and with
// the built-in ABAP type spelled out. The literal of each type is chosen so that the length, the decimals and the
// kind show in the text: a truncated text, a rounded number, f against decfloat16 against decfloat34.

/**
 * A dictionary type: its code, length and decimals, the ABAP type it maps to (none for b and s, which cannot be spelled
 * out), a literal of it, the text of the literal moved into it and the text of its initial value.
 */
type DictionaryType = { code: string; length: number; decimals?: number; abap?: string; literal: string; expected: string; initial: string };

const types: DictionaryType[] = [
  { code: "INT1", length: 3, literal: "'255'", expected: "255", initial: "0" },
  { code: "INT2", length: 5, literal: "'-32768'", expected: "-32768", initial: "0" },
  { code: "INT4", length: 10, abap: "i", literal: "'-7'", expected: "-7", initial: "0" },
  { code: "INT8", length: 19, abap: "int8", literal: "'9000000000'", expected: "9000000000", initial: "0" },
  { code: "DEC", length: 7, decimals: 2, abap: "p LENGTH 4 DECIMALS 2", literal: "'12345.678'", expected: "12345.68", initial: "0.00" },
  { code: "DECFLOAT16", length: 16, abap: "decfloat16", literal: "'1.2345678901234567890'", expected: "1.234567890123457", initial: "0" },
  { code: "DF16_DEC", length: 15, decimals: 2, abap: "decfloat16", literal: "'1.2345678901234567890'", expected: "1.234567890123457", initial: "0" },
  { code: "DF16_RAW", length: 16, abap: "decfloat16", literal: "'1.2345678901234567890'", expected: "1.234567890123457", initial: "0" },
  { code: "DECFLOAT34", length: 34, abap: "decfloat34", literal: "'1.2345678901234567890'", expected: "1.234567890123456789", initial: "0" },
  { code: "DF34_DEC", length: 31, decimals: 2, abap: "decfloat34", literal: "'1.2345678901234567890'", expected: "1.234567890123456789", initial: "0" },
  { code: "DF34_RAW", length: 34, abap: "decfloat34", literal: "'1.2345678901234567890'", expected: "1.234567890123456789", initial: "0" },
  { code: "FLTP", length: 16, decimals: 16, abap: "f", literal: "'1.10'", expected: "1.1000000000000001", initial: "0" },
  { code: "CHAR", length: 10, abap: "c LENGTH 10", literal: "'ABCDEFGHIJKL'", expected: "ABCDEFGHIJ", initial: "" },
  { code: "LCHR", length: 256, abap: "c LENGTH 256", literal: "'AB'", expected: "AB", initial: "" },
  { code: "SSTRING", length: 20, abap: "string", literal: "`ab `", expected: "ab ", initial: "" },
  { code: "STRING", length: 0, abap: "string", literal: "`ab `", expected: "ab ", initial: "" },
  { code: "RAW", length: 4, abap: "x LENGTH 4", literal: "'A1B2C3D4E5'", expected: "A1B2C3D4", initial: "00000000" },
  { code: "LRAW", length: 256, abap: "x LENGTH 256", literal: "'A1'", expected: "A1" + "00".repeat(255), initial: "" + "00".repeat(256) + "" },
  { code: "RAWSTRING", length: 0, abap: "xstring", literal: "'A1B2'", expected: "A1B2", initial: "" },
  { code: "DATN", length: 8, abap: "d", literal: "'20240229'", expected: "20240229", initial: "00000000" },
  { code: "DATS", length: 8, abap: "d", literal: "'20240229'", expected: "20240229", initial: "00000000" },
  { code: "TIMN", length: 6, abap: "t", literal: "'123456'", expected: "123456", initial: "000000" },
  { code: "TIMS", length: 6, abap: "t", literal: "'123456'", expected: "123456", initial: "000000" },
  { code: "ACCP", length: 6, abap: "n LENGTH 6", literal: "'2024011'", expected: "024011", initial: "000000" },
  { code: "UTCLONG", length: 27, abap: "utclong", literal: "'2024-02-29 12:34:56'", expected: "2024-02-29 12:34:56.0000000", initial: "" },
  { code: "NUMC", length: 6, abap: "n LENGTH 6", literal: "'1234567'", expected: "234567", initial: "000000" },
  { code: "CLNT", length: 3, abap: "c LENGTH 3", literal: "'0012'", expected: "001", initial: "" },
  { code: "LANG", length: 1, abap: "c LENGTH 1", literal: "'EN'", expected: "E", initial: "" },
  { code: "CURR", length: 9, decimals: 2, abap: "p LENGTH 5 DECIMALS 2", literal: "'1.005'", expected: "1.01", initial: "0.00" },
  { code: "CUKY", length: 5, abap: "c LENGTH 5", literal: "'USDEUR'", expected: "USDEU", initial: "" },
  { code: "QUAN", length: 13, decimals: 3, abap: "p LENGTH 7 DECIMALS 3", literal: "'2.0005'", expected: "2.001", initial: "0.000" },
  { code: "UNIT", length: 3, abap: "c LENGTH 3", literal: "'KGM2'", expected: "KGM", initial: "" },
  { code: "GEOM_EWKB", length: 0, abap: "xstring", literal: "'A1B2'", expected: "A1B2", initial: "" },
];

const digits = (n: number) => String(n).padStart(6, "0");
const technical = (t: DictionaryType) =>
  `<DATATYPE>${t.code}</DATATYPE><LENG>${digits(t.length)}</LENG><DECIMALS>${digits(t.decimals ?? 0)}</DECIMALS>`;
/** ZDT has the dictionary type itself, ZDV the domain ZDO of it. */
const ddic = (t: DictionaryType) => ({
  ...dtel("ZDT", technical(t)),
  ...doma("ZDO", technical(t)),
  ...dtel("ZDV", "<DOMNAME>ZDO</DOMNAME><REFKIND>D</REFKIND>"),
});

// Each declaration and move of step 6 with the type: TYPES, CONSTANTS and DATA with VALUE, LIKE, CONV, EXACT, MOVE,
// an inline declaration and CLEAR. Every value is written as text, the initial value after CLEAR last.
const program = (type: string, literal: string) => `REPORT zprobe.
TYPES ty TYPE ${type}.
CONSTANTS k TYPE ${type} VALUE ${literal}.
DATA a TYPE ${type} VALUE ${literal}.
DATA b TYPE ty.
DATA c LIKE a.
DATA s TYPE string.
b = k.
c = CONV ty( ${literal} ).
DATA(e) = EXACT ty( a ).
MOVE ${literal} TO a.
DATA(i) = a.
s = |{ k }/{ a }/{ b }/{ c }/{ e }/{ i }/|.
CLEAR a.
s = s && |{ a }|.
WRITE s.`;

for (const t of types) {
  test(`a data element and a domain of ${t.code} give ${t.abap ?? "its type"}`, () => {
    const element = run("prog", program("zdt", t.literal), undefined, ddic(t));
    assert.equal(element.refused, undefined, `${t.code}: refused`);
    const initial = run("prog", `REPORT zprobe.\nDATA a TYPE zdt.\nDATA s TYPE string.\ns = |[{ a }]|.\nWRITE s.`, undefined, ddic(t)).stdout;
    const value = Array(6).fill(t.expected).join("/");
    // WRITE drops the trailing blanks of a line, the initial value of a utclong is all blanks
    assert.equal(element.stdout, `${value}/${initial?.slice(1, -2).trimEnd()}\n`.replace(/ +\n$/, "\n"));
    assert.deepEqual(run("prog", program("zdv", t.literal), undefined, ddic(t)), element, `${t.code}: through the domain`);
    if (t.abap !== undefined) {
      assert.deepEqual(run("prog", program(t.abap, t.literal)), element, `${t.code}: as ${t.abap}`);
    }
  });
}

test("the obsolete dictionary types are refused", () => {
  for (const code of ["DF16_SCL", "DF34_SCL", "PREC", "VARC"]) {
    const t: DictionaryType = { code, length: 2, literal: "'1'", expected: "", initial: "" };
    assert.match(run("prog", "REPORT zprobe.\nDATA a TYPE zdt.", undefined, ddic(t)).refused ?? "", /obsolete data type/, code);
  }
});
