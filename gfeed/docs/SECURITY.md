# The Waag — SECURITY.md

Security pass for the GNOT/USD oracle (`oracle/v1`), its demo consumer
(`demo/v1`), the shared math package (`feedmath/v0`), and the off-chain
feeder bot. Written as the M6 deliverable of the master build doc.

**Status:** audit complete 2026-11-28. **Zero unresolved critical
findings.** Two HIGH findings are structural to a single-operator
testnet deployment and are formally accepted-with-disclosure below
(§5, F3/F4) — they are mainnet blockers, not v1 bugs. **Owner
sign-off: ✅ SIGNED 2026-11-28** (§7).

---

## 1. Method — what this pass was checked against

Per build discipline (§0.1 of the master doc), this audit was built
against **primary sources**, not memory:

| Source | Version | Receipt |
|---|---|---|
| `docs/resources/gno-security.md` — the 5-class threat taxonomy (Classes 1a/1b, 2, 3, 4) | gnolang/gno **v1.8.0** (`git describe` verified) | sha256 in `gfeed-runs/m6_prereq_security_reading.log` |
| `docs/resources/gno-security-guide.md` — realm-author guide: 4 structural defenses, safety hypothesis A/B/C, anti-patterns §5.1–5.8, deploy checklist §8 | v1.8.0 | same receipt |
| `docs/resources/gno-interrealm-v2.md` §5.2, §11.3 — `cur realm` / `IsCurrent()` semantics | v1.8.0 | same session |
| `gnovm/tests/files/zrealm_*` filetest corpus — exploit-attempt ground truth (incl. `zrealm_cross_stalerlm`, `zrealm_cur_alias`) | v1.8.0 | read on disk |
| `examples/gno.land/r/docs/security_patterns` — canonical defensive realm | v1.8.0 | read on disk |

Every exported symbol of `oracle/v1`, `demo/v1`, and `feedmath/v0` was
read line-by-line during this pass. All 212 automated tests
(adversarial cases included) were green at the v1 gate
(`gfeed-runs/m5_v1_gates.log`).

The guide's threat model applies verbatim: an attacker can deploy
their own realm importing ours, call any exported function, and hold
any pointer we return — but cannot use reflection/unsafe (absent in
Gno) and cannot read our unexported state.

---

## 2. The five taxonomy threat classes vs. our surface

| Class | Attack | Our exposure | Verdict |
|---|---|---|---|
| **1a/1b** cur-disclosure | Hostile interface impl captures a `cur realm` we hand it and later impersonates us or our caller | We declare **no interfaces at all** and never pass `cur` outward. Nothing to capture | **N/A by surface absence** |
| **2** designation-forgery | Public method takes `(caller address, ...)` or a realm value and trusts it as identity | No exported function takes an identity parameter. Caller identity is always derived in-function from `cur.Previous().Address()` **under an `IsUserCall()` guard** (oracle `assertAdmin`, `SubmitPrice`; demo `Deposit`, `Withdraw`, `SetThreshold`). The one `address` parameter in the API (`RegisterSource(keyAddr)`) is admin-set *data* (which key may submit for a source), never caller identity | **Defended.** Tested: wrong-key submission, stranger admin calls, and a hostile `evil/impersonator` realm passing its own user through — all rejected (test suite + gnodev rehearsals) |
| **3** impl-substitution | Public function accepts an open interface; attacker supplies a lying/always-approve/always-deny impl | No exported function accepts an interface or function value | **N/A by surface absence** |
| **4** closed-over-authority | Constructor/setter takes attacker-controllable callbacks that later run under our authority | No constructors or setters accept callbacks | **N/A by surface absence** |
| **B-vector** (`avl.Node.Iterate(cb)` laundering — named in guide §3(B)/§5.2) | Attacker reaches an `avl.Tree` we allocated and passes a top-level `/p/` callback that writes under our borrowed authority | All trees (`feeds`, `f.sources`, `positions`) live in **unexported** package vars / **unexported** struct fields. No exported function returns a tree, node, `*feed`, `*source`, or `*position`. Every `Iterate` callback in the codebase is our own closure created inside our realm — attackers cannot supply one | **Defended by unreachability** |

