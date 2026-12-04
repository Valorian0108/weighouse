package watch

import (
	"context"
	"fmt"
	"regexp"
	"strconv"
	"strings"

	"github.com/Valorian0108/the_waag/bot/submit"
)

// Caller signs and broadcasts one bank function call through the gnokey
// CLI, mirroring submit.Gnokey's proven invocation shape (maketx call with
// per-argument -args flags, password piped through stdin).
type Caller struct {
	Bin      string // "" = "gnokey" from PATH
	PkgPath  string // the bank realm, e.g. gno.land/r/<ns>/waag/bank/v1
	Key      string // gnokey key name that signs (the liquidator)
	Password string // stdin only, never argv
	ChainID  string // "dev" | "onyx-1"
	Remote   string // RPC endpoint
	Run      submit.Runner
}

// Simulate runs `maketx call -simulate only` and returns the suggested
// gas-wanted plus the raw output. Nothing is broadcast.
//
// The simulate tx carries simGasWanted/simGasFee so gnokey can construct it,
// exactly like the proven shell call() helper and submit.Gnokey (both pass
// gas flags even for simulate). Simulate does not charge a fee, so
// simGasWanted only has to EXCEED the real gas-used for the simulation to
// complete and report a suggestion.
//
// ARGUMENT ORDER IS LOAD-BEARING: `-simulate only` is a flag of the
// `maketx call` SUBCOMMAND, so it must come AFTER `call`. gnokey parses
// top-level flags first and a leading `-simulate` dies with "flag provided
// but not defined: -simulate". Caught live in the M7.5 gnodev rehearsal
// (receipt gfeed-runs/m75_watcher_gnodev.log) after the unit test passed -
// the fake runner had only checked for the flag's presence, not its
// position. The test now asserts position too.
//
// Gas-suggestion parsing follows deploy.sh's live-proven rules: accept
// either gnokey phrasing, and REJECT suggestions <= 1e6 - a failed
// simulate poisons the output with "suggested ...: 0" (M7.3 rehearsal runs
// 2-3). A rejected or missing suggestion yields 0 so the caller falls back
// to its configured default.
func (c *Caller) Simulate(ctx context.Context, simGasWanted int64, simGasFee, fn string, args ...string) (suggestedGas int64, out string, err error) {
	callArgs := c.callArgs(fn, args...)
	callArgs = append(callArgs,
		"-gas-wanted", strconv.FormatInt(simGasWanted, 10),
		"-gas-fee", simGasFee,
		"-simulate", "only",
	)
	out, err = c.run(ctx, callArgs)
	if err != nil {
		return 0, out, fmt.Errorf("watch: simulate %s failed: %w (output: %s)", fn, err, truncate(out))
	}
	if strings.Contains(out, "--= Error =--") {
		return 0, out, fmt.Errorf("watch: simulate %s rejected on-chain: %s", fn, truncate(out))
	}
	suggestedGas = parseSuggestedGas(out)
	return suggestedGas, out, nil
}

// Broadcast signs and broadcasts the real call. Success follows the §13
// rule: the output must contain "OK!"; exit codes are not trusted. It
// returns the HEIGHT line (empty if gnokey did not print one) and the raw
// output for the receipt.
func (c *Caller) Broadcast(ctx context.Context, gasWanted int64, gasFee string, fn string, args ...string) (height string, out string, err error) {
	if gasWanted <= 0 {
		return "", "", fmt.Errorf("watch: refusing to broadcast %s with gas-wanted %d (§13: never broadcast 0/low gas)", fn, gasWanted)
	}
	if gasFee == "" || gasFee == "0ugnot" {
		return "", "", fmt.Errorf("watch: refusing to broadcast %s with empty gas-fee", fn)
	}
	callArgs := c.callArgs(fn, args...)
	callArgs = append(callArgs,
		"-gas-wanted", strconv.FormatInt(gasWanted, 10),
		"-gas-fee", gasFee,
	)
	out, err = c.run(ctx, callArgs)
	if !strings.Contains(out, "OK!") {
		return "", out, fmt.Errorf("watch: broadcast %s NOT confirmed (no OK! in output): %s", fn, truncate(out))
	}
	_ = err // "OK!" outranks the exit code (§13); err is kept out of the verdict on purpose
	return heightLine(out), out, nil
}

// callArgs builds the shared part of the gnokey invocation. Each function
// argument gets its own -args flag (keyscli/call.go: Args is a
// commands.StringArr, verified in submit.go's header comment).
func (c *Caller) callArgs(fn string, args ...string) []string {
	out := []string{
		"maketx", "call",
		"-pkgpath", c.PkgPath,
		"-func", fn,
	}
	for _, a := range args {
		out = append(out, "-args", a)
	}
	out = append(out, "-chainid", c.ChainID, "-remote", c.Remote)
	return out
}

func (c *Caller) run(ctx context.Context, callArgs []string) (string, error) {
	run := c.Run
	if run == nil {
		run = submit.ExecRunner
	}
	bin := c.Bin
	if bin == "" {
		bin = "gnokey"
	}
	// The key name is the positional arg; the password arrives via stdin
	// and never appears in argv (ps-safe, submit.go precedent).
	full := append(callArgs, "-insecure-password-stdin", c.Key)
	return run(ctx, c.Password, bin, full...)
}

// suggestedRE matches both gnokey phrasings seen live (deploy.sh lines
// 114-116 parses the same two):
//
//	suggested gas-wanted (gas used + 5%): 19398805
//	suggested, with 5% margin: 19398805
//
// The middle segment may contain digits ("+ 5%"), so it is "anything up to
// the colon", not "anything except digits".
var suggestedRE = regexp.MustCompile(`suggested[^:\n]*:\s*([0-9]+)`)

// parseSuggestedGas extracts the suggested gas-wanted, applying the
// poisoning guard: anything <= 1e6 is treated as absent (0).
func parseSuggestedGas(out string) int64 {
	m := suggestedRE.FindStringSubmatch(out)
	if m == nil {
		return 0
	}
	n, err := strconv.ParseInt(m[1], 10, 64)
	if err != nil || n <= 1_000_000 {
		return 0
	}
	return n
}

// OnyxFee computes the Onyx gas-fee from the master doc §12 formula:
// gas-fee = gas-wanted x 0.001 ugnot x 1.25 margin = gw x 125 / 100000,
// rounded up. Onyx charges the fee cap IN FULL even on a revert (O22), so
// the formula fee is both sufficient and never ruinous.
func OnyxFee(gasWanted int64) string {
	fee := (gasWanted*125 + 99_999) / 100_000
	return strconv.FormatInt(fee, 10) + "ugnot"
}

func heightLine(out string) string {
	for _, line := range strings.Split(out, "\n") {
		if strings.Contains(line, "HEIGHT") {
			return strings.TrimSpace(line)
		}
	}
	return ""
}

// TxHash extracts gnokey's "TX HASH: <base64>" line for the receipt.
func TxHash(out string) string {
	for _, line := range strings.Split(out, "\n") {
		if strings.Contains(line, "TX HASH") {
			return strings.TrimSpace(line)
		}
	}
	return ""
}
