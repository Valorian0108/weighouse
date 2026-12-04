package poll

import (
	"strings"
	"testing"
	"time"
)

var wdBase = time.Date(2026, 11, 25, 17, 0, 0, 0, time.UTC)

// feedWatchdog replays a sequence of per-cycle healthy counts, one step
// apart, and returns every message the watchdog emitted in order.
func feedWatchdog(w *Watchdog, healthyCounts []int, step time.Duration) []Message {
	var out []Message
	for i, h := range healthyCounts {
		out = append(out, w.Observe(h, wdBase.Add(time.Duration(i)*step))...)
	}
	return out
}

func TestWatchdogQuietWhenHealthy(t *testing.T) {
	w := NewWatchdog(2, 3, 10)
	msgs := feedWatchdog(w, []int{3, 3, 3, 3, 3, 3, 3, 3, 3, 3}, time.Minute)
	if len(msgs) != 0 {
		t.Errorf("a healthy feed must never alert, got %d message(s): %v", len(msgs), msgs)
	}
	if w.Streak() != 0 {
		t.Errorf("streak = %d, want 0", w.Streak())
	}
}

// A single bad cycle is normal and the on-chain staleness window absorbs it.
// Crying wolf on every blip would train the operator to ignore the log, which
// is the exact failure this watchdog exists to prevent.
func TestWatchdogIgnoresBlipsBelowThreshold(t *testing.T) {
	w := NewWatchdog(2, 3, 10)
	msgs := feedWatchdog(w, []int{3, 3, 0, 3, 3, 1, 3, 3}, time.Minute)
	if len(msgs) != 0 {
		t.Errorf("blips below the threshold must stay silent, got: %v", msgs)
	}
}

func TestWatchdogAlertsExactlyAtThreshold(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	msgs := feedWatchdog(w, []int{3, 0, 0, 0}, time.Minute)
	if len(msgs) != 1 {
		t.Fatalf("want exactly 1 ALERT at the threshold, got %d: %v", len(msgs), msgs)
	}
	m := msgs[0]
	if m.Level != "ALERT" {
		t.Errorf("level = %q, want ALERT", m.Level)
	}
	if m.Streak != 3 {
		t.Errorf("streak = %d, want 3", m.Streak)
	}
	// Elapsed runs from the FIRST failed cycle, not from the alert.
	if want := 2 * time.Minute; m.Elapsed != want {
		t.Errorf("elapsed = %v, want %v", m.Elapsed, want)
	}
	if !strings.Contains(m.String(), "FEED DOWN") {
		t.Errorf("alert text must be unmistakable, got: %s", m.String())
	}
}

// Below quorum is the trigger, not "any source failed": with quorum 2 a
// cycle that still lands 2 of 3 is publishing a fresh median.
func TestWatchdogUsesQuorumNotPerfection(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	// Three cycles in a row with only 2 healthy sources: still publishing.
	msgs := feedWatchdog(w, []int{2, 2, 2, 2, 2}, time.Minute)
	if len(msgs) != 0 {
		t.Errorf("2-of-3 healthy is above quorum and must not alert, got: %v", msgs)
	}
	// Now drop to 1 healthy, which cannot publish.
	msgs = feedWatchdog(w, []int{1, 1, 1}, time.Minute)
	if len(msgs) != 1 || msgs[0].Level != "ALERT" {
		t.Errorf("1-of-3 is below quorum and must alert, got: %v", msgs)
	}
}

func TestWatchdogRepeatsWhileDown(t *testing.T) {
	w := NewWatchdog(2, 3, 2)
	// 9 consecutive down cycles: alerts expected at streak 3, 5, 7, 9.
	down := make([]int, 9)
	msgs := feedWatchdog(w, down, time.Minute)
	var got []int
	for _, m := range msgs {
		if m.Level != "ALERT" {
			t.Fatalf("unexpected non-ALERT while still down: %v", m)
		}
		got = append(got, m.Streak)
	}
	want := []int{3, 5, 7, 9}
	if len(got) != len(want) {
		t.Fatalf("alert streaks = %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("alert %d at streak %d, want %d", i, got[i], want[i])
		}
	}
}

// Repeat=0 must mean "announce once", not "announce every cycle".
func TestWatchdogRepeatZeroAnnouncesOnce(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	msgs := feedWatchdog(w, make([]int, 20), time.Minute)
	if len(msgs) != 1 {
		t.Errorf("with repeat=0 want exactly 1 ALERT over 20 down cycles, got %d", len(msgs))
	}
}

func TestWatchdogRecoveryAfterAnnouncedOutage(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	// 5 down cycles then recovery.
	msgs := feedWatchdog(w, []int{0, 0, 0, 0, 0, 3}, time.Minute)
	if len(msgs) != 2 {
		t.Fatalf("want ALERT + RECOVERED, got %d: %v", len(msgs), msgs)
	}
	if msgs[0].Level != "ALERT" {
		t.Errorf("first message = %q, want ALERT", msgs[0].Level)
	}
	rec := msgs[1]
	if rec.Level != "RECOVERED" {
		t.Errorf("second message = %q, want RECOVERED", rec.Level)
	}
	if rec.Streak != 5 {
		t.Errorf("recovered streak = %d, want 5 (the full outage length)", rec.Streak)
	}
	if want := 5 * time.Minute; rec.Elapsed != want {
		t.Errorf("recovered elapsed = %v, want %v (measured to the recovery cycle)", rec.Elapsed, want)
	}
	if w.Streak() != 0 {
		t.Errorf("streak must reset after recovery, got %d", w.Streak())
	}
	// The watchdog must be reusable: a second, later outage alerts again.
	msgs2 := feedWatchdog(w, []int{3, 0, 0, 0, 3}, time.Minute)
	levels := make([]string, 0, len(msgs2))
	for _, m := range msgs2 {
		levels = append(levels, m.Level)
	}
	if strings.Join(levels, ",") != "ALERT,RECOVERED" {
		t.Errorf("second outage produced %v, want [ALERT RECOVERED]", levels)
	}
}

