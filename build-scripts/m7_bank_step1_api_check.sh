#!/usr/bin/env bash
# M7.3 step 1: verify test-mode + token APIs against v1.8.0 sources.
set -u
G="$HOME/gno-src"

echo "=== 1. testing stdlib surface (SetRealm/SetHeight/OrigSend/balance?) ==="
ls "$G/gnovm/stdlibs/testing/"
grep -n "^func " "$G/gnovm/stdlibs/testing/"*.go 2>/dev/null | head -40
grep -rn "^func " "$G/gnovm/stdlibs/testing/"*.gno 2>/dev/null | head -40

echo ""
echo "=== 2. does gno test auto-run init(cur realm)? realms with init AND tests ==="
grep -rln "func init(cur realm)" "$G/examples/gno.land/r/" | while read -r f; do
  d=$(dirname "$f")
  if ls "$d"/*_test.gno >/dev/null 2>&1; then echo "HAS-TESTS: $d"; fi
done | head -8

echo ""
echo "=== 3. NewToken exact signature ==="
grep -n "func NewToken" "$G/examples/gno.land/p/nt/grc20/v0/token.gno"
sed -n "$(grep -n 'func NewToken' "$G/examples/gno.land/p/nt/grc20/v0/token.gno" | cut -d: -f1),+12p" "$G/examples/gno.land/p/nt/grc20/v0/token.gno" | grep -E "func NewToken|return"

echo ""
echo "=== 4. banker read API (GetCoins/GetCoin) ==="
grep -n "func (b \*bankerBase) GetCoin\|func.*GetCoins\|func.*GetCoin(" "$G/gnovm/stdlibs/chain/banker/banker.gno"

echo ""
echo "=== 5. unsafe.OriginSend + Coins.AmountOf ==="
grep -rn "func OriginSend" "$G/gnovm/stdlibs/chain/runtime/unsafe/"*.gno | head -3
grep -n "func (coins Coins) AmountOf\|func (coins Coins) AmountOf(" "$G/gnovm/stdlibs/chain/coin.gno" 2>/dev/null || grep -rn "func.*AmountOf" "$G/gnovm/stdlibs/chain/"*.gno | head -3

echo ""
echo "=== 6. grc20 test harness: how do p/nt/grc20 tests set up realm+balances? ==="
sed -n '1,60p' "$G/examples/gno.land/p/nt/grc20/v0/token_test.gno" 2>/dev/null
