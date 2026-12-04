#!/usr/bin/env python3
# M7.2 independent cross-check of every hardcoded expectation in the lendmath
# tests. Written from the O27 SPEC formulas and the master-doc anchors, not by
# reading the Gno code (same discipline as m2_crosscheck.py). Python ints are
# unbounded, so "naive" formulas here are exact ground truth.
import sys

MICRO = 10**6
BPS = 10000
PPM = 10**6
RATE_SCALE = 10**9
BLOCKS_PER_YEAR = 5_256_000          # Onyx 6s blocks: 365*24*3600/6
MIN_APR_PPM = 100_000                # 10%
MAX_APR_PPM = 1_000_000              # 100%
MAX_LTV_BPS = 7000
LIQ_THRESH_BPS = 7500
LIQ_BONUS_BPS = 1000
CLOSE_FACTOR_BPS = 5000
PROTOCOL_CUT_BPS = 1000
MAX_AMOUNT = 10**9
MAX_TOTAL = 2 * 10**9
MAX_COLLATERAL = 10**9
MAX_PRICE = 10**10
NO_DEBT_HF = 1_000_000
MAX_RATE = 1000
MAX_CHUNK = 10000

fails = []

def chk(label, got, want):
    if got != want:
        fails.append(f"{label}: computed {got}, test table says {want}")

# --- spec formulas ---------------------------------------------------------
def value(c, p): return c * p // MICRO

def hf100(c, p, debt):
    if debt == 0: return NO_DEBT_HF
    return value(c, p) * LIQ_THRESH_BPS // BPS * 100 // debt

def liq(c, p, debt):
    if debt == 0: return False
    return value(c, p) * LIQ_THRESH_BPS < debt * BPS

def maxborrow(c, p, debt):
    cap = value(c, p) * MAX_LTV_BPS // BPS
    room = 0 if debt >= cap else cap - debt
    return min(room, MAX_TOTAL)  # one vault never exceeds the system debt cap

