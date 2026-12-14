// The Waag app — bank v2 CDP math. Exact BigInt mirror of
// gfeed/contracts/p/cdpmath/v0/cdpmath.gno (primary source, read 2026-12-14).
// Same rules as shares.js: plain ESM JS (no TypeScript, no dependencies) so
// Node can run the exact expressions the browser runs, which is what makes
// the Python cross-check (O43 layer 2 pattern) possible.
//
// Validation mirrors the package's panics: every guard throws with the same
// message the chain would, so the UI can refuse before signing with the
// contract's own reason, and the cross-check can compare refusals too.
//
// Every function takes and returns BigInt micro-units (ugnot, micro-WUSD,
// micro-USD) unless the name says otherwise. JS BigInt division truncates
// toward zero; all operands here are non-negative, so it floors exactly like
// Gno's int64 division.

// ---- product parameters (cdpmath.gno) ----
export const MICRO = 1000000n;
export const BPS = 10000n;
export const MIN_COLLATERAL_RATIO_BPS = 20000n; // 200 percent minimum
export const LIQUIDATION_THRESHOLD_BPS = 16000n; // below 160 percent: liquidatable
export const LIQUIDATION_PENALTY_BPS = 1000n; // liquidator bonus, 10 percent
export const CLOSE_FACTOR_BPS = 5000n; // one liquidation repays at most 50 percent
export const MINTING_FEE_BPS = 100n; // one-time 1 percent, booked at mint
export const SAVINGS_SHARE_BPS = 9000n; // fee split: 90 percent to the pool
export const RESERVE_SHARE_BPS = 1000n; // fee split: 10 percent to the reserve

// ---- caps (cdpmath.gno) ----
export const MIN_AMOUNT_MICRO = 1000000n; // 1 WUSD per operation
export const MAX_AMOUNT_MICRO = 1000000000n; // 1,000 WUSD per operation
export const DEBT_CEILING_MICRO = 5000000000n; // 5,000 WUSD system-wide
export const PER_USER_DEBT_CAP_MICRO = 1000000000n; // 1,000 WUSD per position
export const MIN_COLLATERAL_UGNOT = 1000000n; // 1 GNOT per collateral move
export const MAX_COLLATERAL_UGNOT = 1000000000000n; // 1,000,000 GNOT
export const MAX_PRICE_MICRO = 10000000000n; // $10,000 per GNOT, second wall
export const MAX_POOL_EXCESS_MICRO = 1000000000n; // 1,000 WUSD cumulative fee excess
export const MAX_TOTAL_SHARES = 5000000000n;
export const MAX_POOL_WUSD_MICRO = DEBT_CEILING_MICRO + MAX_POOL_EXCESS_MICRO;
export const NO_DEBT_HEALTH_FACTOR_100 = 1000000n; // sentinel for a zero-debt position

function fail(msg) {
  throw new Error("cdpmath: " + msg);
}

// ---- validation (mirror of the Must* guards) ----
export function mustValidAmount(a) {
  if (a < MIN_AMOUNT_MICRO || a > MAX_AMOUNT_MICRO) fail("amount must be >= 1 WUSD and <= 1,000 WUSD");
}
export function mustValidCollateral(c) {
  if (c < 0n || c > MAX_COLLATERAL_UGNOT) fail("collateral out of range");
  if (c > 0n && c < MIN_COLLATERAL_UGNOT) fail("collateral must be zero or >= 1 GNOT");
}
export function mustValidPrice(p) {
  if (p <= 0n || p > MAX_PRICE_MICRO) fail("price must be > 0 and <= MaxPriceMicroUSD");
}
export function mustValidDebt(d) {
  if (d < 0n || d > DEBT_CEILING_MICRO) fail("debt out of range");
}
export function mustValidPool(p) {
  if (p < 0n || p > MAX_POOL_WUSD_MICRO) fail("pool out of range");
}
export function mustValidShares(s) {
  if (s < 0n || s > MAX_TOTAL_SHARES) fail("shares out of range");
}

