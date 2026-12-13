# The copy ledger (M8.5). Every public string the app speaks, classified.
#
#   SPECIMEN_TAGGED : strings the code claims are verbatim copy-specimen voice;
#                     copy_diff.py re-proves each against the mock itself.
#   PROPOSAL        : prose the assistant invented, listed in the M8.5 receipt
#                     and in chat; RATIFIED by owner 2026-12-04, so these are
#                     approved public copy now.
#   LABEL           : ui labels: eyebrows of pure naming, table headers, row
#                     labels, button names, a11y strings. No prose, no voice.
#   MECHANICAL      : regexes for numbers, skeletons, addresses, status lines.
#   DYNAMIC         : runtime templates (the browser injects them); each is
#                     proven to exist verbatim in its named source file, so
#                     runtime voice is ledged, not just static HTML.
#
# Voice rules binding on every PROPOSAL string (specimen header): plain
# sentences, facts only, no hype, no exclamation marks, second person, every
# refusal names its reason and says what stays open, six decimals in
# confirmations, no em dashes in public text, short beats long.

SPECIMEN_TAGGED = [
    # context 7, freeze banner (BaseLayout)
    "Feed frozen. Borrow, remove collateral and liquidate refuse until two sources are fresh again. Repay, withdraw and faucet stay open.",
    # context 12, footer (BaseLayout)
    "We freeze before we lie. · Onyx testnet · every receipt in the open · prior art: ale_lend and Tapster, cited with respect",
    # context 5, frozen-borrow refusal (bank.astro disabled-button reason)
    "Borrow refused: the feed is stale. No source has published within 300 blocks, so the bank freezes new risk. Repay and withdraw stay open.",
    # context 10, watcher explainer (watcher.astro)
    "The emergency repair, paid to whoever arrives",
    "Liquidation is the bank's emergency repair. Anyone who repays half of a red vault's debt may take that vault's collateral at a 10% discount. The discount is the wage that keeps strangers patrolling, so no central liquidator is needed.",
    # context 11, about motto + story (about.astro)
    "We freeze before we lie.",
    "The name weighhouse is the old word for the city weighing house, like Amsterdam's, where every trade began with an honest weight. On gno.land it weighs GNOT against the dollar through three independent feeders, and lends against that weight. When the feed cannot be trusted, the bank freezes new risk instead of publishing a number it cannot stand behind.",
]

