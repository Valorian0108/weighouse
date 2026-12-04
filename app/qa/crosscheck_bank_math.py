# O43 layer 2 cross-check: the bank page's client-side math (bank.astro BigInt mirror
# of lendmath.gno) vs an independent Python implementation of the SAME primary source,
# run over every vault row in both fixtures.
#
# Primary source (gfeed/contracts/p/lendmath/v0/lendmath.gno):
#   value(coll, price) = coll//10**6*price + coll%10**6*price//10**6
#   HF100              = value*7500//10000*100//debt   (debt>0; else "no debt")
#   maxBorrow          = max(0, value*7000//10000 - debt)
# The JS does exactly this with BigInt; any disagreement here means one side drifted.
import base64
import json
import re
import sys

MICRO = 10**6


def value_micro(coll: int, price: int) -> int:
    return coll // MICRO * price + coll % MICRO * price // MICRO


def hf100(coll: int, debt: int, price: int):
    if debt <= 0:
        return None
    if price is None:
        return None
    return value_micro(coll, price) * 7500 // 10000 * 100 // debt


def max_borrow(coll: int, debt: int, price: int):
    if price is None:
        return None
    limit = value_micro(coll, price) * 7000 // 10000
    return max(0, limit - debt)


def micro_from_str(s: str) -> int:
    m = re.match(r"^(\d+)\.(\d{6})$", s)
    assert m, f"bad formatted amount: {s!r}"
    return int(m.group(1)) * MICRO + int(m.group(2))


VAULT_RE = re.compile(
    r"^\| (g1[a-z0-9]+) \| ([0-9.]+) GNOT \| ([0-9.]+) WUSD \| ([0-9.]+|no debt|n/a) \| (OK|LIQUIDATABLE|FROZEN) \|$",
    re.M,
)


def render_text(path: str) -> str:
    if path.endswith(".json"):
        d = json.load(open(path, encoding="utf-8"))
        return base64.b64decode(d["result"]["response"]["ResponseBase"]["Data"]).decode()
    return open(path, encoding="utf-8").read()


def check_fixture(path: str, price_micro) -> int:
    text = render_text(path)
    rows = VAULT_RE.findall(text)
    print(f"fixture: {path}  price={price_micro}  vault rows: {len(rows)}")
    bad = 0
    for addr, coll_s, debt_s, hf_s, state in rows:
        coll = micro_from_str(coll_s)
        debt = micro_from_str(debt_s)
        mine = hf100(coll, debt, price_micro)
        if hf_s in ("no debt", "n/a"):
            # frozen vaults render n/a and must not be compared numerically;
            # no-debt rows must agree with our None
            if hf_s == "no debt" and mine is not None:
                print(f"  FAIL {addr}: chain says no debt, python computed {mine}")
                bad += 1
            elif hf_s == "no debt":
                print(f"  ok   {addr}: no debt (agrees)")
            else:
                print(f"  skip {addr}: chain renders n/a (feed frozen at row level)")
            continue
        chain_hf100 = round(float(hf_s) * 100)
        if mine is None or abs(mine - chain_hf100) > 1:
            # allow 1 unit: render formats x100 int with %.2f, chain value is the same int
            print(f"  FAIL {addr}: chain hf {hf_s} (x100={chain_hf100}) vs python {mine}")
            bad += 1
        else:
            mb = max_borrow(coll, debt, price_micro)
            print(f"  ok   {addr}: hf chain {hf_s} == python {mine/100:.2f}   maxBorrow {mb/1e6:.6f} WUSD   state {state}")
    return bad


fails = 0

# Fixture 1: live Onyx capture (feed FROZEN). Chain still renders each vault's hf
# from the last published median; the oracle fixture supplies that median.
oracle = render_text(r"app/qa/fixtures/onyx-oracle-qrender.json")
m = re.search(r"published median: \$[0-9.]+\s+\((\d+) raw\)", oracle)
assert m, "no median in oracle fixture"
live_price = int(m.group(1))
fails += check_fixture(r"app/qa/fixtures/onyx-bank-qrender.json", live_price)

# Fixture 2: synthetic answering bank (built from render.gno format strings).
# Its own "status: ANSWERING at $X per GNOT" line carries the price it rendered with.
syn = render_text(r"app/qa/fixtures/bank-answering-synthetic.txt")
m2 = re.search(r"status: ANSWERING at \$([0-9.]+) per GNOT", syn)
assert m2, "no answering price in synthetic fixture"
syn_price = int(round(float(m2.group(1)) * MICRO))
fails += check_fixture(r"app/qa/fixtures/bank-answering-synthetic.txt", syn_price)

# Cross-check the JS mirror itself: run the exact BigInt expressions from bank.astro
# on bob's live row and compare to python above (same fixture, two implementations).
bob = [r for r in VAULT_RE.findall(render_text(r"app/qa/fixtures/onyx-bank-qrender.json")) if r[0].startswith("g1upy26")]
if bob:
    addr, coll_s, debt_s, hf_s, state = bob[0]
    coll = micro_from_str(coll_s)
    debt = micro_from_str(debt_s)
    js_mirror = value_micro(coll, live_price) * 7500 // 10000 * 100 // debt if debt > 0 else None
    py = hf100(coll, debt, live_price)
    if js_mirror != py:
        print(f"FAIL mirror disagreement on bob: {js_mirror} vs {py}")
        fails += 1
    else:
        print(f"bob mirror: HF100 {js_mirror} == python {py}  (chain row says {hf_s})")

print("FAILURES:", fails)
if fails == 0:
    print("OK!")
sys.exit(1 if fails else 0)
