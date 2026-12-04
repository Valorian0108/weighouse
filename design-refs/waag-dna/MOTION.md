# The Waag — MOTION.md (the LIFE)

Status: STAMPED by OWNER 2026-12-03 (ledger O42) — binding law for the M8 build, companion to DESIGN.md. Post-stamp changes route through the owner.
Evidence base: `design-refs/sight-banking/MOTION-notes.md` — sight-banking.webflow.io studied 2026-12-02 with hard proof: Webflow IX2 with exactly 20 triggered elements on a 6339px page, NO GSAP, NO Lenis, NO scroll hijack. The life we admired is restrained, element-level motion on a page that never steals the scrollbar. That finding is our first law.

## 0. The life in one paragraph

The Waag breathes, it never performs. Things arrive softly as you reach them (a fade and a small rise, once), the hero blob and the floating panels drift a few pixels against the scroll like objects on water, one marquee band walks its words across the page forever at a pace you can read, and every button warms under the cursor instead of jumping. Numbers tick, they do not slot-machine. When the feed freezes, a banner slides down once and stays. Nothing hijacks, nothing loops loudly, nothing moves without a reason a visitor could name.

## 1. Laws (binding)

1. **Never hijack the scroll.** Native scrolling at all times. No smooth-scroll libraries, no scroll-jack, no forced pacing. (Evidence: our favorite reference does exactly this.)
2. **Element-level restraint.** Roughly twenty triggered elements per page is the ceiling we admired; we stay at or under it. Motion decorates content, never replaces it.
3. **No motion library until proven necessary.** CSS transitions/keyframes plus one IntersectionObserver for reveals. If a future need demands a library, it must be self-hosted and gets its own owner yes (frozen roster, O32).
4. **Every loop must be readable.** Anything that repeats (marquee, idle float) runs slow enough to read and calm enough to ignore.
5. **Reduced motion is a first-class citizen.** `prefers-reduced-motion: reduce` kills all loops, parallax and reveals; content appears instantly; the marquee becomes a static row. No exceptions.

## 2. Behaviors (binding, named in animation-vocabulary terms)

- **Scroll reveal (fade-and-rise):** sections and panels enter at opacity 0 → 1 with a 12-16px upward rise, 400-500ms, ease-out, staggered 60-80ms between siblings, triggered ONCE per page load by IntersectionObserver at ~15% visibility. No re-trigger on scroll-up.
- **Parallax float (hero drift):** the orange blob and the hero's floating object translate at ~0.9x scroll rate, capped at ±40px, transform-only (no layout thrash). At rest they idle-float: 6-8s ease-in-out infinite alternate, ±6px, like breathing.
- **Marquee loop:** one band per site (Home), continuous horizontal loop 30-40s linear infinite, words + gradient icon tiles in the sight-banking pattern. Pauses on hover. Content BINDING (O38, owner decision: action words only, the motto stays off the band): the action words DEPOSIT · BORROW · REPAY · LIQUIDATE. The motto never rides the band; it lives only as the About headline and the footer line.
- **Hover warmth:** buttons lighten one step and lift 1px with their shadow deepening, 150ms ease-out; panels lift shadow only (no translate); nav pills fill toward orange; table rows tint 4% ink. Nothing scales, nothing bounces.
- **Number tick:** live values (price, HF, balances) that change while watched cross-fade 200ms with a 2px rise. No odometers, no counting animations, no color flashes except state changes.
- **State flips:** FROZEN banner slides down 250ms ease-out once when the feed freezes, slides up when it heals; a red row appearing in Watcher fades in with its Liquidate button, no alarm animation (the red and the words carry the alarm).
- **Page transitions:** none in v1. Astro view transitions may be proposed later as their own decision with receipts; default is instant navigation.

## 3. Tokens (binding)

- Easing: out = cubic-bezier(0.22, 1, 0.36, 1); in-out (loops) = cubic-bezier(0.45, 0, 0.55, 1); linear for marquee only.
- Durations: fast 150ms (hover), med 300ms (state flips, ticks), slow 500ms (reveals). Loops: idle 6-8s, marquee 30-40s.
- Distances: rise 12-16px, lift 1px, parallax cap ±40px, idle float ±6px.
- Implementation: CSS custom properties for all tokens; transforms and opacity only (compositor-friendly); IntersectionObserver adds one class, CSS does the rest.

## 4. What we refuse (binding)

Scroll hijack and smooth-scroll overrides. GSAP-style spectacle. Stagger-everything confetti. Parallax on text. Auto-playing video. Cursor followers. Slot-machine numbers. Bounce/elastic easings anywhere (the warmth is in color and shadow, not in springs). Any motion that hides content while it plays.

## 5. Verification (binding)

At the design pass and at polish: record a scroll-through of every page (screenshot steps like the sight-banking study) and a reduced-motion pass; compare against this file. Any motion present in the build but absent here is a defect; any motion here absent in the build is a defect. Receipts live in `gfeed-runs/` per house rule.
