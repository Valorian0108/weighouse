# Railway feeder runbook (weighhouse oracle)

This deploys the weighhouse price feeder as a hosted cron service so the oracle
stays fresh without a local machine running. One image, one service per chain.

## What runs
- A Debian slim container with two static binaries, `gnokey` (gno v1.8.0) and
  `feeder` (this repo's M4 bot), plus `entrypoint.sh`.
- On each cron fire the entrypoint re-imports the THREE feeder keys from
  mnemonic secrets, runs ONE feed cycle against the chain's oracle/v1, and exits.
- Security boundary: only the feeder keys are present. The admin key (alice) is
  NEVER given to Railway. A leaked feeder key can at worst spend that feeder's
  small GNOT balance and submit a price, and a bad price is rejected by the
  oracle's 10 percent deviation guard.

## Prereqs
- Railway CLI is installed on Windows at `AppData\Roaming\npm\railway`. Run it
  from PowerShell, not WSL (it needs `node` on PATH, which WSL does not have).
- You (the owner) must log in. Account actions are yours, not the agent's.

## Step 1. Log in (PowerShell)
    railway login
This opens a browser. Approve it with your Railway account.

## Step 2. Build the binaries (WSL)
The agent can run these. They produce `railway/bin/gnokey` and `railway/bin/feeder`:
    bash build-scripts/bank_v2_step11_gnokey_static.sh
    bash build-scripts/bank_v2_step11_railway_build.sh

## Step 3. Get the THREE feeder mnemonics (WSL, owner only)
Open the backup and copy ONLY the feeder lines. Do not copy alice.
    grep -iE -A1 'feeder-(kucoin|kraken|coingecko)' /home/user_realz/gno_keys_MNEMONICS_backup.txt
Keep them private. You will paste each one into a Railway secret.

## Step 4. Create the project, service and deploy (PowerShell)
One command does the browser login, project + service creation, upload and deploy:
    cd "C:\Users\USER\weighhouse-mainnet\railway"
    railway up -y --new --name weighhouse-feeder
Approve the browser sign-in when it appears. `-y` skips the surrounding prompts,
`--new` creates the project + service from this directory, and the upload
includes `bin/` (it is not gitignored). The image builds from `Dockerfile`.
The image build does not need the secrets; only the container run does, so set
the variables in Step 5 before the first cron fire.

Cron, restart policy and start command live in `.railway/railway.ts`
(Infrastructure as Code), NOT in railway.json: new Railway services ignore
Config as Code entirely, which is why railway.json was deleted. After any
change to the IaC file:
    railway config plan     (read-only preview; must show 0 to destroy)
    railway config apply --yes
Variables are `managed: false` in the IaC file, so plan/apply never read or
write them; they are set once with `railway variable set` (Step 5). The
`railway` npm package in this directory is the CLI's own SDK, needed locally to
evaluate the IaC file; it is not part of the feeder image.

## Step 5. Set the secrets (CLI, masked; or dashboard Variables tab)
    GNOKEY_PASSWORD           any value. It only encrypts the ephemeral on-disk
                              copy inside the container, and both the import and
                              the signing read this same value, so it does not
                              need to match the original WSL password.
    FEEDER_KUCOIN_MNEMONIC    the feeder-kucoin bip39 phrase
    FEEDER_KRAKEN_MNEMONIC    the feeder-kraken bip39 phrase
    FEEDER_COINGECKO_MNEMONIC the feeder-coingecko bip39 phrase
    CHAIN                     onyx      (mainnet for the mainnet service)
    MODE                      once      (leave as once for cron)
Optional: FEED_INTERVAL (loop mode only), GAS_WANTED (default 9000000),
ORACLE_PKG (default the waag oracle/v1).
The mnemonics were set from PowerShell via stdin redirection so the phrases
never entered argv or shell history:
    cmd /c 'railway variable set FEEDER_KUCOIN_MNEMONIC --stdin --skip-deploys < file.txt'
Use `--skip-deploys` while setting a batch, then redeploy once. WARNING:
`railway variable list` prints raw values, never masked. Do not run it in a
shared screen or agent transcript; the Variables tab in the dashboard masks
them. Variables only reach containers on a NEW deployment, so after setting
them run `railway redeploy -y` (or let a config apply create one).

## Step 6. Trigger the first run and verify
- Fire one run immediately instead of waiting for the clock:
    railway cron run --yes
- Watch it:
    railway logs        (build, deploy and run logs)
    railway cron list   (schedule, recent cron runs and their status)
    railway status      (Cron jobs section shows the schedule and next run)
- The run log should show `entrypoint: keys imported; starting feeder`, then one
  `cycle 1 (HEALTHY ...)` line with three ok prices, then the process exits.
- Confirm the chain oracle stays ANSWERING by running this a few times over
  about 20 minutes. The median age should stay under 300 blocks:
    bash build-scripts/bank_v2_step11_postfresh.sh
- CLI confirmed installed: `railway 5.79.0`.

## Current deployment (Onyx pilot, Dec 14 2026)
- Project weighhouse-feeder `6d962608-0f9d-4df9-a386-3116965b4c30`, service
  `9893b6e9-137d-4bdb-8f48-026cb09beb25`, environment production, region iad.
- Cron `*/5 * * * *`, restartPolicy NEVER, startCommand /entrypoint.sh, builder
  DOCKERFILE, all set through `.railway/railway.ts` + `railway config apply`.
- Six variables set: CHAIN=onyx, MODE=once, GNOKEY_PASSWORD (random), and the
  three FEEDER_*_MNEMONIC secrets.

## Current deployment (mainnet, Dec 15 2026)
- Same project, second service `weighhouse-feeder-mainnet`
  `f8129ab7-5786-4c1b-abc3-ac42e808afd3`, region iad, declared in
  `.railway/railway.ts` beside the Onyx service; `railway config plan` showed
  1 add / 0 change / 0 destroy, then `railway config apply --yes` created it.
- Deployment `e883137b-cbc2-49a7-88ac-a219a322f7b7` built from the same
  Dockerfile and binaries via `railway up -y --service weighhouse-feeder-mainnet`.
- Six variables set with `--service weighhouse-feeder-mainnet --skip-deploys`:
  CHAIN=mainnet, MODE=once, a fresh random GNOKEY_PASSWORD, and the same three
  FEEDER_*_MNEMONIC secrets (stdin redirection, values never printed).
  Plain `KEY value` form is rejected by the CLI; use `KEY=value` or `--stdin`.
- First cron fires 12:34:42 and 12:35:15 local, both EXITED (11s, 15s); run log
  shows the three key imports, chain=mainnet, and `cycle 1 (HEALTHY, 12.922s)`
  with real broadcasts at heights 2302860, 2302861, 2302862.
- Funding (owner-approved 2026-12-15): alice sent 9 GNOT to each feeder from
  gnoland-1, heights 2302734 / 2302740 / 2302746, receipt
  `gfeed-runs/bank_v2_step11_fund_mainnet.log`. 9 GNOT is ~800 cycles at
  11,250 ugnot, about 2.8 days at a 5-minute cron, which carries past the
  hackathon deadline; alice kept ~3.77 GNOT. Top up the same way with
  `build-scripts/bank_v2_step11_fund_mainnet.sh` (edit AMOUNT first).
- Watch spend with `railway cron list --service weighhouse-feeder-mainnet` and
  the chain-side probe `build-scripts/bank_v2_step11_postfresh.sh`.

## Cost and funding (important)
- Each mainnet SubmitPrice pays the full gas cap, 11250 ugnot. One 3-source cycle
  is about 0.034 GNOT (about $0.0015 at $0.044 per GNOT).
- A 5-minute cron runs 288 cycles per day: about 9.7 GNOT per day (about $0.43).
  A 10-minute cron halves that and 15-minute thirds it. The staleness window is
  about 19 minutes (300 blocks), so anything at or under about 15 minutes keeps
  the oracle ANSWERING.
- The three feeders currently hold about 0.97 GNOT each (about 2.9 GNOT total),
  which is only a few hours at a 5-minute cron. To run around the clock they need
  funding. alice holds about 38.9 GNOT and can send GNOT to the three feeder
  addresses (an owner action with the admin key). About 30 GNOT funds roughly
  three days at 5 minutes or nine days at 15 minutes.
- Onyx gas is testnet GNOT (free from the faucet), so a 24/7 Onyx service costs
  nothing real. Only the mainnet service needs funded feeders.
- You can pause spend at any time by disabling the service in the Railway
  dashboard, then re-enable it before a demo or judging.

## Adding a third chain or service
The Onyx service went first (pilot), mainnet second (Dec 15 2026, now live).
The pattern for any further service: declare it in `.railway/railway.ts`
(same build and deploy block), `railway config plan` (must show 0 to destroy),
`railway config apply --yes`, set the six variables with `--service NAME
--skip-deploys`, then `railway up -y --service NAME` to build and deploy.
The feeder addresses are the same on every chain; only the per-chain GNOT
balances differ, so fund them before the first cron fire.
