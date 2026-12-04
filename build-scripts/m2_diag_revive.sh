#!/usr/bin/env bash
echo "=== commondao/reentrancy_test.gno: recover() usage in a realm test ==="
sed -n '1,60p' "$HOME/gno-src/examples/gno.land/r/nt/commondao/v0/reentrancy_test.gno"
echo
echo "=== grc20reg_test.gno: recover() context ==="
grep -nB4 -A10 "recover()" "$HOME/gno-src/examples/gno.land/r/nt/grc20reg/v0/grc20reg_test.gno" | head -50
