#!/usr/bin/env bash
# v1 upgrade offline gates (ledger O24 candidate): ZERO chain writes.
#  0. repo oracle/v0 == exact pre-O23 snapshot on chain (git 0ad97f8)
#  1. oracle/v1 == O23 code (git 0e88897:v0) with ONLY path/version line diffs
#  2. demo/v1 == demo/v0 with ONLY oracle-path line diffs
#  3. fmt/lint on v1 dirs
#  4. gno test: oracle/v1 (O23 suite), oracle/v0, demo/v1, demo/v0, feedmath
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
FAILS=0

echo "=== 0. repo oracle/v0 == on-chain snapshot (0ad97f8) ==="
if git diff --exit-code 0ad97f8 -- contracts/r/oracle/v0 > /dev/null 2>&1; then
  echo "PASS: working tree oracle/v0 is byte-identical to 0ad97f8 (what Onyx runs)"
else
  echo "FAIL: oracle/v0 differs from the on-chain snapshot"; FAILS=$((FAILS+1))
  git diff 0ad97f8 -- contracts/r/oracle/v0 | head -20
fi

echo ""
echo "=== 1. oracle/v1 == O23 code (0e88897:v0), path diffs only ==="
ALLOWED="gnomod.toml oracle.gno render.gno"
for f in $(ls contracts/r/oracle/v1); do
  if ! git cat-file -e "0e88897:contracts/r/oracle/v0/$f" 2>/dev/null; then
    echo "FAIL: $f is new in v1 (not in O23 snapshot)"; FAILS=$((FAILS+1)); continue
  fi
  if git show "0e88897:contracts/r/oracle/v0/$f" | diff -q - "contracts/r/oracle/v1/$f" > /dev/null 2>&1; then
    echo "IDENTICAL: $f"
  else
    if ! printf '%s\n' $ALLOWED | grep -qx "$f"; then
      echo "FAIL: $f differs but is NOT in the allowed path-edit set"; FAILS=$((FAILS+1))
      git show "0e88897:contracts/r/oracle/v0/$f" | diff - "contracts/r/oracle/v1/$f" | head -10
      continue
    fi
    # every changed line must be a v0->v1 path or version-wording change
    BAD=$(git show "0e88897:contracts/r/oracle/v0/$f" | diff - "contracts/r/oracle/v1/$f" \
      | grep -E '^[<>]' | grep -vE 'v0|v1|version' | head -5)
    if [ -n "$BAD" ]; then
      echo "FAIL: $f has diffs beyond path/version lines:"; printf '%s\n' "$BAD"; FAILS=$((FAILS+1))
    else
      echo "PATH-EDIT ONLY: $f"
    fi
  fi
done

echo ""
echo "=== 2. demo/v1 == demo/v0 (HEAD), oracle-path diffs only ==="
for f in $(ls contracts/r/demo/v1); do
  if git show "HEAD:contracts/r/demo/v0/$f" | diff -q - "contracts/r/demo/v1/$f" > /dev/null 2>&1; then
    echo "IDENTICAL: $f"
  else
    BAD=$(git show "HEAD:contracts/r/demo/v0/$f" | diff - "contracts/r/demo/v1/$f" \
      | grep -E '^[<>]' | grep -vE 'oracle/v0|oracle/v1|demo/v0|demo/v1' | head -5)
    if [ -n "$BAD" ]; then
      echo "FAIL: $f has diffs beyond path lines:"; printf '%s\n' "$BAD"; FAILS=$((FAILS+1))
    else
      echo "PATH-EDIT ONLY: $f"
    fi
  fi
done

echo ""
echo "=== 3. fmt -diff v1 (must be empty) ==="
OUT=$(gno fmt -diff ./contracts/r/oracle/v1 2>&1; gno fmt -diff ./contracts/r/demo/v1 2>&1)
if [ -n "$OUT" ]; then echo "FAIL: fmt diffs:"; printf '%s\n' "$OUT" | head -20; FAILS=$((FAILS+1)); else echo "PASS: fmt clean"; fi

echo ""
echo "=== 3b. lint v1 ==="
LINT=$(gno lint ./contracts/r/oracle/v1 2>&1; gno lint ./contracts/r/demo/v1 2>&1)
if [ -n "$LINT" ]; then echo "LINT OUTPUT:"; printf '%s\n' "$LINT" | head -20; else echo "PASS: lint silent"; fi

echo ""
echo "=== 4. gno test (5 packages) ==="
run_suite() { # dir label
  local d="$1" label="$2" out p f
  out=$(gno test -v "./$d" 2>&1)
  p=$(printf '%s\n' "$out" | grep -c -- '--- PASS')
  f=$(printf '%s\n' "$out" | grep -c -- '--- FAIL')
  echo "$label: PASS=$p FAIL=$f"
  if [ "$f" != 0 ] || [ "$p" = 0 ]; then
    FAILS=$((FAILS+1)); printf '%s\n' "$out" | grep -B1 -A6 -- '--- FAIL' | head -40
  fi
}
run_suite contracts/r/oracle/v1 "oracle/v1 (O23 suite)"
run_suite contracts/r/oracle/v0 "oracle/v0 (restored pre-O23)"
run_suite contracts/r/demo/v1   "demo/v1"
run_suite contracts/r/demo/v0   "demo/v0"
run_suite contracts/p/feedmath/v0 "feedmath/v0"

echo ""
echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "ALL V1 GATES PASSED"; else echo "$FAILS GATE FAILURES"; fi
echo "=== DONE $(date -u +%FT%TZ) ==="
exit "$FAILS"
