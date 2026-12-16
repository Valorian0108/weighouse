# weighhouse

<img src="app/public/logo/weighhouse-mark.png" alt="weighhouse logo" width="240" />

A GNOT/USD price oracle and a WUSD lending bank on gno.land, live on mainnet and on the Onyx testnet. Every number the site shows is read from the chain in the visitor's own browser. When the oracle cannot be sure of the price, it refuses, and the whole site says so before you sign anything.

The product name is **weighhouse**. The repository and deployment domain are spelled **weighouse**.

```
KuCoin   ─┐
Kraken   ─┼──> feeder bot ──signs──> waag/oracle/v1 ──price──> waag/bank/v2
CoinGecko─┘   (Go, hosted)          median, quorum, freeze    mint, save, liquidate
                                                                        │
                                        weighhouse site  <──────────────┘
                                        reads the chosen chain from the browser, signs only via Adena
```

## What it is

weighhouse is a GNOT/USD price oracle and a WUSD lending bank on gno.land. Three exchanges feed prices through allowlisted keys; the contract takes the median of the fresh, consistent sources and refuses to answer when it cannot be sure. The bank mints WUSD against GNOT collateral and closes new risk while the feed is frozen, and the site reads the chain directly in your browser so every number is checkable. The oracle and the bank run on mainnet (chain id `gnoland-1`) and on the Onyx testnet. Every transaction, deploy and incident has a public receipt.

## Live now

| What | Where |
|---|---|
| Web app | https://weighouse.vercel.app |
| Oracle realm, mainnet | https://gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1 |
| Bank v2 realm, mainnet | https://gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2 |
| Oracle realm, Onyx | https://onyx.testnets.gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1 |
| Bank v2 realm, Onyx | https://onyx.testnets.gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2 |
| Contract source repo | https://github.com/Valorian0108/the_waag |

The app reads the chosen chain directly over CORS. There is no backend, no relay, no CDN, no third party at runtime, and no server that can move funds. Only the visitor's wallet can sign.

## Mainnet status

The oracle has been live on mainnet since December 2026, and the bank v2 realm with its `cdpmath` math package was broadcast to gnoland-1 on 2026-12-14 at heights 2283349 and 2283353. The chain's package approver activated both on 2026-12-15, and the bank opened at status OPEN with zero debt. Parameters are compiled in at deploy and there is no setter, so what you read in the realm is what runs.

A hosted feeder keeps the mainnet feed fresh: one container per chain on Railway, woken every five minutes by cron, signing one submission per source with that source's allowlisted key. The deployer paid 8.14 GNOT of storage at activation, and the three feeder keys are funded with real GNOT for the run. On mainnet there is no faucet and no test money; WUSD exists only where someone posted GNOT for it.

## The law: freeze before you lie

The oracle publishes the median of the fresh, consistent sources. A source is fresh for 300 blocks. Answering needs at least two of three sources fresh. Below quorum, or stale, `GetPrice` refuses instead of returning a doubtful number, and the bank refuses every action that would open new risk (mint, remove collateral, repay in GNOT, liquidate) while repay, withdraw, deposit and add collateral stay open.

A frozen feed is shown as frozen, with the reason, on every page and mid-page in the confirmations. Nothing is hidden and nothing is guessed while the feed is down. This is the whole idea of the product: a refusal you can see is worth more than a number you cannot trust.

| Rule | Value |
|---|---|
| Staleness | 300 blocks |
| Quorum | 2 of 3 sources fresh |
| Deviation limit | 10 percent |
| Price scale | micro-USD, 1e6 |
| Minimum collateral ratio | 200 percent at mint |
| Liquidation threshold | collateral ratio below 160 percent |
| Liquidator bonus | 10 percent |
| Close factor | 50 percent per call |
| Minting fee | 1 percent, split 90 percent savings pool and 10 percent protocol reserve |
| Debt ceiling | 5,000 WUSD system wide, 1,000 WUSD per position |
| Interest | none; the debt is fixed at mint |

