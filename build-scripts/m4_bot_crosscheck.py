#!/usr/bin/env python3
"""Independent re-derivation of the M4 bot parser expectations.
Pure integer arithmetic, written from the recorded fixture bodies,
NOT by reading the Go code."""

def micro(s):
    """decimal string -> int64 micro-USD, truncating past 6dp"""
    s = s.strip()
    assert s and s[0] not in "+-", f"sign/empty must be rejected: {s!r}"
    assert "e" not in s and "E" not in s, f"scientific notation must be rejected: {s!r}"
    parts = s.split(".")
    assert len(parts) <= 2, f"multiple dots must be rejected: {s!r}"
    ip = parts[0]
    fp = (parts[1] if len(parts) == 2 else "")
    # Empty parts are allowed by spec: "" reads as 0 ("1." == "1", ".5" == "0.5");
    # the all-empty case "." collapses to 0 and dies on the range check below.
    assert (ip == "" or ip.isdigit()) and (fp == "" or fp.isdigit()), f"non-digits must be rejected: {s!r}"
    ip = ip or "0"
    fp = (fp + "000000")[:6]          # truncate, never round
    v = int(ip) * 1_000_000 + int(fp)
    assert 0 < v <= 100_000_000_000_000, f"out of range: {s!r} -> {v}"
    return v

# fixture expectations (bodies recorded live 2026-11-25):
#   kucoin data.price       = "0.04914"
#   kraken result.*.c[0]    = "0.049120000"
#   coingecko usd           = 0.04906778  (json.Number keeps literal text)
checks = []
def chk(label, got, want):
    ok = got == want
    checks.append(ok)
    print(("ok   " if ok else "WRONG") + f" {label}: got {got} want {want}")

chk("kucoin 0.04914", micro("0.04914"), 49140)
chk("kraken 0.049120000 (9dp trunc)", micro("0.049120000"), 49120)
chk("coingecko 0.04906778 (8dp trunc, not 49068)", micro("0.04906778"), 49067)
chk("rounding trap: 0.1234567891 truncates", micro("0.1234567891"), 123456)
chk("1.5 -> 1500000", micro("1.5"), 1500000)
chk(".5 -> 500000", micro(".5"), 500000)
chk("1. -> 1000000", micro("1."), 1000000)
chk("max allowed 100000000", micro("100000000"), 100_000_000_000_000)

# rejection cases must raise AssertionError
for bad in ["", "-1.5", "+1.5", "1e-4", "0", "100000001", "0.049usd", "1.2.3", "0.0000009"]:
    try:
        micro(bad)
        checks.append(False); print(f"WRONG {bad!r} should have been rejected")
    except AssertionError:
        checks.append(True); print(f"ok   {bad!r} rejected")

print()
print("ALL PARSER EXPECTATIONS CONFIRMED INDEPENDENTLY" if all(checks) else "SOME WRONG")
