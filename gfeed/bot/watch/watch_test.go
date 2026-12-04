package watch

import (
	"context"
	"strings"
	"testing"

	"github.com/Valorian0108/the_waag/bot/submit"
)

// ---- fixtures: verbatim shapes from the live receipts ---------------------------
// (gfeed-runs/m7_bank_gnodev_rehearsal.log step 9/13 and m74_onyx_deploy.log)

const pageLiquidatable = `height: 0
data: # The Waag - bank (WUSD money market)

chain height: 352
collateral:   GNOT (real GNOT, held at g1f6pvfwccrpvrdegq2lyh459ny8daxfwj7lra7n)

## Feed

status: ANSWERING at $0.040000 per GNOT

## Borrowers

| g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d | 990.000000 GNOT | 30.000004 WUSD | 0.98 | LIQUIDATABLE |

health factor is collateral value x 75% / debt; below 1.00 anyone may liquidate.
`

const pageHealthy = `height: 0
data: # The Waag - bank (WUSD money market)

## Feed

status: ANSWERING at $0.040000 per GNOT

## Borrowers

| g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d | 577.500050 GNOT | 15.000015 WUSD | 1.06 | OK |
`

const pageFrozen = `height: 0
data: # The Waag - bank (WUSD money market)

## Feed

*** FEED FROZEN *** only 0 of 2 required sources fresh

## Borrowers

| g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d | 577.500050 GNOT | 15.000015 WUSD | n/a | FROZEN |
`

const pageEmpty = `height: 0
data: # The Waag - bank (WUSD money market)

## Borrowers

(no open vaults)
`

// ---- parse -----------------------------------------------------------------------

func TestParseBorrowersMixed(t *testing.T) {
	vaults, err := ParseBorrowers(pageLiquidatable)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if len(vaults) != 1 {
		t.Fatalf("got %d vaults, want 1", len(vaults))
	}
	v := vaults[0]
	if v.Addr != "g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d" {
		t.Errorf("addr = %q", v.Addr)
	}
	if v.CollateralMicro != 990_000_000 {
		t.Errorf("collateral = %d, want 990000000", v.CollateralMicro)
	}
	if v.DebtMicro != 30_000_004 {
		t.Errorf("debt = %d, want 30000004", v.DebtMicro)
	}
	if v.HF != "0.98" || v.State != "LIQUIDATABLE" {
		t.Errorf("hf/state = %q/%q, want 0.98/LIQUIDATABLE", v.HF, v.State)
	}
	if got := RepayFor(v); got != 15_000_002 {
		t.Errorf("repay = %d, want 15000002 (floor of half)", got)
	}
}

func TestParseSkipsNonRows(t *testing.T) {
	vaults, err := ParseBorrowers(pageEmpty)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if len(vaults) != 0 {
		t.Fatalf("got %d vaults from the empty page, want 0", len(vaults))
	}
}

func TestMicro(t *testing.T) {
	ok := map[string]int64{
		"990.000000": 990_000_000,
		"30.000004":  30_000_004,
		"0.000000":   0,
		"0":          0,
		"0.5":        500_000,
		"1234.56":    1_234_560_000,
	}
	for s, want := range ok {
		got, err := Micro(s)
		if err != nil || got != want {
			t.Errorf("Micro(%q) = %d, %v; want %d", s, got, err, want)
		}
	}
	bad := []string{"", "1.2345678", "-1.000000", "abc", "."}
	for _, s := range bad {
		if _, err := Micro(s); err == nil {
			t.Errorf("Micro(%q): expected an error, got none", s)
		}
	}
}

func TestFeedFrozen(t *testing.T) {
	if !FeedFrozen(pageFrozen) {
		t.Error("frozen page not detected")
	}
	if FeedFrozen(pageLiquidatable) {
		t.Error("healthy page reported frozen")
	}
}

// ---- gas + fee -------------------------------------------------------------------

