# weighhouse bank v2 security review

Security pass for the v2 bank realm
(`gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2`) and
its pure math core
(`gno.land/p/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/cdpmath/v0`),
written as the Step 8 deliverable of BANK_V2_IMPLEMENTATION_PLAN.md.
v2 replaces bank v1 (docs/SECURITY.md Part II) and builds on the audited
`oracle/v1` and `feedmath/v0` (Part I). Findings inherited from those
passes are restated below in v2 terms.

**Status: audit complete 2026-12-13. Zero critical findings.** Three
defects were FOUND AND FIXED during this pass, before any deployment
(FV1, FV2, FV3, plus hygiene item FV4). Two structural limitations are
disclosed rather than patched (D1 and D2, section 6). Two oracle
findings are inherited as accepted disclosures (FB1, FB2). Owner
sign-off: pending.

---

## 1. Method

Same discipline as Parts I and II: primary sources on disk (gnolang/gno
v1.8.0, WSL `~/gno-src`), never memory. Every production symbol of the
bank and of cdpmath was read line by line during this pass:

| File | Content |
|---|---|
| `bank.gno` | state, init, custody helpers (`sentUGNOT`, `refuseSentCoins`, `sendGNOT`), position storage |
| `admin.gno` | the whole admin surface: one pause key |
| `borrowing.gno` | Mint, Repay, AddCollateral, RemoveCollateral, RepayWithGNOT |
| `liquidate.gno` | Liquidate, including dust, bad debt and reserve absorption |
| `saving.gno` | DepositWUSD, WithdrawWUSD, the share ledger |
| `feed.gno` | the frozen-feed gate: check first, call second, never catch |
| `render.gno` | dashboard and help (must never panic) |
| `views.gno` | the 14 read-only pool/position views |
| `cdpmath/v0/cdpmath.gno` | every constant and every arithmetic rule, pure |

Cross-realm behavior relies on primary sources verified in Part II and
re-checked where v2 differs: the grc20 `Token`/`PrivateLedger` split
(`p/nt/grc20/v0/token.gno`: the exported token's method surface is
read-only, every mutator lives on the unexported ledger), the banker
SECURITY note (`gnovm/stdlibs/chain/banker/banker.gno`: a stored banker
is an irrevocable grant of spending authority), `unsafe.OriginSend()`
semantics, and the cross-realm panic contract (realm-author guide §6.1:
a panic raised in a realm-borrowed frame cannot be swallowed by another
realm; the whole transaction aborts). The oracle side of the split-feed
analysis (D2) was read from `oracle/v1/guards.gno`: the O23
deviation-guard stand-aside, `consistentSubset`, and `recompute`.

Surface greps are receipted in
`gfeed-runs/bank_v2_step8_security_greps.log` (probes A1 to A25). Every
number in section 2 reproduces a probe from that log.

Gates at audit time:

| Gate | Result | Receipt |
|---|---|---|
| bank v2 fmt, lint, test | green, 45/45 tests | `gfeed-runs/bank_v2_step8_security_gotest.log` |
| cdpmath fmt, lint, test | green | `gfeed-runs/bank_v2_step8_cdpmath_gotest.log` |
| independent Python model | ALL PASSED: fixtures A to H plus a 25,000-operation seeded run covering bad debt, refunds, dust and pool excess | `gfeed-runs/bank_v2_step8_python_crosscheck.log` |
| live gnodev rehearsal (Step 8 combined) | see receipt index | `gfeed-runs/bank_v2_step8_gnodev.log` |

The guide's threat model applies verbatim: an attacker can deploy their
own realm importing ours, call any exported function, and hold any
pointer we return. They cannot use reflection or unsafe (absent in Gno)
and cannot read our unexported state.

---

## 2. Surface inventory

All counts from the greps receipt (A1 to A25).

- 26 exported functions: 9 mutators, 16 read-only views (`Admin`,
  `Paused` and the 14 in `views.gno`), and `Render`.
