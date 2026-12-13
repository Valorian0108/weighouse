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

// DebtOf returns a position's WUSD debt in micro-WUSD, principal plus fee.
func DebtOf(who address) int64 {
	p := getPosition(who)
	if p == nil {
		return 0
	}
	return p.debt()
}

// PositionOf returns a position's collateral, principal and booked fee.
func PositionOf(who address) (collateralUgnot, principalMicroWUSD, feeMicroWUSD int64) {
	p := getPosition(who)
	if p == nil {
		return 0, 0, 0
	}
	return p.collateralUgnot, p.debtPrincipalMicroWUSD, p.debtFeeMicroWUSD
}

// ReserveWusd returns the reserve's WUSD balance in micro-WUSD.
func ReserveWusd() int64 {
	return reserveWusdMicro
}

// ReserveGnot returns the reserve's GNOT balance in ugnot.
func ReserveGnot() int64 {
	return reserveGnotUgnot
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
