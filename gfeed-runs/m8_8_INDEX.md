# M8.8 — final machine sweep and stamp

**STAMPED by the owner 2026-12-04.** M8 is closed in full (M8.0-M8.8).

Session 2026-12-04 (started 2026-12-03 late evening). The owner asked for the
final pass. No new features, no design changes. This file records what the
machines checked and what came back.

## Decisions in this milestone

The owner approved the final sweep, the footer status fix found mid-sweep (see
FINDING below), the Vercel project rename (canonical URL `weighouse.vercel.app`),
and the stamp closing M8.8. The hackathon demo video is the owner's own task.
The on-chain tx table stays out of About (owner decision 2026-12-03).

## Machine checks

| Check | Command | Result |
|---|---|---|
| Build | `npm run build` in `app/` | 4 pages built, Complete |
| Copy pass (Python) | `python qa\copy_diff.py` | `OK!` — every visible string specimen-verbatim, ledged, or mechanical |
| Geometry 1440 | `qa/layout-invariants.js` via temp driver | home 7/7, bank 8/8, watcher 9/9, about 10/10 — all pass |
| Geometry 1100 | same | home 7/7, bank 8/8, watcher 9/9, about 10/10 — all pass |
| Geometry 390 | same | home 7/7, bank 8/8, watcher 9/9, about 10/10 — all pass |

The harness and driver were temp files under `app/public/`, deleted after use,
deletion verified. (In M8.7 a wrong cleanup path let them slip into a commit;
not repeated.)

## Live chain probe (direct RPC, vm/qrender, base64 data as the chain requires)

| Field | Value |
|---|---|
| Chain height at probe | 1602356, later 1616953 |
| Feed state | FROZEN, `REFUSING (median is stale)` |
| Median | $0.039012, published at height 1599504 |
| Source ages | coingecko 2867, kraken 2869, kucoin 2871 blocks (all STALE) |
| Quorum | 0 of 3 fresh, needs 2 |
| Pool supplied | 1100.000117 WUSD |
| Borrowed out | 0.149117 WUSD |
| Liquidity (cash) | 1099.851008 WUSD |
| GNOT collateral | 8.102371 GNOT |
| Savers / borrowers | 1 / 2 |
| Vaults visible | 2, one OK, one FROZEN (numbers kept as evidence) |

## Live page probe (dev server, real browser)

| Page | Result |
|---|---|
| Home | source rows injected (kucoin $0.039012 STALE), stamp `REFUSING · 0 of 3 fresh`, check-on-chain button present, median and publish height rendered |
| Bank | loads, wallet values `—` by design until Adena connects, pool reads fine |
| Watcher | both vault rows render, frozen state shown, scan line written |
| About | receipts panel present, no tx table (owner's order), footer static line correct |

## FINDING found by the sweep, fixed with owner approval

Shared footer `#foot-status` was only ever written by `index.astro`, so bank,
watcher and about sat at "Reading Onyx…" forever even though their reads
succeeded. Same species as the M8.7 rail gap. The owner approved the fix.

- bank + watcher now write the live line after each successful poll
- about writes one honest static line: `Onyx testnet · onyx-1` (it reads nothing)
- new string ledged as COPY-PROPOSAL
- verified live in the browser: bank `Onyx · oracle height 1616953 · bank height
  1616953 · checked 11:04:02 AM`, watcher same at `11:03:59`, about
  `Onyx testnet · onyx-1`
- geometry re-run after the fix: 12/12 frames green again; copy pass `OK!` again

## Commits

The public history was consolidated into a single import commit on 2026-12-04
by owner decision. Session-level commit hashes are kept in the private build
record.

## Production re-proof

The O49 URL `weighhouse.vercel.app` returned 404 DEPLOYMENT_NOT_FOUND on every
edge after the push, while `weighouse.vercel.app` (repo spelling) served today's
bytes. The re-proof therefore ran against the working alias, in a real browser:

| Page | Result |
|---|---|
| Home | footer live (`Onyx · oracle height 1617039 · bank height 1617039 · checked 11:09:20 AM`), stamp `REFUSING · 0 of 3 fresh · published at height 1599504 on onyx-1 · refuses below quorum 2`, check button present and clicked: `On chain at height 1599754. Success.` |
| Watcher | footer live (`… height 1617046 … checked 11:09:41 AM`) |
| About | footer `Onyx testnet · onyx-1`, no tx table |

Production shot: `gfeed-runs/m8-shots/m8_8_production_home.jpeg`.

**RESOLVED 2026-12-04:** the project was renamed in Vercel, so
`weighouse.vercel.app` is canonical; README line 3 updated to it. The demo
video is reserved by the owner.

## What M8.8 is not

No design changes, no new features, no feeder cycle. The feed stays FROZEN and
the site tells the truth about it. The stamp is the owner's word, not the
machine's.
