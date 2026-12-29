package abap

// User settings, customizing and the session. What ABAP takes from the user master record (date format, decimal
// notation, ...) belongs to the user of a session, not to the process (see the decision in docs/aot_for_abap.md).
// Without a database the settings and the customizing come from the user setup file.
// Runtime code that depends on them takes them as a parameter and never reads a global.

import (
	"bytes"
	"encoding/json"
	"fmt"
	"maps"
	"math"
	"os"
	"slices"
	"strings"
	"time"
	"unicode/utf16"
)

// Settings are the user settings of a session. The codes are those of the user master record.
type Settings struct {
	// User is the user name, upper case.
	User string
	// Language is the logon language, a one-character language key such as E.
	Language string
	// DateFormat is the date format: '1' DD.MM.YYYY, '2' MM/DD/YYYY, '3' MM-DD-YYYY, '4' YYYY.MM.DD,
	// '5' YYYY/MM/DD, '6' YYYY-MM-DD. The Japanese, Islamic and Iranian formats are not supported yet.
	DateFormat byte
	// DecimalNotation is the decimal notation: ' ' 1.234.567,89, 'X' 1,234,567.89, 'Y' 1 234 567,89.
	DecimalNotation byte
	// TimeFormat is the time format: '0' 24 hours, '1' and '2' 12 hours from 12 to 11 with AM/PM and am/pm, '3' and '4'
	// 12 hours from 0 to 11 with AM/PM and am/pm.
	TimeFormat byte
	// TimeZone is the user's time zone, such as UTC or CET.
	TimeZone string
}

// DefaultSettings are the settings of a session when no user setup file is given: the initial values of the
// user master record, which mean DD.MM.YYYY and 1.234.567,89.
var DefaultSettings = Settings{User: "", Language: "E", DateFormat: '1', DecimalNotation: ' ', TimeFormat: '0', TimeZone: "UTC"}

// separators are the decimal separator and the thousands separator of the decimal notation.
func (s Settings) separators() (decimal, thousands byte) {
	switch s.DecimalNotation {
	case 'X':
		return '.', ','
	case 'Y':
		return ',', ' '
	}
	return ',', '.'
}

// Customizing is what the format options of string templates read of the system's customizing. It applies to every
// user. The zero value holds empty tables.
type Customizing struct {
	// Currencies has the decimals of the currencies listed, by currency key (see CurrencyDecimals).
	Currencies map[string]uint8
	// Countries has the formats of a country, by country key.
	Countries map[string]Country
	// TimeZones has the rules of a time zone, by time zone key.
	TimeZones map[string]TimeZone
}

// Country is the formats of a country, with the codes of Settings.
type Country struct {
	DecimalNotation byte
	DateFormat      byte
	TimeFormat      byte
}

// CurrencyDecimals is the number of decimals of a currency: two for a currency that is not in the customizing. The key
// is compared as written, without trailing blanks.
func (c Customizing) CurrencyDecimals(currency string) int {
	if d, ok := c.Currencies[currency]; ok {
		return int(d)
	}
	return 2
}

// Session is what a run of a root belongs to: one user, their settings and the customizing.
type Session struct {
	Settings    Settings
	Customizing Customizing
	// Country is the key SET COUNTRY chose for the formats of the session, "" for those of the user (see SetCountry).
	Country string
	Sy      Sy
	// List is the basic list of the program, which WRITE writes in every procedure; nil in a program without one.
	List *List
	// handlers has a frame per running TRY, innermost last (see Try).
	handlers []frame
	// Declared is what the procedures of the program declare with RAISING; nil where it does not matter.
	Declared *Declared
	// places are the calls that searches for a handler met on the Go stack (placeOf).
	places map[uintptr]place
	// loops are the LOOPs over tables of compiled code that run, innermost last (see StartLoop).
	loops []*TabLoop
	// datasets are the files the session has open, by physical name (see OpenDataset).
	datasets map[string]*dataset
}

