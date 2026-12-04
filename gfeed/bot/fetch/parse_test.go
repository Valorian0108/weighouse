package fetch

import (
	"os"
	"path/filepath"
	"testing"
)

// The fixtures in ./fixtures were recorded live from the three APIs on
// 2026-11-25 (M4 pre-flight, from the owner's machine - the same run that
// cleared the KuCoin geo-block question). They are immutable test data:
// if you re-record them, the exact expectations below must be re-derived
// by hand, not adjusted to make tests pass.
func TestParseFixtures(t *testing.T) {
	cases := []struct {
		name string
		file string
		fn   func([]byte) (int64, error)
		want int64
	}{
		// recorded body: data.price = "0.04914"
		{"kucoin", "kucoin_level1.json", ParseKucoinLevel1, 49140},
		// recorded body: result.GNOTUSD.c[0] = "0.049120000" (9dp truncated to 6)
		{"kraken", "kraken_ticker.json", ParseKrakenTicker, 49120},
		// recorded body: {"gno-land":{"usd":0.04906778}} (8dp truncated to 6)
		{"coingecko", "coingecko_simple.json", ParseCoinGeckoSimple, 49067},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			body, err := os.ReadFile(filepath.Join("fixtures", tc.file))
			if err != nil {
				t.Fatalf("reading fixture: %v", err)
			}
			got, err := tc.fn(body)
			if err != nil {
				t.Fatalf("parse error: %v", err)
			}
			if got != tc.want {
				t.Errorf("got %d micro-USD, want %d", got, tc.want)
			}
		})
	}
}

func TestParseDecimalToMicro(t *testing.T) {
	type decCase struct {
		in   string
		want int64
	}
	ok := []decCase{
		{"0.04907", 49070},     // KuCoin shape
		{"0.048920000", 48920}, // Kraken shape: trailing zeros fine
		{"0.04906778", 49067},  // CoinGecko shape: 8dp TRUNCATED to 6, not rounded
		{"1", 1000000},
		{"1.5", 1500000},
		{"1.", 1000000},                // empty fraction
		{".5", 500000},                 // empty integer part reads as 0
		{" 0.049 ", 49000},             // whitespace trimmed
		{"0.1234567891", 123456},       // truncation, never rounding (would be 123457 if rounded)
		{"100000000", 100000000000000}, // exactly MaxPriceMicro: allowed
	}
	for _, tc := range ok {
		got, err := ParseDecimalToMicro(tc.in)
		if err != nil {
			t.Errorf("ParseDecimalToMicro(%q): unexpected error %v", tc.in, err)
			continue
		}
		if got != tc.want {
			t.Errorf("ParseDecimalToMicro(%q) = %d, want %d", tc.in, got, tc.want)
		}
	}

	bad := []string{
		"",    // empty
		"   ", // whitespace only
		"0",   // zero is invalid (feedmath: Price 0 invalid)
		"0.0",
		"-1.5", // negative
		"+1.5", // explicit plus
		"abc",
		"1.2.3",        // multiple dots
		"1e-4",         // scientific notation: loudly rejected, never misread
		"0.049usd",     // trailing junk
		"100000001",    // one over MaxPriceMicro
		"999999999999", // absurd integer part
		"0.0000009",    // truncates to 0 -> rejected by the >0 rule
	}
	for _, in := range bad {
		if got, err := ParseDecimalToMicro(in); err == nil {
			t.Errorf("ParseDecimalToMicro(%q) = %d, want an error", in, got)
		}
	}
}

func TestParsersRejectGarbage(t *testing.T) {
	bodies := map[string][]byte{
		"empty":          {},
		"not json":       []byte("<html>rate limited</html>"),
		"truncated json": []byte(`{"code":"200000"`),
	}
	fns := map[string]func([]byte) (int64, error){
		"kucoin":    ParseKucoinLevel1,
		"kraken":    ParseKrakenTicker,
		"coingecko": ParseCoinGeckoSimple,
	}
	for fname, fn := range fns {
		for bname, body := range bodies {
			if got, err := fn(body); err == nil {
				t.Errorf("%s(%s body) = %d, want an error", fname, bname, got)
			}
		}
	}
}

// API-level error shapes: each source signals failure differently, and a
// silent failure here would mean submitting a wrong price, so each shape
// gets its own case.
func TestParsersRejectAPIErrors(t *testing.T) {
	t.Run("kucoin error code", func(t *testing.T) {
		// real KuCoin error shape: HTTP 200 + body code 400100
		body := []byte(`{"code":"400100","msg":"error"}`)
		if _, err := ParseKucoinLevel1(body); err == nil {
			t.Error("want an error for kucoin code 400100")
		}
	})
	t.Run("kucoin success but no price", func(t *testing.T) {
		body := []byte(`{"code":"200000","data":{}}`)
		if _, err := ParseKucoinLevel1(body); err == nil {
			t.Error("want an error when price field is missing")
		}
	})
	t.Run("kraken error array", func(t *testing.T) {
		body := []byte(`{"error":["EQuery:Unknown asset pair"],"result":{}}`)
		if _, err := ParseKrakenTicker(body); err == nil {
			t.Error("want an error for a non-empty kraken error array")
		}
	})
	t.Run("kraken wrong pair count", func(t *testing.T) {
		body := []byte(`{"error":[],"result":{"A":{"c":["0.05","1"]},"B":{"c":["0.06","1"]}}}`)
		if _, err := ParseKrakenTicker(body); err == nil {
			t.Error("want an error when the result holds 2 pairs (ambiguous)")
		}
	})
	t.Run("kraken no trades yet", func(t *testing.T) {
		body := []byte(`{"error":[],"result":{"GNOTUSD":{"c":[]}}}`)
		if _, err := ParseKrakenTicker(body); err == nil {
			t.Error("want an error when c is empty")
		}
	})
	t.Run("coingecko unknown id", func(t *testing.T) {
		body := []byte(`{"some-other-coin":{"usd":1.0}}`)
		if _, err := ParseCoinGeckoSimple(body); err == nil {
			t.Error("want an error when gno-land is missing from the response")
		}
	})
	t.Run("coingecko empty json object", func(t *testing.T) {
		body := []byte(`{}`)
		if _, err := ParseCoinGeckoSimple(body); err == nil {
			t.Error("want an error for an empty object")
		}
	})
}

// Kraken's normalized-pair-name quirk: the result key may differ from the
// requested spelling; we take the single entry regardless of its key.
func TestKrakenAcceptsAnyPairKey(t *testing.T) {
	body := []byte(`{"error":[],"result":{"GNOTZUSD":{"c":["0.049120000","79.2"]}}}`)
	got, err := ParseKrakenTicker(body)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if got != 49120 {
		t.Errorf("got %d, want 49120", got)
	}
}
