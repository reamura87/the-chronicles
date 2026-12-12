---
name: pixel-art-code
description: "Paints detailed, lit 2D pixel art in GDScript code (environments, buildings, characters, props, title backdrops) to the project's reference bar, checks it privately and shows it only when READY. Use for any picture the game draws."
argument-hint: "[what to paint, e.g. 'title backdrop', 'iron-age smithy', 'villager sprite'] [--size WxH]"
user-invocable: true
allowed-tools: Read, Glob, Grep, Write, Edit, Bash
---

# Pixel Art From Code

The Chronicles draws every asset in code (CANON.md L13), and the person directing it
wants **detailed, lit pixel art**, never flat primitives. This skill is how a picture gets
made: plan it, paint it pixel by pixel into an `Image`, look at it, fix it, and show it
only once it passes the checklist.

Two rules outrank everything below:

- **No visible primitives.** A house is not a box with a triangle, a tree is not a circle
  on a stick, a cloud is not three circles, a mountain is not a triangle, the ground is
  not one flat colour. If a shape reads as its primitive at a glance, it is not done.
- **Never show unpolished art.** Iterate in the scratchpad. The person sees a picture only
  when Phase 5 says READY, or when they ask to see work in progress.

The house style is the six references the person gave on 2026-12-13: sunny village
panorama, market streets, caves, castle town, steampunk and cyberpunk cities. Bright,
lit, textured, dense with small things, clear light and shadow, haze with distance.

Checklist (copy and tick):

```
- [ ] Phase 1: subject, size, palette and light decided
- [ ] Phase 2: layers planned back to front
- [ ] Phase 3: painted with the technique set
- [ ] Phase 4: rendered, upscaled and looked at; fixed
- [ ] Phase 5: checklist verdict; shown only if READY
```

## Phase 1: Decide before painting

Say these in one short block (to yourself, in the scratchpad notes, not to the person):

- **Subject and what it tells.** Era, place, role, time of day. Every object in the
  picture should say something about that life (tools of the job, the building style
  of the era, the plants of the biome).
- **Native size.** Paint small and scale up with nearest filtering. Backdrops: 428x240
  (3x to 1284x720). Sprites: 16-48 px tall. Never paint at screen resolution.
- **Light.** One sun, from the upper left unless the scene says otherwise. Shadows fall
  down-right. Decide warm light / cool shadow (late afternoon) or neutral (noon).
- **Palette.** Per material, a ramp of 4-6 tones dark to light, hue-shifted: darks lean
  blue or purple, lights lean yellow. Materials in a backdrop: sky, cloud, far rock,
  snowcap, leaf, grass, dirt, rock, bark, wood, thatch, tile, brick, stone, cloth, skin,
  sea. Read `TitleArt._palette()` in `scenes/ui/TitleArt.gd` for the tested ramps.
- **Value plan.** Darkest darks in the foreground frame, lightest lights at the sky near
  the sun and on the lit faces of the subject. Distance raises value and lowers contrast.

## Phase 2: Plan the layers

Back to front, each layer drawn over the last:

1. Sky (ramp + sun glow), clouds.
2. Far land: mountain ranges or sea, hazed toward the sky colour.
3. Mid land: tree line rows, each row less hazy than the one behind.
4. Ground: textured, darker toward the viewer, a path that leads the eye to the subject.
5. Field details: bushes, stones, small trees, scattered away from the subject.
6. Subject: buildings and people, sorted by their foot y (far first).
7. Foreground frame: a big tree or rock on one side, bushes and grass on the bottom edge.
8. Light and air pass: warm wash near the sun, grade (lights warm, darks cool), vignette,
   and any calm area UI text must sit on.

**Proportion.** The subject fills about a third of the frame height. Houses are many
times a person's height (person ~12 px in a 240-px-tall backdrop; a house body 30-50 px).
Ground takes 30-45% of the height, sky 35-50%.

## Phase 3: Paint

Before writing into the code root, ask once: "May I write [the paint script path] (and
[any scene script it hooks into])?" Probes and renders in the scratchpad need no ask.

Read `references/techniques.md` for the technique set with code. In short:

- Write into a flat `PackedColorArray`, one colour per pixel; convert to RGB8 once.
- `_ramp(tones, t, x, y)`: pick a tone by `t`, with a narrow 4x4 Bayer dither only at
  the transitions. Wide dither bands look noisy; none look flat.
- Texture every surface with `FastNoiseLite` at two frequencies.
- Organic masses (canopies, bushes, clouds, rocks) are **many overlapping lumpy clumps**,
  each lit from the light direction, back clumps darker.
- Hard surfaces (walls, roofs) are built from their material: thatch in strands and layers,
  tiles in rows, brick in courses, planks with seams, each lit on the left, dark under
  eaves, with contact shadow on the ground.
- Mountains are peaks with shoulders; each has a lit face and a shaded face split by a
  wandering ridge line, gullies down the fall line, snow above a ragged line.
- One `RandomNumberGenerator` seeded from the scene, so the same input gives the same
  picture.

## Phase 4: Look at it

1. Parse check the script (`.claude/scripts/godot-parse-check.gd`), `--import` first for
   a new `class_name`.
2. Render with a probe (`extends SceneTree`) into the scratchpad, upscaled 3x nearest.
   Render every variant the picture has (every era, biome, role) and tile them into one
   contact sheet; then open the most important one full size, and crop 2x on details
   (faces, roofs, tree edges).
3. Open each image and compare with the checklist in Phase 5. Fix the worst problem
   first, re-render, look again. Expect 5-10 rounds.
4. Then look at it **in the real scene** (the menu, the HUD, the world), at 1280x720,
   with the UI on top. Art that is good alone can fight the UI.

If the render cannot run (no engine binary, the probe fails), stop here: the verdict is
NOT ASSESSED, and the picture is not shown.

## Phase 5: Verdict, then show

Go through every line; each one is yes or no, with what you saw:

| # | Check |
|---|-------|
| 1 | No element reads as a bare circle, triangle, box or flat fill at a glance |
| 2 | One light direction; every major form has a lit side, a shaded side and a cast shadow |
| 3 | Clear value structure: dark frame, light subject, distance lighter and lower contrast |
| 4 | Every surface has texture that fits its material |
| 5 | Colour ramps are hue-shifted; no muddy greys; one palette across the picture |
| 6 | Proportions hold: person vs door vs house vs tree vs ground |
| 7 | The picture is dense with small, meaningful details (tools, plants, stones, people) |
| 8 | The subject reads at once; the path or framing leads to it |
| 9 | No artifacts: stripes, seams, stray pixels, banding blocks, cut-off shapes at edges |
| 10 | Every variant on the contact sheet passes 1-9, not only the best one |
| 11 | In the real scene, UI text is readable and nothing important sits under it |

Verdict, first match wins:

- **NOT READY**: any line is no. List them, fix them, back to Phase 4. Do not show.
- **NOT ASSESSED**: a line could not be judged (render failed, a variant could not be
  rendered, the real scene could not be launched). Name which and why. Do not show.
- **READY**: every line is yes.

On READY: save the real-scene screenshots to `production/qa/evidence/<slug>-<date>/`,
stamp them (`bash .claude/scripts/review-receipts.sh hash <files> > .../stamp.txt`),
then show the person the best few with one line each on what they show, and say plainly
what is still simple (it always is something). Commit only when the person says so.

**Next:** commit on the person's word; if the picture appears in a story, its evidence
folder above is what `/story-done` reads.
