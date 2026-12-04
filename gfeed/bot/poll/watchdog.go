package poll

import (
	"fmt"
	"time"
)

// DefaultAlertThreshold is how many consecutive below-quorum cycles pass
// before the operator gets an ALERT. Three, per the owner's approval
// (2026-11-25): enough that a single lost cycle - which happens and is
// harmless, the staleness window absorbs it - never cries wolf, but short
// enough that a real outage is announced within about three minutes.
const DefaultAlertThreshold = 3

// DefaultAlertRepeat re-announces a continuing outage every N cycles. A
// single line is not enough: the run-1 connection-pool wedge lasted 14
// cycles and one ALERT would have scrolled away long before anyone looked.
const DefaultAlertRepeat = 10

// Message is one operator-facing line the Watchdog wants emitted. Levels are
// "ALERT" (the feed is down) and "RECOVERED" (it came back, with the total
// cost of the outage).
type Message struct {
	Level   string
	Streak  int           // consecutive below-quorum cycles
	Elapsed time.Duration // wall time since the run of failures began
	Healthy int           // healthy sources in the cycle that triggered this
}

func (m Message) String() string {
	switch m.Level {
	case "RECOVERED":
		return fmt.Sprintf(
			"RECOVERED: feed is answering again after %d failed cycle(s) (~%s down); %d healthy source(s) now",
			m.Streak, m.Elapsed.Round(time.Second), m.Healthy)
	default:
		return fmt.Sprintf(
			"ALERT: FEED DOWN - %d consecutive cycle(s) below quorum (~%s so far, %d healthy source(s) in the last cycle); no fresh price is being published. Check whether every source fails identically (shared client/connection problem) or only some do (source problem).",
			m.Streak, m.Elapsed.Round(time.Second), m.Healthy)
	}
}

// Watchdog turns "a run of bad cycles" into something a human can see
// without reading the whole log. It exists because of a real failure:
// during sustained run 1 (2026-11-25) the feed was dead for two separate
// ~15-minute windows and NEITHER was noticed until the log was read hours
// later. The cycle lines said BELOW-QUORUM every time, but one line per
// minute among hundreds of healthy ones is invisible.
//
// "Down" means below the on-chain quorum, not merely imperfect: with
// quorum=2 a cycle that still gets 2 of 3 sources is publishing a fresh
// median and is not an incident. Only when fewer than quorum sources
// succeed does the feed actually stop updating - that is what an operator
// needs to be told about.
//
// The Watchdog keeps no goroutines and no I/O. Call Observe once per cycle
// with the healthy count and the current time; it returns zero or more
// messages to log. The clock is injected so the timing logic is testable
// without sleeping.
type Watchdog struct {
	Quorum    int // healthy sources required for the feed to be updating
	Threshold int // consecutive below-quorum cycles before the first ALERT
	Repeat    int // re-alert every N cycles after that; 0 disables repeats

	streak      int
	since       time.Time
	announced   bool
	lastAlertAt int
}

// NewWatchdog builds a Watchdog with the owner-approved defaults. Values
// below 1 are replaced by the defaults so a bad flag cannot silently
// disable alerting or make it fire on every cycle.
func NewWatchdog(quorum, threshold, repeat int) *Watchdog {
	if quorum < 1 {
		quorum = 2
	}
	if threshold < 1 {
		threshold = DefaultAlertThreshold
	}
	if repeat < 0 {
		repeat = DefaultAlertRepeat
	}
	return &Watchdog{Quorum: quorum, Threshold: threshold, Repeat: repeat}
}

// Down reports whether a cycle left the feed unable to publish.
func (w *Watchdog) Down(healthy int) bool { return healthy < w.Quorum }

// Streak is the current run of below-quorum cycles (0 when healthy).
func (w *Watchdog) Streak() int { return w.streak }

// Observe records one cycle and returns any messages to log. It is called
// exactly once per cycle, after the cycle completes.
func (w *Watchdog) Observe(healthy int, now time.Time) []Message {
	if w.Down(healthy) {
		w.streak++
		if w.streak == 1 {
			w.since = now
		}
		elapsed := now.Sub(w.since)

		// Announce once at the threshold, then on the repeat cadence.
		if w.streak == w.Threshold {
			w.announced = true
			w.lastAlertAt = w.streak
			return []Message{{Level: "ALERT", Streak: w.streak, Elapsed: elapsed, Healthy: healthy}}
		}
		if w.announced && w.Repeat > 0 && w.streak > w.Threshold &&
			(w.streak-w.Threshold)%w.Repeat == 0 && w.streak != w.lastAlertAt {
			w.lastAlertAt = w.streak
			return []Message{{Level: "ALERT", Streak: w.streak, Elapsed: elapsed, Healthy: healthy}}
		}
		return nil
	}

	// A healthy cycle ends the run. Only report a recovery if we had
	// actually announced an outage - otherwise every single blipped cycle
	// would print a RECOVERED line and drown the real ones.
	streak, elapsed := w.streak, now.Sub(w.since)
	w.streak = 0
	w.announced = false
	w.lastAlertAt = 0
	if streak >= w.Threshold {
		return []Message{{Level: "RECOVERED", Streak: streak, Elapsed: elapsed, Healthy: healthy}}
	}
	return nil
}
