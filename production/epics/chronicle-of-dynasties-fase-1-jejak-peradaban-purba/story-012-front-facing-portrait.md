# Story 012: Front-facing, more detailed NPC portrait from the sprite's recipe

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Complete
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: L
> **Build step**: core
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief MVP feature 10
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- User's words (2026-11-30, in the brief): portrait and sprite are sometimes out of sync; replace the portrait, face it to the front, give it detail like the reference sheet, because a race system comes next. Answers: drawn by code only (no painted assets).
- The reference sheet is another artist's work: use it for the detail level and the variety of faces only, never copy it.
- Already fixed (2026-11-30, `production/qa/evidence/portrait-sync-fix-2026-11-30/`): portrait colours come from `PixelArtFactory.get_appearance_colors`; gender and skin/hair/outfit indexes use the sprite's defaults and ranges.
- Still different: `autoload/NPCPortraitGenerator.gd` draws a 3/4 head (`HEAD_YAW` 0.42) on a 112x136 canvas with its own hair-style set and outfit cuts; the sprite (`PixelArtFactory._hm_render`, front view "bawah", 48x64) has its own hair styles (`gaya` 0-4), face character (`wajah` 0-3), face structure (`fitur` 0-5) and hair texture (`tekstur` 0-3). The portrait ignores `fitur` and `tekstur`.
- The portrait is shown by `autoload/NPCDialogueUI.gd` (`get_npc_portrait(npc, expression)`), with expressions such as "netral".

---

## Acceptance Criteria

*From `design/game-brief.md`, Features item 10 and the user's words, scoped to this story:*

- [ ] The portrait faces the front, like the sprite's front view, with only a very slight head turn and tilt (a few degrees) as pose variation: never a three-quarter view. *(Changed 2026-11-30 at the user's request: it read "no turned head" before the pose variation was asked for.)*
- [ ] Portrait and sprite are built from one recipe: the same gender, skin, hair colour, hair style shape (length, bangs, bun, spikes), outfit cut for each outfit number and era, and accessories. A test sheet of every hair style for each gender shows matching silhouettes in portrait and sprite.
- [ ] The portrait follows the appearance's face structure (`fitur`) and hair texture (`tekstur`) as the sprite does; an appearance without them gets the sprite's defaults.
- [ ] The portrait is clearly more detailed than today's: a larger canvas, soft shading on face and hair, eyes with iris, highlight and lashes, and a shaded nose and mouth.
- [ ] The dialogue expressions that exist today still work and visibly change the brows, eyes and mouth.
- [ ] The portrait fits the dialogue box without stretching, is built once per recipe and cached, and its first build stays under a tunable time budget.

---

## Implementation Notes

