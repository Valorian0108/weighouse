# weighhouse

<img src="app/public/logo/weighhouse-mark.png" alt="weighhouse logo" width="240" />

A GNOT/USD price oracle and a WUSD lending bank on the gno.land Onyx testnet. Every number the site shows is read from the chain in the visitor's own browser. When the oracle cannot be sure of the price, it refuses, and the whole site says so before you sign anything.

The product name is **weighhouse**. The repository and deployment domain are spelled **weighouse**.

```
KuCoin   ─┐
Kraken   ─┼──> feeder bot ──signs──> waag/oracle/v1 ──price──> waag/bank/v1
CoinGecko─┘     (Go)                 median, quorum, freeze    lend, repay, liquidate
                                                                        │
                                        weighhouse site  <──────────────┘
                                        reads Onyx from the browser, signs only via Adena
```

## What it is

weighhouse is a GNOT/USD price oracle and a WUSD lending bank on the gno.land Onyx testnet. Three exchanges feed prices through allowlisted keys; the contract takes the median of the fresh, consistent sources and refuses to answer when it cannot be sure. The bank lends WUSD against GNOT and closes new risk while the feed is frozen, and the site reads the chain directly in your browser so every number is checkable. Every transaction, deploy and incident has a public receipt.

## Live now

| What | Where |
|---|---|
| Web app | https://weighouse.vercel.app |
| Oracle realm (gnoweb) | https://onyx.testnets.gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1 |
| Bank realm (gnoweb) | https://onyx.testnets.gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1 |
| Contract source repo | https://github.com/Valorian0108/the_waag |

The app reads Onyx directly over CORS. There is no backend, no relay, no CDN, no third party at runtime, and no server that can move funds. Only the visitor's wallet can sign.

## The law: freeze before you lie

The oracle publishes the median of the fresh, consistent sources. A source is fresh for 300 blocks. Answering needs at least two of three sources fresh. Below quorum, or stale, `GetPrice` refuses instead of returning a doubtful number, and the bank refuses every action that would open new risk (borrow, remove collateral, liquidate) while repay, withdraw, deposit, add collateral and faucet stay open.

A frozen feed is shown as frozen, with the reason, on every page and mid-page in the confirmations. Nothing is hidden and nothing is guessed while the feed is down. This is the whole idea of the product: a refusal you can see is worth more than a number you cannot trust.

| Rule | Value |
|---|---|
| Staleness | 300 blocks |
| Quorum | 2 of 3 sources fresh |
| Deviation limit | 10 percent |
| Price scale | micro-USD, 1e6 |
| Max borrow | 70 percent of collateral value |
| Liquidation threshold | health factor below 1.00, where HF is collateral value times 75 percent divided by debt |
| Liquidator bonus | 10 percent |
| Close factor | 50 percent per call |
| Borrow APR | 10 percent at zero utilization, 100 percent at full |
| Interest split | 90 percent savers, 10 percent protocol reserve |
| Protocol seed | 1,000 WUSD locked forever, redeemable by nobody |

## What a visitor can do today

- **Home.** Live median, each source's price, age and status, the publish height, and the freeze state, all read from Onyx at page load.
- **Bank.** Faucet free test WUSD, deposit and withdraw savings shares, add or remove GNOT collateral, borrow and repay WUSD. Every confirmation shows the full transaction hash with a **Check on chain** button that asks Onyx for that hash and prints the answer in visible text.
- **Watcher.** Every vault with its health factor and state, the liquidation rules, and a liquidation lane for anyone to use. Liquidations ran live, including a vault owner liquidating their own vault.
- **About.** The parameters, the security wall, the freeze explanation and the receipts.

WUSD is the bank's own test dollar, minted by an open faucet, and carries no real value. GNOT collateral is real testnet GNOT.

## How to use the live app, step by step

These steps assume a desktop browser with the Adena wallet extension.

