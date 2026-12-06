package abap

// The format options of a string template that read the session: the decimals of a currency (CURRENCY), the formats of
// the user, of SET COUNTRY and of a country (NUMBER, DATE, TIME, TIMESTAMP, COUNTRY), see docs/spec/templates.md.

import (
	"fmt"
	"math"
	"math/big"
	"strings"
	"unicode/utf16"
)

const (
	currencyKeyLength = 5
	countryKeyLength  = 3
	// styleCurrency is the value of STYLE that, with CURRENCY, writes the number itself with the sign as postfix.
	styleCurrency int32 = 7
)

// customizingKey is the key a character-like value gives: its first length code units, without trailing blanks.
func customizingKey(value string, length int) string {
	if len(value) > 2*length {
		value = value[:2*length]
	}
	return strings.TrimRight(ToUTF8(value), " ")
}

// timeZoneKeyLength is the length of a time zone key.
const timeZoneKeyLength = 6

// timeZoneValue is the value of TIMEZONE: a string as it is, any other character-like value without its trailing
// blanks. "" is an initial value.
func timeZoneValue(t Type, value string) string {
	if t.Kind == KindString {
		return ToUTF8(value)
	}
	return strings.TrimRight(ToUTF8(value), " ")
}

// zone is the time zone a value that is not initial names. A value longer than a key, trailing blanks of a string
// included, names none.
func (s *settings) zone() (TimeZone, bool) {
	if len(utf16.Encode([]rune(s.timeZone))) > timeZoneKeyLength {
		return TimeZone{}, false
	}
	z, ok := s.customizing().TimeZones[strings.TrimRight(s.timeZone, " ")]
	return z, ok
}

// localTicks is a UTC time, in ticks since 0001-01-01, as the local time of the zone of TIMEZONE: unshifted for an
// initial value. known is false for a zone that is not in the customizing, inRange for a local time outside the
// calendar. The error is that of an incomplete rule set.
func (s *settings) localTicks(utc int64) (local int64, known, inRange bool, err error) {
	if s.timeZone == "" {
		return utc, true, true, nil
	}
	z, ok := s.zone()
	if !ok {
		return utc, false, true, nil
	}
	offset, ok := z.offsetAt(utc / ticksPerSecond)
	if !ok {
		return 0, true, false, &RuntimeError{Name: "CONVERT_TSTMP_INCONSISTENT_TAB",
			Text: "the daylight saving time rule of a time zone is missing"}
	}
	local = utc + int64(offset)*ticksPerSecond
	return local, true, local >= 0 && local < int64(maxDayNumber+1)*ticksPerDay, nil
}

// shiftedUtclong is a utclong in the local time of TIMEZONE. The initial value stays, and the first tick of the
// calendar is not shifted. A time stamp in the last second is taken for the last tick, which is not shifted either. A
// zone that is not in the customizing, and a local time outside the calendar, raise CX_SY_CONVERSION_NO_DATE_TIME.
func (s *settings) shiftedUtclong(u Utclong) (Utclong, error) {
	const end = int64(maxDayNumber+1) * ticksPerDay
	ticks := max(int64(u)-1, 0)
	local, known, inRange, err := s.localTicks(ticks)
	switch {
	case err != nil:
		return 0, err
	case !known:
		return 0, errNoDateTime
	case ticks == 0:
		return u, nil
	case ticks >= end-ticksPerSecond:
		return Utclong(end), nil
	case !inRange:
		return 0, errNoDateTime
	}
	return Utclong(local + 1), nil
}

// shiftedStamp is the 14 digits of a time stamp in a p in the local time of TIMEZONE. They stay as they are for digits
// that are no time stamp, for the first second of the calendar, for a zone that is not in the customizing and for a
// local time outside the calendar.
func (s *settings) shiftedStamp(digits string) (string, error) {
	if s.timeZone == "" || !validStamp(digits) {
		return digits, nil
	}
	n := func(from, to int) int {
		v, _ := digitsValue(digits[from:to])
		return v
	}
	utc := int64(dayNumber(n(0, 4), n(4, 6), n(6, 8)))*ticksPerDay +
		int64(n(8, 10)*3600+n(10, 12)*60+n(12, 14))*ticksPerSecond
	local, known, inRange, err := s.localTicks(utc)
	if err != nil || !known || !inRange || utc == 0 {
		return digits, err
	}
	y, m, d := dateOf(int(local / ticksPerDay))
	t := local % ticksPerDay / ticksPerSecond
	return fmt.Sprintf("%04d%02d%02d%02d%02d%02d", y, m, d, t/3600, t/60%60, t%60), nil
}

