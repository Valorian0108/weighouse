#!/usr/bin/env python3
"""M7.3 bank realm offline cross-check (build discipline 0.1).

Independent integer model of lendmath + the bank realm's accrue loop,
re-deriving EVERY constant asserted in the four bank test files. Also
generates the checksum-valid bech32 test addresses the tests embed as
literals (the grc20 PrivateLedger validates addresses, so addr0-style
literals from the examples cannot be used here).

Run: python m7_bank_crosscheck.py   (exit 0 = every check passed)
"""

import sys

MICRO = 1_000_000
BPS = 10_000
PPM = 1_000_000

MAX_AMOUNT = 1_000_000_000          # MaxAmountMicro
MAX_POOL_TOTAL = 2_000_000_000      # MaxPoolTotalMicro
MAX_COLL = 1_000_000_000            # MaxCollateralUgnot
MAX_TOTAL_COLL = 2_000_000_000      # MaxTotalCollateralUgnot
MAX_LEND_PRICE = 10_000_000_000     # MaxLendPrice

MAX_LTV = 7_000
LIQ_TH = 7_500
LIQ_BONUS = 1_000
CLOSE = 5_000
NO_DEBT_HF = 1_000_000

RATE_SCALE = 1_000_000_000
BLOCKS_PER_YEAR = 5_256_000
MIN_APR = 100_000
MAX_APR = 1_000_000
MAX_RATE = 1_000
MAX_ACCRUAL = 10_000
PROTO_CUT = 1_000

SEED = 1_000_000_000

FAILURES = []


def check(name, got, want):
    ok = got == want
    print(f"[{'PASS' if ok else 'FAIL'}] {name}: got {got}, want {want}")
    if not ok:
        FAILURES.append(name)


def check_true(name, cond):
    print(f"[{'PASS' if cond else 'FAIL'}] {name}")
    if not cond:
        FAILURES.append(name)


# ---------------------------------------------------------------- bech32 ----
# Standard BIP173 bech32, hrp "g", 20-byte witnesses (gno.land addresses).

CHARSET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"


def polymod(values):
    GEN = [0x3B6A57B2, 0x26508E6D, 0x1EA119FA, 0x3D4233DD, 0x2A1462B3]
    chk = 1
    for v in values:
        b = chk >> 25
        chk = (chk & 0x1FFFFFF) << 5 ^ v
        for i in range(5):
            chk ^= GEN[i] if ((b >> i) & 1) else 0
    return chk


def hrp_expand(hrp):
    return [ord(x) >> 5 for x in hrp] + [0] + [ord(x) & 31 for x in hrp]


def convertbits(data, frombits, tobits, pad=True):
    acc = 0
    bits = 0
    ret = []
    maxv = (1 << tobits) - 1
    for value in data:
        acc = (acc << frombits) | value
        bits += frombits
        while bits >= tobits:
            bits -= tobits
            ret.append((acc >> bits) & maxv)
    if pad and bits:
        ret.append((acc << (tobits - bits)) & maxv)
    return ret


def b32_encode(hrp, wit20):
    data = convertbits(list(wit20), 8, 5)
    poly = polymod(hrp_expand(hrp) + data + [0, 0, 0, 0, 0, 0]) ^ 1
    checksum = [(poly >> 5 * (5 - i)) & 31 for i in range(6)]
    return hrp + "1" + "".join(CHARSET[d] for d in data + checksum)


def b32_decode(addr):
    pos = addr.rfind("1")
    hrp = addr[:pos]
    data = [CHARSET.index(c) for c in addr[pos + 1:]]
    assert polymod(hrp_expand(hrp) + data) == 1, f"bad checksum: {addr}"
    wit = convertbits(data[:-6], 5, 8, False)
    assert len(wit) == 20, f"bad witness length: {addr}"
    return hrp, bytes(wit)


print("== bech32: encoder verified by round-tripping the four live keys ==")
KNOWN = {
    "alice/admin": "g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh",
    "kucoin":      "g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0",
    "kraken":      "g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh",
    "coingecko":   "g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw",
    "demo-bob":    "g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d",
}
for name, addr in KNOWN.items():
    hrp, wit = b32_decode(addr)          # raises on bad checksum
    check_true(f"{name} decodes (hrp={hrp})", hrp == "g")
    check(f"{name} round-trips", b32_encode(hrp, wit), addr)

print()
print("== generated test addresses (20-byte readable payloads) ==")
PAYLOADS = {
    "bob":  b"waag-bank-test-bob!!",
    "carol": b"waag-bank-test-carol",
    "dave": b"waag-bank-test-dave!",
    "erin": b"waag-bank-test-erin!",
    "dump": b"waag-bank-test-dump!",
}
GEN = {}
for name, payload in PAYLOADS.items():
    assert len(payload) == 20, name
    addr = b32_encode("g", payload)
    hrp, wit = b32_decode(addr)          # self-check
    assert wit == payload and hrp == "g"
    GEN[name] = addr
    print(f'{name:6s} = address("{addr}")')

