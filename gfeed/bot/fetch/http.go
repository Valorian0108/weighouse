package fetch

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"time"
)

// HTTPTimeout is the per-request timeout approved with the 60s poll interval
// (master doc §7, 2026-11-25): long enough for a slow API, short enough that
// one hung source can never eat a whole poll cycle.
const HTTPTimeout = 10 * time.Second

// maxBodyBytes caps how much of a response we read. All three real answers
// are a few hundred bytes; anything bigger means we are being served
// something unexpected (an HTML error page, a proxy interception) and
// reading all of it would just waste memory before the parse fails anyway.
const maxBodyBytes = 1 << 20 // 1 MiB

// NewTransport builds the ONLY http.Transport this bot should use.
//
// Keep-alives are DISABLED on purpose, and this is a bug fix, not a
// preference. Observed live on 2026-11-25 during the M4 sustained run
// (run 1, clusters at cycles 28-41 and 162-175, ~15 minutes each):
//
//	estab  Send-Q=1526  -> 172.64.154.148:443   (kucoin)
//	estab  Send-Q=287   -> 104.16.15.28:443     (kraken)
//	estab  Recv-Q=2800  -> 104.20.41.132:443    (coingecko)
//
// All three pooled connections stayed ESTABLISHED with bytes stuck in the
// send queue that could never be delivered: the WSL2 NAT had silently
// dropped their conntrack entries and no RST ever came back. Every cycle
// then reused the same three dead sockets, wrote into the void, and hit
// Client.Timeout at exactly 10s -> "context deadline exceeded (Client
// .Timeout exceeded while awaiting headers)". Proof it was the pool and not
// the network: during the wedge a fresh `curl` AND a brand-new
// `http.Client` in the same WSL instance both got HTTP 200 from all three
// APIs in under 1.1s.
//
// Why the pool never saved itself: http.DefaultTransport sets
// IdleConnTimeout to 90s, but our poll interval is 60s (master doc §7), so
// an idle connection is always "recently used" and is never reaped. The
// feed only came back when the kernel's own retransmission limit gave up
// (tcp_retries2=15 => ~925s), which is exactly why both outages lasted
// ~15 minutes and then self-healed without a restart.
//
// Keep-alives buy us literally nothing here: each cycle makes ONE request
// per host, to three DIFFERENT hosts, once every 60s. There is no second
// request to the same host to reuse a connection for. So the pool is pure
// downside - a silent, ~15-minute, self-inflicted feed outage. Disabling it
// makes every cycle independent: a dead connection cannot outlive the
// request that created it.
//
// Cost measured: a fresh handshake per source is ~0.3-0.8s (live: kucoin
// 1.07s, kraken 0.81s, coingecko 0.77s end-to-end), well inside the 10s
// budget, at three requests per minute.
//
// This matters beyond WSL: cloud NAT gateways, load balancers and idle
// connection reapers blackhole pooled connections the same way, so the same
// wedge would have happened on a VPS feeding Onyx.
func NewTransport() *http.Transport {
	return &http.Transport{
		DisableKeepAlives: true,
		// Sub-timeouts so the log distinguishes "could not connect" from
		// "connected and then went quiet". Both stay under HTTPTimeout,
		// which remains the overall cap.
		TLSHandshakeTimeout:   5 * time.Second,
		ResponseHeaderTimeout: 8 * time.Second,
	}
}

// NewClient is the http.Client every gfeed command must use (cmd/feeder,
// cmd/quote). Never build a bare &http.Client{} here: that silently picks
// up http.DefaultTransport and reintroduces the connection-pool wedge
// documented on NewTransport.
func NewClient() *http.Client {
	return &http.Client{
		Timeout:   HTTPTimeout,
		Transport: NewTransport(),
	}
}

// Source is one price feed endpoint: where to ask, and how to understand
// the answer. The Parse functions live beside their API's quirks
// (kucoin.go, kraken.go, coingecko.go) and are fixture-tested there.
type Source struct {
	Name  string
	URL   string
	Parse func(body []byte) (int64, error)
}

// GNOTSources is the approved source set (ledger O4), confirmed reachable
// from the owner's machine on 2026-11-25 with a live cross-source spread
// of ~0.3%.
var GNOTSources = []Source{
	{
		Name:  "kucoin",
		URL:   "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT",
		Parse: ParseKucoinLevel1,
	},
	{
		Name:  "kraken",
		URL:   "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD",
		Parse: ParseKrakenTicker,
	},
	{
		Name:  "coingecko",
		URL:   "https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd",
		Parse: ParseCoinGeckoSimple,
	},
}

// FetchPrice asks one source for the current price and returns it in
// micro-USD. Every failure mode is a wrapped error naming the source, so
// the poll loop can log it and move on (per-source isolation: a failure
// here must never take down the other sources).
//
// Failure modes covered, each tested in fetch_http_test.go:
//   - network errors / DNS / timeout (client.Do)
//   - HTTP status != 200 (rate-limit 429, gateway 502, ...)
//   - body too large (capped, then parsed - the cap just stops the read)
//   - malformed JSON, or the API's own in-body error dialect (the Parse
//     functions reject those loudly - see kucoin/kraken/coingecko.go)
func FetchPrice(ctx context.Context, client *http.Client, src Source) (int64, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, src.URL, nil)
	if err != nil {
		return 0, fmt.Errorf("%s: building request: %w", src.Name, err)
	}
	// Some CDNs reject the default Go user-agent; identify honestly.
	req.Header.Set("User-Agent", "gfeed-bot/0.1 (testnet price feed; contact: repo README)")
	req.Header.Set("Accept", "application/json")

	resp, err := client.Do(req)
	if err != nil {
		return 0, fmt.Errorf("%s: request failed: %w", src.Name, err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return 0, fmt.Errorf("%s: HTTP %d %s", src.Name, resp.StatusCode, resp.Status)
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxBodyBytes))
	if err != nil {
		return 0, fmt.Errorf("%s: reading body: %w", src.Name, err)
	}

	price, err := src.Parse(body)
	if err != nil {
		return 0, fmt.Errorf("%s: %w", src.Name, err)
	}
	return price, nil
}

// FormatUSD renders micro-USD as a plain dollar string ("$0.049140") using
// only integer arithmetic - the same convention as the on-chain dashboard,
// so bot logs and the render page always look identical.
func FormatUSD(micro int64) string {
	sign := ""
	if micro < 0 {
		sign = "-"
		micro = -micro
	}
	return fmt.Sprintf("%s$%d.%06d", sign, micro/1_000_000, micro%1_000_000)
}
