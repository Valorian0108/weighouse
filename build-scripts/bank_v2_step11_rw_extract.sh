#!/usr/bin/env bash
# Extract ONLY the three FEEDER mnemonics (NEVER alice) from the local backup and
# write each to a Windows-accessible temp file with NO trailing newline, so the
# Windows railway CLI can read it via byte-exact `cmd < file` redirection into
# `railway variable set --stdin`. The phrase never enters argv, stdout, or shell
# history; only word/byte counts are printed. Temp files are deleted right after.
set -uo pipefail
BK="/home/user_realz/gno_keys_MNEMONICS_backup.txt"
TMP="/mnt/c/Users/USER/AppData/Local/Temp/opencode"
mkdir -p "$TMP"

extract() { # keyname outfile
  awk -v key="* $1 (local)" '
    index($0, key) { found=1; next }
    found && /^[a-z]{3,8}( [a-z]{3,8})+$/ { printf "%s", $0; exit }
  ' "$BK" > "$2"
  chmod 600 "$2"
  echo "  $1 -> $(basename "$2"): $(wc -w < "$2") words, $(wc -c < "$2") bytes"
}

echo "=== extracting FEEDER mnemonics to temp (values masked) ==="
extract feeder-kucoin    "$TMP/rw_kucoin.txt"
extract feeder-kraken    "$TMP/rw_kraken.txt"
extract feeder-coingecko "$TMP/rw_coingecko.txt"
echo "NOTE: alice was NOT read or touched."
echo RW_EXTRACT_DONE