- Every mutator derives caller identity from the frame: the 8 user
  entries through `requireUserCall` (`cur.Previous()` under
  `IsUserCall()`), `Pause` through `assertAdmin` (same guard plus an
  address comparison). No exported function takes an identity
  parameter. `Liquidate(borrower)` names the position to liquidate
  (permissionless liquidation is the design), never the caller.
  (A3, A4, A13)
- Exported package-level names: `Token` (a `*grc20.Token`, read-only
  method surface) and data constants only: `Asset`, `OraclePath`, token
  metadata, event names. (A2, A15)
- Zero pointer-returning exported functions (A17). Zero realm-typed
  stored state (A14). Zero bare `IsUser()` (A13).
- `banker`: exactly one construction site, inside `sendGNOT`, fresh per
  call, `BankerTypeRealmSend`, never stored, never passed outward. (A6)
- `unsafe`: `OriginSend()` at exactly two sites, `sentUGNOT` and
  `refuseSentCoins`. (A7)
- The WUSD mint/burn authority (`ledger`) is unexported with 9 audited
  sites: 3 Mints (user principal, pool fee cut, reserve fee cut),
  4 Burns (WUSD repay, GNOT-repay from the reserve, liquidator repay,
  bad-debt absorption), 2 Transfers (savings in, savings out). (A8)
- Both avl trees (`positions`, `saverShares`) are unexported package
  vars; nothing returns them or their nodes; the single `Iterate`
  callback is our own closure in render. (A10, A19)
- `cross()` at exactly one site: `grc20reg.Register` during init. (A11)
- No `recover()` or `revive()` in production code (A9). No time, rand
  or HTTP (A18). Imports: strconv, strings, chain, chain/runtime,
  chain/banker, chain/runtime/unsafe, nt/avl, nt/grc20, nt/grc20reg,
  cdpmath, oracle. (A12)
- Every mutation is event-logged: 11 emit sites covering deploy, pause,
  mint, repay, collateral add, collateral remove, GNOT repay, bad debt,
  liquidation, deposit, withdraw. (A21)
- Price reads precede state writes in all four price-dependent entries
  (Mint, RemoveCollateral, RepayWithGNOT, Liquidate): the gate
  (`mustFeedAnswering`) and the read (`gnotPrice`) are the first
  state-touching operations in each. (A20 plus line-by-line read)
- cdpmath: 19 exported pure functions, zero imports, zero package
  vars, zero function-typed parameters. (A23 to A25) It cannot touch
  chain state even if it wanted to.

---

## 3. The five taxonomy classes vs. the v2 surface

| Class | Attack | v2 exposure | Verdict |
|---|---|---|---|
| 1a/1b cur-disclosure | A hostile interface implementation captures a `cur realm` we hand it | No interfaces declared. `cur` leaves the realm only at sanctioned stdlib sites: `banker.NewBanker` (fresh per call, dropped), `grc20.NewToken` (init), `grc20reg.Register` (init) | N/A by surface absence |
| 2 designation-forgery | A public method trusts a caller-supplied identity | Identity is always `cur.Previous().Address()` under `IsUserCall()`, in exactly two helpers that every mutator calls. The one `address` parameter (`Liquidate(borrower)`) is data | Defended. TestRealmCallersRefused, TestPauseRejectsRealmCall, and every abort test crosses realms with a SetRealm'd caller |
| 3 impl-substitution | A public function accepts an open interface; the attacker supplies a lying impl | No exported function accepts an interface or function value | N/A by surface absence |
| 4 closed-over-authority | A constructor or setter takes attacker-controllable callbacks | No constructors or setters take callbacks; cdpmath takes no function parameters at all | N/A by surface absence |
| B-vector avl laundering | An attacker passes a top-level `/p/` callback into a tree we allocated | Both trees are unexported and unreachable; the only `Iterate` callback is our own closure | Defended by unreachability |

---

## 4. Coin handling (deploy checklist item 8)

v2 moves real value in both directions, so the coin rules are strict:

