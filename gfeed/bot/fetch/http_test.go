package fetch

import (
	"context"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

// fixtureBody loads a recorded live response (see parse_test.go header).
func fixtureBody(t *testing.T, name string) []byte {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("fixtures", name))
	if err != nil {
		t.Fatalf("reading fixture %s: %v", name, err)
	}
	return b
}

// The happy path: each source's parser, fed its real recorded body over a
// real (local) HTTP round-trip, yields the exact expected micro-USD price.
func TestFetchPriceFixtureRoundTrip(t *testing.T) {
	cases := []struct {
		source Source
		file   string
		want   int64
	}{
		{GNOTSources[0], "kucoin_level1.json", 49140},
		{GNOTSources[1], "kraken_ticker.json", 49120},
		{GNOTSources[2], "coingecko_simple.json", 49067},
	}
	for _, tc := range cases {
		t.Run(tc.source.Name, func(t *testing.T) {
			body := fixtureBody(t, tc.file)
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				// The bot must identify itself; some CDNs block bare Go agents.
				if ua := r.Header.Get("User-Agent"); !strings.Contains(ua, "gfeed-bot") {
					t.Errorf("missing/odd User-Agent: %q", ua)
				}
				w.Header().Set("Content-Type", "application/json")
				_, _ = w.Write(body)
			}))
			defer srv.Close()

			src := tc.source
			src.URL = srv.URL // same parser, local server
			client := &http.Client{Timeout: HTTPTimeout}

			got, err := FetchPrice(context.Background(), client, src)
			if err != nil {
				t.Fatalf("FetchPrice: %v", err)
			}
			if got != tc.want {
				t.Errorf("got %d, want %d", got, tc.want)
			}
		})
	}
}

// Every non-200 status must be a loud error, never a parsed price. This is
// the rate-limit (429) and bad-gateway (502) case that real APIs produce.
func TestFetchPriceRejectsNon200(t *testing.T) {
	for _, status := range []int{429, 502, 403, 500} {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(status)
			_, _ = w.Write([]byte(`{"code":"200000","data":{"price":"0.04914"}}`)) // tempting body!
		}))
		src := Source{Name: "fake", URL: srv.URL, Parse: ParseKucoinLevel1}
		_, err := FetchPrice(context.Background(), &http.Client{Timeout: HTTPTimeout}, src)
		if err == nil {
			t.Errorf("HTTP %d: want an error, got none", status)
		} else if !strings.Contains(err.Error(), http.StatusText(status)) && !strings.Contains(err.Error(), "HTTP") {
			t.Errorf("HTTP %d: error should name the status, got: %v", status, err)
		}
		srv.Close()
	}
}

// A hung server must produce a timeout error, not block the poll cycle
// forever. Client timeout 50ms, server sleeps 2s.
func TestFetchPriceTimeout(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(2 * time.Second)
	}))
	defer srv.Close()

	src := Source{Name: "slowpoke", URL: srv.URL, Parse: ParseKucoinLevel1}
	client := &http.Client{Timeout: 50 * time.Millisecond}

	start := time.Now()
	_, err := FetchPrice(context.Background(), client, src)
	elapsed := time.Since(start)

	if err == nil {
		t.Fatal("want a timeout error, got none")
	}
	if elapsed > time.Second {
		t.Errorf("timeout took %v; the client timeout (50ms) should have cut it short", elapsed)
	}
}

// A cancelled context (poll cycle aborted, shutdown) must stop the request.
func TestFetchPriceContextCancel(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(2 * time.Second)
	}))
	defer srv.Close()

	ctx, cancel := context.WithCancel(context.Background())
	cancel() // cancelled before we even start

	src := Source{Name: "doomed", URL: srv.URL, Parse: ParseKucoinLevel1}
	_, err := FetchPrice(ctx, &http.Client{Timeout: HTTPTimeout}, src)
	if err == nil {
		t.Fatal("want an error from a cancelled context, got none")
	}
}

// A 200 whose body is garbage (HTML error page from a proxy, say) must fail
// in the parser, loudly - never produce a price.
func TestFetchPriceRejectsJunkBody(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write([]byte("<html><body>503 Service Unavailable (from some proxy)</body></html>"))
	}))
	defer srv.Close()

	src := Source{Name: "proxy-victim", URL: srv.URL, Parse: ParseKucoinLevel1}
	if _, err := FetchPrice(context.Background(), &http.Client{Timeout: HTTPTimeout}, src); err == nil {
		t.Fatal("want a parse error for an HTML body, got none")
	}
}

