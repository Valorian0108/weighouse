#!/usr/bin/env bash
# Bank v2 Step 9: phase control for the QA chain started by
# bank_v2_step9_qa_chain.sh. Runs one phase against the already-running
# gnodev node, then exits (the node stays up).
#   ./bank_v2_step9_qa_phase.sh crash     step the median down ~9% at a time
#                                         until bob (1000 GNOT / 10.1 WUSD)
#                                         is liquidatable (<160% collateral)
#   ./bank_v2_step9_qa_phase.sh refresh   re-submit the current price from
#                                         both feeders (resets staleness)
#   ./bank_v2_step9_qa_phase.sh pause     alice pauses the bank
#   ./bank_v2_step9_qa_phase.sh unpause   alice reopens the bank
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v2"
GW=30000000; GF=3000000ugnot
FAILS=0
PHASE="${1:-refresh}"

call() { # signer pkgpath func args...
  local signer="$1" pkg="$2" func="$3"; shift 3
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local real
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx $func $*] $(grep -E 'OK!|Error|error' <<<"$real" | head -2 | tr '\n' ' ')"
  grep -q "OK!" <<<"$real" || { tail -6 <<<"$real"; FAILS=$((FAILS+1)); }
  sleep 1
}

strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
qeval() { gnokey query "vm/qeval" -remote "$RPC" -data "$1" 2>&1 | strip_query; }

median_now() {
  # GetPrice qeval prints "(45000 gno.land/p/.../feedmath/v0.Price)" on the
  # first line (struct), then the height line. Take line 1, token 1; print
  # nothing if it is not a bare number (e.g. the oracle refused).
  qeval "$ORACLE.GetPrice(\"GNOT\")" | awk 'NR==1 { gsub(/[()]/,""); if ($1 ~ /^[0-9]+$/) print $1; exit }'
}

submit_both() { # price
  call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT "$1"
  call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT "$1"
}

case "$PHASE" in
  refresh)
    P=$(median_now); [ -n "$P" ] || P=45000
    echo "refresh at price $P"
    submit_both "$P"
    ;;
  crash)
    P=$(median_now); echo "start median $P; target below 16000 (bob liquidatable)"
    # 9% steps stay inside the oracle's deviation guard (the proven 9.5%
    # crash of 2026-12-03 was inside it; 9% keeps a margin).
    for i in $(seq 1 14); do
      P=$(( P * 91 / 100 ))
      [ "$P" -lt 100 ] && break
      submit_both "$P"
      M=$(median_now); echo "  step $i: submitted $P, median now $M"
      if [ -n "$M" ] && [ "$M" -lt 16000 ]; then echo "  median below the 160% line"; break; fi
    done
    ;;
  restore)
    P=$(median_now); echo "start median $P; target 45000 again"
    # same 9% margin, upwards
    for i in $(seq 1 16); do
      [ "$P" -ge 45000 ] && break
      P=$(( P * 109 / 100 )); [ "$P" -gt 45000 ] && P=45000
      submit_both "$P"
      echo "  step $i: submitted $P, median now $(median_now)"
    done
    ;;
  pause)   call alice "$BANK" Pause true ;;
  unpause) call alice "$BANK" Pause false ;;
  *) echo "unknown phase: $PHASE"; exit 2 ;;
esac

echo "median now: $(median_now)"
if [ "$FAILS" = 0 ]; then echo "OK! phase $PHASE done"; else echo "$FAILS calls failed"; fi
