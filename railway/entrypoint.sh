#!/usr/bin/env bash
# Railway feeder entrypoint. Recreates the THREE feeder source keys from
# mnemonic secrets (proven non-interactive protocol: mnemonic, passphrase,
# repeat-passphrase piped to `gnokey add -recover`), then runs the M4 feeder
# heartbeat against the selected chain's oracle/v1 realm.
#
# SECURITY BOUNDARY: only the feeder keys are imported here. The deployer/admin
# key (alice, which holds the real GNOT and controls the realms) is NEVER placed
# in this container. A compromised feeder key can, at worst, drain that feeder's
# own small GNOT balance and submit a price -- and a bad price is rejected by the
# oracle's 10% deviation guard. That is the accepted blast radius.
#
# Required env (Railway service secrets/variables):
#   GNOKEY_PASSWORD          passphrase that encrypts the feeder keys on disk
#   FEEDER_KUCOIN_MNEMONIC    bip39 phrase for feeder-kucoin
#   FEEDER_KRAKEN_MNEMONIC    bip39 phrase for feeder-kraken
#   FEEDER_COINGECKO_MNEMONIC bip39 phrase for feeder-coingecko
# Optional env (sane mainnet defaults):
#   CHAIN          "mainnet" (default) or "onyx"
#   FEED_INTERVAL  heartbeat, default 300s (mainnet staleness is ~19 min)
#   GAS_WANTED     per SubmitPrice, default 9000000 (real mainnet use ~7.2M)
#   ORACLE_PKG     override oracle realm path (default the waag oracle/v1)
set -euo pipefail

: "${GNOKEY_PASSWORD:?set GNOKEY_PASSWORD}"
: "${FEEDER_KUCOIN_MNEMONIC:?set FEEDER_KUCOIN_MNEMONIC}"
: "${FEEDER_KRAKEN_MNEMONIC:?set FEEDER_KRAKEN_MNEMONIC}"
: "${FEEDER_COINGECKO_MNEMONIC:?set FEEDER_COINGECKO_MNEMONIC}"

CHAIN="${CHAIN:-mainnet}"
FEED_INTERVAL="${FEED_INTERVAL:-300s}"
GAS_WANTED="${GAS_WANTED:-9000000}"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE_PKG="${ORACLE_PKG:-gno.land/r/$NS/waag/oracle/v1}"
GAS_FEE="$(( GAS_WANTED * 125 / 100000 ))ugnot"

case "$CHAIN" in
  mainnet) RPC="https://rpc.gno.land:443";            CHAINID="gnoland-1" ;;
  onyx)    RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1" ;;
  *) echo "entrypoint: unknown CHAIN '$CHAIN' (want mainnet|onyx)"; exit 2 ;;
esac

# gnokey's default home; the feeder invokes `gnokey` without -home, so we import
# into the same default the feeder will read. GNOHOME makes it explicit.
export GNOHOME="${GNOHOME:-/root/.config/gno}"
mkdir -p "$GNOHOME"

import_key() { # name mnemonic
  echo "entrypoint: importing $1"
  printf '%s\n%s\n%s\n' "$2" "$GNOKEY_PASSWORD" "$GNOKEY_PASSWORD" \
    | gnokey add -recover -force -insecure-password-stdin "$1" >/dev/null 2>&1 \
    || { echo "entrypoint: FAILED to import $1"; exit 3; }
}
import_key feeder-kucoin    "$FEEDER_KUCOIN_MNEMONIC"
import_key feeder-kraken    "$FEEDER_KRAKEN_MNEMONIC"
import_key feeder-coingecko "$FEEDER_COINGECKO_MNEMONIC"

echo "entrypoint: keys imported; starting feeder"
echo "  chain=$CHAIN chainid=$CHAINID rpc=$RPC"
echo "  oracle=$ORACLE_PKG interval=$FEED_INTERVAL gas-wanted=$GAS_WANTED gas-fee=$GAS_FEE"

# The feeder reads its signing password from GFEED_PASSWORD (never argv).
export GFEED_PASSWORD="$GNOKEY_PASSWORD"

# MODE=once (default) runs ONE cycle and exits: this is what a Railway CRON
# service wants (the task must exit so the scheduler can fire it again).
# MODE=loop runs a continuous heartbeat for a 24/7 worker service.
MODE="${MODE:-once}"
COMMON=(-remote "$RPC" -chainid "$CHAINID" -pkgpath "$ORACLE_PKG"
        -gas-wanted "$GAS_WANTED" -gas-fee "$GAS_FEE")
if [ "$MODE" = "loop" ]; then
  echo "entrypoint: mode=loop interval=$FEED_INTERVAL"
  exec /usr/local/bin/feeder "${COMMON[@]}" -interval "$FEED_INTERVAL"
else
  echo "entrypoint: mode=once (single cycle then exit)"
  exec /usr/local/bin/feeder "${COMMON[@]}" -once
fi
