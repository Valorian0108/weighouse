#!/usr/bin/env bash
# O23 gates: self-heal rule (stale median stops anchoring the deviation guard).
# ZERO exchange traffic, ZERO chain writes: python math + gno fmt/lint/test.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1

echo "=== 1. independent python cross-check of the O23 rule + live incident ==="
python3 - <<'EOF'
BPS = 10000

def tdiv(a, b):  # Go truncation toward zero
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q

def dev_ok(c, r, bps=1000):
    return abs(c - r) * BPS <= bps * r

def median_even(a, b):
    lo, hi = min(a, b), max(a, b)
    return lo + (hi - lo) // 2

def med(ps):
    s = sorted(ps); n = len(s)
    return s[n // 2] if n % 2 else median_even(s[n // 2 - 1], s[n // 2])

def consistent(prices, bps=1000):
    if not prices: return []
    a = med(prices)
    return [p for p in prices if dev_ok(p, a, bps)]

class Feed23:
    """oracle feed with the O23 rule: published median anchors ONLY while fresh."""
    def __init__(self, staleness=300, minfresh=2, o23=True):
        self.src = {}; self.published = False; self.median = 0
        self.medianAt = 0; self.included = 0
        self.rejected = {}; self.staleness = staleness
        self.minfresh = minfresh; self.o23 = o23
    def fresh(self, h, exclude=None):
        return [p for k, (p, ph) in self.src.items()
                if k != exclude and h - ph <= self.staleness]
    def submit(self, sid, price, h):
        surv = consistent(self.fresh(h, exclude=sid))
        ref = None
        if len(surv) >= 2:
            ref = med(surv)
        elif self.published and (h - self.medianAt <= self.staleness or not self.o23):
            ref = self.median
        if ref is not None and not dev_ok(price, ref):
            self.rejected[sid] = self.rejected.get(sid, 0) + 1
            self.last_bps = tdiv(abs(price - ref) * BPS, ref)
            return False
        self.src[sid] = (price, h)
        surv2 = consistent(self.fresh(h))
        if len(surv2) >= self.minfresh:
            self.median = med(surv2); self.medianAt = h
            self.included = len(surv2); self.published = True
        return True

# --- tie the model to the LIVE incident (chain receipts 2026-11-28) ---
# render showed: kraken rejected 6 (last 13.97% off), coingecko 5 (last 14.11% off),
# frozen median 47744, stored kraken 49890 / coingecko 45598, live prices 41070/41007.
old = Feed23(o23=False)
assert old.submit("kraken", 49890, 100) and old.submit("coingecko", 45598, 100)
assert old.median == 47744, old.median           # == live frozen median
assert not old.submit("kraken", 41070, 401)      # old rule: DEADLOCK
assert old.last_bps == 1397, old.last_bps        # == live "13.97% off" EXACTLY
assert not old.submit("coingecko", 41007, 401)
assert old.last_bps == 1411, old.last_bps        # == live "14.11% off" EXACTLY
assert old.median == 47744 and old.medianAt == 100
print("live-incident tie-in OK: old rule reproduces 1397/1411 bps rejections + frozen 47744")

# --- O23 self-heal replay ---
f = Feed23()
assert f.submit("kraken", 49890, 100) and f.submit("coingecko", 45598, 100)
assert f.median == 47744
assert f.submit("kraken", 41070, 401), "stale median must stop anchoring (O23)"
assert f.medianAt == 100, "lone source is below quorum: nothing republishes"
assert f.submit("coingecko", 41007, 401)
assert f.median == 41038 and f.medianAt == 401 and f.included == 2
assert f.rejected == {}
print("self-heal OK: 47744@100 -> healed 41038@401")

# --- fresh-median boundary: age==window still judges, window+1 stands aside ---
b = Feed23()
assert b.submit("kucoin", 47700, 100) and b.submit("kraken", 47800, 100)
assert b.median == 47750
assert not b.submit("kraken", 41100, 400), "age==300 is FRESH: guard must still fire"
assert b.rejected["kraken"] == 1
assert b.submit("kraken", 41100, 401), "age==301 is STALE: guard stands aside"
print("boundary OK: 400 rejected / 401 aside")

# --- window closes after republish: fresh consistent pair judges again ---
c = Feed23()
assert c.submit("kraken", 49890, 100) and c.submit("coingecko", 45598, 100)
assert c.submit("kraken", 41070, 401) and c.submit("coingecko", 41007, 401)
assert c.median == 41038
assert not c.submit("kucoin", 82000, 401), "window must close once a fresh median exists"
assert c.rejected["kucoin"] == 1 and c.median == 41038
print("window-close OK: post-recovery outlier rejected")

# --- poison during the window: stored, never published; pair culls to frozen ---
p = Feed23()
assert p.submit("kucoin", 48900, 100) and p.submit("kraken", 49050, 100)
assert p.median == 48975
assert p.submit("coingecko", 99200, 401), "no reference in window: first shot stored"
assert p.median == 48975 and p.medianAt == 100, "lone poison below quorum"
assert p.submit("kucoin", 41000, 401)
assert p.medianAt == 100, "poison+honest pair culls to nothing: still frozen"
assert p.submit("kraken", 41100, 401)
assert p.median == 41050 and p.medianAt == 401 and p.included == 2, (p.median, p.included)
assert not p.submit("coingecko", 99200, 401), "post-recovery attack rejected"
assert p.rejected["coingecko"] == 1
print("poison-pair OK: stored-but-culled, honest cluster heals to 41050")
print("ALL O23 PYTHON CROSS-CHECKS PASSED")
EOF
[ $? -ne 0 ] && { echo "PYTHON CROSS-CHECK FAILED"; exit 1; }

echo ""
echo "=== 2. fmt -diff oracle (must be empty) ==="
gno fmt -diff ./contracts/r/oracle/v0 2>&1 | head -40
echo "=== applying fmt ==="
gno fmt -w ./contracts/r/oracle/v0 2>&1 | head -3
echo "=== fmt -diff again (must be empty) ==="
gno fmt -diff ./contracts/r/oracle/v0 2>&1 | head -10

echo ""
echo "=== 3. lint oracle ==="
gno lint ./contracts/r/oracle/v0 2>&1 | head -30

echo ""
echo "=== 4. test oracle (verbose tail) ==="
gno test -v ./contracts/r/oracle/v0 2>&1 | tail -70

echo ""
echo "=== 5. regression: feedmath + demo still green ==="
gno test ./contracts/p/feedmath/v0 2>&1 | tail -1
gno test ./contracts/r/demo/v0 2>&1 | tail -2

echo ""
echo "=== DONE $(date -u +%FT%TZ) ==="
