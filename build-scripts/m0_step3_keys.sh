#!/usr/bin/env bash
# M0 step 3b: create the 4 dev keys non-interactively. DEV-ONLY, TESTNET-ONLY keys.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
BK="$HOME/gno_keys_MNEMONICS_backup.txt"
touch "$BK"; chmod 600 "$BK"
PW="dev-only-testnet"
for NAME in alice feeder-kucoin feeder-kraken feeder-coingecko; do
  if gnokey list 2>/dev/null | grep -q "(local) *$NAME "; then
    echo "SKIP: $NAME already exists"
  else
    echo "=== creating $NAME ==="
    printf '%s\n%s\n' "$PW" "$PW" | gnokey add "$NAME" -insecure-password-stdin >> "$BK" 2>&1 \
      && echo "OK: $NAME (mnemonic saved to $BK)" \
      || echo "FAIL: $NAME — see tail of $BK"; tail -2 "$BK"
  fi
done
echo "--- gnokey list ---"
gnokey list
echo "--- backup file perms ---"
ls -la "$BK"
