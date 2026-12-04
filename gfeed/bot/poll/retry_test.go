package poll

import (
	"context"
	"errors"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Valorian0108/the_waag/bot/fetch"
)

// flakyFetcher fails its first `failFirst` calls for any source, then
// succeeds. It counts calls so tests can assert exactly how many attempts
// were spent - the point of the §7 retry policy is a bounded extra attempt,
// not an unbounded loop.
type flakyFetcher struct {
	failFirst int32
	price     int64
	calls     int32
}

func (f *flakyFetcher) fn() FetchFunc {
	return func(_ context.Context, src fetch.Source) (int64, error) {
		n := atomic.AddInt32(&f.calls, 1)
		if n <= f.failFirst {
			// Shaped like the real error so the wrapping is realistic:
			// fetch.FetchPrice already prefixes the source name.
			return 0, errors.New(src.Name + ": request failed: context deadline exceeded")
		}
		return f.price, nil
	}
}

func (f *flakyFetcher) spent() int32 { return atomic.LoadInt32(&f.calls) }

// The policy's whole purpose: a one-off lost request must not cost the cycle
// its quorum. Before this existed, RunCycle made exactly one attempt and a
// single blip dropped a source for a full minute.
func TestRetryRecoversOnSecondAttempt(t *testing.T) {
	f := &flakyFetcher{failFirst: 1, price: 49140}
	wrapped := Retry(f.fn(), 1, time.Millisecond)

	got, err := wrapped(context.Background(), fetch.GNOTSources[0])
	if err != nil {
		t.Fatalf("Retry should have recovered on attempt 2, got err: %v", err)
	}
	if got != 49140 {
		t.Errorf("price = %d, want 49140", got)
	}
	if n := f.spent(); n != 2 {
		t.Errorf("attempts spent = %d, want exactly 2 (1 failure + 1 success)", n)
	}
}

// When every attempt fails, the source must still be reported as failed -
// a retry must never turn into a silent success or a hang.
func TestRetryExhaustsAndAnnotates(t *testing.T) {
	f := &flakyFetcher{failFirst: 99, price: 49140}
	wrapped := Retry(f.fn(), 1, time.Millisecond)

	_, err := wrapped(context.Background(), fetch.GNOTSources[0])
	if err == nil {
		t.Fatal("expected an error after exhausting attempts")
	}
	if n := f.spent(); n != 2 {
		t.Errorf("attempts spent = %d, want 2 (retries=1 means 2 attempts, never more)", n)
	}
	// The annotation is what lets an operator tell "one blip" from "still
	// broken after the retry" without re-reading the code.
	if !strings.Contains(err.Error(), "after 2 attempts") {
		t.Errorf("error should record the attempt count, got: %v", err)
	}
	if !strings.HasPrefix(err.Error(), "kucoin: ") {
		t.Errorf("source name must stay at the front of the error (log parsers and humans rely on it), got: %v", err)
	}
}

// retries=0 must be a true pass-through: no wrapper text, one attempt. The
// -retries flag exposes this, so it has to behave like "no retry at all".
func TestRetryZeroIsPassThrough(t *testing.T) {
	f := &flakyFetcher{failFirst: 99, price: 49140}
	wrapped := Retry(f.fn(), 0, time.Millisecond)

	_, err := wrapped(context.Background(), fetch.GNOTSources[0])
	if n := f.spent(); n != 1 {
		t.Errorf("attempts spent = %d, want 1 (retries=0)", n)
	}
	if err == nil {
		t.Fatal("expected the inner error")
	}
	if strings.Contains(err.Error(), "after") {
		t.Errorf("retries=0 must not annotate, got: %v", err)
	}
}