### `IsCurrent()` — verified non-issue (recorded because it looks like one)

The canonical `security_patterns` example checks `cur.IsCurrent()` in
its admin guard; our crossing functions do not. This was checked
against the spec rather than assumed:

- `gno-interrealm-v2.md` §5.2: *"`IsCurrent()` guards a realm value a
  caller hands you … never your own `cur` … Your `cur` is in the
  current realm-context from the moment the call arrives, so
  `cur.IsCurrent()` is always true and a check on it refuses nobody."*
- §11.3 checklist: *"Its own `cur` needs no check."*
- Pass-through forgery is caught by the runtime itself: using a stale
  or sibling-frame realm token via `cross()` panics
  `cross: rlm is not the current cur` (filetest `zrealm_cross_stalerlm`),
  and the compiler enforces that a crossing function's first realm
  argument is the minted `cur` (filetest `zrealm_cur_alias`).

Adding the redundant check would require a full immutable-realm v2
redeploy for zero security gain per spec. **Decision: not adopted;
recorded here with receipts.** Our confused-deputy defense is
`IsUserCall()` on every privileged entry point — which the guide
§5.5 *does* require, and which we satisfy.

---

## 3. The guide's §8 deploy checklist, item by item

| # | Checklist item | Verdict |
|---|---|---|
| 1 | Logic-data types declared in own `/r/`, `/p/`-types stored unexported | ✅ `source`, `feed`, `config`, `position` all realm-declared. `feedmath.Price` is a `/p/` **primitive** (`int64`, no methods, value semantics). `avl.Tree` instances all unexported |
| 2 | Every exported function: pure read, or `cur realm`-authenticated, or documented-permissive | ✅ Reads: `Admin`, `Config`, `GetPrice`, `GetSources`, `Render` (×2) — return values/strings only. Mutators: `RegisterSource`, `RemoveSource`, `SetConfig`, `Pause` (admin-gated), `SubmitPrice` (registered-key-gated), `Deposit`/`Withdraw` (caller-gated), `SetThreshold` (admin-gated). Nothing permissive |
| 3 | No exported var/function returns a pointer aliasing internal mutable state | ✅ Zero exported vars. Zero exported functions returning pointers (verified by full read + grep) |
| 4 | Interface params gated with canonical-type assert | ✅ N/A — no interface parameters exist |
| 5 | No `func(*MyPType)` callback invoked under own authority | ✅ N/A — no callback parameters exist |
| 6 | No exported field is a `/p/`-pointer with `Iterate`/`Apply` mutators | ✅ No exported struct types exist |
| 7 | No non-nil-pointer-as-authorization | ✅ Authorization is address comparison only |
| 8 | Payment guards use `IsUserCall()` not `IsUser()` | ✅ `IsUserCall()` everywhere. Note: the realms handle **no coins at all** (demo vault is mock by design, O14) — no `OriginSend`/banker usage anywhere (grep-verified) |
| 9 | No `realm`-typed value stored in state | ✅ Only `address` values stored; grep-verified |
| 10 | No import of `tests/vm/test20` | ✅ Grep-verified |

Additional hygiene, verified: no `chain/runtime/unsafe` import ·
no `time.Now`/rand/HTTP on-chain (imports are `strconv`, `strings`,
`chain`, `chain/runtime`, `avl`, `feedmath`, and demo→oracle only) ·
`MedianN` copies its input and never mutates the caller's slice ·
all products int64-overflow-guarded with headroom proven in comments
and cross-checked by the independent Python math harness.

---

## 4. Oracle-specific threat model

"Oracle manipulation is a named threat class" (master doc study list).
Beyond the VM classes, these are the ways this feed can be attacked or
fail, each with its defense and honest residual risk:

