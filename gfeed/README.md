# The Waag

"We freeze before we lie."

The product built on these contracts is **weighhouse**: a GNOT/USD oracle and a WUSD lending bank. See it live at https://weighouse.vercel.app. The app, the build receipts and the operator runbooks live in https://github.com/Valorian0108/weighouse. This repo is the home of the contract source, the feeder bot and the test suite.

The Waag is the contract layer behind weighhouse: a multi-source GNOT/USD oracle and two generations of a WUSD lending bank, written in Gno for gno.land. The oracle and both banks are live on the Onyx testnet, and bank v2 with its math package is also broadcast to gno.land mainnet, where it waits for package activation. The oracle registers exchange sources with per-source keys, rejects quotes that deviate from the consistent fresh set, publishes the median, and refuses below quorum or when stale, so a lending realm reading it can freeze instead of trusting a bad price. The layer ships with 329 tests across ten packages, an independent Python cross-check, two security passes and on-chain receipts for every key event.

The Waag is a multi-source GNOT/USD price-feed oracle for gno.land, running live on the Onyx testnet. It answers one question, what is GNOT worth in US dollars, and it makes one promise: when it cannot be sure of the answer, it stops answering instead of serving a number that might be wrong. The reason is plain. An oracle that fails quiet is how lending protocols get drained, so this one fails loud, and every refusal leaves a public record on the dashboard.

## See it live before reading further

| Role | Path |
|---|---|
| Oracle (v1) | gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1 |
| Bank (v1) | gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1 |
| Bank (v2, CDP) | gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2 |
| CDP math (package) | gno.land/p/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/cdpmath/v0 |
| Demo vault (v1) | gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/demo/v1 |

All five are live on Onyx. On mainnet the cdpmath package and the bank v2 realm were broadcast on 2026-12-14 at heights 2283349 and 2283353, and they stay inert until the chain's package approver activates them, so their mainnet pages return 404 until that moment.

Any Onyx gnoweb portal renders the live dashboards, for example https://onyx.testnets.gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1, and the same page comes straight from the RPC:

```
gnokey query "vm/qrender" -remote https://rpc.onyx.testnets.gno.land:443 \
  -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1:"
```

The dashboard shows the published median, each source's price, age and rejection count, the quorum state, and whether GetPrice is currently ANSWERING or REFUSING. Every rejection the feed ever made is on-chain and public, so nothing hides in an off-chain log that the dashboard does not also show.

A realm that wants the feed imports it and calls one function:

```
import oracle "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"

price, height := oracle.GetPrice("GNOT") // int64 micro-USD at 1e6 scale; PANICS if untrustworthy
```

The call returns the price in micro-USD at a fixed 1e6 scale together with the block height, and it panics when the price is not trustworthy. The panic is deliberate, and the demo vault realm exists to show the consumer side of that choice, including a sufficiency proof in its package docs.

## How it works

Three exchanges, KuCoin, Kraken and CoinGecko, are registered as sources, and each one is bound on-chain to exactly one feeder key. An off-chain Go bot polls all three and signs one submission per source; the interval is an operator choice, sixty seconds in the graded runs and five minutes in the hosted deployment that keeps the Onyx feed fresh since 2026-12-14. From there the on-chain rules do the work, and each of them is worth naming.

**The allowlist** means only the registered key may submit for its source. A wrong key reverts the transaction, and a realm calling on a user's behalf reverts as well, because every privileged entry point checks that the caller is the user, which closes the confused-deputy hole.

**The deviation guard** judges each submission against the consistent subset of the other fresh sources, never against a set that includes the submission itself and never anchored to a stored outlier. A quote too far off, currently ten percent, is rejected, counted and emitted on-chain with its exact deviation. The transaction succeeds, the price is not stored, and the dashboard shows the rejection count.

**The median** is then taken over the fresh consistent subset. One bad quote cannot move a median, and a quote that disagrees with the group is culled before publishing, so a compromised source contributes nothing. A disagreeing pair freezes the feed instead of publishing a coin-flip midpoint.

**Quorum and staleness** decide whether the feed answers at all. A submission counts as fresh for three hundred blocks, and answering needs at least two of the three sources fresh. Below quorum, paused, or stale, GetPrice refuses. The demo consumer shows FEED FROZEN and reverts new deposits in that state while withdrawals stay open, so a dead oracle never locks the mock funds.

**The self-heal rule** came from a real incident. A genuine market crash of more than ten percent once deadlocked the guard, because every honest crash price was rejected against the frozen pre-crash median and would have been rejected forever. The v1 rule states that a median too old to serve is too old to judge by, so once the feed is already refusing, the guard stands aside and lets honest sources re-enter, then re-arms the moment a fresh quorum publishes. The builders found this in a live flash crash, fixed it test-first, rehearsed it end to end and shipped it as v1, since public gno realms are immutable and therefore get versions rather than patches.

