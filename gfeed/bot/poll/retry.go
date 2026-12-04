package poll

import (
	"context"
	"fmt"
	"time"

	"github.com/Valorian0108/the_waag/bot/fetch"
)

// RetryBackoff is the pause between the two attempts of the "one retry per
// cycle" policy (master doc §7, approved 2026-11-25).
//
// NOTE: that policy was approved but never actually implemented - RunCycle
// called the fetch function exactly once. Found and fixed 2026-11-25 while
// diagnosing the sustained-run connection-pool wedge (§13). Logged honestly
// in §7 as a spec/code mismatch rather than quietly added.
const RetryBackoff = 2 * time.Second

// Retry wraps a FetchFunc so each source gets `retries` extra attempt(s)
// after a failure, which is what §7 approved ("per-fetch timeout 10s, one
// retry per cycle, a failed source simply skips its submission").
//
// Ordering matters: build Retry(base) FIRST and Poison(retried) SECOND, so
// demo-mode corrupts whichever price the successful attempt produced. The
// other way round would poison the first attempt and then "retry" a value
// that was never fetched.
//
// A retry is only worth having together with fetch.NewTransport(): with
// keep-alives enabled, a retry reuses the SAME dead pooled connection and
// fails identically. With keep-alives disabled, each attempt gets a fresh
// connection, so a retry genuinely covers a one-off lost request.
//
// retries <= 0 makes this a pass-through that returns the inner error
// unchanged (no misleading "after 1 attempts" wrapper).
func Retry(inner FetchFunc, retries int, backoff time.Duration) FetchFunc {
	if retries <= 0 {
		return inner
	}
	return func(ctx context.Context, src fetch.Source) (int64, error) {
		attempts := retries + 1
		var lastErr error
		for attempt := 1; attempt <= attempts; attempt++ {
			if attempt > 1 {
				select {
				case <-ctx.Done():
					return 0, annotate(lastErr, attempt-1)
				case <-time.After(backoff):
				}
			}
			price, err := inner(ctx, src)
			if err == nil {
				return price, nil
			}
			lastErr = err
			// If the enclosing cycle context is gone, retrying is pointless:
			// every remaining attempt would fail on ctx alone.
			if ctx.Err() != nil {
				return 0, annotate(lastErr, attempt)
			}
		}
		return 0, annotate(lastErr, attempts)
	}
}

// annotate records how many attempts were spent, without repeating the
// source name (inner errors already start with it, e.g. "kucoin: request
// failed: ...").
func annotate(err error, attempts int) error {
	if err == nil {
		return nil
	}
	if attempts <= 1 {
		return err
	}
	return fmt.Errorf("%w (after %d attempts)", err, attempts)
}
