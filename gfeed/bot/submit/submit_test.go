package submit

import (
	"context"
	"errors"
	"strings"
	"testing"
)

// baseCfg mirrors the rehearsal-proven gnodev config (m3_rehearse_crash.sh
// lines 11-14) so the tests pin the EXACT invocation shape.
func baseCfg() *Gnokey {
	return &Gnokey{
		PkgPath:   "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0",
		GasWanted: "30000000",
		GasFee:    "3000000ugnot",
		ChainID:   "dev",
		Remote:    "http://127.0.0.1:26657",
		Password:  "dev-only-testnet",
		KeyFor: map[string]string{
			"kucoin":    "feeder-kucoin",
			"kraken":    "feeder-kraken",
			"coingecko": "feeder-coingecko",
		},
	}
}

type capture struct {
	stdin string
	name  string
	args  []string
}

func TestSubmitArgsMatchProvenInvocation(t *testing.T) {
	g := baseCfg()
	var cap1 capture
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		cap1 = capture{stdin: stdin, name: name, args: args}
		return "OK!\nHEIGHT:42\nDATA:...", nil
	}

	out, err := g.Submit(context.Background(), "kucoin", 48900)
	if err != nil {
		t.Fatalf("Submit: %v", err)
	}
	if cap1.name != "gnokey" {
		t.Errorf("bin = %q, want gnokey", cap1.name)
	}
	// The password must arrive via stdin ONLY - never in argv (ps-safe).
	if cap1.stdin != "dev-only-testnet" {
		t.Errorf("stdin = %q, want the password", cap1.stdin)
	}
	for _, a := range cap1.args {
		if a == "dev-only-testnet" {
			t.Error("password leaked into argv")
		}
	}
	want := []string{
		"maketx", "call",
		"-pkgpath", "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0",
		"-func", "SubmitPrice",
		"-args", "kucoin",
		"-args", "GNOT",
		"-args", "48900",
		"-gas-wanted", "30000000",
		"-gas-fee", "3000000ugnot",
		"-chainid", "dev",
		"-remote", "http://127.0.0.1:26657",
		"-insecure-password-stdin", "feeder-kucoin",
	}
	if len(cap1.args) != len(want) {
		t.Fatalf("args len %d, want %d: %v", len(cap1.args), len(want), cap1.args)
	}
	for i := range want {
		if cap1.args[i] != want[i] {
			t.Errorf("args[%d] = %q, want %q", i, cap1.args[i], want[i])
		}
	}
	if out.HeightLine != "HEIGHT:42" {
		t.Errorf("HeightLine = %q, want HEIGHT:42", out.HeightLine)
	}
}

// §13 trap: gnokey can exit 0 WITHOUT broadcasting. Only "OK!" counts.
func TestSubmitExitCodeZeroWithoutOKIsFailure(t *testing.T) {
	g := baseCfg()
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		return "some warning noise, no confirmation", nil
	}
	if _, err := g.Submit(context.Background(), "kraken", 49050); err == nil {
		t.Fatal("want an error when OK! is missing, got none")
	} else if !strings.Contains(err.Error(), "NOT confirmed") {
		t.Errorf("error should say NOT confirmed: %v", err)
	}
}

func TestSubmitRunnerErrorWraps(t *testing.T) {
	g := baseCfg()
	boom := errors.New("exec: gnokey not found")
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		return "", boom
	}
	_, err := g.Submit(context.Background(), "coingecko", 49067)
	if !errors.Is(err, boom) {
		t.Errorf("want wrapped runner error, got %v", err)
	}
}

func TestSubmitPicksRightKeyPerSource(t *testing.T) {
	for source, key := range map[string]string{
		"kucoin": "feeder-kucoin", "kraken": "feeder-kraken", "coingecko": "feeder-coingecko",
	} {
		g := baseCfg()
		var gotArgs []string
		g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
			gotArgs = args
			return "OK!", nil
		}
		if _, err := g.Submit(context.Background(), source, 49000); err != nil {
			t.Fatalf("%s: %v", source, err)
		}
		if gotArgs[len(gotArgs)-1] != key {
			t.Errorf("%s signed with %q, want %q", source, gotArgs[len(gotArgs)-1], key)
		}
	}
}