- Incoming GNOT is read ONLY from `unsafe.OriginSend()` via `sentUGNOT`:
  exactly one coin type, ugnot, positive, else the call refuses instead
  of guessing. Used by the three coin-taking entries (Mint,
  AddCollateral, RepayWithGNOT).
- The six coin-free entries (Pause, Repay, RemoveCollateral, Liquidate,
  DepositWUSD, WithdrawWUSD) call `refuseSentCoins` before any state
  work: a mistaken attachment reverts with its coins instead of becoming
  an orphaned donation. The Pause guard is FV3, found and fixed during
  this pass; the v1 equivalent (FB3) predates v2's Pause entry.
- Outgoing GNOT flows only through `sendGNOT`: a banker built fresh in
  each call, `BankerTypeRealmSend`, one site, never stored. This is the
  guide's loudest warning (a stored banker is an irrevocable spending
  grant) and the structural answer is a single audited construction
  site.
- WUSD moves only through the unexported `ledger` at the 9 audited
  sites. The exported `Token` var exposes read-only getters only.

---

## 5. v2 threat model

| # | Threat | Defense in code | Residual risk |
|---|---|---|---|
| TV1 | Stored-banker capture: a callee stashes a banker and spends it in later transactions | One fresh-per-call site (A6); nothing else in the package reaches `banker.` | None known |
| TV2 | WUSD printed without debt | v2 has NO faucet: the v1 permissionless faucet (FB5) is gone. Every WUSD is born in Mint against booked debt and attached collateral, inside the 5,000 WUSD system ceiling and the 1,000 WUSD per-position cap | None known |
| TV3 | Debt-ceiling accounting error on repeat mints | FV1, fixed this pass: the ceiling counts only the new principal plus fee against the remaining headroom. TestMintSystemCeiling, TestMintSystemCeilingCountsOnlyNewDebt | None after fix |
| TV4 | Share rounding or pool excess crossing the proven int64 headroom | FV2, fixed this pass: `SharesForDeposit` validates the post-deposit pool, share and excess bounds before the realm moves custody. TestDepositCannotCrossPoolExcessCap, Python pool_excess coverage | None after fix |
| TV5 | First-depositor and share-price manipulation | While no shares exist every fee goes to the reserve, so the first depositor cannot capture fees earned before they joined; DepositWUSD sweeps any pre-existing pool WUSD to the reserve defensively (TestFirstDepositorCannotCapturePreExistingPool). The share price moves ONLY through protocol fee cuts: direct donations to the pool address never touch `poolWusdMicro`, because pricing uses accounting totals, not balances. Both roundings floor in the pool's favor (TestSecondDepositorRoundingFavorsPool) | None known |
| TV6 | Pause-key abuse | The whole admin surface is one bool that stops Mint, RemoveCollateral and Liquidate. It cannot move funds, change a parameter, mint, burn, or touch repays and savings. Every flip emits BankPause with the admin address | A stolen key freezes new risk indefinitely: griefing, not theft. Disclosed |
| TV7 | Coins orphaned by attaching them to Pause | FV3, fixed this pass + TestPauseRefusesAttachedCoins | None after fix |
| TV8 | Unjust liquidation or underpriced minting via a false median | Inherited from the oracle (FB1): deviation guard, consistent-subset cull, event trail. The bank adds nothing an attacker must defeat; it trusts the median exactly as designed | Two of three colluding feeder keys still win, and in v2 the prize is real collateral. This remains the single largest risk of the system and it lives at the oracle layer |
| TV9 | Pricing off a stale median inside the O23 window | Inherited (FB2): the window exists only because the alternative deadlocked the feed permanently (owner-approved, incident-proven) | Liquidations and mints can price off a median up to 300 blocks old after a fast crash |
| TV10 | Split fresh pair: the raw precheck passes while the oracle refuses | D2, section 6. Every price-dependent entry reads the price before its first write, so the refusal is an atomic whole-tx abort. TestSecuritySplitFreshPairRefusesAtomically pins the refusals, full state and custody equality, the open price-free exit, and the self-heal | Cosmetic: a raw fresh-count readout can say answering while calls refuse. Disclosed |
| TV11 | Deep liquidation pushes the position ratio down | D1, section 6. The ratio-improvement property is claimed and tested only above 110 percent (TestPropertySolventLiquidationRatioImproves); the boundary is pinned by fixture H (TestPropertyFixtureHDeepLiquidationRatio) with every accounting and custody invariant holding | A disclosed property of bonus-liquidation designs, not an accounting defect |
| TV12 | Hidden losses | Uncovered debt becomes explicit `badDebt`; the reserve absorbs what it can with a visible Burn; BadDebtEvent discloses written-off, absorbed and uncovered amounts; the dashboard carries a permanent bad-debt line | Uncovered bad debt has no automatic backstop in phase 1. It stays disclosed on the dashboard until a future mechanism addresses it |
| TV13 | Custody drift: accounting totals diverging from held value | `balance(pool) = totalCollateral + reserveGnot` and the supply/debt/pool/reserve identities are checked after every move in the scenario suite (`scenarioInvariants`) and across 25,000 seeded operations in the Python model; the rehearsal reconciles live | None known |
| TV14 | Confused deputy: a realm calling through with its own user | `IsUserCall()` inside both identity helpers; realm callers are refused and tested | None known |
| TV15 | Dashboard bloat via dust positions | Rows cost the spammer real gas plus real GNOT; zero-collateral zero-debt rows are skipped in render | Accepted, same class as FB4 |
| TV16 | Reserve as a rug surface | No withdrawal path exists. Reserve WUSD's only consumer is bad-debt absorption; reserve GNOT only accumulates (dust, GNOT repays). Parameters are fixed at deploy with no setter | Locked value by design |
| TV17 | Partial state left by a refused call | All price reads precede all writes (A20); panics abort the whole transaction (guide §6.1); the security test asserts snapshot equality across every refusal | None known |

