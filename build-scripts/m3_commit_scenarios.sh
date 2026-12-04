#!/usr/bin/env bash
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
git add -A
git -c user.name="valorian0108" commit -q -m "M3: time-based scenario tests (source death, outage poisoning)

- scenarios_test.gno: TestScenario_SourceDeath (healthy -> feeder dies ->
  graceful 3->2 degradation -> second death -> REFUSING with last median
  preserved as evidence -> full recovery) and
  TestScenario_PoisonedSourceDuringOutage (published feed + total outage:
  attacker spam rejected against the last published median every time,
  honest return republishes 48975, median never moved to poison)
- SkipHeights usage verified against gnovm/tests/stdlibs/testing and the
  quarantined skipheight example
- 35/35 top-level tests green, fmt/lint clean; all scenario numbers
  independently re-derived in Python (47 cross-checks, all confirmed)" 2>&1 | tail -1
git log --oneline | head -2
