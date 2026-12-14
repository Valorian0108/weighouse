// The Waag app - direct chain read path (ledger O33: direct browser read, no relay ever).
// The chain is selected in chains.js; the realm paths are identical on both chains.
// Plain ESM JS (no TypeScript, no dependencies) so Node can run the same parsers the
// browser runs, which is what makes the Python cross-check (O43 layer 2) possible.
//
// §13 traps handled here, once, for the whole app:
//   1. amino JSON: abci_query "height" MUST be a quoted string ("0"), bare 0 dies -32602.
//   2. qrender payload lives at result.response.ResponseBase.Data (capitalized), NOT .value.

import { getChain } from "./chains.js";

export const ORACLE_RENDER_PATH =
  "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1:";
export const BANK_RENDER_PATH =
  "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1:";
// qeval: read-only expression eval on the realm. Probed live 2026-12-03:
// Onyx serves vm/qeval with access-control-allow-origin: *, and its own error
// message teaches the data syntax: "<pkgpath>.<expression>" (dot, not newline).
export const BANK_PKG = "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1";
// Bank v2 (Step 9 lane): same namespace, the CDP surface proven in Step 8
// (gfeed/docs/BANK_V2_SECURITY.md). Same realm paths on both chains, like v1.
export const BANK_V2_RENDER_PATH =
  "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2:";
export const BANK_V2_PKG = "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v2";

async function abciQuery(method, data, fetchImpl, tries, delayMs) {
  const body = {
    jsonrpc: "2.0",
    id: 1,
    method: "abci_query",
    params: { path: method, data: btoa(data), height: "0", prove: false }, // trap 1: quoted
  };
  let lastErr = null;
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetchImpl(getChain().rpcUrl + "/", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      if (!r.ok) throw new Error("http " + r.status);
      const j = await r.json();
      if (j.error) throw new Error("rpc error " + j.error.code + " " + j.error.message);
      const resp = j.result && j.result.response;
      const data64 = resp && resp.ResponseBase ? resp.ResponseBase.Data : null; // trap 2: casing
      if (data64 === null || data64 === undefined) throw new Error("empty ResponseBase.Data");
      if (resp.ResponseBase.Error) throw new Error("abci: " + JSON.stringify(resp.ResponseBase.Error));
      return atob(data64);
    } catch (e) {
      lastErr = e;
      if (i < tries - 1) await new Promise((res) => setTimeout(res, delayMs));
    }
  }
  throw lastErr;
}

// qrender: the exact call proven in gfeed-runs/m8_cors_probe.log.
export async function qrender(path, fetchImpl = fetch, tries = 3, delayMs = 4000) {
  return abciQuery("vm/qrender", path, fetchImpl, tries, delayMs);
}

// qeval: evaluate a read-only expression on the bank realm, e.g.
// qeval('SaverSharesOf(address("g1..."))'). Returns the raw printed tuple text.
export async function qeval(expr, fetchImpl = fetch, tries = 3, delayMs = 4000) {
  return abciQuery("vm/qeval", BANK_PKG + "." + expr, fetchImpl, tries, delayMs);
}

// qeval against the v2 realm: per-position views and the v2 PoolSnapshot.
export async function qevalV2(expr, fetchImpl = fetch, tries = 3, delayMs = 4000) {
  return abciQuery("vm/qeval", BANK_V2_PKG + "." + expr, fetchImpl, tries, delayMs);
}

// txProof: the cometbft /tx endpoint on the same RPC. Proven live from the app
// origin 2026-12-03 (M8.6 liquidation hash returned height 1599754). Broadcast
// results hand us base64 hashes; /tx wants 0xHEX, hence b64ToHex. A hash the
// chain does not know yet is NOT an error: it means the block has not landed
// (broadcast returns before commit, ~5.7s later on Onyx), so it resolves to
// height null and the UI says so in plain words.
export function b64ToHex(b64) {
  const bin = atob(b64);
  let s = "";
  for (let i = 0; i < bin.length; i++) s += bin.charCodeAt(i).toString(16).padStart(2, "0");
  return s.toUpperCase();
}
// Adena has handed us both encodings across versions: base64 in the M8.6
// proofs, plain hex for the owner's Step 10 signatures (2026-12-14). The /tx
// endpoint wants 0xHEX, so detect hex first and only decode when it is base64.
export function hashToHex(h) {
  const s = String(h || "").trim();
  if (/^[0-9a-fA-F]{64}$/.test(s)) return s.toUpperCase();
  return b64ToHex(s);
}
export async function txProof(hashB64, fetchImpl = fetch, tries = 3, delayMs = 4000) {
  let lastErr = null;
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetchImpl(getChain().rpcUrl + "/tx?hash=0x" + hashToHex(hashB64));
      if (!r.ok) throw new Error("http " + r.status);
      const j = await r.json();
      if (j.error) {
        if (/not found/i.test(String(j.error.message))) return { height: null, ok: false, log: "" };
        throw new Error("rpc error " + j.error.code + " " + j.error.message);
      }
      const res = j.result;
      const code = res && res.tx_result ? Number(res.tx_result.code || 0) : 0;
      return {
        height: res && res.height != null ? String(res.height) : null,
        ok: code === 0,
        log: res && res.tx_result && res.tx_result.log ? String(res.tx_result.log) : "",
      };
    } catch (e) {
      lastErr = e;
      if (i < tries - 1) await new Promise((res) => setTimeout(res, delayMs));
    }
  }
  throw lastErr;
}