// Sy holds the system fields of a session that compiled code sets and reads.
type Sy struct {
	// Index is sy-index: in DO and WHILE the number of the current pass, set before a WHILE condition is
	// evaluated; after the loop it is set back to the value it had before the loop. 0 at the start.
	Index int32
	// Fdpos is sy-fdpos: the offset the last string or byte operator set (see Operate). 0 at the start.
	Fdpos int32
	// Subrc is sy-subrc: the return code the last statement that sets it gave, such as INSERT ... INTO TABLE and
	// READ TABLE. 0 at the start.
	Subrc int32
	// Tabix is sy-tabix: the line number of the row a table statement found, inserted or is at. 0 at the start.
	Tabix int32
	// Tfill is sy-tfill: the number of rows of the table that DESCRIBE TABLE described last. 0 at the start.
	Tfill int32
	// Tleng is sy-tleng: the length in bytes of a row of an elementary type of that table. 0 at the start.
	Tleng int32
	// Datum is sy-datum, the system date as a d, and Uzeit is sy-uzeit, the system time as a t: set together when the
	// program starts (see setClock) and not changed after, as GET TIME is not compiled. The system time zone is UTC.
	Datum string
	Uzeit string
	// Uname is sy-uname, the user name as a c of length 12, and Langu is sy-langu, the logon language as one of length 1.
	Uname string
	Langu string
	// Abcde is sy-abcde, the letters A to Z.
	Abcde string
	// Msgid, Msgty, Msgno and Msgv1 to Msgv4 are the fields of the last message. They stay initial, as the statements
	// that send messages are not compiled.
	Msgid, Msgty, Msgno        string
	Msgv1, Msgv2, Msgv3, Msgv4 string
}

// start sets the system fields that a session begins with.
func (sy *Sy) start(settings Settings, t time.Time) {
	sy.setClock(t)
	sy.Uname = MustConvert[string](TypeString, FromUTF8(settings.User), TypeC(12))
	sy.Langu = MustConvert[string](TypeString, FromUTF8(settings.Language), TypeC(1))
	sy.Abcde = FromUTF8("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
	sy.Msgid = Initial(TypeC(20)).(string)
	sy.Msgty = Initial(TypeC(1)).(string)
	sy.Msgno = Initial(TypeN(3)).(string)
	v := Initial(TypeC(50)).(string)
	sy.Msgv1, sy.Msgv2, sy.Msgv3, sy.Msgv4 = v, v, v, v
}

// setClock sets sy-datum and sy-uzeit to the system date and time of one moment, in the system time zone UTC. Go's
// time zone database is not read.
func (sy *Sy) setClock(t time.Time) {
	t = t.UTC()
	sy.Datum = FromUTF8(t.Format("20060102"))
	sy.Uzeit = FromUTF8(t.Format("150405"))
}

// userRecord is one user in the user setup file. Fields left out take the value of DefaultSettings.
type userRecord struct {
	User            string  `json:"user"`
	Language        *string `json:"language"`
	DateFormat      *string `json:"dateFormat"`
	DecimalNotation *string `json:"decimalNotation"`
	TimeFormat      *string `json:"timeFormat"`
	TimeZone        *string `json:"timeZone"`
}

// countryRecord is one country in the user setup file. Fields left out take the value of DefaultSettings.
type countryRecord struct {
	DecimalNotation *string `json:"decimalNotation"`
	DateFormat      *string `json:"dateFormat"`
	TimeFormat      *string `json:"timeFormat"`
}

// timeZoneRecord is one time zone in the user setup file.
type timeZoneRecord struct {
	UtcOffset *string    `json:"utcOffset"`
	DST       *dstRecord `json:"dst"`
}

type dstRecord struct {
	Difference *string `json:"difference"`
	Fixed      []struct {
		Year int    `json:"year"`
		From string `json:"from"`
		To   string `json:"to"`
	} `json:"fixed"`
	Variable []struct {
		YearFrom int               `json:"yearFrom"`
		From     yearlyPointRecord `json:"from"`
		To       yearlyPointRecord `json:"to"`
	} `json:"variable"`
}

type yearlyPointRecord struct {
	Month   int    `json:"month"`
	Weekday int    `json:"weekday"`
	Week    int    `json:"week"`
	Time    string `json:"time"`
}

type userSetup struct {
	Users      []userRecord               `json:"users"`
	Currencies map[string]*int            `json:"currencies"`
	Countries  map[string]*countryRecord  `json:"countries"`
	TimeZones  map[string]*timeZoneRecord `json:"timeZones"`
}

// LoadUserSetup reads the user setup file and returns a new session of user, with the customizing of the file. user may
// be "" when the file has exactly one user.
func LoadUserSetup(file string, user string) (*Session, error) {
	data, err := os.ReadFile(file)
	if err != nil {
		return nil, err
	}
	return parseUserSetup(data, user)
}

func parseUserSetup(data []byte, user string) (*Session, error) {
	var setup userSetup
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&setup); err != nil {
		return nil, fmt.Errorf("user setup: %w", err)
	}
	settings, err := setup.user(user)
	if err != nil {
		return nil, err
	}
	customizing, err := setup.customizing()
	if err != nil {
		return nil, fmt.Errorf("user setup: %w", err)
	}
	return &Session{Settings: settings, Customizing: customizing}, nil
}