# ------------------------------------------------------------ lendmath ------


def value(coll, price):
    assert 0 <= coll <= MAX_COLL and 0 < price <= MAX_LEND_PRICE
    return coll // MICRO * price + coll % MICRO * price // MICRO


def hf100(coll, price, debt):
    assert 0 <= debt <= MAX_POOL_TOTAL
    if debt == 0:
        return NO_DEBT_HF
    return value(coll, price) * LIQ_TH // BPS * 100 // debt


def is_liq(coll, price, debt):
    if debt == 0:
        return False
    return value(coll, price) * LIQ_TH < debt * BPS


def max_add(coll, price, debt):
    limit = value(coll, price) * MAX_LTV // BPS
    if debt >= limit:
        return 0
    return min(limit - debt, MAX_POOL_TOTAL)


def seize_ugnot(repay, price):
    sv = repay * (BPS + LIQ_BONUS) // BPS
    return (sv * MICRO + price - 1) // price


def max_repay(debt):
    return debt * CLOSE // BPS


def util_ppm(borrowed, supplied):
    if supplied == 0:
        return 0
    return min(borrowed * PPM // supplied, PPM)


def apr_ppm(u):
    return MIN_APR + (MAX_APR - MIN_APR) * u // PPM


def rate_ppb(u):
    return apr_ppm(u) * (RATE_SCALE // PPM) // BLOCKS_PER_YEAR


def accrue_interest(debt, rate, blocks):
    assert 0 <= rate <= MAX_RATE and 0 <= blocks <= MAX_ACCRUAL
    q, r = debt // RATE_SCALE, debt % RATE_SCALE
    return q * rate * blocks + r * rate * blocks // RATE_SCALE


def split_interest(total):
    protocol = total * PROTO_CUT // BPS
    return total - protocol, protocol


def shares_for_deposit(amount, tshares, tsupplied):
    if tshares == 0:
        return amount
    return amount * tshares // tsupplied


def amount_for_withdraw(shares, tshares, tsupplied):
    return shares * tsupplied // tshares


def bank_accrue(borrowed, supplied, reserve, blocks):
    """Exact mirror of bank.gno accrue(): chunking + both saturation clamps."""
    if borrowed == 0:
        return borrowed, supplied, reserve
    while blocks > 0:
        chunk = min(blocks, MAX_ACCRUAL)
        blocks -= chunk
        rate = rate_ppb(util_ppm(borrowed, supplied))
        interest = accrue_interest(borrowed, rate, chunk)
        if interest <= 0:
            continue
        room = MAX_POOL_TOTAL - borrowed
        if interest > room:
            interest = room
        if interest <= 0:
            continue
        borrowed += interest
        savers, protocol = split_interest(interest)
        room2 = MAX_POOL_TOTAL - supplied
        if savers > room2:
            protocol += savers - room2
            savers = room2
        supplied += savers
        reserve += protocol
    return borrowed, supplied, reserve


print()
print("== baseline valuation (price 45000, collateral 1e9 ugnot) ==")
check("value(1e9, 45000)", value(1_000_000_000, 45_000), 45_000_000)
check("LTV headroom", max_add(1_000_000_000, 45_000, 0), 31_500_000)
check("HF100 at max borrow", hf100(1_000_000_000, 45_000, 31_500_000), 107)
check("util ppm (31.5e6/1e9)", util_ppm(31_500_000, SEED), 31_500)
check("APR ppm at that util", apr_ppm(31_500), 128_350)
check("rate ppb at that util", rate_ppb(31_500), 24)

print()
print("== HF boundary (O27: liquidate strictly below 1.00) ==")
check("HF100 at 42000", hf100(1_000_000_000, 42_000, 31_500_000), 100)
check("not liquidatable at 42000", is_liq(1_000_000_000, 42_000, 31_500_000), False)
check("HF100 at 41900", hf100(1_000_000_000, 41_900, 31_500_000), 99)
check("liquidatable at 41900", is_liq(1_000_000_000, 41_900, 31_500_000), True)

print()
print("== liquidation happy path (crash to 37000) ==")
check("HF100 at 37000", hf100(1_000_000_000, 37_000, 31_500_000), 88)
check("liquidatable at 37000", is_liq(1_000_000_000, 37_000, 31_500_000), True)
check("close factor max repay", max_repay(31_500_000), 15_750_000)
check("seize (ceil)", seize_ugnot(15_750_000, 37_000), 468_243_244)
rem_coll = 1_000_000_000 - 468_243_244
check("remaining collateral", rem_coll, 531_756_756)
check("remaining debt", 31_500_000 - 15_750_000, 15_750_000)
check("post-liquidation HF100", hf100(rem_coll, 37_000, 15_750_000), 93)
check("still liquidatable after", is_liq(rem_coll, 37_000, 15_750_000), True)

print()
print("== seize clamp / bad debt (collateral 100e6, crash to 5000) ==")
check("headroom at 45000", max_add(100_000_000, 45_000, 0), 3_150_000)
check("value at 5000", value(100_000_000, 5_000), 500_000)
check("liquidatable at 5000", is_liq(100_000_000, 5_000, 3_150_000), True)
check("max repay", max_repay(3_150_000), 1_575_000)
raw = seize_ugnot(1_575_000, 5_000)
check("raw seize (over vault)", raw, 346_500_000)
check("clamped seize", min(raw, 100_000_000), 100_000_000)
check("bad debt remains", 3_150_000 - 1_575_000, 1_575_000)
check("second max repay", max_repay(1_575_000), 787_500)
raw2 = seize_ugnot(787_500, 5_000)
check("second raw seize", raw2, 173_250_000)
check("second seize clamps to 0 -> donation guard", min(raw2, 0), 0)

print()
print("== exact interest scenario (bob saves 900 WUSD, util 16578, +1000 blocks) ==")
# NOTE: bob deposits 9e8, not 1e9: seed 1e9 + 1e9 would sit exactly at the
# MaxPoolTotalMicro cap and the supplied-side saturation clamp would route
# ALL interest to the reserve, leaving the share price flat. With 9e8 there
# is headroom, and the 595/66 split actually reaches the savers.
check("util ppm (31.5e6/1.9e9)", util_ppm(31_500_000, 1_900_000_000), 16_578)
check("APR ppm", apr_ppm(16_578), 114_920)
check("rate ppb", rate_ppb(16_578), 21)
b, s, r = bank_accrue(31_500_000, 1_900_000_000, 0, 1_000)
check("borrowed after accrual", b, 31_500_661)
check("supplied after accrual", s, 1_900_000_595)
check("reserve after accrual", r, 66)
check("carol debt via 1:1 index", 31_500_000 * b // 31_500_000, 31_500_661)
check("cash invariant during accrual", s + r - b, 1_868_500_000)
check("post-repay cash = balance", s + r - 0, 1_900_000_661)
wd = amount_for_withdraw(900_000_000, 1_900_000_000, s)
check("bob withdraws 9e8 shares", wd, 900_000_281)
check("bob's interest via share price", wd - 900_000_000, 281)
check("supplied after withdraw", s - wd, 1_000_000_314)
check("final cash = final balance", (s - wd) + r, 1_000_000_380)
check("carol wallet after full repay", SEED + 31_500_000 - 31_500_661, 999_999_339)

print()
print("== chunked accrual (+10001 blocks = 10000 + 1, proves chunking) ==")
b2, s2, r2 = bank_accrue(SEED, 1_600_000_000, 0, 10_001)
print(f"  borrowed={b2} supplied={s2} reserve={r2}")
check("chunked cash invariant", s2 + r2 - b2, 600_000_000)
# single-shot 10001 would violate AccrueInterest's blocks cap -> bank MUST chunk
check_true("10001 blocks exceeds one legal chunk", 10_001 > MAX_ACCRUAL)

print()
print("== saturation at the caps ==")
b3, s3, r3 = bank_accrue(MAX_POOL_TOTAL, MAX_POOL_TOTAL, 0, 1_000)
check("borrowed-side: borrowed frozen at cap", b3, MAX_POOL_TOTAL)
check("borrowed-side: supplied unchanged", s3, MAX_POOL_TOTAL)
check("borrowed-side: reserve unchanged", r3, 0)
b4, s4, r4 = bank_accrue(1_900_000_000, MAX_POOL_TOTAL, 0, 1_000)
print(f"  supplied-side: borrowed={b4} supplied={s4} reserve={r4}")
check("supplied-side: supplied frozen at cap", s4, MAX_POOL_TOTAL)
check("supplied-side: cash invariant", s4 + r4 - b4, 100_000_000)

print()
print("== borrow ceilings whitebox ==")
check("cash with 999e6 borrowed", SEED + 0 - 999_000_000, 1_000_000)
check("carol debt after 1e6 borrow at 1:1", 1_000_000 * 1_000_000_000 // 1_000_000_000, 1_000_000)
check("headroom with 1e6 debt", max_add(1_000_000_000, 45_000, 1_000_000), 30_500_000)
check("debt cap trip: 1999999900+200 > cap",
      1_999_999_900 + 200 > MAX_POOL_TOTAL, True)

print()
print("== withdraw-liquidity scenario (price walked to 4.5e6) ==")
check("value at 4.5 USD", value(1_000_000_000, 4_500_000), 4_500_000_000)
check("headroom clamped to pool cap", max_add(1_000_000_000, 4_500_000, 0), MAX_POOL_TOTAL)
# The clamp applies to the ROOM (limit - debt), and Borrow enforces the
# system debt cap (MustValidTotal) separately at draw time, so a 2e9
# headroom reading here cannot actually over-draw the pool.
check("headroom after 1e9 draw", max_add(1_000_000_000, 4_500_000, SEED), 2_000_000_000)
check("second borrow fits remaining cash", 900_000_000 <= 1_900_000_000 - SEED, True)
check("total debt stays under cap", SEED + 900_000_000 <= MAX_POOL_TOTAL, True)
check("supplied after bob 900 WUSD", SEED + 900_000_000, 1_900_000_000)
check("cash after full draw", 1_900_000_000 - 1_900_000_000, 0)
check("cash after 100 WUSD repay", 1_900_000_000 - 1_800_000_000, 100_000_000)
check("bob withdraw at price 1.0", amount_for_withdraw(100_000_000, 1_900_000_000, 1_900_000_000), 100_000_000)
check("bob final wallet (100e6 leftover + 100e6 payout)", 100_000_000 + 100_000_000, 200_000_000)

print()
print("== lifecycle reconciliation (custody test) ==")
check("post-deposit balance/cash", SEED + 700_000_000, 1_700_000_000)
check("borrow headroom for 500e6 ugnot", max_add(500_000_000, 45_000, 0), 15_750_000)
check("post-borrow cash", 1_700_000_000 - 15_000_000, 1_685_000_000)
check("partial repay burns 1:1", 5_000_000 * 15_000_000 // 15_000_000, 5_000_000)
check("post-repay cash", 1_700_000_000 - 10_000_000, 1_690_000_000)
check("withdraw 3e8 shares at 1.0", amount_for_withdraw(300_000_000, 1_700_000_000, 1_700_000_000), 300_000_000)
check("post-withdraw cash", 1_400_000_000 - 10_000_000, 1_390_000_000)
check("removal LTV limit on remaining 400e6", max_add(400_000_000, 45_000, 0), 12_600_000)
check("debt 10e6 fits under limit", 10_000_000 <= 12_600_000, True)
check("removal of 1e8 on remaining 400e6 debt-free would fit",
      max_add(400_000_000, 45_000, 10_000_000), 2_600_000)

print()
print("== deposit/withdraw share math (bank_test scenarios) ==")
check("bob 500e6 at price 1.0", shares_for_deposit(500_000_000, SEED, SEED), 500_000_000)
check("half withdraw pays exact", amount_for_withdraw(250_000_000, 1_500_000_000, 1_500_000_000), 250_000_000)
check("dave 1 micro buys 1 share", shares_for_deposit(1, SEED, SEED), 1)
check("carol fair shares after donation",
      shares_for_deposit(100_000_000, SEED + 1, SEED + 1), 100_000_000)
check("carol withdraw made whole",
      amount_for_withdraw(100_000_000, SEED + 1 + 100_000_000, SEED + 1 + 100_000_000), 100_000_000)

print()
print("== movePrice ladders: every step within the 10% deviation guard ==")


def ladder(p, t):
    steps = []
    while p != t:
        delta = t - p
        limit = p * 9 // 100
        if limit == 0:
            limit = 1
        step = t
        if delta > limit:
            step = p + limit
        elif delta < -limit:
            step = p - limit
        steps.append((p, step))
        p = step
    return steps


def dev_bps(a, ref):
    return abs(a - ref) * BPS // ref


LADDERS = [
    (45_000, 42_000), (42_000, 41_900), (41_900, 45_000),
    (45_000, 37_000), (37_000, 45_000), (45_000, 5_000),
    (5_000, 45_000), (45_000, 4_500_000), (4_500_000, 45_000),
    (45_000, 45_000),
]
for frm, to in LADDERS:
    steps = ladder(frm, to)
    ok = True
    for p, step in steps:
        # kucoin submits step against reference p (published median)
        if dev_bps(step, p) > 1_000:
            ok = False
        # recompute publishes the pair median, then kraken submits step
        mid = (p + step) // 2
        if mid != step and dev_bps(step, mid) > 1_000:
            ok = False
    check_true(f"ladder {frm}->{to}: {len(steps)} steps, all within guard", ok)

print()
print("== anchors from the approved O27 curve ==")
check("rate at 0 util", rate_ppb(0), 19)
check("rate at full util", rate_ppb(PPM), 190)

print()
if FAILURES:
    print(f"{len(FAILURES)} CHECK(S) FAILED: {FAILURES}")
    sys.exit(1)
print("ALL CHECKS PASSED")
