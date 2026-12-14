# Bank v2 Step 8 receipt index

One index for every Step 8 verification receipt, per the acceptance line
in BANK_V2_IMPLEMENTATION_PLAN.md: everything green, one receipt index,
no open finding left undisclosed. Run date 2026-12-13, branch `mainnet`,
all receipts in `gfeed-runs/`.

| Receipt | What it proves | Result |
|---|---|---|
| `bank_v2_step8_security_greps.log` | The security surface probes A1 to A25 behind `docs/BANK_V2_SECURITY.md`: 26 exported functions, identity guards on all 9 mutators, coin guards on all 9, one fresh-per-call banker site, 9 audited ledger sites, no recover/revive, gates and price-read order, 45-test inventory, cdpmath purity | `GREPS_DONE`, every probe answered |
| `bank_v2_step8_security_gotest.log` | The bank v2 suite: fmt diff clean, lint clean, 45/45 tests green, including `TestSecuritySplitFreshPairRefusesAtomically` (D2) and `TestPauseRefusesAttachedCoins` (FV3) | `FMT_OK LINT_OK ok . 9.85s` |
| `bank_v2_step8_cdpmath_gotest.log` | The cdpmath suite with the new post-deposit bound cases (FV2) | `FMT_OK LINT_OK ok . 3.02s` |
| `bank_v2_step8_python_crosscheck.log` | The independent Python accounting model on the same fixtures A to H plus a 25,000-operation seeded run covering bad debt, refunds, dust and pool excess | `OK! every fixture matched the independent model and every invariant held` |
| `bank_v2_step8_gnodev.log` | The combined live rehearsal on a fresh gnodev chain: all six unit gates exit 0; repeat-mint ceiling accounting exact (FV1); per-position cap refused; Pause with attached coins refused (FV3); short pause matrix; the D2 split-fresh-pair proof live (staleness window shortened to 20 through the oracle's own admin SetConfig, pumped stale, split 45000/90000, GetPrice refuses with "published median is stale" while the bank precheck passes, mint/remove/liquidate/GNOT-repay all refuse atomically with the oracle message and not the bank frozen message, price-free repay stays open, self-heal republishes 45000, config restored to 300); pool custody reconciled to the ugnot (3000000000ugnot booked and held); final dashboard exact | `OK! bank v2 step 8 proven on gnodev: repeat-mint ceiling accounting exact, caps enforced, pause refuses coins, split fresh pair refused atomically with the oracle stale message and self-healed` |
| `bank_v2_step8_node.log` | Supporting gnodev node output during the rehearsal (deliberately untracked, like the earlier step node logs) | not a gate |

Cross-references:

- `docs/BANK_V2_SECURITY.md`: the written security review. Findings FV1
  to FV4 (all fixed pre-deploy), disclosures D1 (liquidation ratio
  boundary below 110 percent, pinned by fixture H) and D2 (split fresh
  pair precheck edge, pinned by
  `TestSecuritySplitFreshPairRefusesAtomically` and rehearsed live),
  inherited FB1/FB2 restated.
- `build-scripts/bank_v2_step8_gnodev.sh`: the rehearsal script.
- `build-scripts/bank_v2_step8_security_greps.sh`: the surface-grep
  receipt generator.
- `build-scripts/bank_v2_accounting_crosscheck.py`: the independent
  Python model.

No open finding is left undisclosed: every defect found this step was
fixed and pinned by tests before any deployment, and both structural
limitations are written down with proofs in Gno and Python.
