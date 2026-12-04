package poll

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/Valorian0108/the_waag/bot/fetch"
	"github.com/Valorian0108/the_waag/bot/submit"
)

func testJobs() []Job {
	return []Job{
		{Src: fetch.GNOTSources[0], Key: "feeder-kucoin"},
		{Src: fetch.GNOTSources[1], Key: "feeder-kraken"},
		{Src: fetch.GNOTSources[2], Key: "feeder-coingecko"},
	}
}

// fakeSubmitter records calls and fails on demand.
type fakeSubmitter struct {
	failFor map[string]error
	calls   []string
	height  string
	prices  map[string]int64 // optional: records the price each source submitted
}

func (f *fakeSubmitter) Submit(ctx context.Context, source string, priceMicro int64) (submit.Output, error) {
	f.calls = append(f.calls, source)
	if f.prices != nil {
		f.prices[source] = priceMicro
	}
	if err, ok := f.failFor[source]; ok {
		return submit.Output{}, err
	}
	return submit.Output{HeightLine: f.height + ":" + source}, nil
}

func fixedFetcher(prices map[string]int64, failFor map[string]error) FetchFunc {
	return func(ctx context.Context, src fetch.Source) (int64, error) {
		if err, ok := failFor[src.Name]; ok {
			return 0, err
		}
		return prices[src.Name], nil
	}
}

func TestRunCycleAllHealthy(t *testing.T) {
	prices := map[string]int64{"kucoin": 49140, "kraken": 49120, "coingecko": 49067}
	sub := &fakeSubmitter{height: "HEIGHT:99"}
	res := RunCycle(context.Background(), testJobs(), fixedFetcher(prices, nil), sub)

	if got := res.Healthy(); got != 3 {
		t.Errorf("Healthy = %d, want 3", got)
	}
	for i, r := range res {
		if r.Price != prices[r.Source] {
			t.Errorf("results[%d] %s: price %d, want %d", i, r.Source, r.Price, prices[r.Source])
		}
		if r.HeightLine != "HEIGHT:99:"+r.Source {
			t.Errorf("%s: HeightLine = %q", r.Source, r.HeightLine)
		}
	}
	if len(sub.calls) != 3 {
		t.Errorf("submit calls = %v, want all three", sub.calls)
	}
}

// The core isolation property: a dead fetcher must not stop the others.
func TestRunCycleFetchFailureIsolated(t *testing.T) {
	prices := map[string]int64{"kucoin": 49140, "kraken": 49120, "coingecko": 49067}
	failFor := map[string]error{"kucoin": errors.New("kucoin: HTTP 429")}
	sub := &fakeSubmitter{height: "HEIGHT:100"}
	res := RunCycle(context.Background(), testJobs(), fixedFetcher(prices, failFor), sub)

	if got := res.Healthy(); got != 2 {
		t.Errorf("Healthy = %d, want 2 (quorum still holds)", got)
	}
	if res[0].FetchErr == nil || !strings.Contains(res[0].FetchErr.Error(), "429") {
		t.Errorf("kucoin FetchErr = %v, want the 429 error", res[0].FetchErr)
	}
	if res[0].SubmitErr != nil {
		t.Errorf("kucoin should not have a submit error (it was never submitted): %v", res[0].SubmitErr)
	}
	// kucoin must NOT appear in the submit calls; the other two must.
	for _, c := range sub.calls {
		if c == "kucoin" {
			t.Error("kucoin was submitted despite a fetch failure")
		}
	}
	if len(sub.calls) != 2 {
		t.Errorf("submit calls = %v, want kraken+coingecko only", sub.calls)
	}
}

// A chain-side failure for one source must not stop the others either.
func TestRunCycleSubmitFailureIsolated(t *testing.T) {
	prices := map[string]int64{"kucoin": 49140, "kraken": 49120, "coingecko": 49067}
	sub := &fakeSubmitter{
		failFor: map[string]error{"kraken": errors.New("kraken: broadcast NOT confirmed")},
		height:  "HEIGHT:101",
	}
	res := RunCycle(context.Background(), testJobs(), fixedFetcher(prices, nil), sub)

	if got := res.Healthy(); got != 2 {
		t.Errorf("Healthy = %d, want 2", got)
	}
	if res[1].SubmitErr == nil {
		t.Error("kraken SubmitErr should be recorded")
	}
	if len(sub.calls) != 3 {
		t.Errorf("all three should have been ATTEMPTED: %v", sub.calls)
	}
}

