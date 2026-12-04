#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/oracle/v0"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
GW=30000000; GF=3000000ugnot

call() { # signer func args...
  local signer="$1" func="$2"; shift 2
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1 | grep -E "OK!|HEIGHT|TX HASH|Error|Data:|panic|not the registered|GAS USED" | head -6
}

echo "########## 1. register 3 sources (admin=alice) ##########"
echo "-- coingecko"; call alice RegisterSource coingecko GNOT $CG
echo "-- kraken";    call alice RegisterSource kraken GNOT $KR
echo "-- kucoin";    call alice RegisterSource kucoin GNOT $KU

echo; echo "########## 2. honest submissions from the 3 feeder keys ##########"
echo "-- kucoin 48900";    call feeder-kucoin    SubmitPrice kucoin GNOT 48900
echo "-- kraken 49050";    call feeder-kraken    SubmitPrice kraken GNOT 49050
echo "-- coingecko 49200"; call feeder-coingecko SubmitPrice coingecko GNOT 49200

echo; echo "########## 3. WRONG-KEY rejection: kucoin key tries to speak for kraken (must abort) ##########"
call feeder-kucoin SubmitPrice kraken GNOT 49000

echo; echo "########## 4. STRANGER rejection: kucoin key for an unknown source (must abort) ##########"
call feeder-kucoin SubmitPrice binance GNOT 49000

echo; echo "########## 5. OUTLIER rejection: coingecko submits 99200 (tx OK, price NOT stored, rejected++) ##########"
call feeder-coingecko SubmitPrice coingecko GNOT 99200

echo; echo "########## 6. RENDER the live dashboard (vm/qrender) ##########"
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1
