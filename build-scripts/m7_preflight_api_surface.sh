#!/usr/bin/env bash
# M7.1 preflight probe 1: API surface facts, from primary sources only.
# Q1: does v1.8.0 on disk know the chain/* import surface ale_lend used on Onyx?
# Q2: grc20 v0 canonical package - present? any receiver-hook/callback surface?
# Q3: what version does Onyx RPC report?
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/m7_preflight_api_surface.log"
{
echo "date: $(date '+%F %T %z')"
echo "gno-src version: $(cd ~/gno-src && git describe --tags 2>/dev/null || echo unknown)"

echo ""
echo "=== Q1a: stdlib namespaces in v1.8.0 ==="
ls ~/gno-src/gnovm/stdlibs/

echo ""
echo "=== Q1b: anything named chain/ under stdlibs? ==="
find ~/gno-src/gnovm/stdlibs -maxdepth 2 -iname "*chain*" | head -20
echo "(empty = v1.8.0 has no chain/* namespace; ale_lend's imports need a NEWER toolchain than our local source)"

echo ""
echo "=== Q1c: where are BankerTypeRealmSend / ChainHeight defined in v1.8.0? ==="
grep -rln "BankerTypeRealmSend" ~/gno-src/gnovm/stdlibs --include="*.go" | head -5
grep -rln "func ChainHeight" ~/gno-src/gnovm/stdlibs --include="*.go" | head -5

echo ""
echo "=== Q1d: 'realm' as a parameter type - any trace in v1.8.0 (gnovm pkg or docs)? ==="
grep -rln "cur realm" ~/gno-src/gnovm --include="*.go" | head -5
grep -rln "cur realm" ~/gno-src/examples 2>/dev/null | head -5
echo "(empty = new-style realm-handle signatures absent from v1.8.0)"

echo ""
echo "=== Q2a: grc20 v0 canonical package present? ==="
ls ~/gno-src/examples/gno.land/p/nt/grc20/v0/ 2>&1

echo ""
echo "=== Q2b: hook/callback/receive surface in grc20 v0? ==="
grep -in "hook\|callback\|onReceive\|receiver" ~/gno-src/examples/gno.land/p/nt/grc20/v0/*.gno | head -10
echo "(empty = plain transfer semantics, no arbitrary-code callback on receive)"

echo ""
echo "=== Q3: Onyx node version via RPC /status ==="
curl -sS -m 30 "https://rpc.onyx.testnets.gno.land:443/status" | head -c 800
echo ""
echo "PREFLIGHT1_DONE"
} 2>&1 | tee "$LOG"
