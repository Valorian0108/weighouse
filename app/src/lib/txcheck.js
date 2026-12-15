// First-party chain check (owner decision 2026-12-03).
// No third-party explorer: GnoScan cannot deep-link the Onyx network (proven
// in-session), so the site asks the chain itself, from the visitor's browser,
// exactly like every other live read (O33). One delegated click handler per
// page: any button.txcheck with a data-hash gets its answer printed into the
// sibling span.txcheck-out as visible text (voice law: never hover-only).
import { txProof } from "./onyx.js";

// Receipt heights (Step 10 fix): Adena's DoContract answers at broadcast time
// with the hash only; res.data.height is undefined until the block lands
// (~5.7s on Onyx). Receipts therefore print txHeightSpan(hash), a placeholder
// that resolveTxHeights fills from the chain itself via txProof. The ratified
// sentence shape "… at block N." is kept word for word.
// COPY-PROPOSAL (Step 10, ratified by owner 2026-12-15): the two placeholder
// strings "block …" and "block unconfirmed"; both are transient receipt states.
export function txHeightSpan(hashB64) {
  return '<span class="txheight" data-hash="' + hashB64 + '">block …</span>';
}

export function resolveTxHeights(root) {
  const scope = root || document;
  const spans = scope.querySelectorAll ? scope.querySelectorAll(".txheight[data-hash]") : [];
  spans.forEach(async (span) => {
    if (span.getAttribute("data-resolved")) return;
    span.setAttribute("data-resolved", "1");
    try {
      const p = await txProof(span.getAttribute("data-hash"), fetch, 5, 4000);
      span.textContent = p.height == null ? "block unconfirmed" : "block " + p.height;
    } catch (e) {
      span.textContent = "block unconfirmed";
    }
  });
}

export function wireTxChecks() {
  document.addEventListener("click", async (ev) => {
    const btn = ev.target.closest ? ev.target.closest(".txcheck") : null;
    if (!btn) return;
    const out = btn.parentElement ? btn.parentElement.querySelector(".txcheck-out") : null;
    if (!out) return;
    btn.disabled = true;
    out.textContent = "Asking Onyx…";
    try {
      const p = await txProof(btn.getAttribute("data-hash"));
      if (p.height == null) out.textContent = "Not on chain yet. The block lands in a few seconds.";
      else if (p.ok) out.textContent = "On chain at height " + p.height + ". Success.";
      else out.textContent = "Refused on chain: " + (p.log || "the chain says no");
    } catch (e) {
      out.textContent = "Check failed: " + String((e && e.message) || e);
    } finally {
      btn.disabled = false;
    }
  });
}
