#!/usr/bin/env bash
# Offline gates for the demo realm (O14). ZERO exchange-API traffic:
# this only runs local python math + gno fmt/lint/test. Run 1 keeps ticking.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1

echo "=== 0. file integrity (no truncation) ==="
wc -c contracts/r/demo/v0/*.gno contracts/r/demo/v0/gnomod.toml
for f in contracts/r/demo/v0/*.gno; do echo "--- tail $f:"; tail -2 "$f"; done

echo ""
echo "=== 1. independent python cross-check of EVERY test constant ==="
python3 - <<'EOF'
BPS = 10000

def tdiv(a, b):
    # Go/Gno integer division TRUNCATES toward zero; Python // FLOORS toward
    # -inf. They differ for negatives (e.g. -79250000/45050: Go -1759, Py -1760).
    # Model Go exactly so the cross-check does not lie.
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q

def pnl_bps(entry, cur):
    return tdiv((cur - entry) * BPS, entry)

def dev_ok(cand, ref, bps=1000):
    # exact integer form from feedmath guards.gno
    return abs(cand - ref) * BPS <= bps * ref

def median_even(a, b):
    lo, hi = min(a, b), max(a, b)
    return lo + (hi - lo) // 2   # MedianN even-case, floor of midpoint

def consistent(prices, bps=1000):
    if not prices: return []
    if len(prices) == 1: return list(prices)
    anchor = median_even(prices[0], prices[1]) if len(prices) == 2 else sorted(prices)[len(prices)//2]
    return [p for p in prices if dev_ok(p, anchor, bps)]

class Feed:
    """mini-model of oracle feed state: sources dict + published median"""
    def __init__(self):
        self.src = {}            # id -> price (fresh by construction: same height)
        self.published = False
        self.median = 0
    def submit(self, sid, price):
        others = [p for k, p in self.src.items() if k != sid]
        surv = consistent(others)
        if len(surv) >= 2:
            ref, has = sorted(surv)[len(surv)//2] if len(surv) % 2 else median_even(sorted(surv)[len(surv)//2-1], sorted(surv)[len(surv)//2]), True
        elif self.published:
            ref, has = self.median, True
        else:
            ref, has = 0, False
        if has and not dev_ok(price, ref):
            return False  # rejected
        self.src[sid] = price
        # recompute: consistent subset of ALL fresh, quorum 2
        allp = list(self.src.values())
        surv2 = consistent(sorted(allp))
        if len(surv2) >= 2:
            s = sorted(surv2)
            self.median = s[len(s)//2] if len(s) % 2 else median_even(s[len(s)//2-1], s[len(s)//2])
            self.published = True
        return True

# --- bootstrap (setupFeed baseline) ---
f = Feed()
assert f.submit("kucoin", 45000), "bootstrap kucoin must be accepted (no reference)"
assert not f.published, "1 fresh source < quorum 2: nothing published yet"
assert f.submit("kraken", 45100), "bootstrap kraken must be accepted"
assert f.median == 45050 and f.published, f.median
print("bootstrap OK: median 45050")

# --- threshold-test dip: kucoin 41000 -> median 43050 ---
assert f.submit("kucoin", 41000), "dip step rejected (ref should be published 45050: 4050*1e4=40.5M <= 45.05M)"
assert f.median == 43050, f.median
pnl = pnl_bps(45050, 43050)
assert pnl == -443, pnl
print("dip OK: median 43050, pnl -443 bps")

# --- reset to baseline (as each test's setupFeed does) ---
f = Feed(); f.submit("kucoin", 45000); f.submit("kraken", 45100)
assert f.median == 45050

# --- crash ladder ---
for sid, p in [("kucoin",41000),("kraken",41050),("kucoin",37100),("kraken",37150)]:
    assert f.submit(sid, p), f"crash step {sid}->{p} rejected; median was {f.median}"
assert f.median == 37125, f.median
pnl = pnl_bps(45050, 37125)
assert pnl == -1759, pnl
health = 37125 * 100 // 45050
assert health == 82, health
value = 500000000 * 37125 // 1000000
assert value == 18562500, value   # 500 GNOT * $0.037125 = $18.5625 = 18562500 micro-USD
print("crash OK: median 37125, pnl -1759, health 82, value $18.5625")

# --- recovery ladder ---
for sid, p in [("kucoin",40800),("kraken",40830),("kucoin",44800),("kraken",44850),("kucoin",45000),("kraken",45100)]:
    assert f.submit(sid, p), f"recovery step {sid}->{p} rejected; median was {f.median}"
assert f.median == 45050, f.median
print("recovery OK: median back to 45050")

# --- math_test constants (pnl_bps defined at top, Go-truncation semantics) ---
assert pnl_bps(45050, 45050) == 0
assert pnl_bps(45050, 49555) == 1000
assert pnl_bps(45050, 40520) == -1005
assert pnl_bps(100, 99) == -100
assert pnl_bps(1000000, 1) == -9999
assert pnl_bps(1, 100000000000000) == 999999999999990000
assert 500000000 * 45050 // 1000000 == 22525000   # 500 GNOT * $0.045050 = $22.525
assert 250000000 * 45050 // 1000000 == 11262500   # 250 GNOT * $0.045050 = $11.2625
assert 1 * 1000000 // 1000000 == 1
assert 1 * 100000000000000 // 1000000 == 100000000
MAXI64 = (1 << 63) - 1
assert 1000000000 * 100000000000000 > MAXI64, "overflow case must really overflow"
assert 100000000000000 > MAXI64 // 1000000000, "guard trips"
assert 45050 * 100 // 45050 == 100 and 90100 * 100 // 45050 == 200 and 40520 * 100 // 45050 == 89
assert pnl_bps(45050, 40546) == -999   # just inside threshold
assert pnl_bps(10000, 9000) == -1000   # boundary inclusive
print("math constants OK")

# --- render display strings ---
def fmt_usd(p):
    return f"${p // 1000000}.{p % 1000000:06d}"
def fmt_gnot(u):
    return f"{u // 1000000}.{u % 1000000:06d} GNOT"
def fmt_bps(b):
    return f"{b // 100}.{abs(b) % 100:02d}%"
assert fmt_usd(45050) == "$0.045050"
assert fmt_usd(22525000) == "$22.525000"
assert fmt_usd(18562500) == "$18.562500"
assert fmt_gnot(500000000) == "500.000000 GNOT"
assert fmt_gnot(250000000) == "250.000000 GNOT"
assert fmt_gnot(750000000) == "750.000000 GNOT"
assert fmt_bps(1000) == "10.00%"
print("render strings OK")
print("ALL PYTHON CROSS-CHECKS PASSED")
EOF
[ $? -ne 0 ] && { echo "PYTHON CROSS-CHECK FAILED"; exit 1; }

echo ""
echo "=== 2. fmt -diff (must be empty) ==="
gno fmt -diff ./contracts/r/demo/v0 2>&1 | head -40
echo "=== applying fmt ==="
gno fmt -w ./contracts/r/demo/v0 2>&1 | head -3
echo "=== fmt -diff again (must be empty) ==="
gno fmt -diff ./contracts/r/demo/v0 2>&1 | head -10

echo ""
echo "=== 3. lint ==="
gno lint ./contracts/r/demo/v0 2>&1 | head -30

echo ""
echo "=== 4. test: demo realm (verbose tail) ==="
gno test -v ./contracts/r/demo/v0 2>&1 | tail -60

echo ""
echo "=== 5. regression: oracle + feedmath still green ==="
gno test ./contracts/r/oracle/v0 2>&1 | tail -2
gno test ./contracts/p/feedmath/v0 2>&1 | tail -1

echo ""
echo "=== DONE $(date -u +%FT%TZ) ==="
