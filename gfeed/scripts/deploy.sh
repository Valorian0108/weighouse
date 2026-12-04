#!/usr/bin/env bash
# deploy.sh — idempotent, ordered package deployer (ledger O16).
#
# Usage:
#   ./deploy.sh <local|onyx> <simulate|deploy>
#
#   simulate : run `-simulate only` dry runs for every not-yet-deployed
#              package and print gas/storage estimates. NEVER broadcasts.
#   deploy   : dry-run first (discipline #6), then broadcast for real.
#
# Idempotency: a package whose simulate output says "already exists" is
# skipped — so this script is safe to re-run after a partial deploy.
#
# Environment:
#   GNOKEY_PW  key password (default: dev-only-testnet — TESTNET KEYS ONLY)
#
# Deploy order matters (dependencies first). M1 ships only the throwaway
# counter; M2+ appends: p/<ns>/waag/feedmath/v0 -> r/<ns>/waag/oracle/v0 -> r/<ns>/waag/demo/v0
# (project name = "waag", NAME GATE O13 cleared 2026-11-27)
set -euo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="${GNOROOT:-$HOME/gno-src}"

CHAIN="${1:?usage: deploy.sh <local|onyx> <simulate|deploy>}"
MODE="${2:?usage: deploy.sh <local|onyx> <simulate|deploy>}"
PW="${GNOKEY_PW:-dev-only-testnet}"
SIGNER="alice"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
REPO="${GFEED_REPO:-$(cd "$(dirname "$0")/.." && pwd)}"

case "$CHAIN" in
  local) RPC="http://127.0.0.1:26657"; CHAINID="dev" ;;
  onyx)  RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1" ;;
  *) echo "unknown chain: $CHAIN"; exit 2 ;;
esac

# pkgpath|pkgdir|gas-fee-cap|fallback-gas-wanted  (deploy order = list order)
# Order is forced by imports (ledger O8): the pure math package first, then the
# realm that imports it, then the demo consumer (O14, appended 2026-11-27 after
# its offline gates went green at commit 6e9a689). Runbook precondition: the
# demo realm must only RENDER after oracle RegisterSource x3 (GetSources panics
# on a never-registered asset) — satisfied on Onyx since heights 1452576-80.
# fallback-gas-wanted is only used when simulate returns no suggestion; the
# simulate pass normally supplies the real number. gas-fee-cap is retuned for
# Onyx at M5 (local gnodev gas is ~free; Onyx charges the cap plus deposit).
PKGS=(
  "gno.land/p/$NS/waag/feedmath/v0|$REPO/contracts/p/feedmath/v0|3000000ugnot|45000000"
  "gno.land/r/$NS/waag/oracle/v0|$REPO/contracts/r/oracle/v0|3000000ugnot|120000000"
  "gno.land/r/$NS/waag/demo/v0|$REPO/contracts/r/demo/v0|3000000ugnot|90000000"
  # v1 = O23 self-heal upgrade (2026-11-28). Public realms are IMMUTABLE on
  # gno v1.8.0 (keeper.go checkRedeployPermission: in-place replace is PRIVATE
  # packages only), so the fix ships as a new version path. Repo v0 is kept at
  # the exact pre-O23 snapshot that lives on chain (commit 0ad97f8); v0 lines
  # above SKIP on Onyx and only ever deploy on fresh local chains.
  "gno.land/r/$NS/waag/oracle/v1|$REPO/contracts/r/oracle/v1|3000000ugnot|120000000"
  "gno.land/r/$NS/waag/demo/v1|$REPO/contracts/r/demo/v1|3000000ugnot|90000000"
  # M7.4 (2026-12-01): the bank money market. lendmath (pure math) first, then
  # the bank realm. On Onyx the oracle has been ANSWERING since heights
  # 1452576-80, and the bank survives even an empty oracle anyway
  # (assetRegistered probe + TestRenderBeforeRegistration), so the order is
  # belt-and-braces. SECURITY Part II signed 2026-12-01 before this line
  # existed; rehearsal run 6 proved this exact code end-to-end on gnodev.
  "gno.land/p/$NS/waag/lendmath/v0|$REPO/contracts/p/lendmath/v0|3000000ugnot|95000000"
  "gno.land/r/$NS/waag/bank/v1|$REPO/contracts/r/bank/v1|9000000ugnot|330000000"
)

GAS_MARGIN_PCT=10

# Onyx charges the gas-fee cap IN FULL and its block gas price is
# 1ugnot/1000gas (measured 2026-11-27, ledger O22 + §13). Fee formula:
# gw × 0.001 ugnot (chain min) × 1.25 margin = gw × 125 / 100000.
# The PKGS fee-cap column below is LOCAL only; onyx derives its fee here.
fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