The first-generation bank, `waag/bank/v1`, still runs on Onyx as a live money market with its own terms: borrow to 70 percent of collateral value, liquidation at a health factor below 1.00, and an APR from 10 to 100 percent by utilization. It keeps its own pool, savers and borrowers beside bank v2 (1,100 WUSD supplied and two borrower rows at the December probe), while the app shows the v2 lane on both chains. A note shipped on 2026-12-15 that called v1 absent was a probing artifact, wrong URL and query path formats, and was retracted on 2026-12-16.

## What a visitor can do today

- **Home.** Live median, each source's price, age and status, the publish height, and the freeze state, all read from the chosen chain at page load.
- **Bank.** Post GNOT and mint WUSD against it, deposit and withdraw savings shares, repay in WUSD or in GNOT, add or remove collateral. Every confirmation shows the full transaction hash with a **Check on chain** button that asks the chain for that hash and prints the answer in visible text.
- **Watcher.** Every position with its collateral ratio and state, the liquidation rules, and a liquidation lane for anyone to use. Liquidations ran live on Onyx, including a position owner liquidating their own position.
- **About.** The parameters, the security wall, the freeze explanation and the receipts.

On Onyx, WUSD and GNOT are testnet money with no value. On mainnet they are real: WUSD exists only where someone posted GNOT for it.

## How to use the live app, step by step

These steps assume a desktop browser with the Adena wallet extension.

**Step 1. Open the site.** Go to https://weighouse.vercel.app/. The stamp under the hero says ANSWERING or REFUSING and the height the price was published at. If it says REFUSING, read the reason before you sign anything.

**Step 2. Install Adena.** The app signs only through the Adena wallet extension. Install it, then let the app ask Adena to switch to the chain you choose: Onyx (chain id `onyx-1`) for test money, or mainnet (chain id `gnoland-1`) for real GNOT. No key ever leaves the wallet.

**Step 3. Fund the wallet on Onyx.** Onyx GNOT and WUSD are test money with no value. Solve the hcaptcha at https://faucet.gno.land/ to drip test GNOT to your address, and if your IP is rate limited the gno.land Discord faucet drips too. Mainnet has no faucet: real GNOT only arrives by transfer or purchase, so treat every mainnet signature as spending money.

**Step 4. Connect.** Open the Bank page and click **Connect Adena**. Approve the connection. The wallet strip shows your address, your GNOT and WUSD balances, and the current chain height.

**Step 5. Read the preview before you sign.** Every lane prints a preview box built from live chain state in your own browser: what you send, what you receive, the fee, and your debt, collateral and health factor after the call. If the call would break a rule, the sign button stays disabled and the reason prints under the box in plain text. Nothing reaches Adena until the check passes, so a refused idea costs no gas.

**Step 6. Post collateral.** In Your position, choose **Add collateral**, enter GNOT, and sign. The GNOT is sent with the call and stays yours while the position is healthy. Adding is open even while the feed is frozen, because it can never make a position riskier.

**Step 7. Mint inside the collateral rule.** Choose **Mint**, enter the GNOT to lock and the WUSD to borrow, and sign once: the call locks and borrows together. Collateral must be worth at least twice the debt, so the most you can mint is the GNOT you lock times the published median, divided by 2, divided by 1.01 for the fee. The smallest mint is 1 WUSD, which at a $0.043 median needs about 47 GNOT locked. The Mint lane prints your exact maximum for the amount you typed, and that maximum moves with the median. A one-time fee of 1 percent is added to your debt. There is no interest and no due date, so what you owe never grows on its own.

**Step 8. Save, if you want the saver side.** In Savings, choose **Deposit**, enter WUSD, and sign. Deposits buy shares of the pool. Shares earn 90 percent of every minting fee. Withdraw any time, and withdrawals stay open even while the feed is frozen.

**Step 9. Repay or withdraw.** Repay in Your position, in WUSD or in GNOT, or withdraw savings in Savings. Both stay open while the feed is frozen. Repay with GNOT sells your locked collateral at the oracle price to clear debt in one click, for the case where you hold no WUSD. Remove collateral only while the position stays healthy; it refuses while the feed is frozen.

**Step 10. Watch the ratio.** A position below 160 percent can be liquidated by any visitor, up to 50 percent of its debt per call, with a 10 percent bonus to the liquidator. The Watcher page lists every position, the rules, and the liquidation lane.

