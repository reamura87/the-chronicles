# Test Evidence: Front-facing, more detailed NPC portrait from the sprite's recipe

> **Story**: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-012-front-facing-portrait.md`
> **Story Type**: Visual/Feel
> **Date**: 2026-11-30
> **Tester**: project owner (looked at every image below and approved the look in chat, in several rounds)
> **Build / Commit**: not committed yet; the evidence stamp is `production/qa/evidence/story-012-front-facing-portrait/stamp.txt` (all 10 code files `UNCHANGED` when `/story-done` checked it)

---

## What Was Tested

The dialogue portrait of a villager: an organic, painterly, front-facing illustration drawn by code
(`scenes/ui/portrait/`), built from the same appearance recipe as the world sprite, with face
variety (eye, lip and face-age types, iris colours), lighting and depth, nine expressions, and a
talking mouth and blink in the dialogue box. The world sprite was not changed.

**Acceptance criteria covered**: AC-1, AC-2, AC-3, AC-4, AC-5, AC-6

---

## Acceptance Criteria Results

| # | Criterion (from story) | Result | Notes |
|---|----------------------|--------|-------|
| AC-1 | The portrait faces the front, like the sprite's front view, with only a very slight head turn and tilt (a few degrees) as pose variation: never a three-quarter view. | PASS | Criterion text changed on 2026-11-30 to allow the slight pose variation the owner asked for. |
| AC-2 | Portrait and sprite are built from one recipe: same gender, skin, hair colour, hair style shape, outfit cut for each outfit number and era, and accessories; a test sheet of every hair style for each gender shows matching silhouettes. | PASS | Side-by-side sheet is era 0 only; eras 1-3 are on the variety sheet without the sprite beside them. |
| AC-3 | The portrait follows the appearance's face structure (`fitur`) and hair texture (`tekstur`) as the sprite does; an appearance without them gets the sprite's defaults. | PASS | The difference between hair textures is visible but subtle. |
| AC-4 | The portrait is clearly more detailed than today's: a larger canvas, soft shading on face and hair, eyes with iris, highlight and lashes, and a shaded nose and mouth. | PASS | 288x360 canvas. |
| AC-5 | The dialogue expressions that exist today still work and visibly change the brows, eyes and mouth. | PASS | "Senang" is a calm closed smile at the owner's request, so it differs only slightly from "netral". |
| AC-6 | The portrait fits the dialogue box without stretching, is built once per recipe and cached, and its first build stays under a tunable time budget. | PASS | 288x360 in a 310x360 frame (1:1); cache in `NPCPortraitGenerator.gd`; budget `PORTRAIT_BUILD_BUDGET_MS` 250; measured about 75-107 ms per portrait at game scale. |

---

## Screenshots / Video

All files are in `production/qa/evidence/story-012-front-facing-portrait/`.

| # | Filename | What It Shows | Acceptance Criterion |
|---|----------|--------------|----------------------|
| 1 | `dialogue-man.png` | The dialogue box in the game with the portrait flush against the dialogue card | AC-1, AC-4, AC-6 |
| 2 | `dialogue-woman.png` | The same for a woman | AC-1, AC-4, AC-6 |
| 3 | `hair-styles-portrait-vs-sprite.png` | Five hair styles for each gender, portrait beside the world sprite (era 0) | AC-2 |
| 4 | `variety-eras-fitur-tekstur-wajah.png` | Eras 0-3, six ancestry face structures, four hair textures, old and scarred faces | AC-2, AC-3 |
| 5 | `portrait-beside-sprite.png` | Four appearances with `fitur` and `tekstur`, portrait beside the sprite | AC-2, AC-3 |
| 6 | `closeup-2x.png` | Woman and man at 2x: eyes, nose, lips, shading | AC-4 |
| 7 | `expressions.png` | Nine expressions for a woman and a man | AC-5 |
| 8 | `identity-eyes-lips-face-age.png`, `identity-faces-zoom.png` | Eye types, lip types, baby and mature faces, iris colours on the same hair and skin | AC-4 (variety) |
| 9 | `lighting-before-after.png` | The portrait before and after the lighting and depth pass | AC-4 |
| 10 | `talk-and-blink-frames.png`, `game-talk-mouth-open-and-blink.png` | Still, slightly open, open mouth and blink frames; in the game, a mouth open on a vowel and a blink | AC-5 |

---

## Test Conditions

- **Game state at start**: villagers created in the running world with the game's own profile generator; dialogue opened through `GameManager.npc_interaction_requested`.
- **Platform / hardware**: Windows 11, Godot 4.5.1, Compatibility renderer, 960x540 window.
- **Framerate during test**: not measured; portrait builds measured in milliseconds only.
- **Any special setup required**: test sheets rendered by throwaway probe scripts through `CharacterComposer`; in-game images captured from the running scene.

---

## Observations

- Hair texture differences (curly, coily) are subtle at the portrait's size.
- The era 1-3 outfits are shown only on the variety sheet, without the sprite beside them.
- Five of the nine expressions (bahagia, menangis, trauma, marah, lelah) are drawn but not triggered by any dialogue yet.
- Each new expression adds three pre-built frames (about 90 ms each, one per frame) in the background.

---

## Sign-Off

| Role | Name | Date | Signature |
|------|------|------|-----------|
| Lead (art-director / designer) | Project owner (approved in chat) | 2026-11-30 | [x] Approved |

---

*Template: `.claude/docs/templates/test-evidence.md`*
*Used for: Visual/Feel and UI story type evidence records*
*Location: `production/qa/evidence/[story-slug]-evidence.md`*
