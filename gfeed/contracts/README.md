# contracts/

Gno packages live here. Directory layout is finalized after two M0/M5 gates:

1. **alice key creation** → gives the `<alice-g1-addr>` used in on-chain paths
2. **NAME GATE (ledger O13)** → replaces the `<proj>` placeholder before first Onyx deploy

Planned structure (per master build doc §8):

```
p/<ns>/feedmath/v0/     # pure: fixed-point, median-of-N, deviation & staleness predicates
r/<ns>/oracle/v0/       # the price-feed realm (the product)
r/<ns>/demo/v0/         # mini-vault consumer realm (ledger O14)
```
