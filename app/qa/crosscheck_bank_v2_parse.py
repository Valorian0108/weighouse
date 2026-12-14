# Step 9 cross-check of the app's bank v2 parser (O43 layer 2 pattern).
# Node runs the app's own parseBankV2Render / parseInt64Tuple / parseTrailingBool
# (app/src/lib/onyx.js); Python re-parses the same fixtures with its own
# regexes, written from gfeed/contracts/r/bank/v2/render.gno and views.gno
# (primary sources, read 2026-12-14). Two parsers, one fixture set, zero
# shared code. Fixtures are real gnodev captures (bank_v2_step9_fixtures.sh):
#   gnodev-bank-v2-empty.txt          - fresh bank, no positions
#   gnodev-bank-v2-active.txt         - bob minted 10 WUSD on 1000 GNOT, saved 1
#   gnodev-bank-v2-paused.txt         - same state, owner pause engaged
#   gnodev-bank-v2-qeval-snapshot.txt - PoolSnapshot() raw qeval payload
#   gnodev-bank-v2-qeval-bob.txt      - five per-user views, fixed order:
#       DebtOf, CollateralOf, SaverSharesOf, SavingsBalanceOf, BalanceOf
# Success prints OK! per the house receipt rule; any diff exits 1.
import json
import os
import re
import subprocess
import sys
from decimal import Decimal
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, "fixtures")
ONYX_JS = Path(os.path.join(HERE, "..", "src", "lib", "onyx.js")).resolve().as_uri()

NAMES = {
    "empty": "gnodev-bank-v2-empty.txt",
    "active": "gnodev-bank-v2-active.txt",
    "paused": "gnodev-bank-v2-paused.txt",
}
SNAP = "gnodev-bank-v2-qeval-snapshot.txt"
BOB = "gnodev-bank-v2-qeval-bob.txt"


def load(name):
    path = os.path.join(FIX, name)
    if not os.path.exists(path):
        print(f"FATAL: fixture missing: {path}")
        print("run build-scripts/bank_v2_step9_fixtures.sh first")
        sys.exit(1)
    with open(path, encoding="utf-8") as f:
        return f.read()


def micro(s):
    return None if s is None else int(Decimal(s) * 1000000)


# --- independent python parse (own regexes, own choices) ---
def py_parse_v2(t):
    height = re.search(r"^chain height:\s*(\d+)", t, re.M)
    cust = re.search(r"^collateral:\s*GNOT, held at\s*(g1\w+)", t, re.M)
    oracle = re.search(r"^oracle:\s*(gno\.land/\S+)", t, re.M)
    pkey = re.search(r"^pause key:\s*(g1\w+)", t, re.M)
    status = re.search(r"^status:\s*(\S+)(.*)", t, re.M)
    debt = re.search(r"^total debt:\s*([0-9.]+) WUSD", t, re.M)
    pool = re.search(r"^pool WUSD:\s*([0-9.]+) WUSD", t, re.M)
    shares = re.search(r"^savings shares:\s*(\d+)", t, re.M)
    res_w = re.search(r"^reserve WUSD:\s*([0-9.]+) WUSD", t, re.M)
    res_g = re.search(r"^reserve GNOT:\s*([0-9.]+) GNOT", t, re.M)
    bad = re.search(r"^bad debt:\s*([0-9.]+) WUSD", t, re.M)
    coll = re.search(r"^collateral held:\s*([0-9.]+) GNOT", t, re.M)
    exist = re.search(r"^WUSD in existence:\s*([0-9.]+) WUSD", t, re.M)
    rows = re.findall(
        r"^\|\s*(g1\w+)\s*\|\s*([0-9.]+)\s*GNOT\s*\|\s*([0-9.]+)\s*WUSD\s*\|$", t, re.M)
    word = status.group(1) if status else None
    return {
        "chainHeight": int(height.group(1)) if height else None,
        "poolAddr": cust.group(1) if cust else None,
        "oraclePath": oracle.group(1) if oracle else None,
        "pauseKey": pkey.group(1) if pkey else None,
        "paused": (word == "PAUSED") if word else None,
        "statusText": (word + status.group(2)).strip() if status else None,
        "noPositions": bool(re.search(r"^\(no open positions\)", t, re.M)),
        "totals": {
            "totalDebtMicro": micro(debt.group(1) if debt else None),
            "poolWusdMicro": micro(pool.group(1) if pool else None),
            "totalShares": int(shares.group(1)) if shares else None,
            "reserveWusdMicro": micro(res_w.group(1) if res_w else None),
            "reserveGnotUgnot": micro(res_g.group(1) if res_g else None),
            "badDebtMicro": micro(bad.group(1) if bad else None),
            "collateralUgnot": micro(coll.group(1) if coll else None),
            "existenceMicro": micro(exist.group(1) if exist else None),
        },
        "positions": [
            {"addr": r[0], "collateral": r[1], "debt": r[2]} for r in rows
        ],
    }


def py_ints(t):
    return [int(x) for x in re.findall(r"\((-?\d+)\s+int64\)", t)]


def py_bool(t):
    m = re.search(r"\((true|false)\s+bool\)", t)
    return None if not m else m.group(1) == "true"


def flat(d, pre=""):
    out = {}
    for k, v in d.items():
        key = f"{pre}{k}"
        if isinstance(v, dict):
            out.update(flat(v, key + "."))
        elif isinstance(v, list):
            for i, item in enumerate(v):
                if isinstance(item, dict):
                    out.update(flat(item, f"{key}[{i}]."))
                else:
                    out[f"{key}[{i}]"] = item
            if not v:
                out[key + "[]"] = "empty"
        else:
            out[key] = v
    return out


