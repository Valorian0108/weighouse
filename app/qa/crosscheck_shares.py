# O43 layer 2 cross-check for the saver lane share math.
# Node runs the app's own module (app/src/lib/shares.js); Python recomputes the
# same formulas straight from the primary source
# (gfeed/contracts/p/lendmath/v0/shares.gno, read 2026-12-03):
#   SharesForDeposit:  ts==0 -> amount ; else amount*ts//sup
#   AmountForWithdraw: ts==0 -> panic(0 here) ; else shares*sup//ts
# plus live pool totals pulled from Onyx via vm/qeval at run time.
import base64
import json
import subprocess
import sys
import urllib.request

PKG = b"gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1."


def qeval(expr: str) -> list:
    body = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "abci_query",
        "params": {
            "path": "vm/qeval",
            "data": base64.b64encode(PKG + expr.encode()).decode(),
            "height": "0",
            "prove": False,
        },
    }
    req = urllib.request.Request(
        "https://rpc.onyx.testnets.gno.land:443/",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    d = json.load(urllib.request.urlopen(req))
    rb = d["result"]["response"]["ResponseBase"]
    assert not rb.get("Error"), rb.get("Log")
    txt = base64.b64decode(rb["Data"]).decode()
    return [int(x) for x in __import__("re").findall(r"^\((-?\d+) int64\)$", txt, __import__("re").M)]


def py_shares_for_deposit(a, ts, sup):
    if ts == 0:
        return a
    return a * ts // sup


def py_amount_for_withdraw(s, ts, sup):
    if ts == 0:
        return 0
    return s * sup // ts


snap = qeval("PoolSnapshot()")
ts, sup = snap[4], snap[0]
print(f"live pool from qeval: totalShares={ts} totalSupplied={sup}")

cases = [
    # (kind, a or shares, ts, sup)
    ("dep", 1, ts, sup),
    ("dep", 297986, ts, sup),
    ("dep", 1000000000, ts, sup),
    ("dep", 500000000, 1000000000, 1040000000),  # pool with interest accrued
    ("dep", 1, 0, 0),                            # genesis branch (protocol seed only)
    ("dep", 999999999, 1000000000, 1040000000),
    ("wd", ts, ts, sup),                         # full exit must be exact
    ("wd", 1, ts, sup),
    ("wd", 961538, 1000000000, 1040000000),      # dust case: pays a hair under
    ("wd", 500000000, 1000000000, 1040000000),
]

js_input = [{"kind": k, "n": n, "ts": t, "sup": s} for (k, n, t, s) in cases]
node_src = """
import { sharesForDeposit, amountForWithdraw } from './app/src/lib/shares.js';
import { readFileSync } from 'fs';
const cases = JSON.parse(readFileSync(0, 'utf8'));
const out = cases.map(c => c.kind === 'dep'
  ? Number(sharesForDeposit(BigInt(c.n), BigInt(c.ts), BigInt(c.sup)))
  : Number(amountForWithdraw(BigInt(c.n), BigInt(c.ts), BigInt(c.sup))));
console.log(JSON.stringify(out));
"""
p = subprocess.run(
    ["node", "--input-type=module", "-e", node_src],
    input=json.dumps(js_input),
    capture_output=True,
    text=True,
    cwd=".",
)
if p.returncode != 0:
    print("NODE FAILED:", p.stderr[:800])
    sys.exit(1)
js_out = json.loads(p.stdout.strip().splitlines()[-1])

fails = 0
for (k, n, t, s), js in zip(cases, js_out):
    py = py_shares_for_deposit(n, t, s) if k == "dep" else py_amount_for_withdraw(n, t, s)
    tag = f"{k} n={n} ts={t} sup={s}"
    if py != js:
        print(f"FAIL {tag}: python {py} vs js {js}")
        fails += 1
    else:
        print(f"ok   {tag}: {py}")

# round-trip property on the LIVE pool: withdrawing the shares a deposit minted
# returns at most the deposit and at least deposit-1 (floor dust bound)
for a in (1, 297986, 1000000000):
    sh = py_shares_for_deposit(a, ts, sup)
    back = py_amount_for_withdraw(sh, ts, sup)
    js_sh = js_out[cases.index(("dep", a, ts, sup))]
    if not (a - 1 <= back <= a) or sh != js_sh:
        print(f"FAIL roundtrip a={a}: shares {sh}/{js_sh} back {back}")
        fails += 1
    else:
        print(f"ok   roundtrip a={a}: mint {sh} shares, redeem {back} (dust <= 1)")

print("FAILURES:", fails)
if fails == 0:
    print("OK!")
sys.exit(1 if fails else 0)