All price math is integer-only fixed point at 1e6 micro-USD with overflow guards, and it lives in a separate pure package called feedmath, so the realm layer holds only authorization, storage and events.

## The lending markets on top

Two generations of a WUSD bank read the feed for every price decision.

`waag/bank/v1` is a small money market, live on Onyx:

- Savers deposit WUSD for shares. Interest raises the share price, the same integer accrual pattern used by ale_lend on Onyx.
- Borrowers lock real testnet GNOT as collateral and draw WUSD against up to 70 percent of its value at the live median.
- Liquidation triggers below a health factor of 1.00, where health factor is collateral value times 75 percent divided by debt. The liquidator repays WUSD and seizes GNOT with a 10 percent bonus, up to a 50 percent close factor per call.
- The borrow APR runs from 10 percent at zero utilization to 100 percent at full utilization. Interest splits 90 to savers, 10 to the protocol reserve.
- A protocol seed of 1,000 WUSD is locked forever and redeemable by nobody, not even the admin.
- The bank obeys the freeze. Borrow, remove collateral and liquidate refuse while the feed is frozen. Repay, withdraw, deposit, add collateral and the faucet stay open, so nobody is trapped by a dead oracle.

Every one of these actions ran live on Onyx, signed from a browser wallet, and each carries a block height and full transaction hash in the `weighouse` repository's receipt archive (`gfeed-runs/m8_6_INDEX.md`).

`waag/bank/v2` is a CDP-style bank: fixed debt, no interest accrual, a mint fee instead. It went live on Onyx on 2026-12-14 and was broadcast to mainnet the same day.

- Borrowers lock GNOT and mint WUSD against it. A position must hold at least 200 percent collateral at the live median, the system debt ceiling is 5,000 WUSD and one position may owe at most 1,000 WUSD.
- Minting charges a 1 percent fee, split 90 percent to the savings pool and 10 percent to the protocol reserve. Debt is fixed at mint, so what a borrower owes never grows on its own.
- Savers deposit WUSD into the pool for shares, and the fee flow raises the share price.
- Below a 160 percent ratio a position is liquidatable: a liquidator repays up to 50 percent of the debt in one call and seizes collateral with a 10 percent penalty. A position whose collateral can no longer cover its debt becomes disclosed bad debt.
- The bank obeys the feed and the pause. Mints, liquidations, collateral removal and repay-in-GNOT refuse while the oracle refuses or the bank is paused; WUSD repays, savings withdrawals and collateral adds stay open, so exits never depend on a price or an admin.
- All ratio, fee, liquidation and share math is integer-only and lives in the pure package `waag/cdpmath/v0`, mirrored exactly by the app's JavaScript for pre-flight checks.

Every v2 flow ran live on Onyx signed from the owner's browser wallet, including a mint at height 1857445. The deploy receipts carry block heights and package hashes for both chains: Onyx heights 1845890 (cdpmath) and 1845894 (bank v2), mainnet heights 2283349 and 2283353, all in the `weighouse` repository's receipt archive.

## Evidence rather than claims

The repository carries 329 automated tests across ten packages. The oracle core alone, oracle v1 and v0, demo v1 and v0 and feedmath, accounts for 212 of them; the rest cover lendmath, cdpmath, bank v1, bank v2 and the m1 counter milestone. They include adversarial scenarios such as poisoned sources, wrong keys, outlier pairs and hostile impersonator realms, permutation property tests showing the median never depends on submission order, and a full replay of the live crash incident. Every numeric expected value was re-derived independently by an offline Python checker, which caught two bugs on its own, one in the tests and one in itself.

Graded live runs on Onyx come with wall-clock logs, chain receipts and balance reconciliation to the ugnot. Run 1 covered 140 cycles over three hours and nineteen minutes and passed. Run 3, after v1, covered 46 cycles over one hour and three minutes with 44 healthy cycles and zero bot-side failures, and passed. The one production incident, the crash deadlock described above, is documented with block heights, hashes and the fix in the project's build ledger.

A full security pass ran against gno.land's own threat taxonomy and realm-author checklist at v1.8.0, and its result lives in docs/SECURITY.md. Zero criticals remain unresolved, and the structural risks are named, graded and accepted with disclosure in that file, including the two that gated mainnet at the time; the bank v2 review re-grades both for the mainnet broadcast and carries them as accepted disclosures. Every key event in the project's life has a transaction hash, from deviation-guard rejections to frozen-feed reverts to withdrawal-while-frozen and the deploy trail, all listed in docs/DEMO.md.

A second full security pass ran against bank v2 and cdpmath before deployment, and its result lives in docs/BANK_V2_SECURITY.md. Audit complete 2026-12-13: zero critical findings, three defects found and fixed pre-deploy plus one hygiene item, two structural limitations (D1 and D2) disclosed with proofs pinned in both Gno and Python, and two oracle findings inherited as accepted disclosures. The pause key is the v2 bank's only admin surface, and it can stop new risk and nothing else.