**Step 1. Open the site.** Go to https://weighouse.vercel.app/. The stamp under the hero says ANSWERING or REFUSING and the height the price was published at. If it says REFUSING, read the reason before you sign anything.

**Step 2. Install Adena.** The app signs only through the Adena wallet extension. Install it, then let the app ask Adena to switch to Onyx (chain id `onyx-1`) when you connect. No key ever leaves the wallet.

**Step 3. Connect.** Open the Bank page and click **Connect Adena**. Approve the connection. The wallet strip shows your address, your GNOT and WUSD balances, and the current chain height.

**Step 4. Mint test dollars.** In Savings, choose **Faucet**, enter an amount up to 1,000 WUSD, and sign in Adena. The faucet has no cooldown and needs no permission. WUSD is demo money with no value.

**Step 5. Save, if you want the saver side.** Choose **Deposit**, enter WUSD, and sign. Deposits buy shares of the pool. Shares earn 90 percent of the interest borrowers pay. Withdraw any time, and withdrawals stay open even while the feed is frozen.

**Step 6. Borrow, if you want the borrower side.** In Your vault, choose **Add collateral**, enter GNOT, and sign. The GNOT is sent with the call. Then choose **Borrow**, enter WUSD up to 70 percent of the collateral's value at the live median, and sign. Interest accrues every block and there is no due date.

**Step 7. Repay or withdraw.** Repay in Your vault, or withdraw savings in Savings. Both stay open while the feed is frozen. Remove collateral only while the vault stays healthy; it refuses while the feed is frozen.

**Step 8. Watch the health factor.** A vault below 1.00 can be liquidated by any visitor, up to 50 percent of its debt per call, with a 10 percent bonus to the liquidator. The Watcher page lists every vault, the rules, and the liquidation lane.

**Step 9. Check any transaction.** Every confirmation shows the full hash and a **Check on chain** button. The button asks Onyx for that hash and prints the answer in visible text.

While the feed is frozen, borrow, remove collateral and liquidate refuse. Repay, withdraw, deposit, add collateral and faucet stay open. The rail under the nav says so on every page.

## How the pieces fit

| Piece | Language | Job |
|---|---|---|
| `waag/oracle/v1` realm | Gno | registers sources and their keys, applies the deviation guard, takes the median, enforces staleness and quorum, publishes refusals on chain |
| `waag/bank/v1` realm | Gno | WUSD savings shares, GNOT collateral, borrowing, repayment, liquidation, all priced through the oracle |
| `app/` | Astro, plain JS | the site; reads the chain directly in the browser, signs only through the visitor's Adena wallet |
| `gfeed/bot/` | Go | the feeder: polls KuCoin, Kraken and CoinGecko, signs one submission per source with that source's allowlisted key |

The oracle math is integer only, fixed point at 1e6 micro USD, in a pure package with its own tests. The bank mirrors the same BigInt arithmetic in the app so previews match the chain to the micro.

## How the oracle weighs a price

Three exchanges are registered as sources, each bound on chain to exactly one feeder key.

- **Allowlist.** Only the registered key may submit for its source. A wrong key reverts, and a realm calling on a user's behalf reverts too, because every privileged entry point checks that the caller is the user.
- **Deviation guard.** Each quote is judged against the consistent fresh sources, never against itself. A quote more than 10 percent off is rejected, counted and emitted on chain with its exact deviation. The transaction succeeds, the price is not stored, and the rejection count is public.
- **Median.** The published price is the median of the fresh consistent subset. One bad quote cannot move a median, and a disagreeing pair freezes the feed instead of publishing a coin flip midpoint.
- **Quorum and staleness.** A source is fresh for 300 blocks, and answering needs two of three. Below that, `GetPrice` refuses.
- **Self heal.** A real market crash once deadlocked the guard, because every honest crash price was rejected against the frozen pre-crash median. The v1 rule says a median too old to serve is too old to judge by: while the feed is already refusing, the guard stands aside and lets honest sources back in, then re-arms when a fresh quorum publishes. Gno realms are immutable, so this shipped as v1 rather than as a patch.
- **Math.** Integer only, fixed point at 1e6 micro USD, in a pure `feedmath` package with its own tests.

