// Package submit signs and broadcasts price submissions through the
// gnokey CLI - the exact invocation proven live in the M3 rehearsals
// (m3_rehearse_crash.sh lines 17-28), with every flag verified against
// the gnolang/gno v1.8.0 source before use:
//
//   - -pkgpath / -func / -args: gno.land/pkg/keyscli/call.go
//     (Args is commands.StringArr, so each value needs its own -args)
//   - -insecure-password-stdin: tm2/pkg/crypto/keys/client/root.go:81
//   - -gas-wanted / -gas-fee / -chainid / -remote / -broadcast /
//     -simulate: tm2/pkg/crypto/keys/client/maketx.go
//
// Success rule (§13 lesson, learned from a real gnodev trap): a tx only
// counts as broadcast if the output contains "OK!" - exit codes alone are
// NOT trusted.
package submit

import (
	"bytes"
	"context"
	"fmt"
	"os/exec"
	"strconv"
	"strings"
)

// Output carries the interesting parts of a confirmed submission.
type Output struct {
	HeightLine string // the gnokey line containing HEIGHT, if any (best-effort, for logs)
	Raw        string // trimmed raw output, truncated for safe logging
}

// Submitter submits one source's price to the oracle realm.
type Submitter interface {
	Submit(ctx context.Context, source string, priceMicro int64) (Output, error)
}

// Runner executes one command with stdin piped in and stdout+stderr
// captured. Injectable so tests never touch a real gnokey or chain.
type Runner func(ctx context.Context, stdin string, name string, args ...string) (string, error)

// ExecRunner is the production Runner: runs the command, pipes the
// password into stdin, and merges stdout+stderr into one string (gnokey
// writes its result lines to stdout but errors can land on either).
func ExecRunner(ctx context.Context, stdin string, name string, args ...string) (string, error) {
	cmd := exec.CommandContext(ctx, name, args...)
	cmd.Stdin = strings.NewReader(stdin + "\n")
	var out bytes.Buffer
	cmd.Stdout = &out
	cmd.Stderr = &out
	err := cmd.Run()
	return out.String(), err
}

// Gnokey is the CLI-shelling Submitter. One Gnokey serves all sources;
// the per-source key allowlist (ledger O2) is enforced on-chain - here we
// only have to pick the RIGHT key per source, or the realm rejects the tx.
type Gnokey struct {
	BinPath   string            // path to gnokey; "" = "gnokey" from PATH
	PkgPath   string            // oracle realm package path
	Func      string            // "" = "SubmitPrice"
	Asset     string            // "" = "GNOT"
	GasWanted string            // e.g. "30000000" (rehearsal-proven for a call)
	GasFee    string            // e.g. "3000000ugnot"
	ChainID   string            // e.g. "dev" (gnodev) or "onyx-1"
	Remote    string            // e.g. "http://127.0.0.1:26657"
	Password  string            // fed via stdin; NEVER appears in argv (ps-safe)
	Simulate  string            // "" = broadcast (default); "only" = dry run, no broadcast
	KeyFor    map[string]string // source name -> gnokey key name
	Runner    Runner            // nil = ExecRunner
}

// Validate reports configuration mistakes before the first cycle instead
// of at broadcast time.
func (g *Gnokey) Validate() error {
	switch {
	case g.PkgPath == "":
		return fmt.Errorf("submit: PkgPath is required")
	case g.ChainID == "":
		return fmt.Errorf("submit: ChainID is required")
	case g.Remote == "":
		return fmt.Errorf("submit: Remote is required")
	case g.GasWanted == "" || g.GasWanted == "0":
		// §13: never broadcast gas-wanted 0.
		return fmt.Errorf("submit: GasWanted must be set and non-zero")
	case g.GasFee == "" || g.GasFee == "0ugnot":
		return fmt.Errorf("submit: GasFee must be set and non-zero")
	case g.Password == "":
		return fmt.Errorf("submit: Password is required (flag or GFEED_PASSWORD env)")
	case len(g.KeyFor) == 0:
		return fmt.Errorf("submit: KeyFor must map every source to a key")
	case g.Simulate != "" && g.Simulate != "only" && g.Simulate != "none" && g.Simulate != "test":
		return fmt.Errorf("submit: Simulate must be empty, \"only\", \"none\" or \"test\" (maketx.go v1.8.0)")
	}
	return nil
}