PROPOSAL = [
    # ---- home, comp C rebuild (O46, flagged 2026-12-03) ----
    "Every price here is",
    "weighed in public",
    "For eight hundred years the weigh house was where a city checked what things truly weighed, in the open, where anyone could watch. This one checks GNOT against the dollar, on gno.land, every block.",
    "Three feeders publish",
    "One median answers",
    "Open the bank",
    "Read the law",
    "Cannot read Onyx",
    "WUSD, lent against the weighed number",
    "Deposit WUSD and earn 90% of what borrowers pay, or post GNOT collateral and draw against it. One pool, live on chain:",
    "WUSD supplied,",
    "out the door,",
    "GNOT held as collateral, borrow APR now",
    ". Your wallet signs every action. The site cannot move a micro.",
    "Deposit, earn, leave anytime",
    "The rate is law: 10% APR when the pool sits idle, up to 100% when every dollar is lent. Withdraw returns principal plus your share of interest, to the micro.",
    "Post GNOT, draw up to 70%",
    "Collateral is valued at the live median, never at a guess. Repay any time. The debt you owe is exact, floors and all, and the chain shows it to everyone.",
    "Any vault, seen by all",
    "Every vault publishes its collateral, debt and health factor each block. A vault past 75% is repaired by whoever gets there first, owner included.",
    "Four numbers, compiled in, no admin override",
    "Borrow to 70% of collateral value; at 75% the vault turns liquidatable. The gap between them is the warning band.",
    "Close factor. One liquidation repays at most half the debt, so no one can unwind a position in a single swing.",
    "Seizure value. The liquidator takes collateral worth the repayment plus a tenth. That tenth pays the watchers.",
    "Staleness. Past it the oracle refuses, and Borrow, RemoveCollateral and Liquidate stop cold until fresh prices return.",
    "It has already run, on the live testnet",
    "On 2026-12-03 the median was deliberately crashed 9.5%, inside the deviation guard, on Onyx. A vault fell to health factor 0.97 and turned red on the Watcher. Its own owner liquidated it, because the contract never asks who swings the hammer.",
    "Repaid 0.059998 WUSD. Seized 1.691711 GNOT. Vault green again in one transaction.",
    "· height 1599754 · onyx-1",
    # ---- bank borrower (flagged since M8.3) ----
    "Your vault",
    "Vault · live from chain",
    "shown by Adena at signing",
    "Health factor not computed while the feed is frozen. Collateral and debt stay visible as evidence.",
    "No vault yet. Add collateral first.",
    # COPY-PROPOSAL mirror of specimen context 5 for the remove button
    "Remove collateral refused: the feed is stale. No source has published within 300 blocks, so the bank freezes new risk. Repay and withdraw stay open.",
    # ---- bank saver (flagged since M8.4) ----
    "Your savings",
    "Deposits buy shares of the pool. Interest raises the share price, so your shares slowly redeem for more dollars than they cost. The faucet mints test dollars; withdrawals stay open even while the feed is frozen.",
    "Savings · live from chain",
    "Connect Adena to see your savings.",
    "Use every share I hold",
    # ---- watcher (flagged since M8.4) ----
    "Every vault, watched in public",
    "The bank publishes each vault's collateral, debt and health factor on every block. Enforcement needs no permission: the rules below are the whole contract.",
    "Vaults · live from chain",
    "The rules, verbatim",
    "70% of collateral value",
    "debt over 75%, HF under 1.00",
    "collateral worth 110% of repaid debt",
    "at most 50% of debt per call",
    "These four numbers are the entire enforcement layer. They live in the contract, not in anyone's discretion.",
    "No vaults yet. The first borrower writes the first row.",
    # ---- about (new in M8.5) ----
    "Product law · the six numbers, verbatim from the contract",
    "70% of collateral value at the live median",
    "debt over 75% of collateral value, health factor under 1.00",
    "collateral worth 110% of the repaid debt",
    "at most 50% of the debt in one call",
    "10% when the pool is idle, 100% when fully lent, linear between",
    "90% to savers, 10% to the protocol reserve",
    "These are v1 constants. Changing any of them means a new owner decision and a new realm version.",
    "The security wall",
    "never leave your wallet",
    "only Adena signs, never this app",
    "no admin can withdraw it",
    "new risk refuses, exits stay open",
    "The app reads the chain and builds transactions. Every entry in the bank requires a direct user call, so no contract can sign for you. The 1000 WUSD protocol seed is locked forever, redeemable by nobody, and spending bankers are built fresh per call and never stored.",
    "Prior art, cited with respect",
    "The savings share price and the per-block interest accrual follow ale_lend by Tavern Finance, a lending pool live on Onyx since 2026-11-30. We read its full source before writing ours, and its integer accrual pattern is the one this bank uses.",
    "The oracle stands beside Tapster by Onegeex, a staked GNOT/USD feed in Onyx's activation pipeline since 2026-11-26. We make no first-oracle claim. Our difference is operational: allowlisted exchange sources, a freeze instead of a guess, and every run receipted in the open.",
    "Every deploy, rehearsal, incident and cross-check has a receipt file. They live in gfeed-runs/ in the project folder and ship with the public repository at launch.",
    # ---- watcher liquidation lane (M8.6 live-session addition) ----
    "Liquidate · the repair, signed by you",
    # shared verbatim with the bank confirm box (ledged there as DYNAMIC)
    "Adena will ask you to approve one transaction. If you reject it, nothing changes.",
    # mainnet selector and notices (owner-approved journey O64; copy pending ratification)
    "WUSD is not on mainnet yet",
    "The GNOT-backed WUSD v2 is in design. Until it is live, the bank stays on Onyx testnet. Switch the network above to Onyx to use the v1 bank with test GNOT. The oracle above is already live on mainnet.",
    "Cannot read the chain",
    "The bank waits for WUSD v2",
    "The GNOT-backed WUSD v2 is in design. Until it is live, the bank stays on Onyx testnet. Switch the network above to Onyx to use the v1 bank with test GNOT.",
    "No mainnet vaults yet",
    "The watcher reads the bank. The GNOT-backed WUSD v2 is not live on mainnet yet, so there are no mainnet vaults to watch. Switch the network above to Onyx to watch the v1 vaults.",
    "Mainnet: the GNOT/USD oracle is live on gno.land. The bank v1 is a testnet product; the GNOT-backed WUSD v2 is in design.",
]

