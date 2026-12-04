#!/usr/bin/env bash
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
echo "=== status ==="
git status --short
git add -A
git -c user.name="valorian0108" commit -q -m "M2/O19: consistent-subset fix defeats bootstrap poisoning (owner-approved)

- guards.gno: consistentSubset culls fresh prices deviating from the fresh
  set's median; recompute publishes only a quorum of survivors;
  deviationReference judges against the consistent subset of the others
- behaviour change: two fresh sources >2x threshold apart now FREEZE the
  feed instead of publishing a coin-flip midpoint (O12 direction)
- render.gno/oracle.gno: OUTLIER status (fresh+stored but culled) and
  consistent count on the quorum line
- tests written test-first: TestBootstrapPoisoningIsDefeated and
  TestDisagreeingPairFreezesNotMidpoint confirmed RED pre-fix (published
  74050/54450 midpoints), GREEN post-fix; TestNearPairStillPublishesMidpoint
  pins the unchanged honest-pair path; 33/33 top-level tests green
- Python cross-check extended with 12 O19 assertions (34 total, all pass)
- live gnodev attack rehearsal passed every render assertion: frozen ->
  honest \$0.048975 published, attacker OUTLIER -> retry rejected
  '1 (last 102.55% off)' -> honest resubmission self-heals to 3-consistent" 2>&1 | tail -2
echo "=== log ==="
git log --oneline | head -4