echo "== deploy.sh: chain=$CHAIN ($CHAINID) mode=$MODE rpc=$RPC =="

deploy_one() {
  local pkgpath="$1" pkgdir="$2" gasfee="$3" fallback="$4"
  # Onyx: the simulate pass also needs a fee that respects the chain min;
  # derive it from the fallback gw (local keeps the PKGS cap column).
  local simfee="$gasfee"
  if [ "$CHAIN" = "onyx" ]; then simfee="$(fee_for_gw "$fallback")ugnot"; fi

  echo "-- [1/2] simulate: $pkgpath"
  local simout
  simout="$(printf '%s\n' "$PW" | gnokey maketx addpkg \
      -pkgpath "$pkgpath" -pkgdir "$pkgdir" \
      -gas-fee "$simfee" -gas-wanted "$fallback" \
      -simulate only \
      -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin "$SIGNER" 2>&1 || true)"

  if grep -q "already exists" <<<"$simout"; then
    echo "-- SKIP (already on chain): $pkgpath"
    return 0
  fi

  # Network-failure guard (learned live 2026-12-01, receipt
  # gfeed-runs/m74_onyx_deploy.log): Onyx RPC connection resets made an
  # ALREADY-DEPLOYED package's simulate lose its "already exists" text, and
  # the script nearly broadcast a redundant redeploy. Rule: a simulate that
  # shows an RPC/network failure and produced NO usable result (no GAS USED,
  # no already-exists) is an infrastructure failure - abort the whole run,
  # never broadcast on top of it.
  if grep -qE "unable to call RPC method|connection reset|i/o timeout|EOF" <<<"$simout" \
     && ! grep -qE "GAS USED|already exists" <<<"$simout"; then
    echo "-- FATAL: RPC/network failure during simulate of $pkgpath."
    echo "-- Refusing to broadcast. Re-run when the RPC is healthy (idempotent)."
    exit 3
  fi

  # use gnokey's own suggested gas (used + margin) when present
  local suggested
  suggested="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
  if [ -z "$suggested" ]; then
    suggested="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
  fi
  local gw="${suggested:-$fallback}"
  # Guard: a failed simulate (e.g. gnodev lazy-loading an import on first
  # touch, which can surface as a spurious UnauthorizedError) yields no
  # suggested value OR a poisoned "suggested ...: 0" (seen live in the M7.3
  # rehearsal runs 2-3, receipt gfeed-runs/m7_bank_gnodev_rehearsal.log).
  # Reject empty/non-numeric/absurdly-small (<1e6) suggestions and fall back
  # to the PKGS column; never broadcast a 0/low gas-wanted (Onyx charges the
  # fee IN FULL even on an out-of-gas revert, O22).
  case "$gw" in (''|*[!0-9]*) gw="$fallback" ;; esac
  if [ "$gw" -lt 1000000 ]; then gw="$fallback"; fi
  case "$gw" in (''|0) gw=120000000 ;; esac
  # add our own safety margin on top
  gw=$(( gw + gw * GAS_MARGIN_PCT / 100 ))
  # Onyx: fee = gw × 0.001 ugnot (chain min) × 1.25 margin — the cap is
  # charged in full, so this IS the cost of the tx (ledger O22/§13).
  if [ "$CHAIN" = "onyx" ]; then
    gasfee="$(fee_for_gw "$gw")ugnot"
    echo "-- onyx fee per formula: $gasfee for gas-wanted $gw"
  fi

  { grep -E "GAS USED|STORAGE (DELTA|FEE)|TOTAL TX COST|Error" <<<"$simout" || echo "(no estimate lines — simulate failed?)"; } | sed 's/^/   sim: /'

  if [ "$MODE" = "simulate" ]; then
    echo "-- dry-run only (not broadcast). gas-wanted would be: $gw"
    return 0
  fi

  echo "-- [2/2] DEPLOY: $pkgpath (gas-wanted $gw)"
  printf '%s\n' "$PW" | gnokey maketx addpkg \
    -pkgpath "$pkgpath" -pkgdir "$pkgdir" \
    -gas-fee "$gasfee" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" \
    -insecure-password-stdin "$SIGNER" 2>&1 | { grep -E "OK!|TX HASH|HEIGHT|STORAGE|Error|Data:" || true; } | sed 's/^/   tx: /'
}

for entry in "${PKGS[@]}"; do
  IFS='|' read -r p d f g <<<"$entry"
  deploy_one "$p" "$d" "$f" "$g"
done

echo "== deploy.sh done: $MODE on $CHAIN =="
