#!/usr/bin/env bash
# M7.3 step 2: testing-stdlib surface + coin-handling test patterns.
set -u
G="$HOME/gno-src"

echo "=== A. locate the gno testing stdlib ==="
find "$G/gnovm" -type d -name "testing" 2>/dev/null | head -5

echo ""
echo "=== B. its exported funcs (SetRealm/SetHeight/OrigSend/coins/balance) ==="
for d in $(find "$G/gnovm" -type d -name "testing" 2>/dev/null | head -3); do
  ls "$d"
  grep -hn "^func [A-Z]\|^func (.*) [A-Z]" "$d"/*.gno "$d"/*.go 2>/dev/null | head -40
done

echo ""
echo "=== C. foo20 realm tests (token-hosting realm test template) ==="
ls "$G/examples/gno.land/r/demo/defi/foo20/"
sed -n '1,80p' "$G/examples/gno.land/r/demo/defi/foo20/foo20_test.gno" 2>/dev/null

echo ""
echo "=== D. dao treasury test: how are native coin balances credited? ==="
grep -rn "OrigSend\|SetCoins\|AddCoin\|Balance\|ugnot" "$G/examples/gno.land/r/gov/dao/treasury/test/v0/"*_test.gno 2>/dev/null | head -20

echo ""
echo "=== E. NewBanker / readonly banker exact API ==="
grep -n "func NewBanker\|func NewReadonlyBanker\|BankerTypeReadonly\|BankerTypeRealmSend\|BankerTypeRealmIssue\|BankerTypeOriginSend" "$G/gnovm/stdlibs/chain/banker/banker.gno" | head -15
