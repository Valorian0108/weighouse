#!/usr/bin/env bash
# Re-scan probe: does tapster exist on onyx right now? Authoritative check via gnokey query.
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g1wdkzlexhwjvltvzkfmexyrm6jf5syzrrg0ymzy"
GNOKEY="$HOME/go/bin/gnokey"
if [ ! -x "$GNOKEY" ]; then GNOKEY="$(command -v gnokey || true)"; fi
echo "date: $(date '+%F %T %z')"
echo "gnokey: ${GNOKEY:-NOT FOUND}"
if [ -x "${GNOKEY:-/nonexistent}" ]; then
  echo "=== vm/qfile r/$NS/tapster/v0 ==="
  "$GNOKEY" query "vm/qfile" -data "gno.land/r/$NS/tapster/v0" -remote "$RPC" 2>&1 | head -8
  echo "=== vm/qrender r/$NS/tapster/v0 ==="
  "$GNOKEY" query "vm/qrender" -data "gno.land/r/$NS/tapster/v0:" -remote "$RPC" 2>&1 | head -25
  echo "=== vm/qfile r/$NS/lastcall/v0 ==="
  "$GNOKEY" query "vm/qfile" -data "gno.land/r/$NS/lastcall/v0" -remote "$RPC" 2>&1 | head -4
  echo "=== vm/qfile r/$NS/tab/v0 ==="
  "$GNOKEY" query "vm/qfile" -data "gno.land/r/$NS/tab/v0" -remote "$RPC" 2>&1 | head -4
  echo "=== vm/qfile p/$NS/tapmath/v0 ==="
  "$GNOKEY" query "vm/qfile" -data "gno.land/p/$NS/tapmath/v0" -remote "$RPC" 2>&1 | head -4
  echo "=== bank balance of deployer $NS ==="
  "$GNOKEY" query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -6
else
  echo "gnokey not available in this WSL home - falling back to curl RPC"
  echo "=== curl /abci_query vm/qfile tapster ==="
  curl -s --max-time 20 "$RPC/vm/qfile?path=gno.land/r/$NS/tapster/v0" | head -c 600
  echo ""
fi
echo "SCAN_TAPSTER_DONE"
