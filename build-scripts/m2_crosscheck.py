#!/usr/bin/env python3
# Independent cross-check of every hardcoded expectation in the feedmath tests.
# Written from the SPEC formulas, not by reading the Gno code.
import sys

MAXPRICE = 10**14
BPS = 10000

fails = []

def chk(label, got, want):
    if got != want:
        fails.append(f"{label}: computed {got}, test table says {want}")

# --- median of 3 = middle value once sorted ---
def med3(a, b, c): return sorted([a, b, c])[1]
for a, b, c, want in [
    (1,2,3,2),(3,2,1,2),(2,1,3,2),(1,3,2,2),(3,1,2,2),
    (5,5,9,5),(5,9,9,9),(7,7,7,7),
    (49000,49100,999999999,49100),(1,49000,49100,49000),
    (48900,49050,49200,49050),(MAXPRICE,1,MAXPRICE,MAXPRICE),
]:
    chk(f"Median3({a},{b},{c})", med3(a,b,c), want)

# --- median of N: odd = middle, even = floor(avg of two middle) ---
def medn(xs):
    s = sorted(xs); n = len(s); m = n // 2
    return s[m] if n % 2 else s[m-1] + (s[m]-s[m-1])//2
for xs, want in [
    ([42],42),([1,2],1),([2,4],3),([9,9],9),([3,1,2],2),
    ([1,2,3,4],2),([5,1,3,2,4],3),([9,9,9,1],9),([5,5,5],5),
    ([49000,49100,999999999],49100),
    ([MAXPRICE,MAXPRICE],MAXPRICE),([MAXPRICE-1,MAXPRICE],MAXPRICE-1),
]:
    chk(f"MedianN({xs})", medn(xs), want)

# --- deviation guard: diff*BPS <= bps*ref ---
def devok(c, r, bps): return abs(c-r)*BPS <= bps*r
REF = 10**6
for c, r, bps, want in [
    (REF,REF,1000,True),(1100000,REF,1000,True),(1100001,REF,1000,False),
    (900000,REF,1000,True),(899999,REF,1000,False),(1050000,REF,1000,True),
    (2000000,REF,1000,False),(REF,REF,0,True),(REF+1,REF,0,False),
    (REF+99,REF,1,True),(REF+100,REF,1,True),(REF+101,REF,1,False),
    (REF*2,REF,10000,True),(1,REF,10000,True),
    (48900,49050,1000,True),(49200,49050,1000,True),
    (99200,49050,1000,False),(4000,49050,1000,False),
]:
    chk(f"DeviationOK({c},{r},{bps})", devok(c,r,bps), want)

# --- DeviationBps = floor(diff*BPS/ref) ---
def devbps(c, r): return abs(c-r)*BPS//r
for c, r, want in [
    (REF,REF,0),(1100000,REF,1000),(900000,REF,1000),(1100001,REF,1000),
    (REF+100,REF,1),(REF+99,REF,0),(48900,49050,30),(99200,49050,10224),
]:
    chk(f"DeviationBps({c},{r})", devbps(c,r), want)

# --- the guard/report agreement invariants over the test list ---
R = 49050
for cand in [48000,48600,48900,49050,49200,49540,49541,53955,53956,99200]:
    ok, got = devok(cand,R,1000), devbps(cand,R)
    if ok and got > 1000:
        fails.append(f"agreement: accepted {cand} but reports {got} bps > limit")
    if (not ok) and got < 1000:
        fails.append(f"agreement: rejected {cand} but reports {got} bps < limit")
    print(f"  cand={cand} accepted={ok} reported_bps={got}")

# --- staleness: fresh iff 0 <= current-submitted <= window ---
def isfresh(s, c, w):
    return False if s > c else (c - s) <= w
NOW = 1390523
for s, c, w, want in [
    (NOW,NOW,300,True),(NOW-1,NOW,300,True),(NOW-300,NOW,300,True),
    (NOW-301,NOW,300,False),(NOW-1000000,NOW,300,False),
    (NOW,NOW,0,True),(NOW-1,NOW,0,False),(0,NOW,300,False),
    (NOW+1,NOW,300,False),(NOW+99999999,NOW,300,False),(0,0,300,True),
]:
    chk(f"IsFresh({s},{c},{w})", isfresh(s,c,w), want)

def blockage(s, c): return max(0, c - s)
for s, c, want in [(100,100,0),(100,400,300),(500,100,0),(99999999,100,0)]:
    chk(f"BlockAge({s},{c})", blockage(s,c), want)

# --- overflow headroom actually holds ---
chk("MaxPrice*BPS < int64max", (MAXPRICE-1)*BPS < 2**63-1, True)
print(f"  worst product = {(MAXPRICE-1)*BPS:.3e} vs int64 max {2**63-1:.3e}")

print()
if fails:
    print("MISMATCHES FOUND:")
    for f in fails: print("  -", f)
    sys.exit(1)
print("ALL EXPECTATIONS CONFIRMED INDEPENDENTLY")