LABEL = [
    "Skip to content",
    "Connect Adena",
    "Sign in Adena",
    "Try again",
    "weighhouse",  # wordmark per NAME GATE O44 (owner decision 2026-12-03)
    "Home", "Bank", "Watcher", "About",
    "Mainnet", "Onyx testnet",
    # marquee action words, binding per O38
    "Deposit", "Borrow", "Repay", "Liquidate",
    # home
    "The pool", "Supplied", "Borrowed", "Borrow APR", "Live feed",
    "kucoin · kraken · coingecko",
    "The oracle", "Source table", "Source", "Price", "Age (blocks)", "Status", "Rejected",
    "Savings supplied", "Borrowed out", "Protocol reserve", "Liquidity (cash)",
    "GNOT collateral", "WUSD in existence", "People",
    # bank
    "Your wallet", "Saver", "Collateral", "Debt", "Max you may borrow now",
    "Add collateral", "Remove collateral", "Faucet", "Withdraw",
    "Amount (WUSD)", "Amount (GNOT)",
    "Your collateral becomes", "Your WUSD balance", "Share price now",
    "Mints to your address", "WUSD in existence becomes", "You deposit",
    "You receive", "Burns", "Pays out", "Your savings become",
    # watcher
    "Vault", "Health factor", "State",
    "Borrow limit", "Liquidation trigger", "Liquidator bonus", "Close factor",
    # about
    "Interest split", "Your keys", "Signing", "The freeze", "Receipts",
    "Contract repository", "Contract receipts",
    # about footer (M8.8 fix, owner-approved): static line, page reads no chain data
    "Onyx testnet · onyx-1",
    # watcher liquidation lane (M8.6)
    "You repay", "You seize at the live median", "Vault debt after",
    # home comp C (O46)
    "The bank", "The law", "The proof",
    "SAVERS", "BORROWERS", "WATCHERS",
    "300 blocks",
    # first-party chain check (owner-approved, 2026-12-03)
    "Check on chain",
]

MECHANICAL = [
    r"^[\d\s.,%·/+\-]+$",                       # pure numbers, units, separators
    r"^[$]?[\d.,]+ ?(WUSD|GNOT)?$",             # money skeletons
    r"^g1[a-z0-9…]+$",                          # addresses
    r"^gno\.land/[rp]/[a-z0-9]+/.*$",           # realm paths in prose
    r"^(Reading|reading|Last checked|Last scanned|Onyx ·|GetPrice:|chain |Savings read failed:|Cannot read Onyx right now:)",
    r"^—",                                      # dash placeholders
    r"^\d+/\d+ fresh$",
    r"^(ANSWERING|REFUSING|FROZEN|STALE|OK|LIQUIDATABLE|FRESH|n/a)$",
    r"^Health factor —$",
    r"^Utilization — · Borrow APR now — · — ppb per block$",
    r"^\d+ blocks · [\d.]+% · quorum \d+$",
    r"^\d+ savers · \d+ borrowers$",
    r"^reading chain…$",
    r"^Not connected$",
    r"^— (GNOT|WUSD)$",
    r"^chain —$",
    r"^[A-Za-z0-9+/]{20,}={1,2}$",   # base64 tx hashes (home proof block)
]

