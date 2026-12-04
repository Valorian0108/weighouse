#!/usr/bin/env bash
# Authoritative on-chain probe: is tapster enabled on onyx right now? (M5 re-scan receipt #4)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g1wdkzlexhwjvltvzkfmexyrm6jf5syzrrg0ymzy"
echo "date: $(date '+%F %T %z')"
echo "gnokey: $(command -v gnokey || echo NOT_FOUND)"
echo "=== vm/qfile r/$NS/tapster/v0 ==="
gnokey query "vm/qfile" -data "gno.land/r/$NS/tapster/v0" -remote "$RPC" 2>&1 | head -5
echo "=== vm/qfile p/$NS/tapmath/v0 (GPAS passed 17:36Z) ==="
gnokey query "vm/qfile" -data "gno.land/p/$NS/tapmath/v0" -remote "$RPC" 2>&1 | head -5
echo "=== vm/qfile r/g1zt8w45.../tollgate/v2 (live control, must exist) ==="
gnokey query "vm/qfile" -data "gno.land/r/g1zt8w45ecxhlsdse7hd5gwr6xzcaxy9zsej6hl2/tollgate/v2" -remote "$RPC" 2>&1 | head -3
echo "=== vm/qrender tapster (if enabled) ==="
gnokey query "vm/qrender" -data "gno.land/r/$NS/tapster/v0:" -remote "$RPC" 2>&1 | head -10
echo "PROBE_DONE"
