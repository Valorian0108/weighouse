#!/usr/bin/env bash
# Facts + local build for the Railway feeder image.
# 1) WSL OS + glibc version -> picks a runtime base image whose glibc is >= the
#    one gnokey was built against (glibc is backward compatible: newer runs older).
# 2) Build the feeder as a static Linux amd64 binary (CGO off -> no glibc dep),
#    so only gnokey needs a glibc-matched base.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
echo "=== WSL OS ==="; grep -E '^(NAME|VERSION)=' /etc/os-release 2>/dev/null
echo "=== glibc ==="; ldd --version 2>&1 | head -1
echo "=== gnokey binary ==="; ls -la "$(command -v gnokey)"; file "$(command -v gnokey)" 2>/dev/null | head -1
echo "=== build feeder (static linux/amd64) ==="
cd /mnt/c/Users/USER/weighhouse-mainnet/gfeed/bot || exit 1
OUT=/mnt/c/Users/USER/weighhouse-mainnet/railway/bin
mkdir -p "$OUT"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -o "$OUT/feeder" ./cmd/feeder 2>&1 | tail -15
if [ -x "$OUT/feeder" ]; then
  echo "built: $(ls -la "$OUT/feeder")"
  file "$OUT/feeder" 2>/dev/null | head -1
  echo "=== feeder static check (expect: not a dynamic executable) ==="
  ldd "$OUT/feeder" 2>&1 | head -3
else
  echo "FEEDER BUILD FAILED"
fi
echo RAILWAY_BUILD_FACTS_DONE
