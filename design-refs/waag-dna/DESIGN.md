# The Waag — DESIGN.md (the PAPER)

Status: STAMPED by OWNER 2026-12-03 (ledger O42) — binding law for the M8 build. Post-stamp changes route through the owner.
Authored: 2026-12-03. Ledger anchors: O29 (app shape), O30 (Astro), O31 (palette B + lovable), O34 (7 buttons), O35 (Liquidate), O36 (map A + this budget law).
Approval artifacts behind this doc: `design-refs/mocks/palette-mocks.html` (owner picked B), `design-refs/mocks/sitemap-mocks.html`, `design-refs/mocks/content-budget.html`, `design-refs/sight-banking/MOTION-notes.md`.

## 0. The world in one paragraph

The Waag lives in a deep pine-green field. The canvas is a gradient, never flat white, never cold. On that field float off-white panels with soft green-tinted shadows, like paper cards on a table of dark cloth. Coral orange is the single loud voice: the hero blob, the primary button, the selected nav pill, the marquee tiles. Ink on panels is navy; ink on the green field is warm off-white. Everything is rounded — panels, pills, tiles, one organic blob — and depth comes from layers stacking, not from tricks. Lovable's contribution is the touch: pill radii, the pressed-in inset shadow on buttons, grays made by transparency of one ink, and a humanist warmth in the type. Sight-banking's contribution is the world: the green field, the orange voice, the floating panels, the collage confidence.

## 1. Color tokens (binding)

| Token | Hex | Use |
|---|---|---|
| canvas-1 / canvas-2 / canvas-3 | #2e6e63 / #417f70 / #5aa387 | page gradient, 150deg, top-left to bottom-right |
| blob-orange | #ee7540 | hero blob, primary CTA, selected nav pill, marquee tiles, FROZEN banner |
| panel | #f8f6f1 | cards, tables, forms, any surface holding data |
| panel-edge | rgba(28,36,64,.08) | hairline dividers inside panels |
| ink-navy | #1c2440 | text on panels, navbar background #20304c family |
| ink-on-green | #f6f3ec | text on the green canvas |
| ok-green | #2f6b5f | healthy states: FRESH, ANSWERING, HF ok, saver earnings |
| danger-red | #c0392b | liquidatable rows, STALE sources, failed tx |
| ink-60 / ink-70 | ink-navy at 60% / 70% | secondary and tertiary text on panels (lovable rule: grays are one ink at transparency, never new grays) |
| green-60 | ink-on-green at 60-70% | secondary text on canvas |

Rules: orange never becomes a background field (it is a voice, not a room). Danger red appears only on rows and states that are truly dangerous. Every colored state has a text label beside it (color is never the only carrier of meaning).

## 2. Typography (BINDING — owner-decided 2026-12-03, ledger O37)

**Display = Manrope** (geometric sans with rounded warmth), weights 600-700, tracking -0.02 to -0.03em: headlines, the price hero, the wordmark.
**Body/UI = Figtree** (rounded humanist), weights 400-600: paragraphs, tables, forms, buttons, chips.
Owner decision: pairing 2 of `design-refs/mocks/type-specimen.html`, chosen over the assistant's pairing 1 (Sora + Instrument Sans). The warm marriage won; the app's character leans friendly-warm, not instrument-cold.
Numerals always tabular (`font-variant-numeric: tabular-nums`) in every table and readout, regardless of face. Both faces self-hosted as OFL-licensed files in the repo (source copies in `design-refs/mocks/fonts/`); zero CDN or Google Fonts requests at runtime (no-third-party rule). Lovable's Camera Plain is proprietary; it was borrowed as warmth-direction only, never as a file. The fourteen considered faces and six pairings remain on record in the two specimen mocks.

Scale (binding): hero price clamp(56px, 9vw, 104px); page headline 34-40px; panel headline 16px; eyebrow 11-12px uppercase letter-spacing .14-.18em; body 14-16px; micro 11-12px. Line-height 1.0 for hero, 1.5-1.7 for body.

## 3. Shape language (binding)

