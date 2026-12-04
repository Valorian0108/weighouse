package fetch

import (
	"encoding/json"
	"fmt"
	"strings"
)

// krakenTicker mirrors GET /0/public/Ticker?pair=GNOTUSD.
// Recorded fixture: fixtures/kraken_ticker.json.
//
// Two Kraken quirks handled here, both observed in the live response:
//   - Errors arrive in a body-level "error" ARRAY with HTTP 200.
//   - The result map is keyed by Kraken's own normalized pair name, which
//     is not guaranteed to equal the requested "GNOTUSD" spelling (Kraken
//     famously renames XBT<->XXBT style). We therefore require EXACTLY ONE
//     result entry and take it, instead of hard-coding the key.
//
// Price field: "c" is the last trade closed price, [price, lot-volume];
// we use c[0], the same field Kraken's own docs call the canonical "last".
type krakenTicker struct {
	Error  []string                   `json:"error"`
	Result map[string]json.RawMessage `json:"result"`
}

type krakenPair struct {
	C []string `json:"c"`
}

// ParseKrakenTicker extracts the last-traded GNOT price in micro-USD from a
// Kraken public ticker body.
func ParseKrakenTicker(body []byte) (int64, error) {
	var r krakenTicker
	if err := json.Unmarshal(body, &r); err != nil {
		return 0, fmt.Errorf("kraken: malformed JSON: %w", err)
	}
	if len(r.Error) > 0 {
		return 0, fmt.Errorf("kraken: API errors: %s", strings.Join(r.Error, "; "))
	}
	if len(r.Result) != 1 {
		return 0, fmt.Errorf("kraken: expected exactly 1 result pair, got %d", len(r.Result))
	}
	var pair krakenPair
	for _, raw := range r.Result {
		if err := json.Unmarshal(raw, &pair); err != nil {
			return 0, fmt.Errorf("kraken: malformed pair object: %w", err)
		}
	}
	if len(pair.C) == 0 || pair.C[0] == "" {
		return 0, fmt.Errorf("kraken: no last-trade price (market with no trades yet?)")
	}
	micro, err := ParseDecimalToMicro(pair.C[0])
	if err != nil {
		return 0, fmt.Errorf("kraken: %w", err)
	}
	return micro, nil
}
