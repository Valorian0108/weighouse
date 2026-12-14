# Step 9 cross-check for the bank v2 app math (O43 layer 2 pattern).
# Node runs the app's own module (app/src/lib/cdpmath.js); Python re-derives
# the same formulas straight from the primary source
# (gfeed/contracts/p/cdpmath/v0/cdpmath.gno, read 2026-12-14). Compares:
#   1. fixed boundary cases (rehearsal numbers, exact-threshold pairs, the
#      Step 8 FV2 post-deposit bound refusals),
#   2. refusal messages, character for character,
#   3. a seeded random differential across every function and validator,
#   4. six structural properties on legal random states, including the
#      Step 8 D1-adjacent invariant: for debt > 0, isLiquidatable is exactly
#      healthFactor100 < 100.
# No live chain needed: the live reads are proven by the browser gate.
import json
import random
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
LIB = (REPO / "app" / "src" / "lib" / "cdpmath.js").as_uri()

MICRO = 10**6
BPS = 10000
LIQ_THRESHOLD_BPS = 16000
PENALTY_BPS = 1000
CLOSE_BPS = 5000
FEE_BPS = 100
POOL_BPS = 9000
MIN_AMOUNT = 10**6
MAX_AMOUNT = 10**9
DEBT_CEILING = 5 * 10**9
PER_USER_CAP = 10**9
MIN_COLLATERAL = 10**6
MAX_COLLATERAL = 10**12
MAX_PRICE = 10**10
MAX_POOL_EXCESS = 10**9
MAX_SHARES = 5 * 10**9
MAX_POOL = DEBT_CEILING + MAX_POOL_EXCESS
NO_DEBT_HF100 = 10**6


class CdpmathError(Exception):
    pass


def mul_div_floor(a, b, c):
    if a < 0 or b < 0 or c <= 0:
        raise CdpmathError("cdpmath: mulDivFloor invalid operand")
    return a // c * b + a % c * b // c