// "(1000000000 int64)\n(148993 int64)" -> [1000000000, 148993]
export function parseInt64Tuple(text) {
  const out = [];
  const re = /^\((-?\d+) int64\)$/gm;
  let m;
  while ((m = re.exec(text)) !== null) out.push(Number(m[1]));
  return out;
}

// One round trip set for the saver lane: pool totals (share price) plus the
// connected visitor's own savings and WUSD balance. All read-only.
export async function readSaverState(addr, fetchImpl = fetch) {
  const [snap, shares, sav, wusd] = await Promise.all([
    qeval("PoolSnapshot()", fetchImpl),
    qeval('SaverSharesOf(address("' + addr + '"))', fetchImpl),
    qeval('SaverBalanceMicro(address("' + addr + '"))', fetchImpl),
    qeval('BalanceOf(address("' + addr + '"))', fetchImpl),
  ]);
  const s = parseInt64Tuple(snap);
  const one = (t) => {
    const v = parseInt64Tuple(t);
    return v.length ? v[0] : null;
  };
  return {
    suppliedMicro: s[0],
    borrowedMicro: s[1],
    reserveMicro: s[2],
    cashMicro: s[3],
    totalShares: s[4],
    collateralMicroGnot: s[5],
    accruedThrough: s[6],
    myShares: one(shares),
    mySavingsMicro: one(sav),
    myWusdMicro: one(wusd),
  };
}

export async function rpcStatus(fetchImpl = fetch) {
  const r = await fetchImpl(getChain().rpcUrl + "/status");
  if (!r.ok) throw new Error("status http " + r.status);
  const j = await r.json();
  return {
    chain: j.result && j.result.node_info ? j.result.node_info.network : null,
    height: j.result && j.result.sync_info ? Number(j.result.sync_info.latest_block_height) : null,
  };
}

// ---- Oracle dashboard parser -------------------------------------------------
// Parses the render output of oracle/v1 (shape verified against the live fixture
// app/qa/fixtures/onyx-oracle-qrender.json, captured 2026-12-03).
export function parseOracleDashboard(text) {
  const g = (re) => {
    const m = text.match(re);
    return m ? m : null;
  };
  const height = g(/^chain height: (\d+)/m);
  const median = g(/published median: \$([0-9.]+)\s+\((\d+) raw\)/m);
  const pub = g(/published at height (\d+), (\d+) ago, from (\d+) source/m);
  const status = g(/GetPrice status:\s+([A-Z]+)/m);
  const quorum = g(/quorum:\s+(\d+) of (\d+) sources fresh/m);
  const config = g(/staleness (\d+) blocks \| deviation limit ([0-9.]+)% \| quorum (\d+)/m);
  const rows = [];
  const rowRe = /^\| ([a-z]+) \| \$([0-9.]+) \| (\d+) \| (FRESH|STALE) \| (g1[a-z0-9]+) \| (\d+) \|$/gm;
  let m;
  while ((m = rowRe.exec(text)) !== null) {
    rows.push({ source: m[1], price: m[2], ageBlocks: Number(m[3]), status: m[4], key: m[5], rejected: Number(m[6]) });
  }
  return {
    chainHeight: height ? Number(height[1]) : null,
    medianUsd: median ? median[1] : null,
    medianRaw: median ? Number(median[2]) : null,
    publishedAtHeight: pub ? Number(pub[1]) : null,
    ageBlocks: pub ? Number(pub[2]) : null,
    sourceCount: pub ? Number(pub[3]) : null,
    getPriceStatus: status ? status[1] : null,
    quorumFresh: quorum ? Number(quorum[1]) : null,
    quorumNeed: quorum ? Number(quorum[2]) : null,
    stalenessBlocks: config ? Number(config[1]) : null,
    deviationPct: config ? config[2] : null,
    sources: rows,
  };
}

