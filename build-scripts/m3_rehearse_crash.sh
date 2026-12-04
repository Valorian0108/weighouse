#!/usr/bin/env bash
# M3 exit criterion: crash-source scenario passes on live gnodev. (v2)
# v1 bug: with staleness=3 and +2 heights per tx, "3 of 3 fresh" is
# unobservable - a source 2 txs old is already stale. Correct oracle behaviour,
# wrong assertion. v2 uses window=7: three back-to-back submissions (ages 0/2/4)
# all stay fresh; 4 filler txs (+8) push a dead feeder past the window.
# Median assertions anchored to the full "published median:" line so a source
# table row can't false-positive them.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/oracle/v0"
GW=30000000; GF=3000000ugnot
FAILS=0

call() {
  local signer="$1" func="$2"; shift 2
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  if ! printf '%s\n' "$out" | grep -q "OK!"; then
    echo "FATAL: $func($*) from $signer failed:"; printf '%s\n' "$out" | tail -12; exit 1
  fi
  printf '%s\n' "$out" | grep -E "HEIGHT" | head -1
}

render_assert() {
  local label="$1"; shift
  local r
  r=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
  echo "--- $label ---"
  printf '%s\n' "$r" | grep -E "published median|GetPrice status|quorum:|kucoin|kraken|coingecko" | head -8
  for want in "$@"; do
    if printf '%s\n' "$r" | grep -qF "$want"; then echo "PASS: '$want'"
    else echo "FAIL: MISSING '$want'"; FAILS=$((FAILS+1)); fi
  done
}

echo "########## 0. shrink staleness window: SetConfig(7, 1000, 2) ##########"
call alice SetConfig 7 1000 2
render_assert "config applied" "staleness 7 blocks"

echo; echo "########## 1. all three healthy (ages 0/2/4 within window 7) ##########"
call feeder-kucoin    SubmitPrice kucoin GNOT 48900
call feeder-kraken    SubmitPrice kraken GNOT 49050
call feeder-coingecko SubmitPrice coingecko GNOT 49200
render_assert "healthy" "published median: \$0.049050" "ANSWERING" "3 of 3"

echo; echo "########## 2. CRASH kucoin: 4 filler txs (+8) push it past the window ##########"
call feeder-kraken    SubmitPrice kraken GNOT 49050
call feeder-coingecko SubmitPrice coingecko GNOT 49200
call feeder-kraken    SubmitPrice kraken GNOT 49050
call feeder-coingecko SubmitPrice coingecko GNOT 49200
render_assert "kucoin dead, graceful degradation" "published median: \$0.049125" "ANSWERING" "2 of 3" "STALE"

echo; echo "########## 3. CRASH kraken too: 3 coingecko-only txs (+6) -> must REFUSE ##########"
call feeder-coingecko SubmitPrice coingecko GNOT 49200
call feeder-coingecko SubmitPrice coingecko GNOT 49200
call feeder-coingecko SubmitPrice coingecko GNOT 49200
render_assert "below quorum, refusing, last median preserved" "published median: \$0.049125" "REFUSING" "1 of 3"

echo; echo "########## 4. RECOVERY: everyone comes back ##########"
call feeder-kucoin    SubmitPrice kucoin GNOT 48900
call feeder-kraken    SubmitPrice kraken GNOT 49050
call feeder-coingecko SubmitPrice coingecko GNOT 49200
render_assert "recovered" "published median: \$0.049050" "ANSWERING" "3 of 3"

echo; echo "########## 5. restore production-like config: SetConfig(300, 1000, 2) ##########"
call alice SetConfig 300 1000 2
render_assert "config restored" "staleness 300 blocks" "3 of 3"

echo; echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "ALL CRASH-SOURCE ASSERTIONS PASSED"; else echo "$FAILS ASSERTIONS FAILED"; fi
exit "$FAILS"
