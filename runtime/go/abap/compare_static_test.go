package abap

import (
	"math"
	"math/big"
	"math/rand"
	"testing"
)

// TestComparePAgainstDecimal compares CompareP with the exact comparison of the decimals on random p values of up to
// 31 digits and 14 decimals, weighted towards equal values at other scales, zeros of either sign and magnitudes whose
// scaling leaves 128 bits.
func TestComparePAgainstDecimal(t *testing.T) {
	r := rand.New(rand.NewSource(1))
	max31 := new(big.Int).Sub(new(big.Int).Exp(big.NewInt(10), big.NewInt(31), nil), big.NewInt(1))
	random := func() Packed {
		var v *big.Int
		switch r.Intn(4) {
		case 0:
			v = big.NewInt(int64(r.Intn(21) - 10))
		case 1:
			v = new(big.Int).Rand(r, max31)
		default:
			v = new(big.Int).Rand(r, new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(r.Intn(31)+1)), nil))
		}
		if r.Intn(2) == 0 {
			v.Neg(v)
		}
		p := packedFromBig(v)
		if v.Sign() == 0 && r.Intn(2) == 0 {
			p.neg = true
		}
		return p
	}
	for range 300_000 {
		x, y := random(), random()
		dx, dy := r.Intn(15), r.Intn(15)
		if r.Intn(4) == 0 {
			// the same value at another scale
			k := r.Intn(15 - dx)
			y = packedFromBig(new(big.Int).Mul(x.big(), new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(k)), nil)))
			dy = dx + k
			if y.big().CmpAbs(max31) > 0 {
				y, dy = x, dx
			}
		}
		want := decCompare(x.decimal(dx), y.decimal(dy))
		if got := CompareP(x, dx, y, dy); got != want {
			t.Fatalf("CompareP(%v/%d, %v/%d) = %d, want %d", x.big(), dx, y.big(), dy, got, want)
		}
	}
}

func TestPackedInt(t *testing.T) {
	for _, v := range []int64{0, 1, -1, 42, -42, math.MaxInt64, math.MinInt64} {
		if got := PackedInt(v).big(); got.Cmp(big.NewInt(v)) != 0 {
			t.Errorf("PackedInt(%d) = %v", v, got)
		}
	}
}
