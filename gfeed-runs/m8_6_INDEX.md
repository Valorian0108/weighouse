# M8.6 Onyx proof session — receipt index

Session 2026-12-03, ~15:05–16:40 UTC. Owner present; owner signed all eight
flows in Adena from fresh wallet `g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n`.
Success marker in every log is `OK!`. Full narrative in the project's private
build record, entry "M8.6 ONYX PROOF — CLOSED".

## Prep

| File | What it proves |
|---|---|
| `m8_6_topup.log` | alice → fresh wallet 8 GNOT, tx `b4AQ5DcvS056aqrTDp9BhTwQ2kGAdSx2zK5Z+UQhMXc=` @1598564 |

## The eight flows (all verified via /tx with events)

| # | Flow | Height | Hash |
|---|---|---|---|
| 1 | Faucet 100 WUSD | 1598671 | `tJGzgYr3+2muwIpw6tAvePd0U1Sq0Ghu7T3yUyp/LaA=` |
| 2 | Deposit 40 WUSD | 1598679 | `6HpOi/O0J2CIEAAdY38StkZCsHEriw3Ln8PpndOaXq0=` |
| 3 | Withdraw all shares (paid 39,999,999; 1 micro dust) | 1598687 | `RwcfAptW75cwfg9GktiMWeC0psjjlkOAvOJaQb7IrKs=` |
| 4 | AddCollateral 5 GNOT | 1598936 | `mcYTgvgcrgFY96LGcjrKI00eS735DOtPjtw5RacTz78=` |
| 5 | Borrow 0.10 WUSD | 1598940 | `adywsISNaO6YC9xdJeVN9+h2395ENOOyBWgEFm1hvJ8=` |
| 6 | Repay (0.5 typed, clamped to 99,999 owed) | 1598945 | `mnxC8nBnwfg6dmqbSeDpfaLbXeIDKZSBkxsdeP8sUSM=` |
| 7 | RemoveCollateral 1 GNOT | 1598949 | `kHHNHzaU46W7lusDc+5nMANcvm6f63peLAuYQrsax44=` |
| 8 | Liquidate (owner on own red row; repaid 59,998, seized 1,691,711 ugnot) | 1599754 | `TvdTHtqbdEK51p9T3GHtm9jROLxl8rxEmAAipQGsAl4=` |

| File | What it proves |
|---|---|
| `m8_6_tx_receipts.log` | Per-flow broadcast confirmations as they happened |
| `m8_6_tx_forensics.log` | Hashes 1–7 reconstructed from chain (no tx_search on Onyx) + flow 8; each verified with events |
| `m8_6_snapshots.log` | Before/after bracketing snapshots for every phase, incl. final state vault 2.308289 GNOT / 0.060001 WUSD / OK |

## Feeder cycles (owner-approved, one at a time)

| File | What it proves |
|---|---|
| `m8_6_unfreeze.log` | Phase-B cycle → ANSWERING $0.043170 @1598826; Phase-C unfreeze → ANSWERING $0.043108 @1599418 |
| `m8_6_crash.log` | Crash: three feeder-key `SubmitPrice` @39012 (−9.50%, inside guard) @1599500/1599502/1599504, owner row LIQUIDATABLE 0.97 |
| `m8_6_liq_rehearsal.log` | Simulate-only proof of the watcher's exact Liquidate m_call shape before the owner's real signature |

## Screenshots (`m8-shots/`)

| File | What it shows |
|---|---|
| `m8_6_refusal_visible_1440.jpeg` | Owner-caught defect #1 fixed: refusal reason as visible text, not hover tooltip |
| `m8_6_watcher_liq_lane_1440.jpeg` | Owner-caught defect #2 fixed: the missing Liquidate lane on Watcher |

## Findings carried forward

- Debt-index share flooring books debt ~1–2 micro below the drawn amount when
  prior debt exists (borrow 0.12 booked 0.119999; liquidation repaid 59,998 of
  the 59,999 half). Favors the borrower, bounded dust, disclosed not patched
  (v1 immutable per O24/O26).
- Two owner-caught UI defects, both fixed in-session with copy pass + geometry
  receipts: hidden refusal reasons, missing Liquidate button.
