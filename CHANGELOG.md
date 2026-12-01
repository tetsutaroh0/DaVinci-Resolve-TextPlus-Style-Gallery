# Changelog

All notable changes to Text+ Style Gallery are documented here.

## [1.3.3] - 2026-12-01

### Added
- **Apply alignment (Anchor / Justify)** option below *Apply To*. It is **off by default**: applying a style keeps the destination clip's H / V Anchor and Justify settings, so the text no longer moves. Turn it on to apply the alignment stored in the style, as before. The choice is remembered in `textplus_style_gallery_settings.txt` in the user data folder. ([#1](https://github.com/tetsutaroh0/DaVinci-Resolve-TextPlus-Style-Gallery/issues/1))

### Notes
- Shading **Level** (Text / Line / Word / Character), **Round** and **Extend H/V** of Border Fill / Border Outline elements are captured and applied since v1.1.0 (verified again in this release). Styles captured with v1.0.x do not contain these values and need to be re-captured.
- Existing style libraries load unchanged; alignment values are still captured.

## [1.3.2] - 2026-12-01

This release rolls up the unreleased 1.2.x and 1.3.x development versions.

### Added
- **Selected Clips** target in *Apply To*: apply a style to the clips currently selected on the timeline (uses `Timeline:GetSelectedClips()`). Only video-track items are considered and the Video Track filter still applies.
- Real gradient thumbnails: captured gradient stops are drawn as SVG gradients mapped to the Text / Line / Word / Character / Frame box, honouring Mapping Angle, Size and Aspect.
- Per-font glyph layout tables (measured in Resolve's viewer) so Character-level gradients restart on each glyph like Text+ does.
- Softness X/Y approximation for soft outlines and glows in thumbnails.
- Element Offset is reflected in thumbnails for every element, not only shadows.
- Font Style is mapped to SVG font weight so bold faces show in previews.
- Thumbnail cache stamp: thumbnails made by an older renderer are re-rendered automatically.

### Changed
- The *Current Clip (playhead)* target is renamed **Playhead Clip**; **Selected Clips** is now the default target.
- Narrow side-panel layout (previously 640 px wide); Capture / Delete are stacked beside each thumbnail.
- The style file name has its own full-width row so it is readable.
- Close button is pinned to the bottom of the window; the window size is applied reliably after it is shown.

### Fixed
- Outline thumbnails: each outline's Thickness is now measured from the glyph edge independently and elements are stacked by Priority Back (the old cumulative ring model was wrong). OutsideOnly rings never cover the glyph interior.
- Fusion colours are treated as premultiplied for solid colours and gradient stops, so e.g. `R=1 G=0 B=0 A=0` previews as bright (additive) red, as in Resolve.
- Shading element names are user-editable labels and are no longer used to classify elements.
- Qt5 SVG workarounds: gradients and stroke widths on `<text>` are no longer squeezed or thinned in Resolve's UIManager.
- Border Fill / Border Outline boxes are built around the actual preview glyph bounds, including Extend Horizontal / Vertical and Round.

### Notes
- The Apply path (native `SaveSettings()` / `LoadSettings()`) is unchanged; all changes to rendering affect thumbnails only.
- Thumbnails remain an approximation of Resolve's Text+ renderer.

## [1.1.0] - 2026-09-13

### Added
- Extended Text+ Shading support, including Gradient fills.
- Gradient capture/apply for multiple color stops.
- Gradient Mapping settings including Angle, Size, Aspect, and Mapping Level.
- Image Shading capture/apply using external image file references.
- Image Shading settings including Mapping Angle, Size, Aspect, Mapping Level, Image Sampling, and Image Edge.
- Improved thumbnail representation for character-level Border Fill / Border Outline.
- Gradient thumbnails now use a representative color plus a small gradient indicator bar for easier identification.

### Fixed
- Correctly restores the Shading `TypeN` when switching between Gradient and Solid styles, so applying a Solid style after a Gradient works reliably.
- Preserved native Fusion Gradient data by applying `ShadingGradientN` through `SaveSettings()` / `LoadSettings()` rather than attempting to recreate Gradient userdata with `SetInput()`.

### Notes
- Gradient thumbnails are intentionally approximate and do not reproduce Resolve's final rendered Gradient exactly.
- Image Shading thumbnails do not reproduce the source image exactly.
- Image Shading stores the external image file path. Moving, renaming, or deleting the referenced image can cause the image to be unavailable when the style is applied. Exporting the JSON alone does not package the referenced image file.
- Animation, keyframes, Follower, expressions, and Character Level Styling are outside the scope of the style gallery.

## [1.0.3]

### Changed
- Improved style application performance by batching Text+ input updates with Fusion composition Lock/Unlock.
- Kept Shading Element bootstrap operations outside the composition lock for compatibility.
- Corrected the Clip Color list to match DaVinci Resolve.

## [1.0.2]

### Changed
- Made the gallery window more compact.
- Reduced thumbnail and control sizes while keeping the 10-slot page layout.

## [1.0.1]

### Fixed
- Fixed Shading Element initialization for elements whose detailed inputs had not yet been instantiated by Resolve.
- Missing Shading Elements are bootstrapped before their captured settings are applied.

## [1.0.0]

- Initial public release.
- 100 style slots organized as 10 pages of 10.
- Capture and apply Text+ styles while preserving the destination text content.
- Apply styles to the current clip, selected video track, or clips filtered by clip color.
- JSON import/export.
- SVG thumbnail previews.
