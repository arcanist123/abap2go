package abap

// Time zones: the rules of the setup file's timeZones section and the offset they give a UTC time stamp
// (docs/spec/templates.md, TIMEZONE). The rules are those of the TTZ* tables; Go's time zone database is never used.

// TimeZone is the rule set of one time zone.
type TimeZone struct {
	// Offset is the difference of standard time to UTC in seconds.
	Offset int
	// DST is the daylight saving time rule, nil for a zone without one.
	DST *DST
}

// DST is a daylight saving time rule. A difference other than 0 needs at least one fixed or variable rule.
type DST struct {
	// Difference is that of daylight saving time to standard time in seconds.
	Difference int
	// Fixed holds the periods of single years, by the year in which they start.
	Fixed map[int]FixedPeriod
	// Variable holds the yearly rules, ordered by the first year they apply to.
	Variable []VariableRule
}

// LocalTime is a date and a time of day on ABAP's calendar, as seconds since 0001-01-01 00:00:00.
type LocalTime int64

// FixedPeriod is a period of daylight saving time: From is given in standard time, To in daylight saving time.
type FixedPeriod struct{ From, To LocalTime }

// VariableRule applies from the year YearFrom until the year of the next rule.
type VariableRule struct {
	YearFrom int
	From, To YearlyPoint
}

// YearlyPoint is a day of a month given by its weekday, and a time of day.
type YearlyPoint struct {
	Month int
	// Weekday is 1 for Sunday to 7 for Saturday.
	Weekday int
	// Week is 1 to 4 for the first to the fourth such weekday of the month, 5 for the last.
	Week int
	// Second is the time of day in seconds.
	Second int
}

const secondsPerDay = 86400

// in is the point in a year.
func (p YearlyPoint) in(year int) LocalTime {
	first := dayNumber(year, p.Month, 1)
	// the day numbers are continuous, so the ten days of October 1582 that the calendar skips shorten that month
	last := dayNumber(year+p.Month/12, p.Month%12+1, 1) - 1
	weekday := func(day int) int { return (day+jdnDay0+1)%7 + 1 }
	day := first + (p.Weekday-weekday(first)+7)%7 + 7*(p.Week-1)
	if p.Week == 5 {
		day = last - (weekday(last)-p.Weekday+7)%7
	}
	return LocalTime(int64(day)*secondsPerDay + int64(p.Second))
}

// period is the daylight saving time that starts in a year, ok false for a year without one. A fixed period of the
// year replaces the variable rule. A variable rule whose end lies before its start ends in the following year.
func (d *DST) period(year int) (p FixedPeriod, ok bool) {
	if p, ok = d.Fixed[year]; ok {
		return p, true
	}
	var rule *VariableRule
	for i := range d.Variable {
		if d.Variable[i].YearFrom <= year {
			rule = &d.Variable[i]
		}
	}
	if rule == nil {
		return p, false
	}
	p.From, p.To = rule.From.in(year), rule.To.in(year)
	if p.To < p.From {
		if year < 9999 {
			p.To = rule.To.in(year + 1)
		} else {
			p.To = LocalTime(int64(maxDayNumber+2) * secondsPerDay) // beyond the last day of the calendar
		}
	}
	return p, true
}

// offsetAt is the difference of the local time to UTC at a UTC time, given in seconds since 0001-01-01. The second
// result is false for a rule set that is incomplete.
func (z TimeZone) offsetAt(utc int64) (int, bool) {
	d := z.DST
	if d == nil || d.Difference == 0 {
		return z.Offset, true
	}
	if len(d.Fixed) == 0 && len(d.Variable) == 0 {
		return 0, false
	}
	year, _, _ := dateOf(int(utc / secondsPerDay))
	// a period reaches into the following year, and with a positive offset the next year's can start in this one
	for y := max(year-1, 1); y <= min(year+1, 9999); y++ {
		if p, ok := d.period(y); ok &&
			utc >= int64(p.From)-int64(z.Offset) && utc < int64(p.To)-int64(z.Offset)-int64(d.Difference) {
			return z.Offset + d.Difference, true
		}
	}
	return z.Offset, true
}