- Panels: radius 20-26px, shadow `0 12-18px 30-44px rgba(10,40,34,.25)` (green-tinted, never black-tinted).
- Buttons and chips: full pill, radius 9999px.
- Icon tiles and small squares: radius 14-16px.
- Hero blob: organic asymmetric radius (38% 62% 55% 45% / 45% 40% 60% 55%), orange, partially off-canvas.
- Double-outline trick (sight-banking): a hero-adjacent panel may carry an offset hairline outline card behind it, 10px shifted, for layered depth.
- Depth comes from stacking and overlap (panels over blob, panels over panel edges), never from scroll hijack or 3D tricks.
- Lovable button detail: primary pill carries `box-shadow: rgba(255,255,255,.2) 0 .5px 0 inset, rgba(0,0,0,.2) 0 0 0 .5px inset` — the pressed-in warmth.

## 3b. Hero composition (binding, ledger O40)

Variant 3, the stacked pair: live feed card in front (tilt -4deg, price + feeder freshness line), pool card behind (tilt +5deg, supplied/borrowed/APR), both on the idle float (±6px, 7s, MOTION.md). All figures are public chain data, so a stranger with no wallet never sees zeros. The pair balances the left-aligned price block on the right of the green field.
**Responsive rule (born from an owner-caught defect, 2026-12-03):** the composition may shrink or restack but may NEVER clip a card. Below ~1100px viewport the pair restacks under the headline; the price uses a clamp, never a fixed size. Receipt: `design-refs/mocks/hero-object-mock.html` clipped the pool card at narrow width before the patch; the patched media query is the fix. The design pass verifies the hero at three widths (1440 / 1100 / 390) with screenshots.

## 4. Components (binding rules)

- Navbar: navy #20304c strip, wordmark left (letterspaced caps), pill nav items, selected = orange pill, Connect Adena = ghost pill right. Sticky.
- Buttons: primary = orange pill, ink-on-green text; secondary = navy pill; ghost = hairline pill. Hover = warmth (see MOTION.md). Disabled = ink at 35% with reason tooltip, never silent.
- Chips/status: pill, translucent fill of their state color (16% alpha), solid state-color text, always with words.
- Tables: panel surface, hairline row dividers, tabular numerals right-aligned, status column colored + labeled. Red rows carry the Liquidate button (O35) and nothing else orange.
- Forms: live inside panels; labels are micro uppercase eyebrows; inputs radius 12px hairline; the pre-sign confirmation summary is its own panel block listing pay/get/refuse-reasons before Adena opens.
- HF gauge: horizontal bar, zone-colored (green ≥1.5, orange 1.0-1.5, red <1.0), numeric label always visible.
- Freeze banner: full-width orange strip under navbar when feed is frozen; states which entries refuse and which exits stay open.
- Footer: quiet, ink-60, motto line + receipt links.

## 5. Density law (binding, from O36)

Whitespace separates groups; it never hides absent content. No filler ever: every block is live chain data, real product law, or a real action. One dominant element per screen; supporting groups second; quiet details last. Content budget (desktop ~900px viewport): Home ~93%, Bank ~86% (two zoned lanes, each with its own headline number), Watcher ~78%, About ~91%. Every page is measured against its budget with real screenshots at the design pass and again at polish; hollower than budget = defect, receipted. Mobile stacks and scrolls: budgets apply to desktop; mobile rule is "no orphan block alone in a viewport".

## 6. States (binding)

Loading = hairline skeleton rows in panel shape, never spinners on the green field. Error = panel with the plain reason and the retry affordance. Frozen = banner + entry buttons disabled WITH reasons; exits stay enabled. Empty = designed, never blank: Watcher with zero red rows shows "all vaults healthy" with the rules panel beside it; a new wallet's saver lane shows the faucet invitation, not a void.

## 7. Accessibility (binding)

Contrast: ink-navy on panel and ink-on-green on canvas both pass AA at body sizes; orange carries text only at large sizes or on navy. Visible focus rings on every interactive element (2px ink-on-green on canvas, 2px ink-navy on panels). Touch targets ≥44px. Reduced-motion honored per MOTION.md. Every state color paired with words.

## 8. Borrowing rule (binding, from O31)

Systems borrowed, never identities: no brand logos, no brand names, no proprietary font files, no stock people photography (The Waag has no people; product and numbers are the artwork). Sight-banking gives the world and the motion; lovable gives the touch and the type warmth; both are cited in About's credits as inspiration, in plain words.