// user is the settings of the user named, or of the only one.
func (setup *userSetup) user(user string) (Settings, error) {
	user = strings.ToUpper(user)
	var found *userRecord
	for i := range setup.Users {
		r := &setup.Users[i]
		if r.User == "" {
			return Settings{}, fmt.Errorf("user setup: record %d has no user", i+1)
		}
		if strings.ToUpper(r.User) == user || user == "" && len(setup.Users) == 1 {
			found = r
		}
	}
	if found == nil {
		if user == "" {
			return Settings{}, fmt.Errorf("user setup: %d users, name one with --user", len(setup.Users))
		}
		return Settings{}, fmt.Errorf("user setup: no user %s", user)
	}
	return found.settings()
}

func (r *userRecord) settings() (Settings, error) {
	s := DefaultSettings
	s.User = strings.ToUpper(r.User)
	if r.Language != nil {
		if len(*r.Language) != 1 {
			return s, fmt.Errorf("user %s: language %q is not a one-character language key", s.User, *r.Language)
		}
		s.Language = strings.ToUpper(*r.Language)
	}
	if err := setFormats(r.DateFormat, r.DecimalNotation, r.TimeFormat,
		&s.DateFormat, &s.DecimalNotation, &s.TimeFormat); err != nil {
		return s, fmt.Errorf("user %s: %w", s.User, err)
	}
	if r.TimeZone != nil {
		if *r.TimeZone == "" {
			return s, fmt.Errorf("user %s: empty time zone", s.User)
		}
		s.TimeZone = *r.TimeZone
	}
	return s, nil
}

// setFormats checks the codes a record gives for the formats and sets them; a code left out keeps its value.
func setFormats(date, decimal, time *string, dateFormat, decimalNotation, timeFormat *byte) error {
	if date != nil {
		switch v := *date; v {
		case "1", "2", "3", "4", "5", "6":
			*dateFormat = v[0]
		case "7", "8", "9", "A", "B", "C":
			return fmt.Errorf("date format %s is not supported yet", v)
		default:
			return fmt.Errorf("date format %q is not a date format (1 to 9, A to C)", v)
		}
	}
	if decimal != nil {
		switch v := *decimal; v {
		case "", " ":
			*decimalNotation = ' '
		case "X", "Y":
			*decimalNotation = v[0]
		default:
			return fmt.Errorf("decimal notation %q is not a decimal notation (blank, X, Y)", v)
		}
	}
	if time != nil {
		switch v := *time; v {
		case "0", "1", "2", "3", "4":
			*timeFormat = v[0]
		default:
			return fmt.Errorf("time format %q is not a time format (0 to 4)", v)
		}
	}
	return nil
}

// customizing checks every entry of the customizing sections, in the order of their keys.
func (setup *userSetup) customizing() (Customizing, error) {
	c := Customizing{Currencies: map[string]uint8{}, Countries: map[string]Country{},
		TimeZones: map[string]TimeZone{}}
	for _, key := range slices.Sorted(maps.Keys(setup.Currencies)) {
		if err := checkKey("currency", key, 5); err != nil {
			return c, err
		}
		d := setup.Currencies[key]
		if d == nil || *d < 0 || *d > math.MaxUint8 {
			return c, fmt.Errorf("currency %s: the number of decimals is to be 0 to 255", key)
		}
		c.Currencies[key] = uint8(*d)
	}
	for _, key := range slices.Sorted(maps.Keys(setup.Countries)) {
		if err := checkKey("country", key, 3); err != nil {
			return c, err
		}
		r := setup.Countries[key]
		if r == nil {
			return c, fmt.Errorf("country %s: no formats", key)
		}
		country := Country{DecimalNotation: DefaultSettings.DecimalNotation, DateFormat: DefaultSettings.DateFormat,
			TimeFormat: DefaultSettings.TimeFormat}
		if err := setFormats(r.DateFormat, r.DecimalNotation, r.TimeFormat,
			&country.DateFormat, &country.DecimalNotation, &country.TimeFormat); err != nil {
			return c, fmt.Errorf("country %s: %w", key, err)
		}
		c.Countries[key] = country
	}
	for _, key := range slices.Sorted(maps.Keys(setup.TimeZones)) {
		if err := checkKey("time zone", key, timeZoneKeyLength); err != nil {
			return c, err
		}
		r := setup.TimeZones[key]
		if r == nil {
			return c, fmt.Errorf("time zone %s: no rules", key)
		}
		zone, err := r.zone()
		if err != nil {
			return c, fmt.Errorf("time zone %s: %w", key, err)
		}
		c.TimeZones[key] = zone
	}
	return c, nil
}

