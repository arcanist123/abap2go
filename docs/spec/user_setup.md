# The user setup file

What a compiled program reads from the system at run time without a database: the settings of its users, and the
customizing that the format options of string templates read (the decimals of a currency, the formats of a country,
the rules of a time zone). The design is in [aot_for_abap.md](../aot_for_abap.md), "User settings come from a user
config file; a database overrides it".

**Status (2026-11-30).** The runtime reads the sections `users`, `currencies`, `countries` and `timeZones`
(`runtime/go/abap/settings.go`), and the options `CURRENCY`, `NUMBER`, `DATE`, `TIME`, `TIMESTAMP`, `COUNTRY` and
`TIMEZONE` read them ([templates.md](templates.md)).

## Use

```sh
program --user-setup setup.json --user alice
```

Without `--user-setup` a program runs with the default settings and empty customizing. `--user` may be left out when
the file has exactly one user. A file, user, key or value the runtime cannot use ends the program before it runs,
with exit code 2. An unknown field anywhere in the file is such an error.

## Format

```json
{
  "users": [
    { "user": "alice", "dateFormat": "2", "decimalNotation": "X" },
    { "user": "bob", "language": "D", "dateFormat": "4", "decimalNotation": "Y", "timeFormat": "0", "timeZone": "CET" }
  ],
  "currencies": { "ZZ0": 0, "ZZ3": 3 },
  "countries": {
    "Z1": { "decimalNotation": "X", "dateFormat": "6", "timeFormat": "0" }
  },
  "timeZones": {
    "Z1": { "utcOffset": "+010000", "dst": { "difference": "010000", "variable": [
      { "yearFrom": 1996, "from": { "month": 3, "weekday": 1, "week": 5, "time": "020000" },
        "to": { "month": 10, "weekday": 1, "week": 5, "time": "030000" } } ] } }
  }
}
```

Every section may be left out; a left-out section is empty.

### `users`

One record per user, as the user master record holds them. A session belongs to one user (a command-line run names
it, a service root takes it from the request), so one file serves every user of a binary, and tests run the same
program under different records.

| Field | Values | Default |
|---|---|---|
| `user` | the user name, required, compared without case | |
| `language` | a one-character language key | `E` |
| `dateFormat` | `1` to `6` (`7` to `9`, `A` to `C` not supported yet) | `1` |
| `decimalNotation` | blank, `X`, `Y` | blank |
| `timeFormat` | `0` to `4` | `0` |
| `timeZone` | a time zone key | `UTC` |

The codes are those of the user master record. The time formats are given in [templates.md](templates.md), "The
options that read the session".

| `decimalNotation` | Example | Decimal separator | Thousands separator |
|---|---|---|---|
| blank | 1.234.567,89 | `,` | `.` |
| `X` | 1,234,567.89 | `.` | `,` |
| `Y` | 1 234 567,89 | `,` | blank |

| `dateFormat` | Date |
|---|---|
| `1` | DD.MM.YYYY |
| `2` | MM/DD/YYYY |
| `3` | MM-DD-YYYY |
| `4` | YYYY.MM.DD |
| `5` | YYYY/MM/DD |
| `6` | YYYY-MM-DD |

### `currencies`

The decimals of a currency, as the currency decimals table `TCURX` holds them: a currency key (up to five
characters) mapped to its number of decimals, 0 to 255. Read by the `CURRENCY` option. A key is compared as written,
upper and lower case included, and does not end in a blank.

As in ABAP, the table lists the exceptions only: a currency that is not in it has two decimals. An amount is held as
a `p` with two decimals whatever its currency, and `CURRENCY` places the decimal point by the currency's decimals, so
a missing or wrong entry gives a different amount, not only a different text.

### `countries`

The formats of a country, as the country table `T005X` holds them: a country key (up to three characters) mapped to
its decimal notation, date format and time format, with the codes and defaults of `users`; the same codes are not
supported yet. Read by `COUNTRY` and by the `ENVIRONMENT` values of `NUMBER`, `DATE`, `TIME` and `TIMESTAMP`. A key
is compared as in `currencies`. `COUNTRY` with a key that is not in the table raises `CX_SY_STRG_FORMAT`.

### `timeZones`

The rules of a time zone, as the `TTZ*` tables hold them: a time zone key (up to six characters, ABAP's names such
as `CET`, not IANA names) mapped to one entry with everything those tables say about the zone (shape decided
2026-11-30). Read by `TIMEZONE` ([templates.md](templates.md), which gives the rules and what a zone that is not in
the table gives). Go's time zone database is never used for ABAP time
([aot_for_abap.md](../aot_for_abap.md), "Data-dependent differences", item 7).

| Field | Value | Table column |
|---|---|---|
| `utcOffset` | `+` or `-` and `hhmmss`, standard time minus UTC; required | `TTZR` `UTCSIGN`, `UTCDIFF` |
| `dst` | the daylight saving time rule; left out for a zone without one | `TTZZ` `DSTRULE` |
| `dst.difference` | `hhmmss`, daylight saving time minus standard time; required | `TTZD` `DSTDIFF` |
| `dst.fixed` | periods of single years: `year`, `from` and `to` as `yyyymmdd hhmmss` | `TTZDF` |
| `dst.variable` | yearly rules: `yearFrom`, `from` and `to` | `TTZDV` |

`from` and `to` of a variable rule have `month` (1 to 12), `weekday` (1 Sunday to 7 Saturday), `week` (1 to 4 for the
first to the fourth such weekday of the month, 5 for the last) and `time` (`hhmmss`). A zone has at most one fixed
period per year and one variable rule per `yearFrom`. A `difference` other than `000000` without any fixed or variable
rule is an incomplete rule set: the file is accepted, and using the zone is a runtime error, as in ABAP.

`TIMEZONE` reads only the entry its value names: no key is built in, `UTC` included.

## Rules

- **The file is the system.** The customizing sections stand for the tables of the system the program belongs to.
  Keeping them in step with it is the environment's job, as the consistency of a database is
  ([aot_for_abap.md](../aot_for_abap.md), "The environment is assumed correct"). The runtime ships no tables of its
  own: no ISO 4217 decimals, no country formats, no time zone rules. An empty section behaves as the empty table
  does in ABAP.
- **Read at run time.** A key is looked up when the option runs, also when the source names it as a literal
  (`CURRENCY = 'JPY'`), so one binary runs under different setups.
- **Per session.** The runtime holds the settings and the customizing in the session and passes them as a
  parameter; no runtime code reads a global ([aot_for_abap.md](../aot_for_abap.md), "Per session, not per
  process"). `SET COUNTRY` changes the session's country only.
- **A database overrides it.** With a database, the user master records and the customizing tables are read from
  it, and where they differ from the file, the database's values are used.
- **Test cells name their setup.** A cell of an option that reads customizing runs with a setup of invented keys
  (`ZZ0`, `Z1`), as the cells of [templates.md](templates.md) do; the rules depend on the codes of an entry, not on
  which currency or country has them.