| # | Threat | Defense in code | Residual risk |
|---|---|---|---|
| T1 | **One feeder key stolen** → poisoned price | Deviation guard rejects >10% off the consistent subset of *other* fresh sources (never anchored by the candidate itself, O19); rejection is counted and emitted on-chain (`PriceRejected`); outlier sources are culled from the median and shown as OUTLIER on the dashboard | A stolen key can submit *plausible* prices inside the 10% band — indistinguishable from honest noise at that magnitude. Detected only by off-chain monitoring |
| T2 | **Two of three keys compromised/colluding** | None sufficient: two agreeing prices form the median and cull the honest third | **Inherent to any 3-source median with quorum 2 — F4 below.** Mitigations: more sources, independent operators, event monitoring |
| T3 | **Upstream exchange API lies** (data integrity before it reaches us) | Median + quorum tolerate one lying venue | CoinGecko aggregates kraken/kucoin — a single-venue manipulation can appear in 2 of 3 "independent" sources (**F5**) |
| T4 | **Admin key (alice) compromised** | Every admin action emits an event (`SourceRegistered`, `ConfigChanged`, `Paused`…) — public audit trail; `Pause` exists as emergency stop; `RegisterSource` refuses silent key-overwrite (must visibly Remove first) | Full config control: loosen deviation to 10000 bps + quorum to 1 + register an attacker source = arbitrary price. No timelock, no multisig (**F3**) |
| T5 | **O23 stale-window exploitation** | Window opens ONLY when the published median is already stale (GetPrice already refusing — no consumer can be harmed by the pre-window state); publishing still requires a *consistent subset* meeting quorum; window closes at the first fresh publication | During a genuine outage, one compromised key's wild price gets **stored** (not published — below quorum); two compromised keys could publish any mutually-consistent price (**F6**). Deliberate, owner-approved trade (O23): the alternative was the permanent deadlock that fired in production 2026-11-28 |
| T6 | **Feeder DoS** (bot killed, DNS dead, keybase lock starved — all three observed live, runs 1–3) | Fail-safe by design: feed goes stale → `GetPrice` reverts → consumers freeze instead of guessing. Proven on-chain (staleness demo, run receipts) | Feed *availability* is single-machine. Not a correctness risk; an uptime risk (**F7**) |
| T7 | **Consumer misintegration** (ignores GetPrice's panic contract) | Panic-on-distrust is the documented contract (O12, on-chain help page); demo shows the correct check-then-call pattern with a sufficiency proof in its package docs | A third-party consumer that catches-or-ignores incorrectly harms itself, not the feed. Cross-realm panics cannot be swallowed silently (guide §6.1 — the whole tx aborts) |
| T8 | **Submission-ordering manipulation** (frontrunning who submits first) | Permutation property tests: the published median is order-independent (median of a set, consistent-subset cull anchored to the set's own median) | None known |
| T9 | **Numeric edge cases** (overflow, $0 price, future-dated heights, boundary bps) | `ValidPrice` bounds; future heights NEVER fresh (`IsFresh`); multiplication-only deviation comparison (no truncation drift); overflow guards with proven headroom; 96 feedmath tests + independent Python cross-derivation | None known |
| T10 | **Query/Render DoS** | Oracle render iterates admin-bounded sets only | Demo `Render` iterates **all** open positions; anyone may open mock positions cheaply (storage ~0.01 GNOT/position). Enough positions could bloat the free query past gnoweb limits — demo dashboard only, feed unaffected (**F2**) |
| T11 | **State-layer bug** (`nt/avl/v0` self-declares unaudited) | Minimal exposure: three small trees, standard boards-style usage, pointer-in-tree pattern verified against `r/archive/boards` | Platform-level risk shared with most gno.land realms; disclose (**F8**) |
| T12 | **Chain-level** (reorg rewriting freshness heights) | Freshness measured in blocks — reorg-consistent by construction | Deep reorgs on a testnet could resurrect stale state; low impact, mainnet note |

---

## 5. Findings & dispositions

Severity scale: **critical** (exploitable now, funds/feed integrity lost,
no workaround) · **high** (large impact, structural) · **medium**
(real but bounded) · **low** (hygiene/future).

| ID | Sev | Finding | Disposition |
|---|---|---|---|
| **F1** | low | `demo/v1` `safeFeedProbe`'s `defer/recover()` is documented as "belt and braces" against an oracle-side panic — but per guide §6.1 a panic raised in a realm-borrowed frame **cannot be caught by another realm's `recover()`**; the unwind continues and the query fails. The real (and sufficient) protection is the check-then-call gate plus the deploy-runbook precondition, both of which hold. The recover is dead weight for its stated cross-realm purpose, not a hole | **Documented here; code untouched** (fixing a comment on an immutable realm means a v2 redeploy for cosmetics — not worth it). If demo v2 ever ships, correct the comment |
| **F2** | low | Demo `Render` iterates all positions (T10) — cheap mock-position spam could bloat the demo dashboard query | **Accepted for a demo realm.** Feed integrity unaffected. Pagination if the demo ever matters |
| **F3** | **high** | Single literal admin key with full config authority, no timelock/multisig (T4) | **Accepted-with-disclosure for testnet scope** — the literal-admin choice is already a logged forced decision (Onyx's inert-package policy makes `OriginCaller()` capture hand control to the approval daemon; see `admin.gno` comment). Every admin action is event-logged and visible on the public render. **Mainnet-blocking**: governance realm or multisig is a precondition of any mainnet plan |
| **F4** | **high** | Two colluding/compromised sources outvote one honest source (T2) | **Inherent to the design class** (median-of-3, quorum 2). Not fixable in v1 code at any severity worth the redeploy. Mitigation path: more sources + more operators (backlog), off-chain `MedianUpdated` monitoring. **Disclosed in README caveats** |
| **F5** | medium | Source correlation: CoinGecko aggregates the same two venues we read directly (T3) | **Disclosed. Owner decision 2026-11-28: no 4th source** — stays disclosed-only; the independent-4th-source option remains on the backlog should that ever change |
| **F6** | medium | O23 stale-window trade-off (T5) | **Deliberate, owner-approved (ledger O23), rehearsed end-to-end in gnodev and proven against a real production incident.** Both directions documented: deadlock without it (fired live 2026-11-28), bounded exposure with it |
| **F7** | medium | Off-chain: all three feeder keys on one machine, one network, weak keybase password (`dev-only-testnet`), no hardware isolation. Live demonstrations: run 3 cycle 9 (single DNS forwarder killed all 3 "independent" sources) and cycle 3 (keybase-lock starvation) | **Accepted for testnet scope; disclosed.** Blast-radius reduction is already on the post-v0 backlog (signed-submission payloads). Keys hold only faucet/testnet funds + runway (~17–97 GNOT each) |
| **F8** | low | `nt/avl/v0` unaudited (T11) | **Disclose in README** (already a logged caveat). Exposure minimal |

**Critical findings: 0. High findings: 2 — both structural, both
formally accepted-with-disclosure above, both flagged as
mainnet-blocking rather than v1 defects.**

---

## 6. What an attacker CAN and CANNOT do today (plain summary)

**Cannot:**
- Submit a price for any source without that source's exact key (Class-2 defenses, tested with a hostile impersonator realm)
- Call any admin or vault function through an intermediary realm (`IsUserCall()` on every privileged entry point)
- Reach or mutate any internal tree/struct (nothing aliased ever escapes; B-vector unreachable)
- Move the published median with one compromised key (deviation guard + consistent-subset cull; rejection is recorded publicly)
- Make the feed serve a stale/paused/below-quorum number quietly (it panics instead — the whole transaction aborts, guide §6.1)
- Forge freshness with future-dated heights (`IsFresh` refuses them)

**Can (and we say so out loud):**
- Publish a false median with **two** of three keys (F4)
- Do anything at all with the **admin** key (F3)
- Push a plausible in-band lie with one stolen key (T1 residual)
- Take the *demo dashboard* query down with enough mock positions (F2)
- Freeze the feed by killing the bot/network — but freezing is the
  designed safe direction, and it recovers automatically (T6, O23)

---

## 7. Sign-off

- Audit performed against v1.8.0 primary sources; receipts:
  `gfeed-runs/m6_prereq_security_reading.log` (source hashes),
  `gfeed-runs/m6_audit_greps.log` (surface greps),
  `gfeed-runs/m5_v1_gates.log` (212 tests),
  `gfeed-runs/m5_v1_rehearsal.log` (exploit-path rehearsal incl.
  impersonation and incident replay).
- Code under audit = exactly what is live on Onyx at
  `gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1`
  and `.../demo/v1` (byte-fidelity gate proven pre-deploy).
- **Zero unresolved criticals.** F3/F4 accepted-with-disclosure for
  testnet scope; both are preconditions to revisit before any mainnet
  deployment.
- Owner sign-off: ✅ **SIGNED 2026-11-28**. F5
  ruling same turn: no independent 4th source — F5 stays disclose-only.

---

# Part II — The bank (`bank/v1` + `lendmath/v0`)

Security pass for the M7 money-market realm, performed 2026-12-01 as
the M7.4 pre-deploy gate. Scope: every exported and unexported symbol
of `r/…/waag/bank/v1` (bank.gno, feed.gno, saving.gno, borrowing.gno,
render.gno), read line by line, plus its integration surface with the
already-audited `oracle/v1` (Part I) and `lendmath/v0` (M7.2: 28 tests
plus an independent Python re-derivation of every constant, receipts
in gfeed-runs).

**Status: audit complete 2026-12-01. Zero critical findings, zero high
findings of the bank's own. Two medium findings are INHERITED from the
oracle's accepted F4/F6 and are amplified by holding real value, so
they are restated below in bank terms. One low finding (silent
absorption of unexpected coins) was FOUND AND FIXED during this pass,
before any deployment. Owner sign-off: pending.**

## II.1 Method

Same discipline as Part I: primary sources on disk (gnolang/gno
v1.8.0, WSL `~/gno-src`), never memory. New sources read for this
pass, all receipted in `gfeed-runs/m7_bank_security_greps.log`:

| Source | What it settled |
|---|---|
| `examples/gno.land/p/nt/grc20/v0/token.gno` | `Token`'s full method surface is read-only getters (value receivers: GetName, GetSymbol, GetDecimals, TotalSupply, KnownAccounts, HasAddr, BalanceOf, Allowance, RenderHome; pointer receiver only for ID). Every mutator (Transfer, TransferFrom, Approve, Mint, Burn, SpendAllowance) lives on `PrivateLedger`. Exporting the `Token` var therefore exposes no mutation path, and the unexported `ledger` is the sole mint authority (probe A13c/A15) |
| `gnovm/stdlibs/chain/banker/banker.gno` SECURITY note | Verbatim: minting a banker is "an IRREVOCABLE grant of spending authority… no expiry, no revocation, and no liveness re-check"; a callee can keep it in a package-level var and spend later. This is the primary text behind the banker-persistence rule (probe A17b) |
| `gnovm/stdlibs/chain/runtime/unsafe/unsafe.gno` | `OriginSend()` semantics: reports the coins attached to the current call (probe A16) |
| Onyx live queries | `r/nt/grc20reg/v0` renders its registry on Onyx (probe A18c); ale_lend's live source imports `p/nt/grc20/v0` and `r/nt/grc20reg/v0`, proving the bank's dependency chain already exists on the target chain (probe A19) |

Surface greps (receipt, probes A1–A12, A20): 22 exported functions
enumerated; zero exported functions return a pointer or a tree; the
only exported var is `Token`; banker constructed at exactly one site
(`sendGnot`, fresh per call, `BankerTypeRealmSend` only);
`unsafe.` appears at exactly one site (`OriginSend` inside
`sentUGNOT`); `IsUserCall()` on all 9 mutators (2 in bank.gno, 2 in
saving.gno, 5 in borrowing.gno); zero bare `IsUser()`; zero
`recover()`/`revive(` in production code outside comments; zero
realm-typed stored state (only `poolAddr address`); one `Iterate`
call, our own closure in render; `ledger` touched at exactly 4 sites
(seed mint, moveWUSD, faucet mint, caller transfer); imports are
strconv, strings, chain, chain/banker, chain/runtime,
chain/runtime/unsafe, avl, grc20, grc20reg, feedmath, lendmath,
oracle. No time, no rand, no HTTP.

## II.2 The five taxonomy classes vs. the bank surface

| Class | Exposure | Verdict |
|---|---|---|
| **1a/1b** cur-disclosure | No interfaces declared. `cur` leaves the realm at exactly three sites, all sanctioned: `banker.NewBanker(BankerTypeRealmSend, cur)` (stdlib API, constructed fresh per call and dropped), `grc20.NewToken(..., cur)` (init only, canonical foo20), `grc20reg.Register(cross(cur), ...)` (init only, canonical registry pattern) | **N/A by surface** |
| **2** designation-forgery | Caller identity is always `cur.Previous().Address()` under an `IsUserCall()` guard, on all 9 mutators. The two `address` parameters in the API are data, never identity: `Liquidate(borrower)` names the position to liquidate (permissionless by design, O27), `Transfer(to)` names a recipient. Same precedent as Part I's `RegisterSource(keyAddr)` | **Defended.** Tested: TestNonUserCallRefused (a realm calling through is refused), plus every abort test crosses realms with a SetRealm'd caller |
| **3** impl-substitution | No exported function accepts an interface or function value | **N/A by surface** |
| **4** closed-over-authority | No constructors or setters take callbacks | **N/A by surface** |
| **B-vector** avl laundering | `vaults` and `saverShares` are unexported package vars; nothing returns them, their nodes, or a `*vault` (grep A3). The exported `Token` var holds a `*grc20.Token` whose balances tree is reachable only through unexported fields and whose method surface is read-only (verified against source, II.1) | **Defended by unreachability** |

## II.3 The guide's §8 checklist, bank-specific answers

Items 1–7, 9, 10 pass exactly as in Part I (realm-declared types, no
pointer aliasing, no interfaces/callbacks, no stored realm values, no
test20 import; grep-receipted). Item 8 changes, because unlike the
oracle the bank handles real coins:

| # | Item | Verdict |
|---|---|---|
| 8 | Payment guards use `IsUserCall()` not `IsUser()`; coin handling follows the banker SECURITY note | ✅ `IsUserCall()` on all 9 mutators (grep A6). Incoming GNOT read ONLY from `unsafe.OriginSend()` (`sentUGNOT`: exactly one denom, positive, else refuse; wrong denoms and mixed sends rejected, tested). Outgoing GNOT via `sendGnot`: banker constructed FRESH IN EACH CALL, `BankerTypeRealmSend` only, never stored, never passed to foreign code; `TestBankerNeverStored` asserts no banker exists in realm state. The mint authority (`ledger`) is unexported and touched at 4 audited sites. Unexpected coins on the 8 entries that take none are REFUSED (fixed this pass, FB3), so a mistaken `-send` reverts and the sender keeps their GNOT instead of silently donating it |

## II.4 Bank-specific threat model

| # | Threat | Defense in code | Residual risk |
|---|---|---|---|
| TB1 | Stored-banker capture (the guide's loudest warning): a callee or future function stashes a banker and spends it in later transactions, bypassing every guard | Construction is fresh-per-call at a single site; nothing else in the package can reach `banker.`; structural test proves no banker in state | None known. The rule is enforced by review + test, and the realm has no admin functions that could be tricked into changing it (immutable once deployed) |
| TB2 | Mint-authority leak: WUSD printed without a faucet call | `ledger` unexported, 4 touch points (grep A12): seed mint in init, `moveWUSD` (transfer-only), `Faucet` (capped at lendmath.MaxAmountMicro = 1000 WUSD/call, IsUserCall-guarded), `Transfer` (moves only the caller's own balance). Borrowing NEVER mints (O26): pool dollars move, they are not created | Faucet is permissionless and unbounded BY OWNER DECISION (O28), disclosed on the dashboard itself ("unbounded testnet money"). WUSD is play money; GNOT collateral is the only real value in the system |
| TB3 | First-depositor rounding attack (inflate share price, steal the second depositor's floor) | The O26 seed: 1000 WUSD minted at deploy into shares that belong to NO address (locked by construction: in `totalShares`, in nobody's `saverShares`; not even an admin path exists to redeem them). Proven twice: lendmath's arithmetic-level TestRoundingAttackMotivation and the realm-level TestRoundingAttackIsDead, TestSeedLockedAtDeploy | None known |
| TB4 | False-but-fresh median: two compromised feeder keys publish a wrong price while the feed reads healthy, enabling unjust liquidations (seizing a solvent borrower's GNOT at 10% bonus) or underpriced borrowing | Inherited from Part I: deviation guard, consistent-subset cull, event trail. The bank adds nothing an attacker must defeat: it trusts the median exactly as designed | **INHERITS F4 (high, accepted) and AMPLIFIES it: with the bank live, a colluding-pair price is no longer a wrong number on a dashboard, it is seized collateral. This is the single largest risk the bank adds, and it is a property of median-of-3 with quorum 2, not of the bank code** |
| TB5 | Stale-but-answering window: the median may be up to 300 blocks old (~28 min on Onyx) and still serve; a fast crash inside that window lets liquidations run at an outdated price | O23 (owner-approved, incident-proven): the window exists only because the alternative deadlocked the feed permanently. Frozen gate refuses everything else | Inherited F6. Consumer-side consequence now real: liquidations can price off a 28-minute-old median. Disclosed; the M7.5 watcher bot narrows the practical window by liquidating on fresh data |
| TB6 | Unexpected coins silently absorbed: attaching `-send` to any entry other than AddCollateral used to succeed and orphan the coins into the pool | **FOUND AND FIXED THIS PASS (FB3):** `refuseSentCoins` on all 8 no-send entries fires before any pricing or state move; the tx reverts and the sender keeps the coins. TestUnexpectedCoinsRefused covers all 8 entries plus the custody reconciliation after | None after fix |
| TB7 | Debt-index rounding dust: floors in `debtOf` leaving phantom `totalBorrowed` with zero shares, inherited by the next borrower | **Verified non-issue by derivation:** the last repayer always holds `shares == totalBorrowShares`, and `floor(S×T/S) = T` exactly, so a full repay (and the liquidation clamp, which burns at most the vault's own shares) always lands the index at exact zero; a partial repay provably cannot zero `totalBorrowShares` (`amount < floor(shares×T/S)` implies `floor(amount×S/T) < shares`). The invariant `totalBorrowed = 0 ⟺ totalBorrowShares = 0` holds structurally. Recorded so it is never re-litigated | None |
| TB8 | Interest-accrual gas DoS after long idle | `accrue()` chunks at MaxAccrualBlocks=10000 with dual saturation clamps; one idle YEAR on Onyx is ~550 trivial chunks, and saturation stops growth at the demo caps entirely | None material |
| TB9 | Dashboard bloat: every AddCollateral (even 1 ugnot) creates a vault row that free Render iterates | Same shape as Part I's F2, but each row costs the spammer real gas + real (tiny) GNOT + storage fees, and rows with zero collateral and zero shares are skipped | Accepted, low. Pagination if it ever matters |
| TB10 | Render/probe panic as denial-of-dashboard | Render must never panic, and the rehearsal PROVED the two ways it could: plain `recover()` cannot catch a cross-realm panic (run 3), `revive()` is test-mode only (run 4). Final design catches nothing: `assetRegistered()` probes via `oracle.Render("")` (contractually panic-free in every state; oracle v1 immutable so the `## GNOT` header is a stable marker), then check-first-call-second. TestRenderBeforeRegistration pins it | None known; both failure modes are receipted in gfeed-runs/m7_bank_gnodev_rehearsal.log |
| TB11 | Protocol reserve as rug surface | `reserveMicro` accumulates the 10% protocol cut forever with NO withdrawal path: the v1 bank has zero admin functions. Fewer powers, smaller rug | Locked value by design; a v2 concern if the reserve ever matters |
| TB12 | Custody drift: accounting totals diverging from held value | Invariant `balance(pool) >= accounting` on both ledgers, checked to the ugnot after every money move in custody_test and live in the rehearsal (577500050 = 577500050). Donations to the pool address are orphaned dust by design and never move the share price (pricing uses totals, not balances) | None known |

## II.5 Findings & dispositions

| ID | Sev | Finding | Disposition |
|---|---|---|---|
| FB1 | medium (inherited high, accepted) | TB4: a 2-of-3 feeder collusion now moves real collateral, not just a dashboard number | Inherited from F4, amplified by purpose (the bank exists to make the oracle load-bearing). Mitigation path unchanged: more sources, more operators, event monitoring; the M7.5 watcher adds liquidation-side monitoring. Disclosed here and owed a line in the writeup |
| FB2 | medium (inherited) | TB5: liquidations can run on a median up to ~28 min old inside the O23 window | Inherited from F6/O23, owner-approved trade. Watcher bot (M7.5) narrows the practical exposure. Disclosed |
| FB3 | low | TB6: unexpected coins were silently absorbed as orphaned donations on 8 entries | **FIXED THIS PASS, pre-deploy:** refuseSentCoins guard + TestUnexpectedCoinsRefused; realm still uncommitted-then-fixed, so nothing live ever had the flaw |
| FB4 | low | TB9: vault-row render bloat via dust collateral | Accepted (costs the spammer real value per row). Same disposition as Part I's F2 |
| FB5 | info | Unbounded permissionless faucet (TB2) | Owner decision O28, disclosed on the dashboard and in help text. WUSD is documented play money |
| FB6 | info | Reserve locked with no withdrawal (TB11) | Deliberate v1 design. No action |

**Critical: 0. High (new): 0. The bank adds no admin surface at all,
so Part I's F3 (admin key) has no bank analogue.**

## II.6 What an attacker CAN and CANNOT do to the bank

**Cannot:**
- Move WUSD or GNOT that is not theirs through any entry (IsUserCall on all 9 mutators; identity always derived from the frame, never a parameter)
- Print WUSD except through the capped open faucet (mint authority unexported, 4 audited sites)
- Redeem the protocol seed or the reserve (locked by construction; zero admin functions exist)
- Steal from the pool via the rounding attack (seed shares absorb it, proven at two levels)
- Borrow, remove collateral, or liquidate while the feed is frozen (check-first-call-second gate, rehearsed live)
- Liquidate a healthy position (IsLiquidatable refuses; "the bank does not seize solvent collateral")
- Over-borrow: three independent ceilings (70% LTV headroom, physical pool cash, system debt cap) must all pass
- Make the bank hold a banker, or spend one later (fresh per call, structurally tested)
- Kill the dashboard by deploying the bank against an empty oracle (assetRegistered probe; rehearsed)
- Lose coins by attaching them to the wrong call (refuseSentCoins, this pass)

**Can (and we say so out loud):**
- Publish a false median with two of three feeder keys and, through it, liquidate honest borrowers or borrow underpriced (FB1, inherited F4). This is the real risk of the whole system and it lives at the oracle layer
- Liquidate at a stale-but-answering price inside the 300-block window after a fast crash (FB2, inherited F6/O23)
- Mint unlimited WUSD from the faucet (FB5, O28, by design: it is testnet play money)
- Add dusty vault rows to the dashboard at real per-row cost (FB4)

## II.7 Sign-off

- Audit performed against v1.8.0 primary sources; receipt:
  `gfeed-runs/m7_bank_security_greps.log` (all surface greps A1–A20 +
  primary-source probes + Onyx dependency checks).
- Gates at audit time: gofmt clean; bank suite 26/26; full regression
  **210/210** (feedmath 96, lendmath 28, oracle 39, demo 21, bank 26);
  Python cross-check ALL PASSED (`gfeed-runs/m7_bank_crosscheck.log`);
  gnodev rehearsal CLEAN with 0 failed checks
  (`gfeed-runs/m7_bank_gnodev_rehearsal.log`), covering the full user
  flow, a live liquidation, custody reconciliation to the ugnot, and a
  live frozen-feed split.
- One finding (FB3) was fixed during this pass; the fix shipped with
  its test in the same working tree, BEFORE any deployment. The code
  under audit is exactly what will be deployed to Onyx in M7.4.
- Owner sign-off: ✅ **SIGNED 2026-12-01**,
  covering Part II (the bank) and restating the inherited FB1/FB2
  disclosures as accepted.
