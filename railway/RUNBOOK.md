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
For the Onyx pilot set CHAIN=onyx in Step 5; add a mainnet service later with
`railway add` in the same project. Then in the dashboard open the service
Settings and confirm the Cron Schedule is `*/5 * * * *` in case it was not picked
up from railway.json. The image build does not need the secrets; only the
container run does, so set the variables in Step 5 before the first cron fire.

## Step 5. Set the secrets (dashboard, service Variables)
    GNOKEY_PASSWORD           any value. It only encrypts the ephemeral on-disk
                              copy inside the container, and both the import and
                              the signing read this same value, so it does not
                              need to match the original WSL password.
    FEEDER_KUCOIN_MNEMONIC    the feeder-kucoin bip39 phrase
    FEEDER_KRAKEN_MNEMONIC    the feeder-kraken bip39 phrase
    FEEDER_COINGECKO_MNEMONIC the feeder-coingecko bip39 phrase
    CHAIN                     mainnet   (or onyx)
    MODE                      once      (leave as once for cron)
Optional: FEED_INTERVAL (loop mode only), GAS_WANTED (default 9000000),
ORACLE_PKG (default the waag oracle/v1).

## Step 6. Trigger the first run and verify
- Fire one run immediately instead of waiting for the clock:
    railway cron run
  (or `railway redeploy`).
- Watch it:
    railway logs        (build, deploy and run logs)
    railway cron list   (recent cron runs and their status)
- The run log should show `entrypoint: keys imported; starting feeder`, then one
  `cycle 1 (HEALTHY ...)` line with three ok prices, then the process exits.
- Confirm the chain oracle stays ANSWERING by running this a few times over
  about 20 minutes. The median age should stay under 300 blocks:
    bash build-scripts/bank_v2_step11_postfresh.sh
- CLI confirmed installed: `railway 5.79.0`. Non-secret variables (CHAIN, MODE)
  can also be set from PowerShell with `railway variable set CHAIN=mainnet`, but
  set the three mnemonics in the dashboard so they never enter shell history.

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

## Adding Onyx later
Create a second service in the same project from the same image, set CHAIN=onyx
and the same three mnemonics, and give it the same cron. The feeder addresses are
the same on both chains; only the per-chain GNOT balances differ, so make sure the
onyx feeder keys hold enough testnet GNOT for gas.