// customizing is that of the session, empty without one.
func (s *settings) customizing() Customizing {
	if s.session == nil {
		return Customizing{}
	}
	return s.session.Customizing
}

// checkCountry is CX_SY_STRG_FORMAT for a COUNTRY that is not initial and not in the customizing.
func (s *settings) checkCountry() error {
	if s.given[OptionCountry] && s.country != "" {
		if _, ok := s.customizing().Countries[s.country]; !ok {
			return errStrgFormat
		}
	}
	return nil
}

// userFormats are the formats of the session's user.
func (s *settings) userFormats() Country {
	u := DefaultSettings
	if s.session != nil {
		u = s.session.Settings
	}
	return Country{DecimalNotation: u.DecimalNotation, DateFormat: u.DateFormat, TimeFormat: u.TimeFormat}
}

// environmentFormats are the formats of the country SET COUNTRY chose, unknownCountry for a key that is not in the
// customizing, and without one those of the user.
func (s *settings) environmentFormats() Country {
	if s.session != nil && s.session.Country != "" {
		if c, ok := s.session.Customizing.Countries[s.session.Country]; ok {
			return c
		}
		return unknownCountry
	}
	return s.userFormats()
}

// unknownCountry are the formats SET COUNTRY sets for a key that is not in the customizing: a decimal point with a
// comma between the thousands, mm/dd/yyyy and the 24-hour format.
var unknownCountry = Country{DecimalNotation: 'X', DateFormat: '2', TimeFormat: '0'}

// SetCountry is SET COUNTRY with the character-like value of its operand: the formats of the environment become those
// of the country its first three code units name without trailing blanks, compared as written, and sy-subrc 0; for a
// key that is not in the customizing, those of unknownCountry and 4. An empty value or one whose first character is a
// blank sets back the formats of the user, with 0.
func SetCountry(session *Session, value string) int32 {
	if value == "" || value[0] == 0 && value[1] == ' ' {
		session.Country = ""
		return 0
	}
	session.Country = customizingKey(value, countryKeyLength)
	if _, ok := session.Customizing.Countries[session.Country]; !ok {
		return 4
	}
	return 0
}

// countryFormats are the formats of the country of COUNTRY, those of the user for an initial one.
func (s *settings) countryFormats() Country {
	if s.country == "" {
		return s.userFormats()
	}
	return s.customizing().Countries[s.country]
}

// separatorsOf are the decimal separator and the thousands separator of a decimal notation.
func separatorsOf(c Country) (decimal, thousands byte) {
	return Settings{DecimalNotation: c.DecimalNotation}.separators()
}

// --- numbers

// localizedNumberText is the text of a number with CURRENCY, and with the separators of NUMBER or COUNTRY.
func localizedNumberText(x templateOperand, s *settings) (string, error) {
	var text string
	var err error
	if s.given[OptionCurrency] {
		text, err = currencyText(x, s)
	} else {
		text, err = templateNumberText(x, s)
	}
	if err != nil {
		return "", err
	}
	var formats Country
	if s.given[OptionCountry] {
		formats = s.countryFormats()
	} else {
		if err := s.check(OptionNumber, -1, NumberEnvironment); err != nil {
			return "", err
		}
		switch s.get(OptionNumber, NumberRaw) {
		case NumberUser:
			formats = s.userFormats()
		case NumberEnvironment:
			formats = s.environmentFormats()
		default:
			return text, nil
		}
	}
	style := s.get(OptionStyle, StyleNone)
	// an f takes thousands separators with STYLE only
	group := x.t.Kind != KindF || style != StyleNone
	decimalSep, thousands := separatorsOf(formats)
	return separated(text, decimalSep, thousands, group), nil
}