// ---- split multiplication (mulDivFloor and ceilDiv in the source) ----
function mulDivFloor(a, b, c) {
  if (a < 0n || b < 0n || c <= 0n) fail("mulDivFloor invalid operand");
  return (a / c) * b + ((a % c) * b) / c;
}
function ceilDiv(a, b) {
  if (a < 0n || b <= 0n) fail("ceilDiv invalid operand");
  return (a + b - 1n) / b;
}

// ---- valuation ----
// GNOT to micro-USD at the oracle price, floored, split around MICRO so the
// product never has to fit (CollateralValueMicroUSD).
export function collateralValueMicroUSD(collateralUgnot, priceMicroUSD) {
  mustValidCollateral(collateralUgnot);
  mustValidPrice(priceMicroUSD);
  return (collateralUgnot / MICRO) * priceMicroUSD + ((collateralUgnot % MICRO) * priceMicroUSD) / MICRO;
}

// ---- minting fee ----
// The one-time fee on a mint, rounded up: ceil(amount / 100).
export function mintingFeeMicroWUSD(amountMicroWUSD) {
  mustValidAmount(amountMicroWUSD);
  return ceilDiv(amountMicroWUSD * MINTING_FEE_BPS, BPS);
}
// The debt booked by a mint: amount plus fee, from the start.
export function debtAfterMintMicroWUSD(amountMicroWUSD) {
  mustValidAmount(amountMicroWUSD);
  return amountMicroWUSD + mintingFeeMicroWUSD(amountMicroWUSD);
}

// ---- risk ----
// Largest mint that keeps the position at or above 200 percent after the fee,
// clamped by the per-user cap. The realm re-checks the exact debt after.
export function maxMintMicroWUSD(collateralUgnot, priceMicroUSD, existingDebtMicroWUSD) {
  mustValidDebt(existingDebtMicroWUSD);
  const value = collateralValueMicroUSD(collateralUgnot, priceMicroUSD);
  const limitDebt = value / 2n;
  if (existingDebtMicroWUSD >= limitDebt) return 0n;
  let room = limitDebt - existingDebtMicroWUSD;
  const userRoom = PER_USER_DEBT_CAP_MICRO - existingDebtMicroWUSD;
  if (userRoom < room) room = userRoom;
  if (room <= 0n) return 0n;
  return (room * BPS) / (BPS + MINTING_FEE_BPS);
}

// Health factor scaled by 100. 100 = 1.00 = the liquidation point at exactly
// 160 percent collateral; a 200 percent position reads 125. Zero debt
// returns the NO_DEBT_HEALTH_FACTOR_100 sentinel, never a ratio.
export function healthFactor100(collateralUgnot, priceMicroUSD, debtMicroWUSD) {
  mustValidDebt(debtMicroWUSD);
  if (debtMicroWUSD === 0n) return NO_DEBT_HEALTH_FACTOR_100;
  const value = collateralValueMicroUSD(collateralUgnot, priceMicroUSD);
  return (mulDivFloor(value, BPS, LIQUIDATION_THRESHOLD_BPS) * 100n) / debtMicroWUSD;
}

// True when value / debt is strictly below 1.6. Exactly 160 percent is healthy.
export function isLiquidatable(collateralUgnot, priceMicroUSD, debtMicroWUSD) {
  mustValidDebt(debtMicroWUSD);
  if (debtMicroWUSD === 0n) return false;
  const value = collateralValueMicroUSD(collateralUgnot, priceMicroUSD);
  const scaled = debtMicroWUSD * LIQUIDATION_THRESHOLD_BPS;
  const threshold = scaled / BPS;
  if (value < threshold) return true;
  return value === threshold && scaled % BPS !== 0n;
}

// The close-factor cap for one liquidation: 50 percent of the debt.
export function maxRepayableMicroWUSD(debtMicroWUSD) {
  mustValidDebt(debtMicroWUSD);
  return (debtMicroWUSD * CLOSE_FACTOR_BPS) / BPS;
}

