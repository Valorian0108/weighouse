// Package fetch turns raw source-API responses into on-chain prices.
//
// The one rule that governs every line here: prices are int64 micro-USD
// (USD x 1e6), the same representation the oracle's feedmath package uses
// (ledger O7 - no floats on-chain, and none off-chain either, so a float
// rounding error can never masquerade as a real price move). API responses
// carry decimal STRINGS (KuCoin, Kraken) or JSON numbers (CoinGecko); the
// numbers are decoded as json.Number - which preserves the literal text -
// and every conversion goes through ParseDecimalToMicro, which is pure
// string arithmetic. strconv.ParseFloat appears nowhere in this package.
package fetch

import (
	"errors"
	"fmt"
	"strconv"
	"strings"
)

// MaxPriceMicro mirrors feedmath.MaxPrice (1e14 micro-USD = $100,000,000).
// Anything above it is a parsing accident (or GNOT doing something no
// one should trade against), and the oracle would reject it anyway - the
// bot refuses it earlier so the bad number never reaches a signed tx.
const MaxPriceMicro int64 = 100_000_000_000_000

// microScale is 1e6, the on-chain price scale (ledger O7).
const microScale int64 = 1_000_000

// ErrInvalidPrice is returned (wrapped) for any input that cannot be a
// sane positive price.
var ErrInvalidPrice = errors.New("invalid price")

// ParseDecimalToMicro converts a decimal string like "0.04914" or
// "0.049120000" into int64 micro-USD (49140, 49120) using ONLY string
// manipulation and integer arithmetic - no float ever exists.
//
// Rules, all deliberate and all tested:
//   - Digits beyond the 6th decimal place are TRUNCATED, not rounded.
//     Rounding would make "0.0000005" nonzero and add a half-micro bias;
//     truncation is deterministic and bounded by 1e-6 USD, which is five
//     orders of magnitude below the 10% deviation guard (ledger O5).
//   - A leading "-" or "+" is rejected: prices are positive by definition,
//     and silently abs-ing a sign would hide an API change.
//   - Zero and negatives are rejected: feedmath treats Price 0 as invalid,
//     so submitting it would just burn gas on a guaranteed rejection.
//   - Values above MaxPriceMicro are rejected (overflow guard).
//   - An empty integer part is read as 0 (".5" == "0.5"); an empty
//     fraction is fine ("1." == "1"). Whitespace is trimmed.
func ParseDecimalToMicro(s string) (int64, error) {
	t := strings.TrimSpace(s)
	if t == "" {
		return 0, fmt.Errorf("%w: empty string", ErrInvalidPrice)
	}
	if t[0] == '-' || t[0] == '+' {
		return 0, fmt.Errorf("%w: sign not allowed in %q", ErrInvalidPrice, s)
	}

	intPart, fracPart := t, ""
	if dot := strings.IndexByte(t, '.'); dot >= 0 {
		intPart, fracPart = t[:dot], t[dot+1:]
		if strings.IndexByte(fracPart, '.') >= 0 {
			return 0, fmt.Errorf("%w: multiple dots in %q", ErrInvalidPrice, s)
		}
	}
	if intPart == "" && fracPart == "" {
		return 0, fmt.Errorf("%w: no digits in %q", ErrInvalidPrice, s)
	}
	if !allDigits(intPart) || !allDigits(fracPart) {
		return 0, fmt.Errorf("%w: non-digit characters in %q", ErrInvalidPrice, s)
	}

	// Truncate (never round) to 6 decimal places, then pad to exactly 6.
	if len(fracPart) > 6 {
		fracPart = fracPart[:6]
	}
	fracPart = fracPart + strings.Repeat("0", 6-len(fracPart))

	ip := int64(0)
	if intPart != "" {
		v, err := strconv.ParseInt(intPart, 10, 64)
		if err != nil || v > MaxPriceMicro/microScale {
			return 0, fmt.Errorf("%w: integer part out of range in %q", ErrInvalidPrice, s)
		}
		ip = v
	}
	fp, err := strconv.ParseInt(fracPart, 10, 64)
	if err != nil {
		return 0, fmt.Errorf("%w: fraction out of range in %q", ErrInvalidPrice, s)
	}

	micro := ip*microScale + fp
	if micro <= 0 {
		return 0, fmt.Errorf("%w: price must be > 0, got %q", ErrInvalidPrice, s)
	}
	if micro > MaxPriceMicro {
		return 0, fmt.Errorf("%w: price %q exceeds max %d micro-USD", ErrInvalidPrice, s, MaxPriceMicro)
	}
	return micro, nil
}

func allDigits(s string) bool {
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}
