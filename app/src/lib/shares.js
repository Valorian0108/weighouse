// The Waag app — savings share math. Exact BigInt mirror of
// gfeed/contracts/p/lendmath/v0/shares.gno (primary source, read 2026-12-03):
//   SharesForDeposit:  genesis (totalShares==0) -> shares = amount (1:1, protocol seed only)
//                      else shares = amount * totalShares / totalSupplied   (floor)
//   AmountForWithdraw: amount = shares * totalSupplied / totalShares        (floor)
// Both floors leave sub-micro dust inside the pool, accruing to remaining
// savers; the UI says so instead of hiding it.
// Lives in its own module so Node (and the Python twin, O43 layer 2) can run
// the exact same expressions the browser runs.

export const MAX_AMOUNT_MICRO = 1000000000n; // lendmath.MaxAmountMicro: 1,000 WUSD per call

export function sharesForDeposit(amountMicro, totalShares, totalSuppliedMicro) {
  const a = BigInt(amountMicro), ts = BigInt(totalShares), sup = BigInt(totalSuppliedMicro);
  if (ts === 0n) return a; // genesis branch: under O26 only the protocol seed ever hits this
  return (a * ts) / sup;
}

export function amountForWithdraw(shares, totalShares, totalSuppliedMicro) {
  const s = BigInt(shares), ts = BigInt(totalShares), sup = BigInt(totalSuppliedMicro);
  if (ts === 0n) return 0n; // empty pool: the chain panics; the UI refuses before signing
  return (s * sup) / ts;
}

// Inverse used by the WUSD-denominated withdraw form: how many shares redeem
// for at least the typed amount? Floor of amount*totalShares/totalSupplied can
// pay a dust-hair under the typed amount, so the form shows the exact payout
// of the computed shares (amountForWithdraw) next to it. Never rounds up:
// rounding up could burn a share the saver did not mean to spend.
export function sharesForAmount(amountMicro, totalShares, totalSuppliedMicro) {
  return sharesForDeposit(amountMicro, totalShares, totalSuppliedMicro);
}
