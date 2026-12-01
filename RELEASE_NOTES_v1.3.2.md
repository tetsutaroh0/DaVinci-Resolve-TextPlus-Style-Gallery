# Text+ Style Gallery v1.3.2

v1.3.2 makes applying styles faster to target, makes thumbnails much closer to what Resolve renders, and turns the gallery into a narrow side panel. It includes all changes from the unreleased 1.2.x / 1.3.x development versions.

## Highlights

- **Selected Clips** apply target: select clips on the timeline and click a thumbnail to style all of them at once.
- **Real gradient thumbnails** using the captured stops, Mapping Angle, Size, Aspect and Mapping Level (including Character).
- **Corrected outline previews**: each outline is measured from the glyph edge and stacked by Priority Back, as in Resolve.
- **Premultiplied colours** handled like Fusion, so additive colours preview correctly.
- **Soft outlines / glows** approximated in thumbnails.
- **Narrow side-panel layout** with a full-width style file row.

## Apply To targets

| Target | Applies to |
| --- | --- |
| Selected Clips | Clips selected on the timeline (video tracks only; the Track filter still applies) |
| Playhead Clip | The Text+ clip under the playhead |
| Any / clip color | Every Text+ clip (of that color) on the chosen track |

## Compatibility

- The Apply path is unchanged: styles are still applied with Fusion's native `SaveSettings()` / `LoadSettings()`, and the destination `StyledText` and protected layout/position values are preserved.
- Existing style libraries (`textplus_styles_10x10_lua.json`) load as before. Thumbnails made by an older version are re-rendered automatically.
- Thumbnails remain an approximation of Resolve's Text+ renderer.

## Installation

Download `TextPlus_Style_Gallery.lua` below and replace the previous version in your Fusion `Scripts/Utility` folder. See the README for paths.