// Both failure kinds at once: only the fully-healthy source survives, and
// every result still names its source (loggable).
func TestRunCycleMixedFailures(t *testing.T) {
	prices := map[string]int64{"kucoin": 49140, "kraken": 49120, "coingecko": 49067}
	failFor := map[string]error{"kucoin": errors.New("timeout")}
	sub := &fakeSubmitter{failFor: map[string]error{"kraken": errors.New("no OK!")}, height: "HEIGHT:102"}
	res := RunCycle(context.Background(), testJobs(), fixedFetcher(prices, failFor), sub)

	if got := res.Healthy(); got != 1 {
		t.Errorf("Healthy = %d, want 1", got)
	}
	if res[2].Source != "coingecko" || res[2].FetchErr != nil || res[2].SubmitErr != nil {
		t.Errorf("coingecko should be the healthy one: %+v", res[2])
	}
}

// Results must preserve job ORDER (kucoin, kraken, coingecko) regardless of
// fetch completion order, so logs line up cycle after cycle.
func TestRunCyclePreservesJobOrder(t *testing.T) {
	prices := map[string]int64{"kucoin": 1, "kraken": 2, "coingecko": 3}
	sub := &fakeSubmitter{height: "H"}
	res := RunCycle(context.Background(), testJobs(), fixedFetcher(prices, nil), sub)
	for i, want := range []string{"kucoin", "kraken", "coingecko"} {
		if res[i].Source != want {
			t.Errorf("results[%d].Source = %q, want %q", i, res[i].Source, want)
		}
	}
}

// ---- demo-mode poison (M4 exit criterion 3) ----

func TestPoisonCorruptsOnlyTarget(t *testing.T) {
	prices := map[string]int64{"kucoin": 46900, "kraken": 46750, "coingecko": 46497}
	pf := Poison(fixedFetcher(prices, nil), "kucoin", 2)
	want := map[string]int64{"kucoin": 93800, "kraken": 46750, "coingecko": 46497}
	for _, src := range fetch.GNOTSources {
		got, err := pf(context.Background(), src)
		if err != nil {
			t.Fatalf("%s: %v", src.Name, err)
		}
		if got != want[src.Name] {
			t.Errorf("%s: got %d, want %d", src.Name, got, want[src.Name])
		}
	}
}

func TestPoisonPassesFetchErrorsThrough(t *testing.T) {
	boom := errors.New("kucoin: HTTP 502")
	pf := Poison(fixedFetcher(nil, map[string]error{"kucoin": boom}), "kucoin", 2)
	if _, err := pf(context.Background(), fetch.GNOTSources[0]); !errors.Is(err, boom) {
		t.Errorf("want the fetch error passed through unmodified, got %v", err)
	}
}

// A corrupted price past MaxPriceMicro would PANIC on-chain (invalid price)
// and burn the tx through revive - leaving no rejection evidence. The demo
// needs a corrupted-but-VALID price, so Poison refuses locally.
func TestPoisonRefusesCorruptingPastMaxPrice(t *testing.T) {
	prices := map[string]int64{"kucoin": fetch.MaxPriceMicro}
	pf := Poison(fixedFetcher(prices, nil), "kucoin", 2)
	if _, err := pf(context.Background(), fetch.GNOTSources[0]); err == nil {
		t.Fatal("want a local refusal when the corrupted price exceeds MaxPriceMicro")
	}
}

// End-to-end through RunCycle: the corrupted number is what actually
// reaches the submitter (and thus the signature), while the other sources
// stay honest and fully healthy.
func TestPoisonThroughRunCycle(t *testing.T) {
	prices := map[string]int64{"kucoin": 46900, "kraken": 46750, "coingecko": 46497}
	sub := &fakeSubmitter{height: "HEIGHT:200", prices: make(map[string]int64)}
	res := RunCycle(context.Background(), testJobs(), Poison(fixedFetcher(prices, nil), "kucoin", 2), sub)

	if got := res.Healthy(); got != 3 {
		t.Errorf("Healthy = %d, want 3 (poisoned submission is a SUCCESS at the tx level - the chain accepts the tx and the guard refuses the price, recording evidence)", got)
	}
	if sub.prices["kucoin"] != 93800 {
		t.Errorf("kucoin submitted %d, want the corrupted 93800", sub.prices["kucoin"])
	}
	if sub.prices["kraken"] != 46750 || sub.prices["coingecko"] != 46497 {
		t.Errorf("other sources must stay honest: kraken=%d coingecko=%d", sub.prices["kraken"], sub.prices["coingecko"])
	}
}