// ---- Bank dashboard parser ---------------------------------------------------
// Parses the render output of bank/v1. Shapes verified against render.gno source
// (formatWUSD "X.XXXXXX WUSD", formatGNOT "X.XXXXXX GNOT", formatPPM "X.XX%",
// formatHF "X.XX") and the live fixture app/qa/fixtures/onyx-bank-qrender.json.
function microFromFormatted(s) {
  // "123.456789" -> 123456789 ; returns null on junk
  const m = /^(\d+)\.(\d{6})$/.exec(s);
  if (!m) return null;
  return Number(m[1]) * 1000000 + Number(m[2]);
}

export function parseBankRender(text) {
  const g = (re) => text.match(re);
  const height = g(/^chain height: (\d+)/m);
  const frozen = /\*\*\* FEED FROZEN \*\*\*/.test(text);
  const answeringLine = g(/^status: ANSWERING at \$([0-9.]+) per GNOT \(published at height (\d+), (\d+) blocks ago\)/m);
  const frozenStatus = g(/\*\*\* FEED FROZEN \*\*\* (.+)$/m);
  const sup = g(/^savings supplied: ([0-9.]+) WUSD/m);
  const bor = g(/^borrowed out:\s+([0-9.]+) WUSD/m);
  const res = g(/^protocol reserve: ([0-9.]+) WUSD/m);
  const cash = g(/^liquidity \(cash\): ([0-9.]+) WUSD/m);
  const col = g(/^GNOT collateral:\s+([0-9.]+) GNOT/m);
  const counts = g(/^savers: (\d+)\s+borrowers: (\d+)/m);
  const rates = g(/^utilization: ([0-9.]+%)\s+borrow APR now: ([0-9.]+%)\s+rate\/block: (\d+) ppb/m);
  const exist = g(/^WUSD in existence: ([0-9.]+) WUSD/m);
  const seed = g(/^protocol seed: ([0-9.]+) WUSD/m);
  const vaults = [];
  const rowRe = /^\| (g1[a-z0-9]+) \| ([0-9.]+) GNOT \| ([0-9.]+) WUSD \| ([0-9.]+|no debt|n\/a) \| (OK|LIQUIDATABLE|FROZEN) \|$/gm;
  let m;
  while ((m = rowRe.exec(text)) !== null) {
    vaults.push({ addr: m[1], collateral: m[2], debt: m[3], hf: m[4], state: m[5] });
  }
  return {
    chainHeight: height ? Number(height[1]) : null,
    feedFrozen: frozen,
    feedStatusText: frozen ? (frozenStatus ? frozenStatus[1].trim() : null) : "ANSWERING",
    feedPriceUsd: answeringLine ? answeringLine[1] : null,
    feedPriceAt: answeringLine ? Number(answeringLine[2]) : null,
    feedAgeBlocks: answeringLine ? Number(answeringLine[3]) : null,
    pool: {
      suppliedMicro: sup ? microFromFormatted(sup[1]) : null,
      borrowedMicro: bor ? microFromFormatted(bor[1]) : null,
      reserveMicro: res ? microFromFormatted(res[1]) : null,
      cashMicro: cash ? microFromFormatted(cash[1]) : null,
      collateralMicroGnot: col ? microFromFormatted(col[1]) : null,
      existenceMicro: exist ? microFromFormatted(exist[1]) : null,
      seedMicro: seed ? microFromFormatted(seed[1]) : null,
    },
    savers: counts ? Number(counts[1]) : null,
    borrowers: counts ? Number(counts[2]) : null,
    utilizationPct: rates ? rates[1] : null,
    borrowAprPct: rates ? rates[2] : null,
    ratePerBlockPpb: rates ? Number(rates[3]) : null,
    vaults,
  };
}