// LocalGasFeeDefault is the feeder's local-rehearsal-proven gas-fee default.
// On Onyx it would be ACCEPTED but ruinous: the chain charges the fee cap in
// full (block gas price 1ugnot/1000gas, measured 2026-11-27, ledger O22/§13),
// so 3000000ugnot = 3 GNOT per SubmitPrice — a 20 GNOT feeder dies in ~7
// cycles. Onyx runs must pass an explicit fee per the master-doc §12 formula
// (gas-fee ≈ gas-wanted × 0.001 ugnot × 1.25 margin).
const LocalGasFeeDefault = "3000000ugnot"

// ValidateOnyxFee stops the ruinous-default trap at startup instead of
// cycle 7. feeExplicit comes from flag.Visit in main: only a human who
// consciously set -gas-fee may run the feeder against Onyx.
func ValidateOnyxFee(chainID, remote string, feeExplicit bool) error {
	if !strings.Contains(remote, "onyx") && chainID != "onyx-1" {
		return nil
	}
	if !feeExplicit {
		return fmt.Errorf("submit: Onyx needs an explicit -gas-fee: the chain charges the cap IN FULL, so the local default %s would cost 3 GNOT per submission (master doc §12 formula: gas-fee ≈ gas-wanted × 0.001 ugnot × 1.25)", LocalGasFeeDefault)
	}
	return nil
}

// Submit signs and broadcasts SubmitPrice(source, asset, priceMicro) with
// the key configured for that source. It never panics; every failure mode
// is a wrapped error naming the source, so the poll loop can record it and
// keep the other sources alive.
func (g *Gnokey) Submit(ctx context.Context, source string, priceMicro int64) (Output, error) {
	if err := g.Validate(); err != nil {
		return Output{}, fmt.Errorf("%s: %w", source, err)
	}
	key := g.KeyFor[source]
	if key == "" {
		return Output{}, fmt.Errorf("%s: no key configured for this source", source)
	}
	if priceMicro <= 0 {
		// A non-positive price would be rejected on-chain anyway (feedmath
		// treats Price 0 as invalid); refuse it here so gas is never burned
		// on a guaranteed rejection.
		return Output{}, fmt.Errorf("%s: refusing to submit non-positive price %d", source, priceMicro)
	}

	fn := g.Func
	if fn == "" {
		fn = "SubmitPrice"
	}
	asset := g.Asset
	if asset == "" {
		asset = "GNOT"
	}
	bin := g.BinPath
	if bin == "" {
		bin = "gnokey"
	}

	args := []string{
		"maketx", "call",
		"-pkgpath", g.PkgPath,
		"-func", fn,
		"-args", source,
		"-args", asset,
		"-args", strconv.FormatInt(priceMicro, 10),
		"-gas-wanted", g.GasWanted,
		"-gas-fee", g.GasFee,
		"-chainid", g.ChainID,
		"-remote", g.Remote,
	}
	if g.Simulate != "" {
		args = append(args, "-simulate", g.Simulate)
	}
	// The key name is the positional arg; the password arrives via stdin.
	args = append(args, "-insecure-password-stdin", key)

	run := g.Runner
	if run == nil {
		run = ExecRunner
	}
	out, err := run(ctx, g.Password, bin, args...)

	if err != nil {
		return Output{}, fmt.Errorf("%s: gnokey failed: %w (output: %s)", source, err, truncate(out))
	}
	if g.Simulate == "only" {
		// Dry run: nothing is broadcast, so "OK!" never appears. Success is
		// the command completing without error AND without gnokey's simulate
		// reporting a tx-level failure.
		if strings.Contains(out, "suggested gas-wanted") || strings.Contains(out, "OK!") {
			return Output{Raw: truncate(out)}, nil
		}
		if strings.Contains(out, "error") || strings.Contains(out, "panic") {
			return Output{}, fmt.Errorf("%s: simulate-only rejected: %s", source, truncate(out))
		}
		return Output{Raw: truncate(out)}, nil
	}
	// Real broadcast: only "OK!" counts (§13 - exit codes lie).
	if !strings.Contains(out, "OK!") {
		return Output{}, fmt.Errorf("%s: broadcast NOT confirmed (no OK! in output): %s", source, truncate(out))
	}
	return Output{HeightLine: heightLine(out), Raw: truncate(out)}, nil
}

// heightLine returns the first output line containing HEIGHT, or "".
func heightLine(out string) string {
	for _, line := range strings.Split(out, "\n") {
		if strings.Contains(line, "HEIGHT") {
			return strings.TrimSpace(line)
		}
	}
	return ""
}

const maxRawLen = 1200

func truncate(s string) string {
	s = strings.TrimSpace(s)
	if len(s) > maxRawLen {
		return s[:maxRawLen] + "...(truncated)"
	}
	return s
}
