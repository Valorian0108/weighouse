// Chain profiles for the app. Same realm paths on both chains; the RPC,
// chain id and capabilities differ. Onyx is the testnet sandbox. Mainnet is
// real GNOT and, for now, the oracle only: the v2 bank is not live there.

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
  },
  mainnet: {
    key: "mainnet",
    label: "Mainnet",
    short: "Mainnet",
    chainId: "gnoland-1",
    rpcUrl: "https://rpc.gno.land:443",
    bankLive: false,
    faucet: false,
    real: true,
  },
};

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