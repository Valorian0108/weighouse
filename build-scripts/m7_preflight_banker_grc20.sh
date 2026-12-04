#!/usr/bin/env bash
# M7.1 preflight 2: banker custody + grc20 mint/burn API, read from v1.8.0 primary sources.
# Nothing here spends anything; it is reading only. Receipt for §0.1 "verify before writing".
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/m7_preflight_banker_grc20.log"
{
echo "date: $(date '+%F %T %z')"

echo ""
echo "=== 1. chain/banker package surface (the .gno API file) ==="
ls ~/gno-src/gnovm/stdlibs/chain/banker/
echo "--- banker.gno ---"
cat ~/gno-src/gnovm/stdlibs/chain/banker/banker.gno 2>/dev/null || find ~/gno-src/gnovm/stdlibs/chain/banker -name "*.gno" -exec cat {} \;

echo ""
echo "=== 2. chain/runtime/unsafe surface (OriginSend lives here) ==="
ls ~/gno-src/gnovm/stdlibs/chain/runtime/unsafe/
find ~/gno-src/gnovm/stdlibs/chain/runtime/unsafe -name "*.gno" | head -3
grep -n "func OriginSend\|func OriginCall" ~/gno-src/gnovm/stdlibs/chain/runtime/unsafe/*.gno ~/gno-src/gnovm/stdlibs/chain/runtime/unsafe/*.go 2>/dev/null | head -6

echo ""
echo "=== 3. chain/runtime frame API (PrevRealm / IsUserCall / realm handles) ==="
grep -n "func PrevRealm\|func IsUserCall\|func Caller\|func ChainHeight\|func Previous" ~/gno-src/gnovm/stdlibs/chain/runtime/*.gno 2>/dev/null | head -12

echo ""
echo "=== 4. grc20 v0: token creation + mint/burn authority ==="
grep -n "func NewToken\|func (t \*Token) Mint\|func (t \*Token) Burn\|func (t \*Token) TotalSupply\|minter\|owner" ~/gno-src/examples/gno.land/p/nt/grc20/v0/token.gno | head -25

echo ""
echo "=== 5. grc20 v0: teller pattern (how realms hold/move token balances) ==="
grep -n "func NewTeller\|func RealmTeller\|func (t Teller)\|func (rt RealmTeller)\|type Teller\|type RealmTeller" ~/gno-src/examples/gno.land/p/nt/grc20/v0/tellers.gno | head -20

echo ""
echo "=== 6. who mints in the wild: canonical NewToken/Mint usage examples ==="
grep -rln "grc20.NewToken\|NewToken(" ~/gno-src/examples/gno.land/r 2>/dev/null | head -8
echo ""
echo "PREFLIGHT2_DONE"
} 2>&1 | tee "$LOG"