// separated puts the decimal separator into the text of a number and, in mathematical notation, thousands separators
// into its integer digits, from the right and as many as the longest text allows.
func separated(text string, decimalSep, thousands byte, group bool) string {
	rest := strings.TrimPrefix(text, "-")
	sign := text[:len(text)-len(rest)]
	digits := 0
	for digits < len(rest) && rest[digits] >= '0' && rest[digits] <= '9' {
		digits++
	}
	integer, tail := rest[:digits], strings.Replace(rest[digits:], ".", string(rune(decimalSep)), 1)
	if group && !strings.ContainsAny(text, "E*") {
		room := maxNumberText - len(text)
		integer = groupDigits(integer, thousands, max(room, 0))
	}
	return sign + integer + tail
}

// groupDigits puts the thousands separator into the integer digits, at most groups times, from the right.
func groupDigits(digits string, sep byte, groups int) string {
	var b strings.Builder
	n := len(digits)
	for i := 0; i < n; i++ {
		if left := n - i; i > 0 && left%3 == 0 && left/3 <= groups {
			b.WriteByte(sep)
		}
		b.WriteByte(digits[i])
	}
	return b.String()
}

// currencyText is the text of a number with CURRENCY, with '-' in front of a negative one unless the sign is a postfix.
func currencyText(x templateOperand, s *settings) (string, error) {
	places := s.customizing().CurrencyDecimals(s.currency)
	style := s.get(OptionStyle, StyleNone)
	if style != StyleNone && style != styleCurrency {
		return "", errStrgFormat
	}
	var d decimal
	switch {
	case x.calculated != nil:
		d = *x.calculated
	case x.t.Kind == KindF:
		v := x.v.(float64)
		if isSpecialFloat(v) { // as without CURRENCY
			return templateNumberText(x, s)
		}
		d = floatDecimal(v, 17)
	case x.t.Kind == KindDecfloat16 || x.t.Kind == KindDecfloat34:
		d = x.v.(Decfloat).decimal()
		if d.special() {
			return asteriskText, nil
		}
	default:
		var ok bool
		if d, ok = numericDecimal(x.t, x.v); !ok {
			panic(fmt.Sprintf("abap: no number %v in a string template", x.t))
		}
	}
	decimals := optionalInt{int32(places), true}
	switch {
	case style == styleCurrency:
		// the number itself, filled with zeros to the decimals of the currency and never rounded
		decimals.set = places > 0 && -d.normalized().exp <= places
		if x.t.Kind == KindF {
			d = d.normalized()
		}
		return styledText(d, StyleSignAsPostfix, decimals, optionalInt{})
	case x.t.Kind == KindDecfloat16 || x.t.Kind == KindDecfloat34:
		// the sign is a postfix unless SIGN names a form
		if s.get(OptionSign, 0) != 0 {
			return styledText(d, StyleSimple, decimals, optionalInt{})
		}
		return styledText(d, StyleSignAsPostfix, decimals, optionalInt{})
	case x.t.Kind == KindF:
		// as DECIMALS
		return floatDecimals(d, decimals.v, maxFloatText), nil
	case x.calculated != nil:
		// as DECIMALS, so more than 14 decimals end the program
		return packedText(d, decimals.v)
	}
	// a whole number, and the digits of a p whatever its decimals, with the point placed by the currency
	return pointed(d, places), nil
}

// pointed is the coefficient of d with a decimal point in front of its last places digits.
func pointed(d decimal, places int) string {
	digits := new(big.Int).Abs(d.coef).String()
	if len(digits) <= places {
		digits = strings.Repeat("0", places+1-len(digits)) + digits
	}
	if places > 0 {
		digits = digits[:len(digits)-places] + "." + digits[len(digits)-places:]
	}
	return signOf(d) + digits
}

// --- date and time

// dateText is a d with DATE or COUNTRY. The characters of the field are placed as they are, valid date or not.
func dateText(value string, s *settings) (string, error) {
	y, m, d := value[:8], value[8:12], value[12:]
	var formats Country
	if s.given[OptionCountry] {
		formats = s.countryFormats()
	} else {
		if err := s.check(OptionDate, DateRaw, DateEnvironment); err != nil {
			return "", err
		}
		switch s.get(OptionDate, DateRaw) {
		case DateUser:
			formats = s.userFormats()
		case DateEnvironment:
			formats = s.environmentFormats()
		case DateISO:
			return isoDate(y, m, d), nil
		default:
			return textTrimRight(value, " "), nil
		}
	}
	return textTrimRight(formattedDate(formats.DateFormat, y, m, d), " "), nil
}

