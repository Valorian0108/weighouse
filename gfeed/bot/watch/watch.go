package watch

import (
	"context"
	"fmt"
	"strings"
	"time"
)

// Config drives one watcher pass. GasWantedDefault is the fallback when a
// simulate yields no usable suggestion (poisoned or missing); GasFee ""
// means auto: the Onyx formula when Onyx is true, otherwise the local
// rehearsal-proven default. FaucetMicro > 0 calls bank.Faucet for the
// liquidator key before scanning (the watcher must hold WUSD to repay the
// borrower's debt; the faucet is open and capped on-chain at 1000 WUSD per
// call, ledger O28).
type Config struct {
	Bank             string
	Remote           string
	Bin              string
	Signer           *Caller
	GasWantedDefault int64
	GasFee           string
	Onyx             bool
	FaucetMicro      int64
	DryRun           bool
	Timeout          time.Duration
}

// localFeeDefault is the gnodev-rehearsal-proven fee (the local chain does
// not charge the ruinous Onyx cap; submit.LocalGasFeeDefault is the same
// value, kept private to the watch package for testability).
const localFeeDefault = "3000000ugnot"

// SimGasBudget is the gas-wanted the watcher gives a SIMULATE-ONLY probe.
// It must simply exceed the real gas-used so the simulation completes and
// reports a suggestion; it is never charged. The bank's heaviest call,
// Liquidate, used ~17.6M in the M7.3 rehearsal, so 40M leaves wide headroom.
// The simulate's gas-fee is derived from this budget via autoFee, which on
// Onyx satisfies the chain minimum (gw x 0.001 ugnot) and locally reuses the
// proven 3000000ugnot.
const SimGasBudget int64 = 40_000_000

// autoFee resolves the gas-fee for a given gas-wanted: the explicit override
// if set, else the Onyx §12 formula, else the local rehearsal default.
func autoFee(cfg Config, gasWanted int64) string {
	if cfg.GasFee != "" {
		return cfg.GasFee
	}
	if cfg.Onyx {
		return OnyxFee(gasWanted)
	}
	return localFeeDefault
}

// Action is one vault the watcher acted on (or dry-ran).
type Action struct {
	Addr       string
	HF         string
	DebtMicro  int64
	RepayMicro int64
	SimGas     int64
	GasWanted  int64
	GasFee     string
	Height     string // HEIGHT line from the broadcast (empty in dry runs)
	Hash       string // TX HASH line from the broadcast (receipt evidence)
	Verified   bool   // post-tx dashboard no longer marks the vault LIQUIDATABLE
	Dry        bool
	Err        error
}

// Result summarizes one pass.
type Result struct {
	Frozen   bool
	Vaults   []Vault
	Actions  []Action
	FaucetTx string // HEIGHT line of the faucet call, if any
	Notes    []string
}

// RunOnce performs a single watcher pass: read the dashboard, liquidate
// every vault the realm marks LIQUIDATABLE (simulate first, then broadcast,
// then verify), and report. A frozen feed is NOT an error: the realm
// refuses Liquidate while frozen, so the correct watcher behavior is to
// wait and look again next pass.
func RunOnce(ctx context.Context, cfg Config) (Result, error) {
	var res Result
	if cfg.Signer == nil {
		return res, fmt.Errorf("watch: Signer is required")
	}
	if cfg.Bank == "" || cfg.Remote == "" {
		return res, fmt.Errorf("watch: Bank and Remote are required")
	}
	if cfg.Timeout <= 0 {
		cfg.Timeout = 60 * time.Second
	}
	if cfg.GasWantedDefault <= 0 {
		cfg.GasWantedDefault = 25_000_000 // Liquidate rehearsed at ~17.6M used
	}

	page, err := fetch(ctx, cfg)
	if err != nil {
		return res, err
	}
	if FeedFrozen(page) {
		res.Frozen = true
		res.Notes = append(res.Notes, "feed frozen: Liquidate refuses while frozen, nothing to do this pass")
		return res, nil
	}
	res.Vaults, err = ParseBorrowers(page)
	if err != nil {
		return res, err
	}

	// Optional faucet top-up for the liquidator's WUSD balance.
	if cfg.FaucetMicro > 0 {
		fctx, cancel := context.WithTimeout(ctx, cfg.Timeout)
		h, out, ferr := callBank(fctx, cfg, "Faucet", fmt.Sprintf("%d", cfg.FaucetMicro))
		cancel()
		if ferr != nil {
			return res, fmt.Errorf("watch: faucet top-up failed: %w (output: %s)", ferr, truncate(out))
		}
		res.FaucetTx = h
	}

	for _, v := range res.Vaults {
		if v.State != "LIQUIDATABLE" {
			continue
		}
		a := Action{Addr: v.Addr, HF: v.HF, DebtMicro: v.DebtMicro, Dry: cfg.DryRun}
		a.RepayMicro = RepayFor(v)
		if a.RepayMicro < 1 {
			a.Err = fmt.Errorf("debt %d micro is too small to halve into a positive repayment", v.DebtMicro)
			res.Actions = append(res.Actions, a)
			continue
		}
		res.Actions = append(res.Actions, liquidate(ctx, cfg, a))
	}
	return res, nil
}

