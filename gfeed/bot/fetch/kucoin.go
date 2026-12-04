package fetch

import (
	"encoding/json"
	"fmt"
)

// kucoinSuccess is the status code KuCoin returns in the JSON body (their
// HTTP 200 alone is not enough - errors also come back as 200 with a
// different body code).
const kucoinSuccess = "200000"

// kucoinLevel1 mirrors GET /api/v1/market/orderbook/level1?symbol=GNOT-USDT.
// Recorded fixture: fixtures/kucoin_level1.json. The `price` field is the
// last traded price, as a decimal string.
type kucoinLevel1 struct {
	Code string `json:"code"`
	Data struct {
		Price string `json:"price"`
	} `json:"data"`
}

// ParseKucoinLevel1 extracts the last-traded GNOT price in micro-USD from a
// KuCoin level-1 orderbook body.
func ParseKucoinLevel1(body []byte) (int64, error) {
	var r kucoinLevel1
	if err := json.Unmarshal(body, &r); err != nil {
		return 0, fmt.Errorf("kucoin: malformed JSON: %w", err)
	}
	if r.Code != kucoinSuccess {
		return 0, fmt.Errorf("kucoin: API returned error code %q", r.Code)
	}
	if r.Data.Price == "" {
		return 0, fmt.Errorf("kucoin: success code but empty price (symbol delisted or renamed?)")
	}
	micro, err := ParseDecimalToMicro(r.Data.Price)
	if err != nil {
		return 0, fmt.Errorf("kucoin: %w", err)
	}
	return micro, nil
}
