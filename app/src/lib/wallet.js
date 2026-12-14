// The Waag app - wallet bridge. Zero npm dependencies: Adena is an injected provider.
// Every method name and object shape below is taken from the primary docs
// (docs.adena.app, fetched 2026-12-03): AddEstablish, GetAccount, GetNetwork, DoContract.
// The app NEVER sees a key: signing happens inside Adena, on the visitor's machine.

import { getChain } from "./chains.js";

export const BANK_PKG = "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1";

export function parseUgnot(coins) {
  if (!coins) return 0;
  const m = /(\d+)ugnot/.exec(String(coins));
  return m ? Number(m[1]) : 0;
}

// Connect (AddEstablish) then read account + network. Returns wallet info or { error }.
export async function connectWallet() {
  const a = window.adena;
  const chain = getChain();
  if (!a) return { error: "Adena not found in this browser. Install the Adena wallet extension to connect." };
  try {
    const est = await a.AddEstablish(location.hostname, [chain.chainId]);
    const ok = est && (est.code === 0 || est.code === 4001); // 4001 = ALREADY_CONNECTED
    if (!ok) {
      return { error: "Connect refused or failed: " + (est && est.message ? est.message : "unknown reason") };
    }
    const acc = await a.GetAccount();
    if (!acc || acc.code !== 0 || !acc.data || !acc.data.address) {
      return { error: "Adena returned no account: " + (acc && acc.message ? acc.message : "is it locked?") };
    }
    let chainId = acc.data.chainId || null;
    try {
      const net = await a.GetNetwork();
      if (net && net.code === 0 && net.data && net.data.chainId) chainId = net.data.chainId;
    } catch (_) { /* network read is best-effort; DoContract carries networkInfo anyway */ }
    const w = { address: acc.data.address, gnotMicro: parseUgnot(acc.data.coins), chainId };
    window.waagWallet = w;
    window.dispatchEvent(new CustomEvent("waag:wallet", { detail: w }));
    return w;
  } catch (e) {
    return { error: "Adena error: " + String((e && e.message) || e) };
  }
}

// One realm call, signed and broadcast by Adena. networkInfo makes Adena switch to
// the selected chain before the approval popup if it sits on another network.
// pkgPath defaults to the v1 bank so every existing call site is unchanged;
// the v2 lane passes BANK_V2_PKG explicitly.
export async function sendCall(addr, func, args, send, pkgPath) {
  const a = window.adena;
  if (!a) return { status: "failure", message: "Adena not found in this browser." };
  const chain = getChain();
  try {
    return await a.DoContract({
      messages: [
        {
          type: "/vm.m_call",
          value: { caller: addr, send: send || "", pkg_path: pkgPath || BANK_PKG, func, args: args || [] },
        },
      ],
      memo: "",
      networkInfo: { chainId: chain.chainId, rpcUrl: chain.rpcUrl },
    });
  } catch (e) {
    return { status: "failure", message: String((e && e.message) || e) };
  }
}