// isoDate is yyyy-mm-dd, of ABAP text.
func isoDate(y, m, d string) string { return y + unit('-') + m + unit('-') + d }

// formattedDate is the year, month and day (ABAP text) in a date format.
func formattedDate(format byte, y, m, d string) string {
	switch format {
	case '1':
		return d + unit('.') + m + unit('.') + y
	case '2':
		return m + unit('/') + d + unit('/') + y
	case '3':
		return m + unit('-') + d + unit('-') + y
	case '4':
		return y + unit('.') + m + unit('.') + d
	case '5':
		return y + unit('/') + m + unit('/') + d
	}
	return isoDate(y, m, d)
}

// timeText is a t with TIME or COUNTRY, in the time format of the formats.
func timeText(value string, s *settings) (string, error) {
	var formats Country
	if s.given[OptionCountry] {
		formats = s.countryFormats()
	} else {
		if err := s.check(OptionTime, TimeRaw, TimeEnvironment); err != nil {
			return "", err
		}
		switch s.get(OptionTime, TimeRaw) {
		case TimeUser:
			formats = s.userFormats()
		case TimeEnvironment:
			formats = s.environmentFormats()
		case TimeISO:
			return value[:4] + unit(':') + value[4:8] + unit(':') + value[8:], nil
		default:
			return textTrimRight(value, " "), nil
		}
	}
	hour, suffix := twelveHours(formats.TimeFormat, ToUTF8(value[:4]))
	if suffix == "" {
		return textTrimRight(value[:4]+unit(':')+value[4:8]+unit(':')+value[8:], " "), nil
	}
	// the suffix of a 12-hour format keeps the blanks in front of it
	return FromUTF8(hour) + unit(':') + value[4:8] + unit(':') + value[8:] + FromUTF8(suffix), nil
}

// twelveHours is the hour of a time in a time format, and what follows the time: nothing in the 24-hour format. An
// hour of two digits up to 23 is turned into its 12-hour form, 24 is after noon and stays, and every other text is
// before noon and stays.
func twelveHours(format byte, hour string) (string, string) {
	if format < '1' {
		return hour, ""
	}
	suffix := " AM"
	if len(hour) == 2 && isDigit(hour[0]) && isDigit(hour[1]) {
		h := int(hour[0]-'0')*10 + int(hour[1]-'0')
		if h >= 12 && h <= 24 {
			suffix = " PM"
		}
		if h <= 23 {
			h %= 12
			if h == 0 && (format == '1' || format == '2') {
				h = 12
			}
			hour = fmt.Sprintf("%02d", h)
		}
	}
	if format == '2' || format == '4' {
		suffix = strings.ToLower(suffix)
	}
	return hour, suffix
}

func isDigit(c byte) bool { return c >= '0' && c <= '9' }

// --- time stamps

// isTimestamp reports an embedded expression that is formatted as a time stamp: with TIMESTAMP or TIMEZONE, and with
// COUNTRY a utclong or a p of the length and the decimals of a time stamp.
func (s *settings) isTimestamp(x templateOperand) bool {
	if s.get(OptionTimestamp, TimestampNone) != TimestampNone || s.given[OptionTimezone] {
		return true
	}
	if !s.given[OptionCountry] || x.calculated != nil {
		return false
	}
	return x.t.Kind == KindUtclong || isPackedStamp(x.t)
}

// isPackedStamp reports the types of the time stamps in packed numbers, TIMESTAMP and TIMESTAMPL.
func isPackedStamp(t Type) bool {
	return t.Kind == KindP && (t.Length == 8 && t.Decimals == 0 || t.Length == 11 && t.Decimals == 7)
}