// No RECOVERED for a blip we never announced - otherwise the log fills with
// recovery lines for one-cycle hiccups and the real ones lose their meaning.
func TestWatchdogNoRecoveryForUnannouncedBlip(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	msgs := feedWatchdog(w, []int{0, 0, 3, 3}, time.Minute)
	if len(msgs) != 0 {
		t.Errorf("an unannounced blip must not emit RECOVERED, got: %v", msgs)
	}
}

func TestNewWatchdogDefaultsRejectBadInput(t *testing.T) {
	w := NewWatchdog(0, 0, -1)
	if w.Quorum != 2 {
		t.Errorf("Quorum = %d, want the default 2", w.Quorum)
	}
	if w.Threshold != DefaultAlertThreshold {
		t.Errorf("Threshold = %d, want %d", w.Threshold, DefaultAlertThreshold)
	}
	if w.Repeat != DefaultAlertRepeat {
		t.Errorf("Repeat = %d, want %d (a negative repeat must not disable alerting)", w.Repeat, DefaultAlertRepeat)
	}
	// Threshold 0 or less must never mean "alert on every single cycle".
	w2 := NewWatchdog(2, -5, 0)
	if w2.Threshold < 1 {
		t.Errorf("Threshold = %d, want >= 1", w2.Threshold)
	}
}

// Replay the real incident: sustained run 1, cluster 3, cycles 162-175 -
// fourteen consecutive all-source failures roughly 70s apart, then recovery
// at cycle 176. This is the outage that nobody noticed. With the watchdog it
// must produce a prompt ALERT, a mid-outage reminder, and a RECOVERED that
// states the true cost.
func TestWatchdogReplaysRun1Incident(t *testing.T) {
	w := NewWatchdog(2, DefaultAlertThreshold, DefaultAlertRepeat)

	const step = 70 * time.Second // 60s interval + ~10s of failing fetches
	seq := make([]int, 0, 20)
	seq = append(seq, 3, 3, 3)            // cycles 159-161 healthy
	seq = append(seq, make([]int, 14)...) // cycles 162-175: zero healthy
	seq = append(seq, 3, 3)               // cycles 176-177 recovered

	msgs := feedWatchdog(w, seq, step)

	if len(msgs) != 3 {
		t.Fatalf("want 3 messages (ALERT, ALERT, RECOVERED), got %d: %v", len(msgs), msgs)
	}
	if msgs[0].Level != "ALERT" || msgs[0].Streak != 3 {
		t.Errorf("first = %v, want ALERT at streak 3", msgs[0])
	}
	// First alert ~2 steps after the outage began: about 2.3 minutes in,
	// versus the ~15 minutes it actually took a human to notice.
	if msgs[0].Elapsed != 2*step {
		t.Errorf("first alert elapsed = %v, want %v", msgs[0].Elapsed, 2*step)
	}
	if msgs[1].Level != "ALERT" || msgs[1].Streak != 13 {
		t.Errorf("second = %v, want ALERT at streak 13 (threshold 3 + repeat 10)", msgs[1])
	}
	rec := msgs[2]
	if rec.Level != "RECOVERED" {
		t.Errorf("third = %v, want RECOVERED", rec)
	}
	if rec.Streak != 14 {
		t.Errorf("recovered streak = %d, want 14 (the real cluster length)", rec.Streak)
	}
	// The RECOVERED line must state the outage cost honestly.
	s := rec.String()
	if !strings.Contains(s, "14 failed cycle(s)") {
		t.Errorf("recovery text should name the 14 failed cycles, got: %s", s)
	}
	if !strings.Contains(s, "16m") {
		t.Errorf("recovery text should show the ~16 minute cost, got: %s", s)
	}
}

// The alert text has to tell the operator what to check next. Run 1 taught us
// that "all sources failed at once" does NOT mean "the network is down" - it
// meant our shared connection pool was wedged. That lesson belongs in the
// message, not just in the master doc.
func TestWatchdogAlertTextCarriesTheDiagnosticRule(t *testing.T) {
	w := NewWatchdog(2, 3, 0)
	msgs := feedWatchdog(w, []int{0, 0, 0}, time.Minute)
	if len(msgs) != 1 {
		t.Fatalf("want 1 message, got %d", len(msgs))
	}
	s := msgs[0].String()
	for _, want := range []string{"ALERT", "FEED DOWN", "identically", "shared client"} {
		if !strings.Contains(s, want) {
			t.Errorf("alert text missing %q; operators need the run-1 diagnostic rule at the point of failure. Got: %s", want, s)
		}
	}
}
