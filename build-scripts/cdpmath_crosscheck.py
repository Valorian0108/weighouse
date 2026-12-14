#!/usr/bin/env python3
# O68 independent cross-check of the cdpmath gate.
#
# Written from BANK_V2_DESIGN_SPEC.md and the O64/O67 parameters, not by
# transcribing the Gno code. Python ints are unbounded, so the direct formulas
# below are exact ground truth; the split formulas mirror the overflow-safe
# arithmetic the Gno package is allowed to use, and the sweep asserts the two
# agree everywhere inside the declared caps.
#
# Three layers:
#   1. every hardcoded expectation in cdpmath_test.gno, recomputed here;
#   2. a differential sweep, exact vs bounded, over random legal operands;
#   3. accounting properties: fee conservation, mint room, share round trip.

import random
import sys

MICRO = 10**6
BPS = 10000
LIQ_THRESHOLD_BPS = 16000
PENALTY_BPS = 1000
CLOSE_BPS = 5000
FEE_BPS = 100
SAVINGS_BPS = 9000

MIN_AMOUNT = 1 * MICRO
MAX_AMOUNT = 1000 * MICRO
DEBT_CEILING = 5000 * MICRO
PER_USER_CAP = 1000 * MICRO
MIN_COLL = 1 * MICRO
MAX_COLL = 10**12
MAX_PRICE = 10**10
MAX_EXCESS = 1000 * MICRO
MAX_SHARES = 5000 * MICRO
MAX_POOL = DEBT_CEILING + MAX_EXCESS
NO_DEBT_HF = 1000000

fails = []


def eq(label, got, want):
    if got != want:
        fails.append(f"{label}: got {got}, want {want}")


def ok(label, cond):
    if not cond:
        fails.append(label)


