# Sight Banking — motion study (reference for The Waag)

Source: https://sight-banking.webflow.io/
Captured: 8 screenshots at scroll steps 0 to 7200 px, saved in ./shots/
Owner verdict: favorite of the four Awwwards references. Analysis confirmed correct by owner.

## Hard evidence (asked the page directly)

- Motion engine: Webflow Interactions (IX2). 20 elements carry scroll/interaction triggers (data-w-id).
- No GSAP, no ScrollTrigger, no Lenis, no smooth-scroll hijack. Default browser scroll.
- Page height 6339 px. Viewport at capture 670 px.
- Meaning: the motion is element-level and restrained. The site does NOT hijack the
  scrollbar. This is a taste signal: life without loss of control.

## Observed structure (the paper it moves on)

1. Hero: deep pine-green gradient field, coral-orange rounded blob, two tilted floating
   bank cards as the artwork, white panel with rounded top corners sliding over the hero.
2. About: off-white canvas, small-caps label, heavy navy heading, green gradient card with
   an offset outline card behind it (double-layer trick).
3. Product grid: gray and orange rounded panels, white chip cards (Earnings, Expenses)
   floating over panel edges.
4. Color-block collage: orange panel left, teal panel right with rounded corner, cut-out
   person photo, small frosted icon chips connected on a diagonal.
5. Marquee band: giant words Deposit / Savings with gradient icon tiles between them,
   full-width horizontal strip.
6. Features: orange rounded-square icon tiles, rounded photo cards, white card overlapping
   a photo corner with an arrow.
7. Contact: white rounded cards floating on green gradient, orange block behind.
8. Footer: off-white, navy text, thin dividers, icon tiles, navy bottom bar.

## Motion behaviors (named, with confidence)

CONFIRMED by evidence:
- Marquee loop: the Deposit/Savings band is a horizontal ticker pattern. Continuous slow
  horizontal loop.
- Layered depth, not scroll hijack: sections overlap via rounded panels and offset cards.
  Depth comes from stacking, and IX2 triggers exist on 20 elements.
- No scroll hijacking: default scroll behavior confirmed.

LIKELY (IX2 triggers present, standard Webflow patterns; verify during DNA extraction):
- Scroll reveal: sections and cards fade/slide in as they enter the viewport.
- Parallax float: the floating chips and tilted cards drift at a different rate than the
  page while scrolling.
- Hover warmth: buttons and cards shift fill or lift on cursor entry.

## What The Waag takes from this (proposal, owner approval pending)

- Complementary two-tone: pine green + coral orange, off-white canvas, navy ink.
- Floating product object as hero (for us: the oracle feed or a vault card, not a bank card).
- Rounded geometry everywhere, layered panels for depth.
- Element-level motion only: reveals, one marquee, gentle float. No scroll hijack.
- Small-caps eyebrows, heavy geometric sans headings, generous whitespace.

## Not taken

- Stock people photography. The Waag has no people; product and numbers are the artwork.
- Webflow itself. We build in Astro; the behaviors above are reproducible with CSS and a
  small motion library, self-hosted.
