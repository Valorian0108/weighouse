#!/usr/bin/env bash
# Read-only prep for setting Railway secrets safely.
# 1) Is railway.exe callable from WSL interop? If yes, I can pipe mnemonics to
#    `railway.exe variable set KEY --stdin` entirely in bash (no PowerShell
#    encoding risk, mnemonic never printed).
# 2) Show the mnemonic-backup file FORMAT with every bip39 phrase MASKED, so I
#    can write a precise extractor for ONLY the three feeder keys (never alice).
set -uo pipefail
echo "=== railway.exe via WSL interop? ==="
if railway.exe --version >/dev/null 2>&1; then
  echo "railway.exe OK: $(railway.exe --version 2>&1 | head -1)"
else
  echo "railway.exe NOT callable from WSL (will use PowerShell pipe instead)"
fi
echo "=== backup file present? ==="
BK="/home/user_realz/gno_keys_MNEMONICS_backup.txt"
ls -la "$BK" 2>&1 | head -1
echo "=== redacted format (all 12+ word phrases masked) ==="
sed -E 's/[a-z]{3,8}( [a-z]{3,8}){11,}/[REDACTED-MNEMONIC]/g' "$BK" 2>&1 | head -80
echo RW_PREP_DONE