func TestSubmitUnknownSourceRejected(t *testing.T) {
	g := baseCfg()
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		t.Error("runner must not be called for an unmapped source")
		return "", nil
	}
	if _, err := g.Submit(context.Background(), "binance", 49000); err == nil {
		t.Fatal("want an error for a source with no key")
	}
}

func TestSubmitRejectsNonPositivePrice(t *testing.T) {
	g := baseCfg()
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		t.Error("runner must not be called for a bad price")
		return "", nil
	}
	for _, bad := range []int64{0, -1, -49000} {
		if _, err := g.Submit(context.Background(), "kucoin", bad); err == nil {
			t.Errorf("price %d: want an error", bad)
		}
	}
}

func TestSubmitSimulateOnlyAddsFlagAndAcceptsSuggestedGas(t *testing.T) {
	g := baseCfg()
	g.Simulate = "only"
	var gotArgs []string
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		gotArgs = args
		// real gnokey simulate output shape (deploy.sh greps the same line)
		return "suggested gas-wanted: 5000000", nil
	}
	if _, err := g.Submit(context.Background(), "kucoin", 49000); err != nil {
		t.Fatalf("simulate-only should accept suggested-gas output: %v", err)
	}
	joined := strings.Join(gotArgs, " ")
	if !strings.Contains(joined, "-simulate only") {
		t.Errorf("missing -simulate only in args: %s", joined)
	}
}

func TestSubmitSimulateOnlyRejectsSimulateError(t *testing.T) {
	g := baseCfg()
	g.Simulate = "only"
	g.Runner = func(ctx context.Context, stdin, name string, args ...string) (string, error) {
		return "error: insufficient funds", nil
	}
	if _, err := g.Submit(context.Background(), "kucoin", 49000); err == nil {
		t.Fatal("want an error when the simulate reports an error")
	}
}

func TestValidate(t *testing.T) {
	if err := baseCfg().Validate(); err != nil {
		t.Fatalf("base config should validate: %v", err)
	}
	broken := map[string]func(*Gnokey){
		"no pkgpath":      func(g *Gnokey) { g.PkgPath = "" },
		"no chainid":      func(g *Gnokey) { g.ChainID = "" },
		"no remote":       func(g *Gnokey) { g.Remote = "" },
		"zero gas-wanted": func(g *Gnokey) { g.GasWanted = "0" },
		"empty gas-want":  func(g *Gnokey) { g.GasWanted = "" },
		"zero gas-fee":    func(g *Gnokey) { g.GasFee = "0ugnot" },
		"no password":     func(g *Gnokey) { g.Password = "" },
		"no keys":         func(g *Gnokey) { g.KeyFor = nil },
		"bad simulate":    func(g *Gnokey) { g.Simulate = "maybe" },
	}
	for name, mutate := range broken {
		g := baseCfg()
		mutate(g)
		if err := g.Validate(); err == nil {
			t.Errorf("%s: want a validation error", name)
		}
	}
}

func TestValidateOnyxFee(t *testing.T) {
	// Onyx charges the fee cap in full (measured 2026-11-27): running there
	// with the local 3-GNOT default would burn a feeder dry in ~7 cycles, so
	// the guard must fire unless a human explicitly set -gas-fee.
	const onyxRemote = "https://rpc.onyx.testnets.gno.land:443"
	cases := map[string]struct {
		chainID  string
		remote   string
		explicit bool
		wantErr  bool
	}{
		"local remote, default fee":  {"dev", "http://127.0.0.1:26657", false, false},
		"onyx remote, default fee":   {"onyx-1", onyxRemote, false, true},
		"onyx remote, explicit fee":  {"onyx-1", onyxRemote, true, false},
		"onyx chainid, local remote": {"onyx-1", "http://127.0.0.1:26657", false, true},
		"local chainid, explicit":    {"dev", "http://127.0.0.1:26657", true, false},
	}
	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			err := ValidateOnyxFee(tc.chainID, tc.remote, tc.explicit)
			if tc.wantErr && err == nil {
				t.Fatal("expected error, got nil")
			}
			if !tc.wantErr && err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
		})
	}
}
