// Chain profiles for the app. Same realm paths on both chains; the RPC,
// chain id and capabilities differ. Onyx is the testnet sandbox. Mainnet is
// real GNOT: oracle v1 and bank v2 have been live there since 2026-12-15.

export const CHAINS = {
  onyx: {
    key: "onyx",
    label: "Onyx testnet",
    short: "Onyx",
    chainId: "onyx-1",
    rpcUrl: "https://rpc.onyx.testnets.gno.land:443",
    bankLive: true,
    faucet: true,
    real: false,
    // Which bank lane the chain shows. Onyx flipped to "v2" when bank/v2 went
    // live there (plan Step 10, 2026-12-14); mainnet flipped when gpao
    // activated the broadcast packages (Step 11, 2026-12-15). BaseLayout's
    // pre-paint script mirrors this into <html data-bank>.
    bankVersion: "v2",
  },
  mainnet: {
    key: "mainnet",
    label: "Mainnet",
    short: "Mainnet",
    chainId: "gnoland-1",
    rpcUrl: "https://rpc.gno.land:443",
    bankLive: true,
    faucet: false,
    real: true,
    bankVersion: "v2",
  },
};

// The bank lane version for the selected chain: "v1" or "v2". Pages read this
// to pick parsers, entry points and package paths; CSS reads <html data-bank>
// to show the matching lane without a flash (same pattern as data-chain).
export function getBankVersion() {
  return getChain().bankVersion === "v2" ? "v2" : "v1";
}

export const CHAIN_STORAGE_KEY = "waag.chain";

export function getChainKey() {
  try {
    return localStorage.getItem(CHAIN_STORAGE_KEY) === "mainnet" ? "mainnet" : "onyx";
  } catch (_) {
    return "onyx";
  }
}

export function getChain() {
  return CHAINS[getChainKey()];
}

export function setChain(key) {
  try {
    localStorage.setItem(CHAIN_STORAGE_KEY, key === "mainnet" ? "mainnet" : "onyx");
  } catch (_) {
    /* private mode: the page still reloads on the default chain */
  }
}