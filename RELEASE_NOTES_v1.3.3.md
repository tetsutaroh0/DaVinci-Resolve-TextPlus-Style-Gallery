# Text+ Style Gallery v1.3.3

v1.3.3 stops styles from moving your text: applying a style now keeps the destination clip's Anchor and Justify settings unless you choose otherwise.

## What's new

- **Apply alignment (Anchor / Justify)** checkbox below *Apply To*.
  - **Off (default):** the destination clip keeps its own H / V Anchor and Justify, so the text stays in place.
  - **On:** the alignment saved in the style is applied too (the previous behaviour).
  - The choice is remembered between sessions.

This addresses [issue #1](https://github.com/tetsutaroh0/DaVinci-Resolve-TextPlus-Style-Gallery/issues/1).

## Shading Level and Round

Border Fill / Border Outline settings — **Level** (Text / Line / Word / Character), **Round** and **Extend Horizontal / Vertical** — are captured and applied. This has been the case since v1.1.0 and was verified again for this release. If you captured styles with v1.0.x, re-capture them so these values are stored.

## Compatibility

- Existing style libraries (`textplus_styles_10x10_lua.json`) load unchanged. Alignment values are still captured, so turning the option on later applies them.
- The destination `StyledText` and protected layout/position values are preserved as before.

## Installation

Download `TextPlus_Style_Gallery.lua` below and replace the previous version in your Fusion `Scripts/Utility` folder. See the README for paths.
