package fetch

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
)

// coingeckoID is the CoinGecko coin id for GNOT (ledger O4, verified live).
const coingeckoID = "gno-land"

// ParseCoinGeckoSimple extracts the USD price in micro-USD from a
// GET /api/v3/simple/price?ids=gno-land&vs_currencies=usd body.
// Recorded fixture: fixtures/coingecko_simple.json.
//
// CoinGecko returns the price as a JSON NUMBER, not a string. Decoding a
// number into float64 would put a float in the price path (ledger O7
// forbids it), so the body is decoded with UseNumber(): json.Number keeps
// the literal text of the number, and ParseDecimalToMicro does the rest.
// A number printed in scientific notation (1e-4 style) contains '-'/'e'
// and is rejected by the parser rather than silently misread - CoinGecko
// has never been observed emitting it for this endpoint, and a loud
// failure is the correct response to an API changing shape.
func ParseCoinGeckoSimple(body []byte) (int64, error) {
	dec := json.NewDecoder(bytes.NewReader(body))
	dec.UseNumber()

	var raw map[string]map[string]json.Number
	if err := dec.Decode(&raw); err != nil {
		if err == io.EOF {
			return 0, fmt.Errorf("coingecko: empty body")
		}
		return 0, fmt.Errorf("coingecko: malformed JSON: %w", err)
	}
	coin, ok := raw[coingeckoID]
	if !ok {
		return 0, fmt.Errorf("coingecko: coin id %q missing from response (renamed?)", coingeckoID)
	}
	usd, ok := coin["usd"]
	if !ok {
		return 0, fmt.Errorf("coingecko: no usd field for %q", coingeckoID)
	}
	micro, err := ParseDecimalToMicro(string(usd))
	if err != nil {
		return 0, fmt.Errorf("coingecko: %w", err)
	}
	return micro, nil
}