// zone is the rule set of a record. A daylight saving time rule without any period is accepted: using it is a runtime
// error.
func (r *timeZoneRecord) zone() (TimeZone, error) {
	var z TimeZone
	if r.UtcOffset == nil || len(*r.UtcOffset) != 7 || (*r.UtcOffset)[0] != '+' && (*r.UtcOffset)[0] != '-' {
		return z, fmt.Errorf("utcOffset is to be a sign and hhmmss")
	}
	offset, ok := timeOfDay((*r.UtcOffset)[1:])
	if !ok {
		return z, fmt.Errorf("utcOffset %q is to be a sign and hhmmss", *r.UtcOffset)
	}
	if (*r.UtcOffset)[0] == '-' {
		offset = -offset
	}
	z.Offset = offset
	if r.DST == nil {
		return z, nil
	}
	d := &DST{Fixed: map[int]FixedPeriod{}}
	if r.DST.Difference == nil {
		return z, fmt.Errorf("dst has no difference")
	}
	if d.Difference, ok = timeOfDay(*r.DST.Difference); !ok {
		return z, fmt.Errorf("difference %q is to be hhmmss", *r.DST.Difference)
	}
	for _, f := range r.DST.Fixed {
		from, ok1 := localTime(f.From)
		to, ok2 := localTime(f.To)
		if !ok1 || !ok2 || f.Year < 1 || f.Year > 9999 {
			return z, fmt.Errorf("fixed rule of %d: a year, and from and to as yyyymmdd hhmmss, are required", f.Year)
		}
		if _, twice := d.Fixed[f.Year]; twice {
			return z, fmt.Errorf("two fixed rules of %d", f.Year)
		}
		d.Fixed[f.Year] = FixedPeriod{from, to}
	}
	for _, v := range r.DST.Variable {
		from, ok1 := v.From.point()
		to, ok2 := v.To.point()
		if !ok1 || !ok2 || v.YearFrom < 1 || v.YearFrom > 9999 {
			return z, fmt.Errorf("variable rule from %d: month 1 to 12, weekday 1 to 7, week 1 to 5 and a time hhmmss "+
				"are required", v.YearFrom)
		}
		d.Variable = append(d.Variable, VariableRule{v.YearFrom, from, to})
	}
	slices.SortFunc(d.Variable, func(a, b VariableRule) int { return a.YearFrom - b.YearFrom })
	for i := 1; i < len(d.Variable); i++ {
		if d.Variable[i].YearFrom == d.Variable[i-1].YearFrom {
			return z, fmt.Errorf("two variable rules from %d", d.Variable[i].YearFrom)
		}
	}
	z.DST = d
	return z, nil
}

// timeOfDay is the seconds of hhmmss.
func timeOfDay(s string) (int, bool) {
	v, ok := digitsValue(s)
	if !ok || len(s) != 6 || v/10000 > 23 || v/100%100 > 59 || v%100 > 59 {
		return 0, false
	}
	return v/10000*3600 + v/100%100*60 + v%100, true
}

// localTime reads yyyymmdd hhmmss.
func localTime(s string) (LocalTime, bool) {
	if len(s) != 15 || s[8] != ' ' {
		return 0, false
	}
	v, ok1 := digitsValue(s[:8])
	second, ok2 := timeOfDay(s[9:])
	if !ok1 || !ok2 || !validDate(v/10000, v/100%100, v%100) {
		return 0, false
	}
	return LocalTime(int64(dayNumber(v/10000, v/100%100, v%100))*secondsPerDay + int64(second)), true
}

func (r yearlyPointRecord) point() (YearlyPoint, bool) {
	second, ok := timeOfDay(r.Time)
	ok = ok && r.Month >= 1 && r.Month <= 12 && r.Weekday >= 1 && r.Weekday <= 7 && r.Week >= 1 && r.Week <= 5
	return YearlyPoint{r.Month, r.Weekday, r.Week, second}, ok
}

// checkKey checks a key of a customizing section: 1 to length characters, as a key field holds them.
func checkKey(what, key string, length int) error {
	if n := len(utf16.Encode([]rune(key))); n == 0 || n > length || strings.HasSuffix(key, " ") {
		return fmt.Errorf("%s key %q is not 1 to %d characters without trailing blanks", what, key, length)
	}
	return nil
}

// sessionFromArgs is the session a command-line run asks for: --user-setup <file> [--user <name>], or the default
// settings without arguments.
func sessionFromArgs(args []string) (*Session, error) {
	file, user := "", ""
	for i := 0; i < len(args); i += 2 {
		if i+1 >= len(args) {
			return nil, fmt.Errorf("%s needs a value", args[i])
		}
		switch args[i] {
		case "--user-setup":
			file = args[i+1]
		case "--user":
			user = args[i+1]
		default:
			return nil, fmt.Errorf("unknown argument %s", args[i])
		}
	}
	if file == "" {
		if user != "" {
			return nil, fmt.Errorf("--user needs --user-setup")
		}
		return &Session{Settings: DefaultSettings}, nil
	}
	return LoadUserSetup(file, user)
}