// timestampText is a utclong, or a time stamp in a p, with TIMESTAMP or COUNTRY.
func timestampText(x templateOperand, s *settings) (string, error) {
	form := TimestampEnvironment
	var formats Country
	if s.given[OptionCountry] {
		if s.given[OptionCurrency] {
			return "", &RuntimeError{Name: "RUNT_ILLEGAL_SWITCH", Text: "CURRENCY and COUNTRY on a time stamp"}
		}
		formats = s.countryFormats()
	} else {
		if err := s.check(OptionTimestamp, TimestampNone, TimestampEnvironment); err != nil {
			return "", err
		}
		form = s.get(OptionTimestamp, TimestampNone)
		if form == TimestampNone { // TIMEZONE alone, with TIMESTAMP as without it
			form = TimestampSpace
		}
		switch form {
		case TimestampUser:
			formats = s.userFormats()
		case TimestampEnvironment:
			formats = s.environmentFormats()
		}
	}
	// an invalid number of decimals of a utclong is reported before the time zone is read
	if d := s.get(OptionDecimals, math.MinInt32); x.t.Kind == KindUtclong && d != math.MinInt32 && (d < 0 || d > 7) {
		return "", errNoDateTime
	}
	// the 14 digits yyyymmddhhmmss and those of the fraction of a second
	var digits, fraction string
	initial := false
	switch {
	case x.t.Kind == KindUtclong:
		u := x.v.(Utclong)
		if s.given[OptionTimezone] {
			var err error
			if u, err = s.shiftedUtclong(u); err != nil {
				return "", err
			}
		}
		if initial = u == 0; initial {
			digits, fraction = "00000000000000", "0000000"
		} else {
			t := formatUtclong(u) // yyyy-mm-dd?hh:mm:ss.fffffff
			digits, fraction = t[:4]+t[5:7]+t[8:10]+t[11:13]+t[14:16]+t[17:19], t[20:]
		}
	case x.calculated == nil && isPackedStamp(x.t):
		d, ok := numericDecimal(x.t, x.v)
		if !ok {
			panic(fmt.Sprintf("abap: no number %v in a string template", x.t))
		}
		whole, rest := new(big.Int).QuoRem(new(big.Int).Abs(d.coef), pow10(x.t.Decimals), new(big.Int))
		digits = fmt.Sprintf("%014s", whole.Mod(whole, pow10(14)).String())
		if x.t.Decimals > 0 {
			fraction = fmt.Sprintf("%07s", rest.String())
		}
		// a negative number is no time stamp, so TIMEZONE has no effect on it
		if s.given[OptionTimezone] && !(d.neg && !d.isZero()) {
			var err error
			if digits, err = s.shiftedStamp(digits); err != nil {
				return "", err
			}
		}
	default:
		// not specified: with a static type this is a syntax error
		return "", &RuntimeError{Name: "RUNT_INTERNAL_ERROR", Text: "TIMESTAMP on a number that is no time stamp"}
	}
	invalid := false
	if d := s.get(OptionDecimals, math.MinInt32); d != math.MinInt32 {
		switch {
		case d >= 0 && d <= 7:
			fraction = (fraction + "0000000")[:d]
		case x.t.Kind == KindUtclong:
			return "", errNoDateTime
		default:
			invalid = true
		}
	}
	year, month, day := digits[:4], digits[4:6], digits[6:8]
	date, between, point := year+"-"+month+"-"+day, " ", byte('.')
	clock, suffix := digits[8:10]+":"+digits[10:12]+":"+digits[12:], ""
	switch form {
	case TimestampRaw:
		date, between, clock = digits[:8], "", digits[8:]
	case TimestampISO:
		between, point = "T", ','
	case TimestampUser, TimestampEnvironment:
		date = ToUTF8(formattedDate(formats.DateFormat, FromUTF8(year), FromUTF8(month), FromUTF8(day)))
		point, _ = separatorsOf(formats)
		var hour string
		hour, suffix = twelveHours(formats.TimeFormat, digits[8:10])
		clock = hour + clock[2:]
		invalid = invalid || x.t.Kind == KindP && !validStamp(digits)
	}
	text := date + between + clock
	if fraction != "" {
		text += string(rune(point)) + fraction
	}
	text += suffix
	if initial {
		return repeatText(' ', len(utf16.Encode([]rune(text)))), nil
	}
	if invalid { // an asterisk in front, and the last character is cut off
		text = "*" + text[:len(text)-1]
	}
	return FromUTF8(text), nil
}

// validStamp reports 14 digits that are a date of ABAP's calendar and a time of day.
func validStamp(digits string) bool {
	n := func(from, to int) int {
		v := 0
		for _, c := range digits[from:to] {
			v = 10*v + int(c-'0')
		}
		return v
	}
	return validDate(n(0, 4), n(4, 6), n(6, 8)) && n(8, 10) < 24 && n(10, 12) < 60 && n(12, 14) < 60
}
