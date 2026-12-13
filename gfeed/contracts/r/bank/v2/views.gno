package bank

// Read-only views for the app, other realms and tests. None of them touches
// the oracle or moves money.

// BalanceOf returns an address's WUSD balance in micro-WUSD.
func BalanceOf(who address) int64 {
	return Token.BalanceOf(who)
}

// TotalSupply returns the WUSD supply in micro-WUSD.
func TotalSupply() int64 {
	return Token.TotalSupply()
}

// GetDecimals returns the token decimals.
func GetDecimals() int64 {
	return int64(Token.GetDecimals())
}

// PoolAddress returns the realm address that holds GNOT and pool WUSD.
func PoolAddress() address {
	return poolAddr
}

// CollateralOf returns a position's GNOT collateral in ugnot.
func CollateralOf(who address) int64 {
	p := getPosition(who)
	if p == nil {
		return 0
	}
	return p.collateralUgnot
}

// DebtOf returns a position's WUSD debt in micro-WUSD.
func DebtOf(who address) int64 {
	p := getPosition(who)
	if p == nil {
		return 0
	}
	return p.debtMicroWUSD
}

// PoolSnapshot returns the whole bank state in one read. Fields:
// total collateral GNOT, total debt WUSD, pool WUSD, total savings shares,
// reserve WUSD, reserve GNOT, bad debt WUSD, paused.
func PoolSnapshot() (totalCollateral, totalDebt, poolWusd, shares, reserveWusd, reserveGnot, badDebt int64, paused bool) {
	return totalCollateralUgnot,
		totalDebtMicroWUSD,
		poolWusdMicro,
		totalShares,
		reserveWusdMicro,
		reserveGnotUgnot,
		badDebtMicroWUSD,
		pausedFlag
}
