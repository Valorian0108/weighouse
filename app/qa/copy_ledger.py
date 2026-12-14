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
    # context 12, footer (BaseLayout); motto removed by owner 2026-12-14
    "Onyx testnet · every receipt in the open · prior art: ale_lend and Tapster, cited with respect",
    # context 5, frozen-borrow refusal (bank.astro disabled-button reason)
    "Borrow refused: the feed is stale. No source has published within 300 blocks, so the bank freezes new risk. Repay and withdraw stay open.",
    # context 10, watcher explainer (watcher.astro)
    "The emergency repair, paid to whoever arrives",
    "Liquidation is the bank's emergency repair. Anyone who repays half of a red vault's debt may take that vault's collateral at a 10% discount. The discount is the wage that keeps strangers patrolling, so no central liquidator is needed.",
    # context 11, about story (the motto heading was removed by owner 2026-12-14)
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
    # ---- bank v2 lanes (Step 9, awaiting owner ratification) ----
    # home, v2 bank card
    "Deposit WUSD and earn 90 percent of every minting fee, or post GNOT collateral and mint against it. One pool, live on chain:",
    "WUSD in the savings pool,",
    "WUSD of debt outstanding,",
    "GNOT held as collateral, one-time minting fee",
    "Post GNOT, mint up to 50%",
    "Collateral is valued at the live median, never at a guess. Each mint books a one-time fee of 1 percent. There is no interest and no due date, and the debt you owe is exact, floors and all.",
    "Any position, seen by all",
    "Every position publishes its collateral and debt each block. Below 160 percent collateral the position is repaired by whoever gets there first, owner included.",
    # home, v2 step + law cards
    "The pool earns 90 percent of every minting fee, so the share price rises as the bank is used and never falls. Withdraw returns your shares' WUSD, to the micro, even while the bank is paused.",
    "Mint to half your collateral's value; below 160 percent the position turns liquidatable. The gap between them is the warning band.",
    "Staleness. Past it the oracle refuses, and Mint, RemoveCollateral, GNOT repayment and Liquidate stop cold until fresh prices return.",
    # bank page, v2 borrower lane
    "Your position",
    "You may mint WUSD up to half your collateral's worth at the live median price. Each mint books a one-time fee of 1 percent, added to your debt. There is no interest and no due date. Your position stays safe at or above 200 percent collateral. Below 160 percent anyone may liquidate it.",
    # bank page, v2 saver lane
    "Deposits buy shares of the pool. The pool earns 90 percent of every minting fee, so the share price rises as the bank is used; it never falls. This bank has no faucet: WUSD is minted against GNOT collateral in the borrower lane. Withdrawals stay open even while the bank is paused.",
    # watcher, v2 lane
    "Every position, watched in public",
    "The bank publishes each position's collateral and debt on every block. This page values them at the live median, the same math the chain runs. Enforcement needs no permission: the rules below are the whole contract.",
    "50% of collateral value (200% minimum)",
    "collateral below 160% of debt",
    "1%, split 90/10 pool and reserve",
    "5,000 WUSD system-wide, 1,000 WUSD per position",
    "These numbers are the entire enforcement layer. They are fixed at deploy: the contract has no setter and no reserve withdrawal.",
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
    # bank v2 lanes (Step 9): eyebrows, row labels, button names
    "Position · live from chain", "Positions · live from chain",
    "Collateral ratio", "Max you may mint now",
    "Mint", "Repay with GNOT", "Repay with WUSD",
    "Send exactly what the full debt needs",
    "You send", "One-time minting fee, added to your debt",
    "Refund if you send more than the debt",
    "Position", "Position debt after",
    "Minting limit", "One-time minting fee", "Debt caps",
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
    # Step 10 fix: Adena answers at broadcast with no height, so receipts print
    # a txHeightSpan placeholder and resolveTxHeights fills the real block from
    # the chain (COPY-PROPOSAL, awaiting owner ratification).
    ("block …", "src/lib/txcheck.js"),
    ("block unconfirmed", "src/lib/txcheck.js"),
    # bank/watcher footer status (M8.8 fix, owner-approved)
    ("Onyx · oracle height ", "src/pages/bank.astro"),
    ("Onyx · oracle height ", "src/pages/watcher.astro"),
    # watcher.astro liquidation lane (M8.6)
    ("Liquidation signed at ", "src/pages/watcher.astro"),  # Step 10 fix: the block number now arrives from txProof after broadcast, via txHeightSpan
    (" The row updates from the chain in a moment.", "src/pages/watcher.astro"),  # space-led since the full-hash block replaced "short." (verify pass 2026-12-03)
    ("Liquidate refused: ", "src/pages/watcher.astro"),
    (" Nothing changed.", "src/pages/watcher.astro"),
    (" WUSD (half of ", "src/pages/watcher.astro"),
    ("up to ", "src/pages/watcher.astro"),
    ("price unreadable", "src/pages/watcher.astro"),
    # ---- bank v2 lanes (Step 9): runtime templates ----
    # status-rail sentences (all three pages carry the same set)
    ("Bank paused and feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Bank paused and feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse. Repay with WUSD, add collateral and savings stay open.", "src/pages/watcher.astro"),
    ("Bank paused and feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse. Repay with WUSD, add collateral and savings stay open.", "src/pages/index.astro"),
    ("Bank paused. Mint, remove collateral and liquidate refuse until the owner reopens. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Bank paused. Mint, remove collateral and liquidate refuse until the owner reopens. Repay with WUSD, add collateral and savings stay open.", "src/pages/watcher.astro"),
    ("Bank paused. Mint, remove collateral and liquidate refuse until the owner reopens. Repay with WUSD, add collateral and savings stay open.", "src/pages/index.astro"),
    ("Feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse until two sources are fresh again. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse until two sources are fresh again. Repay with WUSD, add collateral and savings stay open.", "src/pages/watcher.astro"),
    ("Feed frozen. Mint, remove collateral, GNOT repayment and liquidate refuse until two sources are fresh again. Repay with WUSD, add collateral and savings stay open.", "src/pages/index.astro"),
    # bank.astro v2 borrower lane: refusals mirror the contract panics
    ("Connect Adena to see your position.", "src/pages/bank.astro"),
    ("Mint refused while the bank is paused. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Mint refused while the price feed is frozen. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Mint refused: the call must attach GNOT. Enter the GNOT to lock with this mint.", "src/pages/bank.astro"),  # Step 10 fix, COPY-PROPOSAL
    ("GNOT repayment refused while the price feed is frozen. Repay with WUSD stays open.", "src/pages/bank.astro"),
    ("Remove collateral refused while the bank is paused. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("Collateral removal refused while the price feed is frozen. Repay with WUSD, add collateral and savings stay open.", "src/pages/bank.astro"),
    ("No debt to repay.", "src/pages/bank.astro"),
    ("No collateral to remove.", "src/pages/bank.astro"),
    ("Enter the WUSD amount to mint.", "src/pages/bank.astro"),
    ("Mint refused: per-position cap. Your total debt would be ", "src/pages/bank.astro"),
    ("Mint refused: system debt ceiling reached (5000.000000 WUSD).", "src/pages/bank.astro"),
    ("Mint refused: the position would fall below 200 percent. With ", "src/pages/bank.astro"),
    ("Repay with WUSD instead.", "src/pages/bank.astro"),
    ("Removal refused: the position would fall below 200 percent. Repay first, or remove less.", "src/pages/bank.astro"),
    ("Health factor: no debt. Green zone starts at 1.25, the 200 percent minimum.", "src/pages/bank.astro"),
    (" · below 1.00: liquidatable, anyone may repay part of the debt and seize collateral with a 10 percent bonus", "src/pages/bank.astro"),
    (" · below the 200 percent minimum: add collateral or repay", "src/pages/bank.astro"),
    # bank.astro v2 borrower lane: helper lines
    ("Mint locks the GNOT you attach and books WUSD debt in one call. The one-time fee of 1 percent is added to the debt.", "src/pages/bank.astro"),
    ("Repay with GNOT values the GNOT you attach at the live median. Anything above the full debt is refunded.", "src/pages/bank.astro"),
    ("Repay with WUSD burns your WUSD against the debt. It never takes more than you owe.", "src/pages/bank.astro"),
    ("Remove collateral returns GNOT only while the position stays at or above 200 percent.", "src/pages/bank.astro"),
    # bank.astro v2 borrower lane: field labels and confirm values
    ("GNOT to lock with this mint", "src/pages/bank.astro"),  # Step 10 fix: the attach is not optional, sentUGNOT demands one coin type
    ("WUSD to mint", "src/pages/bank.astro"),
    (" WUSD (1 percent, one time)", "src/pages/bank.astro"),
    # bank.astro v2 borrower lane: confirmations
    ("Minted ", "src/pages/bank.astro"),
    (" Your debt carries the amount plus the one-time fee of 1 percent.", "src/pages/bank.astro"),
    ("Repaid up to ", "src/pages/bank.astro"),
    ("GNOT repayment signed at ", "src/pages/bank.astro"),  # Step 10 fix: height filled from the chain, see txHeightSpan
    (" The chain valued ", "src/pages/bank.astro"),
    (" GNOT at the live median, capped the repayment at your debt and refunded any excess.", "src/pages/bank.astro"),
    ("Locked ", "src/pages/bank.astro"),
    (" GNOT as collateral at ", "src/pages/bank.astro"),  # Step 10 fix: height filled from the chain
    ("Removed ", "src/pages/bank.astro"),
    (" GNOT from collateral at ", "src/pages/bank.astro"),  # Step 10 fix: height filled from the chain
    (" refused: ", "src/pages/bank.astro"),
    # bank.astro v2 saver lane
    ("Reading your savings from the chain.", "src/pages/bank.astro"),
    ("Share price = pool WUSD / shares outstanding. Minting fees raise it; it never falls.", "src/pages/bank.astro"),
    ("No savings yet. Deposit WUSD; the borrower lane mints it against GNOT collateral.", "src/pages/bank.astro"),
    ("Withdraw burns shares and pays their WUSD value. Open even while the bank is paused.", "src/pages/bank.astro"),
    ("Amount to receive (WUSD)", "src/pages/bank.astro"),
    ("Deposit refused: you hold ", "src/pages/bank.astro"),
    (" WUSD. The borrower lane mints WUSD against GNOT collateral.", "src/pages/bank.astro"),
    ("Withdraw refused: that amount redeems no shares at the current share price.", "src/pages/bank.astro"),
    ("Withdraw refused: those shares redeem for nothing. Dust stays in the pool for the remaining savers.", "src/pages/bank.astro"),
    (" shares ≈ ", "src/pages/bank.astro"),
    (" WUSD per share", "src/pages/bank.astro"),
    ("Using every share you hold (", "src/pages/bank.astro"),
    # watcher.astro v2 lane
    ("No open positions. The first minter writes the first row.", "src/pages/watcher.astro"),
    ("feed frozen", "src/pages/watcher.astro"),
    ("liquidations paused", "src/pages/watcher.astro"),
    ("nothing repayable: the collateral cannot cover the bonus at this price", "src/pages/watcher.astro"),
    (" WUSD (the most one call may repay here)", "src/pages/watcher.astro"),
    # bank/watcher v2 footer status (Step 9)
    (" · bank v2 height ", "src/pages/bank.astro"),
    (" · bank v2 height ", "src/pages/watcher.astro"),
]
