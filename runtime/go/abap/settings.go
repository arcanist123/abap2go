package abap

// User settings, customizing and the session. What ABAP takes from the user master record (date format, decimal
// notation, ...) belongs to the user of a session, not to the process (see the decision in docs/aot_for_abap.md).
// Without a database the settings and the customizing come from the user setup file (docs/spec/user_setup.md).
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
	// Country is the country SET COUNTRY chose for the formats of the session, "" for those of the user.
	Country string
	Sy      Sy
	// handlers has a frame per running TRY, innermost last: the classes of its CATCH clauses (see Try).
	handlers [][][]string
}

// Sy holds the system fields of a session that compiled code sets and reads.
type Sy struct {
	// Index is sy-index: in DO and WHILE the number of the current pass, set before a WHILE condition is
	// evaluated; after the loop it is set back to the value it had before the loop. 0 at the start.
	Index int32
	// Fdpos is sy-fdpos: the offset the last string or byte operator set (see Operate). 0 at the start.
	Fdpos int32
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

type userSetup struct {
	Users      []userRecord              `json:"users"`
	Currencies map[string]*int           `json:"currencies"`
	Countries  map[string]*countryRecord `json:"countries"`
	// TimeZones may only be empty until the shape of an entry is settled.
	TimeZones map[string]json.RawMessage `json:"timeZones"`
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
	c := Customizing{Currencies: map[string]uint8{}, Countries: map[string]Country{}}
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
	if len(setup.TimeZones) > 0 {
		return c, fmt.Errorf("time zones are not supported yet")
	}
	return c, nil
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