- One appearance recipe resolver used by both renderers (the colour half already exists as `get_appearance_colors`); hair styles and outfit cuts are defined once per style and drawn at two scales, rather than two unrelated style sets.
- Tunables (canvas size, time budget) are named constants at the top of the file; this project has no data/config.json.
- **Deviation (2026-11-30, user's choice "1: Potret saja"):** the user rejected the one-renderer portrait (arms not joined to the shoulders, face not pretty, too many circle shapes) and asked for an organic, painterly illustration renderer for the portrait only. The portrait now has its own renderer (`scenes/ui/portrait/`: OrganicPathRenderer, PainterlyShadingRenderer, FaceRenderer, HairRenderer, ClothingRenderer, CharacterComposer), drawn as SVG Bezier paths and rasterized by Godot. It still reads one recipe with the sprite: the same appearance keys and defaults, `PixelArtFactory.get_appearance_colors`, and the sprite's `_hm_param_fitur` / `_hm_param_wajah` tables. The world sprite is untouched. `NPCPortraitGenerator.USE_ORGANIC_RENDERER = false` brings back the v5.0 sprite-renderer portrait.
- **Revision (2026-11-30, user's feedback with the JaneMere / ツナ reference sheets):** semi-realistic painted style; soft (blurred, mask-cut) light and shadow passes plus canvas grain instead of flat vector fills; fuller, rounder woman's head and a separate square-jawed man's head; per-villager face variety from the appearance seed and a stronger `fitur` effect (lighter eyes for fitur 4); calm closed-mouth "senang" and five more expressions the renderer can draw (bahagia, menangis, trauma, marah, lelah; the dialogue does not trigger them yet); softer hair with fine strands; richer garments per era; the portrait frame now runs down to the dialogue card (no gap) and the portrait renders at 288x360. Full ancestry groups stay in stories 013/014.
- **Variety (2026-11-30, user: "berikan variasi"):** face traits that change the geometry: eye type (normal, sipit, besar, tegas/hunter, sayu), lip type (normal, kecil, lebar, penuh, tipis), face age (normal, baby face, dewasa), plus pose (slight head turn and tilt, neck length, body lean). Traits come from optional appearance keys `mata` (0-4), `bibir` (0-4), `usia_wajah` (0-2), else from the face seed with ancestry-weighted odds; NPCPortraitGenerator adds `wajah_seed` from the NPC id so villagers with the same look still differ. Uniform grain replaced by form-following brush strokes and cloth colour patches; bangs vary in width with some forked tips.
- **Base face (2026-11-30, user's pick):** the face with normal eyes and small lips (identity sheet row 2, col 2) is the base: lip type "normal" now uses that small mouth and no lip type is wide. The baby face + big eyes combination was rejected as not human: the baby face is now milder and eye type x face age is capped (EYE_W_CAP, EYE_OPEN_CAP). Iris colours vary (dark brown, brown, amber, hazel, green, blue, grey) with ancestry-weighted odds; appearance key `warna_mata` (0-6) overrides.
- **Lighting and depth (2026-11-30, user: more realistic, not vector):** soft drop shadow of the figure on the background; contact shadows (hairline, garment edges, straps, cords) and cast shadows (side locks on cheeks, hair on neck and shoulders); warm light-scattering band at skin shadow edges; cool rim light on shadow-side contours; bounce light under the chin; small speculars; a global warm-key / cool-shade pass over the whole figure; light falling off down the body; deeper face shadows; final contrast and saturation lift; edge control per part (face sharp, hair and clothes softened). Build time brought back to ~75-107 ms at the in-game scale by merging identical layers, adaptive ribbon sampling and bilinear upscaling of soft passes.
- **Talking and blinking (2026-11-30, user request):** each expression has a talking frame with the mouth slightly open (`#m1`) and open (`#m2`), and a blink frame with the eyes closed (`#b`). The frames are the same render as the still face, only the mouth or lids change. The dialogue shows the mouth frame for the letter being typed (vowels open wider, spaces and punctuation close), and blinks every 2.8–6 s for 0.13 s. Frames are built in the background after the dialogue opens (one per frame, ~90 ms each) and only shown once ready, so no stall.

---

## Out of Scope

- Story 013: giving every villager an ancestry group and choosing skin and hair from it.
- Painted or imported portrait art.

---

## Files

- `autoload/NPCPortraitGenerator.gd`
- `autoload/PixelArtFactory.gd`
- `autoload/NPCDialogueUI.gd`
- `scenes/world/VillagerNPC.gd`
- `scenes/ui/portrait/organic_path_renderer.gd`
- `scenes/ui/portrait/painterly_shading_renderer.gd`
- `scenes/ui/portrait/face_renderer.gd`
- `scenes/ui/portrait/hair_renderer.gd`
- `scenes/ui/portrait/clothing_renderer.gd`
- `scenes/ui/portrait/character_composer.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**: retained screenshots (the hair-style test sheet, portrait beside sprite, a dialogue box with the new portrait) in `production/qa/evidence/story-012-front-facing-portrait/`, plus sign-off in `production/qa/evidence/story-012-front-facing-portrait-evidence.md`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-013-rumpun-manusia-thin.md`

---

## Completion Notes
**Completed**: 2026-11-30
**Criteria**: 6/6 passing (none deferred); AC-1's text was changed at the user's request to allow a very slight head turn and tilt
**Deviations**: the engine specialist's API check ran on the first organic renderer only; later additions (face traits, lighting passes, talk and blink frames, layer merging, bilinear upscaling) were parse-checked and run in the game but not re-reviewed by the specialist
**Test Evidence**: `production/qa/evidence/story-012-front-facing-portrait/` (13 images, stamp `UNCHANGED` for all 10 code files) and sign-off `production/qa/evidence/story-012-front-facing-portrait-evidence.md`
**Reviewed by**: self, no independent review (solo mode; QL-TEST-COVERAGE and LP-CODE-REVIEW skipped)

## Calls beyond the design
- Face identity: type odds by ancestry, face seed from the NPC id, optional appearance keys `mata`, `bibir`, `usia_wajah`, `warna_mata` (`scenes/ui/portrait/face_renderer.gd`, `autoload/NPCPortraitGenerator.gd`) · kept 2026-11-30
- Expressions and talking: nine expressions and their values, the letter-to-mouth rule, blink timing (`scenes/ui/portrait/face_renderer.gd`, `autoload/NPCDialogueUI.gd`) · kept 2026-11-30
- Look and light: light from the upper left, drop shadow, global warm/cool light, final contrast lift, 288x360 render with the frame flush to the card, `USE_ORGANIC_RENDERER` fallback (`scenes/ui/portrait/character_composer.gd`, `scenes/ui/portrait/organic_path_renderer.gd`, `autoload/NPCPortraitGenerator.gd`, `autoload/NPCDialogueUI.gd`) · kept 2026-11-30
- Clothing detail per era beyond the sprite's cut: necklaces, pendants, lacing, shawl, bag strap, bodice, shoulder plates, chest strap, chief's cape from era 2 (`scenes/ui/portrait/clothing_renderer.gd`) · kept 2026-11-30