texts = {k: load(v) for k, v in NAMES.items()}
snap_text = load(SNAP)
bob_text = load(BOB)

NODE_SRC = """
import { parseBankV2Render, parseInt64Tuple, parseTrailingBool } from '%s';
import { readFileSync } from 'fs';
const fix = JSON.parse(readFileSync(0, 'utf8'));
const out = { renders: {} };
for (const [k, text] of Object.entries(fix.renders)) out.renders[k] = parseBankV2Render(text);
out.snapshot = { ints: parseInt64Tuple(fix.snap), bool: parseTrailingBool(fix.snap) };
out.bob = parseInt64Tuple(fix.bob);
console.log(JSON.stringify(out));
""" % ONYX_JS

p = subprocess.run(
    ["node", "--input-type=module", "-e", NODE_SRC],
    input=json.dumps({"renders": texts, "snap": snap_text, "bob": bob_text}),
    capture_output=True,
    text=True,
)
if p.returncode != 0:
    print("NODE FAILED:", p.stderr[:1200])
    sys.exit(1)
js = json.loads(p.stdout.strip().splitlines()[-1])

fails = 0

# --- 1. agreement: both parsers, every fixture, field by field ---
for name in NAMES:
    py_flat = flat(py_parse_v2(texts[name]))
    js_flat = flat(js["renders"][name])
    keys = sorted(set(py_flat) | set(js_flat))
    diffs = [k for k in keys if py_flat.get(k, "<missing>") != js_flat.get(k, "<missing>")]
    if diffs:
        for k in diffs:
            print(f"FAIL {name}.{k}: python {py_flat.get(k)!r} vs js {js_flat.get(k)!r}")
        fails += len(diffs)
    else:
        print(f"ok   {name}: {len(keys)} fields agree")

if js["snapshot"]["ints"] != py_ints(snap_text):
    print(f"FAIL snapshot ints: {js['snapshot']['ints']} vs {py_ints(snap_text)}")
    fails += 1
else:
    print(f"ok   snapshot ints agree: {js['snapshot']['ints']}")
if js["snapshot"]["bool"] != py_bool(snap_text):
    print(f"FAIL snapshot bool: {js['snapshot']['bool']} vs {py_bool(snap_text)}")
    fails += 1
else:
    print(f"ok   snapshot bool agrees: {js['snapshot']['bool']}")
if js["bob"] != py_ints(bob_text):
    print(f"FAIL bob views: {js['bob']} vs {py_ints(bob_text)}")
    fails += 1
else:
    print(f"ok   bob views agree: {js['bob']}")

# --- 2. correctness: exact values pinned by the Step 8 accounting ---
a = py_parse_v2(texts["active"])
e = py_parse_v2(texts["empty"])
z = py_parse_v2(texts["paused"])

exact = [
    ("active debt", a["totals"]["totalDebtMicro"], 10100000),
    ("active pool", a["totals"]["poolWusdMicro"], 1000000),
    ("active shares", a["totals"]["totalShares"], 1000000),
    ("active reserve WUSD", a["totals"]["reserveWusdMicro"], 100000),
    ("active reserve GNOT", a["totals"]["reserveGnotUgnot"], 0),
    ("active bad debt", a["totals"]["badDebtMicro"], 0),
    ("active collateral", a["totals"]["collateralUgnot"], 1000000000),
    ("active existence", a["totals"]["existenceMicro"], 10100000),
    ("active paused", a["paused"], False),
    ("active status", a["statusText"], "OPEN"),
    ("active noPositions", a["noPositions"], False),
    ("active positions", len(a["positions"]), 1),
    ("active oracle path", a["oraclePath"],
     "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"),
    ("active pause key", a["pauseKey"], "g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"),
    ("empty debt", e["totals"]["totalDebtMicro"], 0),
    ("empty pool", e["totals"]["poolWusdMicro"], 0),
    ("empty shares", e["totals"]["totalShares"], 0),
    ("empty noPositions", e["noPositions"], True),
    ("empty positions", len(e["positions"]), 0),
    ("empty paused", e["paused"], False),
    ("paused flag", z["paused"], True),
    ("paused status", z["statusText"],
     "PAUSED (new risk stopped; repay and savings stay open)"),
    ("paused debt unchanged", z["totals"]["totalDebtMicro"], 10100000),
    ("paused positions", len(z["positions"]), 1),
    ("snapshot ints", py_ints(snap_text),
     [1000000000, 10100000, 1000000, 1000000, 100000, 0, 0]),
    ("snapshot bool", py_bool(snap_text), False),
    ("bob views", py_ints(bob_text),
     [10100000, 1000000000, 1000000, 1000000, 9000000]),
]
for label, got, want in exact:
    if got != want:
        print(f"FAIL pin {label}: got {got!r} want {want!r}")
        fails += 1
if a["positions"]:
    row = a["positions"][0]
    if not re.fullmatch(r"g1[a-z0-9]{38}", row["addr"] or ""):
        print(f"FAIL pin active row address shape: {row['addr']!r}")
        fails += 1
    if (row["collateral"], row["debt"]) != ("1000.000000", "10.100000"):
        print(f"FAIL pin active row values: {row!r}")
        fails += 1
if not re.fullmatch(r"g1[a-z0-9]{38}", a["poolAddr"] or ""):
    print(f"FAIL pin pool address shape: {a['poolAddr']!r}")
    fails += 1
print(f"exact pins: {len(exact) + 3} checked")

print("FAILURES:", fails)
if fails == 0:
    print("OK! the app's v2 parser and the independent Python parser agree on every fixture field, and every pinned value matches the Step 8 accounting")
sys.exit(1 if fails else 0)
