#!/usr/bin/env python3
"""Bank v2 Step 8 independent accounting cross-check (build discipline 0.1).

A full integer model of the v2 bank written from BANK_V2_DESIGN_SPEC.md, not
from the Gno source: custody, the WUSD ledger, the savings pool, the reserve,
liquidation and bad debt. It runs the canonical fixtures that
gfeed/contracts/r/bank/v2/scenario_test.gno asserts, plus seeded multi-user
operation sequences, the invariants that must hold after every operation, and
the bounds cases.

The fixtures are the contract: scenario_test.gno asserts the same numbers this
model prints, and the model re-derives them independently. If either side
changes, both must change together.

Run: python bank_v2_accounting_crosscheck.py   (exit 0 and "OK!" = all passed)
"""

import random
import sys

MICRO = 1_000_000
BPS = 10_000

MIN_RATIO_DIV = 2                 # 200 percent minimum collateral ratio
LIQ_THRESHOLD_BPS = 16_000        # 160 percent
PENALTY_BPS = 1_000               # 10 percent liquidation bonus
CLOSE_BPS = 5_000                 # 50 percent close factor
FEE_BPS = 100                     # 1 percent minting fee
POOL_BPS = 9_000                  # 90 percent of each fee to savings
RESERVE_BPS = 1_000               # 10 percent to the reserve

MIN_AMOUNT = 1 * MICRO
MAX_AMOUNT = 1_000 * MICRO
DEBT_CEILING = 5_000 * MICRO
PER_USER_CAP = 1_000 * MICRO
MIN_COLLATERAL = 1 * MICRO
MAX_COLLATERAL = 1_000_000 * MICRO
MAX_PRICE = 10_000 * MICRO
MAX_POOL_EXCESS = 1_000 * MICRO
MAX_SHARES = 5_000 * MICRO

FAILURES = []


def check(name, got, want):
    ok = got == want
    print(f"[{'PASS' if ok else 'FAIL'}] {name}: got {got}, want {want}")
    if not ok:
        FAILURES.append(name)


def check_true(name, cond):
    print(f"[{'PASS' if cond else 'FAIL'}] {name}")
    if not cond:
        FAILURES.append(name)


def expect_abort(name, fn, needle):
    try:
        fn()
    except BankError as exc:
        ok = needle in str(exc)
        print(f"[{'PASS' if ok else 'FAIL'}] {name}: refused with {exc!s}")
        if not ok:
            FAILURES.append(name)
        return
    print(f"[FAIL] {name}: expected a refusal containing {needle!r}")
    FAILURES.append(name)


class BankError(Exception):
    """An expected user-operation refusal."""


class InvariantError(Exception):
    """A model bug or broken post-state, never an expected user refusal."""


# ---------------------------------------------------------------- math ----