// ---- Bank v2 dashboard parser ------------------------------------------------
// Parses the render output of bank/v2. Shapes verified against render.gno
// (primary source, read 2026-12-14) and the fixtures captured from a fresh
// gnodev chain (app/qa/fixtures/gnodev-bank-v2-*.txt). Differences from v1:
// the status line reads OPEN or PAUSED, the totals are labeled differently,
// and position rows carry stored numbers only (collateral and debt); any
// health figure is computed in the page from the oracle price and the
// cdpmath.js mirror, exactly like the chain computes it.
export function parseBankV2Render(text) {
  const g = (re) => text.match(re);
  const height = g(/^chain height: (\d+)/m);
  const cust = g(/^collateral:\s+GNOT, held at (g1[a-z0-9]+)/m);
  const oracle = g(/^oracle:\s+(gno\.land\/\S+)/m);
  const pauseKey = g(/^pause key:\s+(g1[a-z0-9]+)/m);
  const status = g(/^status:\s+(OPEN|PAUSED)(.*)$/m);
  const debt = g(/^total debt:\s+([0-9.]+) WUSD/m);
  const pool = g(/^pool WUSD:\s+([0-9.]+) WUSD/m);
  const shares = g(/^savings shares:\s+(\d+)/m);
  const resW = g(/^reserve WUSD:\s+([0-9.]+) WUSD/m);
  const resG = g(/^reserve GNOT:\s+([0-9.]+) GNOT/m);
  const bad = g(/^bad debt:\s+([0-9.]+) WUSD/m);
  const coll = g(/^collateral held:\s+([0-9.]+) GNOT/m);
  const exist = g(/^WUSD in existence: ([0-9.]+) WUSD/m);
  const positions = [];
  const rowRe = /^\| (g1[a-z0-9]+) \| ([0-9.]+) GNOT \| ([0-9.]+) WUSD \|$/gm;
  let m;
  while ((m = rowRe.exec(text)) !== null) {
    positions.push({ addr: m[1], collateral: m[2], debt: m[3] });
  }
  return {
    chainHeight: height ? Number(height[1]) : null,
    poolAddr: cust ? cust[1] : null,
    oraclePath: oracle ? oracle[1] : null,
    pauseKey: pauseKey ? pauseKey[1] : null,
    paused: status ? status[1] === "PAUSED" : null,
    statusText: status ? (status[1] + status[2]).trim() : null,
    noPositions: /^\(no open positions\)/m.test(text),
    totals: {
      totalDebtMicro: debt ? microFromFormatted(debt[1]) : null,
      poolWusdMicro: pool ? microFromFormatted(pool[1]) : null,
      totalShares: shares ? Number(shares[1]) : null,
      reserveWusdMicro: resW ? microFromFormatted(resW[1]) : null,
      reserveGnotUgnot: resG ? microFromFormatted(resG[1]) : null,
      badDebtMicro: bad ? microFromFormatted(bad[1]) : null,
      collateralUgnot: coll ? microFromFormatted(coll[1]) : null,
      existenceMicro: exist ? microFromFormatted(exist[1]) : null,
    },
    positions,
  };
}

// qeval prints one returned value per line: "(45000 int64)", and the v2
// PoolSnapshot ends with a bool: "(false bool)". parseInt64Tuple picks the
// int64s in order; this reads the trailing flag.
export function parseTrailingBool(text) {
  const m = /\((true|false) bool\)/.exec(text);
  return m ? m[1] === "true" : null;
}

// PoolSnapshot -> the system fields both v2 readers share. Field order per
// views.gno: (totalCollateral, totalDebt, poolWusd, shares, reserveWusd,
// reserveGnot, badDebt int64, paused bool).
function systemFromSnapshotV2(snap) {
  const s = parseInt64Tuple(snap);
  return {
    totalCollateralUgnot: s[0],
    totalDebtMicro: s[1],
    poolWusdMicro: s[2],
    totalShares: s[3],
    reserveWusdMicro: s[4],
    reserveGnotUgnot: s[5],
    badDebtMicro: s[6],
    paused: parseTrailingBool(snap),
  };
}

// System-only read for visitors with no wallet connected: totals, share-price
// inputs and the pause flag. Read-only, one round trip.
export async function readSystemStateV2(fetchImpl = fetch) {
  return systemFromSnapshotV2(await qevalV2("PoolSnapshot()", fetchImpl));
}

// One round trip set for the v2 lane: system totals (share price, pause flag)
// plus the connected visitor's own position, savings and WUSD balance. All
// read-only.
export async function readCdpStateV2(addr, fetchImpl = fetch) {
  const [snap, coll, debt, shares, sav, wusd] = await Promise.all([
    qevalV2("PoolSnapshot()", fetchImpl),
    qevalV2('CollateralOf(address("' + addr + '"))', fetchImpl),
    qevalV2('DebtOf(address("' + addr + '"))', fetchImpl),
    qevalV2('SaverSharesOf(address("' + addr + '"))', fetchImpl),
    qevalV2('SavingsBalanceOf(address("' + addr + '"))', fetchImpl),
    qevalV2('BalanceOf(address("' + addr + '"))', fetchImpl),
  ]);
  const one = (t) => {
    const v = parseInt64Tuple(t);
    return v.length ? v[0] : null;
  };
  return {
    ...systemFromSnapshotV2(snap),
    myCollateralUgnot: one(coll),
    myDebtMicro: one(debt),
    myShares: one(shares),
    mySavingsMicro: one(sav),
    myWusdMicro: one(wusd),
  };
}
