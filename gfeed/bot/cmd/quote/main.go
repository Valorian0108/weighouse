// Command quote is the M4 smoke test: one shot at all three live sources,
// concurrently, printing each price in micro-USD and dollars plus the
// cross-source spread. It signs nothing and touches no chain - it only
// proves the fetch layer works against the real internet.
//
// Usage: go run ./cmd/quote
// Exit code: 0 if every source answered, 1 if any failed (the poll loop
// will tolerate partial failure; this command deliberately does not).
package main

import (
	"context"
	"fmt"
	"os"
	"sync"
	"time"

	"github.com/Valorian0108/the_waag/bot/fetch"
)

func main() {
	// One overall deadline for the whole sweep, on top of the per-request
	// timeout: belt and braces.
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	// fetch.NewClient, never a bare &http.Client{}: the default connection
	// pool silently wedged the sustained run twice (see fetch.NewTransport).
	client := fetch.NewClient()

	type result struct {
		src   fetch.Source
		price int64
		err   error
		dur   time.Duration
	}

	results := make([]result, len(fetch.GNOTSources))
	var wg sync.WaitGroup
	for i, src := range fetch.GNOTSources {
		wg.Add(1)
		go func(i int, src fetch.Source) {
			defer wg.Done()
			start := time.Now()
			price, err := fetch.FetchPrice(ctx, client, src)
			results[i] = result{src: src, price: price, err: err, dur: time.Since(start)}
		}(i, src)
	}
	wg.Wait()

	fmt.Println("| source    | price        | micro-USD | took    |")
	fmt.Println("|-----------|--------------|-----------|---------|")
	var prices []int64
	failed := 0
	for _, r := range results {
		if r.err != nil {
			failed++
			fmt.Printf("| %-9s | %-12s | %-9s | %-7s |\n", r.src.Name, "ERROR", "-", r.dur.Round(time.Millisecond))
			fmt.Printf("            reason: %v\n", r.err)
			continue
		}
		prices = append(prices, r.price)
		fmt.Printf("| %-9s | %-12s | %-9d | %-7s |\n", r.src.Name, fetch.FormatUSD(r.price), r.price, r.dur.Round(time.Millisecond))
	}

	if len(prices) >= 2 {
		lo, hi := prices[0], prices[0]
		for _, p := range prices[1:] {
			if p < lo {
				lo = p
			}
			if p > hi {
				hi = p
			}
		}
		// spread in basis points, integer math: (hi-lo)*10000/lo
		spreadBps := (hi - lo) * 10000 / lo
		fmt.Printf("\nspread: %d bps (%s .. %s)\n", spreadBps, fetch.FormatUSD(lo), fetch.FormatUSD(hi))
		if spreadBps > 1000 {
			fmt.Println("WARNING: spread exceeds the on-chain deviation guard (1000 bps)")
		}
	}

	if failed > 0 {
		fmt.Printf("\n%d of %d sources FAILED\n", failed, len(results))
		os.Exit(1)
	}
	fmt.Printf("\nall %d sources answered\n", len(results))
}