# Runtime templates: (exact literal as written in source, source file).
DYNAMIC = [
    # bank.astro, borrower lane
    ("Connect Adena to use this action.", "src/pages/bank.astro"),
    ("Add collateral sends GNOT with the call; the bank locks it as yours.", "src/pages/bank.astro"),
    ("Enter an amount above zero.", "src/pages/bank.astro"),
    ("(repay never takes more than you owe)", "src/pages/bank.astro"),
    ("not computed while the feed is frozen", "src/pages/bank.astro"),
    ("no debt", "src/pages/bank.astro"),
    ("Health factor: no debt. Green zone starts at 1.50.", "src/pages/bank.astro"),
    ("Adena is asking…", "src/pages/bank.astro"),
    ("Adena will ask you to approve one transaction. If you reject it, nothing changes.", "src/pages/bank.astro"),
    # bank.astro, saver lane
    ("The faucet mints test dollars to your address. At most 1000.000000 WUSD per call, no cooldown, no permission.", "src/pages/bank.astro"),
    ("Deposit moves WUSD from your balance into the pool and mints shares at the current price.", "src/pages/bank.astro"),
    ("Withdraw burns shares and pays their WUSD value. Open even while the feed is frozen.", "src/pages/bank.astro"),
    ("Share price = pool supplied / shares outstanding. Interest raises it; it never falls.", "src/pages/bank.astro"),
    ("(rounding dust stays in the pool)", "src/pages/bank.astro"),
    # wallet.js connect errors
    ("Adena not found in this browser. Install the Adena wallet extension to connect.", "src/lib/wallet.js"),
    ("Adena returned no account:", "src/lib/wallet.js"),
    # BaseLayout wallet note (mainnet selector, O64)
    ("Adena is on ", "src/layouts/BaseLayout.astro"),
    (". Signing will ask it to switch to ", "src/layouts/BaseLayout.astro"),
    # bank/watcher mainnet disabled state
    ("Mainnet · bank v2 not live", "src/pages/bank.astro"),
    ("Mainnet · bank v2 not live", "src/pages/watcher.astro"),
    # watcher.astro
    ("none liquidatable right now", "src/pages/watcher.astro"),
    ("liquidatable right now", "src/pages/watcher.astro"),
    ("n/a (feed frozen)", "src/pages/watcher.astro"),
    # index.astro (comp C home, O46)
    (" of 3 fresh · published at height ", "src/pages/index.astro"),
    (" · refuses below quorum 2", "src/pages/index.astro"),
    # txcheck.js (first-party chain check, owner-approved 2026-12-03)
    ("Asking Onyx…", "src/lib/txcheck.js"),
    ("Not on chain yet. The block lands in a few seconds.", "src/lib/txcheck.js"),
    ("On chain at height ", "src/lib/txcheck.js"),
    (". Success.", "src/lib/txcheck.js"),
    ("Refused on chain: ", "src/lib/txcheck.js"),
    ("the chain says no", "src/lib/txcheck.js"),
    ("Check failed: ", "src/lib/txcheck.js"),
    # bank/watcher footer status (M8.8 fix, owner-approved)
    ("Onyx · oracle height ", "src/pages/bank.astro"),
    ("Onyx · oracle height ", "src/pages/watcher.astro"),
    # watcher.astro liquidation lane (M8.6)
    ("Liquidation signed at block ", "src/pages/watcher.astro"),
    (" The row updates from the chain in a moment.", "src/pages/watcher.astro"),  # space-led since the full-hash block replaced "short." (verify pass 2026-12-03)
    ("Liquidate refused: ", "src/pages/watcher.astro"),
    (" Nothing changed.", "src/pages/watcher.astro"),
    (" WUSD (half of ", "src/pages/watcher.astro"),
    ("up to ", "src/pages/watcher.astro"),
    ("price unreadable", "src/pages/watcher.astro"),
]
