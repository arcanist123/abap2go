package abap

import (
	"bytes"
	"errors"
	"maps"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

const setupFile = `{
  "users": [
    { "user": "alice", "dateFormat": "2", "decimalNotation": "X", "timeZone": "EST" },
    { "user": "BOB", "language": "D", "dateFormat": "4", "decimalNotation": "Y", "timeFormat": "0" }
  ]
}`

func TestUserSetup(t *testing.T) {
	alice, err := parseUserSetup([]byte(setupFile), "ALICE")
	if err != nil {
		t.Fatal(err)
	}
	want := Settings{User: "ALICE", Language: "E", DateFormat: '2', DecimalNotation: 'X', TimeFormat: '0', TimeZone: "EST"}
	if alice.Settings != want {
		t.Errorf("alice: got %+v, want %+v", alice.Settings, want)
	}
	bob, err := parseUserSetup([]byte(setupFile), "bob")
	if err != nil {
		t.Fatal(err)
	}
	want = Settings{User: "BOB", Language: "D", DateFormat: '4', DecimalNotation: 'Y', TimeFormat: '0', TimeZone: "UTC"}
	if bob.Settings != want {
		t.Errorf("bob: got %+v, want %+v", bob.Settings, want)
	}
	one, err := parseUserSetup([]byte(`{"users": [{"user": "carol"}]}`), "")
	if err != nil {
		t.Fatal(err)
	}
	want = Settings{User: "CAROL", Language: "E", DateFormat: '1', DecimalNotation: ' ', TimeFormat: '0', TimeZone: "UTC"}
	if one.Settings != want {
		t.Errorf("carol: got %+v, want %+v", one.Settings, want)
	}
}

func TestUserSetupRefused(t *testing.T) {
	cases := []struct{ file, user, err string }{
		{setupFile, "", "2 users, name one with --user"},
		{setupFile, "DAVE", "no user DAVE"},
		{`{"users": [{"user": "a", "dateFormat": "7"}]}`, "", "date format 7 is not supported yet"},
		{`{"users": [{"user": "a", "dateFormat": "0"}]}`, "", "is not a date format"},
		{`{"users": [{"user": "a", "decimalNotation": "Z"}]}`, "", "is not a decimal notation"},
		{`{"users": [{"user": "a", "timeFormat": "5"}]}`, "", `time format "5" is not a time format`},
		{`{"users": [{"user": "a", "datfm": "1"}]}`, "", "unknown field"},
		{`{"users": [{"dateFormat": "1"}]}`, "", "has no user"},
	}
	for _, c := range cases {
		_, err := parseUserSetup([]byte(c.file), c.user)
		if err == nil || !strings.Contains(err.Error(), c.err) {
			t.Errorf("%s / %q: got %v, want %q", c.file, c.user, err, c.err)
		}
	}
}

func TestUserSetupCustomizing(t *testing.T) {
	s, err := parseUserSetup([]byte(`{
		"users": [{"user": "a"}, {"user": "b"}],
		"currencies": {"ZZ0": 0, "ZZ3": 3, "ZZ255": 255, "zz0": 4},
		"countries": {"Z1": {"decimalNotation": "X", "dateFormat": "6", "timeFormat": "0"}, "Z2": {}},
		"timeZones": {}
	}`), "b")
	if err != nil {
		t.Fatal(err)
	}
	if s.Settings.User != "B" {
		t.Errorf("user %q", s.Settings.User)
	}
	for key, want := range map[string]int{"ZZ0": 0, "ZZ3": 3, "ZZ255": 255, "zz0": 4, "zz3": 2, "ZZ9": 2, "": 2} {
		if got := s.Customizing.CurrencyDecimals(key); got != want {
			t.Errorf("decimals of %q: got %d, want %d", key, got, want)
		}
	}
	want := map[string]Country{
		"Z1": {DecimalNotation: 'X', DateFormat: '6', TimeFormat: '0'},
		"Z2": {DecimalNotation: ' ', DateFormat: '1', TimeFormat: '0'},
	}
	if !maps.Equal(s.Customizing.Countries, want) {
		t.Errorf("countries: got %+v, want %+v", s.Customizing.Countries, want)
	}

	// sections left out are empty
	s, err = parseUserSetup([]byte(`{"users": [{"user": "a"}]}`), "")
	if err != nil {
		t.Fatal(err)
	}
	c := s.Customizing
	if len(c.Currencies) != 0 || len(c.Countries) != 0 || c.CurrencyDecimals("ZZ0") != 2 {
		t.Errorf("no customizing: %+v", s.Customizing)
	}
}

func TestUserSetupCustomizingRefused(t *testing.T) {
	cases := []struct{ sections, err string }{
		{`"currency": {}`, "unknown field"},
		{`"currencies": {"": 0}`, `currency key "" is not 1 to 5 characters`},
		{`"currencies": {"ZZZZZZ": 0}`, "is not 1 to 5 characters"},
		{`"currencies": {"ZZ ": 0}`, "without trailing blanks"},
		{`"currencies": {"ZZ0": -1}`, "currency ZZ0: the number of decimals is to be 0 to 255"},
		{`"currencies": {"ZZ0": 256}`, "currency ZZ0: the number of decimals is to be 0 to 255"},
		{`"currencies": {"ZZ0": null}`, "currency ZZ0: the number of decimals is to be 0 to 255"},
		{`"currencies": {"ZZ0": 1.5}`, "cannot unmarshal"},
		{`"currencies": {"ZZ0": "2"}`, "cannot unmarshal"},
		{`"countries": {"Z111": {}}`, `country key "Z111" is not 1 to 3 characters`},
		{`"countries": {"Z1": null}`, "country Z1: no formats"},
		{`"countries": {"Z1": {"language": "E"}}`, "unknown field"},
		{`"countries": {"Z1": {"dateFormat": "A"}}`, "country Z1: date format A is not supported yet"},
		{`"countries": {"Z1": {"decimalNotation": "Z"}}`, `country Z1: decimal notation "Z" is not a decimal notation`},
		{`"countries": {"Z1": {"timeFormat": "5"}}`, `country Z1: time format "5" is not a time format`},
		{`"timeZones": {"ZZZZZZZ": {"utcOffset": "+010000"}}`, "is not 1 to 6 characters"},
		{`"timeZones": {"Z1": null}`, "time zone Z1: no rules"},
		{`"timeZones": {"Z1": {}}`, "time zone Z1: utcOffset is to be a sign and hhmmss"},
		{`"timeZones": {"Z1": {"utcOffset": "+240000"}}`, `utcOffset "+240000" is to be a sign and hhmmss`},
		{`"timeZones": {"Z1": {"utcOffset": "+010000", "dst": {}}}`, "dst has no difference"},
		{`"timeZones": {"Z1": {"utcOffset": "+010000", "dst": {"difference": "1"}}}`, `difference "1" is to be hhmmss`},
		{`"timeZones": {"Z1": {"utcOffset": "+010000", "dst": {"difference": "010000", "fixed": [
			{"year": 2020, "from": "20200230 000000", "to": "20201001 000000"}]}}}`, "fixed rule of 2020"},
		{`"timeZones": {"Z1": {"utcOffset": "+010000", "dst": {"difference": "010000", "variable": [
			{"yearFrom": 2020, "from": {"month": 3, "weekday": 8, "week": 5, "time": "020000"},
			"to": {"month": 10, "weekday": 1, "week": 5, "time": "030000"}}]}}}`, "variable rule from 2020"},
	}
	for _, c := range cases {
		file := `{"users": [{"user": "a"}], ` + c.sections + `}`
		_, err := parseUserSetup([]byte(file), "")
		if err == nil || !strings.Contains(err.Error(), c.err) {
			t.Errorf("%s: got %v, want %q", c.sections, err, c.err)
		}
	}
}

// A user setup that cannot be used ends a program with exit code 2 before its root runs. The test runs its own binary
// as that program.
func TestRunRefusesUserSetup(t *testing.T) {
	if file := os.Getenv("ABAP_TEST_USER_SETUP"); file != "" {
		os.Args = []string{os.Args[0], "--user-setup", file}
		Run(func(*Session) { os.Stdout.WriteString("the root ran") })
		os.Exit(0)
	}
	dir := t.TempDir()
	for name, content := range map[string]string{
		"unknown field": `{"users": [{"user": "a"}], "currency": {}}`,
		"bad entry":     `{"users": [{"user": "a"}], "currencies": {"ZZ0": -1}}`,
		"no file":       "",
	} {
		file := filepath.Join(dir, name+".json")
		if content != "" {
			if err := os.WriteFile(file, []byte(content), 0o600); err != nil {
				t.Fatal(err)
			}
		}
		cmd := exec.Command(os.Args[0], "-test.run=^TestRunRefusesUserSetup$")
		cmd.Env = append(os.Environ(), "ABAP_TEST_USER_SETUP="+file)
		var stdout, stderr bytes.Buffer
		cmd.Stdout, cmd.Stderr = &stdout, &stderr
		var exit *exec.ExitError
		if err := cmd.Run(); !errors.As(err, &exit) || exit.ExitCode() != 2 {
			t.Errorf("%s: got %v, want exit code 2", name, err)
		}
		if stdout.Len() != 0 || !strings.Contains(stderr.String(), Usage) {
			t.Errorf("%s: stdout %q, stderr %q", name, stdout.String(), stderr.String())
		}
	}
}

func TestSessionFromArgs(t *testing.T) {
	s, err := sessionFromArgs(nil)
	if err != nil || s.Settings != DefaultSettings {
		t.Errorf("no arguments: %+v, %v", s, err)
	}
	for _, args := range [][]string{{"--user", "A"}, {"--user-setup"}, {"-x", "1"}} {
		if _, err := sessionFromArgs(args); err == nil {
			t.Errorf("%v: no error", args)
		}
	}
}
