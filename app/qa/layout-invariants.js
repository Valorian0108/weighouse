// The Waag app — layout invariant harness (ledger O43, layer 1 of the critique machinery).
// Injected into the real browser page (or a same-origin iframe at a test width) via
// browser.evaluate. Measures geometry and asserts invariants. Numbers, not vibes.
// A failing invariant BLOCKS the increment (gate). Intentional overlaps are declared
// in-page with data-qa-overlap="idA,idB" on the container that owns them.
//
// Usage from the QA driver:
//   const results = runInvariants(document, window);
//   results => [{ name, pass, detail }]
export function runInvariants(doc, win) {
  const out = [];
  const rect = (el) => el.getBoundingClientRect();
  const eps = 1;

  // 1. No horizontal page overflow at this width.
  const sw = doc.documentElement.scrollWidth;
  const iw = win.innerWidth;
  out.push({
    name: "no-horizontal-overflow",
    pass: sw <= iw + eps,
    detail: `scrollWidth ${sw} vs innerWidth ${iw}`,
  });

  // 2. Containment: every [data-qa-container] must fully contain its descendants' rects.
  //    Declared decor ([data-qa-decor], e.g. the hero blob that bleeds off-canvas on
  //    purpose inside an overflow:hidden field) is skipped, same spirit as the overlap
  //    allow-list: intentional exceptions must be declared in the page, not silently pass.
  for (const c of doc.querySelectorAll("[data-qa-container]")) {
    const cr = rect(c);
    let worst = null;
    for (const d of c.querySelectorAll("*")) {
      if (d.closest("[data-qa-decor]")) continue;
      const dr = rect(d);
      if (dr.width === 0 && dr.height === 0) continue;
      const over =
        dr.left < cr.left - eps ||
        dr.right > cr.right + eps ||
        dr.top < cr.top - eps ||
        dr.bottom > cr.bottom + eps;
      if (over) worst = d.tagName + "." + (d.className || "").toString().slice(0, 40);
    }
    out.push({
      name: "contain:" + (c.getAttribute("data-qa-container") || c.tagName),
      pass: worst === null,
      detail: worst ? `escaper: ${worst}` : "all descendants inside",
    });
  }

  // 3. Overlap: elements marked [data-qa-solo] must not intersect each other,
  //    unless the pair is allow-listed via data-qa-overlap on a shared ancestor.
  const solos = [...doc.querySelectorAll("[data-qa-solo]")];
  const allowed = new Set();
  for (const holder of doc.querySelectorAll("[data-qa-overlap]")) {
    for (const pair of holder.getAttribute("data-qa-overlap").split(";")) {
      allowed.add(pair.trim());
    }
  }
  const idOf = (el) => el.getAttribute("data-qa-solo");
  for (let i = 0; i < solos.length; i++) {
    for (let j = i + 1; j < solos.length; j++) {
      const a = rect(solos[i]);
      const b = rect(solos[j]);
      const hit =
        a.left < b.right - eps && b.left < a.right - eps && a.top < b.bottom - eps && b.top < a.bottom - eps;
      if (!hit) continue;
      const key1 = idOf(solos[i]) + "," + idOf(solos[j]);
      const key2 = idOf(solos[j]) + "," + idOf(solos[i]);
      const ok = allowed.has(key1) || allowed.has(key2);
      out.push({
        name: "overlap:" + key1,
        pass: ok,
        detail: ok ? "intentional (allow-listed)" : "UNINTENDED OVERLAP",
      });
    }
  }

  // 4. Text clip: elements marked [data-qa-text] must not scroll inside themselves.
  for (const t of doc.querySelectorAll("[data-qa-text]")) {
    const clipped = t.scrollWidth > t.clientWidth + eps || t.scrollHeight > t.clientHeight + eps;
    out.push({
      name: "text-clip:" + (t.getAttribute("data-qa-text") || t.tagName),
      pass: !clipped,
      detail: clipped ? `scroll ${t.scrollWidth}x${t.scrollHeight} vs client ${t.clientWidth}x${t.clientHeight}` : "clean",
    });
  }

  // 5. Touch targets: every button and link at least 44px on the short side (DESIGN.md).
  let small = null;
  for (const b of doc.querySelectorAll("button, a")) {
    const r = rect(b);
    if (r.width === 0 && r.height === 0) continue;
    if (Math.min(r.width, r.height) < 44) small = (b.textContent || "").trim().slice(0, 24) + ` (${Math.round(r.width)}x${Math.round(r.height)})`;
  }
  out.push({ name: "touch-44", pass: small === null, detail: small ? `too small: ${small}` : "all >=44px" });

  return out;
}
