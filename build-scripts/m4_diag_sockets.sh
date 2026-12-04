#!/usr/bin/env bash
pid=$(cat /tmp/gfeed_feeder.pid)
echo "=== sockets held by feeder pid $pid ==="
ss -tanp 2>/dev/null | grep "pid=$pid,"
echo
echo "=== all ESTABLISHED conns with remote port 443 ==="
ss -tan state established '( dport = :443 )' 2>/dev/null
echo
echo "=== resolve the 3 APIs (are they behind CDNs w/ many IPs?) ==="
for h in api.kucoin.com api.kraken.com api.coingecko.com; do
  printf '%-22s ' "$h"
  getent hosts "$h" | awk '{print $1}' | paste -sd' '
done
echo
echo "=== does a BRAND NEW Go http.Client work right now, from this machine? ==="
cat > /tmp/nettest.go <<'EOF'
package main

import (
	"fmt"
	"net/http"
	"time"
)

func main() {
	c := &http.Client{Timeout: 8 * time.Second}
	for _, u := range []string{
		"https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT",
		"https://api.kraken.com/0/public/Ticker?pair=GNOTUSD",
		"https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd",
	} {
		t0 := time.Now()
		r, err := c.Get(u)
		if err != nil {
			fmt.Printf("FAIL %s -> %v\n", u, err)
			continue
		}
		r.Body.Close()
		fmt.Printf("OK   %s -> HTTP %d in %v\n", u, r.StatusCode, time.Since(t0).Round(time.Millisecond))
	}
}
EOF
export PATH="$HOME/.local/go/bin:$PATH"
cd /tmp && go run /tmp/nettest.go 2>&1 | head -20