The evidence behind those rules: 212 automated tests, including adversarial cases (poisoned sources, wrong keys, outlier pairs, impersonator realms), permutation tests proving the median never depends on submission order, and a replay of the crash incident. An independent Python checker re-derived every expected number and caught two bugs, one in the tests and one in itself. A security pass against gno.land's own threat taxonomy is in `gfeed/docs/SECURITY.md`, and every key event carries a transaction hash in `gfeed/docs/DEMO.md`.

## The Waag and weighhouse

A waag is a weighing house, the building where a town checked its scales. The two realms carry that name because they are the scales and the vault: `waag/oracle/v1` weighs GNOT against the dollar, and `waag/bank/v1` lends against that weight.

The feeder bot polls the three exchanges and signs one price per source into the oracle, using each source's registered key. Without the feeder the feed goes stale and freezes.

The website is the shopfront. It reads both realms directly from the Onyx RPC in the visitor's browser, and it asks Adena to sign bank calls. It never talks to a server of ours, and there is no server to talk to.

The repositories are source code, not runtime. `the_waag` keeps the contract source and tests. `weighouse` keeps the whole product, with the contract source mirrored under `gfeed/`. What runs is on chain.

## Receipts, not claims

Every milestone, deploy, incident and live transaction has a receipt file in `gfeed-runs/`. Start with:

- `gfeed-runs/m8_6_INDEX.md` for the eight live flows signed on Onyx, each with block height and full hash, including a real liquidation.
- `gfeed-runs/m8_8_INDEX.md` for the final sweep: build, copy pass, layout checks at three widths on four pages, live chain probes, production re-proof.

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

Signing needs the Adena wallet extension, switched to Onyx (chain id `onyx-1`). The app never sees a private key. It asks Adena for the address, and Adena signs what the visitor approves.

The oracle and bank are running on Onyx already. To rebuild them from source, use the contract repository, which carries the deploy scripts, the feeder and the test suite: https://github.com/Valorian0108/the_waag

## Limits we disclose

- Onyx is a testnet. WUSD and the faucet are demo money with no value.
- All three feeder keys are run by the project today. The realm is built for multiple operators with a per-source allowlist, but on this testnet it is one honest operator. Calling it decentralized would be false.
- One admin key holds config authority. That is a mainnet blocker until a governance path replaces it.
- Two colluding feeder keys can outvote one honest source. That is inherent to a median of three.
- CoinGecko aggregates some of the same venues read directly, so the three sources are not fully independent.
- The feed publishes only when the feeder runs. Between cycles it goes stale by design, and the site shows the frozen state honestly until two sources are fresh again.
- Prior art exists. Tapster, a staked GNOT-USD oracle, entered Onyx's activation pipeline before this deploy. No claim of being first is made. The difference here is operational: allowlisted exchange sources, a median over the consistent fresh subset with on chain rejection records, a self heal rule proven against a real crash, graded live runs with receipts, and a lending market reading the feed.

## Glossary

- **GNOT**: the native coin of gno.land. On Onyx it is testnet GNOT.
- **WUSD**: the bank's own test dollar, minted by an open faucet. No real value.
- **micro-USD**: prices are integers at 1e6 scale, so $0.039012 is stored as 39012.
- **Quorum**: the minimum number of fresh sources needed to publish. Here, two of three.
- **Staleness**: a source or median older than 300 blocks no longer counts as fresh.
- **Health factor**: collateral value times 75 percent divided by debt. Below 1.00 a vault can be liquidated.

## The name

A weigh house is where a town brought goods to be measured in the open, and trusted the scales over any merchant's word. This one weighs GNOT against the dollar, on chain, every block.

Built under a private build ledger in which every decision was owner approved and logged, every claim carries a receipt, and every bug is documented where it happened.
