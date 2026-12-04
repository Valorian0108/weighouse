#!/usr/bin/env bash
# O23 gnodev rehearsal — replays the live 2026-11-28 crash-lock incident
# end-to-end against the NEW oracle code before the Onyx redeploy:
#   b) publish 47750 from two sources (kucoin silent-mirror of the live 2-source state)
#   c) crash price while median FRESH -> must be REJECTED (freeze-first, O12)
#   d) filler txs age the median past the window -> REFUSING, demo FEED FROZEN
#   e) kraken returns at the crashed price -> ACCEPTED (O23 aside), still REFUSING (1/3)
#   f) coingecko agrees -> honest pair republishes 41038 -> ANSWERING, demo thaws
#   g) opportunistic kucoin outlier -> REJECTED (window closed, fresh pair judges)
# Pattern from m3_rehearse_crash.sh: window 7, +2 heights per tx, render_assert.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
DEMO="gno.land/r/$NS/waag/demo/v0"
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

echo "########## 0. fresh gnodev + full stack deploy ##########"
if [ -f /tmp/gnodev.pid ]; then kill "$(cat /tmp/gnodev.pid)" 2>/dev/null; fi
pkill -f "gnodev local" 2>/dev/null
sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > /tmp/gnodev_o23.log 2>&1 &
echo $! > /tmp/gnodev.pid
for i in $(seq 1 20); do
  sleep 2
  curl -s --max-time 2 http://127.0.0.1:26657/health > /dev/null 2>&1 && { echo "RPC_UP after $((i*2))s"; break; }
done
# warm-up: health being up does NOT mean the VM is ready to serve txs — the
# first rehearsal attempt failed both simulate and broadcast at RPC_UP+0s.
# Poll a real balance query until it answers, then give the lazy-loader a beat.
for i in $(seq 1 15); do
  gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | grep -q 'data:' && { echo "VM_WARM after $((i*2))s"; break; }
  sleep 2
done
sleep 5
DEPLOY_OUT="$(bash "/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh" local deploy 2>&1)"
printf '%s\n' "$DEPLOY_OUT" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|TX HASH|Error|Data:|done" | head -24
# guard: a SKIP on oracle would mean we are rehearsing OLD pre-O23 code
if printf '%s\n' "$DEPLOY_OUT" | grep -q "SKIP.*waag/oracle"; then
  echo "FATAL: oracle was SKIPPED (already exists) - rehearsal would test stale code"; exit 1
fi
if ! printf '%s\n' "$DEPLOY_OUT" | grep -q "deploy.sh done"; then
  echo "FATAL: deploy did not complete"; exit 1
fi

echo; echo "########## 0b. register the three sources (alice) ##########"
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
# loop until EVERY source is stale (0 of 3), not just until REFUSING appears:
# REFUSING arrives first via lost quorum while a source sits at age==window
# (boundary is inclusive), which made the old assertion fire one tx too early.
for i in 1 2 3 4 5 6; do
  call alice "$ORACLE" SetConfig 7 1000 2 > /dev/null
  R=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
  echo "$R" | grep -qF "0 of 3 sources fresh" && { echo "0-of-3 reached after $i filler tx(s)"; break; }
done
render_assert "$ORACLE" "stale: refusing, evidence preserved" 'published median: $0.047750' "REFUSING" "0 of 3"
render_assert "$DEMO" "demo frozen" "*** FEED FROZEN ***"

echo; echo "########## e. O23 SELF-HEAL: kraken returns at the crashed price ##########"
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 41070
render_assert "$ORACLE" "accepted, below quorum, old median kept" 'published median: $0.047750' "REFUSING" "1 of 3" "kraken | \$0.041070"

echo; echo "########## f. coingecko agrees -> honest pair republishes ##########"
call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT 41007
render_assert "$ORACLE" "healed" 'published median: $0.041038' "ANSWERING" "2 of 3"
render_assert "$DEMO" "demo thawed" "ANSWERING"

echo; echo "########## g. window CLOSED: opportunistic kucoin outlier rejected ##########"
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 82000
render_assert "$ORACLE" "guard re-armed" 'published median: $0.041038' "ANSWERING" "kucoin | \$0.047700" "1 (last 99.81% off)"

echo; echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "ALL O23 REHEARSAL ASSERTIONS PASSED"; else echo "$FAILS ASSERTIONS FAILED"; fi
exit "$FAILS"
