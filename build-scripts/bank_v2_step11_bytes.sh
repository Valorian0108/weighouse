#!/usr/bin/env bash
# Count the bytes gnokey addpkg actually stores per package: every .gno file
# that is NOT a _test.gno (tests are not deployed). Storage fee on mainnet is
# 100 ugnot per stored byte (calibrated: m7 rehearsal 18039 bytes -> 1803900 ugnot).
set -uo pipefail
cd /mnt/c/Users/USER/weighhouse-mainnet/gfeed/contracts
count() {
  local dir="$1" total=0 n=0
  for f in "$dir"/*.gno; do
    case "$f" in *_test.gno) continue ;; esac
    local b; b=$(wc -c < "$f"); total=$((total + b)); n=$((n + 1))
    printf '   %8d  %s\n' "$b" "$(basename "$f")"
  done
  echo "   --------"
  printf '   %8d bytes across %d deployed files  =>  est storage fee %d ugnot (%.4f GNOT)\n' \
    "$total" "$n" "$((total * 100))" "$(echo "scale=4; $total*100/1000000" | bc)"
}
echo "== cdpmath/v0 =="; count p/cdpmath/v0
echo "== bank/v2 ==";    count r/bank/v2
echo STEP11_BYTES_DONE