// A dead cycle context must stop the retrying immediately. Otherwise a
// cancelled cycle would still sleep through the backoff and burn attempts
// that cannot possibly succeed.
func TestRetryStopsOnCancelledContext(t *testing.T) {
	f := &flakyFetcher{failFirst: 99, price: 49140}
	wrapped := Retry(f.fn(), 3, 5*time.Second) // long backoff: must never be slept

	ctx, cancel := context.WithCancel(context.Background())
	cancel()

	start := time.Now()
	_, err := wrapped(ctx, fetch.GNOTSources[0])
	elapsed := time.Since(start)

	if err == nil {
		t.Fatal("expected an error")
	}
	if n := f.spent(); n != 1 {
		t.Errorf("attempts spent = %d, want 1 (a cancelled context must not trigger further attempts)", n)
	}
	if elapsed > time.Second {
		t.Errorf("took %v; a cancelled context must return at once, not sleep through the %v backoff", elapsed, 5*time.Second)
	}
}

// Ordering contract: Poison must wrap Retry, not the other way round. If the
// order were reversed, demo-mode would corrupt the FIRST attempt's value and
// then "retry" a price that was never fetched - the demonstration would stop
// proving anything. This pins the composition that cmd/feeder builds.
func TestPoisonWrapsRetryNotInside(t *testing.T) {
	f := &flakyFetcher{failFirst: 1, price: 49140}
	// Same order as cmd/feeder: Retry first, then Poison around it.
	fn := Poison(Retry(f.fn(), 1, time.Millisecond), "kucoin", 2)

	got, err := fn(context.Background(), fetch.GNOTSources[0])
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if want := int64(49140 * 2); got != want {
		t.Errorf("poisoned price = %d, want %d (the factor must apply to the price the SUCCESSFUL attempt returned)", got, want)
	}
	if n := f.spent(); n != 2 {
		t.Errorf("attempts spent = %d, want 2", n)
	}

	// Non-poisoned sources must pass through untouched even with Retry in
	// the chain, or demo-mode would corrupt the honest comparison set.
	f2 := &flakyFetcher{failFirst: 0, price: 49120}
	fn2 := Poison(Retry(f2.fn(), 1, time.Millisecond), "kucoin", 2)
	got2, err := fn2(context.Background(), fetch.GNOTSources[1]) // kraken
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if got2 != 49120 {
		t.Errorf("kraken price = %d, want 49120 untouched", got2)
	}
}

// End-to-end through RunCycle: with the retry in place, two sources that
// each blip once still produce a healthy 3-of-3 cycle. Without it they would
// leave only one healthy source and the cycle would be BELOW-QUORUM.
func TestRunCycleWithRetryKeepsQuorum(t *testing.T) {
	prices := map[string]int64{"kucoin": 49140, "kraken": 49120, "coingecko": 49067}

	// Deterministic: kucoin and kraken each fail their FIRST attempt only.
	// The map is safe without a mutex because RunCycle's fetch fan-out calls
	// each source exactly once per attempt, and the retry re-calls the same
	// source serially within its own goroutine.
	seen := map[string]int{}
	blipOnce := func(_ context.Context, src fetch.Source) (int64, error) {
		seen[src.Name]++
		if seen[src.Name] == 1 && (src.Name == "kucoin" || src.Name == "kraken") {
			return 0, errors.New(src.Name + ": request failed: context deadline exceeded")
		}
		return prices[src.Name], nil
	}

	fn := Retry(blipOnce, 1, time.Millisecond)
	sub := &fakeSubmitter{height: "HEIGHT", prices: map[string]int64{}}
	res := RunCycle(context.Background(), testJobs(), fn, sub)

	if got := res.Healthy(); got != 3 {
		t.Errorf("healthy = %d, want 3 (the retry should have absorbed both blips)", got)
	}
	for _, r := range res {
		if r.FetchErr != nil {
			t.Errorf("%s: unexpected FetchErr: %v", r.Source, r.FetchErr)
		}
		if r.SubmitErr != nil {
			t.Errorf("%s: unexpected SubmitErr: %v", r.Source, r.SubmitErr)
		}
	}
	for s, p := range prices {
		if sub.prices[s] != p {
			t.Errorf("%s submitted %d, want %d", s, sub.prices[s], p)
		}
	}
}
