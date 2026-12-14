#!/usr/bin/env bash
# Build gnokey as a STATIC linux/amd64 binary (CGO_ENABLED=0) from the pinned
# gno v1.8.0 source tree, so the Railway image needs no glibc-matched base (the
# local WSL glibc is 2.43 / Ubuntu 26.04, which has no stable Docker base).
# If gnokey genuinely requires cgo this build fails and we fall back to building
# it inside the Dockerfile on debian:bookworm. Output: railway/bin/gnokey.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
OUT=/mnt/c/Users/USER/weighhouse-mainnet/railway/bin
mkdir -p "$OUT"
cd "$HOME/gno-src" || { echo "no gno-src"; exit 1; }
echo "=== gno tree ==="; git describe --tags 2>&1 | head -1; head -1 go.mod
echo "=== building static gnokey (CGO_ENABLED=0) ==="
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -o "$OUT/gnokey" ./gno.land/cmd/gnokey 2>&1 | tail -25
if [ -x "$OUT/gnokey" ]; then
  echo "=== built ==="; ls -la "$OUT/gnokey"; file "$OUT/gnokey" 2>/dev/null | head -1
  echo "=== static check (expect 'not a dynamic executable' or 'statically linked') ==="
  ldd "$OUT/gnokey" 2>&1 | head -3
  echo "=== smoke: gnokey runs in isolation ==="
  "$OUT/gnokey" 2>&1 | head -3
  echo STATIC_GNOKEY_OK
else
  echo "STATIC_GNOKEY_BUILD_FAILED (fall back to in-Dockerfile build)"
fi
echo GNOKEY_STATIC_BUILD_DONE