// Largest repay whose 10 percent bonus is fully covered by the collateral.
export function maxRepayForCollateralMicroWUSD(collateralUgnot, priceMicroUSD) {
  const value = collateralValueMicroUSD(collateralUgnot, priceMicroUSD);
  const repay = mulDivFloor(value, BPS, BPS + LIQUIDATION_PENALTY_BPS);
  return repay > DEBT_CEILING_MICRO ? DEBT_CEILING_MICRO : repay;
}

// GNOT a liquidator receives for a repay: value plus the 10 percent penalty,
// converted at the price, floored.
export function seizeUgnotForRepayMicroWUSD(repayMicroWUSD, priceMicroUSD) {
  if (repayMicroWUSD <= 0n || repayMicroWUSD > DEBT_CEILING_MICRO) fail("repay out of range");
  mustValidPrice(priceMicroUSD);
  const seizeValue = mulDivFloor(repayMicroWUSD, BPS + LIQUIDATION_PENALTY_BPS, BPS);
  return (seizeValue * MICRO) / priceMicroUSD;
}

// GNOT whose value covers a WUSD amount at the price, rounded up.
export function gnotForWusdCeil(wusdMicro, priceMicroUSD) {
  if (wusdMicro <= 0n || wusdMicro > DEBT_CEILING_MICRO) fail("wusd out of range");
  mustValidPrice(priceMicroUSD);
  return ceilDiv(wusdMicro * MICRO, priceMicroUSD);
}

// ---- savings ----
// Split a minting fee 90/10 pool/reserve. While the pool has no shares the
// whole fee goes to the reserve; the pool's cumulative excess is capped.
export function splitFeeMicroWUSD(feeMicroWUSD, poolWusd, totalShares) {
  if (feeMicroWUSD < 0n || feeMicroWUSD > MAX_AMOUNT_MICRO) fail("fee out of range");
  mustValidPool(poolWusd);
  mustValidShares(totalShares);
  if (poolWusd < totalShares) fail("pool below shares");
  if (totalShares === 0n) return { poolCut: 0n, reserveCut: feeMicroWUSD };
  let poolCut = (feeMicroWUSD * SAVINGS_SHARE_BPS) / BPS;
  const excess = poolWusd - totalShares;
  let room = MAX_POOL_EXCESS_MICRO - excess;
  if (room < 0n) room = 0n;
  if (poolCut > room) poolCut = room;
  return { poolCut, reserveCut: feeMicroWUSD - poolCut };
}

// Shares minted for a WUSD deposit, floored; rounding favors the pool.
// Includes the Step 8 FV2 fix: the post-deposit pool, share and excess
// bounds are validated too, exactly like the chain does before custody moves.
export function sharesForDeposit(amountMicroWUSD, poolWusd, totalShares) {
  mustValidAmount(amountMicroWUSD);
  mustValidPool(poolWusd);
  mustValidShares(totalShares);
  if (poolWusd < totalShares) fail("pool below shares");
  if (totalShares === 0n) {
    if (poolWusd !== 0n) fail("pool has WUSD but no shares");
    return amountMicroWUSD;
  }
  const d = poolWusd - totalShares;
  const shares = amountMicroWUSD - ceilDiv(amountMicroWUSD * d, poolWusd);
  if (shares <= 0n) fail("deposit mints zero shares");
  const newPool = poolWusd + amountMicroWUSD;
  const newTotalShares = totalShares + shares;
  if (newTotalShares > MAX_TOTAL_SHARES) fail("share cap exceeded");
  if (newPool > MAX_POOL_WUSD_MICRO) fail("pool cap exceeded");
  if (newPool - newTotalShares > MAX_POOL_EXCESS_MICRO) fail("pool excess cap exceeded");
  return shares;
}

// WUSD paid for shares, floored. A full exit is exact: shares == totalShares
// returns the whole pool.
export function amountForWithdraw(shares, poolWusd, totalShares) {
  mustValidShares(shares);
  mustValidPool(poolWusd);
  mustValidShares(totalShares);
  if (totalShares === 0n) fail("no shares to redeem");
  if (shares > totalShares) fail("shares exceed total");
  if (poolWusd < totalShares) fail("pool below shares");
  const d = poolWusd - totalShares;
  return shares + (shares * d) / totalShares;
}
