package abap

// The bit functions bit-set( ) and boolx( ) and the statements SET BIT and GET BIT, see docs/spec/functions.md, "Bits".
// A byte string is a Go string of its bytes; the bits are counted from the most significant bit of the first byte.

// BitSet is bit-set( n ): n is converted to i. A positive n gives the bytes up to the one that holds bit n, with that
// bit set and every other bit 0; 0 gives the empty byte string; a negative n sets the bits 1 to -n.
func BitSet(n IntArgument) (string, error) {
	v, err := n.value(0)
	if err != nil {
		return "", err
	}
	return bitSetOf(v), nil
}

func bitSetOf(n int32) string {
	switch {
	case n == 0:
		return ""
	case n > 0:
		b := make([]byte, (int(n)+7)/8)
		b[len(b)-1] = 0x80 >> uint((n-1)%8)
		return string(b)
	}
	m := -int64(n)
	b := make([]byte, (m+7)/8)
	for i := range b {
		b[i] = 0xFF
	}
	shift := uint(m - int64(len(b)-1)*8)
	b[len(b)-1] = byte(int(0xFF00>>shift) & 0xFF)
	return string(b)
}

// Boolx is boolx( bool = cond bit = n ): bit-set( n ) for a true condition, else bit-set( 0 ), the empty byte string,
// for which n is not looked at.
func Boolx(cond bool, n IntArgument) (string, error) {
	if !cond {
		return "", nil
	}
	return BitSet(n)
}

var (
	errBitOffsetNotPositive = &RuntimeError{Name: "BIT_OFFSET_NOT_POSITIVE", Text: "the bit position is not positive"}
	errBitNoZeroOrOne       = &RuntimeError{Name: "BIT_NO_ZERO_OR_ONE", Text: "the value of a bit is neither 0 nor 1"}
)

// bitPosition converts the position and, if given, the value, the position first, and checks the position.
func bitPosition(pos, val IntArgument) (int32, int32, error) {
	p, err := StatementInteger(pos)
	if err != nil {
		return 0, 0, err
	}
	k := int32(1)
	if val.Given {
		if k, err = StatementInteger(val); err != nil {
			return 0, 0, err
		}
	}
	if p <= 0 {
		return 0, 0, errBitOffsetNotPositive
	}
	return p, k, nil
}

// SetBit is SET BIT pos OF v [TO val] for v of type x or xstring: the byte string with the bit set to 1, or to val, and
// sy-subrc, 4 for a position beyond the last bit, which leaves v as it is. Position and value are converted first, in
// that order, then the position is checked, and only a position within v has its value checked, 0 or 1.
func SetBit(v string, pos, val IntArgument) (string, int32, error) {
	p, k, err := bitPosition(pos, val)
	if err != nil {
		return v, 0, err
	}
	if int64(p) > int64(len(v))*8 {
		return v, 4, nil
	}
	if k != 0 && k != 1 {
		return v, 0, errBitNoZeroOrOne
	}
	b := []byte(v)
	mask := byte(0x80 >> uint((p-1)%8))
	if k == 1 {
		b[(p-1)/8] |= mask
	} else {
		b[(p-1)/8] &^= mask
	}
	return string(b), 0, nil
}

// GetBit is GET BIT pos OF v INTO r for v of type x or xstring: the bit, 0 or 1, and sy-subrc, 4 for a position beyond
// the last bit, where the bit is 0.
func GetBit(v string, pos IntArgument) (int32, int32, error) {
	p, _, err := bitPosition(pos, IntArgument{})
	if err != nil {
		return 0, 0, err
	}
	if int64(p) > int64(len(v))*8 {
		return 0, 4, nil
	}
	return int32(v[(p-1)/8]>>uint(7-(p-1)%8)) & 1, 0, nil
}