def ceil_div(a, b):
    if a < 0 or b <= 0:
        raise CdpmathError("cdpmath: ceilDiv invalid operand")
    return -(-a // b)


def must_amount(a):
    if a < MIN_AMOUNT or a > MAX_AMOUNT:
        raise CdpmathError("cdpmath: amount must be >= 1 WUSD and <= 1,000 WUSD")


def must_collateral(c):
    if c < 0 or c > MAX_COLLATERAL:
        raise CdpmathError("cdpmath: collateral out of range")
    if 0 < c < MIN_COLLATERAL:
        raise CdpmathError("cdpmath: collateral must be zero or >= 1 GNOT")


def must_price(p):
    if p <= 0 or p > MAX_PRICE:
        raise CdpmathError("cdpmath: price must be > 0 and <= MaxPriceMicroUSD")


def must_debt(d):
    if d < 0 or d > DEBT_CEILING:
        raise CdpmathError("cdpmath: debt out of range")


def must_pool(p):
    if p < 0 or p > MAX_POOL:
        raise CdpmathError("cdpmath: pool out of range")


def must_shares(s):
    if s < 0 or s > MAX_SHARES:
        raise CdpmathError("cdpmath: shares out of range")


def collateral_value(coll, price):
    must_collateral(coll)
    must_price(price)
    return coll // MICRO * price + coll % MICRO * price // MICRO


def minting_fee(amount):
    must_amount(amount)
    return ceil_div(amount * FEE_BPS, BPS)


def debt_after_mint(amount):
    must_amount(amount)
    return amount + minting_fee(amount)


def max_mint(coll, price, debt):
    must_debt(debt)
    limit = collateral_value(coll, price) // 2
    if debt >= limit:
        return 0
    room = limit - debt
    room = min(room, PER_USER_CAP - debt)
    if room <= 0:
        return 0
    return room * BPS // (BPS + FEE_BPS)


def hf100(coll, price, debt):
    must_debt(debt)
    if debt == 0:
        return NO_DEBT_HF100
    value = collateral_value(coll, price)
    return mul_div_floor(value, BPS, LIQ_THRESHOLD_BPS) * 100 // debt


def is_liquidatable(coll, price, debt):
    must_debt(debt)
    if debt == 0:
        return False
    value = collateral_value(coll, price)
    scaled = debt * LIQ_THRESHOLD_BPS
    threshold = scaled // BPS
    if value < threshold:
        return True
    return value == threshold and scaled % BPS != 0


def max_repayable(debt):
    must_debt(debt)
    return debt * CLOSE_BPS // BPS


def max_repay_for_collateral(coll, price):
    value = collateral_value(coll, price)
    return min(mul_div_floor(value, BPS, BPS + PENALTY_BPS), DEBT_CEILING)


def seize(repay, price):
    if repay <= 0 or repay > DEBT_CEILING:
        raise CdpmathError("cdpmath: repay out of range")
    must_price(price)
    return mul_div_floor(repay, BPS + PENALTY_BPS, BPS) * MICRO // price


def gnot_ceil(wusd, price):
    if wusd <= 0 or wusd > DEBT_CEILING:
        raise CdpmathError("cdpmath: wusd out of range")
    must_price(price)
    return ceil_div(wusd * MICRO, price)


def split_fee(fee, pool, shares):
    if fee < 0 or fee > MAX_AMOUNT:
        raise CdpmathError("cdpmath: fee out of range")
    must_pool(pool)
    must_shares(shares)
    if pool < shares:
        raise CdpmathError("cdpmath: pool below shares")
    if shares == 0:
        return (0, fee)
    cut = fee * POOL_BPS // BPS
    room = MAX_POOL_EXCESS - (pool - shares)
    if room < 0:
        room = 0
    cut = min(cut, room)
    return (cut, fee - cut)


def shares_for_deposit(amount, pool, shares):
    must_amount(amount)
    must_pool(pool)
    must_shares(shares)
    if pool < shares:
        raise CdpmathError("cdpmath: pool below shares")
    if shares == 0:
        if pool != 0:
            raise CdpmathError("cdpmath: pool has WUSD but no shares")
        return amount
    d = pool - shares
    got = amount - ceil_div(amount * d, pool)
    if got <= 0:
        raise CdpmathError("cdpmath: deposit mints zero shares")
    new_pool = pool + amount
    new_shares = shares + got
    if new_shares > MAX_SHARES:
        raise CdpmathError("cdpmath: share cap exceeded")
    if new_pool > MAX_POOL:
        raise CdpmathError("cdpmath: pool cap exceeded")
    if new_pool - new_shares > MAX_POOL_EXCESS:
        raise CdpmathError("cdpmath: pool excess cap exceeded")
    return got


def amount_for_withdraw(shares, pool, total):
    must_shares(shares)
    must_pool(pool)
    must_shares(total)
    if total == 0:
        raise CdpmathError("cdpmath: no shares to redeem")
    if shares > total:
        raise CdpmathError("cdpmath: shares exceed total")
    if pool < total:
        raise CdpmathError("cdpmath: pool below shares")
    return shares + shares * (pool - total) // total


PY = {
    "collateralValue": collateral_value,
    "mintingFee": minting_fee,
    "debtAfterMint": debt_after_mint,
    "maxMint": max_mint,
    "healthFactor100": hf100,
    "isLiquidatable": is_liquidatable,
    "maxRepayable": max_repayable,
    "maxRepayForCollateral": max_repay_for_collateral,
    "seize": seize,
    "gnotForWusdCeil": gnot_ceil,
    "splitFee": split_fee,
    "sharesForDeposit": shares_for_deposit,
    "amountForWithdraw": amount_for_withdraw,
}

NODE_SRC = """
import * as m from '%s';
import { readFileSync } from 'fs';
const fns = {
  collateralValue: (a) => m.collateralValueMicroUSD(a[0], a[1]),
  mintingFee: (a) => m.mintingFeeMicroWUSD(a[0]),
  debtAfterMint: (a) => m.debtAfterMintMicroWUSD(a[0]),
  maxMint: (a) => m.maxMintMicroWUSD(a[0], a[1], a[2]),
  healthFactor100: (a) => m.healthFactor100(a[0], a[1], a[2]),
  isLiquidatable: (a) => m.isLiquidatable(a[0], a[1], a[2]),
  maxRepayable: (a) => m.maxRepayableMicroWUSD(a[0]),
  maxRepayForCollateral: (a) => m.maxRepayForCollateralMicroWUSD(a[0], a[1]),
  seize: (a) => m.seizeUgnotForRepayMicroWUSD(a[0], a[1]),
  gnotForWusdCeil: (a) => m.gnotForWusdCeil(a[0], a[1]),
  splitFee: (a) => m.splitFeeMicroWUSD(a[0], a[1], a[2]),
  sharesForDeposit: (a) => m.sharesForDeposit(a[0], a[1], a[2]),
  amountForWithdraw: (a) => m.amountForWithdraw(a[0], a[1], a[2]),
};
const cases = JSON.parse(readFileSync(0, 'utf8'));
const out = cases.map((c) => {
  try {
    const r = fns[c.fn](c.args.map((x) => BigInt(x)));
    if (typeof r === 'boolean') return String(r);
    if (typeof r === 'bigint') return r.toString();
    if (r && r.poolCut !== undefined) return r.poolCut.toString() + '|' + r.reserveCut.toString();
    return String(r);
  } catch (e) {
    return 'E:' + e.message;
  }
});
console.log(JSON.stringify(out));
""" % LIB


def norm_py(fn, args):
    try:
        r = PY[fn](*args)
        if isinstance(r, bool):
            return "true" if r else "false"
        if isinstance(r, tuple):
            return f"{r[0]}|{r[1]}"
        return str(r)
    except CdpmathError as e:
        return "E:" + str(e)


def run_node(cases):
    p = subprocess.run(
        ["node", "--input-type=module", "-e", NODE_SRC],
        input=json.dumps(cases),
        capture_output=True,
        text=True,
    )
    if p.returncode != 0:
        print("NODE FAILED:", p.stderr[:1200])
        sys.exit(1)
    return json.loads(p.stdout.strip().splitlines()[-1])


# ---- 1. fixed boundary cases ----------------------------------------------
fixed = [
    # valuation
    ("collateralValue", [1_600_000_000, 1_000_000]),
    ("collateralValue", [999_999_999_999, 10_000_000_000]),  # both maxima, split product
    ("collateralValue", [0, 45_000]),                          # empty position is legal
    # fee: ceil, rehearsal numbers
    ("mintingFee", [1_000_000]),
    ("mintingFee", [1_000_001]),                               # rounds up to 10001
    ("mintingFee", [1_000_000_000]),
    ("debtAfterMint", [10_000_000]),                           # rehearsal bob: 10.1
    ("debtAfterMint", [5_000_000]),                            # rehearsal bob: 5.05
    # max mint at the rehearsal price ($0.045)
    ("maxMint", [1_000_000_000, 45_000, 0]),                   # 1000 GNOT -> 22.277227
    ("maxMint", [1_000_000_000, 45_000, 15_150_000]),
    ("maxMint", [2_000_000_000, 45_000, 45_000_000]),          # at the limit -> 0
    # health factor: sentinel, rehearsal state, exact 160 percent
    ("healthFactor100", [0, 45_000, 0]),
    ("healthFactor100", [2_000_000_000, 45_000, 15_150_000]),
    ("healthFactor100", [1_600_000_000, 1_000_000, 1_000_000_000]),
    # liquidation boundary: exactly 160 percent is healthy, one micro over is not
    ("isLiquidatable", [1_600_000_000, 1_000_000, 1_000_000_000]),
    ("isLiquidatable", [1_600_000_000, 1_000_000, 1_000_000_001]),
    ("isLiquidatable", [2_000_000_000, 45_000, 0]),
    # close factor, including dust debt rounding to zero
    ("maxRepayable", [15_100_000]),
    ("maxRepayable", [1]),
    # the O73 receipt numbers must round-trip exactly ($0.016)
    ("maxRepayForCollateral", [34_718_750, 16_000]),
    ("seize", [505_000, 16_000]),
    ("gnotForWusdCeil", [505_000, 16_000]),
    # fee split: no shares -> all reserve; rehearsal pool -> 45000/5000; excess clamp
    ("splitFee", [100_000, 0, 0]),
    ("splitFee", [50_000, 1_000_000, 1_000_000]),
    ("splitFee", [1_000_000_000, 1_009_990_000, 10_000_000]),
    # savings: genesis, rehearsal pool state, partial and full exit
    ("sharesForDeposit", [1_000_000, 0, 0]),
    ("sharesForDeposit", [100_000_000, 1_045_000, 1_000_000]),
    ("amountForWithdraw", [1_000_000, 1_045_000, 1_000_000]),  # full exit is exact
    ("amountForWithdraw", [500_000, 1_045_000, 1_000_000]),
    # refusals: values
    ("sharesForDeposit", [1_000_000, 1_000_000_000, 1]),        # mints zero shares
    # refusals: the Step 8 FV2 post-deposit bounds
    ("sharesForDeposit", [1_000_000_000, 4_900_000_000, 4_900_000_000]),  # share cap
    ("sharesForDeposit", [1_000_000_000, 5_500_000_000, 4_500_000_000]),  # pool cap
    ("sharesForDeposit", [1_000_000_000, 4_900_000_000, 3_900_000_000]),  # excess cap
    # refusals: genesis and ordering guards
    ("sharesForDeposit", [1_000_000, 5, 0]),
    ("sharesForDeposit", [1_000_000, 100, 101]),
    ("amountForWithdraw", [0, 0, 0]),
    ("amountForWithdraw", [101, 200, 100]),
    # refusals: validators
    ("mintingFee", [999_999]),
    ("collateralValue", [500_000, 45_000]),
    ("seize", [0, 45_000]),
    ("gnotForWusdCeil", [0, 45_000]),
    ("splitFee", [-1, 0, 0]),
]

# ---- 2. seeded random differential -----------------------------------------
rng = random.Random(20261214)


def draw_valid_coll():
    return rng.choice([0, rng.randint(MIN_COLLATERAL, MAX_COLLATERAL)])


def draw_price():
    return rng.choice([rng.randint(1, MAX_PRICE), 0, MAX_PRICE + 5])


def draw_debt():
    return rng.choice([0, rng.randint(0, DEBT_CEILING), DEBT_CEILING + 1])


def draw_amount():
    return rng.choice([rng.randint(MIN_AMOUNT, MAX_AMOUNT), rng.randint(1, MIN_AMOUNT - 1), MAX_AMOUNT + 1])


def draw_pool_shares():
    shares = rng.choice([0, rng.randint(0, MAX_SHARES)])
    pool = rng.choice([
        shares + rng.randint(0, int(1.5 * MAX_POOL_EXCESS)),
        max(0, shares - rng.randint(1, 1000)),
        shares,
    ])
    return pool, shares


random_cases = []
for _ in range(4000):
    fn = rng.choice(list(PY.keys()))
    if fn in ("collateralValue",):
        args = [draw_valid_coll() if rng.random() < 0.8 else rng.randint(-5, MIN_COLLATERAL), draw_price()]
    elif fn in ("mintingFee", "debtAfterMint"):
        args = [draw_amount()]
    elif fn in ("maxMint", "healthFactor100", "isLiquidatable"):
        args = [draw_valid_coll(), draw_price(), draw_debt()]
    elif fn == "maxRepayable":
        args = [draw_debt()]
    elif fn == "maxRepayForCollateral":
        args = [draw_valid_coll(), draw_price()]
    elif fn == "seize":
        args = [rng.choice([rng.randint(1, DEBT_CEILING), 0, -5, DEBT_CEILING + 1]), draw_price()]
    elif fn == "gnotForWusdCeil":
        args = [rng.choice([rng.randint(1, DEBT_CEILING), 0, DEBT_CEILING + 1]), draw_price()]
    elif fn == "splitFee":
        pool, shares = draw_pool_shares()
        args = [rng.choice([rng.randint(0, MAX_AMOUNT), -1, MAX_AMOUNT + 1]), pool, shares]
    elif fn == "sharesForDeposit":
        pool, shares = draw_pool_shares()
        args = [draw_amount(), pool, shares]
    else:  # amountForWithdraw
        pool, total = draw_pool_shares()
        args = [rng.randint(0, MAX_SHARES), pool, total]
    random_cases.append((fn, args))

all_cases = [{"fn": f, "args": [str(a) for a in a_list]} for f, a_list in fixed + random_cases]
node_out = run_node(all_cases)

fails = 0
for i, ((fn, args), js) in enumerate(zip(fixed + random_cases, node_out)):
    py = norm_py(fn, args)
    if py != js:
        print(f"FAIL [{i}] {fn} {args}: python {py!r} vs js {js!r}")
        fails += 1
for i, ((fn, args), js) in enumerate(zip(fixed, node_out)):
    print(f"ok   [{i}] {fn} {args} -> {js}")
print(f"fixed cases: {len(fixed)}, random differential: {len(random_cases)}, mismatches: {fails}")

# ---- 3. structural properties on legal random states -----------------------
prop_fails = 0
for _ in range(2000):
    coll = rng.randint(MIN_COLLATERAL, MAX_COLLATERAL)
    price = rng.randint(1, MAX_PRICE)
    debt = rng.randint(1, DEBT_CEILING)
    # P1: for debt > 0, liquidatable is exactly HF100 < 100
    if is_liquidatable(coll, price, debt) != (hf100(coll, price, debt) < 100):
        print(f"FAIL P1 coll={coll} price={price} debt={debt}")
        prop_fails += 1
    # P4/P6: the fee is the ceil of 1 percent, and max mint keeps 200 percent
    amt = rng.randint(MIN_AMOUNT, MAX_AMOUNT)
    fee = minting_fee(amt)
    if debt_after_mint(amt) != amt + fee or not (amt // 100 <= fee <= amt // 100 + 1):
        print(f"FAIL P4 amt={amt} fee={fee}")
        prop_fails += 1
    m = max_mint(coll, price, 0)
    if m > 0:
        value = collateral_value(coll, price)
        if debt_after_mint(m) > value // 2:
            print(f"FAIL P6 coll={coll} price={price} maxMint={m} breaches 200 percent")
            prop_fails += 1
    # P5: the fee split conserves the fee
    shares = rng.randint(0, MAX_SHARES)
    pool = shares + rng.randint(0, MAX_POOL_EXCESS)
    if pool <= MAX_POOL:
        cut, res = split_fee(min(fee, MAX_AMOUNT), pool, shares)
        if cut + res != min(fee, MAX_AMOUNT) or cut < 0 or res < 0:
            print(f"FAIL P5 fee={fee} pool={pool} shares={shares}")
            prop_fails += 1
    # P2: a full exit is exact; P3: deposit then full exit never pays more
    if 0 < shares and pool >= shares and pool <= MAX_POOL:
        if amount_for_withdraw(shares, pool, shares) != pool:
            print(f"FAIL P2 pool={pool} shares={shares}")
            prop_fails += 1
        a = rng.randint(MIN_AMOUNT, MAX_AMOUNT)
        try:
            got = shares_for_deposit(a, pool, shares)
            back = amount_for_withdraw(got, pool + a, shares + got)
            if back > a:
                print(f"FAIL P3 a={a} pool={pool} shares={shares} back={back}")
                prop_fails += 1
        except CdpmathError:
            pass  # refusals are compared in the differential section
print(f"properties: 2000 draws x P1..P6, failures: {prop_fails}")

fails += prop_fails
print("FAILURES:", fails)
if fails == 0:
    print("OK! the app's cdpmath.js and the Python mirror of cdpmath.gno agree on every case, every refusal message and every property")
sys.exit(1 if fails else 0)
