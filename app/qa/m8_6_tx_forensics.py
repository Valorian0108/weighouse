#!/usr/bin/env python3
# M8.6 receipt forensics: reconstruct the session's tx hashes from the chain
# itself (read-only). Onyx has no tx_search, so scan the block windows the
# session ran in; a std.Tx amino blob carries the caller address and the
# called func name as plain bytes, so matching txs are identifiable without
# full amino decoding. Tx hash = base64(sha256(tx bytes)) = the form Adena
# and gnokey print. Then /tx verifies each and prints its events.
import base64
import hashlib
import json
import re
import sys
import urllib.request

RPC = "https://rpc.onyx.testnets.gno.land:443"
ADDR = b"g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
FUNCS = ["Faucet", "Deposit", "Withdraw", "AddCollateral", "Borrow",
         "Repay", "RemoveCollateral", "Liquidate"]
# session windows: phase A saver flows, phase B borrower flows (heights from
# the bracketing snapshots in m8_6_snapshots.log)
WINDOWS = [(1598565, 1598730), (1598892, 1598970), (1599700, 1599830)]


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "waag-qa"})
    for _ in range(4):
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.load(r)
        except Exception:
            pass
    return None


def block_txs(h):
    d = get(f"{RPC}/block?height={h}")
    if not d:
        return []
    return ((d.get("result") or {}).get("block") or {}).get("data", {}).get("txs") or []


def tx_info(raw):
    h64 = base64.b64encode(hashlib.sha256(raw).digest()).decode()
    funcs = [f for f in FUNCS if f.encode() in raw]
    # amounts travel as amino strings of digits near the func name
    nums = re.findall(rb"\x06(\d{4,12})\x00|\x06(\d{4,12})$", raw)
    flat = [a or b for a, b in nums]
    return h64, funcs, flat


found = []
for lo, hi in WINDOWS:
    for h in range(lo, hi + 1):
        for t in block_txs(h):
            raw = base64.b64decode(t)
            if ADDR not in raw:
                continue
            h64, funcs, nums = tx_info(raw)
            found.append((h, h64, funcs, [n.decode() for n in nums]))

print(f"matched {len(found)} txs from {ADDR}")
for h, h64, funcs, nums in found:
    print(f"height {h}  hash {h64}  funcs {funcs}  digit-strings {nums[:6]}")

# verify each through /tx and print the bank-relevant events
for h, h64, funcs, nums in found:
    hx = "0x" + base64.b64decode(h64).hex()
    d = get(f"{RPC}/tx?hash={hx}")
    r = (d or {}).get("result") or {}
    tr = r.get("tx_result") or {}
    rb = tr.get("ResponseBase") or {}
    evs = rb.get("Events") or []
    attrs = []
    for e in evs:
        for a in (e.get("attrs") or []):
            if a.get("key") in ("func", "value", "amount_micro_wusd", "shares",
                                "amount", "to", "from"):
                attrs.append(f"{a.get('key')}={a.get('value')}")
    verdict = "OK!" if r.get("height") and rb.get("Error") is None else "FAILED"
    print(f"VERIFY height {h} {h64} funcs={funcs} error={rb.get('Error')} "
          f"events={sorted({e.get('type') for e in evs if e.get('type')})} "
          f"attrs={attrs[:8]} {verdict}")
sys.exit(0)