---

## 6. Disclosed limitations

These are properties of the chosen design, stated plainly because a
security review that hides its edges is worse than no review.

### D1. Liquidation improves the position ratio only above 110 percent

The design spec claims a liquidation always improves a position's
collateral ratio. That claim is mathematically false below 110 percent,
and the bank does not pretend otherwise.

Derivation. Let V be the collateral value and D the debt, so the ratio
is R = V/D. A liquidation repaying X seizes collateral worth 1.1X (the
10 percent penalty). The new ratio is R' = (V - 1.1X) / (D - X), and

    R' > R  ⟺  (V - 1.1X)·D > V·(D - X)  ⟺  V·X > 1.1·X·D  ⟺  R > 110%.

At exactly 110 percent the ratio is unchanged; below it, each
liquidation pushes the ratio further down, reaching zero collateral with
debt remaining. Fixture H pins this boundary in both Gno and Python: a
position at 80 percent falls to 50 percent after a maximum
(close-factor) liquidation, with every accounting and custody invariant
holding and the remainder honestly tracked.

Why this is disclosed rather than "fixed". Below 110 percent the
position is already doomed without intervention: the alternative to
liquidating is holding undercollateralized debt with no recovery path at
all. While collateral remains, each liquidation still retires X of debt
against 1.1X of impaired collateral value, which is the best recovery
available; when collateral runs out, the remainder becomes disclosed bad
debt and the reserve absorbs what it can. Weakening the accounting
invariants to make the ratio property "hold" everywhere would hide
losses instead of tracking them. The ratio-improvement property is
claimed, and property-tested, only in the domain where it is true:
R > 110 percent. In practice the 160 percent liquidation threshold
means honest liquidators engage positions far above the boundary unless
a gap move jumps straight past it, which is exactly the deep-liquidation
case fixture H models.

### D2. A split fresh pair reads answering at the precheck and refuses at the oracle