**Step 11. Check any transaction.** Every confirmation shows the full hash and a **Check on chain** button. The button asks the chain for that hash and prints the answer in visible text.

While the feed is frozen, mint, remove collateral, repay in GNOT and liquidate refuse. Repay, withdraw, deposit and add collateral stay open. The rail under the nav says so on every page.

## How the pieces fit

| Piece | Language | Job |
|---|---|---|
| `waag/oracle/v1` realm | Gno | registers sources and their keys, applies the deviation guard, takes the median, enforces staleness and quorum, publishes refusals on chain |
| `waag/bank/v2` realm | Gno | CDP bank: mint WUSD against GNOT, savings shares fed by the minting fee, liquidation, pause surface, all priced through the oracle |
| `waag/cdpmath/v0` package | Gno | pure integer math for the v2 bank: ratios, fee split, liquidation bonus, share and pool bounds |
| `waag/bank/v1` realm | Gno | first-generation money market, still live on Onyx: savings shares, borrowing, liquidation |
| `app/` | Astro, plain JS | the site; reads the chain directly in the browser, signs only through the visitor's Adena wallet |
| `gfeed/bot/` | Go | the feeder: polls KuCoin, Kraken and CoinGecko, signs one submission per source with that source's allowlisted key |
| `railway/` | Dockerfile, bash | the hosted feeder: one container per chain, woken by a five-minute cron |

The oracle math is integer only, fixed point at 1e6 micro USD, in a pure package with its own tests. The bank mirrors the same BigInt arithmetic in the app so previews match the chain to the micro.

## How the oracle weighs a price

Three exchanges are registered as sources, each bound on chain to exactly one feeder key.

- **Allowlist.** Only the registered key may submit for its source. A wrong key reverts, and a realm calling on a user's behalf reverts too, because every privileged entry point checks that the caller is the user.
- **Deviation guard.** Each quote is judged against the consistent fresh sources, never against itself. A quote more than 10 percent off is rejected, counted and emitted on chain with its exact deviation. The transaction succeeds, the price is not stored, and the rejection count is public.
- **Median.** The published price is the median of the fresh consistent subset. One bad quote cannot move a median, and a disagreeing pair freezes the feed instead of publishing a coin flip midpoint.
- **Quorum and staleness.** A source is fresh for 300 blocks, and answering needs two of three. Below that, `GetPrice` refuses.
- **Self heal.** A real market crash once deadlocked the guard, because every honest crash price was rejected against the frozen pre-crash median. The v1 rule says a median too old to serve is too old to judge by: while the feed is already refusing, the guard stands aside and lets honest sources back in, then re-arms when a fresh quorum publishes. Gno realms are immutable, so this shipped as v1 rather than as a patch.
- **Math.** Integer only, fixed point at 1e6 micro USD, in a pure `feedmath` package with its own tests.

The evidence behind those rules: 329 automated tests across ten packages, of which the oracle core alone carries 212, including adversarial cases (poisoned sources, wrong keys, outlier pairs, impersonator realms), permutation tests proving the median never depends on submission order, and a replay of the crash incident. An independent Python checker re-derived every expected number and caught two bugs, one in the tests and one in itself. A security pass against gno.land's own threat taxonomy is in `gfeed/docs/SECURITY.md`, a second pass covering bank v2 and cdpmath is in `gfeed/docs/BANK_V2_SECURITY.md`, and every key event carries a transaction hash in `gfeed/docs/DEMO.md`.

## The Waag and weighhouse

A waag is a weighing house, the building where a town checked its scales. The two realms carry that name because they are the scales and the vault: `waag/oracle/v1` weighs GNOT against the dollar, and `waag/bank/v2` mints against that weight.

The feeder bot polls the three exchanges and signs one price per source into the oracle, using each source's registered key. Without the feeder the feed goes stale and freezes. On both chains the feeder runs hosted on Railway, woken every five minutes by cron, so the feed stays fresh without a local machine.

The website is the shopfront. It reads both realms directly from the chosen chain's RPC in the visitor's browser, and it asks Adena to sign bank calls. It never talks to a server of ours, and there is no server to talk to.

The repositories are source code, not runtime. `the_waag` keeps the contract source and tests. `weighouse` keeps the whole product, with the contract source mirrored under `gfeed/`. What runs is on chain.

