#!/usr/bin/env bash
# Prove the non-interactive gnokey recover-import protocol in an ISOLATED home,
# using a THROWAWAY key. Never touches the real keystore. This is the mechanism
# the Railway feeder entrypoint will rely on to recreate feeder keys from
# mnemonic secrets at container boot.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
TMPH="$(mktemp -d)"
PW="throwaway-test-pw"

echo "=== 1. create a throwaway key, capture its mnemonic ==="
# add prints the seed phrase to stdout when not -nobackup
CREATE_OUT="$(printf '%s\n%s\n' "$PW" "$PW" | gnokey add -home "$TMPH" -insecure-password-stdin throwaway 2>&1)"
printf '%s\n' "$CREATE_OUT" | sed -n '1,20p'
MNEM="$(printf '%s\n' "$CREATE_OUT" | grep -E '^[a-z]+( [a-z]+)+$' | head -1)"
ADDR="$(printf '%s\n' "$CREATE_OUT" | grep -oE 'g1[a-z0-9]{38}' | head -1)"
echo "captured addr: $ADDR"
echo "captured mnemonic word count: $(echo "$MNEM" | wc -w)"

echo; echo "=== 2. recover it into a SECOND isolated home, non-interactively ==="
TMPH2="$(mktemp -d)"
# Protocol under test: mnemonic via stdin, then password. Try the documented order.
REC_OUT="$(printf '%s\n%s\n%s\n' "$MNEM" "$PW" "$PW" | gnokey add -home "$TMPH2" -recover -insecure-password-stdin throwaway2 2>&1)"
printf '%s\n' "$REC_OUT" | sed -n '1,20p'

echo; echo "=== 3. does the recovered key match the original address? ==="
LIST_OUT="$(printf '%s\n' "$PW" | gnokey list -home "$TMPH2" 2>&1)"
printf '%s\n' "$LIST_OUT"
if grep -q "$ADDR" <<<"$LIST_OUT"; then
  echo "RECOVER_OK: recovered address matches original ($ADDR)"
else
  echo "RECOVER_MISMATCH: original $ADDR not found in recovered list"
fi

rm -rf "$TMPH" "$TMPH2"
echo GNOKEY_RECOVER_PROBE_DONE
