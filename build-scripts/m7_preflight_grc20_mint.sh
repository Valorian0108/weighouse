#!/usr/bin/env bash
# M7.1 preflight 3: grc20 v0 mint/burn + teller exact signatures, canonical usage example.
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/m7_preflight_banker_grc20.log"
{
echo ""
echo "=== 7. grc20 v0 Mint/Burn exact signatures ==="
grep -n "func.*Mint\|func.*Burn" ~/gno-src/examples/gno.land/p/nt/grc20/v0/*.gno

echo ""
echo "=== 8. tellers.gno full function list ==="
grep -n "func " ~/gno-src/examples/gno.land/p/nt/grc20/v0/tellers.gno | head -30

echo ""
echo "=== 9. canonical mint usage: foo20.gno (first 60 lines) ==="
sed -n '1,60p' ~/gno-src/examples/gno.land/r/demo/defi/foo20/foo20.gno

echo ""
echo "=== 10. test20 (the filetest token) mint pattern ==="
sed -n '1,50p' ~/gno-src/examples/gno.land/r/tests/vm/test20/test20.gno
echo "PREFLIGHT3_DONE"
} 2>&1 | tee -a "$LOG"