Mechanism (all oracle behavior, verified from `guards.gno`). After a
full staleness window of silence, every source and the published median
are stale, and the deviation guard stands aside so recovery is possible
at all (ledger O23, owner-approved after the 2026-11-28 production
deadlock). In that state two disagreeing submissions (kucoin 45000,
kraken 90000) are both stored and both fresh. Their pair is not
mutually consistent, no subset of size 2 agrees, so nothing publishes
and the median stays stale. The bank's precheck (`feedAnswering`) counts
raw fresh sources from the oracle's `GetSources` header and compares to
the quorum: fresh=2 of 2 passes. `oracle.GetPrice` then refuses with
"oracle: published median is stale". So `feedStatusText` can read
ANSWERING at the exact moment the oracle itself refuses.

Why the bank is safe anyway. The precheck is not the trust anchor; it
exists to refuse early with an honest frozen-feed reason. The trust
anchor is `oracle.GetPrice`, which no entry point can skip: in all four
price-dependent entries the price read is the first state-touching
operation, before any position lookup, any ledger call and any counter
update. A refusal therefore aborts the whole transaction with zero
partial state, and attached coins revert with it.
TestSecuritySplitFreshPairRefusesAtomically pins the complete behavior
at the production 300-block window: Liquidate, RemoveCollateral, Mint
and RepayWithGNOT all abort containing "stale"; the full PoolSnapshot,
supply, positions and pool custody are byte-equal across every refusal;
the price-free Repay stays open; and the feed self-heals with no admin
action the moment the sources agree again (kraken resubmits 45000, the
consistent pair republishes, minting resumes).

Why the precheck is not strengthened. Closing the cosmetic gap would
mean reimplementing the oracle's consistency and quorum rules inside the
bank to predict what `GetPrice` will do. A second copy of those rules
can drift from the first, and a bank-side guess that disagrees with the
oracle's real behavior is a worse failure than a status readout that is
optimistic during a state where every actual call refuses atomically.
Any UI built on the raw precheck (Step 9) must treat answering as
"probably answering"; the guarantee exists only at `GetPrice`.

---

## 7. Findings and dispositions

Severity scale as in Part I: critical (exploitable now, funds lost) /
high (large impact, structural) / medium (real but bounded) / low
(hygiene) / info.

| ID | Sev | Finding | Disposition |
|---|---|---|---|
| FV1 | medium | The system debt ceiling double-counted a position's existing debt on repeat mints (`totalDebt + posDebt + added` against the ceiling, where `posDebt` is already inside `totalDebt`). Direction is fail-closed: legitimate mints near the ceiling were wrongly refused; no over-issuance path existed | FOUND AND FIXED this pass, pre-deploy, in `borrowing.gno`; pinned by TestMintSystemCeilingCountsOnlyNewDebt |
| FV2 | medium | `SharesForDeposit` could round a deposit into a pool excess beyond `MaxPoolExcessMicroWUSD`, breaking the proven int64 headroom that later multiplications rely on | FOUND AND FIXED this pass, pre-deploy: cdpmath now validates post-deposit pool, share and excess bounds BEFORE the realm moves custody; pinned by TestDepositCannotCrossPoolExcessCap and the Python pool_excess coverage |
| FV3 | low | `Pause` lacked the `refuseSentCoins` guard, so attaching coins to a pause call succeeded and orphaned them into the pool as unexplained custody | FOUND AND FIXED this pass, pre-deploy + TestPauseRefusesAttachedCoins. Same class as v1's FB3; Pause is new in v2 and needed its own guard |
| FV4 | info | Hygiene: the `moveWUSD` helper was dead code after earlier refactors and was removed; a local variable named `cap` in property_test.gno shadowed a reserved builtin and was renamed (test-only, no behavior) | Cleaned this pass |
| FB1 | high (inherited, accepted) | Two colluding or compromised feeder keys outvote one honest source and publish a false median. In v2 this moves real collateral: unjust liquidations seize solvent borrowers' GNOT at the 10 percent bonus, and mints get underpriced collateral | Inherited from Part I F4, amplified by purpose: making the oracle load-bearing is the point of the bank. Mitigation path unchanged: more sources, more operators, event monitoring. Disclosed |
| FB2 | medium (inherited, accepted) | Inside the O23 stale-but-answering window, liquidations and mints can price off a median up to 300 blocks old | Inherited from Part I F6, owner-approved trade, incident-proven in both directions. Disclosed |

