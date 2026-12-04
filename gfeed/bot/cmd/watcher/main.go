// Command watcher is the M7.5 liquidation watcher: every -interval it reads
// the bank's dashboard, and for every vault the realm marks LIQUIDATABLE it
// simulates and then broadcasts bank.Liquidate(borrower, debt/2) - the
// close-factor-max repayment the M7.3 rehearsal proved live.
//
// Usage (gnodev, defaults point at the local chain):
//
//	GFEED_PASSWORD=dev-only-testnet go run ./cmd/watcher -once
//	GFEED_PASSWORD=dev-only-testnet go run ./cmd/watcher                 # 60s loop
//	GFEED_PASSWORD=... go run ./cmd/watcher -once -simulate only         # dry run
//
// Onyx (the fee is computed from the master doc §12 formula, never the
// ruinous 3 GNOT local default; -gas-fee overrides):
//
//	GFEED_PASSWORD=... go run ./cmd/watcher -once -remote https://rpc.onyx.testnets.gno.land:443 \
//	  -chainid onyx-1 -key alice -faucet 40000000
//
// The watcher must hold WUSD to repay debt; -faucet N calls the open bank
// faucet for the signer before scanning (capped on-chain at 1000 WUSD per
// call, ledger O28). The password is read from GFEED_PASSWORD or -password
// and piped to gnokey through stdin, never argv.
package main

import (
	"context"
	"flag"
	"log"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/Valorian0108/the_waag/bot/watch"
)

const defaultBank = "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1"

func main() {
	var (
		interval  = flag.Duration("interval", 60*time.Second, "poll interval between passes")
		once      = flag.Bool("once", false, "run a single pass and exit (smoke/e2e mode)")
		remote    = flag.String("remote", "http://127.0.0.1:26657", "chain RPC endpoint")
		chainID   = flag.String("chainid", "dev", "chain id (dev for gnodev, onyx-1 for Onyx)")
		bank      = flag.String("bank", defaultBank, "bank realm package path")
		key       = flag.String("key", "alice", "gnokey key name that liquidates (permissionless: any funded key works)")
		password  = flag.String("password", "", "key password (prefer the GFEED_PASSWORD env var)")
		simulate  = flag.String("simulate", "", "\"only\" = dry run, never broadcast; empty = broadcast")
		gasFee    = flag.String("gas-fee", "", "explicit gas fee per call; empty = auto (Onyx formula gw x 0.001 ugnot x 1.25, local default otherwise)")
		gasDef    = flag.Int64("gas-default", 25_000_000, "fallback gas-wanted when a simulate yields no usable suggestion")
		faucet    = flag.Int64("faucet", 0, "call bank.Faucet with this many micro-WUSD for the signer before scanning (0 = off)")
		gnokeyBin = flag.String("gnokey", "gnokey", "path to the gnokey binary")
		passTO    = flag.Duration("pass-timeout", 90*time.Second, "per-pass timeout (queries + simulate + broadcast)")
	)
	flag.Parse()
	log.SetFlags(log.LstdFlags)
	log.SetPrefix("watcher: ")

	pw := *password
	if pw == "" {
		pw = os.Getenv("GFEED_PASSWORD")
	}
	if pw == "" {
		log.Fatal("no key password: set GFEED_PASSWORD or pass -password")
	}
	if *simulate != "" && *simulate != "only" {
		log.Fatalf("-simulate must be empty or \"only\" (got %q)", *simulate)
	}
	if *faucet < 0 || *faucet > 1_000_000_000 {
		log.Fatalf("-faucet %d out of range (0..1000000000 micro-WUSD; the realm caps a single call at 1000 WUSD)", *faucet)
	}

	onyx := *chainID == "onyx-1" || strings.Contains(*remote, "onyx")

	cfg := watch.Config{
		Bank:             *bank,
		Remote:           *remote,
		Bin:              *gnokeyBin,
		GasWantedDefault: *gasDef,
		GasFee:           *gasFee,
		Onyx:             onyx,
		FaucetMicro:      *faucet,
		DryRun:           *simulate == "only",
		Timeout:          *passTO,
		Signer: &watch.Caller{
			Bin:      *gnokeyBin,
			PkgPath:  *bank,
			Key:      *key,
			Password: pw,
			ChainID:  *chainID,
			Remote:   *remote,
		},
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	mode := "BROADCAST"
	if cfg.DryRun {
		mode = "SIMULATE-ONLY (dry run)"
	}
	log.Printf("start: interval=%s mode=%s remote=%s bank=%s key=%s faucet=%d onyx=%v",
		*interval, mode, *remote, *bank, *key, *faucet, onyx)

	runOne := func() bool {
		start := time.Now()
		res, err := watch.RunOnce(ctx, cfg)
		if err != nil {
			log.Printf("pass FAILED (%s): %v", time.Since(start).Round(time.Millisecond), err)
			return false
		}
		state := "healthy"
		if res.Frozen {
			state = "FEED FROZEN"
		}
		log.Printf("pass ok (%s, %s):", state, time.Since(start).Round(time.Millisecond))
		for _, line := range watch.FormatReport(res) {
			log.Printf("   %s", line)
		}
		for _, a := range res.Actions {
			if a.Err != nil {
				return false
			}
		}
		return true
	}

	if *once {
		if !runOne() {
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
