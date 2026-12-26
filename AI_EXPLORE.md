# AI Explore

Ideas tried on this branch only. Nothing here is merged to `main` until Manh picks it.
Each item: idea, why, commit, how to test, CI.

## Bold app-icon options (2026-12-26)

- **Idea:** The current S3 icon is pretty but does not stand out next to other
  apps: glass detail and the small "Xin chào" script disappear at Dock size,
  and the white half blends into light backgrounds. Four bolder options keep
  the A + 文 + smile idea as one strong shape with high contrast, no small
  text, readable at 29–40 px:
  - `AppIcon/ai-explore-bold/B1-finder-bold.png` — Finder blue/white vertical
    split, giant A/文, thick split-colour smile. Closest to S3/F2, but the
    white half still blends into light backgrounds.
  - `AppIcon/ai-explore-bold/B2-full-blue.png` — full saturated blue block,
    white A, light-cyan 文, thick white smile. Safest brand direction.
  - `AppIcon/ai-explore-bold/B3-navy-pop.png` — dark navy block, white A,
    cyan 文, yellow smile as the accent. Stands out most in the Dock test.
  - `AppIcon/ai-explore-bold/B4-diagonal-peek.png` — diagonal blue/white
    split with an orange peek dot. Most different, weakest at small size.
- **Why:** One bold shape + strong contrast is what survives at 29–40 px;
  detail that only shows at 512 px does not help recognition in the Dock.
- **Commit:** see the commit that added `AppIcon/ai-explore-bold/` on this
  branch (samples + test sheet only, app icon in source is unchanged).
- **How to test:** Open `AppIcon/ai-explore-bold/test-sheet.png` — S3 and F2
  baselines vs B1–B4 at 128/64/40/29 px, grayscale 64/40 px, and a 56 px
  Dock simulation (neighbour icons are simple stand-ins, candidate in the
  middle). Check: can you still read A/文 and the smile at 29–40 px, and
  which one catches your eye first in the Dock row? Recommendation: B3 for
  maximum standout, B2 if staying closest to the current blue/white brand.
  - `AppIcon/ai-explore-bold/finder-simulation.png` — Finder check before
    deciding: Applications icon view (48 px), list view (16 px), dark list
    view (16 px) and a 96 px large view, candidate among stand-in neighbour
    app icons. No iconset is made until Manh picks one.
- **CI:** None — branch `ai-explore` does not match the `feature/**` CI
  trigger, and this item changes no code, so no CI run and no test build.
  If Manh picks one, the iconset/`.icon` layer is made from that PNG in a
  separate step before anything merges to `main`.
