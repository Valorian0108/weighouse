# The Waag app — independent cross-check of the JS bank parser (ledger O43 layer 2).
# Written separately from app/src/lib/onyx.js on purpose: two parsers, one fixture set,
# zero shared code. Success prints "OK!" per house receipt rule; any diff exits 1.
#
# Two fixtures, because the live chain sits FROZEN between feeder sessions and a frozen
# fixture can never exercise the ANSWERING branch:
#   1. fixtures/onyx-bank-qrender.json        — LIVE capture from Onyx, 2026-12-03 (frozen state)
#   2. fixtures/bank-answering-synthetic.txt  — SYNTHETIC, built strictly from the format
#      strings in gfeed/contracts/r/bank/v1/render.gno (answering state, incl. a LIQUIDATABLE row)
import base64, json, re, subprocess, sys, os
from decimal import Decimal

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.abspath(os.path.join(HERE, ".."))
LIVE = os.path.join(HERE, "fixtures", "onyx-bank-qrender.json")
SYNTH = os.path.join(HERE, "fixtures", "bank-answering-synthetic.txt")

raw = json.load(open(LIVE, encoding="utf-8"))
live_text = base64.b64decode(raw["result"]["response"]["ResponseBase"]["Data"]).decode("utf-8")
synth_text = open(SYNTH, encoding="utf-8").read()


def micro(s):
    return None if s is None else int(Decimal(s) * 1000000)


# --- independent python parse (own regexes, own choices) ---
def py_parse(t):
    height = re.search(r"^chain height: (\d+)", t, re.M)
    frozen = "*** FEED FROZEN ***" in t
    frozen_why = re.search(r"\*\*\* FEED FROZEN \*\*\* (.+)", t)
    ans = re.search(
        r"^status: ANSWERING at \$([0-9.]+) per GNOT \(published at height (\d+), (\d+) blocks ago\)",
        t, re.M)
    sup = re.search(r"^savings supplied: ([0-9.]+) WUSD", t, re.M)
    bor = re.search(r"^borrowed out:\s+([0-9.]+) WUSD", t, re.M)
    res = re.search(r"^protocol reserve: ([0-9.]+) WUSD", t, re.M)
    cash = re.search(r"^liquidity \(cash\): ([0-9.]+) WUSD", t, re.M)
    col = re.search(r"^GNOT collateral:\s+([0-9.]+) GNOT", t, re.M)
    counts = re.search(r"^savers: (\d+)\s+borrowers: (\d+)", t, re.M)
    rates = re.search(
        r"^utilization: ([0-9.]+%)\s+borrow APR now: ([0-9.]+%)\s+rate/block: (\d+) ppb", t, re.M)
    exist = re.search(r"^WUSD in existence: ([0-9.]+) WUSD", t, re.M)
    seed = re.search(r"^protocol seed: ([0-9.]+) WUSD", t, re.M)
    rows = re.findall(
        r"^\| (g1[a-z0-9]+) \| ([0-9.]+) GNOT \| ([0-9.]+) WUSD \| ([0-9.]+|no debt|n/a) \| (OK|LIQUIDATABLE|FROZEN) \|$",
        t, re.M)
    return {
        "chainHeight": int(height.group(1)) if height else None,
        "feedFrozen": frozen,
        "feedStatusText": frozen_why.group(1).strip() if (frozen and frozen_why) else ("ANSWERING" if not frozen else None),
        "feedPriceUsd": ans.group(1) if ans else None,
        "feedPriceAt": int(ans.group(2)) if ans else None,
        "feedAgeBlocks": int(ans.group(3)) if ans else None,
        "pool": {
            "suppliedMicro": micro(sup.group(1) if sup else None),
            "borrowedMicro": micro(bor.group(1) if bor else None),
            "reserveMicro": micro(res.group(1) if res else None),
            "cashMicro": micro(cash.group(1) if cash else None),
            "collateralMicroGnot": micro(col.group(1) if col else None),
            "existenceMicro": micro(exist.group(1) if exist else None),
            "seedMicro": micro(seed.group(1) if seed else None),
        },
        "savers": int(counts.group(1)) if counts else None,
        "borrowers": int(counts.group(2)) if counts else None,
        "utilizationPct": rates.group(1) if rates else None,
        "borrowAprPct": rates.group(2) if rates else None,
        "ratePerBlockPpb": int(rates.group(3)) if rates else None,
        "vaults": [
            {"addr": r[0], "collateral": r[1], "debt": r[2], "hf": r[3], "state": r[4]}
            for r in rows
        ],
    }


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
        else:
            out[key] = v
    return out


py_live = py_parse(live_text)
py_synth = py_parse(synth_text)

# --- js parse via node, same module the browser will import ---
node_code = (
    "import { parseBankRender } from './src/lib/onyx.js';"
    "import fs from 'fs';"
    "const raw = JSON.parse(fs.readFileSync('qa/fixtures/onyx-bank-qrender.json','utf8'));"
    "const live = Buffer.from(raw.result.response.ResponseBase.Data,'base64').toString('utf8');"
    "const synth = fs.readFileSync('qa/fixtures/bank-answering-synthetic.txt','utf8');"
    "console.log(JSON.stringify({ live: parseBankRender(live), synth: parseBankRender(synth) }));"
)
proc = subprocess.run(["node", "--input-type=module", "-e", node_code],
                      cwd=APP, capture_output=True, text=True)
if proc.returncode != 0:
    print("NODE FAILED:", proc.stderr[:800])
    sys.exit(1)
js = json.loads(proc.stdout.strip().splitlines()[-1])

failures = 0
for label, py, jsx in (("live-frozen", py_live, js["live"]), ("synthetic-answering", py_synth, js["synth"])):
    pf, jf = flat(py), flat(jsx)
    diffs = []
    for k in sorted(set(pf) | set(jf)):
        if pf.get(k) != jf.get(k):
            diffs.append(f"{k}: py={pf.get(k)!r} js={jf.get(k)!r}")
    print(f"[{label}] fields compared: {len(pf)}")
    if diffs:
        failures += 1
        print(f"[{label}] DIFF FOUND:")
        for d in diffs:
            print("  " + d)
    else:
        print(f"[{label}] parsers agree on every field")

print(f"live: height {py_live['chainHeight']}, frozen={py_live['feedFrozen']}, vaults {len(py_live['vaults'])}")
print(f"synth: height {py_synth['chainHeight']}, frozen={py_synth['feedFrozen']}, price ${py_synth['feedPriceUsd']}, vaults {len(py_synth['vaults'])} (states: {[v['state'] for v in py_synth['vaults']]})")
if failures:
    sys.exit(1)
print("OK!")