// liquidate runs the prove-then-act sequence for one vault: simulate,
// choose gas, broadcast (unless dry), verify.
func liquidate(ctx context.Context, cfg Config, a Action) Action {
	sctx, cancel := context.WithTimeout(ctx, cfg.Timeout)
	simGas, simOut, err := cfg.Signer.Simulate(sctx, SimGasBudget, autoFee(cfg, SimGasBudget),
		"Liquidate", a.Addr, fmt.Sprintf("%d", a.RepayMicro))
	cancel()
	a.SimGas = simGas
	if err != nil {
		a.Err = fmt.Errorf("simulate failed: %w (output: %s)", err, truncate(simOut))
		return a
	}
	// gnokey's suggestion already carries a 5% margin over the measured gas
	// used; broadcast with it directly (Onyx charges the fee cap IN FULL, so
	// extra headroom would just cost more for nothing).
	a.GasWanted = simGas
	if a.GasWanted <= 0 {
		a.GasWanted = cfg.GasWantedDefault
	}
	a.GasFee = autoFee(cfg, a.GasWanted)
	if cfg.DryRun {
		a.Height = "(dry run: not broadcast)"
		return a
	}

	bctx, cancel2 := context.WithTimeout(ctx, cfg.Timeout)
	height, out, err := cfg.Signer.Broadcast(bctx, a.GasWanted, a.GasFee, "Liquidate", a.Addr, fmt.Sprintf("%d", a.RepayMicro))
	cancel2()
	a.Height = height
	a.Hash = TxHash(out)
	if err != nil {
		a.Err = fmt.Errorf("broadcast failed: %w (output: %s)", err, truncate(out))
		return a
	}

	// Verify from fresh state: re-read the dashboard and confirm the realm
	// no longer marks this vault LIQUIDATABLE.
	vctx, cancel3 := context.WithTimeout(ctx, cfg.Timeout)
	page, err := fetch(vctx, cfg)
	cancel3()
	if err != nil {
		a.Err = fmt.Errorf("broadcast confirmed (%s) but verification read failed: %w", height, err)
		return a
	}
	vaults, err := ParseBorrowers(page)
	if err != nil {
		a.Err = fmt.Errorf("broadcast confirmed (%s) but verification parse failed: %w", height, err)
		return a
	}
	for _, v := range vaults {
		if v.Addr == a.Addr {
			a.Verified = v.State != "LIQUIDATABLE"
			if !a.Verified {
				a.Err = fmt.Errorf("broadcast confirmed (%s) but %s is STILL LIQUIDATABLE (debt may have grown; next pass retries)", height, a.Addr)
			}
			return a
		}
	}
	// The vault row vanished entirely: with collateral and shares both at
	// zero the render skips the row, which after a max-close liquidation is
	// not expected (half the debt remains). Treat as unverified, not failed.
	a.Err = fmt.Errorf("broadcast confirmed (%s) but %s no longer has a dashboard row", height, a.Addr)
	return a
}

// callBank simulates then broadcasts an arbitrary bank function (used for
// the faucet top-up). Same gas rules as liquidate.
func callBank(ctx context.Context, cfg Config, fn string, args ...string) (height, out string, err error) {
	simGas, simOut, err := cfg.Signer.Simulate(ctx, SimGasBudget, autoFee(cfg, SimGasBudget), fn, args...)
	if err != nil {
		return "", simOut, err
	}
	if cfg.DryRun {
		return "(dry run: not broadcast)", simOut, nil
	}
	gw := simGas
	if gw <= 0 {
		gw = cfg.GasWantedDefault
	}
	height, out, err = cfg.Signer.Broadcast(ctx, gw, autoFee(cfg, gw), fn, args...)
	return height, out, err
}

func fetch(ctx context.Context, cfg Config) (string, error) {
	fctx, cancel := context.WithTimeout(ctx, cfg.Timeout)
	defer cancel()
	return FetchDashboard(fctx, cfg.Signer.Run, cfg.Bin, cfg.Remote, cfg.Bank)
}

// FormatReport renders a watcher pass as receipt-style log lines.
func FormatReport(res Result) []string {
	var lines []string
	if res.FaucetTx != "" {
		lines = append(lines, fmt.Sprintf("faucet top-up: %s", res.FaucetTx))
	}
	for _, n := range res.Notes {
		lines = append(lines, n)
	}
	var liq []string
	for _, v := range res.Vaults {
		if v.State == "LIQUIDATABLE" {
			liq = append(liq, v.Addr)
		}
	}
	lines = append(lines, fmt.Sprintf("vaults: %d row(s), %d liquidatable (%s)",
		len(res.Vaults), len(liq), strings.Join(liq, ", ")))
	for _, a := range res.Actions {
		switch {
		case a.Err != nil:
			lines = append(lines, fmt.Sprintf("ACTION %s repay %d: %v", a.Addr, a.RepayMicro, a.Err))
		case a.Dry:
			lines = append(lines, fmt.Sprintf("ACTION(dry) %s hf %s repay %d sim-gas %d", a.Addr, a.HF, a.RepayMicro, a.SimGas))
		default:
			lines = append(lines, fmt.Sprintf("ACTION %s hf %s repay %d gas-wanted %d fee %s %s %s verified=%v",
				a.Addr, a.HF, a.RepayMicro, a.GasWanted, a.GasFee, a.Height, a.Hash, a.Verified))
		}
	}
	if len(res.Actions) == 0 && !res.Frozen {
		lines = append(lines, "nothing liquidatable; no action taken")
	}
	return lines
}