Critical: 0. High (new): 0. All three v2 defects were caught by the
Step 8 test program (property tests, bounds tests, surface review) and
fixed in the same working tree, before any deployment. The pause key is
the bank's only admin surface and is strictly smaller than the oracle's
admin (Part I F3): it can stop new risk, nothing else.

---

## 8. What an attacker CAN and CANNOT do to the v2 bank

**Cannot:**

- Call any mutator through an intermediary realm (IsUserCall inside both
  identity helpers; identity is never a parameter)
- Print WUSD: there is no faucet, the mint authority is unexported with
  9 audited sites, and every mint is against attached GNOT inside two
  hard caps
- Cross the debt ceiling with repeat mints (FV1 fixed and pinned)
- Break the pool-excess bounds through deposit rounding (FV2 fixed and
  pinned)
- Capture pre-share fees or steal from the next depositor via share
  rounding (fee-only price movement, defensive first-deposit sweep,
  floor roundings in the pool's favor)
- Liquidate a healthy position, or exceed the close factor or the
  covered-by-collateral amount in one call
- Leave partial state behind with any refused call: refusals abort the
  whole transaction, snapshot-tested
- Borrow, remove collateral, liquidate or repay-in-GNOT on a frozen,
  paused or split feed; WUSD repay, collateral add and savings stay open
  by design
- Orphan coins by attaching them to the wrong entry (sentUGNOT and
  refuseSentCoins cover all 9 mutators)
- Make the bank hold a banker or spend one later (single fresh-per-call
  site)
- Touch the reserve or change any parameter (no withdrawal path, no
  setter exists)

**Can (and we say so out loud):**

- Publish a false median with two of three feeder keys and, through it,
  seize collateral or mint underpriced (FB1, inherited; the real risk of
  the whole system, living at the oracle layer)
- Price off a median up to 300 blocks old inside the O23 window after a
  fast crash (FB2, inherited)
- With the pause key: freeze new risk indefinitely, which is griefing,
  not theft, and is event-logged
- Push an already-doomed sub-110-percent position's ratio further down
  by liquidating it (D1, disclosed and bounded; the remainder becomes
  disclosed bad debt)
- See answering on a raw fresh-count readout during a split feed, while
  every price-dependent call atomically refuses with the oracle's own
  stale message (D2, cosmetic, disclosed)
- Add dust position rows to the dashboard at real per-row cost (TV15)

---

## 9. Sign-off

- Audit performed against v1.8.0 primary sources. Receipts:
  `gfeed-runs/bank_v2_step8_security_greps.log` (surface probes A1 to
  A25), `gfeed-runs/bank_v2_step8_security_gotest.log` (45/45 bank
  tests), `gfeed-runs/bank_v2_step8_cdpmath_gotest.log` (cdpmath
  green), `gfeed-runs/bank_v2_step8_python_crosscheck.log`
  (independent model ALL PASSED), `gfeed-runs/bank_v2_step8_gnodev.log`
  (live combined rehearsal), indexed in
  `gfeed-runs/bank_v2_step8_receipts.md`.
- Zero unresolved criticals. Three defects found and fixed pre-deploy.
  Two limitations (D1, D2) disclosed with proofs pinned in both Gno and
  Python. Inherited FB1/FB2 restated and unchanged.
- The code under audit is the working tree of branch `mainnet` at the
  Step 8 commit: the same tree that is deployed by the Step 8 gnodev
  rehearsal and that will be presented for Onyx and mainnet deployment
  after owner approval.
- Owner sign-off: pending.
