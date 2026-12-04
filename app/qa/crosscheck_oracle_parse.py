# The Waag app — independent cross-check of the JS oracle parser (ledger O43 layer 2).
# Written separately from app/src/lib/onyx.js on purpose: two parsers, one fixture,
# zero shared code. Success prints "OK!" per house receipt rule; any diff exits 1.
import base64, json, re, subprocess, sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.abspath(os.path.join(HERE, ".."))
FIX = os.path.join(HERE, "fixtures", "onyx-oracle-qrender.json")

raw = json.load(open(FIX, encoding="utf-8"))
data = raw["result"]["response"]["ResponseBase"]["Data"]
text = base64.b64decode(data).decode("utf-8")

# --- independent python parse (own regexes, own choices) ---
def py_parse(t):
    height = re.search(r"^chain height: (\d+)", t, re.M)
    median = re.search(r"published median: \$([0-9.]+)\s+\((\d+) raw\)", t)
    pub = re.search(r"published at height (\d+), (\d+) ago, from (\d+) source", t)
    status = re.search(r"GetPrice status:\s+([A-Z]+)", t)
    quorum = re.search(r"quorum:\s+(\d+) of (\d+) sources fresh", t)
    cfg = re.search(r"staleness (\d+) blocks \| deviation limit ([0-9.]+)% \| quorum (\d+)", t)
    rows = re.findall(
        r"^\| ([a-z]+) \| \$([0-9.]+) \| (\d+) \| (FRESH|STALE) \| (g1[a-z0-9]+) \| (\d+) \|$", t, re.M)
    return {
        "chainHeight": int(height.group(1)) if height else None,
        "medianUsd": median.group(1) if median else None,
        "medianRaw": int(median.group(2)) if median else None,
        "publishedAtHeight": int(pub.group(1)) if pub else None,
        "ageBlocks": int(pub.group(2)) if pub else None,
        "sourceCount": int(pub.group(3)) if pub else None,
        "getPriceStatus": status.group(1) if status else None,
        "quorumFresh": int(quorum.group(1)) if quorum else None,
        "quorumNeed": int(quorum.group(2)) if quorum else None,
        "stalenessBlocks": int(cfg.group(1)) if cfg else None,
        "deviationPct": cfg.group(2) if cfg else None,
        "sources": [
            {"source": r[0], "price": r[1], "ageBlocks": int(r[2]), "status": r[3],
             "key": r[4], "rejected": int(r[5])}
            for r in rows
        ],
    }

py = py_parse(text)

# --- js parse via node, same module the browser will import ---
node_code = (
    "import { parseOracleDashboard } from './src/lib/onyx.js';"
    "import fs from 'fs';"
    "const raw = JSON.parse(fs.readFileSync('qa/fixtures/onyx-oracle-qrender.json','utf8'));"
    "const text = Buffer.from(raw.result.response.ResponseBase.Data,'base64').toString('utf8');"
    "console.log(JSON.stringify(parseOracleDashboard(text)));"
)
proc = subprocess.run(["node", "--input-type=module", "-e", node_code],
                      cwd=APP, capture_output=True, text=True)
if proc.returncode != 0:
    print("NODE FAILED:", proc.stderr[:800])
    sys.exit(1)
js = json.loads(proc.stdout.strip().splitlines()[-1])

diffs = []
for k in py:
    if py[k] != js.get(k):
        diffs.append(f"{k}: py={py[k]!r} js={js.get(k)!r}")

print(f"fixture: {os.path.basename(FIX)}")
print(f"chain height {py['chainHeight']}, median ${py['medianUsd']}, status {py['getPriceStatus']}, sources {len(py['sources'])}")
if diffs:
    print("DIFF FOUND:")
    for d in diffs:
        print("  " + d)
    sys.exit(1)
print("parsers agree on every field")
print("OK!")
