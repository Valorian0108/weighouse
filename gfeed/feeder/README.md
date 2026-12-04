# feeder/

Off-chain Go bot (M4 deliverable). Polls the three verified sources, normalizes to 1e6 integer
prices, signs `SubmitPrice` with the per-source key (ledger O2: 3 keys), broadcasts to Onyx RPC.

Endpoints verified 2026-11-25 (master build doc, ledger O4):

| Source | Endpoint | Note |
|--------|----------|------|
| Kraken | `api.kraken.com/0/public/Ticker?pair=GNOTUSD` | `result.GNOTUSD.c[0]` = last price |
| KuCoin | `api.kucoin.com/api/v1/market/stats?symbol=GNOT-USDT` | ⚠ geo-block suspected — first M4 task: test from this machine |
| CoinGecko | `api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd` | free tier fine at 60s poll |

`config.local.yaml` (gitignored) will hold demo-mode price overrides — the honest replacement for
any on-chain dev switch (ledger O11).