## Layout

```
contracts/
  p/feedmath/v0/     pure math: fixed-point prices, median-of-N, deviation and staleness guards
  p/lendmath/v0/     pure math: rate curves and share accounting for bank v1
  p/cdpmath/v0/      pure math: CDP ratios, mint fee, liquidation bonus and pool bounds for bank v2
  r/oracle/v1/       LIVE oracle realm (v0 kept byte-identical to its on-chain snapshot as incident evidence)
  r/demo/v1/         LIVE consumer demo: mock GNOT vault valued through the oracle
  r/bank/v1/         LIVE money market on Onyx: savings pool plus 70 percent LTV borrows
  r/bank/v2/         LIVE CDP bank on Onyx, broadcast to mainnet: 200 percent ratio, mint fee, liquidations, pause surface
  r/m1/counter/v0/   milestone realm kept as history
bot/                 off-chain Go module: cmd/feeder (the bot) and cmd/quote (one-shot price sweep),
                     fetch/ (per-source parsers and HTTP), poll/ (cycle loop, retries, watchdog), submit/ (gnokey signing)
feeder/              M4-era source notes (endpoints table); the code lives in bot/
scripts/             idempotent deploy.sh (simulate-first), demo flows, crash drills
docs/                SECURITY.md, BANK_V2_SECURITY.md and DEMO.md
```

## Running it yourself

The prerequisites in one sentence: Go 1.25 per the bot module, gno v1.8.0 for gnokey and gnodev, and three feeder keys plus an admin key, funded from the Onyx faucet and the admin's own balance.

```
# 1. Rehearse locally first: start a gnodev chain, then deploy against it.
#    deploy.sh is idempotent and simulates every tx before broadcast.
gnodev &
./scripts/deploy.sh local deploy

# 2. Deploy to Onyx the same way (re-running SKIPs packages already on chain):
./scripts/deploy.sh onyx deploy

# 3. Run the feeder (flags exactly as graded in run 3; password via env, never argv):
cd bot && go build -o gfeed-feeder ./cmd/feeder
GFEED_PASSWORD=... ./gfeed-feeder \
  -remote https://rpc.onyx.testnets.gno.land:443 -chainid onyx-1 \
  -interval 60s -gas-wanted 9100000 -gas-fee 11375ugnot \
  -pkgpath gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1
```

Feeder keys are ordinary gnokey keys, one per source, each registered on chain to its source with RegisterSource. The admin is a hard-coded address by necessity, because Onyx activates packages through an approver daemon and capturing the admin at init would hand control to that daemon. The full reasoning sits in contracts/r/oracle/v1/admin.gno.

Since 2026-12-14 the Onyx feeder also runs hosted: the same Go binary inside a small container image, woken by a five-minute cron instead of a local loop. The operator package and its runbook live in the weighouse repository under railway/.

## Honest caveats, in the owner's words

On testnet all feeder keys are run by the owners, so calling the feed decentralized would be false. The realm is built for multi-operator submission with per-source keys, an allowlist and deviation rejection, and on Onyx it runs as a single-operator honest feed.

It is less flashy than an app on its own. The oracle is plumbing; the product around it, the WUSD bank and the site, is what a visitor sees.

If a real oracle ships on gno.land first, the project pivots back to its lending plan as a learning exercise.

No claim of being the first oracle on gno.land is made, because prior art exists: Tapster, a staked GNOT-USD oracle from the Gnome Tavern hackathon, entered Onyx's activation pipeline before this deploy. The differentiation here is operational rather than novel, meaning allowlisted exchange sources, a median over the consistent fresh subset with on-chain rejection records, a self-heal proven against a real incident, graded live runs with receipts, and a security pass against the platform's own taxonomy.

The security docs disclose in full that two colluding feeder keys can outvote one honest source, which is inherent to a median of three, and that in bank v2 a false median moves real collateral. The oracle's single admin key holds full config authority; the v2 bank's only admin surface is the pause key, which can stop new risk and nothing else. Inside the 300-block staleness window, a fast crash can price mints and liquidations off a median up to 300 blocks old. CoinGecko aggregates some of the same venues read directly, and nt/avl/v0 is self-declared unaudited.

## The name

A waag is a weighing house, the place where a town brought its goods to be measured honestly and trusted the scales over any merchant's word.

The project was built under a private master build doc in which every decision was owner-approved and logged, every claim backed by a receipt, and every bug documented where it happened. The ledger is kept private by the owner: eighty logged decisions, milestones M0 through M8.8 and the bank v2 step series closed with live receipts, incident post-mortems and a trap log. A browser app, the lending bank and the operator runbooks joined the build after this repo's early milestones, which is why the day-to-day home of the product is https://github.com/Valorian0108/weighouse.