## Receipts, not claims

Every milestone, deploy, incident and live transaction has a receipt file in `gfeed-runs/`. Start with:

- `gfeed-runs/m8_6_INDEX.md` for the eight live flows signed on Onyx, each with block height and full hash, including a real liquidation.
- `gfeed-runs/m8_8_INDEX.md` for the final sweep: build, copy pass, layout checks at three widths on four pages, live chain probes, production re-proof.
- `gfeed-runs/bank_v2_step10_*` and `bank_v2_step11_*` logs for the bank v2 story: the Onyx deploy and owner-signed flows, the mainnet broadcast heights and hashes, the activation verify, and the feeder funding sends.

Machine checks that run beside the code:

- `app/qa/copy_diff.py` diffs every visible string on the built pages against the copy specimen and the string ledger. Success prints `OK!`.
- `app/qa/layout-invariants.js` checks the real pages in a browser at 1440, 1100 and 390 pixels: nothing clipped, nothing overlapping, no sideways scroll, touch targets at least 44 pixels.
- `app/qa/` also holds the independent Python cross-checks for prices, shares and transaction forensics.

## Run it yourself

The site is static and read only by default. It needs no keys to browse, read prices or view vaults.

```
cd app
npm install
npm run dev              # http://localhost:4321
npm run build            # static output in app/dist
python qa\copy_diff.py   # every visible string checked; prints OK!
```

The layout harness (`app/qa/layout-invariants.js`) runs in a real browser against the dev server at 1440, 1100 and 390 pixels, checking for clipped text, overlap, sideways scroll and touch targets under 44 pixels.

Signing needs the Adena wallet extension, switched to Onyx (chain id `onyx-1`) for test money or to mainnet (chain id `gnoland-1`) for real GNOT. The app never sees a private key. It asks Adena for the address, and Adena signs what the visitor approves.

The oracle and bank are running on mainnet and on Onyx already. To rebuild them from source, use the contract repository, which carries the deploy scripts, the feeder and the test suite: https://github.com/Valorian0108/the_waag

## Limits we disclose

- Onyx is a testnet. WUSD and the faucet there are demo money with no value. On mainnet every coin is real.
- All three feeder keys are run by the project today. The realm is built for multiple operators with a per-source allowlist, but today it is one honest operator per chain. Calling it decentralized would be false.
- One admin key holds config authority over the oracle. The v2 bank's only admin surface is a pause key that can stop new risk and nothing else. Both are disclosed in the security docs.
- Two colluding feeder keys can outvote one honest source. That is inherent to a median of three.
- CoinGecko aggregates some of the same venues read directly, so the three sources are not fully independent.
- The feed publishes only when the feeder runs. Between cycles it goes stale by design, and the site shows the frozen state honestly until two sources are fresh again.
- Prior art exists. Tapster, a staked GNOT-USD oracle, entered Onyx's activation pipeline before this deploy. No claim of being first is made. The difference here is operational: allowlisted exchange sources, a median over the consistent fresh subset with on chain rejection records, a self heal rule proven against a real crash, graded live runs with receipts, and a lending market reading the feed.

## Glossary

- **GNOT**: the native coin of gno.land. On Onyx it is testnet GNOT; on mainnet it is real.
- **WUSD**: the bank's dollar. In bank v2 it is minted only against GNOT collateral and burned on repayment. On Onyx it carries no value; on mainnet it is real.
- **micro-USD**: prices are integers at 1e6 scale, so $0.039012 is stored as 39012.
- **Quorum**: the minimum number of fresh sources needed to publish. Here, two of three.
- **Staleness**: a source or median older than 300 blocks no longer counts as fresh.
- **Collateral ratio**: collateral value divided by debt. Bank v2 mints at 200 percent or above and liquidates below 160 percent.
- **Health factor**: bank v1's measure, collateral value times 75 percent divided by debt. Below 1.00 a vault can be liquidated.

## The name

A weigh house is where a town brought goods to be measured in the open, and trusted the scales over any merchant's word. This one weighs GNOT against the dollar, on chain, every block.

Built under a private build ledger in which every decision was owner approved and logged, every claim carries a receipt, and every bug is documented where it happened.