func TestParseSuggestedGas(t *testing.T) {
	cases := []struct {
		in   string
		want int64
	}{
		{"OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 18517567\n", 18517567},
		{"OK! GAS USED: 6524295\nsuggested, with 5% margin: 6850510\n", 6850510},
		// The poisoning case from rehearsal runs 2-3: a failed simulate
		// suggests 0 and must be rejected.
		{"--= Error =--\nsuggested gas-wanted (gas used + 5%): 0\n", 0},
		{"OK! GAS USED: 100\n", 0},
		// Below the 1e6 guard.
		{"suggested gas-wanted (gas used + 5%): 999999\n", 0},
	}
	for _, c := range cases {
		if got := parseSuggestedGas(c.in); got != c.want {
			t.Errorf("parseSuggestedGas(%q) = %d, want %d", c.in, got, c.want)
		}
	}
}

func TestOnyxFee(t *testing.T) {
	// Master doc §12: fee = gw x 0.001 ugnot x 1.25, rounded up.
	// The M5-proven pair: gw 7856029 -> fee 9820ugnot (7856029*125/100000
	// = 9820.03 -> ceil 9821; the live receipt used floor 9820, both are
	// accepted by the chain - the formula here rounds UP to stay sufficient).
	if got := OnyxFee(7856029); got != "9821ugnot" {
		t.Errorf("OnyxFee(7856029) = %s, want 9821ugnot", got)
	}
	if got := OnyxFee(18517567); got != "23147ugnot" {
		t.Errorf("OnyxFee(18517567) = %s, want 23147ugnot", got)
	}
}

// ---- caller ------------------------------------------------------------------------

type recordedCall struct {
	stdin string
	args  []string
}

// fakeRunner serves canned answers keyed by the shape of the invocation and
// records everything for assertions.
type fakeRunner struct {
	calls      []recordedCall
	dashboards []string // qrender answers, popped in order; last one repeats
	simOut     string
	txOut      string
	failErr    error
}

func (f *fakeRunner) fn() submit.Runner {
	return func(ctx context.Context, stdin string, name string, args ...string) (string, error) {
		f.calls = append(f.calls, recordedCall{stdin: stdin, args: args})
		if f.failErr != nil {
			return "", f.failErr
		}
		joined := strings.Join(args, " ")
		switch {
		case strings.Contains(joined, "vm/qrender"):
			if len(f.dashboards) > 1 {
				out := f.dashboards[0]
				f.dashboards = f.dashboards[1:]
				return out, nil
			}
			return f.dashboards[0], nil
		case strings.Contains(joined, "-simulate"):
			return f.simOut, nil
		default:
			return f.txOut, nil
		}
	}
}

func (f *fakeRunner) broadcasts() int {
	n := 0
	for _, c := range f.calls {
		j := strings.Join(c.args, " ")
		if strings.Contains(j, "maketx") && !strings.Contains(j, "-simulate") {
			n++
		}
	}
	return n
}

func testCaller(run submit.Runner) *Caller {
	return &Caller{
		Bin:      "gnokey",
		PkgPath:  "gno.land/r/ns/waag/bank/v1",
		Key:      "alice",
		Password: "dev-only-testnet",
		ChainID:  "dev",
		Remote:   "http://127.0.0.1:26657",
		Run:      run,
	}
}

func TestCallerSimulateBuildsArgs(t *testing.T) {
	f := &fakeRunner{simOut: "OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 18517567\n"}
	c := testCaller(f.fn())
	gas, _, err := c.Simulate(context.Background(), SimGasBudget, "3000000ugnot", "Liquidate", "g1bob", "15000002")
	if err != nil {
		t.Fatalf("simulate: %v", err)
	}
	if gas != 18517567 {
		t.Errorf("gas = %d, want 18517567", gas)
	}
	args := f.calls[0].args
	joined := strings.Join(args, " ")
	for _, want := range []string{"maketx call", "-pkgpath gno.land/r/ns/waag/bank/v1", "-func Liquidate",
		"-args g1bob", "-args 15000002", "-simulate only", "-insecure-password-stdin alice",
		"-gas-wanted 40000000", "-gas-fee 3000000ugnot"} {
		if !strings.Contains(joined, want) {
			t.Errorf("simulate args missing %q: %s", want, joined)
		}
	}
	// POSITION is load-bearing (the M7.5 rehearsal bug): -simulate is a
	// `maketx call` subcommand flag; gnokey rejects it as a top-level flag.
	// Assert the exact shape: maketx call ... -simulate only ... key last.
	if args[0] != "maketx" || args[1] != "call" {
		t.Fatalf("args must start with `maketx call`, got %q %q", args[0], args[1])
	}
	callIdx, simIdx, keyIdx := -1, -1, -1
	for i, a := range args {
		switch a {
		case "call":
			if callIdx < 0 {
				callIdx = i
			}
		case "-simulate":
			simIdx = i
		case "-insecure-password-stdin":
			keyIdx = i
		}
	}
	if !(callIdx >= 0 && simIdx > callIdx && keyIdx > simIdx) {
		t.Errorf("bad flag order: call@%d -simulate@%d key@%d (want call < -simulate < key); args: %s",
			callIdx, simIdx, keyIdx, joined)
	}
	if f.calls[0].stdin != "dev-only-testnet" {
		t.Errorf("password must arrive via stdin, got %q", f.calls[0].stdin)
	}
}