// An unreachable host (nothing listening) must error, not hang or panic.
func TestFetchPriceUnreachable(t *testing.T) {
	src := Source{Name: "nowhere", URL: "http://127.0.0.1:1/", Parse: ParseKucoinLevel1}
	if _, err := FetchPrice(context.Background(), &http.Client{Timeout: HTTPTimeout}, src); err == nil {
		t.Fatal("want an error for an unreachable host, got none")
	}
}

func TestFormatUSD(t *testing.T) {
	cases := []struct {
		in   int64
		want string
	}{
		{49140, "$0.049140"},
		{1000000, "$1.000000"},
		{123456789, "$123.456789"},
		{1, "$0.000001"},
		{0, "$0.000000"},
		{-49140, "-$0.049140"},
	}
	for _, tc := range cases {
		if got := FormatUSD(tc.in); got != tc.want {
			t.Errorf("FormatUSD(%d) = %q, want %q", tc.in, got, tc.want)
		}
	}
}

// Regression test for the 2026-11-25 sustained-run wedge (master doc §13).
// Pooled keep-alive connections were silently blackholed by the WSL2 NAT
// (ESTABLISHED sockets with bytes stuck in Send-Q, no RST ever returned) and
// http.DefaultTransport kept handing them back every cycle, so the feed died
// for ~15 minutes - twice - while a brand-new client on the same machine got
// HTTP 200 in under a second. The fix is to never pool. This test proves the
// pool is genuinely off by counting TCP connections: two sequential requests
// to the SAME host must open two connections and close both, not reuse one.
func TestNewTransportDoesNotReuseConnections(t *testing.T) {
	var mu sync.Mutex
	newConns := 0
	closedConns := 0

	srv := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// With keep-alives disabled the client must ask for the connection to
		// be closed, and the server must actually see that.
		if !r.Close {
			t.Error("request did not carry Connection: close - keep-alives are still enabled")
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write(fixtureBody(t, "kucoin_level1.json"))
	}))
	srv.Config.ConnState = func(_ net.Conn, state http.ConnState) {
		mu.Lock()
		defer mu.Unlock()
		switch state {
		case http.StateNew:
			newConns++
		case http.StateClosed:
			closedConns++
		}
	}
	srv.Start()
	defer srv.Close()

	src := Source{Name: "kucoin", URL: srv.URL, Parse: ParseKucoinLevel1}
	client := NewClient()

	for i := 0; i < 2; i++ {
		if _, err := FetchPrice(context.Background(), client, src); err != nil {
			t.Fatalf("fetch %d: %v", i, err)
		}
	}

	mu.Lock()
	gotNew, gotClosed := newConns, closedConns
	mu.Unlock()

	if gotNew != 2 {
		t.Errorf("2 sequential fetches to the same host opened %d TCP connection(s), want 2 - a reused pooled connection is exactly the bug that wedged the feed for ~15 min twice on 2026-11-25", gotNew)
	}
	if gotClosed != 2 {
		t.Errorf("connections closed after use = %d, want 2 - a connection left idle in a pool can be blackholed and then reused", gotClosed)
	}
}

// The whole point of NewTransport/NewClient is the settings below, so pin
// them: a future edit that drops DisableKeepAlives silently reintroduces a
// 15-minute self-inflicted outage with no test failure otherwise.
func TestNewTransportSettings(t *testing.T) {
	tr := NewTransport()
	if !tr.DisableKeepAlives {
		t.Error("DisableKeepAlives = false; the connection pool is the documented wedge risk (see NewTransport and §13)")
	}
	if tr.TLSHandshakeTimeout <= 0 || tr.TLSHandshakeTimeout >= HTTPTimeout {
		t.Errorf("TLSHandshakeTimeout = %v, want >0 and < overall HTTPTimeout %v (otherwise the specific error can never surface)", tr.TLSHandshakeTimeout, HTTPTimeout)
	}
	if tr.ResponseHeaderTimeout <= 0 || tr.ResponseHeaderTimeout >= HTTPTimeout {
		t.Errorf("ResponseHeaderTimeout = %v, want >0 and < overall HTTPTimeout %v", tr.ResponseHeaderTimeout, HTTPTimeout)
	}
	c := NewClient()
	if c.Timeout != HTTPTimeout {
		t.Errorf("NewClient().Timeout = %v, want %v", c.Timeout, HTTPTimeout)
	}
	if c.Transport == nil {
		t.Fatal("NewClient().Transport = nil; that falls back to http.DefaultTransport and its 90s IdleConnTimeout, which outlives our 60s poll interval")
	}
	if c.Transport == http.DefaultTransport {
		t.Error("NewClient() returned http.DefaultTransport itself - must be our own transport with keep-alives disabled")
	}
}
