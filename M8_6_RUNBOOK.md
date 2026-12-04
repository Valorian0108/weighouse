# M8.6 ONYX PROOF — RUNBOOK (assistant proposal, owner approves the session)

Goal per §15: fresh test wallet, Adena on onyx-1, all eight flows against the
LIVE realms, every flow receipted under `gfeed-runs/`, freeze banner observed
live, owner watches or co-signs.

Live state verified 2026-12-03 (height 1598274): oracle **REFUSING**, median
$0.045759 published 40,677 blocks ago, quorum 0/3 fresh. The feed is
naturally stale, so the session starts inside the honest freeze.

## The eight flows

| # | Flow | Page | Phase | Chain call |
|---|------|------|-------|-----------|
| 1 | Faucet (mint test WUSD) | bank #saver | frozen | `Faucet(amountMicroWUSD)` |
| 2 | Deposit (buy shares) | bank #saver | frozen | `Deposit(amountMicroWUSD)` |
| 3 | Withdraw (burn shares) | bank #saver | frozen | `Withdraw(shares)` |
| 4 | Add collateral (GNOT sent with call) | bank #borrower | answering | `AddCollateral()` + send |
| 5 | Borrow | bank #borrower | answering | `Borrow(amountMicroWUSD)` |
| 6 | Repay | bank #borrower | answering | `Repay(amountMicroWUSD)` |
| 7 | Remove collateral | bank #borrower | answering | `RemoveCollateral(amountUgnot)` |
| 8 | Liquidate (watcher red row) | watcher | answering, crashed | `Liquidate(vault, amountMicroWUSD)` |

Wallet connect + the frozen-borrow refusal demo are observed en route, not
counted as flows.

## Session plan (three phases)

### Phase A — the freeze (owner + app only, no feeder, no keys)
Feed is already stale, so this works the moment we start:
- A0. Owner: fresh Adena wallet, switched to Onyx (the app asks via networkInfo).
- A1. Assistant tops the fresh wallet with ~10 GNOT from demo-bob via gnokey
      (WSL) so gas and collateral need no external faucet. Owner confirms the
      top-up tx hash first.
- A2. Owner clicks through flows 1–3 in the app, signing each in Adena:
      Faucet 100.000000 WUSD → Deposit 40.000000 → Withdraw half the shares.
- A3. Freeze demo: Borrow button shows the specimen-5 refusal reason while
      the feed is stale; freeze banner visible; Repay/Withdraw/Faucet stay open.
- Receipts: `m8_6_receipts.sh` snapshot before/after each flow (balances,
      shares, savings); `m8_6_verify_tx.sh` on every hash Adena returns.

### Phase B — unfreeze + borrower lane
- B1. Assistant runs ONE real feeder cycle (M7.4 pattern, proven gas flags) →
      oracle ANSWERING. Snapshot the render before/after.
- B2. Owner signs flows 4–7 in the app, amounts sized to the live median
      (~$0.0458/GNOT, assistant recomputes exact caps from the live render
      at session time and shows them before each click):
      Add collateral 5 GNOT (~$0.229) → Borrow ~0.10 WUSD (well inside 70%)
      → Repay 0.05 → Remove 1 GNOT (HF check computed live in the app).
- Receipts: snapshots + tx verifies + vault rows from the bank render.

### Phase C — the red row (liquidation)
- C1. Owner signs one more Borrow pushing debt toward the cap.
- C2. Assistant crashes the feed within the 10% guard via the feeder keys
      (M7.5 pattern: 45759 → ~41200, one cycle) → vault goes LIQUIDATABLE.
- C3. Owner reloads watcher, sees the red row, signs Liquidate for up to 50%
      of the debt from the same fresh wallet (faucet WUSD pays it).
- C4. Snapshot proves: debt halved (±interest), collateral seized at 110%,
      vault healthy again. Receipts as M7.5.

## Rules of the session
- The app never holds a key. Every mutation is an owner signature in Adena.
  Assistant-side chain actions are limited to: the top-up transfer (A1, owner
  confirms hash first), feeder cycles (B1, C2) — both via existing gfeed keys
  in WSL, both already-proven operations, no new components.
- Every flow is bracketed by `m8_6_receipts.sh <label> <addr>` snapshots and
  every tx hash goes through `m8_6_verify_tx.sh <label> <base64hash>`;
  success = `OK!` verdict (height resolved, ResponseBase.Error null).
- If Adena or the app misbehaves mid-flow: stop, screenshot, log the incident
  in the master doc, fix before continuing. No silent retries of write txs.
- Amounts above are proposals; final numbers are recomputed from the live
  median at session time and shown to the owner before each signature.

## Owner actions needed (all of them)
1. Say go for the session (and pick a time — it takes ~40–60 min with waits).
2. Create/open a fresh Adena wallet and give me its address for the A1 top-up.
3. Sign the eight flows (or watch while I drive the clicks and you sign).
4. Approve the A1 top-up tx and the two feeder cycles as they happen.