def collateral_value(collateral_ugnot, price):
    """GNOT to micro-USD at the oracle price, floored, split to stay in range."""
    if collateral_ugnot < 0 or collateral_ugnot > MAX_COLLATERAL:
        raise BankError("collateral out of range")
    if 0 < collateral_ugnot < MIN_COLLATERAL:
        raise BankError("collateral must be zero or >= 1 GNOT")
    if price <= 0 or price > MAX_PRICE:
        raise BankError("price out of range")
    return (collateral_ugnot // MICRO * price
            + collateral_ugnot % MICRO * price // MICRO)


def minting_fee(amount):
    if amount < MIN_AMOUNT or amount > MAX_AMOUNT:
        raise BankError("amount out of range")
    return -(-amount * FEE_BPS // BPS)          # ceil


def max_mint(collateral, price, existing_debt):
    limit = collateral_value(collateral, price) // MIN_RATIO_DIV
    if existing_debt >= limit:
        return 0
    room = limit - existing_debt
    user_room = PER_USER_CAP - existing_debt
    room = min(room, user_room)
    if room <= 0:
        return 0
    return room * BPS // (BPS + FEE_BPS)


def is_liquidatable(collateral, price, debt):
    if debt == 0:
        return False
    value = collateral_value(collateral, price)
    scaled = debt * LIQ_THRESHOLD_BPS
    threshold = scaled // BPS
    if value < threshold:
        return True
    return value == threshold and scaled % BPS != 0


def max_repayable(debt):
    return debt * CLOSE_BPS // BPS


def max_repay_for_collateral(collateral, price):
    value = collateral_value(collateral, price)
    repay = value // (BPS + PENALTY_BPS) * BPS + value % (BPS + PENALTY_BPS) * BPS // (BPS + PENALTY_BPS)
    return min(repay, DEBT_CEILING)


def seize_for_repay(repay, price):
    seize_value = repay // BPS * (BPS + PENALTY_BPS) + repay % BPS * (BPS + PENALTY_BPS) // BPS
    return seize_value * MICRO // price


def gnot_for_wusd_ceil(wusd, price):
    return -(-wusd * MICRO // price)


def split_fee(fee, pool, shares):
    if shares == 0:
        return 0, fee
    pool_cut = fee * POOL_BPS // BPS
    room = MAX_POOL_EXCESS - (pool - shares)
    if room < 0:
        room = 0
    pool_cut = min(pool_cut, room)
    return pool_cut, fee - pool_cut


def shares_for_deposit(amount, pool, shares):
    if shares == 0:
        if pool != 0:
            raise BankError("pool has WUSD but no shares")
        return amount
    excess = pool - shares
    got = amount - -(-amount * excess // pool)   # amount - ceil(amount*d/pool)
    if got <= 0:
        raise BankError("deposit mints zero shares")
    new_pool = pool + amount
    new_shares = shares + got
    if new_shares > MAX_SHARES:
        raise BankError("share cap exceeded")
    # The share discount remains in the pool, so deposit rounding itself can
    # cross a cap even when both input values are valid. Refuse before custody.
    if new_pool > DEBT_CEILING + MAX_POOL_EXCESS:
        raise BankError("pool cap exceeded")
    if new_pool - new_shares > MAX_POOL_EXCESS:
        raise BankError("pool excess cap exceeded")
    return got


def amount_for_withdraw(shares, pool, total):
    if total == 0:
        raise BankError("no shares to redeem")
    if shares > total:
        raise BankError("shares exceed total")
    excess = pool - total
    return shares + shares * excess // total


# ---------------------------------------------------------------- bank ----

class Position:
    __slots__ = ("collateral", "principal", "fee")

    def __init__(self):
        self.collateral = 0
        self.principal = 0
        self.fee = 0

    @property
    def debt(self):
        return self.principal + self.fee


class Bank:
    """The whole v2 bank, tracked in micro units with no floats."""

    def __init__(self):
        self.positions = {}
        self.shares = {}
        self.balances = {}          # WUSD held by users
        self.pool_wusd = 0          # savings pool WUSD (custodied at the realm)
        self.reserve_wusd = 0       # protocol WUSD (custodied at the realm)
        self.reserve_gnot = 0       # GNOT kept from repayments and dust
        self.total_collateral = 0   # GNOT locked in positions
        self.total_debt = 0
        self.total_shares = 0
        self.bad_debt = 0
        self.gnot_held = 0          # the realm's whole ugnot balance

    # -- ledger -----------------------------------------------------------

    def supply(self):
        return sum(self.balances.values()) + self.pool_wusd + self.reserve_wusd

    def balance_of(self, who):
        return self.balances.get(who, 0)

    def _mint_wusd(self, to, amount):
        if amount <= 0:
            return
        self.balances[to] = self.balances.get(to, 0) + amount

    def _burn_wusd(self, who, amount):
        if amount <= 0:
            return
        have = self.balances.get(who, 0)
        if have < amount:
            raise BankError(f"{who} holds {have} WUSD, cannot burn {amount}")
        self.balances[who] = have - amount
        if self.balances[who] == 0:
            del self.balances[who]

    def _into_pool(self, who, amount):
        """A saver's WUSD leaves circulation into the pool bucket."""
        self._burn_wusd(who, amount)

    def _out_of_pool(self, who, amount):
        """The pool pays a saver: the WUSD re-enters circulation."""
        self._mint_wusd(who, amount)

    def _take_gnot(self, who, amount):
        self.gnot_held += amount

    def _send_gnot(self, who, amount):
        if amount <= 0:
            return
        if self.gnot_held < amount:
            raise BankError("the realm does not hold that much GNOT")
        self.gnot_held -= amount

    # -- position helpers -------------------------------------------------

    def position(self, who):
        return self.positions.get(who)

    def _store(self, who, p):
        if p.collateral == 0 and p.debt == 0:
            self.positions.pop(who, None)
            return
        self.positions[who] = p

    def _reduce_debt(self, p, amount):
        if amount >= p.debt:
            p.principal = 0
            p.fee = 0
            return
        if amount <= p.fee:
            p.fee -= amount
            return
        rest = amount - p.fee
        p.fee = 0
        p.principal -= rest

    # -- entry points -----------------------------------------------------

    def mint(self, who, sent_gnot, amount, price):
        if amount < MIN_AMOUNT or amount > MAX_AMOUNT:
            raise BankError("amount must be >= 1 WUSD and <= 1,000 WUSD")
        if sent_gnot <= 0 or sent_gnot % 1 != 0:
            raise BankError("send ugnot")
        p = self.positions.get(who) or Position()
        new_collateral = p.collateral + sent_gnot
        if new_collateral > MAX_COLLATERAL:
            raise BankError("collateral out of range")
        if new_collateral > 0 and new_collateral < MIN_COLLATERAL:
            raise BankError("collateral must be zero or >= 1 GNOT")
        fee = minting_fee(amount)
        added_debt = amount + fee
        new_debt = p.debt + added_debt
        if new_debt > PER_USER_CAP:
            raise BankError("per-position cap")
        # The existing position debt is already in total_debt. Count only the
        # new principal plus fee against the system-wide ceiling.
        if self.total_debt + added_debt > DEBT_CEILING:
            raise BankError("system debt ceiling reached")
        if amount > max_mint(new_collateral, price, p.debt):
            raise BankError("mint refused - the position would fall below 200 percent")

        self._take_gnot(who, sent_gnot)
        p.collateral = new_collateral
        p.principal += amount
        p.fee += fee
        self._store(who, p)

        pool_cut, reserve_cut = split_fee(fee, self.pool_wusd, self.total_shares)
        self._mint_wusd(who, amount)
        self.pool_wusd += pool_cut
        self.reserve_wusd += reserve_cut
        self.total_collateral += sent_gnot
        self.total_debt += added_debt
        self.invariants("mint")

    def repay(self, who, amount, price=None):
        if amount <= 0:
            raise BankError("Repay amount must be positive")
        p = self.positions.get(who)
        if p is None or p.debt == 0:
            raise BankError("nothing to repay")
        repaid = min(amount, p.debt)
        self._burn_wusd(who, repaid)
        self._reduce_debt(p, repaid)
        self.total_debt -= repaid
        self._store(who, p)
        self.invariants("repay")
        return repaid

    def add_collateral(self, who, sent_gnot):
        if sent_gnot <= 0:
            raise BankError("send ugnot")
        p = self.positions.get(who) or Position()
        new_collateral = p.collateral + sent_gnot
        if new_collateral > MAX_COLLATERAL:
            raise BankError("collateral out of range")
        if 0 < new_collateral < MIN_COLLATERAL:
            raise BankError("collateral must be zero or >= 1 GNOT")
        self._take_gnot(who, sent_gnot)
        p.collateral = new_collateral
        self._store(who, p)
        self.total_collateral += sent_gnot
        self.invariants("add collateral")

    def remove_collateral(self, who, amount, price):
        if amount <= 0:
            raise BankError("RemoveCollateral amount must be positive")
        p = self.positions.get(who)
        if p is None or p.collateral == 0:
            raise BankError("no collateral to remove")
        if amount > p.collateral:
            raise BankError("cannot remove more collateral than the position holds")
        remaining = p.collateral - amount
        if remaining > MAX_COLLATERAL:
            raise BankError("collateral out of range")
        if remaining > 0 and remaining < MIN_COLLATERAL:
            raise BankError("collateral must be zero or >= 1 GNOT")
        if p.debt > 0:
            limit = collateral_value(remaining, price) // MIN_RATIO_DIV
            if p.debt > limit:
                raise BankError("removal refused - the position would fall below 200 percent")
        p.collateral = remaining
        self._store(who, p)
        self.total_collateral -= amount
        self._send_gnot(who, amount)
        self.invariants("remove collateral")

    def repay_with_gnot(self, who, sent_gnot, price):
        if sent_gnot <= 0:
            raise BankError("send ugnot")
        p = self.positions.get(who)
        if p is None or p.debt == 0:
            raise BankError("nothing to repay")
        debt = p.debt
        value = collateral_value(sent_gnot, price)
        repaid = value
        refund = 0
        if value >= debt:
            repaid = debt
            need = gnot_for_wusd_ceil(debt, price)
            if need < sent_gnot:
                refund = sent_gnot - need
        if repaid <= 0:
            raise BankError("the attached GNOT is worth less than 1 micro-WUSD")
        if repaid > self.reserve_wusd:
            raise BankError("the reserve does not hold enough WUSD - repay with WUSD instead")
        self._take_gnot(who, sent_gnot)
        self.reserve_wusd -= repaid
        self._reduce_debt(p, repaid)
        self.total_debt -= repaid
        self.reserve_gnot += sent_gnot - refund
        self._store(who, p)
        if refund > 0:
            self._send_gnot(who, refund)
        self.invariants("repay with GNOT")
        return repaid, refund

    def deposit(self, who, amount):
        if amount < MIN_AMOUNT or amount > MAX_AMOUNT:
            raise BankError("amount must be >= 1 WUSD and <= 1,000 WUSD")
        if self.total_shares == 0 and self.pool_wusd > 0:
            self.reserve_wusd += self.pool_wusd
            self.pool_wusd = 0
        got = shares_for_deposit(amount, self.pool_wusd, self.total_shares)
        if self.balance_of(who) < amount:
            raise BankError("not enough WUSD to deposit")
        self._into_pool(who, amount)
        self.pool_wusd += amount
        self.total_shares += got
        self.shares[who] = self.shares.get(who, 0) + got
        self.invariants("deposit")
        return got

    def withdraw(self, who, shares):
        if shares <= 0:
            raise BankError("WithdrawWUSD shares must be positive")
        held = self.shares.get(who, 0)
        if shares > held:
            raise BankError("cannot withdraw more shares than the address holds")
        amount = amount_for_withdraw(shares, self.pool_wusd, self.total_shares)
        if amount > self.pool_wusd:
            raise BankError("withdrawal exceeds the pool balance")
        self.pool_wusd -= amount
        self.total_shares -= shares
        self.shares[who] = held - shares
        if self.shares[who] == 0:
            del self.shares[who]
        self._out_of_pool(who, amount)
        self.invariants("withdraw")
        return amount

    def liquidate(self, liquidator, borrower, repay, price):
        if repay <= 0:
            raise BankError("Liquidate amount must be positive")
        p = self.positions.get(borrower)
        if p is None or p.debt == 0:
            raise BankError("that address has no open debt")
        debt = p.debt
        if not is_liquidatable(p.collateral, price, debt):
            raise BankError("position is healthy - liquidation refused")
        cap = min(max_repayable(debt), max_repay_for_collateral(p.collateral, price))
        if repay > cap:
            raise BankError("liquidation cap")
        seize = seize_for_repay(repay, price)
        if seize <= 0:
            raise BankError("repayment too small to seize any collateral")
        seize = min(seize, p.collateral)

        if self.balance_of(liquidator) < repay:
            raise BankError("the liquidator does not hold that much WUSD")
        self._burn_wusd(liquidator, repay)
        self._reduce_debt(p, repay)
        remaining = p.collateral - seize
        dust = 0
        if 0 < remaining < MIN_COLLATERAL:
            dust = remaining
            remaining = 0
        p.collateral = remaining
        self.total_debt -= repay
        self.total_collateral -= seize + dust
        self.reserve_gnot += dust
        self._send_gnot(liquidator, seize)

        written_off = 0
        absorbed = 0
        if p.collateral == 0 and p.debt > 0:
            written_off = p.debt
            self.total_debt -= written_off
            self.bad_debt += written_off
            p.principal = 0
            p.fee = 0
            if self.reserve_wusd > 0:
                absorbed = min(self.reserve_wusd, self.bad_debt)
                self.reserve_wusd -= absorbed
                self.bad_debt -= absorbed
        self._store(borrower, p)
        self.invariants("liquidate")
        return seize, dust, written_off, absorbed

    # -- invariants -------------------------------------------------------

    def snapshot(self):
        """A value-only state image used to prove that refusals change nothing."""
        return (
            {who: (p.collateral, p.principal, p.fee)
             for who, p in self.positions.items()},
            dict(self.shares),
            dict(self.balances),
            self.pool_wusd,
            self.reserve_wusd,
            self.reserve_gnot,
            self.total_collateral,
            self.total_debt,
            self.total_shares,
            self.bad_debt,
            self.gnot_held,
        )

    def invariants(self, where):
        supply = self.supply()
        if supply != self.total_debt + self.bad_debt:
            raise InvariantError(f"{where}: supply {supply} != debt {self.total_debt} + bad {self.bad_debt}")
        if self.total_debt < 0 or self.total_debt > DEBT_CEILING:
            raise InvariantError(f"{where}: total debt out of range: {self.total_debt}")
        if self.bad_debt < 0 or self.reserve_wusd < 0 or self.reserve_gnot < 0:
            raise InvariantError(f"{where}: a reserve or bad-debt balance is negative")
        if self.pool_wusd < 0 or self.pool_wusd > DEBT_CEILING + MAX_POOL_EXCESS:
            raise InvariantError(f"{where}: pool balance out of range")
        if self.total_shares < 0 or self.total_shares > MAX_SHARES:
            raise InvariantError(f"{where}: share total out of range")
        if self.pool_wusd < self.total_shares:
            raise InvariantError(f"{where}: pool {self.pool_wusd} below shares {self.total_shares}")
        if self.pool_wusd - self.total_shares > MAX_POOL_EXCESS:
            raise InvariantError(f"{where}: pool excess above the cap")
        position_collateral = sum(p.collateral for p in self.positions.values())
        if position_collateral != self.total_collateral:
            raise InvariantError(f"{where}: position collateral {position_collateral} != total {self.total_collateral}")
        position_debt = sum(p.debt for p in self.positions.values())
        if position_debt != self.total_debt:
            raise InvariantError(f"{where}: position debt {position_debt} != total {self.total_debt}")
        if self.gnot_held != self.total_collateral + self.reserve_gnot:
            raise InvariantError(f"{where}: GNOT held {self.gnot_held} != collateral {self.total_collateral} + reserve {self.reserve_gnot}")
        for who, p in self.positions.items():
            if p.debt == 0 and p.collateral == 0:
                raise InvariantError(f"{where}: an empty position is still stored for {who}")
            if p.debt > 0 and p.collateral == 0:
                raise InvariantError(f"{where}: unbacked debt is still stored for {who}")
            if p.debt < 0 or p.debt > PER_USER_CAP or p.principal < 0 or p.fee < 0:
                raise InvariantError(f"{where}: position debt out of range for {who}")
            if p.collateral < 0 or p.collateral > MAX_COLLATERAL:
                raise InvariantError(f"{where}: position collateral out of range for {who}")
            if 0 < p.collateral < MIN_COLLATERAL:
                raise InvariantError(f"{where}: collateral dust stored for {who}")
        if any(balance < 0 for balance in self.balances.values()):
            raise InvariantError(f"{where}: a user WUSD balance is negative")
        if any(shares <= 0 for shares in self.shares.values()):
            raise InvariantError(f"{where}: an empty or negative saver row is stored")
        if sum(self.shares.values()) != self.total_shares:
            raise InvariantError(f"{where}: saver shares do not add up")


# ------------------------------------------------------------ fixtures ----

PRICE = 45_000        # $0.045 per GNOT


def fixture_a():
    """Fixture A: the full lifecycle at a steady price.

    bob mints, carol mints, both save, dave mints (the first fee split),
    bob repays, carol adds collateral, bob saves and withdraws again, and
    bob repays in GNOT with a refund. Every number the Gno scenario test
    asserts comes from here.
    """
    print("\n=== fixture A: full lifecycle at $0.045 ===")
    b = Bank()

    b.mint("bob", 1_000 * MICRO, 10 * MICRO, PRICE)
    check("A1 bob debt", b.position("bob").debt, 10_100_000)
    check("A1 reserve WUSD (no shares yet)", b.reserve_wusd, 100_000)
    check("A1 supply", b.supply(), 10_100_000)

    b.mint("carol", 5_000 * MICRO, 50 * MICRO, PRICE)
    check("A2 carol debt", b.position("carol").debt, 50_500_000)
    check("A2 reserve WUSD", b.reserve_wusd, 600_000)
    check("A2 supply", b.supply(), 60_600_000)

    got = b.deposit("bob", 5 * MICRO)
    check("A3 bob shares", got, 5_000_000)
    check("A3 pool", b.pool_wusd, 5_000_000)
    check("A3 bob WUSD left", b.balance_of("bob"), 5_000_000)

    got = b.deposit("carol", 20 * MICRO)
    check("A4 carol shares", got, 20_000_000)
    check("A4 pool", b.pool_wusd, 25_000_000)
    check("A4 total shares", b.total_shares, 25_000_000)
    check("A4 supply unchanged", b.supply(), 60_600_000)

    b.mint("dave", 2_000 * MICRO, 20 * MICRO, PRICE)
    check("A5 dave debt", b.position("dave").debt, 20_200_000)
    check("A5 fee split to the pool", b.pool_wusd, 25_180_000)
    check("A5 fee split to the reserve", b.reserve_wusd, 620_000)
    check("A5 shares unchanged", b.total_shares, 25_000_000)
    check("A5 bob savings value rose", b.withdraw_preview("bob"), 5_036_000)
    check("A5 supply", b.supply(), 80_800_000)

    b.repay("bob", 1 * MICRO)
    check("A6 bob debt", b.position("bob").debt, 9_100_000)
    check("A6 total debt", b.total_debt, 79_800_000)
    check("A6 supply", b.supply(), 79_800_000)

    b.add_collateral("carol", 1_000 * MICRO)
    check("A7 carol collateral", b.position("carol").collateral, 6_000 * MICRO)
    check("A7 total collateral", b.total_collateral, 9_000 * MICRO)

    b.remove_collateral("carol", 500 * MICRO, PRICE)
    check("A8 carol collateral", b.position("carol").collateral, 5_500 * MICRO)
    check("A8 total collateral", b.total_collateral, 8_500 * MICRO)

    # A second deposit while the pool holds fee excess: shares round down.
    second = b.deposit("bob", 1 * MICRO)
    check("A9 bob second deposit shares", second, 992_851)
    check("A9 pool", b.pool_wusd, 26_180_000)
    check("A9 total shares", b.total_shares, 25_992_851)
    check("A9 bob WUSD left", b.balance_of("bob"), 3_000_000)

    # Withdrawing the same shares pays one micro less: rounding favors the pool.
    paid = b.withdraw("bob", second)
    check("A10 withdrawal pays one micro less", paid, 999_999)
    check("A10 pool keeps the micro", b.pool_wusd, 25_180_001)
    check("A10 bob shares back to the first deposit", b.shares["bob"], 5_000_000)
    check("A10 total shares", b.total_shares, 25_000_000)

    b.remove_collateral("bob", 400 * MICRO, PRICE)
    check("A11 bob collateral", b.position("bob").collateral, 600 * MICRO)
    check("A11 total collateral", b.total_collateral, 8_100 * MICRO)

    check("A12 supply equals debt", b.supply(), b.total_debt)
    check("A12 final debt", b.total_debt, 79_800_000)
    check("A12 final reserve WUSD", b.reserve_wusd, 620_000)
    check("A12 GNOT held by the realm", b.gnot_held, 8_100 * MICRO)
    return b


def fixture_a2():
    """Fixture A2: repay in GNOT, partial then full with a refund.

    The reserve must hold the WUSD being burned, so two large minters fund it
    first. This is the same fixture the Gno borrowing test asserts.
    """
    print("\n=== fixture A2: repay in GNOT, partial and full with refund ===")
    b = Bank()
    b.mint("bob", 1_000 * MICRO, 10 * MICRO, PRICE)
    b.mint("carol", 50_000 * MICRO, 500 * MICRO, PRICE)
    b.mint("dave", 50_000 * MICRO, 500 * MICRO, PRICE)
    check("A2.1 reserve funded by three fees", b.reserve_wusd, 10_100_000)
    check("A2.1 bob debt", b.position("bob").debt, 10_100_000)

    # 111.111112 GNOT at $0.045 floors to exactly 5 WUSD of value.
    repaid, refund = b.repay_with_gnot("bob", 111_111_112, PRICE)
    check("A2.2 partial repay", repaid, 5_000_000)
    check("A2.2 no refund", refund, 0)
    check("A2.2 bob debt", b.position("bob").debt, 5_100_000)
    check("A2.2 reserve WUSD", b.reserve_wusd, 5_100_000)
    check("A2.2 reserve GNOT", b.reserve_gnot, 111_111_112)

    # 150 GNOT is worth 6.75 WUSD against 5.1 of debt: capped, excess refunded.
    repaid, refund = b.repay_with_gnot("bob", 150 * MICRO, PRICE)
    check("A2.3 repay capped at the debt", repaid, 5_100_000)
    check("A2.3 refund", refund, 36_666_666)
    check("A2.3 bob debt zero", b.position("bob").debt, 0)
    check("A2.3 reserve WUSD empty", b.reserve_wusd, 0)
    check("A2.3 reserve GNOT", b.reserve_gnot, 224_444_446)
    check("A2.3 bob collateral untouched", b.position("bob").collateral, 1_000 * MICRO)
    check("A2.3 supply equals debt", b.supply(), b.total_debt)
    check("A2.3 realm GNOT", b.gnot_held, 101_000 * MICRO + 224_444_446)

    # With no reserve WUSD left, a further GNOT repay is refused loudly.
    expect_abort("A2.4 GNOT repay needs reserve WUSD",
                 lambda: b.repay_with_gnot("carol", 1 * MICRO, PRICE),
                 "reserve does not hold enough")
    return b


def fixture_b():
    """Fixture B: 20, 30 and 50 percent GNOT drops on one position."""
    print("\n=== fixture B: 20, 30 and 50 percent drops ===")
    b = Bank()
    b.mint("bob", 1_000 * MICRO, 20 * MICRO, PRICE)
    debt = b.position("bob").debt
    check("B1 debt", debt, 20_200_000)

    for pct, price in ((20, 36_000), (30, 31_500), (50, 22_500)):
        value = collateral_value(1_000 * MICRO, price)
        ratio = value * MICRO // debt
        liquidatable = is_liquidatable(1_000 * MICRO, price, debt)
        print(f"  -{pct} percent: price {price}, value {value}, ratio {ratio / MICRO:.4f}, liquidatable {liquidatable}")
        if pct == 20:
            check("B2 ratio at -20 percent", ratio, 1_782_178)
            check_true("B2 healthy at -20 percent", not liquidatable)
        if pct == 30:
            check("B3 ratio at -30 percent", ratio, 1_559_405)
            check_true("B3 liquidatable at -30 percent", liquidatable)
        if pct == 50:
            check("B4 ratio at -50 percent", ratio, 1_113_861)
            check_true("B4 liquidatable at -50 percent", liquidatable)

    # Exactly 160 percent is healthy: the threshold is strict.
    exact = debt * LIQ_THRESHOLD_BPS // BPS          # the value that is exactly 1.6x
    price = exact * MICRO // (1_000 * MICRO)
    check_true("B5 exactly 160 percent is healthy",
               not is_liquidatable(1_000 * MICRO, price, debt))
    check_true("B6 one micro-USD of price below is liquidatable",
               is_liquidatable(1_000 * MICRO, price - 1, debt))
    check_true("B7 one micro-WUSD more debt is liquidatable",
               is_liquidatable(1_000 * MICRO, price, debt + 1))
    check_true("B8 one micro-WUSD less debt stays healthy",
               not is_liquidatable(1_000 * MICRO, price, debt - 1))
    return b


def fixture_c():
    """Fixture C: a crash, a 50 percent liquidation, then a write-off."""
    print("\n=== fixture C: crash, liquidation, bad debt ===")
    b = Bank()
    b.mint("dave", 1_000 * MICRO, 10 * MICRO, PRICE)
    b.mint("carol", 250_000 * MICRO, 100 * MICRO, PRICE)
    check("C1 reserve from both fees", b.reserve_wusd, 1_100_000)
    check("C1 carol debt", b.position("carol").debt, 101_000_000)

    crashed = 1_000                     # $0.001 per GNOT
    check_true("C2 dave is liquidatable", is_liquidatable(1_000 * MICRO, crashed, 10_100_000))
    check_true("C2 carol is still healthy", not is_liquidatable(250_000 * MICRO, crashed, 101_000_000))

    cap = min(max_repayable(10_100_000), max_repay_for_collateral(1_000 * MICRO, crashed))
    check("C3 collateral cap binds below the close factor", cap, 909_090)

    seize, dust, written, absorbed = b.liquidate("carol", "dave", cap, crashed)
    check("C4 seized GNOT", seize, 999_999_000)
    check("C4 dust to the reserve", dust, 1_000)
    check("C4 written off", written, 9_190_910)
    check("C4 absorbed by the reserve", absorbed, 1_100_000)
    check("C4 uncovered bad debt", b.bad_debt, 8_090_910)
    check("C4 dave position gone", b.position("dave"), None)
    check("C4 supply equals debt plus bad debt", b.supply(), b.total_debt + b.bad_debt)
    check("C4 remaining debt is carol's", b.total_debt, 101_000_000)
    check("C4 reserve GNOT is the dust", b.reserve_gnot, 1_000)
    check("C4 realm GNOT", b.gnot_held, 250_000 * MICRO + 1_000)

    # A later mint fee rebuilds the reserve but does not erase bad debt.
    b.mint("erin", 1_000_000 * MICRO, 100 * MICRO, PRICE)
    check("C5 new fee lands in the reserve", b.reserve_wusd, 1_000_000)
    check("C5 bad debt is still disclosed", b.bad_debt, 8_090_910)
    return b


def fixture_d():
    """Fixture D: a bank run on savings after fees accrued."""
    print("\n=== fixture D: bank run on savings ===")
    b = Bank()
    # Fund every saver before any shares exist, so these three fees all go to
    # the reserve and cannot change the share price being tested below.
    for who in ("bob", "carol", "dave"):
        b.mint(who, 10_000 * MICRO, 100 * MICRO, PRICE)
    b.deposit("bob", 50 * MICRO)
    b.deposit("carol", 30 * MICRO)
    b.deposit("dave", 20 * MICRO)
    check("D1 pool", b.pool_wusd, 100 * MICRO)
    check("D1 shares", b.total_shares, 100 * MICRO)

    # Three more mints push fees into the pool: 1 WUSD each, 90 percent.
    for i, who in enumerate(("erin", "alice", "bob")):
        b.mint(who, 10_000 * MICRO, 100 * MICRO, PRICE)
    check("D2 pool after three fee splits", b.pool_wusd, 102_700_000)
    check("D2 shares unchanged", b.total_shares, 100_000_000)

    payouts = {}
    for who in ("dave", "carol", "bob"):
        payouts[who] = b.withdraw(who, b.shares[who])
        print(f"  {who} withdrew {payouts[who]} micro-WUSD")
    check("D3 dave payout", payouts["dave"], 20_540_000)
    check("D3 carol payout", payouts["carol"], 30_810_000)
    check("D3 bob payout", payouts["bob"], 51_350_000)
    check("D4 pool drained to zero", b.pool_wusd, 0)
    check("D4 shares drained to zero", b.total_shares, 0)
    check("D5 savers together gained exactly the fees", sum(payouts.values()) - 100 * MICRO, 2_700_000)
    check("D5 supply still equals debt", b.supply(), b.total_debt)
    return b


def fixture_e():
    """Fixture E: bounds and refusals, no state change."""
    print("\n=== fixture E: bounds and refusals ===")
    b = Bank()
    expect_abort("E1 mint below the minimum", lambda: b.mint("bob", 100 * MICRO, MIN_AMOUNT - 1, PRICE),
                 "amount must be")
    expect_abort("E2 mint above the per-user cap", lambda: b.mint("bob", 1_000_000 * MICRO, MAX_AMOUNT + 1, PRICE),
                 "amount must be")
    expect_abort("E3 mint past the 200 percent limit", lambda: b.mint("bob", 100 * MICRO, 5 * MICRO, PRICE),
                 "below 200 percent")
    expect_abort("E4 mint with a price above the ceiling",
                 lambda: b.mint("bob", 1_000_000 * MICRO, 10 * MICRO, MAX_PRICE + 1),
                 "price out of range")
    check("E5 nothing was booked", b.total_debt, 0)
    check("E5 supply is zero", b.supply(), 0)

    b.mint("bob", 1_000 * MICRO, 10 * MICRO, PRICE)
    expect_abort("E6 remove below the 1 GNOT minimum",
                 lambda: b.remove_collateral("bob", 1_000 * MICRO - 1, PRICE),
                 "collateral must be zero or >= 1 GNOT")
    expect_abort("E7 remove more than the position holds",
                 lambda: b.remove_collateral("bob", 1_000 * MICRO + 1, PRICE),
                 "cannot remove more collateral")
    expect_abort("E8 repay with no WUSD held",
                 lambda: b.repay("carol", 1 * MICRO),
                 "nothing to repay")
    expect_abort("E9 overdraw the savings pool",
                 lambda: b.withdraw("bob", 1),
                 "cannot withdraw more shares")

    # The system ceiling: five 990 WUSD positions leave 500 WUSD of room.
    b2 = Bank()
    for who in ("u1", "u2", "u3", "u4", "u5"):
        b2.mint(who, 50_000 * MICRO, 990 * MICRO, PRICE)
    check("E10 debt at the ceiling", b2.total_debt, 4_999_500_000)
    expect_abort("E11 the sixth position is refused",
                 lambda: b2.mint("u6", 50_000 * MICRO, 2 * MICRO, PRICE),
                 "system debt ceiling")
    check("E11 supply equals debt", b2.supply(), b2.total_debt)

    # A repeat mint must count only its own principal plus fee, not existing
    # position debt a second time. This is the Step 8 ceiling regression.
    b3 = Bank()
    for who in ("u1", "u2", "u3", "u4"):
        b3.mint(who, 50_000 * MICRO, 990 * MICRO, PRICE)
    b3.mint("u5", 50_000 * MICRO, 900 * MICRO, PRICE)
    b3.mint("u5", 100 * MICRO, 90 * MICRO, PRICE)
    check("E12 repeat minter debt", b3.position("u5").debt, 999_900_000)
    check("E12 repeat mint system debt", b3.total_debt, 4_999_500_000)
    check("E12 repeat mint supply", b3.supply(), b3.total_debt)

    expect_abort("E13 a new sub-1-GNOT collateral position is refused",
                 lambda: b.add_collateral("carol", 1),
                 "collateral must be zero or >= 1 GNOT")
    expect_abort("E14 a sub-1-GNOT debt repayment is refused",
                 lambda: b.repay_with_gnot("bob", 1, PRICE),
                 "collateral must be zero or >= 1 GNOT")
    expect_abort("E15 deposit rounding cannot cross the pool excess cap",
                 lambda: shares_for_deposit(MIN_AMOUNT, 2_000_000_000, 1_000_000_000),
                 "pool excess cap exceeded")
    got = shares_for_deposit(MIN_AMOUNT, 2_000_000_000, 1_000_499_751)
    check("E16 deposit landing exactly on the excess cap", got, 500_249)
    check("E16 exact cap post-state",
          2_001_000_000 - (1_000_499_751 + got), MAX_POOL_EXCESS)
    return b


def fixture_f():
    """Fixture F: int64 bounds on every product the bank computes."""
    print("\n=== fixture F: int64 bounds ===")
    limit = 2**63 - 1
    worst = [
        ("collateral value at the caps", collateral_value(MAX_COLLATERAL, MAX_PRICE)),
        ("seize at the debt ceiling", seize_for_repay(DEBT_CEILING, 1)),
        ("gnot for wusd at the ceiling", gnot_for_wusd_ceil(DEBT_CEILING, 1)),
        ("withdraw at the share cap", amount_for_withdraw(MAX_SHARES, MAX_SHARES + MAX_POOL_EXCESS, MAX_SHARES)),
        ("deposit near the share cap", shares_for_deposit(
            MAX_AMOUNT, MAX_SHARES - MAX_AMOUNT + 800 * MICRO,
            MAX_SHARES - MAX_AMOUNT)),
        ("max mint at the caps", max_mint(MAX_COLLATERAL, MAX_PRICE, 0)),
        ("max repay for collateral", max_repay_for_collateral(MAX_COLLATERAL, MAX_PRICE)),
    ]
    for name, value in worst:
        check_true(f"F {name} fits int64 ({value})", -limit <= value <= limit)
    # Every one of those is reachable only through validated inputs.
    expect_abort("F1 a price above the ceiling is refused",
                 lambda: collateral_value(1_000 * MICRO, MAX_PRICE + 1), "price out of range")
    expect_abort("F2 collateral above the cap is refused",
                 lambda: collateral_value(MAX_COLLATERAL + 1, PRICE), "collateral out of range")


def fixture_h():
    """Fixture H: a deep liquidation can reduce the remaining ratio.

    At 80 percent collateral, the 50 percent close factor removes half the
    debt but 55 percent of the collateral because of the 10 percent bonus.
    The remaining ratio falls to 50 percent. Accounting still conserves every
    unit and no debt is written off while collateral remains. This discloses
    the boundary of the design spec's broader ratio-improvement property.
    """
    print("\n=== fixture H: disclosed deep-liquidation ratio boundary ===")
    b = Bank()
    b.mint("dave", 80_000 * MICRO, 100 * MICRO, PRICE)
    b.mint("carol", 50_000 * MICRO, 60 * MICRO, PRICE)
    price = 1_010
    before_value = collateral_value(b.position("dave").collateral, price)
    before_debt = b.position("dave").debt
    check("H2 collateral value", before_value, 80_800_000)
    check("H2 debt", before_debt, 101_000_000)
    check("H2 ratio before", before_value * MICRO // before_debt, 800_000)

    seize, dust, written_off, absorbed = b.liquidate(
        "carol", "dave", 50_500_000, price)
    after_value = collateral_value(b.position("dave").collateral, price)
    after_debt = b.position("dave").debt
    check("H3 seized GNOT", seize, 55_000 * MICRO)
    check("H3 collateral remaining", b.position("dave").collateral, 25_000 * MICRO)
    check("H3 debt remaining", after_debt, 50_500_000)
    check("H3 ratio after", after_value * MICRO // after_debt, 500_000)
    check("H3 no dust", dust, 0)
    check("H3 no write-off with collateral left", written_off, 0)
    check("H3 no reserve absorption", absorbed, 0)
    check("H3 bad debt remains zero", b.bad_debt, 0)
    check_true("H3 the ratio decrease is reproduced",
               after_value * before_debt < before_value * after_debt)
    b.invariants("H3 final")


def fixture_g():
    """Fixture G: seeded multi-user accounting properties.

    Every accepted operation runs the full invariant suite inside Bank. Every
    model refusal must leave a value-only snapshot byte-for-byte equivalent.
    The seeds and prices are fixed, so a failure is exactly reproducible.
    """
    print("\n=== fixture G: 25,000 seeded accounting operations ===")
    users = ("alice", "bob", "carol", "dave", "erin", "u1", "u2", "u3")
    prices = (1_000, 5_000, 15_000, 22_500, 31_500, 36_000, 45_000, 60_000, 90_000)
    kinds = ("mint", "repay", "add", "remove", "repay_gnot", "deposit", "withdraw", "liquidate")
    totals = {kind: [0, 0] for kind in kinds}  # accepted, refused
    coverage = {"bad_debt": False, "refund": False, "dust": False, "pool_excess": False}

    for seed in (2, 17, 101, 1009, 45_000):
        rng = random.Random(seed)
        b = Bank()
        price = PRICE
        local = {kind: [0, 0] for kind in kinds}

        for step in range(5_000):
            if rng.random() < 0.08:
                price = rng.choice(prices)
                b.invariants(f"G seed {seed} step {step} price change")

            kind = rng.choice(kinds)
            before = b.snapshot()
            try:
                if kind == "mint":
                    who = rng.choice(users)
                    sent = rng.choice((100, 1_000, 10_000, 50_000)) * MICRO
                    amount = rng.randint(MIN_AMOUNT, 100 * MICRO)
                    b.mint(who, sent, amount, price)

                elif kind == "repay":
                    candidates = [who for who in users
                                  if b.position(who) is not None
                                  and b.position(who).debt > 0
                                  and b.balance_of(who) > 0]
                    if not candidates:
                        continue
                    who = rng.choice(candidates)
                    amount = rng.randint(1, b.balance_of(who) + MICRO)
                    b.repay(who, amount, price)

                elif kind == "add":
                    who = rng.choice(users)
                    p = b.position(who)
                    current = p.collateral if p is not None else 0
                    room = MAX_COLLATERAL - current
                    if room < MIN_COLLATERAL:
                        continue
                    sent = rng.randint(MIN_COLLATERAL, min(10_000 * MICRO, room))
                    b.add_collateral(who, sent)

                elif kind == "remove":
                    candidates = [who for who in users
                                  if b.position(who) is not None
                                  and b.position(who).collateral > 0]
                    if not candidates:
                        continue
                    who = rng.choice(candidates)
                    amount = rng.randint(1, b.position(who).collateral)
                    b.remove_collateral(who, amount, price)

                elif kind == "repay_gnot":
                    candidates = [who for who in users
                                  if b.position(who) is not None
                                  and b.position(who).debt > 0]
                    if not candidates:
                        continue
                    who = rng.choice(candidates)
                    sent = rng.randint(MIN_COLLATERAL, 1_000 * MICRO)
                    _, refund = b.repay_with_gnot(who, sent, price)
                    coverage["refund"] = coverage["refund"] or refund > 0

                elif kind == "deposit":
                    candidates = [who for who in users if b.balance_of(who) >= MIN_AMOUNT]
                    if not candidates:
                        continue
                    who = rng.choice(candidates)
                    amount = rng.randint(MIN_AMOUNT, min(b.balance_of(who), MAX_AMOUNT))
                    b.deposit(who, amount)

                elif kind == "withdraw":
                    candidates = [who for who in users if b.shares.get(who, 0) > 0]
                    if not candidates:
                        continue
                    who = rng.choice(candidates)
                    shares = rng.randint(1, b.shares[who])
                    b.withdraw(who, shares)

                else:
                    candidates = [who for who in users
                                  if b.position(who) is not None
                                  and b.position(who).debt > 0
                                  and is_liquidatable(b.position(who).collateral, price,
                                                      b.position(who).debt)]
                    liquidators = [who for who in users if b.balance_of(who) > 0]
                    if not candidates or not liquidators:
                        continue
                    borrower = rng.choice(candidates)
                    liquidator = rng.choice(liquidators)
                    p = b.position(borrower)
                    cap = min(max_repayable(p.debt),
                              max_repay_for_collateral(p.collateral, price),
                              b.balance_of(liquidator))
                    if cap <= 0:
                        continue
                    repay = rng.randint(1, cap)
                    _, dust, _, _ = b.liquidate(liquidator, borrower, repay, price)
                    coverage["dust"] = coverage["dust"] or dust > 0

            except InvariantError as exc:
                check_true(f"G seed {seed} step {step} {kind} post-state: {exc}", False)
                return
            except BankError as exc:
                if b.snapshot() != before:
                    check_true(f"G seed {seed} step {step} {kind} refusal is atomic ({exc})", False)
                    return
                local[kind][1] += 1
                totals[kind][1] += 1
            else:
                local[kind][0] += 1
                totals[kind][0] += 1
                coverage["bad_debt"] = coverage["bad_debt"] or b.bad_debt > 0
                coverage["pool_excess"] = coverage["pool_excess"] or b.pool_wusd > b.total_shares

        b.invariants(f"G seed {seed} final")
        accepted = sum(pair[0] for pair in local.values())
        refused = sum(pair[1] for pair in local.values())
        print(f"  seed {seed}: {accepted} accepted, {refused} refused, "
              f"debt {b.total_debt}, bad debt {b.bad_debt}, pool {b.pool_wusd}")

    for kind in kinds:
        check_true(f"G {kind}: accepted {totals[kind][0]}, refused {totals[kind][1]}",
                   totals[kind][0] > 0)
    for name, seen in coverage.items():
        check_true(f"G coverage: {name}", seen)


# The preview helper fixture A uses: what a saver's shares are worth now.
def _preview(self, who):
    held = self.shares.get(who, 0)
    if held == 0 or self.total_shares == 0:
        return 0
    return amount_for_withdraw(held, self.pool_wusd, self.total_shares)


Bank.withdraw_preview = _preview


def main():
    print("=== bank v2 accounting cross-check ===")
    for fixture in (fixture_a, fixture_a2, fixture_b, fixture_c, fixture_d, fixture_e, fixture_f, fixture_h, fixture_g):
        fixture()
    print()
    if FAILURES:
        print(f"{len(FAILURES)} checks FAILED: {', '.join(FAILURES)}")
        return 1
    print("OK! every fixture matched the independent model and every invariant held")
    return 0


if __name__ == "__main__":
    sys.exit(main())