def ceil_div(a, b):
    return -(-a // b)


# ---- exact (unbounded) formulas -------------------------------------------


def value(c, p):
    return c * p // MICRO


def fee(a):
    return ceil_div(a * FEE_BPS, BPS)


def debt_after(a):
    return a + fee(a)


def max_mint(c, p, debt):
    limit = value(c, p) // 2
    if debt >= limit:
        return 0
    room = min(limit - debt, PER_USER_CAP - debt)
    if room <= 0:
        return 0
    return room * BPS // (BPS + FEE_BPS)


def hf100(c, p, debt):
    if debt == 0:
        return NO_DEBT_HF
    return value(c, p) * BPS // LIQ_THRESHOLD_BPS * 100 // debt


def is_liq(c, p, debt):
    if debt == 0:
        return False
    return value(c, p) * BPS < debt * LIQ_THRESHOLD_BPS


def max_repay(debt):
    return debt * CLOSE_BPS // BPS


def max_repay_for_coll(c, p):
    return min(value(c, p) * BPS // (BPS + PENALTY_BPS), DEBT_CEILING)


def seize(repay, p):
    return repay * (BPS + PENALTY_BPS) // BPS * MICRO // p


def gnot_ceil(w, p):
    return ceil_div(w * MICRO, p)


def gnot_ceil_b(w, p):
    return (w * MICRO + p - 1) // p


def split_fee(f, pool, shares):
    if shares == 0:
        return 0, f
    room = max(0, MAX_EXCESS - (pool - shares))
    cut = min(f * SAVINGS_BPS // BPS, room)
    return cut, f - cut


def shares_for_deposit(a, pool, shares):
    if shares == 0:
        return a
    return a * shares // pool


def amount_for_withdraw(shares, pool, total):
    return shares * pool // total


# ---- bounded mirrors (what the Gno code must compute inside int64) --------


def value_b(c, p):
    return c // MICRO * p + c % MICRO * p // MICRO


def mul_div_floor(a, b, c):
    return a // c * b + a % c * b // c


def max_mint_b(c, p, debt):
    limit = value_b(c, p) // 2
    if debt >= limit:
        return 0
    room = min(limit - debt, PER_USER_CAP - debt)
    if room <= 0:
        return 0
    return room * BPS // (BPS + FEE_BPS)


def hf100_b(c, p, debt):
    if debt == 0:
        return NO_DEBT_HF
    return mul_div_floor(value_b(c, p), BPS, LIQ_THRESHOLD_BPS) * 100 // debt


def is_liq_b(c, p, debt):
    if debt == 0:
        return False
    v = value_b(c, p)
    scaled = debt * LIQ_THRESHOLD_BPS
    threshold = scaled // BPS
    if v < threshold:
        return True
    return v == threshold and scaled % BPS != 0


def max_repay_for_coll_b(c, p):
    repay = mul_div_floor(value_b(c, p), BPS, BPS + PENALTY_BPS)
    return min(repay, DEBT_CEILING)


def seize_b(repay, p):
    return mul_div_floor(repay, BPS + PENALTY_BPS, BPS) * MICRO // p


def split_fee_b(f, pool, shares):
    if shares == 0:
        return 0, f
    room = max(0, MAX_EXCESS - (pool - shares))
    cut = min(f * SAVINGS_BPS // BPS, room)
    return cut, f - cut


def shares_for_deposit_b(a, pool, shares):
    if shares == 0:
        return a
    d = pool - shares
    return a - ceil_div(a * d, pool)


def amount_for_withdraw_b(shares, pool, total):
    d = pool - total
    return shares + shares * d // total


# ---- 1. the test table ----------------------------------------------------

eq("value zero", value(0, 50000), 0)
eq("value 100 GNOT", value(100000000, 50000), 5000000)
eq("value fractional", value(1234567, 50000), 61728)
eq("value max", value(MAX_COLL, MAX_PRICE), 10**16)

eq("fee 1 WUSD", fee(1000000), 10000)
eq("fee 1000 WUSD", fee(10**9), 10000000)
eq("fee 1000001", fee(1000001), 10001)
eq("fee 1000099", fee(1000099), 10001)
eq("fee 1000100", fee(1000100), 10001)
eq("debt 1 WUSD", debt_after(1000000), 1010000)
eq("debt 1000 WUSD", debt_after(10**9), 1010000000)
eq("debt 1000001", debt_after(1000001), 1010002)

eq("mint boundary", max_mint(100000000, 50000, 0), 2475247)
eq("debt at boundary", debt_after(2475247), 2500000)
eq("debt one over", debt_after(2475248), 2500001)
eq("mint with debt", max_mint(100000000, 50000, 2000000), 495049)
eq("mint at limit", max_mint(100000000, 50000, 2500000), 0)
eq("mint over limit", max_mint(100000000, 50000, 2500001), 0)
eq("mint no collateral", max_mint(0, 50000, 0), 0)
eq("mint user cap", max_mint(MAX_COLL, MAX_PRICE, 0), 990099009)
eq("mint user cap debt", debt_after(990099009), 1000000000)

eq("hf no debt", hf100(100000000, 50000, 0), NO_DEBT_HF)
eq("hf 200 percent", hf100(100000000, 50000, 2500000), 125)
eq("hf 160 percent", hf100(100000000, 50000, 3125000), 100)
eq("hf one micro below", hf100(100000000, 50000, 3125001), 99)
eq("hf max", hf100(MAX_COLL, MAX_PRICE, 1000000), 625000000000)

ok("liq zero debt", not is_liq(100000000, 50000, 0))
ok("liq 200 percent", not is_liq(100000000, 50000, 2500000))
ok("liq exact 160", not is_liq(100000000, 50000, 3125000))
ok("liq one micro over", is_liq(100000000, 50000, 3125001))
ok("liq 100 percent", is_liq(100000000, 50000, 5000000))
ok("liq remainder branch", is_liq(MIN_COLL, 1, 1))
eq("liq remainder value", value(MIN_COLL, 1), 1)

eq("repay half", max_repay(2500000), 1250000)
eq("repay one micro", max_repay(1), 0)
eq("repay collateral cap", max_repay_for_coll(100000000, 50000), 4545454)
eq("repay no collateral", max_repay_for_coll(0, 50000), 0)
eq("repay ceiling clamp", max_repay_for_coll(MAX_COLL, MAX_PRICE), DEBT_CEILING)

eq("seize 1.25", seize(1250000, 50000), 27500000)
eq("seize 2.5", seize(2500000, 50000), 55000000)
eq("seize one micro", seize(1, 1), 1000000)
eq("gnot 2.5", gnot_ceil(2500000, 50000), 50000000)
eq("gnot one micro", gnot_ceil(1, 3), 333334)
eq("gnot ceiling", gnot_ceil(DEBT_CEILING, 1), 5000000000000000)

eq("split no savers", split_fee(10000000, 0, 0), (0, 10000000))
eq("split 90 10", split_fee(10000000, 1000000, 1000000), (9000000, 1000000))
eq("split one micro", split_fee(1, 1000000, 1000000), (0, 1))
eq("split capped", split_fee(10000000, MAX_POOL, MAX_SHARES), (0, 10000000))
eq("split cap room", split_fee(10000000, MAX_POOL - 1, MAX_SHARES), (1, 9999999))

eq("shares first", shares_for_deposit(1000000, 0, 0), 1000000)
eq("shares after fees", shares_for_deposit(1000000, 1010000, 1000000), 990099)
eq("withdraw partial", amount_for_withdraw(990099, 1010000, 1000000), 999999)
eq("withdraw full", amount_for_withdraw(1000000, 1010000, 1000000), 1010000)
eq("withdraw zero", amount_for_withdraw(0, 1000000, 1000000), 0)
eq("max pool full exit", amount_for_withdraw(MAX_SHARES, MAX_POOL, MAX_SHARES), MAX_POOL)

# ---- 2. differential sweep ------------------------------------------------

rng = random.Random(20261213)
SWEEP = 4000

for i in range(SWEEP):
    c = 0 if rng.random() < 0.05 else rng.randint(MIN_COLL, MAX_COLL)
    p = rng.randint(1, MAX_PRICE)
    debt = rng.randint(0, DEBT_CEILING)

    eq(f"sweep {i} value", value_b(c, p), value(c, p))
    eq(f"sweep {i} hf", hf100_b(c, p, debt), hf100(c, p, debt))
    eq(f"sweep {i} liq", is_liq_b(c, p, debt), is_liq(c, p, debt))
    eq(f"sweep {i} max_mint", max_mint_b(c, p, debt), max_mint(c, p, debt))
    eq(f"sweep {i} repay", max_repay(debt), debt * CLOSE_BPS // BPS)
    eq(f"sweep {i} repay_coll", max_repay_for_coll_b(c, p), max_repay_for_coll(c, p))

for i in range(SWEEP):
    c = 0 if rng.random() < 0.05 else rng.randint(MIN_COLL, MAX_COLL)
    p = rng.randint(1, MAX_PRICE)
    repay = rng.randint(1, DEBT_CEILING)
    w = rng.randint(1, DEBT_CEILING)
    eq(f"seize sweep {i}", seize_b(repay, p), seize(repay, p))
    eq(f"gnot sweep {i}", gnot_ceil_b(w, p), gnot_ceil(w, p))
    eq(f"seize bound sweep {i}", seize_b(min(repay, max_repay_for_coll_b(c, p) or 1), p),
       seize(min(repay, max_repay_for_coll(c, p) or 1), p))

for i in range(SWEEP):
    shares = rng.randint(0, MAX_SHARES)
    pool = rng.randint(shares, MAX_POOL)
    amount = rng.randint(MIN_AMOUNT, PER_USER_CAP)
    f = rng.randint(0, MAX_AMOUNT)
    eq(f"split sweep {i}", split_fee_b(f, pool, shares), split_fee(f, pool, shares))
    got = shares_for_deposit_b(amount, pool, shares)
    want = shares_for_deposit(amount, pool, shares)
    eq(f"shares sweep {i}", got, want)
    if shares > 0 and want > 0 and shares + want <= MAX_SHARES:
        eq(f"withdraw sweep {i}", amount_for_withdraw_b(want, pool + amount, shares + want),
           amount_for_withdraw(want, pool + amount, shares + want))

# ---- 3. accounting properties --------------------------------------------

for i in range(SWEEP):
    shares = rng.randint(0, MAX_SHARES - 1)
    pool = rng.randint(shares, MAX_POOL)

    # Fee conservation: nothing is created or lost in the split.
    f = rng.randint(0, MAX_AMOUNT)
    cut, rest = split_fee(f, pool, shares)
    eq(f"fee conservation {i}", cut + rest, f)
    ok(f"fee nonnegative {i}", cut >= 0 and rest >= 0)

    # Mint room: the reported maximum books legal debt, and one more micro
    # would cross the room (unless the per-user cap already binds).
    c = rng.randint(MIN_COLL, MAX_COLL)
    p = rng.randint(1, MAX_PRICE)
    debt = rng.randint(0, DEBT_CEILING)
    m = max_mint(c, p, debt)
    if m > 0:
        room = min(value(c, p) // 2 - debt, PER_USER_CAP - debt)
        ok(f"mint fits {i}", debt_after(m) <= room)
        ok(f"mint maximal {i}", debt_after(m + 1) > room or m == PER_USER_CAP - debt)

    # Share round trip: a deposit never redeems for more than it paid. The
    # shares floor loses less than one share, worth at most the share price
    # pool/shares, and the final payout floor loses less than one micro.
    a = rng.randint(MIN_AMOUNT, PER_USER_CAP)
    sh = shares_for_deposit(a, pool, shares) if shares > 0 else a
    if sh > 0 and shares + sh <= MAX_SHARES:
        out = amount_for_withdraw(sh, pool + a, shares + sh)
        ok(f"deposit no free money {i}", out <= a)
        ok(f"deposit rounding {i}", a - out <= pool // shares + 1)

if fails:
    print(f"FAIL: {len(fails)} cross-check failures")
    for f in fails[:20]:
        print("  " + f)
    groups = {}
    for f in fails:
        key = f.rsplit(" ", 1)[0]
        groups[key] = groups.get(key, 0) + 1
    print("by property:")
    for key in sorted(groups, key=lambda k: -groups[k]):
        print(f"  {groups[key]:6d}  {key}")
    sys.exit(1)

print(f"OK! every cdpmath test expectation confirmed, {SWEEP * 3:,} random cases agree and the accounting properties hold")