func TestCallerSimulateRejectsOnchainError(t *testing.T) {
	f := &fakeRunner{simOut: "OK! GAS USED: 0\n--= Error =--\nData: bank: borrowing refused while the price feed is frozen\n"}
	c := testCaller(f.fn())
	if _, _, err := c.Simulate(context.Background(), SimGasBudget, "3000000ugnot", "Liquidate", "g1bob", "1"); err == nil {
		t.Fatal("expected an error for an on-chain simulate rejection, got none")
	}
}

func TestBroadcastRefusesBadGasAndNoOK(t *testing.T) {
	f := &fakeRunner{txOut: "some output without the success marker"}
	c := testCaller(f.fn())
	if _, _, err := c.Broadcast(context.Background(), 0, "3000000ugnot", "Liquidate", "g1bob", "1"); err == nil {
		t.Error("expected refusal for gas-wanted 0")
	}
	if _, _, err := c.Broadcast(context.Background(), 100, "", "Liquidate", "g1bob", "1"); err == nil {
		t.Error("expected refusal for empty gas-fee")
	}
	if _, _, err := c.Broadcast(context.Background(), 100, "3000000ugnot", "Liquidate", "g1bob", "1"); err == nil {
		t.Error("expected failure when the output has no OK! (§13)")
	}
}

// ---- RunOnce ------------------------------------------------------------------------

func testConfig(run submit.Runner) Config {
	return Config{
		Bank:             "gno.land/r/ns/waag/bank/v1",
		Remote:           "http://127.0.0.1:26657",
		Signer:           testCaller(run),
		GasWantedDefault: 25_000_000,
	}
}

func TestRunOnceLiquidatesEndToEnd(t *testing.T) {
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable, pageHealthy},
		simOut:     "OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 18517567\n",
		txOut:      "OK! HEIGHT:     33 \nTX HASH: abc123",
	}
	res, err := RunOnce(context.Background(), testConfig(f.fn()))
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	if res.Frozen {
		t.Fatal("page is answering, must not report frozen")
	}
	if len(res.Actions) != 1 {
		t.Fatalf("got %d actions, want 1", len(res.Actions))
	}
	a := res.Actions[0]
	if a.Err != nil {
		t.Fatalf("action failed: %v", a.Err)
	}
	if a.RepayMicro != 15_000_002 || a.GasWanted != 18517567 || a.GasFee != localFeeDefault {
		t.Errorf("action = %+v", a)
	}
	if !strings.Contains(a.Height, "HEIGHT:     33") {
		t.Errorf("height = %q", a.Height)
	}
	if !a.Verified {
		t.Error("vault still liquidatable after the confirmed broadcast; Verified must be true")
	}
	if f.broadcasts() != 1 {
		t.Errorf("got %d broadcasts, want exactly 1", f.broadcasts())
	}
}

