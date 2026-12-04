// Package poll runs one feed cycle: fetch every source concurrently, then
// submit each successful fetch with that source's own feeder key (O2).
package poll

import (
	"context"
	"fmt"
	"sync"
	"time"

	"github.com/Valorian0108/the_waag/bot/fetch"
	"github.com/Valorian0108/the_waag/bot/submit"
)

// Job binds one price source to the key allowed to sign for it.
type Job struct {
	Src fetch.Source
	Key string // gnokey key name; the on-chain allowlist (O2) is the real gate
}

// Result is one source's outcome for one cycle. Exactly one of FetchErr /
// SubmitErr can be non-nil; both nil means fully healthy.
type Result struct {
	Source     string
	Price      int64
	FetchErr   error
	SubmitErr  error
	HeightLine string
	FetchTook  time.Duration
	SubmitTook time.Duration
}

// FetchFunc fetches one source's price (production: fetch.FetchPrice).
type FetchFunc func(ctx context.Context, src fetch.Source) (int64, error)

// Results is a cycle outcome; Healthy counts fully-OK sources.
type Results []Result

func (rs Results) Healthy() int {
	n := 0
	for _, r := range rs {
		if r.FetchErr == nil && r.SubmitErr == nil {
			n++
		}
	}
	return n
}

// RunCycle executes one full cycle.
//
// Isolation guarantee (M4 exit criterion "killing one source degrades
// gracefully"): a fetch failure or a submit failure is recorded in THAT
// source's Result and can never prevent the other sources from being
// fetched and submitted. This is the bot-side twin of the on-chain quorum
// logic proven in the M3 crash-source rehearsal.
//
// Fetches run concurrently (they are independent HTTP calls with their own
// timeouts). Submissions run sequentially: three ~1s calls fit easily in a
// 60s cycle, sequence numbers can never collide, and logs stay
// deterministic.
func RunCycle(ctx context.Context, jobs []Job, fetchFn FetchFunc, sub submit.Submitter) Results {
	results := make(Results, len(jobs))

	var wg sync.WaitGroup
	for i := range jobs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			start := time.Now()
			price, err := fetchFn(ctx, jobs[i].Src)
			results[i] = Result{
				Source:    jobs[i].Src.Name,
				Price:     price,
				FetchErr:  err,
				FetchTook: time.Since(start),
			}
		}(i)
	}
	wg.Wait()

	for i := range results {
		if results[i].FetchErr != nil {
			continue // sick source: logged by caller, others unaffected
		}
		start := time.Now()
		out, err := sub.Submit(ctx, results[i].Source, results[i].Price)
		results[i].SubmitTook = time.Since(start)
		if err != nil {
			results[i].SubmitErr = err
			continue
		}
		results[i].HeightLine = out.HeightLine
	}
	return results
}

// Poison wraps a FetchFunc for DEMO MODE (M4 exit criterion 3, and the M5
// live-audience demo): the price fetched for `source` is multiplied by
// factor before submission; every other source passes through untouched.
// The on-chain deviation guard (O5: reject only strictly-greater-than-10%;
// O19: judged against the consistent subset of the others) MUST refuse the
// corrupted price - factor 2 is ~100% off, ten times the threshold.
//
// Why the rejection is a clean demo: outlier rejection deliberately does
// NOT panic (M2 design invariant) - the tx lands, the price is refused,
// and the dashboard records the evidence (rejected count + "last X% off").
//
// The MaxPriceMicro cap matters: an INVALID price (> max) would panic
// on-chain and burn the tx through revive, leaving no rejection evidence.
// A demo needs a corrupted-but-valid price, so poisoning past the cap is
// refused here, locally, before anything is signed.
func Poison(inner FetchFunc, source string, factor int64) FetchFunc {
	return func(ctx context.Context, src fetch.Source) (int64, error) {
		price, err := inner(ctx, src)
		if err != nil {
			return 0, err // pass fetch failures through unmodified
		}
		if src.Name != source {
			return price, nil
		}
		corrupted := price * factor
		if (factor != 0 && corrupted/factor != price) || corrupted > fetch.MaxPriceMicro || corrupted <= 0 {
			return 0, fmt.Errorf(
				"poison(%s): corrupted price %d is out of the valid range - submitting it would panic on-chain (invalid price) instead of leaving clean outlier-rejection evidence",
				source, corrupted)
		}
		return corrupted, nil
	}
}
