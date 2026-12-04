# The Waag — DEMO.md

A self-guided tour of the live feed, and the on-chain receipts for every
dramatic moment in the project's history. Everything here is verifiable by a
stranger: no accounts, no funds, no trust required — just a `gnokey` binary
(or any Onyx explorer for the tx hashes).

RPC for all commands below: `https://rpc.onyx.testnets.gno.land:443` (chain `onyx-1`).
Namespaces: the oracle lives at
`gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1`,
the demo vault at `.../demo/v1`.

---

## Tour 1 — Watch the feed answer (live, right now)

```bash
gnokey query "vm/qrender" -remote https://rpc.onyx.testnets.gno.land:443 \
  -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1:"
```

You should see: the published median in USD and raw 1e6 micro-USD, the height
it was published at, `GetPrice status: ANSWERING` (or a specific REFUSING
reason if the bot is not currently running), quorum state (e.g. `3 of 3
sources fresh (3 consistent, needs 2)`), and a per-source table with price,
age in blocks, status, registered key, and **lifetime rejection count**.

Then the consumer side:

```bash
gnokey query "vm/qrender" -remote https://rpc.onyx.testnets.gno.land:443 \
  -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/demo/v1:"
```

A mock vault valuing an open position through the oracle: entry price, value
now, health %, OK/UNDERWATER — or `*** FEED FROZEN ***` with the reason when
the oracle refuses. The point of the demo: **the consumer inherits the
oracle's honesty** — when the feed freezes, deposits revert and the page says
so instead of showing a stale number.

## Tour 2 — The deviation guard rejecting a 20% lie (real tx hash)

Performed live on Onyx (on the v0 pair; v1 differs only by the O23
self-heal rule below, and the identical drill was replayed end-to-end on v1
paths in gnodev rehearsal — receipt `gfeed-runs/m5_v1_rehearsal.log`):

1. A 4th source `outlier` was registered, keyed to a citizen key (demo-bob):
   **HEIGHT 1456901** (`SourceRegistered` event).
2. demo-bob submitted `54300` = median (45250) **+20%**. The transaction
   succeeded — and was **rejected**: `PriceRejected` event with
   `deviation_bps 2000 > limit_bps 1000, reference 45250`.
   **HEIGHT 1456903, TX `SCvOMLpARQnlOPF/5fIasuHUhpCXgsR+2QJT8DPU3Nc=`**
3. The dashboard afterwards: median **unchanged**, the outlier row showing
   `1 (last 20.00% off)`, quorum unaffected.

The design detail worth noticing: a rejected submission is *recorded, not
erased* — the tx succeeds, the price is not stored, and the refusal is
counted publicly forever. An operator (or attacker's victim) can always see
that a source tried something.

## Tour 3 — The frozen feed (real revert receipts)

Demonstrated live 2026-11-28 by stopping the bot and waiting out the 300-block
staleness window on the v0 pair (receipt `gfeed-runs/m5_onyx_staleness_demo.log`):

| Moment | Receipt |
|---|---|
| Feed stale → `Deposit` **reverts** with "price feed unavailable (...)" | HEIGHT **1468460** |
| Feed frozen → `Withdraw` still **works** (mock funds never held hostage); event records `feed=frozen` | HEIGHT **1468462** |
| Bot restarted → honest submission → median republishes → deposit works again | HEIGHT **1468479** |

v0 remains on-chain exactly as that demonstration left it — median `47744`,
status REFUSING — as a frozen museum exhibit of the incident below.

## Tour 4 — A real flash crash, a real bug, a real fix

The strongest receipt this project has, because it wasn't rehearsed:

1. **2026-11-28 ~07:44 WAT:** GNOT genuinely crashed ~14% ($0.0477 → $0.0411,
   confirmed against Kraken's live ticker). Two sources honestly reported the
   crash (submissions included at HEIGHTS **1469558/1469559**).
2. **The v0 guard rejected all of them** — each honest price was >10% from the
   frozen pre-crash median (47744, published at HEIGHT **1469425**), and the
   old rule let that median anchor judgment forever. Rejection counters on the
   v0 dashboard (`rejected 6, last 13.97% off` / `rejected 5, last 14.11% off`)
   are still on-chain, unfixed, as evidence. A genuine market move had
   deadlocked the feed: **bug, found in production, documented same morning.**
3. **The fix (owner decision O23):** *a median too old to serve is too old to
   judge by.* Once `GetPrice` would refuse the median as stale, the deviation
   guard stands aside so honest sources can re-enter — then re-arms at the
   first fresh publication.
4. **The upgrade (O24):** public gno realms are **immutable** (verified in
   gnolang/gno v1.8.0 `keeper.go`), so the fix shipped as new versions:
   `oracle/v1` **HEIGHT 1478594, TX `LCTNc/RntP8CzjDSSDKQ+HCnExjIwYMX57lrd/Dulo4=`**,
   `demo/v1` **HEIGHT 1478597, TX `+R5XL4OAD3PeKgyT2Hym39Q0nRV886PNiKTd88u8hTI=`**,
   sources re-registered at HEIGHTS **1478727 / 1478731 / 1478734**
   (TXs `hQHaQwIrERxuFnz+vzfCFEkSYsHda2BNP0ngQFeH1KQ=`,
   `TJrXiYImIvhHJ0VPlNXqKwpReHHpNGojR4wZMwi572c=`,
   `EFWWJJKmm9socjpnPAzZP8bSQ+ioM5V/dqpawohdbCk=`).
   First v1 median: **$0.050860, 3-of-3 fresh.**
5. **Proof it works:** the entire incident — crash rejected while fresh,
   freeze, self-heal accepting the crashed price, honest pair republishing,
   opportunistic 82000 outlier rejected 99.81% off — was replayed on v1 in
   gnodev before a single ugnot was spent (`gfeed-runs/m5_v1_rehearsal.log`),
   and a graded 1-hour live run followed: **46 cycles, 44 healthy, zero
   bot-side failures, all rejection counters 0** (`m5_onyx_run3_stop.log`).

## Reproduce everything locally

No testnet needed: `gnodev` runs the full stack. The rehearsal scripts
(referenced in the master build doc §14) deploy all five packages, prove
idempotency, replay the incident on v1, and assert every step. The offline
gates (`m5_v1_gates.sh` pattern) additionally prove the repo's v0 tree is
byte-identical to the on-chain v0 snapshot and run all 212 tests.

## Receipt index (all under `gfeed-runs/` in the project workspace)

| File | What it proves |
|---|---|
| `m5_onyx_run1.log` | Graded run 1: 140 cycles, 3h19m, PASS |
| `m5_onyx_staleness_demo.log` | Tours 3's reverts/recovery |
| `m5_onyx_run2.log` / `m5_onyx_run2_stop.log` | The run during which the crash incident happened |
| `m5_v1_gates.log` | 212 tests + byte-fidelity gates for v1 |
| `m5_v1_rehearsal.log` | Full incident replay on v1 in gnodev |
| `m5_onyx_v1_deploy.log` / `_register.log` / `_demo_v1_deposit.log` | v1 go-live txs |
| `m5_onyx_run3_launch.log` / `m5_onyx_run3.log` / `_stop.log` / `_verdict_chain.log` | Graded run 3: launch, cycles, graceful stop, final chain state + exact balance reconciliation |
| `m6_prereq_security_reading.log` / `m6_audit_greps.log` | Security-pass primary sources + surface greps |