func TestRunOnceFaucetTopUp(t *testing.T) {
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable, pageHealthy},
		simOut:     "OK! GAS USED: 5995666\nsuggested gas-wanted (gas used + 5%): 6295449\n",
		txOut:      "OK! HEIGHT:     31 \n",
	}
	cfg := testConfig(f.fn())
	cfg.FaucetMicro = 40_000_000
	res, err := RunOnce(context.Background(), cfg)
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	if !strings.Contains(res.FaucetTx, "HEIGHT:     31") {
		t.Errorf("faucet height = %q", res.FaucetTx)
	}
	// Two broadcasts: the faucet and the liquidation.
	if f.broadcasts() != 2 {
		t.Errorf("got %d broadcasts, want 2 (faucet + liquidate)", f.broadcasts())
	}
	// The faucet call must carry the requested amount.
	foundFaucet := false
	for _, c := range f.calls {
		j := strings.Join(c.args, " ")
		if strings.Contains(j, "-func Faucet") && strings.Contains(j, "-args 40000000") {
			foundFaucet = true
		}
	}
	if !foundFaucet {
		t.Error("no Faucet call with -args 40000000 found")
	}
}

func TestRunOnceFrozenDoesNothing(t *testing.T) {
	f := &fakeRunner{dashboards: []string{pageFrozen}}
	res, err := RunOnce(context.Background(), testConfig(f.fn()))
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	if !res.Frozen {
		t.Error("frozen page must set Frozen")
	}
	if len(f.calls) != 1 {
		t.Errorf("got %d calls on a frozen feed, want exactly 1 (the read)", len(f.calls))
	}
	if f.broadcasts() != 0 {
		t.Error("nothing may be broadcast while frozen")
	}
}

func TestRunOnceDryRunNeverBroadcasts(t *testing.T) {
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable},
		simOut:     "OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 18517567\n",
		txOut:      "OK! HEIGHT: 33",
	}
	cfg := testConfig(f.fn())
	cfg.DryRun = true
	res, err := RunOnce(context.Background(), cfg)
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	if f.broadcasts() != 0 {
		t.Error("dry run broadcast a tx")
	}
	if len(res.Actions) != 1 || !res.Actions[0].Dry || res.Actions[0].SimGas != 18517567 {
		t.Errorf("dry action = %+v", res.Actions)
	}
}

func TestRunOnceStillLiquidatableAfterTx(t *testing.T) {
	// The realm confirms the tx but the vault remains liquidatable (debt
	// grew past the half-repay between passes): the action must report the
	// problem so the next pass retries, and Verified must stay false.
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable, pageLiquidatable},
		simOut:     "OK! GAS USED: 1\nsuggested gas-wanted (gas used + 5%): 18517567\n",
		txOut:      "OK! HEIGHT: 33",
	}
	res, err := RunOnce(context.Background(), testConfig(f.fn()))
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	a := res.Actions[0]
	if a.Verified {
		t.Error("Verified must be false when the row is still LIQUIDATABLE")
	}
	if a.Err == nil {
		t.Error("expected an error explaining the retry")
	}
}

func TestRunOncePoisonedGasFallsBack(t *testing.T) {
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable, pageHealthy},
		simOut:     "OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 0\n",
		txOut:      "OK! HEIGHT: 33",
	}
	cfg := testConfig(f.fn())
	res, err := RunOnce(context.Background(), cfg)
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	a := res.Actions[0]
	if a.Err != nil {
		t.Fatalf("action failed: %v", a.Err)
	}
	if a.GasWanted != cfg.GasWantedDefault {
		t.Errorf("gas-wanted = %d, want the default %d after the poisoned suggestion", a.GasWanted, cfg.GasWantedDefault)
	}
}

func TestRunOnceOnyxAutoFee(t *testing.T) {
	f := &fakeRunner{
		dashboards: []string{pageLiquidatable, pageHealthy},
		simOut:     "OK! GAS USED:   17635778\nsuggested gas-wanted (gas used + 5%): 18517567\n",
		txOut:      "OK! HEIGHT: 1550100",
	}
	cfg := testConfig(f.fn())
	cfg.Onyx = true
	res, err := RunOnce(context.Background(), cfg)
	if err != nil {
		t.Fatalf("RunOnce: %v", err)
	}
	a := res.Actions[0]
	// 18517567 x 125 / 100000 rounded up = 23147.
	if a.GasFee != "23147ugnot" {
		t.Errorf("onyx auto fee = %q, want 23147ugnot", a.GasFee)
	}
}