def seize(repay, p):
    sv = repay * (BPS + LIQ_BONUS_BPS) // BPS
    return -(-sv * MICRO // p)  # ceiling

def maxrepay(debt): return debt * CLOSE_FACTOR_BPS // BPS

def util(b, s): return 0 if s == 0 else min(b * PPM // s, PPM)

def apr_ppm(u): return MIN_APR_PPM + (MAX_APR_PPM - MIN_APR_PPM) * u // PPM

def rate_pb(u): return apr_ppm(u) * (RATE_SCALE // PPM) // BLOCKS_PER_YEAR

def accrue(d, r, b): return d * r * b // RATE_SCALE

def split(total):
    prot = total * PROTOCOL_CUT_BPS // BPS
    return total - prot, prot

def mint(a, ts, tsup): return a if ts == 0 else a * ts // tsup

def burn(sh, ts, tsup): return sh * tsup // ts

# --- CollateralValueMicroUSD table (lendmath_test) --------------------------
for c, p, want in [
    (0, 50000, 0),
    (10**8, 50000, 5_000_000),
    (123456789, 50000, 6172839),
    (1, 50000, 0),
    (999999, 50000, 49999),
    (10**6, 10**10, 10**10),
    (10**9, 10**10, 10**13),
]:
    chk(f"value({c},{p})", value(c, p), want)

# --- HealthFactor100 table ---------------------------------------------------
PX, COL = 50000, 10**8
for c, p, d, want in [
    (COL, PX, 0, NO_DEBT_HF),
    (0, PX, 0, NO_DEBT_HF),
    (COL, PX, 3_750_000, 100),
    (COL, PX, 3_749_999, 100),
    (COL, PX, 3_750_001, 99),
    (COL, PX, 2_500_000, 150),
    (COL, PX, 5_000_000, 75),
    (COL, PX, 10_000_000, 37),
    (123456789, PX, 1_000_000, 462),
    (0, PX, 1, 0),
    (COL, PX, 3_500_000, 107),
]:
    chk(f"hf({c},{p},{d})", hf100(c, p, d), want)

# --- IsLiquidatable table ------------------------------------------------------
for c, p, d, want in [
    (COL, PX, 0, False),
    (COL, PX, 3_750_000, False),
    (COL, PX, 3_750_001, True),
    (COL, PX, 3_749_999, False),
    (COL, PX, 3_500_000, False),
    (COL, PX, 5_000_000, True),
    (0, PX, 1, True),
    (1, PX, 1, True),
    (COL, 40000, 3_500_000, True),  # $0.04 crash kills a 70% borrow
]:
    chk(f"liq({c},{p},{d})", liq(c, p, d), want)

# --- HF <-> IsLiquidatable agreement sweep (the $1.00 grid) --------------------
for c in range(61):
    for d in range(61):
        h = hf100(c, MICRO, d)
        if liq(c, MICRO, d) != (h < 100):
            fails.append(f"agreement c={c} d={d}: hf={h} liq={liq(c,MICRO,d)}")
        if d == 0 and h != NO_DEBT_HF:
            fails.append(f"sentinel c={c}: {h}")

# --- MaxAdditionalBorrow table ---------------------------------------------------
for c, p, d, want in [
    (COL, PX, 0, 3_500_000),
    (COL, PX, 1_000_000, 2_500_000),
    (COL, PX, 3_500_000, 0),
    (COL, PX, 4_000_000, 0),
    (0, PX, 0, 0),
    (123456789, PX, 0, 4320987),
    (10**9, 10**10, 0, 2 * 10**9),  # extreme price clamps to the pool cap
]:
    chk(f"maxborrow({c},{p},{d})", maxborrow(c, p, d), want)

# --- headroom sweep: max borrow never born-dead; HF>=107 when cap>=1000 ---------
for c in [1, 999999, 10**8, 123456789, 10**9]:
    for p in [1, 30000, 49050, 50000, 10**6, 10**8, 10**10]:
        m = maxborrow(c, p, 0)
        v = value(c, p)
        assert m <= v, f"cap {m} > value {v} at c={c} p={p}"
        if m == 0:
            continue
        assert not liq(c, p, m), f"born-dead max borrow c={c} p={p}"
        h = hf100(c, p, m)
        assert h >= 100, f"HF {h} < 100 at c={c} p={p}"
        if m >= 1000:
            assert h >= 107, f"HF {h} < 107 at c={c} p={p} cap={m}"

# --- Seize table --------------------------------------------------------------------
for r, p, want in [
    (0, 50000, 0),
    (10**6, 50000, 22_000_000),
    (10**6, 30000, 36_666_667),
    (1, 50000, 20),
    (1, 30000, 34),
    (10**9, 50000, 22_000_000_000),
    (2 * 10**9, 10**6, 2_200_000_000),
]:
    chk(f"seize({r},{p})", seize(r, p), want)

# seize is the exact ceiling of seizeValue*MICRO/p, and overshoots by < 1 ugnot
for repay in [0, 1, 2, 3, 999999, 10**6, 1234567, 10**9, 2 * 10**9]:
    sv = repay * (BPS + LIQ_BONUS_BPS) // BPS
    for p in [1, 2, 3, 7, 30000, 49050, 50000, 999983, 10**6, 33333333, 10**10]:
        s = seize(repay, p)
        exact = sv * MICRO / p
        assert s * p >= sv * MICRO, f"seize undershoots repay={repay} p={p}"
        assert (s - 1) * p < sv * MICRO, f"seize overshoots >=1 repay={repay} p={p}"
        chk(f"seizeceil({repay},{p})", s, -(-sv * MICRO // p))
        assert abs(s - exact) < 1

# --- MaxRepayable table + half rule ---------------------------------------------------
for d, want in [(0, 0), (1, 0), (3, 1), (3_750_000, 1_875_000), (2 * 10**9, 10**9)]:
    chk(f"maxrepay({d})", maxrepay(d), want)
for d in range(1001):
    g = maxrepay(d)
    assert g * 2 <= d, f"more than half at {d}"
    if d > 0:
        assert g < d, f"could zero position at {d}"

# --- Utilization table ------------------------------------------------------------------
for b, s, want in [
    (0, 0, 0), (0, 10**9, 0), (5 * 10**8, 10**9, 500_000),
    (10**9, 10**9, PPM), (1, 3, 333_333), (2 * 10**9, 10**9, PPM),
    (10**8, 10**9, 100_000),
]:
    chk(f"util({b},{s})", util(b, s), want)

# --- APR curve -----------------------------------------------------------------------
for u, want in [(0, 100_000), (PPM, 1_000_000), (500_000, 550_000), (250_000, 325_000)]:
    chk(f"apr({u})", apr_ppm(u), want)

# --- rate anchors (the O27 approval numbers) -------------------------------------------
chk("rate(0) == 19", rate_pb(0), 19)
chk("rate(1e6) == 190", rate_pb(PPM), 190)
chk("rate(5e5) == 104", rate_pb(500_000), 104)
prev = 0
for u in range(0, PPM + 1, 25_000):
    r = rate_pb(u)
    assert r >= prev, f"rate dips at u={u}"
    assert 19 <= r <= 190, f"rate {r} out of [19,190] at u={u}"
    realized = r * BLOCKS_PER_YEAR * PPM // RATE_SCALE
    assert realized <= apr_ppm(u), f"realized overcharges at u={u}"
    assert apr_ppm(u) - realized <= 6000, f"realized too far under at u={u}"
    prev = r

# --- accrual table + naive identity -------------------------------------------------------
for d, r, b, want in [
    (10**9, 190, 0, 0),
    (0, 190, MAX_CHUNK, 0),
    (10**9, 0, MAX_CHUNK, 0),
    (10**9, 190, MAX_CHUNK, 1_900_000),
    (15 * 10**8, 19, 5256, 149_796),
    (10**6, 19, MAX_CHUNK, 190),
    (1, 19, MAX_CHUNK, 0),
    (2 * 10**9, MAX_RATE, MAX_CHUNK, 20_000_000),
    (1_999_999_999, MAX_RATE, MAX_CHUNK, 19_999_999),
]:
    chk(f"accrue({d},{r},{b})", accrue(d, r, b), want)

# the split-product form in the Gno code must equal the naive form exactly
def accrue_split(d, r, b):
    q, rem = d // RATE_SCALE, d % RATE_SCALE
    return q * r * b + rem * r * b // RATE_SCALE

for d in [0, 1, 999999, 10**6, 123456789, 10**9, 1_999_999_999, 2 * 10**9]:
    for r in [0, 1, 19, 104, 190, MAX_RATE]:
        for b in [0, 1, 6, 1000, 5256, MAX_CHUNK]:
            if accrue_split(d, r, b) != accrue(d, r, b):
                fails.append(f"split!=naive d={d} r={r} b={b}")

# --- split conservation ----------------------------------------------------------------------
for total, ws, wp in [
    (0, 0, 0), (1000, 900, 100), (999, 900, 99), (1, 1, 0),
    (19, 18, 1), (1_900_000, 1_710_000, 190_000), (10**9, 9 * 10**8, 10**8),
]:
    s, p = split(total)
    chk(f"split({total}) savers", s, ws)
    chk(f"split({total}) protocol", p, wp)
for total in [0, 1, 2, 9, 10, 11, 999, 1000, 1001, 123456789, 1_900_000, 2 * 10**9]:
    s, p = split(total)
    assert s + p == total, f"split loses units at {total}"
    assert p * BPS <= total * PROTOCOL_CUT_BPS, f"protocol over 10% at {total}"

# --- share tables ------------------------------------------------------------------------------
for a, ts, tsup, want in [
    (10**9, 0, 0, 10**9),        # O26 genesis seed
    (1, 0, 0, 1),
    (55 * 10**7, 10**9, 11 * 10**8, 5 * 10**8),
    (9, 3, 10, 2),
    (1, 10**9, 11 * 10**8, 0),
    (10**9, 10**9, 10**9, 10**9),
]:
    chk(f"mint({a},{ts},{tsup})", mint(a, ts, tsup), want)

for sh, ts, tsup, want in [
    (0, 10**9, 11 * 10**8, 0),
    (10**9, 10**9, 11 * 10**8, 11 * 10**8),   # full exit exact
    (5 * 10**8, 10**9, 11 * 10**8, 55 * 10**7),
    (1, 3, 10, 3),
    (10**9, 10**9, 10**9, 10**9),
    (1, 10**9, 11 * 10**8, 1),
]:
    chk(f"burn({sh},{ts},{tsup})", burn(sh, ts, tsup), want)

# full-exit exactness sweep
for ts in [1, 2, 3, 999999, 10**9, 1_999_999_999, 2 * 10**9]:
    for tsup in [1, 3, 10**9, 11 * 10**8, 2 * 10**9]:
        if burn(ts, ts, tsup) != tsup:
            fails.append(f"full exit inexact ts={ts} tsup={tsup}")

# round-trip sweep (pool invariant shares <= supplied, pool cap respected)
for ts, tsup in [(1, 1), (3, 10), (999999, 10**6), (10**9, 10**9), (10**9, 11 * 10**8)]:
    for a in [1, 2, 999999, 10**6, 123456789, 10**9]:
        if tsup + a > MAX_TOTAL:
            continue
        sh = mint(a, ts, tsup)
        nts, ntsup = ts + sh, tsup + a
        if nts > ntsup:
            fails.append(f"invariant broken ts={ts} tsup={tsup} a={a}")
        if burn(sh, nts, ntsup) > a:
            fails.append(f"roundtrip pays more ts={ts} tsup={tsup} a={a}")

# --- the rounding-attack arithmetic (TestRoundingAttackMotivation) ------------------------------
# unseeded
ash = mint(1, 0, 0)
chk("attacker genesis shares", ash, 1)
ts, tsup = ash, 1 + 999_999
vs = mint(999_999, ts, tsup)
chk("victim shares (unseeded)", vs, 0)
chk("attacker exit (unseeded)", burn(1, ts, tsup + 999_999), 1_999_999)
# seeded
seed_sh = mint(10**9, 0, 0)
chk("seed shares", seed_sh, 10**9)
ts2, tsup2 = seed_sh, 10**9 + 4 * 10**8
chk("seed claim after donation", burn(seed_sh, ts2, tsup2), 1_400_000_000)
vs2 = mint(6 * 10**8, ts2, tsup2)
chk("victim shares (seeded)", vs2, 428_571_428)
ts3, tsup3 = ts2 + vs2, tsup2 + 6 * 10**8
vout = burn(vs2, ts3, tsup3)
chk("victim exit (seeded)", vout, 599_999_999)
sclaim = burn(seed_sh, ts3, tsup3)
chk("seed claim final", sclaim, 1_400_000_000)
assert vout + sclaim <= tsup3, "claims exceed pool"

# --- report -------------------------------------------------------------------------------------
if fails:
    print(f"FAIL ({len(fails)} mismatches):")
    for f in fails:
        print("  " + f)
    sys.exit(1)
print("OK: all lendmath test expectations confirmed by independent Python math")
