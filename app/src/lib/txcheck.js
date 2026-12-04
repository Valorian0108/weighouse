// First-party chain check (owner decision 2026-12-03).
// No third-party explorer: GnoScan cannot deep-link the Onyx network (proven
// in-session), so the site asks the chain itself, from the visitor's browser,
// exactly like every other live read (O33). One delegated click handler per
// page: any button.txcheck with a data-hash gets its answer printed into the
// sibling span.txcheck-out as visible text (voice law: never hover-only).
import { txProof } from "./onyx.js";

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
