// Command feeder is the M4 heartbeat: every -interval (default 60s,
// owner-approved §7 2026-11-25), fetch all three sources concurrently and
// submit each with its own feeder key (ledger O2). One sick source logs an
// error and skips its submission; the others carry on (the on-chain
// staleness window absorbs the misses).
//
// Usage (gnodev, defaults point at the local chain):
//
//	GFEED_PASSWORD=dev-only-testnet go run ./cmd/feeder -once
//	GFEED_PASSWORD=dev-only-testnet go run ./cmd/feeder            # 60s loop
//	GFEED_PASSWORD=... go run ./cmd/feeder -once -simulate only    # dry run
//
// The password is read from GFEED_PASSWORD or -password; it is piped to
// gnokey via stdin and never appears in argv.
package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/Valorian0108/the_waag/bot/fetch"
	"github.com/Valorian0108/the_waag/bot/poll"
	"github.com/Valorian0108/the_waag/bot/submit"
)

func main() {
	var (
		interval  = flag.Duration("interval", 60*time.Second, "poll interval between cycles")
		once      = flag.Bool("once", false, "run a single cycle and exit (smoke/e2e mode)")
		remote    = flag.String("remote", "http://127.0.0.1:26657", "chain RPC endpoint")
		chainID   = flag.String("chainid", "dev", "chain id (dev for gnodev, onyx-1 for Onyx)")
		pkgpath   = flag.String("pkgpath", "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0", "oracle realm package path")
		gasWanted = flag.String("gas-wanted", "30000000", "gas-wanted per SubmitPrice call (rehearsal-proven)")
		gasFee    = flag.String("gas-fee", "3000000ugnot", "gas fee per SubmitPrice call")
		keysFlag  = flag.String("keys", "kucoin=feeder-kucoin,kraken=feeder-kraken,coingecko=feeder-coingecko", "comma-separated source=keyname pairs")
		password  = flag.String("password", "", "key password (prefer the GFEED_PASSWORD env var)")
		simulate  = flag.String("simulate", "", "\"only\" = dry run, never broadcast; empty = broadcast")
		gnokeyBin = flag.String("gnokey", "gnokey", "path to the gnokey binary")
		submitTO  = flag.Duration("submit-timeout", 30*time.Second, "per-submission timeout (sign+simulate+broadcast)")
		retries   = flag.Int("retries", 1, "extra fetch attempts per source per cycle (master doc §7: one retry per cycle; 0 disables)")
		quorum    = flag.Int("quorum", 2, "healthy sources needed to publish a fresh median (must match the on-chain quorum, ledger O6)")
		alertAt   = flag.Int("alert-after", poll.DefaultAlertThreshold, "consecutive below-quorum cycles before logging an ALERT (0 disables the watchdog)")
		alertRe   = flag.Int("alert-repeat", poll.DefaultAlertRepeat, "re-alert every N cycles while an outage continues (0 = announce once)")
		poisonSrc = flag.String("poison", "", "DEMO MODE: corrupt this source's price before submitting; the on-chain guard must reject it (M4 exit criterion 3)")
		poisonFac = flag.Int64("poison-factor", 2, "multiplier applied to the poisoned source's fetched price")
	)
	flag.Parse()
	// Which flags did a human actually set? The Onyx fee guard (submit.
	// ValidateOnyxFee) must distinguish "consciously chosen" from "default".
	explicit := map[string]bool{}
	flag.Visit(func(f *flag.Flag) { explicit[f.Name] = true })
	// Timestamps on: the sustained-run exit criterion is judged from this
	// log hours later, so every cycle line must carry its time.
	log.SetFlags(log.LstdFlags)
	log.SetPrefix("feeder: ")

	pw := *password
	if pw == "" {
		pw = os.Getenv("GFEED_PASSWORD")
	}
	if pw == "" {
		log.Fatal("no key password: set GFEED_PASSWORD or pass -password")
	}

	keyFor, err := parseKeys(*keysFlag)
	if err != nil {
		log.Fatal(err)
	}
	// Every configured source must have a key - a missing one would fail
	// at broadcast time instead of startup.
	for _, src := range fetch.GNOTSources {
		if keyFor[src.Name] == "" {
			log.Fatalf("no key configured for source %q (-keys)", src.Name)
		}
	}

	sub := &submit.Gnokey{
		BinPath:   *gnokeyBin,
		PkgPath:   *pkgpath,
		GasWanted: *gasWanted,
		GasFee:    *gasFee,
		ChainID:   *chainID,
		Remote:    *remote,
		Password:  pw,
		Simulate:  *simulate,
		KeyFor:    keyFor,
	}
	if err := sub.Validate(); err != nil {
		log.Fatal(err)
	}
	if err := submit.ValidateOnyxFee(*chainID, *remote, explicit["gas-fee"]); err != nil {
		log.Fatal(err)
	}

	jobs := make([]poll.Job, 0, len(fetch.GNOTSources))
	for _, src := range fetch.GNOTSources {
		jobs = append(jobs, poll.Job{Src: src, Key: keyFor[src.Name]})
	}

	client := fetch.NewClient()
	baseFetch := func(ctx context.Context, src fetch.Source) (int64, error) {
		return fetch.FetchPrice(ctx, client, src)
	}
	// §7 approved "one retry per cycle" but RunCycle only ever made one
	// attempt; Retry closes that gap. It is applied BEFORE Poison so that
	// demo-mode corrupts the price a successful attempt actually returned.
	fetchFn := poll.Retry(baseFetch, *retries, poll.RetryBackoff)

	if *poisonSrc != "" {
		known := false
		for _, src := range fetch.GNOTSources {
			if src.Name == *poisonSrc {
				known = true
			}
		}
		if !known {
			log.Fatalf("-poison: unknown source %q (must be one of the configured sources)", *poisonSrc)
		}
		if *poisonFac <= 1 {
			log.Fatalf("-poison-factor must be > 1 (a factor of 1 or less is not a lie the guard can catch)")
		}
		fetchFn = poll.Poison(fetchFn, *poisonSrc, *poisonFac)
		log.Printf("POISON MODE ENABLED for %q (x%d): its fetched price is corrupted before submission; the on-chain deviation guard MUST reject it and the dashboard MUST record the evidence. Demo use only.", *poisonSrc, *poisonFac)
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	mode := "BROADCAST"
	if *simulate == "only" {
		mode = "SIMULATE-ONLY (dry run)"
	}
	log.Printf("start: interval=%s mode=%s remote=%s pkgpath=%s retries=%d quorum=%d alert-after=%d alert-repeat=%d",
		*interval, mode, *remote, *pkgpath, *retries, *quorum, *alertAt, *alertRe)

	// Per-cycle budget. The fetch phase runs concurrently across sources, so
	// it costs ONE source's worst case (all attempts + backoffs), not the
	// sum. Submissions are sequential, so they cost len(jobs) submit
	// timeouts. +5s of slack for signing/gnokey startup.
	fetchBudget := time.Duration(*retries+1)*fetch.HTTPTimeout + time.Duration(*retries)*poll.RetryBackoff
	cycleBudget := fetchBudget + *submitTO*time.Duration(len(jobs)) + 5*time.Second

	// The watchdog exists because sustained run 1 was dead for two separate
	// ~15-minute windows and neither was noticed until the log was read hours
	// later (master doc §13). One BELOW-QUORUM line per minute is invisible
	// among hundreds of healthy ones; an explicit ALERT is not.
	watch := poll.NewWatchdog(*quorum, *alertAt, *alertRe)
	if *alertAt <= 0 {
		log.Print("watchdog DISABLED (-alert-after <= 0): a multi-cycle outage will only be visible by reading every cycle line")
		watch = nil
	}

	cycle := 0
	runOne := func() bool {
		cycle++
		cctx, cancel := context.WithTimeout(ctx, cycleBudget)
		defer cancel()
		start := time.Now()
		results := poll.RunCycle(cctx, jobs, fetchFn, sub)
		logCycle(cycle, results, time.Since(start), *quorum)
		healthy := results.Healthy()
		if watch != nil {
			for _, m := range watch.Observe(healthy, time.Now()) {
				log.Print(m.String())
			}
		}
		// Healthy == 0 with everything fetched fine means the chain is the
		// problem; either way we keep looping - the next cycle may succeed.
		return healthy >= *quorum
	}

	if *once {
		if !runOne() {
			// -once is a smoke test: below-quorum health is a failure.
			os.Exit(1)
		}
		return
	}
	for {
		runOne()
		select {
		case <-ctx.Done():
			log.Print("shutdown signal received; exiting")
			return
		case <-time.After(*interval):
		}
	}
}

func logCycle(n int, results poll.Results, took time.Duration, quorum int) {
	var parts []string
	for _, r := range results {
		switch {
		case r.FetchErr != nil:
			parts = append(parts, fmt.Sprintf("%s FETCH-ERR(%v)", r.Source, r.FetchErr))
		case r.SubmitErr != nil:
			parts = append(parts, fmt.Sprintf("%s %d SUBMIT-ERR(%v)", r.Source, r.Price, r.SubmitErr))
		default:
			h := r.HeightLine
			if h == "" {
				h = "ok"
			}
			parts = append(parts, fmt.Sprintf("%s %s %s", r.Source, fetch.FormatUSD(r.Price), h))
		}
	}
	summary := "HEALTHY"
	if results.Healthy() < quorum {
		summary = "BELOW-QUORUM"
	}
	log.Printf("cycle %d (%s, %s): %s", n, summary, took.Round(time.Millisecond), strings.Join(parts, " | "))
}

func parseKeys(s string) (map[string]string, error) {
	out := make(map[string]string)
	for _, pair := range strings.Split(s, ",") {
		pair = strings.TrimSpace(pair)
		if pair == "" {
			continue
		}
		k, v, ok := strings.Cut(pair, "=")
		if !ok || strings.TrimSpace(k) == "" || strings.TrimSpace(v) == "" {
			return nil, fmt.Errorf("bad -keys entry %q, want source=keyname", pair)
		}
		out[strings.TrimSpace(k)] = strings.TrimSpace(v)
	}
	if len(out) == 0 {
		return nil, fmt.Errorf("-keys is empty")
	}
	return out, nil
}
