---
name: announcement-slide
description: Build an animated church announcement slide in EffectCraft (1920x1080, 30 fps, 10 s by default) for the 10 ft screen at the front of the auditorium, keeping the bottom-left corner clear for a yellow text overlay. Use when the user runs /announcement-slide or asks for an announcement slide, video or graphic in EffectCraft; the arguments describe what the slide is about.
argument-hint: <what the announcement is about: event, date/time, place, details>
---

# Announcement slide in EffectCraft

Arguments: `$ARGUMENTS`. They describe what the slide announces (event, date, time,
place, who it's for, any detail). Build one animated slide from them.

## Fixed requirements

- **Comp:** 1920×1080, 30 fps, 10 s unless the arguments say otherwise.
- **Screen:** it plays on a 10 ft screen at the front of a church auditorium, read from the
  back rows. Keep text large, high-contrast and short.
  - Headline at least 150 px. Supporting lines at least 64 px. Nothing under 48 px.
  - At most about 3 short pieces of copy besides the headline (for example date, time, place).
  - Use dark text on light areas or light text on dark areas. Add a stroke or Drop Shadow
    whenever text sits on a busy or mid-tone area.
- **Overlay safe zone: the bottom-left corner stays clear.** The zone is x 0–960, y 918–1080
  (50% of width, 15% of height). Yellow text is laid over it later, so:
  - No text, logos, characters or other foreground shapes inside it at any time in the 10 s.
    That includes things that move through it, such as walk-ins, particles or slides.
  - The background there must be **dark and plain**, so yellow reads on it: deep navy,
    charcoal, dark brown, deep green or deep purple. It must not be yellow, orange, white,
    light grey or busy. If the design is light there, add a dark plate under the corner: a
    shape such as a 1100×240 rect at the bottom left, with Gaussian Blur for a soft edge, at
    roughly 70–85% opacity.
  - Keep the main copy out of the bottom 15% on the left half. Lay copy out in the upper
    two-thirds, or on the right half.
- **Fonts:** the default is **CMG Sans**. Any of its styles may be used, such as Thin through
  Black, Condensed, Wide, CAPS, Outline, Rounded, Slab, Backslant and the italics.
  `mcp__effectcraft__list_fonts {query:"CMG"}` lists the exact style names. Note that "Bold
  Slab" belongs to the family `"CMG Sans "`, which has a trailing space. Designer fonts may be
  used for accents or a headline when they suit the theme, for example Bebas Neue, Kaushan
  Script, Yellowtail, Satisfy, Bodoni MT or Archivo. Check them with `list_fonts`. Keep body
  and detail lines in CMG Sans.
- **Look:** give every slide an original look that fits its subject. Don't reuse the palette
  and layout of the previous slide.

## Steps

1. **Connect.** Load the `mcp__effectcraft__*` tools with ToolSearch. If the bridge isn't
   reachable, use the `effectcraft` skill first. If the open project has unsaved work, ask
   before replacing it.
2. **Plan the copy** from the arguments: a headline plus up to 3 short lines. If something
   is missing, such as a time, leave it out; don't invent facts like dates or rooms. Choose
   a palette and a simple illustration or motif for the subject.
3. **Set up.** Run `file.newProject`, then
   `comp.new {name, width:1920, height:1080, frameRate:30, duration:10}`. Create the folder
   `G:\My Drive\GSBC\AfterEffects\<Slide Title>\` and save early with
   `save_project {path:"...\<Slide Title>\<Slide Title>.ecproj"}`.
4. **Background.** Use a solid with `effect.apply "Gradient Ramp"`. Its properties are
   `effects/#1/start`, `startColor`, `end`, `endColor` and `shape` (1 = radial). Make sure
   the bottom-left zone ends up dark.
5. **Artwork.** Use `edit.pasteSvg {svg, name}`. Always use `viewBox='0 0 1920 1080'`: path
   coordinates are then comp coordinates, `<g transform>` gets baked in, and the layer's
   anchor and position are both [960,540].
   - To rotate a piece around a joint, such as a limb or a swinging sign, set
     `transform/anchor` and `transform/position` to the same joint point.
   - Rig moving groups with `layer.newNull`, then `layer.setParent {layers, parent, compensate:true}`.
   - Opacity doesn't pass from parent to child.
6. **Text.** Use `layer.newText {text, name, font, style, size, fill, stroke?, strokeWidth?,
   applyStroke?, tracking, justify, position}`. Position is the left, centre or right point
   of the baseline, depending on `justify`.
7. **Layer order.** Pasted and new layers don't always land on top. After building, call
   `get_comp` and fix the order with `layer.arrange {layers:[id], to:"front"}`. Send them to
   the front in order from back to front.
8. **Animate** inside 10 s. A good rhythm:
   - 0–0.7 s: fade in.
   - 0.5–3.5 s: the headline and details build in.
   - 3.5–10 s: a gentle, live hold. Use expressions such as a slow drift, pulse or sway so
     the slide isn't frozen while it's read.
   - No fade out: never fade to black or animate the slide away. It stays fully visible
     through the last frame.

   Use `command_batch` with:
   - `prop.addKey {layer, path, time, value}`
   - `prop.set {layer, path, value}`
   - `prop.setExpression {layer, path, expression}` (JS; `value`, `time` and `Math` are available)

   Useful effect properties:
   - Linear Wipe: `effects/#1/completion` (100 = hidden) and `effects/#1/angle` (270 reveals
     from left to right), plus `feather`.
   - Drop Shadow: `distance`, `softness`, `color`, `opacity`.
   - Gaussian Blur: `blurriness`.

   To delete a layer, run `layer.select {layers:[id]}` and then `edit.clear`.
9. **Check readability.**
   - Use `render_preview` at about 0.5 s, 2 s, 3.5 s, 6 s and 9.5 s, plus any moment where
     something moves near the corner.
   - Overlay test: add a temporary text layer `"Sample overlay text"` in CMG Sans Bold, 64 px,
     fill `#FFE600`, at [60, 1030]. Render it at a few times to confirm it reads clearly and
     nothing overlaps it, then delete it.
   - Fix anything that fails and check again.
10. **Save** with `save_project`. Report the copy you chose, the look, the timeline and the
    file path. Offer to render an MP4, but don't render unasked.

    **Date line at render time:** the user often hides the date in the MP4 and overlays it in
    ProPresenter, where it's much easier to edit between services. So always keep the date on
    its own text layer named `Date`. If the slide has a date, ask before rendering whether to
    hide it, recommending hide. To hide it, run `layer.setSwitch {layers:["Date"],
    switch:"video", value:false}` and `save_project`. Keep the layer in the project so it can
    be turned back on. If the user has already switched the layer off, leave it off.

    If the user agrees to render, run
    `renderQueue.add {format:"h264", bitrate:20000, audio:"off", output:"<folder>\<Slide Title>.mp4"}`
    and then `renderQueue.render {wait:true}`. Remove a finished queue item before adding
    another one.
