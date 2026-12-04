#!/usr/bin/env bash
# v1 upgrade gnodev rehearsal (ledger O24) — same live-incident replay as
# m5_o23_rehearsal.sh, but against the REAL production topology:
#   0) deploy.sh now ships 5 packages: v0 trio (pre-O23, == what Onyx already
#      runs) + oracle/v1 + demo/v1 (O23 self-heal). Second deploy.sh pass must
#      SKIP all five — the idempotency path Onyx will take for v0.
#   b) publish 47750 from two sources on v1
#   c) crash price while median FRESH -> REJECTED (freeze-first, O12)
#   d) filler txs age the median past the window -> REFUSING, demo v1 FEED FROZEN
#   e) kraken returns at the crashed price -> ACCEPTED (O23 aside), still 1/3
#   f) coingecko agrees -> honest pair republishes 41038 -> ANSWERING, demo thaws
#   g) opportunistic kucoin outlier -> REJECTED (window closed)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
DEMO="gno.land/r/$NS/waag/demo/v1"
GW=30000000; GF=3000000ugnot
FAILS=0
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw

call() { # signer pkg func args...
  local signer="$1" pkg="$2" func="$3"; shift 3
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  if ! printf '%s\n' "$out" | grep -q "OK!"; then
    echo "FATAL: $func($*) from $signer failed:"; printf '%s\n' "$out" | tail -12; exit 1
  fi
  printf '%s\n' "$out" | grep -E "HEIGHT" | head -1
}

render_assert() { # pkg label wants...
  local pkg="$1" label="$2"; shift 2
  local r
  r=$(gnokey query "vm/qrender" -remote "$RPC" -data "$pkg:" 2>&1)
  echo "--- $label ---"
  printf '%s\n' "$r" | grep -E "published median|GetPrice status|quorum:|FEED FROZEN|kucoin|kraken|coingecko" | head -8
  for want in "$@"; do
    if printf '%s\n' "$r" | grep -qF "$want"; then echo "PASS: '$want'"
    else echo "FAIL: MISSING '$want'"; FAILS=$((FAILS+1)); fi
  done
}

echo "########## 0. fresh gnodev + full 5-package deploy ##########"
if [ -f /tmp/gnodev.pid ]; then kill "$(cat /tmp/gnodev.pid)" 2>/dev/null; fi
pkill -f "gnodev local" 2>/dev/null
sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > /tmp/gnodev_v1.log 2>&1 &
echo $! > /tmp/gnodev.pid
for i in $(seq 1 20); do
  sleep 2
  curl -s --max-time 2 http://127.0.0.1:26657/health > /dev/null 2>&1 && { echo "RPC_UP after $((i*2))s"; break; }
done
# warm-up: health being up does NOT mean the VM serves txs yet (§13 trap)
for i in $(seq 1 15); do
  gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | grep -q 'data:' && { echo "VM_WARM after $((i*2))s"; break; }
  sleep 2
done
sleep 5
DEPLOY_OUT="$(bash "/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh" local deploy 2>&1)"
printf '%s\n' "$DEPLOY_OUT" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|TX HASH|Error|Data:|done" | head -30
if ! printf '%s\n' "$DEPLOY_OUT" | grep -q "deploy.sh done"; then
  echo "FATAL: deploy did not complete"; exit 1
fi
for p in oracle/v1 demo/v1; do
  if printf '%s\n' "$DEPLOY_OUT" | grep -q "DEPLOY: gno.land/r/$NS/waag/$p"; then
    echo "PASS: $p deployed fresh"
  else
    echo "FAIL: $p was NOT deployed (rehearsal would test nothing)"; FAILS=$((FAILS+1))
  fi
done

echo; echo "########## 0a. idempotency: second deploy.sh pass must SKIP all five ##########"
DEPLOY2="$(bash "/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh" local deploy 2>&1)"
SKIPS=$(printf '%s\n' "$DEPLOY2" | grep -c "^-- SKIP")
echo "SKIP count on pass 2: $SKIPS (expect 5)"
[ "$SKIPS" = 5 ] && echo "PASS: all five packages skipped" || { echo "FAIL: expected 5 skips"; FAILS=$((FAILS+1)); }

echo; echo "########## 0b. register the three sources on v1 (alice) ##########"
call alice "$ORACLE" RegisterSource kucoin GNOT "$KU"
call alice "$ORACLE" RegisterSource kraken GNOT "$KR"
call alice "$ORACLE" RegisterSource coingecko GNOT "$CG"
render_assert "$ORACLE" "sources registered" "0 of 3 sources fresh"

echo; echo "########## a. shrink window: SetConfig(7, 1000, 2) ##########"
call alice "$ORACLE" SetConfig 7 1000 2
render_assert "$ORACLE" "config applied" "staleness 7 blocks"

echo; echo "########## b. two-source healthy state: median 47750 ##########"
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 47700
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 47800
render_assert "$ORACLE" "healthy pair" 'published median: $0.047750' "ANSWERING" "2 of 3"

echo; echo "########## c. crash price WHILE median fresh -> must be REJECTED ##########"
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 41100
render_assert "$ORACLE" "freeze-first preserved" 'published median: $0.047750' "ANSWERING" "kraken | \$0.047800" "1 (last 13.92% off)"

echo; echo "########## d. age everything past the window (filler SetConfig txs) ##########"
for i in 1 2 3 4 5 6; do
  call alice "$ORACLE" SetConfig 7 1000 2 > /dev/null
  R=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
  echo "$R" | grep -qF "0 of 3 sources fresh" && { echo "0-of-3 reached after $i filler tx(s)"; break; }
done
render_assert "$ORACLE" "stale: refusing, evidence preserved" 'published median: $0.047750' "REFUSING" "0 of 3"
render_assert "$DEMO" "demo v1 frozen" "*** FEED FROZEN ***"

echo; echo "########## e. O23 SELF-HEAL: kraken returns at the crashed price ##########"
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 41070
render_assert "$ORACLE" "accepted, below quorum, old median kept" 'published median: $0.047750' "REFUSING" "1 of 3" "kraken | \$0.041070"

echo; echo "########## f. coingecko agrees -> honest pair republishes ##########"
call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT 41007
render_assert "$ORACLE" "healed" 'published median: $0.041038' "ANSWERING" "2 of 3"
render_assert "$DEMO" "demo v1 thawed" "ANSWERING"

echo; echo "########## g. window CLOSED: opportunistic kucoin outlier rejected ##########"
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 82000
render_assert "$ORACLE" "guard re-armed" 'published median: $0.041038' "ANSWERING" "kucoin | \$0.047700" "1 (last 99.81% off)"

echo; echo "########## h. v0 still alive side-by-side (untouched, pre-O23) ##########"
# v0 on this chain never had RegisterSource called, so its render shows the
# empty state — assert only that it RENDERS (no error/panic text), not content.
V0R=$(gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/$NS/waag/oracle/v0:" 2>&1)
echo "--- oracle/v0 empty-state render (first 6 lines) ---"
printf '%s\n' "$V0R" | head -6
if printf '%s\n' "$V0R" | grep -qiE "error|panic|invalid"; then
  echo "FAIL: v0 render looks broken"; FAILS=$((FAILS+1))
else
  echo "PASS: v0 renders fine next to v1"
fi

echo; echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "ALL V1 REHEARSAL ASSERTIONS PASSED"; else echo "$FAILS ASSERTIONS FAILED"; fi
exit "$FAILS"
