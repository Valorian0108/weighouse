// The Waag app — number formatting (integer micro-units in, display strings out).
// The chain speaks integer micro-USd (1e6) and ugnot; the UI speaks fixed decimals.
// Tabular figures are enforced in CSS (font-variant-numeric), not here.

export function usdFromMicro(micro) {
  return (micro / 1e6).toFixed(6);
}

export function usdDisplay(micro) {
  return "$" + usdFromMicro(micro);
}

export function amountFromMicro(micro, dp = 6) {
  return (micro / 1e6).toFixed(dp);
}

// Health factor arrives from render as x100 integer (100 = 1.00).
export function hfFromX100(x100) {
  return (x100 / 100).toFixed(2);
}

export function hfZone(hf) {
  if (hf < 1.0) return "red";
  if (hf < 1.5) return "orange";
  return "green";
}

// PPM (parts per million) to percent string, one decimal.
export function pctFromPPM(ppm) {
  return (ppm / 10000).toFixed(1) + "%";
}
