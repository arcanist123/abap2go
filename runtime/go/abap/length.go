package abap

// The length functions numofchar( ), charlen( ) and xstrlen( ) (strlen( ) is in substring.go), the character-like
// extremum functions cmax( ) and cmin( ), and distance( ), see docs/spec/functions.md. Text is counted and compared in
// UTF-16 code units, which text.go stores big-endian, so the order of the Go strings is the order of the code units.

// Numofchar is numofchar( v ): the number of characters without trailing blanks, those of a string included.
func Numofchar(v string) int32 { return int32(textLen(textTrimRight(v, " "))) }

// Charlen is charlen( v ): 2 where v starts with a surrogate pair, 1 for any other first character, 0 for an empty
// string. A flat field is taken as a whole, so a blank one gives 1.
func Charlen(v string) int32 {
	switch {
	case len(v) == 0:
		return 0
	case len(v) >= 4 && v[0]&0xFC == 0xD8 && v[2]&0xFC == 0xDC:
		return 2
	}
	return 1
}

// Xstrlen is xstrlen( v ) for v of type x or xstring: the number of its bytes.
func Xstrlen(v string) int32 { return int32(len(v)) }

// CMax is cmax( ) of two to nine arguments, each given by CharArgument: the greatest in the order of the code units,
// in which a prefix is smaller than the longer text.
func CMax(first string, others ...string) string {
	for _, v := range others {
		if v > first {
			first = v
		}
	}
	return first
}

// CMin is cmin( ), the smallest of its arguments in the order of CMax.
func CMin(first string, others ...string) string {
	for _, v := range others {
		if v < first {
			first = v
		}
	}
	return first
}

// Distance is distance( val1 val2 ), the arguments given by CharArgument: the Levenshtein distance in UTF-16 code
// units.
func Distance(val1, val2 string) int32 {
	return levenshtein(val1, val2, max(textLen(val1), textLen(val2))+1)
}

// DistanceMax is distance( val1 val2 max ): max is converted to i and must be positive, and a distance beyond it gives
// max.
func DistanceMax(val1, val2 string, maxType Type, maximum any) (int32, error) {
	m, err := Convert(maxType, maximum, TypeI)
	if err != nil {
		return 0, err
	}
	limit := m.(int32)
	if limit <= 0 {
		return 0, errStrgParVal
	}
	return levenshtein(val1, val2, int(limit)), nil
}

// MustDistance is distance( val1 val2 [max] ) for generated code: the texts given by CharArgument, max as the call has
// it. The arguments are evaluated before (docs/spec/functions.md, "Calling a built-in function"). An error panics.
func MustDistance(val1, val2 string, maximum IntArgument) int32 {
	if !maximum.Given {
		return Distance(val1, val2)
	}
	r, err := DistanceMax(val1, val2, maximum.Type, maximum.Value)
	if err != nil {
		panic(err)
	}
	return r
}

// levenshtein is the smaller of limit, which is positive, and the Levenshtein distance of a and b in code units. It
// holds one row of the table, and of each row only the band whose cells can be below limit, so its time is the product
// of the shorter length and at most 2 limit.
func levenshtein(a, b string, limit int) int32 {
	// a common start and end need no operation
	for len(a) > 0 && len(b) > 0 && a[:2] == b[:2] {
		a, b = a[2:], b[2:]
	}
	for len(a) > 0 && len(b) > 0 && a[len(a)-2:] == b[len(b)-2:] {
		a, b = a[:len(a)-2], b[:len(b)-2]
	}
	if len(a) > len(b) {
		a, b = b, a
	}
	n, m := len(a)/2, len(b)/2
	limit = min(limit, m+1) // the distance is at most m
	if m-n >= limit {
		return int32(limit)
	}
	if n == 0 {
		return int32(m) // below limit
	}
	// row[j] is the distance of the first i units of b and the first j of a, at most limit
	row := make([]int32, n+1)
	top := int32(limit)
	for j := range row {
		row[j] = int32(min(j, limit))
	}
	for i := 1; i <= m; i++ {
		// the cells with |i - j| < limit; every other one is limit or more
		from, to := max(1, i-limit+1), min(n, i+limit-1)
		diagonal := row[from-1]
		left := top
		if from == 1 {
			left = int32(min(i, limit))
			row[0] = left
		}
		lowest := left
		unit := b[2*i-2 : 2*i]
		for j := from; j <= to; j++ {
			up := row[j]
			d := diagonal
			if a[2*j-2:2*j] != unit {
				d++
			}
			d = min(d, up+1, left+1, top)
			row[j], diagonal, left = d, up, d
			lowest = min(lowest, d)
		}
		if lowest >= top {
			return top // no later row is smaller
		}
	}
	return row[n]
}
