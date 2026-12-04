#!/usr/bin/env python3
"""Independent re-derivation of every hardcoded expectation in the oracle realm
tests. Nothing here imports the Gno code; it recomputes from the spec formulas
(O3 median, O5 deviation guard diff*BpsScale <= bps*ref, O6 quorum/staleness).
If any line prints MISMATCH, the test expectation is wrong."""

BPS = 10000
SCALE = 1_000_000

def median_even_floor(xs):
    s = sorted(xs)
    n = len(s)
    if n % 2 == 1:
        return s[n // 2]
    return (s[n // 2 - 1] + s[n // 2]) // 2  # floor of the two middle

def deviation_ok(cand, ref, bps):
    # exactly-at-threshold accepted; only strictly-greater rejected (O5)
    return abs(cand - ref) * BPS <= bps * ref

def deviation_bps(cand, ref):
    return abs(cand - ref) * BPS // ref  # floors

checks = []
def chk(label, got, want):
    ok = got == want
    checks.append(ok)
    print(f"{'ok ' if ok else 'MISMATCH'}  {label}: got {got} want {want}")

# --- published medians ---
chk("median of 3 honest {48900,49050,49200}", median_even_floor([48900,49050,49200]), 49050)
chk("median of 2 {48900,49050} (floor)", median_even_floor([48900,49050]), 48975)
chk("median after quorum recovery {48950,49050}", median_even_floor([48950,49050]), 49000)
chk("poisoned median {99200,48900} (floor)", median_even_floor([99200,48900]), 74050)

# --- deviation guard decisions ---
# boundary test: reference exactly 50000 (two anchors), threshold 1000 bps
chk("+10% exactly (55000 vs 50000) accepted", deviation_ok(55000,50000,1000), True)
chk("one unit over (55001 vs 50000) rejected", deviation_ok(55001,50000,1000), False)
# coingecko outlier 99200 judged vs median of the other two fresh {48900,49050}
ref_out = median_even_floor([48900,49050])
chk("outlier reference = median{48900,49050}", ref_out, 48975)
chk("99200 vs 48975 rejected", deviation_ok(99200,ref_out,1000), False)
chk("99200 lastRejectBps >10000", deviation_bps(99200,ref_out) >= 10000, True)
# kucoin doubling 98100 judged vs median of OTHER two {49050,49050}
chk("98100 vs 49050 rejected (submitter excluded)", deviation_ok(98100,49050,1000), False)
# tighter config: coingecko 50000 vs median{49050,49050}=49050 at 100 bps
chk("tightened 50000 vs 49050 @100bps rejected", deviation_ok(50000,49050,100), False)
# honest spread never rejected at 1000 bps
for p in (48900,49050,49200):
    others = [q for q in (48900,49050,49200) if q != p]
    chk(f"honest {p} vs median{others} accepted", deviation_ok(p, median_even_floor(others), 1000), True)

# --- staleness boundary (O6): fresh while age <= window ---
def is_fresh(submitted, current, window):
    if submitted > current:  # future-dated is never fresh (the M2 fix)
        return False
    return (current - submitted) <= window
chk("age == window is fresh", is_fresh(1000,1300,300), True)
chk("age == window+1 is stale", is_fresh(1000,1301,300), False)
chk("future-dated never fresh", is_fresh(99999999,1000,300), False)

# --- formatUSD ---
def fmt_usd(p):
    if p <= 0: return "n/a"
    return f"${p//SCALE}.{str(p%SCALE).zfill(6)}"
chk("formatUSD(49050)", fmt_usd(49050), "$0.049050")
chk("formatUSD(123456789)", fmt_usd(123456789), "$123.456789")
chk("formatUSD(1000000)", fmt_usd(1000000), "$1.000000")
chk("formatUSD(1)", fmt_usd(1), "$0.000001")
chk("formatUSD(0)", fmt_usd(0), "n/a")

# --- O19 consistent-subset fix: independently simulated --------------------
def consistent_subset(xs, bps):
    """Cull prices deviating > bps from the set's own median (one pass)."""
    if not xs:
        return xs
    anchor = median_even_floor(xs)
    return [p for p in xs if deviation_ok(p, anchor, bps)]

def publish(fresh, quorum=2, bps=1000):
    """Returns (published_median, included) or (None, 0) when frozen."""
    survivors = consistent_subset(fresh, bps)
    if len(survivors) < quorum:
        return None, 0
    return median_even_floor(survivors), len(survivors)

# the boundary of the cull: pairs >2x threshold apart cull BOTH
chk("pair 22.7% apart: both culled -> frozen", publish([48900,60000]), (None,0))
chk("pair 12.5% apart: both survive -> midpoint", publish([48900,55000]), (51950,2))
# attack replay (fresh sets in submission order, same-block so all fresh)
chk("attack step1: lone wild price -> frozen", publish([99200]), (None,0))
chk("attack step2: wild+honest -> frozen (was 74050 pre-fix)", publish([99200,48900]), (None,0))
chk("attack step3: wild+2 honest -> honest median", publish([99200,48900,49050]), (48975,2))
chk("disagreeing pair + 3rd siding low", publish([48900,60000,48950]), (48925,2))
chk("disagreeing pair + 3rd siding high", publish([48900,60000,59950]), (59975,2))
chk("all honest unchanged", publish([48900,49050,49200]), (49050,3))
chk("3-way spread, none agree -> frozen", publish([40000,48900,55000]), (None,0))
# step 4: attacker retry judged vs consistent subset of the OTHER sources
others_survivors = consistent_subset([48900,49050], 1000)
ref_step4 = median_even_floor(others_survivors)
chk("attack step4 reference = honest pair median", ref_step4, 48975)
chk("attack step4: retry 99200 rejected", deviation_ok(99200, ref_step4, 1000), False)
# the guard's reference must NOT anchor on a stored poison value:
# others = {wild 99200, honest 48900} -> inconsistent -> cull both -> no ref
chk("guard ref from wild+honest pair: culled to nothing", consistent_subset([99200,48900], 1000), [])

# --- M3 scenario tests: independently re-derived ----------------------------
# TestScenario_SourceDeath
chk("S1 act1: median of 3 healthy", publish([48900,49050,49200]), (49050,3))
chk("S1 act2: kucoin stale (age 301 > 300), pair median", publish([49050,49200]), (49125,2))
chk("S1 act2 guard: kraken 49050 vs published 49050 accepted", deviation_ok(49050, 49050, 1000), True)
chk("S1 act2 guard: coingecko 49200 vs published 49050 accepted (30bps)", deviation_ok(49200, 49050, 1000), True)
chk("S1 act3 guard: coingecko 49200 vs published 49125 accepted (15bps)", deviation_ok(49200, 49125, 1000), True)
chk("S1 act4 guard: kucoin 48900 vs published 49125 accepted (45bps)", deviation_ok(48900, 49125, 1000), True)
chk("S1 act4: full recovery median", publish([48900,49050,49200]), (49050,3))
# TestScenario_PoisonedSourceDuringOutage
chk("S2 act1: honest publication", publish([48900,49050,49200]), (49050,3))
chk("S2 act3: 99200 vs last-published 49050 rejected (10224bps)", deviation_ok(99200, 49050, 1000), False)
bps_att = abs(99200-49050)*10000//49050
chk("S2 act3: deviation is 10224 bps", bps_att, 10224)
chk("S2 act4 guard: kucoin 48900 vs published 49050 accepted (30bps)", deviation_ok(48900, 49050, 1000), True)
chk("S2 act4: honest pair republishes", publish([48900,49050]), (48975,2))
chk("S2 act5: 99200 vs consistent ref 48975 rejected", deviation_ok(99200, 48975, 1000), False)

print()
print("ALL EXPECTATIONS CONFIRMED INDEPENDENTLY" if all(checks) else "SOME EXPECTATIONS WRONG")
