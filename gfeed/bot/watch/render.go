// Package watch implements the M7.5 liquidation watcher: it reads the
// bank's dashboard (qrender, the surface proven live in the M7.3 rehearsal
// and on Onyx), finds vaults the realm itself marks LIQUIDATABLE, and calls
// bank.Liquidate with the close-factor-max repayment (half the debt, the
// same amount the rehearsal used).
//
// Design rules carried over from the feeder (all receipted):
//   - success = "OK!" in the output, exit codes are NOT trusted (§13)
//   - simulate before every real broadcast (BUILD DISCIPLINE §0.1)
//   - reject poisoned gas suggestions <= 1e6 (M7.3 rehearsal runs 2-3)
//   - passwords go through stdin, never argv (submit.go precedent)
//
// The watcher trusts the realm's own LIQUIDATABLE verdict instead of
// re-deriving health factors: the bank prices through the oracle with the
// frozen-feed split, and a watcher that guessed differently could try to
// seize solvent collateral. If the dashboard says FROZEN, there is nothing
// to do - the realm refuses Liquidate anyway.
package watch

import (
	"context"
	"fmt"
	"regexp"
	"strconv"
	"strings"

	"github.com/Valorian0108/the_waag/bot/submit"
)

// Vault is one parsed row of the dashboard's "## Borrowers" table. The row
// shape is fixed by bank/v1 render.gno lines 118-122:
//
//	| <addr> | <gnot> GNOT | <wusd> WUSD | <hf> | <STATE> |
type Vault struct {
	Addr            string
	CollateralMicro int64 // ugnot
	DebtMicro       int64 // micro-WUSD
	HF              string
	State           string // OK | LIQUIDATABLE | FROZEN
}

// dashboardMarker is the first line of the bank's Render (bank/v1
// render.gno). A query answer without it is an error page, not a dashboard.
const dashboardMarker = "# The Waag - bank"

// frozenBanner is the exact banner render.gno writes while the feed is
// stale (verified in both the rehearsal and the live Onyx deploy receipt).
const frozenBanner = "*** FEED FROZEN ***"

// FetchDashboard runs `gnokey query vm/qrender` against the bank realm and
// returns the raw answer. Read-only: no key, no password, no fee.
func FetchDashboard(ctx context.Context, run submit.Runner, bin, remote, bankPath string) (string, error) {
	if run == nil {
		run = submit.ExecRunner
	}
	if bin == "" {
		bin = "gnokey"
	}
	out, err := run(ctx, "", bin, "query", "vm/qrender", "-data", bankPath+":", "-remote", remote)
	if err != nil {
		return "", fmt.Errorf("watch: qrender failed: %w (output: %s)", err, truncate(out))
	}
	if !strings.Contains(out, dashboardMarker) {
		return "", fmt.Errorf("watch: answer is not the bank dashboard: %s", truncate(out))
	}
	return out, nil
}

// FeedFrozen reports whether the dashboard shows the frozen banner.
func FeedFrozen(page string) bool {
	return strings.Contains(page, frozenBanner)
}

// rowRE matches one borrowers-table row. The address column is a bech32
// g1... string; the header separator (|---|) cannot match it.
var rowRE = regexp.MustCompile(`^\| (g1[a-z0-9]+) \| ([0-9.]+) GNOT \| ([0-9.]+) WUSD \| ([^|]+) \| ([A-Za-z]+) \|`)

// ParseBorrowers extracts every vault row from a dashboard page. Rows that
// do not match the known shape are skipped (the "(no open vaults)" line and
// the explanatory footer, for example).
func ParseBorrowers(page string) ([]Vault, error) {
	var out []Vault
	for _, line := range strings.Split(page, "\n") {
		m := rowRE.FindStringSubmatch(strings.TrimSpace(line))
		if m == nil {
			continue
		}
		coll, err := Micro(m[2])
		if err != nil {
			return nil, fmt.Errorf("watch: bad collateral %q in row %q: %w", m[2], line, err)
		}
		debt, err := Micro(m[3])
		if err != nil {
			return nil, fmt.Errorf("watch: bad debt %q in row %q: %w", m[3], line, err)
		}
		out = append(out, Vault{
			Addr:            m[1],
			CollateralMicro: coll,
			DebtMicro:       debt,
			HF:              strings.TrimSpace(m[4]),
			State:           m[5],
		})
	}
	return out, nil
}

// Micro converts the dashboard's fixed 6-decimal format ("990.000000",
// "30.000004") to the underlying int64 micro units (990000000, 30000004).
// The realm only ever renders int64 micros through formatGNOT/formatWUSD,
// so the fraction never exceeds 6 digits; anything longer is rejected
// instead of silently truncated.
func Micro(s string) (int64, error) {
	whole, frac, hasFrac := strings.Cut(s, ".")
	if whole == "" {
		return 0, fmt.Errorf("empty number %q", s)
	}
	w, err := strconv.ParseInt(whole, 10, 64)
	if err != nil {
		return 0, fmt.Errorf("bad whole part in %q: %w", s, err)
	}
	if w < 0 {
		return 0, fmt.Errorf("negative amount %q", s)
	}
	var f int64
	if hasFrac {
		if len(frac) > 6 {
			return 0, fmt.Errorf("more than 6 decimals in %q", s)
		}
		frac = frac + strings.Repeat("0", 6-len(frac))
		f, err = strconv.ParseInt(frac, 10, 64)
		if err != nil {
			return 0, fmt.Errorf("bad fraction in %q: %w", s, err)
		}
	}
	return w*1_000_000 + f, nil
}

// RepayFor returns the close-factor-max repayment for a vault: half the
// debt, floored (the realm's own 50% close factor accepts it; the rehearsal
// proved the exact-half amount live). Debts below 2 micro cannot be halved
// into a positive repayment; callers skip them.
func RepayFor(v Vault) int64 {
	return v.DebtMicro / 2
}

const maxPageLen = 1200

func truncate(s string) string {
	s = strings.TrimSpace(s)
	if len(s) > maxPageLen {
		return s[:maxPageLen] + "...(truncated)"
	}
	return s
}
